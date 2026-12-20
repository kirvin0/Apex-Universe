"""Render the MOTERRAIN interface Foley bank. Usage: python switches.py audio_dir"""

import sys
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy import signal

SR = 44100
rng = np.random.default_rng(5914)


def contact(f, weight, bite, hardness):
    # A damped keycap, rubber stop and brushed lever. Frequencies are body
    # resonances rather than sustained UI tones. 0.6 ms attack avoids DC edges.
    t = np.arange(int(SR * 0.19)) / SR
    y = np.zeros_like(t)
    for k, r, w in [
        (1, 0.022, 0.78),
        (1.54, 0.014, 0.39),
        (2.72, 0.013, 0.21),
        (4.11, 0.009, 0.15),
        (5.4, 0.006, 0.11),
        (8.2, 0.008, 0.075),
    ]:
        phi = 2 * np.pi * k * f * (t + 0.0016 * (1 - np.exp(-112 * t)))
        y += w * np.sin(phi + rng.uniform(-0.3, 0.3)) * np.exp(-t / (r * weight * 0.71))

    def grain(a, b, d):
        v = signal.sosfilt(
            signal.butter(2, [a, b], btype="bandpass", fs=SR, output="sos"), rng.normal(size=len(t))
        )
        return v / v.std() * np.exp(-t / d)

    y += (
        1.46
        * bite
        * (
            grain(950 * hardness, 3400 * hardness, 0.0041) * 0.52
            + grain(3400, 8400, 0.0039) * 0.35
            + grain(240, 1100, 0.0115) * 0.49
        )
    )
    return y * (1 - np.exp(-t / 0.00035)) * np.clip((t[-1] - t) / 0.012, 0, 1)


def key(name, peak, parts, overtones=()):
    dry = np.zeros(int(SR * 0.55))

    def add(ms, wave, gain):
        start = int(ms * SR / 1000)
        dry[start : start + len(wave)] += wave * gain

    for ms, hz, weight, bite, hardness, gain in parts:
        add(ms, contact(hz, weight, bite, hardness), gain)
    for ms, hz, g in overtones:
        t = np.arange(int(SR * 0.41)) / SR
        add(
            ms,
            (np.sin(2 * np.pi * hz * t) + 0.18 * np.sin(2 * np.pi * hz * 2.008 * t))
            * np.exp(-t / 0.049)
            * (1 - np.exp(-t / 0.009)),
            g * 0.78,
        )
    room = dry.copy()
    for ms, amount in [(8, 0.082), (13, 0.063), (28, 0.041), (42, 0.021)]:
        room += amount * np.roll(dry, int(ms * SR / 1000))
    y = signal.sosfilt(signal.butter(2, [75, 9700], btype="bandpass", fs=SR, output="sos"), room)
    y = np.tanh(y * 0.82)
    y *= 10 ** (peak / 20) / max(abs(y))
    y = y[: np.nonzero(abs(y) > 0.00008)[0][-1] + 620]
    y[-510:] *= np.linspace(1, 0, 510)
    sf.write(out / (name + ".wav"), y, SR, subtype="PCM_16")
    return y


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(exist_ok=True, parents=True)
    sequence = [
        key(
            "press",
            -10,
            [
                (0, 240, 0.83, 0.68, 0.94, 0.75),
                (10, 148, 1.02, 0.37, 0.81, 0.62),
                (39, 368, 0.43, 0.63, 1.06, 0.21),
            ],
        ),
        key(
            "page",
            -11,
            [
                (0, 326, 0.78, 0.62, 0.92, 0.72),
                (10, 218, 0.88, 0.59, 1.1, 0.69),
                (24, 397, 0.4, 0.38, 0.9, 0.18),
            ],
        ),
        key(
            "back",
            -10,
            [(0, 300, 0.68, 0.41, 0.8, 0.39), (26, 161, 1.28, 0.55, 0.72, 0.92)],
            [(18, 293.66, 0.102)],
        ),
        key(
            "accept",
            -9,
            [(0, 170, 1.31, 0.53, 0.73, 0.96), (14, 408, 0.86, 0.54, 1.27, 0.48)],
            [(12, 440, 0.145), (48, 659.25, 0.089)],
        ),
        key(
            "engage",
            -11,
            [
                (0, 224, 0.8, 0.47, 0.74, 0.66),
                (19, 374, 0.79, 0.73, 1.16, 0.85),
                (26, 526, 0.42, 0.49, 1.45, 0.29),
            ],
        ),
        key("release", -11, [(0, 362, 0.64, 0.77, 1.3, 0.5), (18, 192, 0.94, 0.55, 0.78, 0.82)]),
        key("step", -17, [(0, 364, 0.44, 0.55, 1.08, 0.72), (4, 277, 0.48, 0.41, 0.9, 0.42)]),
        key("focus", -22, [(0, 441, 0.52, 0.52, 0.94, 0.88)]),
        key(
            "pick",
            -11,
            [(0, 207, 0.92, 0.45, 1.04, 0.8), (12, 310, 0.69, 0.76, 0.98, 0.46)],
            [(6, 493.88, 0.085)],
        ),
        key(
            "open",
            -11,
            [(0, 191, 1.22, 0.57, 0.97, 0.74), (31, 277, 0.92, 0.5, 1.16, 0.56)],
            [(15, 369.99, 0.081)],
        ),
        key(
            "latch",
            -10,
            [
                (0, 425, 0.78, 0.76, 1.3, 0.62),
                (9, 274, 0.88, 0.77, 0.94, 0.64),
                (31, 157, 1.18, 0.52, 0.91, 0.86),
            ],
        ),
        key(
            "launch",
            -8,
            [
                (0, 148, 1.32, 0.68, 0.91, 0.76),
                (21, 217, 1.03, 0.69, 1.04, 0.54),
                (33, 417, 0.58, 0.49, 1.07, 0.33),
            ],
            [(4, 220, 0.19), (40, 329.63, 0.133), (65, 440, 0.064)],
        ),
    ]
    preview = []
    for i, y in enumerate(sequence):
        if i in (6, 7):
            for rate in [1.01, 1.04, 0.97]:
                v = signal.resample(y, round(len(y) * rate))
                preview.append(np.pad(v, (0, max(0, int(SR * 0.111) - len(v)))))
        preview.append(np.pad(y, (0, max(0, int(SR * 0.61) - len(y)))))
    sf.write(
        out.parent / "switches-demo.wav",
        np.r_[np.zeros(int(0.17 * SR)), np.concatenate(preview), np.zeros(int(0.16 * SR))],
        SR,
    )
