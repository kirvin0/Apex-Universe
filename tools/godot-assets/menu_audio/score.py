"""MOTERRAIN • original menu score. Render offline using NumPy, SciPy, SoundFile.
Usage: python score.py output_directory [0|1|2]. All time offsets are in quarter notes.
No sampled instruments. The mix, reflections and hall all wrap at the exact bar line.
"""

import sys
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy import signal

RATE = 44100
TAU = np.pi * 2
TITLES = ["stillwater", "satin", "contours"]
BPM = [72, 80, 66]
BARS = [64, 48, 48]
# Bass, open upper voicings. Separate the left hand from the slow-moving pad.
HARMONY = {
    "D": (38, [54, 57, 61, 64]),
    "D6": (38, [54, 59, 64, 69]),
    "F": (42, [52, 57, 61, 66]),
    "Ds": (42, [50, 57, 62, 64]),
    "G": (31, [54, 57, 59, 62]),
    "G6": (31, [52, 57, 59, 62]),
    "B": (35, [54, 57, 61, 62]),
    "Bs": (35, [52, 57, 62, 66]),
    "E": (40, [55, 59, 62, 66]),
    "A": (33, [52, 57, 59, 62]),
    "A6": (33, [54, 59, 61, 64]),
    "A9": (33, [52, 59, 61, 66]),
    "C": (37, [52, 57, 59, 64]),
    "Bm": (35, [50, 57, 62, 66]),
}
CHANGES = [
    "G Ds B A G6 D F B E Ds G A6 G B A D6 G F B A6 E B G6 A G Ds B F G6 D E A",
    "B F G D6 E Ds G A6 B C D G6 E F B A9 G D B F E Ds G6 A",
    "D6 G E B A6 G D A D G6 B F E Ds G A9 B A G6 Ds E G D A",
]
# Handwritten phrases resting across bars. Local time, MIDI pitch, strength, hold.
THEMES = [
    [
        [
            (1.52, 69, 0.65, 1.3),
            (3.04, 73, 0.56, 0.58),
            (3.82, 71, 0.71, 2.1),
            (6.56, 66, 0.39, 1),
            (9.05, 64, 0.61, 2.9),
            (12.48, 62, 0.44, 1.6),
        ],
        [
            (0.54, 66, 0.51, 1.9),
            (2.93, 69, 0.66, 1.3),
            (5.5, 73, 0.57, 1.8),
            (7.81, 71, 0.58, 2),
            (11.52, 69, 0.44, 1.6),
            (14.52, 64, 0.38, 0.9),
        ],
        [
            (2.53, 71, 0.62, 1.8),
            (4.5, 69, 0.53, 0.73),
            (5.36, 66, 0.65, 1.9),
            (8.42, 64, 0.54, 1.4),
            (10.02, 66, 0.49, 3.8),
        ],
        [
            (0.84, 62, 0.5, 2.1),
            (3.45, 64, 0.39, 1.1),
            (4.88, 69, 0.63, 2.8),
            (8.5, 66, 0.56, 2.2),
            (11.54, 64, 0.39, 0.66),
            (12.56, 62, 0.57, 2.5),
        ],
        [
            (1.5, 69, 0.48, 1.2),
            (2.97, 73, 0.47, 1.5),
            (4.49, 71, 0.67, 2.8),
            (8.9, 69, 0.52, 1.3),
            (10.5, 66, 0.54, 2.9),
        ],
        [(2.57, 64, 0.45, 1.7), (5.49, 66, 0.47, 1.1), (7.44, 69, 0.54, 3.7), (13.94, 71, 0.35, 0.77)],
        [
            (1.44, 73, 0.6, 1.6),
            (3.21, 74, 0.45, 0.61),
            (3.86, 71, 0.61, 2.2),
            (7.54, 69, 0.54, 1.9),
            (10.01, 66, 0.59, 3.5),
        ],
        [(0.5, 64, 0.51, 1.7), (2.95, 62, 0.53, 2.25), (6.46, 59, 0.4, 1.4), (10.5, 62, 0.38, 2.4)],
    ],
    [
        [
            (0.8, 66, 0.6, 0.7),
            (2.57, 69, 0.58, 0.5),
            (3.51, 64, 0.46, 1.8),
            (6.55, 61, 0.38, 0.5),
            (8.04, 62, 0.47, 1.66),
            (11.54, 66, 0.4, 0.92),
        ],
        [
            (1, 59, 0.47, 0.7),
            (2.57, 62, 0.47, 0.7),
            (4.07, 66, 0.48, 1.55),
            (8.77, 64, 0.6, 0.84),
            (10.54, 61, 0.48, 0.8),
            (12.57, 57, 0.48, 1.76),
        ],
        [
            (2.51, 69, 0.56, 0.5),
            (3.53, 71, 0.51, 1.35),
            (6.54, 66, 0.51, 1.36),
            (9.55, 64, 0.51, 0.68),
            (10.54, 61, 0.4, 0.7),
            (12.05, 64, 0.5, 1.71),
        ],
        [(1.55, 66, 0.5, 0.5), (2.54, 64, 0.46, 0.9), (4.04, 62, 0.47, 2.15), (9.46, 59, 0.54, 2.22)],
    ],
    [
        [(1.06, 64, 0.5, 1.8), (4.1, 69, 0.61, 2.25), (7.55, 66, 0.43, 1.55), (10.9, 71, 0.49, 2.53)],
        [(0.09, 71, 0.58, 2.2), (3.53, 69, 0.4, 0.7), (5.02, 66, 0.5, 2.4), (11.88, 64, 0.59, 2.65)],
        [(2.06, 62, 0.58, 2.05), (5.51, 66, 0.48, 1.9), (8.68, 71, 0.48, 3.07), (13.45, 69, 0.41, 1.88)],
        [(2.04, 69, 0.59, 2.3), (5.51, 66, 0.47, 2.41), (10.01, 64, 0.53, 2.8), (13.47, 62, 0.42, 1.64)],
    ],
]


def clock(seconds):
    return np.arange(round(seconds * RATE), dtype="f") / RATE


def filt(y, cutoff, kind="lowpass"):
    return signal.sosfilt(signal.butter(2, cutoff, btype=kind, fs=RATE, output="sos"), y).astype("f")


def noise(t, f1, f2):
    y = filt(rng.standard_normal(len(t), dtype="f"), [f1, f2], "bandpass")
    return y / max(0.0001, y.std())


def hz(note):
    return 440 * 2 ** ((note - 69) / 12)


def gate(t, a, d, r):
    return (1 - np.exp(-t / a)) * np.exp(-np.maximum(t - d, 0) / r) * np.clip((t[-1] - t) / 0.036, 0, 1)


def play(buf, beat, sample, gain, pan=0):
    idx = round(beat * step * RATE) % len(buf)
    n = min(len(sample), len(buf) - idx)
    for ch, amp in enumerate([1 - pan, 1 + pan]):
        k = np.sqrt(amp * 0.5) * gain
        buf[idx : idx + n, ch] += sample[:n] * k
        if n < len(sample):
            buf[: len(sample) - n, ch] += sample[n:] * k


def instrument(note, hold, mode, v):
    # Felt, tine and palm-muted nylon all have damped partials, soundboard and key contact.
    f = hz(note + rng.normal(0, 0.026))
    t = clock(hold * step + 1.85)
    ph = TAU * f * t + np.sin(t * 5.3) * 0.10
    decay = 2.12 * (240 / f) ** 0.42
    if mode == "bass":
        return (
            (
                np.sin(ph + 0.32 * np.sin(ph) * np.exp(-t * 4))
                + 0.18 * np.sin(ph * 2)
                + 0.052 * np.sin(ph * 3)
            )
            * gate(t, 0.047, hold * step, 0.22)
            * np.exp(-t / 4)
        )
    if mode == "tine":
        y = (
            np.sin(ph + 0.59 * v * np.sin(ph * 1.998) * np.exp(-t * 3.1))
            + 0.23 * np.sin(ph * 1.0016)
            + 0.06 * np.sin(6.99 * ph) * np.exp(-t * 7)
        )
        y *= 0.93 + 0.07 * np.cos(19 * t)
    else:
        steel = mode == "nylon"
        weights = (
            [1, 0.62, 0.34, 0.21, 0.087, 0.11, 0.08, 0.04, 0.019, 0.016]
            if steel
            else [1, 0.46, 0.25, 0.135, 0.093, 0.053, 0.041, 0.035, 0.01]
        )
        y = np.zeros_like(t)
        for k, w in enumerate(weights, 1):
            partial = ph * k * (1 + 0.000064 * k * k)
            h = np.sin(partial + 0.68 * k)
            if k < 4:
                h += 0.42 * np.sin(partial * 1.0017 + 1.02)
            y += w * h * np.exp(-t * (k - 1) * (0.67 if steel else 0.45))
        y += noise(t, 460, 3800) * (0.135 if steel else 0.083) * np.exp(-t * 62)
        if steel:
            decay *= 0.51
    return y * gate(t, 0.0023 if mode == "nylon" else 0.007, hold * step, 0.244) * np.exp(-t / decay)


def chord_pad(pos, notes, gain):
    # Independent players, subtle tape drift and overlapping crescendos.
    for j, key in enumerate(notes):
        for side in (-1, 1):
            t = clock(step * 11.8)
            phase = TAU * hz(key + side * 0.041 + rng.normal(0, 0.015)) * t + rng.uniform(0, 6)
            phase += 0.48 * np.sin(t * rng.uniform(1, 2.6)) + 0.064 * np.sin(t * 12)
            y = (
                np.sin(phase)
                + 0.21 * np.sin(phase * 2)
                + 0.079 * np.sin(phase * 3)
                + 0.032 * np.sin(phase * 5)
            )
            y *= np.sin(np.pi * t / t[-1]).clip(0, 1) ** 1.39 * (0.82 + 0.18 * np.sin(t * 1.37 + j))
            play(wet, pos - 1.89 + rng.uniform(-0.29, 0.29), y, gain * (0.95 if j else 1.28), side * 0.67)


def brush(pos, kind, g):
    t = clock(0.6)
    if kind == "toe":
        y = (
            np.sin(TAU * (54 * t + 2.17 * (1 - np.exp(-t * 26))))
            * np.exp(-t * 14)
            * gate(t, 0.003, 0.4, 0.1)
        )
        y += noise(t, 100, 475) * np.exp(-t * 43) * 0.12 * gate(t, 0.001, 0.1, 0.1)
    else:
        y = (
            (noise(t, 2400, 8200) * 0.36 + noise(t, 900, 4500) * 0.32)
            * gate(t, 0.006, 0.02, 0.14)
            * np.exp(-t * 32)
        )
        if kind == "rim":
            y += np.sin(TAU * 395 * t) * np.exp(-t * 44) * gate(t, 0.002, 0.1, 0.1) + noise(
                t, 410, 1890
            ) * 0.52 * np.exp(-t * 19) * gate(t, 0.004, 0.3, 0.1)
    play(mix, pos, y, g, 0 if kind == "toe" else rng.uniform(-0.4, 0.4))


def space(bus):
    # Circular convolution prevents reverb and delay tails being cut at the loop.
    for i in range(2):
        t = clock([5.8, 3.7, 6.8][track])
        ir = noise(t, 270, 5150) * np.exp(-6.3 * t / t[-1]) * (1 - np.exp(-t * 13))
        ir[: round(RATE * 0.035)] = 0
        ir *= 0.46 / np.linalg.norm(ir)
        for ms in (32, 47, 63, 105, 143):
            ir[round((ms + rng.uniform(-6, 6)) * RATE / 1000)] = rng.uniform(0.053, 0.102)
        y = signal.oaconvolve(bus[:, i] * 0.6 + bus[:, 1 - i] * 0.4, ir)
        mix[:, i] += y[: len(bus)]
        mix[: len(y) - len(bus), i] += y[len(bus) :]
        echo = filt(bus[:, 1 - i], 2600)
        for div, g in [(0.75, 0.13), (1.5, 0.07), (2.25, 0.04)]:
            mix[:, i] += np.roll(echo, round(step * RATE * div)) * g


def compose():
    profile = CHANGES[track].split()
    assert len(profile) == BARS[track] // 2
    for i, name in enumerate(profile):
        bass, keys = HARMONY[name]
        pos = 8 * i
        level = 0.94 - 0.16 * np.cos(i * TAU / len(profile) * 3 + 0.36)
        chord_pad(pos, [bass + 12] + keys, [0.072, 0.045, 0.080][track] * level)
        play(mix, pos + 0.025, instrument(bass, 6.86 if track != 1 else 2.81, "bass", 1), 0.434 * level)
        if track == 1:
            for delay, pitch, length, amount in [
                (3.54, 12, 0.48, 0.21),
                (4.04, 0, 2.4, 0.37),
                (6.8, 7, 0.54, 0.2),
            ]:
                play(mix, pos + delay, instrument(bass + pitch, length, "bass", 1), amount)
        elif i % 3 != 1:
            play(mix, pos + 4.54, instrument(bass + 12, 1.9, "bass", 1), 0.18)
        # A breath before the downbeat. Slight rolling, varied comping and negative space.
        chord_at = [0.02, -0.42, 0.09, 0.55][i % 4] if track != 1 else [0.57, 1.06, 0.53, 0.77][i % 4]
        for j, key in enumerate(keys):
            if j == 3 and i % 3 == 0:
                continue
            mode = ["felt", "tine", "nylon"][track]
            offset = chord_at + j * [0.044, 0.019, 0.507][track] + rng.uniform(0, 0.035)
            v = rng.uniform(0.75, 1.04)
            play(
                wet,
                pos + offset,
                instrument(key, [3.55, 1.56, 3][track], mode, v),
                v * [0.139, 0.183, 0.141][track],
                (j - 1.5) * 0.16,
            )
        if i % 4 != 3 or track == 1:
            for j in range(3):
                delay = [[4.48, 5.51, 6.02], [4.54, 4.58, 4.62], [4.5, 5.47, 6.57]][track][j]
                key = keys[[2, 1, 3][j]]
                play(
                    wet,
                    pos + delay,
                    instrument(key, 1.65, "tine" if track != 2 else "nylon", 0.8),
                    0.089 + rng.uniform(0, 0.039),
                    -0.32 + j * 0.29,
                )
        if i % 2 == 0:
            motif = THEMES[track][(i // 2) % len(THEMES[track])]
            for delay, note, g, d in motif:
                mode = ["felt", "nylon", "tine"][track] if i % 8 != 4 else ["tine", "tine", "felt"][track]
                play(
                    wet,
                    pos + delay + rng.uniform(-0.027, 0.027),
                    instrument(note, d, mode, g),
                    g * [0.308, 0.355, 0.282][track],
                    0.09 + rng.uniform(-0.13, 0.14),
                )
                if g > 0.52 and i % 4 == 0:
                    y = instrument(note + 12, 1.25, "tine", 0.44)[::-1]
                    play(wet, pos + delay - len(y) / RATE / step, y, 0.042, -0.53)
        if track == 1 or (track == 0 and 5 <= i < 27) or (track == 2 and 8 <= i < 16):
            strength = 1 if track == 1 else (0.41 if track == 0 else 0.30)
            for k in (0, 4):
                brush(pos + k, "toe", 0.365 * strength)
                if track == 1:
                    if i % 3 != 0:
                        brush(pos + k + 2.56, "toe", 0.19)
                    brush(pos + k + 2.04, "rim", 0.084)
                for j in range(4):
                    if track != 1 and j % 2 == 0:
                        continue
                    brush(
                        pos + k + j + 0.54 + rng.uniform(-0.014, 0.014),
                        "air",
                        strength * rng.uniform(0.03, 0.065),
                    )
        # Small, changing answering gestures. Let some chords ring without them.
        if (track == 0 and i in (0, 3, 7, 9, 10, 14, 17, 20, 23, 26, 28, 30)) or track in (1, 2):
            line = [
                [2.53, 3.54, 5.06],
                [1.56, 2.29, 3.51, 5.54, 7.53],
                [0.08, 1.58, 2.11, 4.12, 5.63, 7.11],
            ][track]
            for k, offset in enumerate(line):
                if (k + i * 3) % 7 == 0 or (track != 0 and (i % 6 == 5 or (k + i) % 5 == 1)):
                    continue
                note = keys[(i // 2 + [1, 3, 2, 0, 2, 1][k]) % 4] + 12
                if track == 2 and k % 3 == 1:
                    note += 12
                partial = instrument(note, 1.32, "nylon" if track != 1 else "tine", 0.54)
                play(
                    wet,
                    pos + offset,
                    partial,
                    [0.041, 0.066, 0.059][track] * rng.uniform(0.73, 1.15),
                    (-1) ** k * 0.45,
                )
        # Filtered noise, like the distant swell of tires on a wet roadway.
        t = clock(11.9)
        for side in (-1, 1):
            y = (noise(t, 290, 1300) + 0.57 * noise(t, 4100, 8900)) * np.sin(t * np.pi / t[-1]) ** 2
            play(wet, pos - 3 + rng.uniform(-1, 1), y, rng.uniform(0.002, 0.0042), side * 0.88)
    space(wet)
    out = mix + wet

    def band(padded, low, high):
        sos = signal.butter(1, [low, high], fs=RATE, btype="bandpass", output="sos")
        return signal.sosfiltfilt(sos, padded)[RATE:-RATE]

    # Broad dynamic range, gentle tilt away from the low midrange on laptop speakers.
    for ch in range(2):
        dry = out[:, ch]
        padded = np.r_[dry[-RATE:], dry, dry[:RATE]]

        out[:, ch] = dry - 0.26 * band(padded, 218, 554) + 0.48 * band(padded, 1580, 6670)
    return out


if __name__ == "__main__":
    directory = Path(sys.argv[1])
    directory.mkdir(exist_ok=True, parents=True)
    for track in [int(sys.argv[2])] if len(sys.argv) > 2 else range(3):
        step = 60 / BPM[track]
        rng = np.random.default_rng(11641 + track)
        mix = np.zeros((round(BARS[track] * 4 * step * RATE), 2), dtype="f")
        wet = np.zeros_like(mix)
        result = compose()
        result *= 0.117 / np.sqrt(np.mean(result**2))
        result = np.tanh(result * 1.12) * 0.91
        print(TITLES[track], result.shape, abs(result).max(), result[0] - result[-1], flush=True)
        sf.write(directory / (TITLES[track] + ".wav"), result, RATE, subtype="PCM_24")
