import { COMPOUNDS } from './tuning.js';
import { tyreSlipLevels } from './tyres.js';
const CAR_TYRE_TONE = {
  aurora: .035, veloce: -.035, nord: -.015, tempest: 0, pinnacle: -.025, kerbside: .05,
  cinder: .03, volt: -.045, stratos: .015, 'apex-gt': -.03,
};
const targets = new WeakMap();

function target(parameter, value, time, duration) {
  if (targets.has(parameter) && Math.abs(targets.get(parameter) - value) < .0001) return;
  if (parameter.cancelAndHoldAtTime) parameter.cancelAndHoldAtTime(time);
  else { parameter.cancelScheduledValues(time);parameter.setValueAtTime(parameter.value, time); }
  parameter.setTargetAtTime(value, time, duration);
  targets.set(parameter, value);
}

class TyreLayer {
  constructor(ctx, out, buffer, pan) {
    this.ctx = ctx;
    this.filter = ctx.createBiquadFilter();
    this.filter.type = 'lowpass';this.filter.Q.value = .65;this.filter.frequency.value = 5400;
    this.highpass = ctx.createBiquadFilter();
    this.highpass.type = 'highpass';this.highpass.Q.value = .6;this.highpass.frequency.value = 240;
    this.gain = ctx.createGain();this.gain.gain.value = 0;
    this.filter.connect(this.highpass).connect(this.gain);
    this.panner = ctx.createStereoPanner?.();
    if (this.panner) { this.panner.pan.value = pan;this.gain.connect(this.panner).connect(out); }
    else this.gain.connect(out);
    this.setBuffer(buffer, false);
  }

  setBuffer(buffer, recorded) {
    if (this.source) { this.source.stop();this.source.disconnect(); }
    this.recorded = recorded;
    this.source = this.ctx.createBufferSource();this.source.buffer = buffer;this.source.loop = true;
    this.source.loopStart = recorded ? .075 : (buffer.apexLoopStart || 0);
    this.source.connect(this.filter);
    this.source.start(this.ctx.currentTime, this.source.loopStart + (buffer.duration - this.source.loopStart) * .37);
  }

  set(level, speed, character, time, cabin) {
    const gain = Math.pow(level, .7) * (this.recorded ? .44 : .1) * cabin;
    const attack = gain > (this.lastGain || 0) ? .035 : .105;
    target(this.gain.gain, gain, time, attack);this.lastGain = gain;
    // Load changes the friction's colour; avoid the octave sweeps of the previous sine beeps.
    target(this.source.playbackRate, .92 + Math.min(speed / 90, 1) * .14 + level * .025 + character, time, .16);
    target(this.filter.frequency, 2600 + level * 2800 + Math.min(speed * 12, 800), time, .09);
  }
}

/** Two continuous recorded contact textures; no per-tick voices, oscillators or retriggering. */
export class TyreAudio {
  constructor(ctx, out, fallback) {
    this.ctx = ctx;this.levels = { front: 0, rear: 0 };
    this.front = new TyreLayer(ctx, out, fallback, -.12);
    this.rear = new TyreLayer(ctx, out, fallback, .12);
    this.recordings = 0;
  }

  async load() {
    await Promise.all([['front', 'scrub'], ['rear', 'slide']].map(async ([axle, name]) => {
      try {
        const response = await fetch(new URL(`../assets/audio/tyres/${name}.wav`, import.meta.url), { cache: 'force-cache' });
        if (!response.ok) throw new Error(`HTTP ${response.status}`);
        const buffer = await this.ctx.decodeAudioData(await response.arrayBuffer());
        this[axle].setBuffer(buffer, true);this.recordings++;
      } catch (error) { console.warn(`Tyre recording unavailable (${name}); using friction texture.`, error); }
    }));
  }

  update(car, mode, time, contact) {
    tyreSlipLevels(car, this.levels);
    const speed = Math.abs(car.speed || 0);
    const character = CAR_TYRE_TONE[car.spec?.id] || 0;
    const cabin = mode === 'cockpit' ? .64 : mode === 'tv' ? .68 : 1;
    const compound = COMPOUNDS[car.setup?.compound];
    const paved = contact ? contact.road + contact.kerb * .6 : 1;
    for (let axle = 0; axle < 2; axle++) {
      const front = axle === 0;
      const thermal = compound ? Math.min(.16, Math.abs((car.tyreTemp?.[axle] ?? compound.optimum) - compound.optimum) * .0025) : 0;
      const wear = car.tyreWear?.[axle] ?? 0;
      const pressure = car.setup?.values?.[front ? 'pressureF' : 'pressureR'] ?? 28;
      const response = (car.contact?.[axle] ?? 1) * (1 - thermal * .7 + wear * .12);
      const tone = character + (pressure - 28) * .004 + wear * .022 + thermal * .08 + (front ? .025 : 0);
      const layer = front ? this.front : this.rear;
      layer.set((front ? this.levels.front * .68 : this.levels.rear) * paved * response, speed, tone, time, cabin);
    }
  }

  quiet(time) {
    this.levels.front = this.levels.rear = 0;
    this.front.set(0, 0, 0, time, 1);this.rear.set(0, 0, 0, time, 1);
  }
}
