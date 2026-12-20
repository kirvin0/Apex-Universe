"""Original MOTERRAIN electronic scores. Render offline with NumPy, SciPy and SoundFile.
Usage: python score.py output_folder [--sketch]. Times in sixteenths at 4/4.
"""

import sys
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy import signal

RATE = 44100
TAU = np.pi * 2
NAMES = ["offset", "relay", "vector"]
TEMPO = [103, 108, 97]
SWING = [0.105, 0.157, 0.075]
# Evolving eight-bar sections with a return to the fingerprint of each groove.
SECTIONS = ["ABACDBCA", "ABCBADCA", "ABACDABC"]
# Root, upper chord. Use open voicings well above the bass guitar.
CHORDS = {
    "f": (30, [52, 57, 61, 68]),
    "a": (33, [52, 56, 59, 61]),
    "b": (35, [54, 57, 61, 62]),
    "d": (38, [54, 57, 61, 64]),
    "e": (40, [52, 56, 59, 66]),
    "c": (37, [52, 56, 59, 63]),
    "g": (32, [52, 56, 59, 64]),
    "s": (35, [54, 57, 61, 64]),
    "x": (37, [52, 56, 61, 66]),
}
CHANGES = [
    ["ffddaaee", "ffbbddex", "ddaabbcc", "bbddffex"],
    ["ffssddex", "ffaaeesx", "ddccffss", "ssddeexx"],
    ["aaggbbdd", "ffeeaass", "ddbbffex", "eeccddss"],
]
# Offset, register from the current root, gate, accent. Each part has its own pulse.
BASS = [
    [
        [(0, 0, 4, 0.94), (6, 12, 1.35, 0.49), (9, 7, 2.25, 0.78), (14, 0, 1.42, 0.77)],
        [
            (0, 0, 2.6, 0.89),
            (3, 7, 1.2, 0.56),
            (6, 12, 2.75, 0.65),
            (11, 7, 1.46, 0.57),
            (13, 0, 2.34, 0.83),
        ],
    ],
    [
        [
            (0, 0, 2.75, 0.96),
            (3, 12, 1.28, 0.6),
            (6, 7, 1.65, 0.71),
            (8, 0, 3.8, 0.89),
            (13, 7, 1.5, 0.62),
            (15, 12, 0.76, 0.44),
        ],
        [(0, 0, 3.4, 0.91), (5, 7, 1.6, 0.62), (8, 0, 2.5, 0.91), (11, 12, 2, 0.56), (14, 7, 1.2, 0.61)],
    ],
    [
        [(0, 0, 5.2, 0.93), (7, 7, 0.91, 0.42), (8, 12, 2.88, 0.59), (11, 7, 3.95, 0.77)],
        [(0, 0, 6.32, 0.82), (7, 7, 1.86, 0.51), (10, 12, 3, 0.6), (14, 0, 1.79, 0.65)],
    ],
]
# The main tune starts off the beat and leans on a repeated C-sharp.
# Space after the first bar is part of the phrase. The upper voice lands on E.
HEAD = [
    [
        (2, 61, 1.64, 0.86),
        (5, 61, 1.08, 0.54),
        (7, 64, 3.3, 0.96),
        (11, 59, 1.7, 0.73),
        (14, 57, 1.46, 0.7),
        (18, 56, 2.15, 0.62),
        (21, 57, 3.4, 0.83),
        (27, 54, 1.91, 0.54),
    ],
    [
        (1, 54, 1.25, 0.66),
        (3, 57, 2, 0.9),
        (7, 61, 1.15, 0.78),
        (10, 59, 1.91, 0.69),
        (15, 57, 1.1, 0.61),
        (17, 54, 1.31, 0.73),
        (21, 61, 2.55, 0.91),
        (26, 64, 2.13, 0.77),
        (30, 61, 0.96, 0.51),
    ],
    [
        (3, 64, 3.44, 0.83),
        (7, 61, 1.27, 0.64),
        (10, 57, 3.7, 0.88),
        (15, 59, 2.46, 0.68),
        (19, 64, 2.75, 0.81),
        (23, 61, 4.35, 0.78),
        (30, 56, 1.34, 0.57),
    ],
]
ANSWERS = [
    [
        (2, 61, 1.57, 0.79),
        (5, 61, 0.88, 0.52),
        (7, 64, 2.42, 0.88),
        (11, 66, 2.99, 0.78),
        (17, 64, 1.95, 0.73),
        (21, 61, 3.1, 0.76),
        (26, 59, 1.35, 0.49),
    ],
    [
        (2, 54, 2.12, 0.85),
        (6, 61, 1.25, 0.74),
        (9, 64, 2.25, 0.83),
        (13, 61, 1.1, 0.54),
        (18, 59, 1.51, 0.77),
        (21, 57, 3.4, 0.75),
    ],
    [
        (2, 61, 1.75, 0.68),
        (5, 61, 1, 0.48),
        (7, 64, 4.2, 0.76),
        (15, 66, 6.15, 0.84),
        (25, 64, 1.7, 0.6),
        (28, 61, 2.44, 0.72),
    ],
]


def clock(sec):
    return np.arange(round(sec * RATE), dtype="f") / RATE


def filt(x, band, kind="bandpass"):
    return signal.sosfilt(signal.butter(2, band, fs=RATE, btype=kind, output="sos"), x, axis=0).astype(
        "f"
    )


def noise(t, f1, f2):
    x = filt(rng.standard_normal(len(t), dtype="f"), [f1, f2])
    return x / max(0.000001, x.std())


def hz(note):
    return 440 * 2 ** ((note - 69) / 12)


def shape(t, attack, hold, release):
    return (
        (1 - np.exp(-t / attack))
        * np.exp(-np.maximum(t - hold, 0) / release)
        * np.minimum(1, (t[-1] - t) / 0.012)
    )


def at(tick):
    offset = SWING[style] if round(tick) % 2 == 1 else 0
    return round((tick + offset) * unit * RATE)


def lay(bus, tick, x, amp, pan=0.0, drift=0.0):
    start = (at(tick) + round(drift * RATE)) % len(bus)
    cut = min(len(bus) - start, len(x))
    for ch, k in enumerate([1 - pan, 1 + pan]):
        v = amp * np.sqrt(k * 0.5)
        bus[start : start + cut, ch] += x[:cut] * v
        if cut < len(x):
            bus[: len(x) - cut, ch] += x[cut:] * v


def bass(note, length, vel, glide):
    t = clock(length * unit + 0.31)
    # A short muted bass string with saturating pickup. Sub stays mono.
    f = hz(note)
    bend = glide * 0.021 * (1 - np.exp(-t / 0.021))
    p = TAU * f * (t + bend) + 0.17 * (1 - np.exp(-38 * t))
    x = np.sin(p + 0.32 * np.sin(p) * np.exp(-t * 9)) + 0.34 * np.sin(2 * p + 0.06) + 0.16 * np.sin(3 * p)
    x += (0.15 * np.sin(3 * p) + 0.081 * np.sin(5.006 * p) + 0.048 * np.sin(8.017 * p)) * np.exp(-t * 13)
    x += 0.099 * noise(t, 475, 2450) * np.exp(-t * 98)
    y = np.tanh(x * 1.22) * np.exp(-t * 0.73) * shape(t, 0.003, length * unit, 0.049)
    return y * vel


def wire(note, length, vel, voice):
    # Dispersive partials. Mute, pick position and double tracking vary independently.
    t = clock(length * unit + 0.59)
    f = hz(note + rng.normal(0, 0.026))
    p = TAU * f * t
    p += 0.22 * np.sin(29 * t) * (1 - np.exp(-4 * t)) + 0.035 * np.sin(62 * t)
    gate = shape(t, 0.0026, length * unit, 0.068 if voice != 2 else 0.118)
    pick = rng.uniform(0.203, 0.284)
    x = np.zeros_like(t)
    for k in range(1, 16):
        colour = 0.63 + 0.37 * np.cos(0.6 * k)
        weight = np.sin(k * np.pi * pick) * colour / (k**0.97)
        if voice == 0:
            weight *= 1.0 if k % 2 else 0.64
        if voice == 1:
            weight *= 1.46 if k in [3, 4, 5] else 0.93
        if voice == 2:
            weight *= 1.25 if k in [1, 2] else 0.58
        phase = p * k * (1 + 0.000032 * k * k) + 0.21 * k
        x += weight * np.sin(phase) * np.exp(-t * (k - 1) * [1.48, 2.3, 0.82][voice])
    x += 0.064 * noise(t, 1400, 6100) * np.exp(-t * 77)
    x += 0.07 * noise(t, 410, 2280) * np.exp(-t * 70)
    # Rounded, nasal midrange with a small pick edge.
    y = np.tanh(x * (1.72 + 0.43 * vel)) * gate
    return (y + 0.21 * filt(y, [575, 1490])) * np.exp(-t * [2.4, 4.0, 1.62][voice])


def horizon(note, length, vel, colour):
    # A moving filter over two slightly detuned saws and a soft pulse.
    # The envelope releases well before the next answer in the phrase.
    t = clock(length * unit + 0.59)
    f = hz(note + rng.uniform(-0.021, 0.021))
    phase = TAU * f * t
    y = np.zeros_like(t)
    for k in range(1, 14):
        damp = np.exp(-t * (k - 1) * [0.88, 0.9, 1.44][colour])
        h = np.sin(phase * k * 1.0035 + 0.55) + np.sin(phase * k * 0.9963 - 0.38)
        h += 0.62 * np.cos(phase * k * (1 + 0.00042 * k)) * np.sin(0.41 * np.pi * k)
        y += h * damp / (2.43 * k**0.91)
    y += 0.18 * np.sin(phase * 2 + 0.24 * np.sin(phase * 3))
    gate = shape(t, 0.014, length * unit, 0.067)
    return np.tanh(y * (1.025 + 0.35 * vel)) * gate * np.exp(-t * [0.82, 1.0, 1.24][colour])


def shimmer(tick, note, gain, pan):
    t = clock(0.27)
    p = TAU * hz(note) * t
    x = np.sin(p + 0.32 * np.sin(p * 1.997)) + 0.34 * np.sin(3.018 * p) + 0.19 * noise(t, 2400, 6700)
    y = filt(x * shape(t, 0.003, 0.026, 0.049), [1150, 6600])
    lay(mid, tick, y, gain, pan, 0.009)


def stab(note, length, width):
    t = clock(length * unit + 0.5)
    y = np.zeros_like(t)
    for cents in (-0.053, 0.046):
        p = TAU * hz(note + cents) * t + rng.uniform(-0.45, 0.45)
        for k in range(1, 10):
            h = np.sin(k * np.pi * width) * np.exp(-t * 1.77 * k) / k
            y += 0.57 * np.sin(k * p) * h
    return np.tanh(y) * shape(t, 0.022, length * unit, 0.074)


def kit(part):
    t = clock(0.5)
    if part == "kick":
        phase = TAU * (51.5 * t + 1.28 * (1 - np.exp(-t * 52)) + 0.24 * (1 - np.exp(-t * 421)))
        x = (np.sin(phase) + 0.15 * np.sin(2 * phase)) * np.exp(-t * 13.8)
        x += 0.11 * noise(t, 1250, 5250) * np.exp(-t * 402)
        return np.tanh(1.46 * x) * shape(t, 0.0009, 0.205, 0.048)
    if part == "rim":
        y = noise(t, 1520, 6730) * np.exp(-t * 28) * 0.47 + noise(t, 485, 2100) * np.exp(-t * 41) * 0.37
        for offset in (0.0064, 0.0124, 0.0198):
            u = np.maximum(0, t - offset)
            y += 0.32 * noise(t, 1230, 5500) * np.exp(-u * 174) * (1 - np.exp(-u * 4900))
        y += 0.64 * np.sin(TAU * (188 * t + 0.46 * (1 - np.exp(-85 * t)))) * np.exp(-t * 34)
        y += 0.21 * np.sin(371 * t * TAU) * np.exp(-t * 47)
        return filt(np.tanh(y) * shape(t, 0.0013, 0.17, 0.047), 5400, "lowpass")
    if part == "tock":
        y = noise(t, 490, 3080) * np.exp(-t * 62) * 0.47 + 0.5 * np.sin(t * TAU * 441) * np.exp(-t * 60)
        return y * shape(t, 0.00049, 0.09, 0.04)
    if part == "sand":
        return noise(t, 6060, 14600) * shape(t, 0.009, 0.038, 0.019) * np.exp(-t * 22)
    decay = 15 if part == "open" else 54
    y = noise(t, 6300, 14750) * 0.53 + noise(t, 8200, 10900) * 0.17
    for f in [4857, 6570, 7029, 8764, 9346, 12117]:
        y += 0.094 * np.sin(TAU * f * t) * np.exp(-t * 13)
    return y * np.exp(-t * decay) * shape(t, 0.00055, 0.135, 0.039)


def beat(bar, section, measure, kit_gain):
    b = bar * 16
    kicks = [(0, 6, 10), (0, 4, 8, 12), (0, 7, 10)][style]
    if section == "C" and style == 0:
        kicks = (0, 4, 8, 12)
    if style == 2 and section != "C":
        kicks = (0, 7, 11)
    if measure % 4 == 3 and style != 1:
        kicks = (0, 6, 9, 14)
    if section == "D":
        kicks = (0, 10) if measure < 6 else (0,)
    for pos in kicks:
        strength = 1 if pos % 4 == 0 else 0.75
        lay(drums, b + pos, kit("kick"), 0.646 * kit_gain * strength)
        start = at(b + pos)
        duck[start % len(duck)] = strength * kit_gain
    if section == "D" and measure < 4:
        return
    for pos in (4, 12):
        if section == "D" and pos == 4:
            continue
        if style == 2 and section in ("A", "D") and pos == 4:
            continue
        lay(
            drums,
            b + pos,
            kit("rim"),
            [0.19, 0.233, 0.157][style] * kit_gain,
            rng.uniform(-0.063, 0.063),
            0.009,
        )
        lay(drums, b + pos, kit("tock"), 0.083 * kit_gain, 0.15, 0.002)
    if measure % 4 == 3:
        lay(drums, b + 15, kit("rim"), 0.087 * kit_gain, -0.18, 0.003)
    for i in range(0, 16, 2):
        amp = 0.155 if i % 4 == 2 else 0.058
        if section == "D" and i % 4 == 0:
            continue
        part = "open" if i in (6, 14) and measure % 4 in (1, 3) else "hat"
        lay(
            drums,
            b + i,
            kit(part),
            amp * rng.uniform(0.8, 1.06) * kit_gain,
            0.18,
            rng.uniform(-0.004, 0.003),
        )
    for i in [3, 7, 11, 15]:
        if i == 15 and measure == 7:
            continue
        if style == 2 and measure % 2 == 0:
            continue
        lay(drums, b + i, kit("sand"), rng.uniform(0.031, 0.07) * kit_gain, -0.34, 0.005)
    if style == 1:
        for i in [5, 10, 14]:
            lay(drums, b + i, kit("tock"), 0.087 * kit_gain, -0.25, 0.006)


def guitar(pos, line, strength, voice):
    for i, (start, pitch, dur, v) in enumerate(line):
        drift = rng.uniform(-0.006, 0.008)
        x = horizon(pitch, dur, v, voice) * [0.81, 0.32, 0.6][voice]
        x += wire(pitch, dur, v, voice) * [0.24, 0.75, 0.49][voice]
        lay(lead, pos + start, x, v * strength, 0.035, drift)
        if i in (2, 3, 6):
            lay(
                lead,
                pos + start,
                wire(pitch + 12, dur * 0.82, v, voice),
                v * strength * 0.16,
                -0.24,
                drift + 0.014,
            )


def section_bar(bar):
    measure = bar % 8
    block = bar // 8
    section = SECTIONS[style][block]
    harmonic = CHANGES[style]["ABCD".index(section)][measure]
    root, keys = CHORDS[harmonic]
    pos = bar * 16
    dynamic = {"A": 0.87, "B": 0.9, "C": 1.0, "D": 0.63}[section]
    if style == 0:
        dynamic *= 0.94
    if style == 2:
        dynamic *= 0.91
    beat(bar, section, measure, dynamic)
    # Elastic bass answer, with an occasional pickup just before the downbeat.
    for i, (n, interval, duration, velocity) in enumerate(BASS[style][measure % 2]):
        if section == "D" and i > 1:
            continue
        if measure == 7 and n >= 13:
            continue
        key = root + interval
        if style == 0 and section in ("A", "D") and measure % 2 == 0:
            if i == 0:
                duration += 1.36
            if interval == 12 and measure in [0, 4]:
                continue
        if style == 2 and section != "C":
            if i == 1:
                continue
            if i == 0:
                duration += 1.8
        if n > 9 and measure in [2, 6] and interval == 7:
            key -= 2
        y = bass(key, duration if section != "D" else duration * 1.6, velocity, -0.102 if i == 1 else 0)
        lay(low, pos + n, y, 0.385, 0, 0.005)
    # Syncopated short voicings. The lead has a separate pocket.
    starts = [[0.03, 7.92], [2, 10, 13], [0.02, 6.07, 12.05]][style]
    if section == "D":
        starts = [0.05]
    if section == "B" and measure % 2 == 1:
        starts = [0.05, 9.0, 12.0]
    for j, start in enumerate(starts):
        length = 5.3 if section == "D" else [4.93, 1.29, 3.25][style] if j == 0 else 1.65
        for k, key in enumerate(keys):
            if k == 1 and j > 0:
                continue
            y = stab(key, length, rng.uniform(0.18, 0.37))
            pan = [-0.54, 0.38, -0.24, 0.55][k]
            lay(
                mid,
                pos + start,
                y,
                [0.127, 0.106, 0.114][style] * (1 if j == 0 else 0.79),
                pan,
                k * 0.007,
            )
    # Off-beat, gated octave accents make the music breathe between statements.
    if section != "D":
        for j, k in enumerate([2, 0, 3, 2]):
            if (j + measure) % 4 == 2:
                continue
            shimmer(
                pos + [[3, 6, 11, 14], [1, 5, 9, 13], [2, 5, 8, 13]][style][j],
                keys[k] + 12,
                0.054 if measure in (2, 3, 6, 7) else 0.027,
                (-1) ** j * 0.48,
            )
    if style == 0 and measure in (2, 3, 6, 7) and block % 3 != 2:
        for j, key in enumerate(keys[1:]):
            y = horizon(key + 12, [2.1, 3.8, 4.1][j], 0.48, 2)
            lay(mid, pos + [3, 5, 11][j], y, [0.029, 0.039, 0.025][j], [-0.4, 0.4, -0.23][j], 0.019)
    if style == 2 and measure % 2 == 1:
        for i, k in enumerate([1, 0, 1, 2, 1, 0]):
            lay(
                mid,
                pos + [0, 3, 6, 8, 11, 14][i],
                horizon(keys[k], 1.53, 0.61, 2),
                0.08,
                (-1) ** i * 0.36,
            )
    if section in ("B", "C") and measure in (2, 3, 6, 7):
        for j, k in enumerate([1, 3, 2]):
            lay(mid, pos + [3, 7, 10][j], wire(keys[k], 1.3, 0.59, 1), 0.115, -0.38, 0.009)
    if section == "D":
        if measure == 4:
            guitar(pos, ANSWERS[style][:4], 0.16, 2)
    elif measure in (0, 4):
        if measure == 0 or section == "C":
            notes = HEAD[style] if section != "B" else ANSWERS[style]
            if block in (2, 7) and measure == 4:
                notes = notes[:4]
            guitar(pos, notes, [0.174, 0.187, 0.178][style], style)
        elif section == "A" and block != 2:
            guitar(pos, ANSWERS[style][0:4], 0.143, style)
    elif measure == 6 and section == "B":
        guitar(pos, HEAD[style][:3], 0.175, style)


def delay(bus, seconds):
    return np.roll(bus, round(seconds * RATE), axis=0)


def master():
    # Tempo effects are circular. No PCM interpolation or fades at the seam.
    for ch in range(2):
        mid[:, ch] += delay(filt(mid[:, 1 - ch], [580, 6200]), 0.017 + ch * 0.008) * 0.22
    short = filt(lead, [490, 4320])
    centre = lead.copy()
    for seconds, g in [
        (0.014, 0.18),
        (0.032, 0.096),
        (0.065, 0.068),
        (unit * 3, 0.175),
        (unit * 6, 0.066),
    ]:
        centre += delay(short[:, ::-1], seconds) * g
    # Short mixed drum room, completely dry bass.
    # Compact stereo room from sparse early reflections. No broad pad or long tails.
    air = filt(drums, [580, 8200])
    for ch in range(2):
        t = clock(0.56)
        ir = noise(t, 680, 7900) * np.exp(-t * 11.0) * (1 - np.exp(-t * 65))
        ir[: round(RATE * 0.011)] = 0
        ir *= 0.271 / np.linalg.norm(ir)
        y = signal.oaconvolve(short[:, ch] + 0.39 * air[:, ch] + 0.45 * mid[:, ch], ir)
        centre[:, ch] += y[: len(lead)]
        centre[: len(y) - len(lead), ch] += y[len(lead) :]
    for n in range(6):
        drums[:] += delay(air[:, ::-1], rng.uniform(0.012, 0.065)) * 0.032
    # Partial sidechain whenever the kick lands. No pumping on rests.
    t = clock(0.4)
    shape_ = np.exp(-t * 18) * (1 - np.exp(-t * 1380))
    y = signal.oaconvolve(duck, shape_)
    y[: len(shape_) - 1] += y[len(duck) :]
    pump = y[: len(duck), None]
    return drums + low * (1 - 0.46 * pump) + (mid + centre) * (1 - 0.18 * pump)


def make(number, bars):
    global style, rng, unit, low, mid, lead, drums, duck
    style = number
    rng = np.random.default_rng(6250 + number)
    unit = 15 / TEMPO[number]
    n = round(unit * bars * 16 * RATE)
    drums = np.zeros((n, 2), "f")
    low = np.zeros_like(drums)
    mid = np.zeros_like(drums)
    lead = np.zeros_like(drums)
    duck = np.zeros(n, "f")
    for bar in range(bars):
        section_bar(bar)
    mix = master()
    mix = np.tanh(mix * 0.98)
    mix *= 0.137 / np.sqrt(np.mean(mix**2))
    peak = abs(mix).max()
    print(NAMES[style], n, peak, abs(mix[0] - mix[-1]).max(), flush=True)
    # Cut on a sustained part of the last beat. A nearly silent point
    # minimises the derivative too, but can leave a hole at the Ogg wrap.
    music = mix * min(1, 0.83 / peak)

    def seam_cost(offset):
        area = music[-offset - 384 : -offset + 384]
        level = np.sqrt(np.mean(area.reshape(-1, 128, 2) ** 2, axis=(1, 2))).min()
        slope = np.linalg.norm(np.diff(area, axis=0), axis=1).max()
        return slope + 2 * max(0, 0.022 - level)

    shift = min(range(1100, round(RATE * unit * 3), 55), key=seam_cost)
    return np.roll(music, shift, axis=0)


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(exist_ok=True, parents=True)
    for track in range(3):
        song = make(track, 8 if "--sketch" in sys.argv else 64)
        sf.write(out / (NAMES[track] + ".wav"), song, RATE, subtype="PCM_24")
