"""Bake Veloce loops from the licensed Nissan GT-R left valve microphone recording."""
import argparse
import json
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.io import wavfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("recording", type=Path)
args = parser.parse_args()
output = Path(__file__).resolve().parents[2] / "games/apex-grand-prix-godot/assets/audio/recorded"
manifest = output / "bank.json"
bank = json.loads(manifest.read_text(encoding="utf8"))
source = bank["cars"]["veloce"]["steady"][0]["source"]
rate, audio = wavfile.read(args.recording)
audio = audio.astype("float64") / (2**(audio.dtype.itemsize * 8 - 1))
if audio.ndim == 2:
    audio = audio.mean(axis=1)

# Low-energy and high-energy passages use the same microphone perspective.
# The recording ends below the game's redline. Extend its firing order at high
# RPM by resampling selected intervals, retaining the original source RPM.
regions = {
    "steady": [(322.29,980,980), (312.33,1964,1964), (279.21,2948,2948),
               (332.61,2540,4064), (333.69,2732,5464), (279.21,2948,6486)],
    "coast": [(74.25,980,980), (255.09,1628,1628), (258.69,2516,2516),
              (258.69,2516,4529)],
}
result = {}
for kind, intervals in regions.items():
    result[kind] = []
    for seconds, original, rpm in intervals:
        start = int((seconds - .46) * rate)
        snippet = audio[start:start + int(.92 * rate)]
        playback_rate = round(rate * rpm / original)
        # Fourier resample for non-integer ratios to avoid oversized FIR filters.
        clip = signal.resample(snippet, round(len(snippet)*22050/playback_rate))
        ceiling = 5800 if kind == "coast" else 8200
        clip = signal.sosfiltfilt(signal.butter(3,[37,ceiling],fs=22050,btype="bandpass",output="sos"),clip)
        overlap = 1024
        head = clip[:overlap]
        candidates = range(len(clip)-overlap-420,len(clip)-overlap)
        def similarity(offset):
            tail = clip[offset:offset+overlap]
            return np.dot(head, tail) / max(1e-12,np.linalg.norm(tail))
        end = max(candidates,key=similarity)
        fade = np.sin(np.linspace(0,np.pi/2,overlap))**2
        loop = np.r_[clip[end:end+overlap]*(1-fade)+head*fade,clip[overlap:end]]
        loop -= loop.mean()
        level = .133 if kind=="coast" else .175
        loop *= min(level/np.sqrt(np.mean(loop**2)),.86/np.max(np.abs(loop)))
        name = f"veloce-{kind}-{rpm}"
        wavfile.write(output/(name+".wav"),22050,np.round(loop*32767).astype("<i2"))
        result[kind].append(dict(file=name,rpm=rpm,source=source,seconds=seconds,
                                 sourceRpm=original,reference="estimated from recording" if rpm==original else "pitch-extended from recorded reference"))
bank["cars"]["veloce"] = result
manifest.write_text(json.dumps(bank,ensure_ascii=False,indent=2)+"\n",encoding="utf8")
