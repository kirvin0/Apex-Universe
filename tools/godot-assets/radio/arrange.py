"""Offline MOTERRAIN station sessions. See README.md for rendering commands."""

import argparse
import hashlib
import json
from functools import lru_cache
from pathlib import Path
from urllib.request import urlopen

import numpy as np
import soundfile as sf
from scipy import signal

from charts import SONGS

SR = 44100
TAU = 2 * np.pi


def n(seconds):
    return round(SR * seconds)


def time(seconds):
    return np.arange(n(seconds), dtype="f") / SR


def hz(note):
    return 440 * 2 ** ((note - 69) / 12)


def bp(x, lo, hi):
    return signal.sosfilt(
        signal.butter(2, [lo, hi], fs=SR, btype="bandpass", output="sos"), x, axis=0
    ).astype("f")


def rms(y):
    return np.sqrt(np.mean(y * y)) + 0.0000001


def sources(folder, fetch):
    for item in json.loads(Path(__file__).with_name("sources.json").read_text()):
        path = folder / item["file"]
        if not path.exists() and fetch:
            with urlopen(item["url"], timeout=60) as f:
                path.write_bytes(f.read())
        if hashlib.sha256(path.read_bytes()).hexdigest() != item["sha256"]:
            raise ValueError(f"Check sample: {path.name}")


@lru_cache(maxsize=64)
def sample(name):
    y, sr = sf.read(raw / (name + ".wav"), frames=3 * 48000, always_2d=True, dtype="float32")
    y = y.mean(axis=1)
    if sr != SR:
        y = signal.resample_poly(y, SR, sr)
    cut = max(0, int(np.argmax(abs(y) > 0.035 * abs(y).max())) - n(0.0015))
    return y[cut:]


@lru_cache(maxsize=160)
def voice(inst, note):
    rng = np.random.default_rng(411 * note + sum(map(ord, inst)))
    if inst in ("piano", "sax", "vibe"):
        transpose = 0 if inst == "piano" else 12
        nearest = min(
            (int(f.stem[len(inst) :]) for f in raw.glob(inst + "*.wav")),
            key=lambda p: (abs(note - p - transpose), p),
        )
        x = sample(inst + str(nearest))
        speed = 2 ** ((note - nearest - transpose) / 12)
        y = np.interp(np.arange(0, len(x) - 1, speed), np.arange(len(x)), x).astype("f")
        y = bp(y, 85, 6100 if inst != "sax" else 4300)
    else:
        t = time(2.85 if inst in ("pad", "ep") else 1.65)
        p = TAU * hz(note) * t
        if inst in ("wood", "bass", "sub", "drive", "buzz"):
            p += 0.26 * (1 - np.exp(-65 * t))
            y = np.sin(p) + 0.31 * np.sin(p * 2) + 0.18 * np.sin(p * 3)
            if inst == "wood":
                y += np.exp(-7 * t) * (
                    0.32 * np.sin(p * 4.012) + 0.23 * np.sin(6.018 * p) + 0.11 * np.sin(8.06 * p)
                )
                y += bp(rng.standard_normal(len(t)), 310, 2160) * np.exp(-34 * t) * 1.34
                y *= np.exp(-2.51 * t)
            if inst in ("buzz", "drive"):
                y += 0.57 * np.sin(
                    2.007 * p + 1.6 * np.sin(p * 2) * np.exp(-t * 7)
                ) + 0.22 * np.sin(4.022 * p)
                y = np.tanh(y * 1.72) + 0.28 * np.sin(p * 0.994)
            if inst == "sub":
                y = np.sin(p + 0.32 * np.sin(p)) + 0.14 * np.sin(3 * p)
            y *= np.exp(-0.75 * t)
        elif inst == "ep":
            y = np.sin(p + 0.83 * np.sin(2 * p) * np.exp(-5 * t)) + 0.29 * np.sin(p * 2.002 + 0.24)
            y += 0.39 * np.sin(p * 5.012) * np.exp(-8 * t) + 0.089 * np.sin(p * 11.058) * np.exp(
                -34 * t
            )
            y *= np.exp(-1.11 * t) * (1 + 0.091 * np.sin(30 * t))
        elif inst == "flute":
            y = np.sin(p + 0.21 * np.sin(29 * t) + 0.18 * np.sin(p)) + 0.11 * np.sin(p * 3)
            y += bp(rng.standard_normal(len(t)), 1300, 3600) * 0.26
            y *= 1 - np.exp(-64 * t)
        elif inst in ("guitar", "fuzz"):
            y = np.zeros_like(t)
            p += 0.095 * np.sin(29 * t) + 0.31 * (1 - np.exp(-15 * t))
            for h in range(1, 13):
                y += (
                    (np.sin(2.44 * h) / h**0.87)
                    * np.sin(p * h * (1 + 0.000037 * h * h))
                    * np.exp(-h * t)
                )
            y += bp(rng.standard_normal(len(t)), 1180, 5800) * np.exp(-81 * t) * 0.46
            if inst == "fuzz":
                y = bp(np.tanh((y + 0.34 * np.sin(0.501 * p)) * 4.3), 138, 4340)
        else:
            y = np.zeros_like(t)
            for detune in [0.994, 1.005, 1.0]:
                for k in range(1, 10):
                    gain = (np.cos(k * 0.9) if inst == "pulse" else 1.0) / k**1.16
                    y += (
                        gain
                        * np.sin(p * detune * k + rng.uniform(-0.41, 0.41))
                        * np.exp(-t * k * (0.19 if inst in ("pad", "saw") else 1.7))
                    )
            if inst == "pluck":
                y = np.tanh(y * 0.6) * np.exp(-t * 4.4) + np.sin(2.01 * p) * np.exp(-t * 12)
            if inst == "pulse":
                y = np.tanh(y * 0.77) * np.exp(-2.22 * t)
            if inst == "pad":
                y = bp(y, 141, 2450) * (1 - np.exp(-19 * t))
    x = y / (rms(y[: n(0.2)]) * 3.1)
    return np.tanh(x).astype("f")


@lru_cache(maxsize=96)
def drum(part, style):
    rng = np.random.default_rng(1000 + style)
    if part == "kick":
        t = time(0.49)
        low = [57, 62, 53, 60, 54, 49, 53, 52, 55, 50, 53, 56, 48, 57, 51][style]
        p = TAU * (low * t + 1.05 * (1 - np.exp(-56 * t)) + 0.21 * (1 - np.exp(-333 * t)))
        y = (np.sin(p) + 0.15 * np.sin(2 * p)) * np.exp(-t * (16.9 if style < 5 else 12.8))
        y += 0.67 * bp(rng.standard_normal(len(t)), 1600, 4060) * np.exp(-t * 281)
        return np.tanh(y * 1.55) * (1 - np.exp(-t * 2500))
    if part == "brush":
        t = time(0.32)
        y = bp(rng.standard_normal(len(t)), 1580, 9200) * (1 - np.exp(-t * 16)) * np.exp(-t * 11)
    else:
        y = sample(part)
        speed = [
            1,
            1.02,
            0.92,
            1.14,
            1,
            0.81,
            0.94,
            0.76,
            0.98,
            0.91,
            0.94,
            0.88,
            0.84,
            1.04,
            0.92,
        ][style]
        y = np.interp(np.arange(0, len(y) - 1, speed), np.arange(len(y)), y)
        y = bp(y, 175 if part in ("snare", "rim") else 1020, 10200 if style < 10 else 15000)
        if part in ("snare", "rim"):
            t = np.arange(len(y), dtype="f") / SR
            y = y / (rms(y[: n(0.07)]) + 0.0001)
            y += np.sin(TAU * (191 * t + 0.55 * (1 - np.exp(-t * 59)))) * np.exp(-t * 30) * 1.83
            if style >= 10:
                y += bp(rng.standard_normal(len(t)), 1160, 5860) * np.exp(-t * 23) * 4
    y = y[: n({"ride": 1.32, "crash": 2.65, "bell": 0.84, "open": 0.52}.get(part, 0.4))]
    y = np.tanh(y * 0.26 / rms(y[: n(0.088)]))
    y[-n(0.052) :] *= np.linspace(1, 0, n(0.052))
    return y.astype("f")


CHORDS = {
    "m": [0, 3, 7, 10, 14],
    "M": [0, 4, 7, 11, 14],
    "d": [0, 4, 7, 10, 14],
    "a": [0, 4, 10, 13],
    "o": [0, 3, 6, 9],
    "h": [0, 3, 6, 10],
    "s": [0, 5, 7, 10, 14],
    "p": [0, 7, 12],
}


def harmony(root, s):
    key = root + int(s[:-1])
    chord = CHORDS[s[-1]]
    bass = 31 + (key - 31) % 12
    return bass, chord, sorted(49 + (key + i - 49) % 12 for i in chord[1:])


class Session:
    def __init__(self, id, short):
        self.id = id
        self.song = SONGS[id]
        self.genre = id // 5
        self.rng = np.random.default_rng(7188 + id)
        self.unit = 15 / self.song.bpm
        self.form = "A" if short else self.song.form
        self.bars = 8 * len(self.form)
        self.mix = np.zeros((n(self.unit * self.bars * 16 + 3.3), 2), "f")
        self.room = np.zeros(len(self.mix), "f")
        self.chords = []
        for section in self.form:
            pattern = self.song.bridge if section in "BC" else self.song.verse
            self.chords.extend(harmony(self.song.root, q) for q in pattern.split())
        self.chords.append(self.chords[0])

    def add(self, pos, x, amp, pan=0, send=0.12, late=0):
        timing = (
            self.song.swing
            if int(pos) % 4 == 2
            else (self.song.swing * 0.44 if int(pos) % 2 else 0)
        )
        offset = n((pos + timing) * self.unit + late + 0.035)
        last = min(len(self.mix), offset + len(x))
        if last <= offset:
            return
        x = x[: last - offset] * amp
        self.mix[offset:last, 0] += x * (1 - pan)
        self.mix[offset:last, 1] += x * (1 + pan)
        if send:
            self.room[offset:last] += x * send

    def note(self, inst, pos, pitch, length, level, pan=0, echo=False, late=0):
        bass = inst in ["wood", "bass", "drive", "sub", "buzz"]
        duration = self.unit * length
        tail = 0.036 if bass else (0.058 if inst in ["pulse", "stab", "sax"] else 0.151)
        x = voice(inst, pitch)[: n(duration + tail * 4)].copy()
        a = n(0.002 if inst != "saw" else 0.011)
        x[:a] *= np.linspace(0, 1, a)
        end = x[n(duration) :]
        if len(end):
            end *= np.exp(np.linspace(0, -5, len(end)))
        x[-n(0.012) :] *= np.linspace(1, 0, n(0.012))
        jitter = self.rng.normal(0, [0.007, 0.005, 0.0013][self.genre])
        self.add(
            pos, x, level * self.rng.uniform(0.94, 1.04), pan, 0 if bass else 0.22, late + jitter
        )
        if echo:
            self.add(pos + 3, x, level * 0.153, -pan + 0.28, 0.08)
            self.add(pos + 6, x, level * 0.067, pan - 0.28, 0.06)

    def kit(self, bar, section, j):
        p = bar * 16
        g = self.song.groove
        level = {"I": 0.68, "D": 0.52, "H": 1.07, "O": 0.84}.get(section, 1.0)

        def hit(kind, beats, gain, pan=0):
            for i, b in enumerate(beats):
                v = gain if isinstance(gain, (float, int)) else gain[i % len(gain)]
                delay = (
                    0.011 if self.genre == 1 and kind in ["snare", "rim"] else 0
                ) + self.rng.normal(0, [0.006, 0.004, 0.0015][self.genre])
                self.add(
                    p + b,
                    drum(kind, self.id),
                    v
                    * level
                    * self.rng.uniform(0.91, 1.045)
                    * {
                        "ride": 0.62,
                        "pedal": 0.63,
                        "bell": 0.55,
                        "shake": 0.42,
                        "hat": 0.70,
                        "open": 0.6,
                        "snare": 0.79 if self.genre == 1 else 1,
                        "rim": 0.87,
                    }.get(kind, 1),
                    pan,
                    0 if kind == "kick" else 0.185,
                    delay,
                )

        if section == "D" and j < 4:
            hit("shake", [2, 10], 0.041, 0.36)
            return
        if self.genre == 0:
            swing = g in ("walk", "swing", "brush")
            if swing:
                hit("ride", [0, 4, 6, 8, 12, 14], [0.087, 0.119, 0.052], 0.36)
                hit("pedal", [4, 12], 0.108, -0.3)
                hit("kick", [0, 8], [0.185, 0.112])
                hit("brush", [0, 4, 8, 12], [0.064, 0.115], -0.24)
                if j % 2:
                    hit("snare", [6, 12, 15], [0.06, 0.124, 0.049])
            elif g == "bossa":
                hit("shake", range(0, 16, 2), [0.068, 0.107], 0.29)
                hit("rim", [0, 6, 12] if j % 2 == 0 else [4, 10], 0.14, -0.2)
                hit("kick", [0, 6, 8, 14], [0.22, 0.114])
                hit("hat", [2, 6, 10, 14], 0.053, -0.32)
            else:
                hit("hat", range(0, 16, 2), [0.126, 0.063, 0.107, 0.079], 0.26)
                hit("kick", [0, 3, 9, 10] if j % 2 else [0, 6, 10], 0.36)
                hit("snare", [4, 12], 0.232, -0.13)
                hit("rim", [7, 15], 0.063)
            if j == 0 and bar:
                hit("bell", [0], 0.062, 0.24)
        elif self.genre == 1:
            kick = [[0, 7, 10], [0, 3, 9, 14], [0, 6, 9], [0, 5, 8, 11], [0, 3, 10]][self.id % 5]
            hit("kick", kick + ([15] if j in [1, 5] else []), [0.46, 0.325, 0.404, 0.22])
            hit("rim" if g in ("sway", "rim") else "snare", [4, 12], 0.34, -0.113)
            hit("hat", range(0, 16, 2), [0.102, 0.155, 0.066, 0.136], 0.31)
            if j % 2:
                hit("shake", [3, 10, 14], 0.075, -0.33)
            if j in (3, 7):
                hit("snare", [10, 15], [0.087, 0.12])
        else:
            pattern = {"breaks": [0, 3, 7, 10], "dnb": [0, 10]}.get(g, [0, 4, 8, 12])
            hit("kick", pattern, 0.68)
            hit("snare", [4, 12], 0.416)
            hit("hat", range(0, 16, 2), [0.087, 0.134], 0.36)
            if g in ("dnb", "breaks"):
                hit("snare", [2, 7, 9, 15], [0.063, 0.17, 0.08, 0.105], -0.16)
                hit("hat", [3, 5, 11, 13], 0.073, -0.24)
            if section not in ("I", "D"):
                hit("open", [2, 6, 10, 14] if g not in ["dnb", "breaks"] else [6, 14], 0.105, -0.24)
                hit("shake", range(1, 16, 2), [0.066, 0.093], 0.18)
            if j == 0 and bar:
                hit("crash", [0], 0.136, 0.3)
            if j == 7 and section not in "O":
                hit("snare", [10, 13, 14, 15], [0.13, 0.14, 0.205, 0.28])

    def rhythm(self, bar, section, j):
        p = bar * 16
        g = self.song.groove
        root, chord, comp = self.chords[bar]
        target = self.chords[bar + 1][0]
        if target - root > 6:
            target -= 12
        if target - root < -6:
            target += 12
        intro = section == "I" and j < 4
        thin = section == "D" or intro
        if self.genre == 0:
            inst = "wood" if g != "pocket" else "bass"
            if g in ("swing", "walk"):
                steps = [
                    (0, 0, 3.54),
                    (4, chord[1], 3.24),
                    (8, chord[2], 3.4),
                    (12, target - root + (-1 if j % 2 else 1), 3.29),
                ]
            elif g == "bossa":
                steps = [(0, 0, 5.3), (6, 7, 1.51), (8, 7, 4.7), (14, 0, 1.35)]
            elif g == "brush":
                steps = [(0, 0, 6.45), (8, 7, 4.3), (14, target - root - 1, 1.26)]
            else:
                steps = [(0, 0, 2.4), (3, 12, 1.43), (7, 7, 2.7), (11, 10, 1.53), (14, 0, 1.57)]
            level = 0.36
        elif self.genre == 1:
            inst = "sub" if g in ("dust", "lazy", "broken") else "bass"
            beats = [[0, 7, 10], [0, 6, 9, 14], [0, 6, 10], [0, 3, 7, 11], [0, 9, 14]][self.id % 5]
            steps = [
                (v, [0, 7, 0, 12][k], min(7.5, (beats + [16])[k + 1] - v - 0.81))
                for k, v in enumerate(beats)
            ]
            level = 0.34
        else:
            inst = "buzz" if g in ("breaks", "dnb") else "drive"
            steps = {
                "house": [(2, 0, 1.76), (6, 0, 1.72), (9, 12, 0.76), (10, 0, 1.58), (14, 7, 1.6)],
                "tech": [(q, 0 if q % 3 else 12, 0.83) for q in range(1, 16) if q % 4],
                "dnb": [(0, 0, 5.6), (6, 12, 1.41), (8, 7, 1.71), (10, 0, 5.12)],
                "breaks": [
                    (0, 0, 2.5),
                    (3, 0, 2.6),
                    (6, 7, 1.27),
                    (8, 12, 2.67),
                    (11, 7, 1.71),
                    (14, 0, 1.78),
                ],
                "electro": [
                    (q, 0 if q % 8 == 0 else 12 if q % 4 == 0 else 7, 1.62) for q in range(0, 16, 2)
                ],
            }[g]
            level = 0.334
        for k, (pos, interval, duration) in enumerate(steps):
            if thin and k:
                continue
            if intro and j < 2 and self.genre:
                continue
            self.note(
                inst,
                p + pos,
                root + interval,
                duration,
                level * (1 if k == 0 else 0.83) * (0.74 if thin else 1),
            )
        keys = self.song.keys
        if self.genre == 0:
            rhythms = [
                [(0, 4), (6, 2.4), (12, 3.4)],
                [(2, 3.8), (10, 2.1)],
                [(0, 6.5), (10, 3.45)],
                [(4, 1.45), (6, 2.5), (14, 1.32)],
            ]
            accents = (
                rhythms[(self.id + j) % 4]
                if g != "bossa"
                else [(0, 2), (3, 2), (6, 3), (10, 2), (13, 2)]
            )
        elif self.genre == 1:
            accents = [(0, 9.3), (11, 3.52)] if j % 2 == 0 else [(1, 5.3), (7, 6.7)]
            if g == "broken":
                accents = [(0, 14.4)]
        elif keys == "pad":
            accents = [(0, 15)]
        else:
            accents = (
                [(2, 1.4), (6, 1.44), (10, 1.63), (14, 1.25)]
                if j % 2
                else [(0, 2.1), (3, 1.66), (6, 3.18), (12, 2)]
            )
        if thin or section == "O" and j > 5:
            accents = [(0, 10.4)]
        if len(comp) < 3:
            comp.append(comp[0] + 12)
        for pos, duration in accents:
            for k, tone in enumerate(comp):
                note = tone + 12 if (j in (2, 5) and k == 0) else tone
                self.note(
                    keys,
                    p + pos,
                    note,
                    duration,
                    [0.098, 0.131, 0.086][self.genre],
                    -0.42 + 0.192 * k,
                    late=0.004 * k,
                )
        if self.genre == 2 and section in "HBAC" and g != "tech":
            for k in range(4):
                self.note(
                    "pluck",
                    p + 2 + k * 4,
                    comp[(bar + k) % len(comp)] + 12,
                    1.81,
                    0.074,
                    0.47 if k % 2 else -0.44,
                    True,
                )

    def theme(self, bar, section, j):
        p = bar * 16
        song = self.song
        solo = section == "C" or section == "B" and j >= 4
        if section == "I" and j < 4 or section == "O" and j > 3:
            return
        if section == "D" and j not in (2, 6):
            return
        if solo:
            for q in range(2):
                root, chord, _ = self.chords[bar + q]
                ticks = (
                    [0, 2, 6, 8, 10, 14],
                    [2, 4, 6, 10, 12],
                    [0, 3, 6, 9, 12, 15],
                    [0, 4, 10, 12],
                )[self.rng.integers(4)]
                inst = [
                    "piano",
                    "guitar",
                    "ep",
                    "sax",
                    "vibe",
                    "piano",
                    "vibe",
                    "guitar",
                    "ep",
                    "flute",
                    "pulse",
                    "fuzz",
                    "pluck",
                    "saw",
                    "pluck",
                ][self.id]
                for i, beat in enumerate(ticks):
                    note = root + 24 + chord[(j + q + i * (1 if q == 0 else -1)) % len(chord)]
                    if note < 59:
                        note += 12
                    self.note(
                        inst,
                        p + q * 16 + beat,
                        note,
                        1.64 if i + 1 < len(ticks) else 3.2,
                        0.201,
                        0.106,
                        True,
                    )
            return
        line = song.call if j % 4 == 0 else song.reply
        if section == "B":
            line = song.reply if j == 0 else song.call
        inst = song.lead if section != "D" else ["piano", "ep", "pluck"][self.genre]
        gain = [0.217, 0.206, 0.238][self.genre]
        for k, (pos, pitch) in enumerate(line):
            if section == "I" and k > 3:
                break
            gap = (line[k + 1][0] if k + 1 < len(line) else 32) - pos
            length = gap * ([0.79, 0.65, 0.86, 0.54][(k + bar // 2) % 4])
            note = song.root + pitch
            if section == "B" or (j >= 4 and k % 2 == 0) or (gap >= 5 and self.genre != 2):
                root, chord, _ = self.chords[bar + pos // 16]
                note = min(
                    (root + 12 * m + i for i in chord for m in (1, 2, 3)),
                    key=lambda n: abs(n - note),
                )
            if j >= 4 and k == len(line) - 1:
                note = song.root + 12
                length = gap * 0.94
            self.note(inst, p + pos, note, length, gain * (0.81 if k % 3 == 1 else 1), 0.084, True)
            if section == "H" and k % 2 == 0:
                self.note(
                    "ep" if self.genre < 2 else "saw",
                    p + pos,
                    note + (-12 if note >= 67 else 12),
                    length,
                    0.078,
                    -0.23,
                )

    def finish(self):
        for bar in range(self.bars):
            j = bar % 8
            section = self.form[bar // 8]
            if bar == self.bars - 1 and section == "O":
                root, _, notes = self.chords[0]
                self.note(["wood", "sub", "bass"][self.genre], bar * 16, root, 7, 0.32)
                for k, nn in enumerate(notes):
                    self.note(
                        self.song.keys, bar * 16, nn, 9, 0.129, -0.35 + 0.19 * k, late=0.014 * k
                    )
                self.note(self.song.lead, bar * 16, self.song.root + 12, 6, 0.16, 0.1, True)
                self.add(bar * 16, drum("crash", self.id), 0.089)
                break
            self.kit(bar, section, j)
            self.rhythm(bar, section, j)
            if not j % 2:
                self.theme(bar, section, j)
        t = time([0.73, 0.46, 0.39][self.genre])
        for c in range(2):
            ir = (
                bp(self.rng.standard_normal(len(t)), 290, 6600)
                * np.exp(-5.4 * t / t[-1])
                * (1 - np.exp(-122 * t))
            )
            ir[: n(0.012)] = 0
            ir /= np.linalg.norm(ir)
            self.mix[:, c] += signal.oaconvolve(self.room, ir)[: len(self.mix)] * 0.72
        if self.genre == 1:
            # Stereo tape hiss and common low-rate pitch drift, continuous across beats.
            t = time(len(self.mix) / SR)
            drift = SR * (0.00051 * np.sin(TAU * 0.69 * t) + 0.000096 * np.sin(TAU * 4.3 * t))
            grid = np.arange(len(t))
            idx = grid + drift
            for c in range(2):
                self.mix[:, c] = np.interp(idx, grid, self.mix[:, c])
                self.mix[:, c] += self.rng.standard_normal(len(t), dtype="f") * 0.0026
            self.mix = bp(self.mix, 35, [7100, 8830, 5450, 8100, 6630][self.id % 5])
        self.mix = np.tanh(self.mix[: n(16 * self.unit * self.bars + 0.34)] * 1.03)
        self.mix[: n(0.03)] *= np.linspace(0, 1, n(0.03))[:, None]
        self.mix[-n(1.47) :] *= np.linspace(1, 0, n(1.47))[:, None]
        return self.mix * 0.89


if __name__ == "__main__":
    args = argparse.ArgumentParser()
    args.add_argument("work", type=Path)
    args.add_argument("tracks", nargs="*", type=int)
    args.add_argument("--fetch", action="store_true")
    args.add_argument("--excerpt", action="store_true")
    opt = args.parse_args()
    raw = opt.work / "raw"
    folder = opt.work / ("clips" if opt.excerpt else "waves")
    for f in [raw, folder]:
        f.mkdir(parents=True, exist_ok=True)
    sources(raw, opt.fetch)
    for num in opt.tracks or range(1, 16):
        song = Session(num - 1, opt.excerpt)
        x = song.finish()
        sf.write(folder / f"{num:02}.wav", x, SR, subtype="PCM_24")
        print(num, song.song.title, len(x) / SR, rms(x), flush=True)
        del x, song
