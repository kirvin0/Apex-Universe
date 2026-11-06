import { clamp, lerp, automate } from './audio-param.js';
import { ENGINE_RECORDINGS, engineProfile, recordingsFor } from './audio-profiles.js';
import { engineState } from './audio-state.js';

const banks = new WeakMap();

function pulseWave(ctx, profile, exhaust) {
  const real = new Float32Array(121);
  const imag = new Float32Array(real.length);
  if (profile.electric) {
    const harmonics = exhaust ? [0, 1, .33, 0, .18, .06] : [0, .8, .1, .48, .11, .15];
    imag.set(harmonics);
  } else {
    const count = profile.pulses.length;
    // Fourier coefficients of asymmetric pressure pulses. Repetition is one cam cycle;
    // the runner/collector delay shapes each cylinder's contribution to the exhaust.
    const width = exhaust ? .36 + profile.sub * .28 : .24 + profile.grit * .28;
    for (let h = 1; h < real.length; h++) {
      const order = h / count;
      const envelope = (1 - Math.exp(-order * 1.3)) / (1 + (order * width) ** 2);
      for (let i = 0; i < count; i++) {
        const bankDelay = exhaust ? (i % 2) * profile.lope * .085 : 0;
        const phase = 2 * Math.PI * order * (i + bankDelay) + Math.atan(order * width);
        const weight = profile.pulses[i] * envelope / count;
        real[h] += weight * Math.cos(phase);
        imag[h] += weight * Math.sin(phase);
      }
    }
  }
  return ctx.createPeriodicWave(real, imag);
}

function profileWaves(ctx, profile) {
  if (!banks.has(ctx)) banks.set(ctx, new Map());
  const bank = banks.get(ctx);
  if (!bank.has(profile)) bank.set(profile, [pulseWave(ctx, profile, true), pulseWave(ctx, profile, false)]);
  return bank.get(profile);
}

function filter(ctx, type, frequency, q = .7) {
  const node = ctx.createBiquadFilter();
  node.type = type;
  node.frequency.value = frequency;
  node.Q.value = q;
  return node;
}

function orderLayer(ctx, output, cutoff) {
  const osc = ctx.createOscillator();
  const lp = filter(ctx, 'lowpass', cutoff);
  const gain = ctx.createGain();
  gain.gain.value = 0;
  osc.connect(lp).connect(gain).connect(output);
  osc.start();
  return { osc, lp, gain };
}

export class EngineVoice {
  constructor(ctx, output, { spatial = false } = {}) {
    this.ctx = ctx;
    this.output = output;
    this.spatial = spatial;
    this.signal = {};
    this.boost = 0;
    this.gain = ctx.createGain();
    this.gain.gain.value = 0;
    this.lp = filter(ctx, 'lowpass', 6000);
    this.hp = filter(ctx, 'highpass', 42);
    this.lp.connect(this.hp);
    this.panner = spatial && ctx.createPanner ? ctx.createPanner() : null;
    if (this.panner) {
      this.panner.panningModel = 'equalpower';
      this.panner.rolloffFactor = 0;
      this.hp.connect(this.panner).connect(this.gain);
    } else this.hp.connect(this.gain);
    this.gain.connect(output);
    this.exhaust = orderLayer(ctx, this.lp, 2300);
    this.intake = orderLayer(ctx, this.lp, 3700);
    this.recording = filter(ctx, 'bandpass', 1050, .62);
    this.recording.connect(this.lp);
    this.recordSlots = Array.from({ length: 4 }, () => ({}));
    this.recordTargets = Array.from({ length: 4 }, () => ({}));
    this.isQuiet = true;
  }

  useSample(slot, buffer, t) {
    if (slot.source?.buffer === buffer) return;
    if (slot.source) {
      const old = slot.source;
      const gain = slot.gain;
      automate(gain.gain, 0, t, .012);
      old.onended = () => { old.disconnect(); gain.disconnect(); };
      old.stop(t + .075);
      slot.source = null;
    }
    if (!buffer) return;
    const source = this.ctx.createBufferSource();
    const gain = this.ctx.createGain();
    source.buffer = buffer;
    source.loop = true;
    source.loopStart = buffer.apexLoopStart || 0;
    gain.gain.value = 0;
    source.connect(gain).connect(this.recording);
    source.start(t, source.loopStart + (buffer.duration - source.loopStart) * .23);
    slot.source = source;
    slot.gain = gain;
  }

  quiet(t) {
    if (this.isQuiet) return;
    this.isQuiet = true;
    automate(this.gain.gain, 0, t, .025);
    for (const slot of this.recordSlots) this.useSample(slot, null, t);
    this.recorded = false;
    this.boost = 0;
  }

  position(x, y, z, t) {
    const node = this.panner;
    if (node?.positionX) {
      automate(node.positionX, x, t, .045);
      automate(node.positionY, y, t, .045);
      automate(node.positionZ, z, t, .045);
    } else node?.setPosition(x, y, z);
  }

  set(car, t, { level = 1, lp = 6500, dt = .033, dop = 1, recordings = true, intake = true, rear = .6 } = {}) {
    this.isQuiet = false;
    const profile = engineProfile(car.spec);
    const id = car.spec?.id;
    if (this.profileId !== id) {
      const [exhaust, inlet] = profileWaves(this.ctx, profile);
      this.exhaust.osc.setPeriodicWave(exhaust);
      this.intake.osc.setPeriodicWave(inlet);
      this.profileId = id;
      this.boost = 0;
    }
    const state = engineState(car, profile, this.signal);
    const { rev, rpm, load, coast, effort } = state;
    const spool = state.boost > this.boost ? profile.spoolIn : profile.spoolOut;
    this.boost = lerp(this.boost, state.boost, 1 - Math.exp(-dt / spool));
    const { electric } = profile;
    const fundamental = electric ? Math.max(16, rpm / 60 * 3) : rpm / 120;
    automate(this.exhaust.osc.frequency, fundamental * dop, t, .026);
    automate(this.intake.osc.frequency, (electric ? 155 + fundamental * (2.05 + .18 * coast) : fundamental) * dop, t, .026);
    const cut = car.overRev && !electric && (car.powerCut ?? 1) < .2 ? .47 + .16 * Math.sin(t * 171) : 1;
    const output = electric ? clamp((rev * .55 + effort * .24 + coast * .18) * .9, 0, .72)
      : cut * (.52 + rev * .17 + load * .42);
    automate(this.exhaust.gain.gain, electric ? .072 + effort * .15 + coast * .09 : (.14 + load * .31 + coast * .052) * (.65 + rear * .56), t, .041);
    automate(this.intake.gain.gain, intake ? (electric ? effort * .076 + coast * .035 : (.03 + profile.intakeGain * (.09 + load * .31)) * (1.25 - rear * .5)) : 0, t, .043);
    automate(this.exhaust.lp.frequency, electric ? 680 + 2450 * rev + 540 * coast : profile.pipeHz + profile.pipeSweep * (.23 + rev * .67 + load * .34), t, .05);
    automate(this.intake.lp.frequency, electric ? 1700 + rev * 2400 : profile.intakeHz + rev * profile.intakeSweep, t, .05);
    automate(this.gain.gain, Math.min(.88, output * level), t, .045);
    automate(this.lp.frequency, lp, t, .075);
    this.updateRecordings(recordings && !electric, profile, id, rpm, rev, load, dop, t);
  }

  updateRecordings(enabled, profile, id, rpm, rev, load, dop, t) {
    const bank = enabled ? ENGINE_RECORDINGS[id] : null;
    const calibrated = bank?.coast?.length || bank?.power?.length;
    const targets = calibrated ? recordingsFor(id, rpm, load, this.recordTargets) : null;
    // Keep the same slot at anchor crossings. Reassignment with a short fade is
    // reserved for clips that actually enter or leave the audible mix.
    if (targets) {
      for (const slot of this.recordSlots) slot.target = null;
      for (const target of targets) {
        if (target.gain < .007) continue;
        const buffer = this.sampleBank?.[target.clip.file];
        if (!buffer) continue;
        const slot = this.recordSlots.find(s => s.source?.buffer === buffer && !s.target);
        if (slot) slot.target = target;
      }
      for (const target of targets) {
        if (target.gain < .007 || !this.sampleBank?.[target.clip.file] ||
            this.recordSlots.some(s => s.target === target)) continue;
        const free = this.recordSlots.find(s => !s.target);
        if (free) free.target = target;
      }
    }
    this.recorded = false;
    for (let i = 0; i < this.recordSlots.length; i++) {
      const slot = this.recordSlots[i];
      const target = targets ? slot.target : null;
      const file = target?.clip.file ?? (!calibrated && i === 0 ? bank?.texture : '');
      const buffer = this.sampleBank?.[file];
      this.useSample(slot, buffer, t);
      if (!buffer) continue;
      this.recorded = true;
      const gain = target ? target.gain * .64 * (target.clip.gain ?? 1) : profile.sampleGain * (.035 + load * .17);
      const rate = target ? clamp(rpm / target.clip.rpm, .65, 1.65) : .82 + rev * .43;
      automate(slot.gain.gain, gain, t, .06);
      automate(slot.source.playbackRate, rate * dop, t, .065);
    }
    if (this.recorded) automate(this.recording.frequency, calibrated ? 1700 + rev * 1650 : profile.bump * 3 + rev * 1250, t, .08);
  }
}
