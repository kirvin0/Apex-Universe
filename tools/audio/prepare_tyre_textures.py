"""Make seamless native tyre textures from the credited CC0 friction recordings."""
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.io import wavfile
from scipy.ndimage import gaussian_filter1d

GAMES = Path(__file__).resolve().parents[2] / "games"
SOURCE = GAMES / "apex-grand-prix/assets/audio/tyres"
TARGET = GAMES / "apex-grand-prix-godot/assets/audio/tyres"
RATE = 22050
FRAMES = RATE * 3


def friction_loop(name, seed, sliding):
    rate, pcm = wavfile.read(SOURCE / (name + ".wav"))
    frequencies, _, bins = signal.stft(pcm.astype(float), rate, nperseg=2048)
    # Retain the rubber resonance common to the take, discarding the timing of
    # the original maneuver. The vehicle supplies changes in slip during play.
    envelope = np.median(np.abs(bins), axis=1)
    envelope = gaussian_filter1d(envelope, 8.0 if sliding else 6.5)
    frequency = np.fft.rfftfreq(FRAMES, 1 / RATE)
    color = np.interp(frequency, frequencies, envelope)
    color *= frequency / (frequency + 220)
    if sliding:
        # Broad contact-patch hiss around the slip resonance avoids a siren-like
        # whistle when the player holds an extended slide at constant speed.
        color = color ** .62 / (1 + (frequency / 5500) ** 2)
    else:
        color = np.sqrt(color) / (1 + (frequency / 3600) ** 2)
    phases = np.random.default_rng(seed).uniform(-np.pi, np.pi, len(color))
    spectrum = color * np.exp(1j * phases)
    spectrum[0] = spectrum[-1] = 0
    loop = np.fft.irfft(spectrum, n=FRAMES)
    gain = min((.17 if sliding else .11) / np.std(loop), .85 / np.max(np.abs(loop)))
    wavfile.write(TARGET / (name + ".wav"), RATE, np.round(loop * gain * 32767).astype("<i2"))


if __name__ == "__main__":
    friction_loop("scrub", 1914, False)
    friction_loop("slide", 1915, True)
