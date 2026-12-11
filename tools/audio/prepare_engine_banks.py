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
             "coast": [(414.5,575,-5),(379.7,687,-45),(263.2,1085,-20),(260,1408,-118)]},
}

# Retain a measured idle, original steady-speed recordings or labelled neutral
# reference where these add a distinct part of the range.
RETAIN = {
    "aurora": {"coast": ["aurora-coast-1000"]},
    "nord": {"coast": ["nord-coast-800", "nord-coast-1628", "nord-coast-2900"]},
}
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


def follow_order(audio, center, frequency, slope, duration):
    offsets = np.linspace(-duration / 2, duration / 2, 33)
    candidates = np.linspace(.90, 1.10, 161)
    harmonics = np.array([.5, 1, 1.5, 2, 3, 4])
    weights = np.array([.4, 1, .4, .85, .55, .4])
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


def quiet_boundary(pcm):
    # The waveform is already circular. Put the file edge on a low-slope
    # crossing so even a player starting at sample zero avoids a steep attack.
    step = abs(int(pcm[0]) - int(pcm[-1]))
    if step <= 2000:
        return pcm
    head = pcm[:2048].astype(np.int32)
    cut = 1 + np.argmin(np.abs(np.diff(head)) + .2 * np.abs(head[1:]))
    return np.roll(pcm, -cut)


def make_loop(audio, center, frequency, slope, duration, car, mode):
    offsets, tracked = follow_order(audio, center, frequency, slope, duration)
    anchor = float(np.median(tracked))
    start = round((center-duration/2) * RATE)
    source = audio[start:start+round(duration*RATE)].astype(np.float64)
    t = np.arange(len(source)) / RATE
    # Integrate the measured order over time. Inverting it straightens the
    # local RPM ramp while retaining the actual induction/exhaust spectrum.
    relative = np.interp(t-duration/2, offsets, tracked) / anchor
    fixed = np.cumsum(relative)
    clip = np.interp(np.arange(1, fixed[-1]), fixed, source)
    low = 210 if car == "volt" else 36
    high = 6400 if mode == "coast" else 9000
    clip = signal.sosfiltfilt(signal.butter(3, [low, high], fs=RATE, btype="bandpass", output="sos"), clip)
    overlap = round(RATE * .11)
    tail_start = len(clip) - overlap
    earliest = tail_start - round(RATE * .16)
    head = clip[:overlap]
    search = clip[earliest:]
    similarity = signal.correlate(search, head, mode="valid", method="fft")
    power = signal.fftconvolve(search**2, np.ones(overlap), mode="valid")
    join = earliest + int(np.argmax(similarity / np.sqrt(np.maximum(power, 1e-16))))
    fade = np.sin(np.linspace(0, np.pi/2, overlap))**2
    loop = np.r_[clip[join:join+overlap] * (1-fade) + head * fade, clip[overlap:join]]
    loop -= loop.mean()
    level = {"power": .18, "steady": .145, "coast": .115}[mode]
    gain = min(level / np.sqrt(np.mean(loop**2)), .88 / np.max(np.abs(loop)))
    return quiet_boundary(np.round(loop * gain * 32767).astype("<i2")), anchor


def prepare(car, source_path, output, manifest):
    collection, name, order = SOURCES[car]
    if source_path.name != name:
        raise ValueError(f"{car} requires {name}")
    audio = source_audio(source_path)
    entry = manifest["cars"][car]
    for mode, takes in TAKES[car].items():
        keep = RETAIN.get(car, {}).get(mode, [])
        clips = [clip for clip in entry.get(mode, []) if clip["file"] in keep]
        for center, frequency, slope in takes:
            length = DURATIONS.get(car, 2.0)
            if car == "nord" and center in (55.1, 57.08):
                length = .68
            loop, anchor = make_loop(audio, center, frequency, slope, length, car, mode)
            rpm = round(anchor * 60 / order)
            stem = f"{car}-{mode}-take-{str(center).replace('.', 'p')}"
            wavfile.write(output / (stem + ".wav"), RATE, loop)
            reference = "relative playback speed inferred from electric harmonic" if car == "volt" else "estimated from crank orders; locally RPM-stabilized"
            clips.append(dict(file=stem, rpm=rpm, source=f"Sonniss {collection} / Pole Position / {name}", seconds=center,
                              excerptSeconds=length, sourceOrderHz=round(anchor, 2), reference=reference, passage=REFERENCE[mode]))
        entry[mode] = sorted(clips, key=lambda clip: clip["rpm"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("originals", type=Path)
    parser.add_argument("--car", choices=SOURCES)
    parser.add_argument("--output", type=Path, default=OUTPUT)
    args = parser.parse_args()
    manifest_path = args.output / "bank.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    for car in [args.car] if args.car else SOURCES:
        path = args.originals if args.originals.is_file() else args.originals / SOURCES[car][1]
        prepare(car, path, args.output, manifest)
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
