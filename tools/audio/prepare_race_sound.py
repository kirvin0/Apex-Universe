"""Original engine, starter and circuit layers for the native APEX mixer.

Run with numpy 1.26.4 and scipy 1.13.1. Uses native profiles and the in-game CC0
Nox ignition. The existing engine microphone banks stay separate and intact.
"""
import json
from pathlib import Path

import numpy as np
from scipy.io import wavfile

GAME = Path(__file__).resolve().parents[2] / "games/apex-grand-prix-godot"
OUT = GAME / "assets/audio/race"
RATE = 22050
# Effective primary length spread (ms), bank amplitudes, airbox and shell modes
# (Hz), intake turbulence, slow cycle variation and starter run time (seconds).
# The bank amplitudes are in firing order, not physical cylinder number.
TUNES = {
    "aurora":   (.22, [1, .74, .94, .72], 730, 184, .65, .10, .36),
    "veloce":   (.62, [1, .55, .91, .6, .96, .54], 625, 117, .42, .08, .31),
    "nord":     (.29, [1, .78, .68, 1, .74, .64], 930, 275, .60, .06, .33),
    "tempest":  (.23, [1, .49]*4, 1370, 372, .46, .06, .26),
    "pinnacle": (.11, [1, .44]*6, 1720, 533, .40, .04, .30),
    "kerbside": (.91, [1, .55, .88, .61], 595, 139, .83, .20, .39),
    "cinder":   (1.14, [1, .32, 1, 1, .34, 1, .31, .3], 452, 107, .39, .23, .49),
    "volt":     (0, [], 1150, 475, .30, .04, 0),
    "stratos":  (.38, [1, .83, .56, .93, .76, .64], 1270, 302, .57, .07, .27),
    "apex-gt":  (.49, [1, .45, .8, .51, .49, .85, .47, 1], 1010, 221, .72, .12, .29),
}


def normal(x):
    return (x - x.mean()) / max(1e-10, x.std())


def shaped(x, center, width):
    """Circular filtering preserves seamlessness at the sample boundary."""
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    shape = np.exp(-.5 * ((f-center)/width)**2) * (f*f/(f*f + 62**2))
    return normal(np.fft.irfft(shape * np.fft.rfft(x), n=len(x)))


def smooth(rng, n, hz):
    f = np.fft.rfftfreq(n, 1 / RATE)
    return np.tanh(normal(np.fft.irfft(np.fft.rfft(rng.normal(size=n))
                                       * np.exp(-.5*(f/hz)**2), n=n)))


def export(name, x, rms=.15):
    y = np.tanh(x * rms)
    wavfile.write(OUT / (name + ".wav"), RATE, np.rint(32767*y).astype("<i2"))


def induction(rng, profile, tune):
    """72 four-stroke cycles at 3600 rpm. The mixer follows actual crank speed."""
    spread, banks, air, body, breath, jitter, _ = tune
    period = RATE // 30
    n = 72 * period
    t = np.arange(n) / RATE
    if profile["electric"]:
        # Quiet traction sidebands and cooling air. No individual combustions.
        phase = 2*np.pi*60*t + .04*smooth(rng, n, 14)
        teeth = np.sin(phase*7)*(.60 + .21*np.cos(phase*2)) + .29*np.sin(phase*18)
        return normal(.43*teeth + .7*shaped(rng.normal(size=n), body, 345)
                      + .29*shaped(rng.normal(size=n), air, 550))
    assert len(banks) == profile["cyl"]
    impulses = np.zeros(n)
    valves = np.zeros(n)
    flow = np.zeros(n)
    stagger = rng.uniform(-.5, .5, len(banks)) * RATE*.001*spread
    for cycle in range(72):
        for j, level in enumerate(banks):
            amplitude = profile["pulses"][j]*level * rng.uniform(1-jitter, 1+jitter)
            base = period*(cycle + j/len(banks)) + stagger[j]
            i = round(base + rng.normal()*jitter*13)
            impulses[i % n] += amplitude
            # A reflected rarefaction and the next intake valve opening.
            impulses[(i+round(.001*RATE*(1.4+spread))) % n] -= .43*amplitude
            valves[(i+round(period*.47)) % n] += (1.2-.48*level)*rng.uniform(.76, 1.24)
            flow[i % n] += level
    envelope = 1+.29*np.tanh(shaped(flow, 110, 150)) + .17*smooth(rng, n, 11)
    bark = np.tanh(.57*shaped(impulses, body, body*.58)
                   + .25*shaped(impulses, body*2.7, body*.96))
    rasp = shaped(valves, air, air*.34)*.35 + shaped(valves, air*2.1, air*.51)*.12
    throat = shaped(rng.normal(size=n), air*.78, air*.56)
    throat += .43*shaped(rng.normal(size=n), 2080, 1190)
    return normal((.95*normal(bark) + rasp + breath*throat*envelope)
                  * (1+jitter*smooth(rng, n, 5)))


def startup(rng, profile, tune):
    spread, _, air, body, _, jitter, crank = tune
    n = round((crank+.47)*RATE)
    t = np.arange(n)/RATE
    air_noise = shaped(rng.normal(size=n), air, air*.7)

    def decaying(at, frequency, duration):
        d = np.maximum(0, t-at)
        return (np.sin(2*np.pi*frequency*d)+.38*air_noise)*(1-np.exp(-1700*d))*np.exp(-d/duration)

    click = .56*decaying(.01, 476, .019) + .36*decaying(.054, 282, .029)
    if profile["electric"]:
        # Main contactor and the short inverter wake-up, then silence at rest.
        return click + .38*decaying(.135, 678, .028) + .12*decaying(.14, 1140, .079)
    tacho = (7 + profile["cyl"]*.43) * (1-.32*np.cos(t*2*np.pi/crank))
    pulse = np.sin(np.cumsum(tacho)*2*np.pi/RATE)
    pinion = np.cumsum((610+body*.57+125*pulse+spread*54)*np.clip(t*16,.25,1))*2*np.pi/RATE
    spin = (.22*np.sin(pinion)+.13*np.cos(2*pinion)+.17*air_noise)*(.76+.23*pulse)
    spin *= np.clip((t-.05)*30, 0, 1)*np.clip((crank+.04-t)*35, 0, 1)
    caught = np.maximum(0, t-crank)
    rate = (profile["idle"]/120)*profile["cyl"]*(1+.69*np.exp(-caught*5))
    phase = np.cumsum(rate * (1+.036*pulse))*2*np.pi/RATE
    fire = (np.sin(phase)+.47*np.sin(phase*2)+.32*air_noise+.24*np.cos(phase*3))
    fire *= (1+jitter*pulse)*(1-np.exp(-130*caught))*np.exp(-caught*8)
    # Use the mechanical starter recording on petrol engines. Align its
    # compression sound to the first firing pulses for each profile.
    rate, pcm = wavfile.read(GAME / "assets/audio/recorded/ignition.wav")
    starter = np.interp(t*rate * .37/crank, np.arange(len(pcm)), pcm, right=0)/32768.
    combined = 2.48*starter + click*.38 + spin*.18 + fire*.60 + .23*decaying(crank, body, .06)
    return combined*np.clip((t[-1]-t)*22, 0, 1)


def crowd(rng, n):
    """Diffuse, non-verbal stands. No recorded speech or timed applause."""
    murmur = smooth(rng, n, .7)
    channels = []
    for _ in range(2):
        voice = np.zeros(n)
        for center, width, gain in [(205,63,.52),(462,135,.54),(812,195,.49),
                                    (1260,280,.31),(2080,425,.23),(3300,590,.15)]:
            formant = shaped(rng.normal(size=n), center, width)
            voice += gain*formant*(1+.32*smooth(rng, n, 2.8))
        for _ in range(56):
            # Small independent rising and falling groups embedded in the wash.
            size = round(rng.uniform(.38, 2.3)*RATE)
            t = np.arange(size)/size
            f = rng.uniform(192, 438)*(1+.36*np.sin(np.pi*t)+.06*smooth(rng, size, 4))
            phase = np.cumsum(f)*2*np.pi/RATE
            call = np.sin(phase)+.73*np.sin(2*phase)+.36*np.sin(3*phase)
            indices = (rng.integers(n)+np.arange(size)) % n
            voice[indices] += .61*call*np.sin(t*np.pi)**2
        # The short, irregular transients are distant hands across the stands.
        taps = np.zeros(n)
        taps[rng.integers(n, size=1650)] = rng.uniform(.25, 1., 1650)
        taps = np.fft.irfft(np.fft.rfft(taps)*np.fft.rfft(
            np.exp(-np.arange(1100)/165)*rng.normal(size=1100), n=n), n=n)
        voice += .19*shaped(taps, 2130, 780)*(1+.75*smooth(rng,n,1.1))
        channels.append(normal(voice)*(1+.31*murmur+.14*smooth(rng,n,1.4)))
    return np.column_stack(channels)


def staging(rng, n):
    """Drag-strip paddock. Cooling fans, air lines and tools behind the tree."""
    t = np.arange(n)/RATE
    plant = .6*np.sin(2*np.pi*62*t+.2*smooth(rng,n,.52))
    plant += .38*np.sin(2*np.pi*124*t+.29*smooth(rng,n,.52))
    channels = []
    for _ in range(2):
        a = shaped(rng.normal(size=n),178,122)*.74 + plant
        a += .45*shaped(rng.normal(size=n),584,326)
        a *= 1+.19*smooth(rng,n,.7)
        for _ in range(7):
            size = round(rng.uniform(.28,.99)*RATE)
            s = np.arange(size)/RATE
            hiss = shaped(rng.normal(size=size),2050,1080)
            tap = np.sin(2*np.pi*1040*s)+.53*np.sin(2*np.pi*680*s)
            signal = (1-np.exp(-350*s))*(1.15*hiss*np.exp(-s*8)+0.59*tap*np.exp(-s*53))
            a[(rng.integers(n)+np.arange(size)) % n] += signal*np.clip((s[-1]-s)*50,0,1)
        channels.append(normal(a))
    return np.column_stack(channels)


if __name__ == "__main__":
    profiles = json.loads((GAME / "data/audio.json").read_text())["profiles"]
    assert profiles.keys() == TUNES.keys()
    OUT.mkdir(exist_ok=True)
    for i, (name, tuning) in enumerate(TUNES.items()):
        rng = np.random.default_rng(4700+i)
        export(name+"-intake", induction(rng, profiles[name], tuning), .225)
        export(name+"-start", startup(rng, profiles[name], tuning), .33)
    export("stands", crowd(np.random.default_rng(812), RATE*17), .12)
    export("staging", staging(np.random.default_rng(318), RATE*13), .13)
