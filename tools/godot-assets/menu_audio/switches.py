"""Close stereo Foley for MOTERRAIN. Usage: python switches.py output_directory sources
The raw CC0 recordings are only needed for rendering. Lengths in milliseconds.
"""

import sys
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy import signal

RATE = 44100
# Carefully separated micro-contacts within the continuous recordings.
MARKS = {
    "cap": (
        "clicks",
        [
            48.5896,
            32.2138,
            13.66,
            46.1541,
            41.4688,
            19.2572,
            23.3549,
            32.1719,
            35.8525,
            2.213,
            5.3518,
            28.6399,
            56.5385,
            53.2121,
            57.7687,
            57.6091,
            1.2212,
            37.4399,
            34.1434,
            46.3966,
            27.9275,
            57.2948,
            32.8454,
        ],
    ),
    "wheel": (
        "431818",
        [0.1487, 0.1936, 0.2474, 0.2963, 0.3572, 0.428, 0.4659, 0.5088, 0.5996, 1.6293, 1.6732, 1.7331],
    ),
    "snap": ("477614", [0.001]),
    "grip": ("629305", [0.3233, 1.1185, 1.1943, 2.8934, 3.9361, 4.0129]),
}
# key: target RMS in the first 100ms, palm weight, voicing, number of takes.
# Layer: type, recording index, start offset, speed, level, high cutoff.
CUES = {
    "press": (
        -29,
        0.64,
        3,
        [
            ("grip", 0, 0, 1.2, 0.09, 1600),
            ("cap", 12, 4, 0.72, 0.83, 4950),
            ("wheel", 4, 13, 0.68, 0.34, 6800),
            ("cap", 9, 66, 0.89, 0.35, 4350),
        ],
    ),
    "page": (
        -30,
        0.44,
        3,
        [
            ("cap", 14, 0, 0.98, 0.46, 4400),
            ("wheel", 1, 12, 0.72, 0.71, 7200),
            ("cap", 18, 33, 0.72, 0.55, 3920),
            ("cap", 4, 74, 0.81, 0.24, 4570),
        ],
    ),
    "back": (
        -29,
        0.69,
        1,
        [
            ("wheel", 5, 0, 0.91, 0.35, 6300),
            ("cap", 5, 14, 0.77, 0.45, 3990),
            ("cap", 11, 47, 0.53, 0.88, 3560),
            ("grip", 3, 49, 0.86, 0.09, 1350),
        ],
    ),
    "accept": (
        -28,
        0.74,
        1,
        [
            ("cap", 0, 0, 0.74, 0.66, 4120),
            ("snap", 0, 14, 0.55, 0.72, 4320),
            ("wheel", 8, 25, 0.89, 0.31, 6200),
            ("cap", 6, 99, 0.8, 0.42, 4800),
            ("wheel", 2, 109, 1.06, 0.14, 7100),
        ],
    ),
    "engage": (
        -29,
        0.46,
        1,
        [
            ("cap", 16, 0, 0.5, 0.5, 3270),
            ("snap", 0, 29, 0.76, 0.73, 5330),
            ("cap", 7, 37, 0.9, 0.51, 4700),
            ("wheel", 4, 55, 0.89, 0.23, 6440),
        ],
    ),
    "release": (
        -30,
        0.55,
        1,
        [
            ("wheel", 9, 0, 1, 0.53, 6490),
            ("cap", 2, 12, 0.83, 0.47, 3700),
            ("snap", 0, 34, 0.54, 0.67, 4050),
            ("cap", 17, 57, 0.58, 0.41, 3200),
        ],
    ),
    "step": (-37, 0.14, 3, [("wheel", 5, 0, 0.68, 0.63, 5700), ("cap", 9, 4, 0.82, 0.39, 3650)]),
    "focus": (-41, 0.08, 3, [("cap", 13, 0, 0.93, 0.35, 3680), ("wheel", 0, 4, 0.91, 0.38, 5940)]),
    "pick": (
        -30,
        0.55,
        3,
        [
            ("cap", 20, 0, 0.59, 0.56, 4100),
            ("wheel", 9, 11, 0.83, 0.46, 6300),
            ("cap", 18, 42, 0.69, 0.74, 3900),
            ("wheel", 1, 53, 0.81, 0.22, 5910),
        ],
    ),
    "open": (
        -30,
        0.48,
        1,
        [
            ("cap", 10, 0, 0.64, 0.65, 4010),
            ("wheel", 8, 6, 0.83, 0.42, 6780),
            ("grip", 0, 24, 1.18, 0.16, 2200),
            ("cap", 19, 59, 0.85, 0.56, 4480),
        ],
    ),
    "latch": (
        -28,
        0.8,
        3,
        [
            ("wheel", 3, 0, 0.91, 0.43, 7100),
            ("grip", 2, 2, 1.16, 0.19, 2200),
            ("snap", 0, 12, 0.71, 0.72, 6500),
            ("cap", 5, 22, 0.55, 0.68, 4330),
            ("cap", 9, 79, 0.62, 0.49, 3400),
        ],
    ),
    "launch": (
        -27,
        0.94,
        1,
        [
            ("cap", 8, 0, 0.62, 0.73, 4200),
            ("snap", 0, 15, 0.53, 0.58, 4440),
            ("cap", 12, 31, 0.54, 0.75, 3900),
            ("grip", 3, 37, 1.11, 0.19, 1600),
            ("wheel", 6, 107, 0.66, 0.31, 5110),
            ("cap", 13, 126, 0.66, 0.51, 4310),
        ],
    ),
}


def frames(ms):
    return round(RATE * ms / 1000)


def band(y, lo, hi):
    return signal.sosfilt(signal.butter(2, [lo, hi], fs=RATE, btype="bandpass", output="sos"), y, axis=0)


def texture(tag, idx, speed, cutoff):
    name, points = MARKS[tag]
    pivot = round(RATE * points[idx % len(points)])
    pre = 6 if tag != "grip" else 16
    post = {"cap": 19, "wheel": 17, "snap": 61, "grip": 52}[tag]
    x = sources[name][max(0, pivot - frames(pre)) : pivot + frames(post)]
    x = signal.resample_poly(x, 100, round(100 * speed), axis=0)
    x = band(x, 125 if tag != "wheel" else 540, cutoff)
    x[: frames(0.6)] *= np.linspace(0, 1, frames(0.6))[:, None]
    x[-len(x) // 2 :] *= np.linspace(1, 0, len(x) - len(x) // 2)[:, None] ** 1.5
    mid = x.mean(axis=1, keepdims=True)
    x = mid * 0.44 + x * 0.56
    return x / (np.max(abs(x)) + 0.000001)


def key(label, take):
    db, body, _, layers = CUES[label]
    bed = np.zeros((frames(385), 2))
    for j, (tag, index, start, speed, gain, cutoff) in enumerate(layers):
        idx = index + take * (3 if tag == "cap" else 1)
        x = texture(tag, idx, speed * rng.uniform(0.964, 1.036), cutoff)
        begin = frames(max(0, start + rng.uniform(-1.3, 1.3)))
        pan = rng.uniform(-0.135, 0.135)
        bed[begin : begin + len(x)] += x * gain * [1 - pan, 1 + pan]
    # The hollow of a damped keycap, made from a very short low band of
    # filtered pressure noise. No oscillators, pitched notifications or chimes.
    t = np.arange(frames(111)) / RATE
    push = band(rng.standard_normal(len(t)), 85, 287)
    push *= np.exp(-t * 51) * (1 - np.exp(-t * 690))
    at = frames(4 if label not in ("back", "release") else 32)
    bed[at : at + len(t)] += push[:, None] / np.max(abs(push)) * 0.59 * body
    # A quiet bed of fingertip and sleeve friction between the two contacts.
    # A separate noise source keeps changes here independent of take selection.
    finger = np.random.default_rng(998 + take + at).standard_normal((frames(196), 2))
    t = np.arange(len(finger)) / RATE
    air = band(finger, 1220, 4870) + band(finger, 270, 880)
    contour = (1 - np.exp(-t * 260)) * np.exp(-t * 22) * (1 + 0.44 * np.cos(t * 92))
    contour *= np.minimum(1, (t[-1] - t) * 85)
    bed[: len(t)] += air * contour[:, None] * body * 0.052
    # Short wooden desk reflections, with the direct signal stable in mono.
    y = bed.copy()
    for ch in range(2):
        for delay, g in [
            (2.4, 0.15),
            (5.9, 0.104),
            (9.8, 0.075),
            (16, 0.053),
            (24, 0.039),
            (41, 0.024),
            (63, 0.013),
        ]:
            y[:, ch] += np.roll(bed[:, 1 - ch], frames(delay * rng.uniform(0.82, 1.2))) * g
    y = band(y, 83, 7650)
    y = np.tanh(y * 1.17)
    y *= 10 ** (db / 20) / np.sqrt(np.mean(y[: frames(100)] ** 2))
    y *= min(1, 0.43 / np.max(abs(y)))
    y = y[: np.nonzero(abs(y).max(axis=1) > 0.00008)[0][-1] + frames(10)]
    y[-frames(8) :] *= np.linspace(1, 0, frames(8))[:, None]
    return y


if __name__ == "__main__":
    rng = np.random.default_rng(69265)
    out = Path(sys.argv[1])
    out.mkdir(exist_ok=True, parents=True)
    sources = {}
    for name, _ in MARKS.values():
        x, sr = sf.read(Path(sys.argv[2]) / (name + ".wav"))
        assert sr == RATE and x.shape[1] == 2
        sources[name] = x
    preview = [np.zeros((frames(220), 2))]
    for label, (_, _, count, _) in CUES.items():
        group = []
        for take in range(count):
            y = key(label, take)
            filename = label + ("-" + str(take + 1) if take else "") + ".wav"
            sf.write(out / filename, y, RATE, subtype="PCM_16")
            group.append(y)
        if label in ["step", "focus"]:
            for y in group:
                preview.append(np.pad(y, ((0, max(0, frames(122) - len(y))), (0, 0))))
        if label == "press":
            for y in group[1:]:
                preview.append(np.pad(y, ((0, frames(393) - len(y)), (0, 0))))
        preview.append(np.pad(group[0], ((0, frames(677) - len(group[0])), (0, 0))))
    sf.write(out.parent / "switches-demo.wav", np.vstack(preview), RATE)
