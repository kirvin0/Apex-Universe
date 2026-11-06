"""Build small mono tyre loops from the CC0 Dorian CLAIR recordings listed in CREDITS.md."""
from pathlib import Path
import wave
import numpy as np

ROOT = Path(__file__).resolve().parents[1]


def prepare(source, name, start, end):
    with wave.open(str(ROOT / 'work/drift-source' / source)) as wav:
        rate = wav.getframerate()
        raw = np.frombuffer(wav.readframes(wav.getnframes()), np.uint8).reshape(-1, 3).astype(np.int32)
    data = raw[:, 0] | raw[:, 1] << 8 | raw[:, 2] << 16
    data = np.where(data & 0x800000, data - 0x1000000, data).astype(np.float64) / 8388608
    data = data[round(start * rate):round(end * rate)]
    data -= data.mean()
    # Gentle spectral cleanup; retain the irregular resonances and friction of the recording.
    freq = np.fft.rfftfreq(len(data), 1 / rate)
    weight = (freq / np.sqrt(freq * freq + 160**2)) ** 2
    weight *= 1 / np.sqrt(1 + (freq / 6700) ** 8)
    data = np.fft.irfft(np.fft.rfft(data) * weight, n=len(data))
    # Tail joins the beginning with a 75 ms equal-power overlap. Playback wraps to overlap end.
    overlap = round(.075 * rate)
    phase = np.linspace(0, np.pi / 2, overlap, endpoint=False)
    data[-overlap:] = data[-overlap:] * np.cos(phase) + data[:overlap] * np.sin(phase)
    data *= min(.23 / np.sqrt(np.mean(data**2)), .88 / np.max(np.abs(data)))
    out = ROOT / 'assets/audio/tyres' / name
    out.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(out), 'wb') as wav:
        wav.setparams((1, 2, rate, len(data), 'NONE', 'not compressed'))
        wav.writeframes(np.round(data * 32767).astype('<i2').tobytes())
    print(f'{name}: {len(data)/rate:.2f}s, {out.stat().st_size} bytes, peak={np.max(np.abs(data)):.3f}')


prepare('tire-2368.wav', 'scrub.wav', .12, 1.56)
prepare('tire-2371.wav', 'slide.wav', 4.65, 6.15)
