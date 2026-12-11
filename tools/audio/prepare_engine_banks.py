"""Build the native race loops from original, separately acquired Sonniss recordings.

Supply an input directory containing the WAV basenames below. The source clocks,
microphones, order guides and excerpt centers are deliberately explicit. Ramp
times are picked inside single-gear passes on the original recordings.
"""
import argparse
import json
import math
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.io import wavfile

from engine_orders import render

OUTPUT = Path(__file__).resolve().parents[2] / "games/apex-grand-prix-godot/assets/audio/recorded"
RATE = 22050
# Car: (bundle and microphone recording, reference harmonic per crank revolution).
# For the Niro, one frequency unit maps to six game RPM, not measured motor speed.
SOURCES = {
    "aurora": ("2020, part 7", "Lancia_Delta_Integrale_t6_Onbrd_Drive_Steady_RPMs_Interior_DPA4021.wav", 2),
    "veloce": ("2020, part 8", "Nissan_GTR_t6_Onbrd_Drive_Ramps_Engine_Left_Valve_DPA4062.wav", 3),
    "nord": ("2020, part 6", "BMW_M4_t4_Onbrd_Drive_Gearshifts_Engine_Center_DPA4061.wav", 3),
    "tempest": ("2020, part 7", "ferrari_458_t8_onbrd_drive_ramps_stop_off_intake_left_DPA4062.wav", 2),
    "pinnacle": ("2020, part 7", "lamborghini_aventador_t14_onbrd_start_drive_ramps_stop_off_exhaust_right_DPA4062.wav", 1.5),
    "kerbside": ("2024, part 4", "Citroen DS3 WRC - t3 - ONBRD - RAMPS - Drive Stop - EXHAUST - MKH8040.wav", 2),
    "cinder": ("2020, part 6", "Dodge_Challenger_Shaker_SRT8_t5_Onbrd_Drive_Ramps_Stop_Off_Exhaust_Left_DPA4062.wav", 4),
    "stratos": ("2021–23, part 6", "Nissan R33 Skyline - t5 - ONBRD - RAMPS - Drive - EXHAUST - Left - RE50.wav", 3),
    "apex-gt": ("2024, part 5", "McLaren 720S - t5 - ONBRD - RAMPS - Drive - EXHAUST - Left - BETA58.wav", 2),
    "volt": ("2021–23, part 6", "Kia Niro Hybrid - t11 - ONBRD - STEADY RPMS - ELECTRIC - Drive Stop x2 - ENGINE - Mix.wav", 10),
}

# (Center in seconds, reference frequency in Hz, local slope in Hz per second).
# The order guide follows one continuous spectral line across each excerpt. A
# second or third harmonic can dominate the microphone at different speeds.
# A declining frequency alone does not establish pedal position or shaft torque.
TAKES = {
    "aurora": {"power": [(18,74,0),(29,100,0),(39,130,0),(48,169,0),(91,209,0)],
               "coast": [(106,133,-1),(96,185,-10)]},
    "veloce": {"steady": [(2.5,50,0),(259.9,110,5),(262.4,137,10),(93,173,13),(97,226,14)],
               "power": [(266.3,100,12),(269,133,14),(272,179,15),(275,224,16),(278.7,286,16)],
               "coast": [(294,92,-13),(291,133,-16),(288,175,-14),(285,220,-16),(282.2,262,-16)]},
    "nord": {"power": [(9,141,7),(13,174,6),(55.1,269,26),(57.08,326,46)],
             "coast": [(65,176,-20),(63,218,-17),(26,240,-4)]},
    "tempest": {"power": [(150.3,64,15),(152.5,100,16),(154.8,140,18),(157.3,190,20),(160,247,20),(162.4,295,18)],
                "coast": [(180,83,-8),(177,110,-10),(174,140,-11),(171,175,-12),(168,216,-15),(165,264,-17)]},
    "pinnacle": {"steady": [(505,25,0),(200.9,33,0),(105,80,5),(108,96,6),(115,142,7)],
                 "power": [(206.1,33,2),(210,56.5,7),(214,85.5,7),(218,116.5,8),(222,149.5,10),(225,182.5,10)],
                 "coast": [(240,68,-7),(237,96,-7),(234,116,-7),(231,140,-9),(228,167,-10)]},
    "kerbside": {"power": [(230.3,60,8),(234,93,9),(239,134,8),(244,167,7),(249,201,7),(253.7,230,4)],
                 "coast": [(274,64,-6),(268,101,-8),(264,139,-10),(260,183,-12),(257.5,213,-11)]},
    "cinder": {"power": [(225.6,92,18),(229,160,18),(232,215,18),(235,269,18),(238,323,19),(242.4,411,20)],
               "coast": [(267,111,-11),(264,143,-11),(260,184,-12),(257,218,-13),(253,268,-14),(250,312,-16),(246,380,-18)]},
    "stratos": {"power": [(140.5,68,12),(143,102,13),(146,148,18),(149,212,25),(151.5,291,32),(154.8,383,25)],
                "coast": [(171,138,-15),(168,196,-18),(165,256,-20),(162,307,-12),(158,356,-13)]},
    "apex-gt": {"power": [(460.3,60,8),(463,98,19),(465,141,23),(466.8,183,24),(469,234,25)],
                "coast": [(486,51,-11),(483,91,-12),(481,122,-11),(478,150,-15),(475,199,-19),(472.7,240,-14)]},
    "volt": {"steady": [(107,459,0),(124,558,0),(146,740,0),(167.5,900,2),(189.5,1014,4),(218,1594,0)],
             "coast": [(410.25,365,-43),(379.7,687,-45),(263.2,1085,-20),(260,1408,-118)]},
}

# Three old idle beds are replaced by measured periods from the same
# microphone used on that car's main drive takes.
IDLE_REPLACEMENTS = {
    "aurora-coast-1000": (1.65, 35.1),
    "stratos-steady-850": (133.7, 42.21),
    "cinder-steady-1028": (517.7, 85.0),
}
# These secondary microphones measure the full firing line, while some
# single-bank exhaust guides in SOURCES follow a subharmonic instead.
LEGACY_ORDERS = {"aurora": 2, "nord": 3, "tempest": 4, "kerbside": 2,
                 "cinder": 4, "stratos": 3, "apex-gt": 4}
DURATIONS = {"veloce": 1.55, "nord": 1.45, "apex-gt": 1.4, "volt": 3.2}
REFERENCE = {"power": "driving take", "steady": "driving or stationary reference; pedal position unavailable", "coast": "descending or reduced-load passage"}


def source_audio(path):
    rate, pcm = wavfile.read(path)
    scale = float(1 << (8 * pcm.dtype.itemsize - 1))
    # Resample here to avoid retaining minutes of stereo float64 at the field rate.
    factor = math.gcd(rate, RATE)
    mono = pcm.astype(np.float32) / scale
    if mono.ndim == 2:
        mono = mono.mean(axis=1)
    return signal.resample_poly(mono, RATE // factor, rate // factor).astype(np.float32)


def follow_order(audio, center, frequency, slope, duration, electric=False):
    offsets = np.linspace(-duration / 2, duration / 2, 33)
    candidates = np.linspace(.90, 1.10, 161)
    harmonics = np.array([.5, 1, 1.5, 2, 3, 4])
    weights = np.array([.4, 1, .4, .85, .55, .4])
    if electric:
        harmonics = np.array([1, 2, 3])
        weights = np.array([1, .85, .4])
    bins = np.fft.rfftfreq(16384, 1 / RATE)
    frequencies = []
    for offset in offsets:
        middle = round((center + offset) * RATE)
        frame = audio[middle-2048:middle+2048]
        spectrum = np.log(np.maximum(np.abs(np.fft.rfft(frame * np.hanning(4096), 16384)), 1e-8))
        # Compare each partial against its neighbourhood to reject wind/road rumble.
        background = signal.savgol_filter(spectrum, 75, 2)
        predicted = frequency + slope * offset
        trial = candidates * predicted
        values = np.interp(trial[:, None] * harmonics, bins, spectrum - background)
        scores = values @ weights - 2 * np.abs(np.log(candidates))
        frequencies.append(trial[np.argmax(scores)])
    tracked = signal.savgol_filter(signal.medfilt(frequencies, 3), 9, 2)
    return offsets, tracked


def build_take(audio, center, frequency, slope, duration, car, mode, stem, order):
    offsets, tracked = follow_order(audio, center, frequency, slope, duration, car == "volt")
    anchor = float(np.median(tracked))
    start = round((center-duration/2) * RATE)
    source = audio[start:start+round(duration*RATE)].astype(np.float64)
    time = np.arange(len(source)) / RATE - duration/2
    rates = np.interp(time, offsets, tracked)
    # A combustion cycle is two crank turns. For the electric motor,
    # project only multiples of the measured winding tone.
    order_per_cycle = 1 if car == "volt" else 2 * order
    loop = render(source, rates, anchor, order_per_cycle, mode, stem, car == "volt")
    return loop, anchor


def prepare(car, source_path, output, manifest):
    collection, name, order = SOURCES[car]
    if source_path.name != name:
        raise ValueError(f"{car} requires {name}")
    main_audio = source_audio(source_path)
    primary_source = f"Sonniss {collection} / Pole Position / {name}"
    entry = manifest["cars"][car]
    previous_name, secondary_audio = "", None

    for mode in ("steady", "power", "coast"):
        clips = []
        for existing in entry.get(mode, []):
            stem = existing["file"]
            if "-take-" in stem:
                continue
            original = existing["source"]
            center = existing["seconds"]
            guide_order = LEGACY_ORDERS[car]
            guide_hz = existing.get("analysisGuideHz", existing["rpm"] * guide_order / 60)
            if stem in IDLE_REPLACEMENTS:
                original = primary_source
                center, guide_hz = IDLE_REPLACEMENTS[stem]
                guide_order = order
            filename = original.rsplit(" / ", 1)[-1]
            if filename == name:
                audio = main_audio
            else:
                if filename != previous_name:
                    secondary_audio = source_audio(source_path.parent / filename)
                    previous_name = filename
                audio = secondary_audio
            # A local slope estimate also handles a short original track with
            # a fast drive-by or gear pull surrounding its steady anchor.
            duration = .68 if car == "nord" and stem == "nord-steady-6452" else 1.65
            offsets, frequencies = follow_order(audio, center, guide_hz, 0, duration)
            slope = float(np.polyfit(offsets, frequencies, 1)[0])
            pcm, anchor = build_take(audio, center, guide_hz, slope, duration, car, mode, stem, guide_order)
            wavfile.write(output / (stem + ".wav"), RATE, pcm)
            clips.append(dict(file=stem, rpm=round(anchor*60/guide_order), source=original, seconds=center,
                              excerptSeconds=duration, analysisGuideHz=guide_hz, sourceOrderHz=round(anchor, 2),
                              reference="estimated from motor orders", passage=REFERENCE[mode]))

        for center, frequency, slope in TAKES[car].get(mode, []):
            length = DURATIONS.get(car, 2.0)
            if car == "nord" and center in (55.1, 57.08):
                length = .68
            elif car == "stratos" and center == 154.8:
                # The driver lifts at 155.3 s. End this last loaded take before it.
                length = .70
            elif car == "volt" and center == 410.25:
                # First part of the falling 380 Hz winding line and its octave.
                length = .95
            stem = f"{car}-{mode}-take-{str(center).replace('.', 'p')}"
            loop, anchor = build_take(main_audio, center, frequency, slope, length, car, mode, stem, order)
            rpm = round(anchor * 60 / order)
            wavfile.write(output / (stem + ".wav"), RATE, loop)
            reference = "relative playback speed inferred from electric harmonic" if car == "volt" else "estimated from crank orders"
            clips.append(dict(file=stem, rpm=rpm, source=primary_source, seconds=center,
                              excerptSeconds=length, sourceOrderHz=round(anchor, 2), reference=reference, passage=REFERENCE[mode]))
        if clips:
            entry[mode] = sorted(clips, key=lambda clip: clip["rpm"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("originals", type=Path)
    parser.add_argument("--car", choices=SOURCES)
    parser.add_argument("--output", type=Path, default=OUTPUT)
    args = parser.parse_args()
    manifest_path = args.output / "bank.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    selected = [args.car] if args.car else list(SOURCES)
    for car in selected:
        path = args.originals if args.originals.is_file() else args.originals / SOURCES[car][1]
        prepare(car, path, args.output, manifest)
    # Only update the cars rebuilt by this invocation.
    newest = json.loads(manifest_path.read_text(encoding="utf-8"))
    for car in selected:
        newest["cars"][car] = manifest["cars"][car]
    manifest_path.write_text(json.dumps(newest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
