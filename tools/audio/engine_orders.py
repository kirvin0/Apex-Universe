"""Isolate rotating orders from a field recording and render a circular motor loop.

Only aggregate order measurements, a static turbulence spectrum and source-derived
pulse phases reach the renderer. The microphone time series never enters the mix.
"""
import zlib

import numpy as np
from scipy import ndimage, signal

RATE = 22050


def rms(x):
    return np.sqrt(np.mean(np.square(x)))


def tracked_phase(source, instantaneous_hz, electric):
    """Refine the guide against a coherent narrow-band component of this take."""
    phase = np.cumsum(instantaneous_hz / RATE)
    cutoff = np.clip(np.median(instantaneous_hz) * .10, 3.5, 23)
    lowpass = signal.butter(2, cutoff, fs=RATE, output="sos")
    margin = min(len(source) // 6, round(.10 * RATE))
    inside = slice(margin, -margin)
    best_score = 0
    best_phase = phase
    for harmonic in ((1, 2) if electric else (1, 2, .5, 3)):
        baseband = source * np.exp(-2j * np.pi * harmonic * phase)
        envelope = signal.sosfiltfilt(lowpass, baseband)
        magnitude = np.abs(envelope[inside])
        score = np.percentile(magnitude, 25) / harmonic**.3
        if score <= best_score:
            continue
        correction = np.unwrap(np.angle(envelope)) / (2 * np.pi * harmonic)
        corrected = phase + correction
        if np.any(np.diff(corrected[inside]) <= 0):
            continue
        best_phase = corrected
        best_score = score
    # Discard the filter's end transients before folding the engine revolutions.
    return best_phase[inside], source[inside]


def order_signature(source, phase, cycle_hz, electric):
    # Several adjacent revolutions resolve on-order lines from the floor on
    # either side. Use medians across time to discard passing sounds and slates.
    points = 2 ** int(np.ceil(np.log2(RATE / cycle_hz)))
    count = int(phase[-1] - phase[0])
    if count < 4:
        raise ValueError(f"Only {count} motor cycles in source window")
    angular = np.interp(phase[0] + np.arange(count * points) / points, phase, source)
    span = min(count, 8)
    width = span * points
    windows = np.lib.stride_tricks.sliding_window_view(angular, width)[::max(1, span//3)*points]
    spectra = np.fft.rfft(windows * np.hanning(width), axis=1)
    harmonics = np.arange(1, min(points//2, int(8600 / cycle_hz)) + 1)
    bins = harmonics * span
    bins = bins[bins + span//2 < spectra.shape[1]]
    lines = spectra[:, bins]
    amplitudes = np.median(np.abs(lines), axis=0)
    side = max(2, span//2)
    floor = np.median((np.abs(spectra[:, bins-side]) + np.abs(spectra[:, bins+side])) * .5, axis=0)
    # A line sitting on a noisy floor is an unreliable periodic measurement.
    magnitudes = np.sqrt(np.maximum(0, amplitudes**2 - (1.3*floor)**2))
    if not np.any(magnitudes):
        raise ValueError("No rotating orders resolved in the recording")
    # Take phases from the window closest to the common harmonic signature.
    # This preserves the source's asymmetric pulses across both crank turns.
    distance = np.sum((np.abs(lines) - amplitudes)**2, axis=1)
    angles = np.angle(lines[np.argmin(distance)])
    orders = np.arange(1, len(angles)+1)
    low = 190 if electric else 28
    taper = 1 / np.sqrt(1 + (low / (orders * cycle_hz))**6)
    return orders, magnitudes * taper * np.exp(1j*angles)


def turbulence(source, rng, length, cycle_hz):
    # Only the long-term octave-band colour of the microphone floor survives.
    # The noise samples and their envelope are created anew for each loop.
    hz, _, spectra = signal.stft(source, RATE, nperseg=1024, noverlap=512)
    magnitude = np.percentile(np.abs(spectra), 30, axis=1)
    centers = np.geomspace(100, 9200, 15)
    widths = 2**.32
    levels = [np.median(magnitude[(hz >= f/widths) & (hz <= f*widths)]) for f in centers]
    bins = np.fft.rfftfreq(length, 1/RATE)
    color = np.interp(np.log(np.maximum(1, bins)), np.log(centers), np.log(np.maximum(levels, 1e-10)))
    color = np.exp(color - max(color))
    color /= np.sqrt(1+(max(320, cycle_hz*6) / np.maximum(1,bins))**8)
    color /= np.sqrt(1+(bins / 7200)**10)
    noise = np.fft.irfft(np.fft.rfft(rng.standard_normal(length)) * color, n=length)
    return noise / max(rms(noise), 1e-12)


def slow_variation(rng, length, max_hz):
    # FFT filtering preserves the circular boundary, including the derivative.
    x = rng.standard_normal(length)
    hz = np.fft.rfftfreq(length, 1/RATE)
    spectrum = np.fft.rfft(x) * np.exp(-.5 * (hz/max_hz)**2)
    spectrum[0] = 0
    result = np.fft.irfft(spectrum, n=length)
    return result / max(rms(result), 1e-12)


def render(source, rates, reference_hz, order_per_cycle, mode, stem, electric):
    tracked, measured = tracked_phase(source, rates, electric)
    cycle_hz = reference_hz / order_per_cycle
    orders, coefficients = order_signature(measured, tracked/order_per_cycle, cycle_hz, electric)
    duration = 2.8 if electric else 2.15
    turns = max(1, round(duration * cycle_hz))
    length = round(turns * RATE / cycle_hz)
    rng = np.random.default_rng(zlib.crc32(stem.encode()))
    cycle = np.arange(length) * turns / length
    # Pulse spacing varies slightly between cycles. At a given RPM a steady
    # engine remains in tune, and its upper orders have a natural skirt.
    timing = slow_variation(rng, length, min(18, cycle_hz*.60))
    phase = cycle + timing * (.004 if electric else .0016)
    wavetable_size = 2**int(np.ceil(np.log2(max(1024, 8*orders[-1]))))
    spectrum = np.zeros(wavetable_size//2+1, dtype=complex)
    spectrum[orders] = coefficients
    table = np.fft.irfft(spectrum, n=wavetable_size)
    # Let turbine hiss and exhaust rasp breathe separately from the low orders.
    high_spectrum = spectrum.copy()
    high_spectrum[orders] *= 1 / np.sqrt(1 + (650 / (cycle_hz * orders))**4)
    high_table = np.fft.irfft(high_spectrum, n=wavetable_size)
    index = np.mod(phase, 1) * wavetable_size
    def read(wave):
        return np.interp(index, np.arange(wavetable_size+1), np.r_[wave, wave[0]])
    base = read(table)
    high = read(high_table)
    body = base * (1 + (.014 if electric else .038)*slow_variation(rng, length, 8))
    body += high * (.025 if electric else .13) * slow_variation(rng, length, 13)
    body /= max(rms(body), 1e-12)
    if not electric:
        air = turbulence(measured, rng, length, cycle_hz)
        pulse = ndimage.gaussian_filter1d(np.abs(base), RATE*.0018, mode="wrap")
        envelope = .40 + .60*np.clip(pulse/max(pulse.mean(), 1e-12), .1, 2.8)
        fraction = {"power": .32, "steady": .25, "coast": .22}[mode]
        body += fraction * air * envelope
    body -= body.mean()
    level = {"power": .18, "steady": .145, "coast": .115}[mode]
    gain = min(level/rms(body), .87/np.max(np.abs(body)))
    pcm = np.round(body * gain * 32767).astype("<i2")
    head = pcm[:2048].astype(np.int32)
    cut = 1 + np.argmin(np.abs(np.diff(head)) + .2 * np.abs(head[1:]))
    return np.roll(pcm, -cut)
