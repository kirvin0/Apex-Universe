"""MOTERRAIN • original menu score. Render offline using NumPy, SciPy, SoundFile.
Usage: python score.py output_directory note_directory [0|1|2]. All time offsets are in quarter notes.
Steinway B, VCSL close microphones, soft strikes. The mix, reflections and hall all wrap at the exact bar line.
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
# Two gestures share a rhythm. The first opens upwards and the reply folds back
# to D. Harmonic variants and pauses keep the theme out of the way of the UI.
SIGN = [
    (0, 62, 0.74, 2.4),
    (0.64, 69, 0.79, 2.6),
    (2.07, 66, 0.66, 2.8),
    (3.40, 64, 0.64, 2.5),
    (3.98, 59, 0.58, 2.7),
    (5.10, 62, 0.73, 4.0),
]
ECHO = [
    (0, 62, 0.6, 1.8),
    (0.65, 69, 0.64, 2.75),
    (2.09, 66, 0.56, 2.6),
    (4.42, 71, 0.52, 1.62),
    (6.06, 69, 0.46, 2.73),
]
TURN = [
    (0, 64, 0.67, 2.13),
    (0.65, 71, 0.69, 2.59),
    (2.08, 69, 0.58, 2.35),
    (3.42, 66, 0.55, 2.64),
    (3.98, 62, 0.5, 2.23),
    (5.12, 64, 0.55, 3.8),
]
LOW = [
    (0, 57, 0.58, 2.34),
    (0.68, 64, 0.64, 2.63),
    (2.06, 62, 0.61, 2.15),
    (4.36, 59, 0.45, 2.45),
    (5.20, 54, 0.43, 3.0),
]
AIR = [(0, 69, 0.52, 3.33), (1.60, 73, 0.41, 2.24), (2.83, 71, 0.46, 3.31), (5.02, 66, 0.45, 2.66)]
REPLY = [(0, 64, 0.60, 2.72), (0.57, 59, 0.48, 2.48), (1.72, 62, 0.58, 3.01)]
# Entry in quarter notes, phrase, dynamic. Never re-trigger on a selection.
SCORE = [
    [
        (2.8, SIGN, 1.0),
        (13.45, REPLY, 0.69),
        (25.7, LOW, 0.85),
        (37.86, AIR, 0.82),
        (51.24, ECHO, 0.84),
        (68.5, TURN, 0.9),
        (85.46, REPLY, 0.81),
        (98.8, SIGN, 0.96),
        (112.4, AIR, 0.71),
        (126.5, LOW, 0.76),
        (146.9, TURN, 0.87),
        (165.05, ECHO, 0.78),
        (180.42, REPLY, 0.59),
        (194.8, SIGN, 0.96),
        (215.82, LOW, 0.74),
        (229.68, REPLY, 0.78),
        (245.2, REPLY, 0.54),
    ],
    [
        (4.5, LOW, 0.75),
        (16.5, SIGN, 0.84),
        (37.54, REPLY, 0.92),
        (56.52, TURN, 0.78),
        (76.58, ECHO, 0.96),
        (90.56, LOW, 0.8),
        (117.52, SIGN, 0.9),
        (141.1, AIR, 0.77),
        (150.55, REPLY, 0.83),
        (174.57, TURN, 0.79),
    ],
    [
        (4.4, REPLY, 0.69),
        (19.4, SIGN, 0.83),
        (41.1, LOW, 0.89),
        (56.9, AIR, 0.87),
        (74.7, TURN, 0.82),
        (99.4, SIGN, 0.92),
        (119.5, REPLY, 0.81),
        (136.7, AIR, 0.77),
        (151.5, LOW, 0.85),
        (163.5, ECHO, 0.68),
        (181.5, REPLY, 0.68),
    ],
]
NOTES = {}


def piano(note, beats):
    # The close pair is summed for a centred attack, then sent to a stereo room.
    if note not in NOTES:
        nearest = min((42, *range(46, 77, 2)), key=lambda n: abs(note - n))
        x, sr = sf.read(note_dir / (str(nearest) + ".wav"), frames=RATE * 7, dtype="float32")
        assert sr == RATE
        y = x.mean(axis=1)
        if nearest != note:
            y = signal.resample_poly(y, 944, 1000)
        y = filt(filt(y, 78, "highpass"), 3430)
        y *= 0.425 / (np.std(y[: RATE // 2]) + 0.00001)
        NOTES[note] = np.tanh(0.98 * y)
    x = NOTES[note]
    t = clock(min(len(x) / RATE, beats * step + 1.6))
    return x[: len(t)] * gate(t, 0.006, beats * step, 0.43)


def identity():
    for start, phrase, level in SCORE[track]:
        for j, (offset, note, vel, duration) in enumerate(phrase):
            pos = start + offset + rng.uniform(-0.015, 0.015)
            strength = vel * level
            x = piano(note, duration)
            play(wet, pos, x, strength * [0.345, 0.251, 0.275][track], 0.02 + (note - 64) * 0.015)
            # A soft, delayed harmonic catches only the tail of the key.
            y = instrument(note + 12, 1.5, "tine", 0.36)
            t = clock(len(y) / RATE)
            play(
                wet,
                pos + 0.035,
                y * (1 - np.exp(-6 * t)),
                strength * [0.036, 0.025, 0.052][track],
                (-1) ** j * 0.45,
            )
            if track == 1:
                play(wet, pos + 0.01, instrument(note, 1.7, "nylon", 0.52), strength * 0.121, 0.19)
            if track == 2:
                play(wet, pos + 0.72, x, strength * 0.051, -0.41)
            if j == 1 and phrase in (SIGN, TURN, ECHO):
                swell = piano(note + 12, 1.4)[::-1]
                play(wet, pos - len(swell) / RATE / step, swell, 0.045 * level, -0.42)
            if j == 5 and phrase == SIGN:
                # The answer quietly blooms into its fifth, then disappears.
                play(wet, pos + 0.04, piano(57, 3.1), strength * 0.076, -0.26)
                play(wet, pos + 0.83, piano(74, 1.96), strength * 0.047, 0.44)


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
    if mode == "piano":
        return piano(note, hold)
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
        ir *= 0.56 / np.linalg.norm(ir)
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
        chord_pad(pos, [bass + 12] + keys, [0.048, 0.044, 0.062][track] * level)
        play(mix, pos + 0.025, instrument(bass, 6.86 if track != 1 else 2.81, "bass", 1), 0.352 * level)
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
            mode = ["piano", "tine", "nylon"][track]
            offset = chord_at + j * [0.044, 0.019, 0.507][track] + rng.uniform(0, 0.035)
            v = rng.uniform(0.75, 1.04)
            play(
                wet,
                pos + offset,
                instrument(key, [3.55, 1.56, 3][track], mode, v),
                v * [0.092, 0.154, 0.089][track],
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
                    [0.052, 0.088, 0.062][track] + rng.uniform(0, 0.025),
                    -0.32 + j * 0.29,
                )
        if track == 1 or (track == 0 and 5 <= i < 27) or (track == 2 and 8 <= i < 16):
            strength = 1 if track == 1 else (0.23 if track == 0 else 0.30)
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
        if (track == 0 and i in (3, 7, 9, 10, 14, 17, 20, 23, 26, 28, 30)) or track in (1, 2):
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
                    [0.026, 0.044, 0.022][track] * rng.uniform(0.73, 1.15),
                    (-1) ** k * 0.45,
                )
        # Filtered noise, like the distant swell of tires on a wet roadway.
        t = clock(11.9)
        for side in (-1, 1):
            y = (noise(t, 290, 1300) + 0.57 * noise(t, 4100, 8900)) * np.sin(t * np.pi / t[-1]) ** 2
            play(wet, pos - 3 + rng.uniform(-1, 1), y, rng.uniform(0.0014, 0.0032), side * 0.88)
    identity()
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


def signature():
    # An isolated reference for the theme, not a second sting on menu entry.
    global mix, wet
    mix = np.zeros((10 * RATE, 2), dtype="f")
    wet = np.zeros_like(mix)
    for k, (off, note, vel, duration) in enumerate(SIGN):
        pos = 0.84 + off
        play(wet, pos, piano(note, duration), vel * 0.4, (note - 64) * 0.014)
        play(wet, pos + 0.04, instrument(note + 12, 1.3, "tine", 0.34), vel * 0.027, (-1) ** k * 0.45)
    space(wet)
    out = mix + wet
    out[: RATE // 3] *= np.linspace(0, 1, RATE // 3)[:, None]
    out[-RATE * 2 :] *= np.linspace(1, 0, RATE * 2)[:, None]
    return out * 0.65 / abs(out).max()


if __name__ == "__main__":
    note_dir = Path(sys.argv[2])
    directory = Path(sys.argv[1])
    directory.mkdir(exist_ok=True, parents=True)
    for track in [int(sys.argv[3])] if len(sys.argv) > 3 else range(3):
        step = 60 / BPM[track]
        rng = np.random.default_rng(11641 + track)
        mix = np.zeros((round(BARS[track] * 4 * step * RATE), 2), dtype="f")
        wet = np.zeros_like(mix)
        result = compose()
        result *= 0.117 / np.sqrt(np.mean(result**2))
        result = np.tanh(result * 1.12) * 0.91
        print(TITLES[track], result.shape, abs(result).max(), result[0] - result[-1], flush=True)
        sf.write(directory / (TITLES[track] + ".wav"), result, RATE, subtype="PCM_24")

        if track == 0:
            sf.write(directory / "signature.wav", signature(), RATE, subtype="PCM_24")
