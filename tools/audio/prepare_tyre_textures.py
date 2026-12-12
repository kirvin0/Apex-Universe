"""Rebuild the four native tyre loops from the CC0 takes in tyre_sources.

The grains contain the original pressure waveform, including its little pitch
changes. All resampling, colour and irregular modulation happen offline.
Use numpy 1.26.4 and scipy 1.13.1. No browser checkout or downloads required.
"""
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.io import wavfile

HERE = Path(__file__).resolve().parent
TARGET = HERE.parents[1] / "games/apex-grand-prix-godot/assets/audio/tyres"
RATE = 22050
FRAMES = RATE * 9
# Relative pitch, grain length (ms), reference #4 share, rubber/body/air levels.
PROFILES = {
    "scrub": (.68, 128, .15, .31, .76, .13),
    "slide": (.97, 318, .76, .93, .36, .12),
    "spin": (.80, 196, .49, .66, .72, .19),
    "lock": (1.025, 165, .43, .79, .53, .25),
}


def unit(x):
    return (x - np.mean(x)) / np.std(x)


def grain_stream(rng, sources, pitch, length_ms, share):
    """Overlap irregular sections on a circle, including across its seam."""
    size = int(RATE * length_ms / 1000)
    window = np.sin(np.pi * np.arange(size) / size) ** 2
    acc, power = np.zeros(FRAMES), np.zeros(FRAMES)
    count = round(FRAMES * 2.45 / size)
    for i in range(count):
        rate, source = sources[int(rng.random() < share)]
        step = rate / RATE * pitch * rng.uniform(.951, 1.046)
        # Keep the direction of time in each recording. Vary tape speed
        # slightly within a grain so two wheels don't phase-lock.
        x = np.arange(size)
        curve = x * step * (1 + rng.uniform(-.027, .027) * x / size)
        curve += rng.uniform(.02 * rate, len(source) - curve[-1] - .02 * rate)
        grain = np.interp(curve, np.arange(len(source)), source)
        indices = (x + round((i + rng.uniform(-.14, .14)) * FRAMES / count)) % FRAMES
        acc[indices] += unit(grain) * window
        power[indices] += window**2
    return unit(acc / np.sqrt(power))


def band(x, lo, hi):
    frequencies = np.fft.rfftfreq(len(x), 1 / RATE)
    weight = (frequencies**2 / (frequencies**2 + lo**2)) ** 2
    weight /= np.sqrt(1 + (frequencies / hi)**8)
    return unit(np.fft.irfft(np.fft.rfft(x) * weight, n=len(x)))


def movement(rng, lo, hi):
    """Smooth non-repeating fluctuations inside the loop, circular at wrap."""
    f = np.fft.rfftfreq(FRAMES, 1 / RATE)
    spec = np.fft.rfft(rng.normal(size=FRAMES))
    return np.tanh(unit(np.fft.irfft(spec * ((f >= lo) & (f <= hi)), n=FRAMES)))


def render(name, seed, sources):
    pitch, duration, share, resonance, body, air = PROFILES[name]
    rng = np.random.default_rng(seed)
    rub = band(grain_stream(rng, sources, pitch, duration, share), 245, 2860)
    lower = band(grain_stream(rng, sources, pitch * .55, 121, .38), 155, 790)
    lower += .73 * band(grain_stream(rng, sources, .31, 77, .23), 130, 570)
    edge = band(grain_stream(rng, sources, 1.36, 71, .31), 1700, 4450)
    load = movement(rng, .24, 1.48)
    chatter = movement(rng, 6, 14) if name == "lock" else movement(rng, 2.5, 6)
    rub *= 1 + .18 * load + (.28 if name == "lock" else .11) * chatter
    lower *= 1 - .16 * load + .18 * movement(rng, 9, 28)
    # A softer, wider low band grounds the narrow, pitched stick-slip sound.
    # Avoid a sustained white-noise layer in the most sensitive treble range.
    tread = band(rng.normal(size=FRAMES), 90, 690 if name == "scrub" else 1150)
    tread *= 1 + .21 * movement(rng, 6, 32)
    lower = .60 * unit(lower) + .80 * tread
    loop = resonance * rub + body * lower + air * edge
    loop *= 1 + .11 * movement(rng, .53, 2.9)
    # Leave headroom for multiple tyres on the same side of the stereo mix.
    loop = np.tanh(unit(loop) * .285)
    target = {"scrub": .112, "slide": .154, "spin": .145, "lock": .148}[name]
    return np.rint(unit(loop) * target * 32767).astype("<i2")


if __name__ == "__main__":
    takes = [wavfile.read(HERE / "tyre_sources" / (name + ".wav")) for name in ("scrub", "slide")]
    for index, name in enumerate(PROFILES):
        pcm = render(name, 1914 + index, takes)
        wavfile.write(TARGET / (name + ".wav"), RATE, pcm)
