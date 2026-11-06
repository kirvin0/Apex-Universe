import { TyreAudio } from './tyreaudio.js';
import { ENGINE_RECORDINGS, engineProfile } from './audio-profiles.js';
import { EngineVoice } from './engine-voice.js';
import { drivetrain } from './tuning.js';
import { AUDIO_BUSES, AUDIO_QUALITY, audioSettings, contactMix, mixLevel } from './audio-state.js';

export { engineProfile };
const FALLBACK = engineProfile();

import { clamp, lerp, automate } from './audio-param.js';

const MODE_TONE = {
  chase: { lp: 7200, level: 1 },
  cockpit: { lp: 2800, level: .91 },
  hood: { lp: 8200, level: .95 },
  tv: { lp: 5200, level: .8 },
};

const WIND_MIX = {
  chase: { body: .76, air: .71, buffet: .58 },
  cockpit: { body: .96, air: .14, buffet: .96 },
  hood: { body: .9, air: 1.08, buffet: .74 },
  tv: { body: .5, air: .44, buffet: .35 },
};

export class EngineAudio {
  constructor() {
    this.ready = false;
    this.muted = false;
    this.volume = 0.55;
    this.mode = 'chase';
    this._popCool = 0;
    this._limiterCool = 0;
    this._scrapeLevel = 0;
    this._voices = [];
    this._near = [];
    this._candidates = new WeakMap();
    this.roadContact = {};
    this.config = audioSettings();
    this.vehicleOptions = {};
    this.rivalOptions = {};
    this.updateMs = 0;
    this.event = '';
    this.eventUntil = 0;
    this.temperature = 25;
    this.voiceCount = 0;
    this.sampleBuffers = Object.create(null);
    this._prev = null;
    this._lastT = 0;
  }

  // ------------------------------------------------------------------ setup
  init() {
    if (this.ready) return;
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return;
    try { this.ctx = new AC({ latencyHint: 'interactive' }); }
    catch (error) { console.warn('AudioContext unavailable', error); return; }
    const ctx = this.ctx;

    // master: a touch of glue, then a soft-knee shaper instead of a hard digital clip
    this.master = ctx.createGain();
    this.master.gain.value = this.muted ? 0 : this.volume;
    this.master.connect(ctx.destination);

    this.shape = ctx.createWaveShaper();
    this.shape.curve = softCurve();
    this.shape.oversample = 'none';
    this.shape.connect(this.master);

    this.comp = ctx.createDynamicsCompressor();
    this.comp.threshold.value = -8;
    this.comp.knee.value = 8;
    this.comp.ratio.value = 2;
    this.comp.attack.value = 0.012;
    this.comp.release.value = 0.24;
    this.comp.connect(this.shape);

    // broadcast-style band limit on the whole feed, opened up for the cockpit/chase views
    this.sumHP = ctx.createBiquadFilter();
    this.sumHP.type = 'highpass';
    this.sumHP.frequency.value = 26;
    this.sumHP.Q.value = 0.7;
    this.sumLP = ctx.createBiquadFilter();
    this.sumLP.type = 'lowpass';
    this.sumLP.frequency.value = 18000;
    this.sumLP.Q.value = 0.6;
    this.sumHP.connect(this.sumLP);
    this.sumLP.connect(this.comp);

    this.mix = ctx.createGain();
    this.mix.gain.value = this.raceActive ? 1 : 0;
    this.previewMix = ctx.createGain();
    this.previewMix.gain.value = 1;
    this.buses = {};
    for (const key of Object.keys(AUDIO_BUSES)) {
      const bus = this.buses[key] = ctx.createGain();
      bus.connect(key === 'uiVolume' ? this.previewMix : this.mix);
    }
    this.uiMix = this.buses.uiVolume;
    this.previewVoiceMix = ctx.createGain();
    this.previewVoiceMix.connect(this.previewMix);
    const { roadVolume: road, ambientVolume: ambient, impactVolume: impact,
      engineVolume: engine, gearboxVolume: gearbox } = this.buses;
    this.dry = ctx.createGain();
    this.dry.gain.value = 1;
    this.wet = ctx.createGain();
    this.wet.gain.value = 0;
    this.reverb = ctx.createConvolver();
    this.reverb.buffer = corridorImpulse(ctx);
    this.mix.connect(this.dry);
    this.mix.connect(this.wet);
    this.previewMix.connect(this.dry);
    this.wet.connect(this.reverb);
    this.reverb.connect(this.sumHP);
    this.dry.connect(this.sumHP);

    this.noise = noiseBuffer(ctx, 3, 'white');
    this.grain = noiseBuffer(ctx, 3, 'pink');
    // Keep broadband noise for impacts/gravel, but use the softer pink bed for continuous air and
    // exhaust textures so those layers don't turn into a constant top-end hiss.
    ctx._sharedNoise = this.noise;

    this.player = new EngineVoice(ctx, engine);
    this.player.sampleBank = this.sampleBuffers;

    // shared texture beds
    this.road = makeBed(ctx, road, { type: 'bandpass', buffer: this.grain, highpass: 90 });
    // A high-pass on noise leaves an endless broadband hiss, which reads as static on phones.
    // Keep only a narrow, quiet tyre/air band and let the low, moving wind beds carry the airflow.
    this.tyres = new TyreAudio(ctx, road, this.grain);
    this.surface = makeBed(ctx, road, { type: 'bandpass', buffer: this.noise, q: 1.1 });
    this.surfaceLow = makeBed(ctx, road, { type: 'bandpass', buffer: this.grain, q: 0.75 });
    this.surfaceGrain = makeBed(ctx, road, { type: 'highpass', buffer: this.noise, q: 0.55 });
    // Keep airflow on its own stereo path. The light pan follows crosswind/sideslip subtly, while
    // the engine, tyres and road remain anchored to the car instead of sliding with the wind.
    this.windPanner = ctx.createStereoPanner ? ctx.createStereoPanner() : null;
    this.windPanner?.connect(ambient);
    const windOut = this.windPanner || ambient;
    // Wind is not a resonant hiss: the body and cabin buffeting stay low, while a slowly opening
    // low-pass lets more air through as speed rises. This avoids the narrow static-like whistle
    // produced by band-passing every noise bed around a moving centre frequency.
    this.windBody = makeBed(ctx, windOut, { type: 'bandpass', buffer: this.grain, q: 0.48, highpass: 65 });
    this.windAir = makeBed(ctx, windOut, { type: 'lowpass', buffer: this.grain, q: 0.56, highpass: 180 });
    this.windBuffet = makeBed(ctx, windOut, { type: 'bandpass', buffer: this.grain, q: 0.72, highpass: 45 });
    this.scrape = makeBed(ctx, impact, { type: 'bandpass', buffer: this.noise, q: 2.2 });
    this.crowdLow = makeBed(ctx, ambient, { type: 'bandpass', buffer: this.grain, q: 0.75 });
    this.crowd = makeBed(ctx, ambient, { type: 'bandpass', buffer: this.grain, q: 1.1 });
    this.crowdAir = makeBed(ctx, ambient, { type: 'bandpass', buffer: this.grain, q: 0.9 });

    this.turboOsc = filteredTone(ctx, engine, 'triangle', 2700, 5.5);
    this.turboOsc2 = filteredTone(ctx, engine, 'sine', 4000, 7);
    this.turboAir = makeBed(ctx, engine, { type: 'bandpass', buffer: this.grain, q: 0.7 });
    this.gearWhine = filteredTone(ctx, gearbox, 'triangle', 1250, 1.2);
    this.brakes = makeBed(ctx, road, { type: 'bandpass', buffer: this.grain, q: 1.15 });
    this.kerbPanner = ctx.createStereoPanner?.();
    this.kerbPanner?.connect(road);
    this.kerb = makeBed(ctx, this.kerbPanner || road, { type: 'bandpass', buffer: this.grain, q: .9 });
    this.fan = makeBed(ctx, engine, { type: 'bandpass', buffer: this.grain, q: .64 });
    this.contactPanner = ctx.createPanner?.();
    if (this.contactPanner) {
      this.contactPanner.refDistance = 6;
      this.contactPanner.connect(impact);
    }

    this.ready = true;
    this.configure(this.config);
    document.addEventListener('visibilitychange', () => {
      if (document.hidden) {
        this.stopEnginePreview();
        this._lastT = 0;
        this.ctx.suspend()?.catch?.(() => {});
      } else this.resume();
    });
    this.resume();
    this.samplesReady = Promise.all([this.loadEngineSamples(), this.tyres.load()]);
  }

  loadEngineSamples() {
    const files = new Set();
    for (const bank of Object.values(ENGINE_RECORDINGS)) {
      if (bank.texture) files.add(bank.texture);
      for (const clip of bank.power || []) files.add(clip.file);
      for (const clip of bank.coast || []) files.add(clip.file);
    }
    return Promise.all([...files].map(async file => {
      try {
        const response = await fetch(new URL('../' + file, import.meta.url), { cache: 'force-cache' });
        if (!response.ok) throw new Error(`HTTP ${response.status}`);
        const buffer = await this.ctx.decodeAudioData(await response.arrayBuffer());
        prepareLoopBuffer(buffer, .025, true);
        if (this.ctx.state !== 'closed') this.sampleBuffers[file] = buffer;
      } catch (error) {
        console.warn(`Engine layer unavailable (${file}); using pulse synthesis.`, error);
      }
    }));
  }

  resume() {
    if (!this.ctx || document.hidden || this.ctx.state === 'running' || this.ctx.state === 'closed') return;
    try {
      this.ctx.resume()?.catch?.(() => {});
    } catch {
      // Browsers may require another direct user gesture; the next input retries resume().
    }
  }

  setMuted(m) {
    this.muted = m;
    if (m) { this.resetVoices(); this.stopEnginePreview(); }
    this.rampMaster();
  }

  configure(settings) {
    this.config = audioSettings(settings);
    if (!this.ready) return;
    const t = this.ctx.currentTime;
    const limit = AUDIO_QUALITY[this.config.audioQuality];
    this.maxRivals = this.config.audioQuality === 'auto' && (navigator.maxTouchPoints > 0 || navigator.hardwareConcurrency <= 4) ? 2 : limit;
    const model = this.config.audioOutput === 'headphones' && this.maxRivals > 1 ? 'HRTF' : 'equalpower';
    for (const voice of this._voices) {
      if (voice.panner) voice.panner.panningModel = model;
    }
    this.panningModel = model;
    this.master.channelCountMode = 'explicit';
    this.master.channelCount = this.config.audioOutput === 'mono' ? 1 : 2;
    const night = this.config.audioRange === 'night';
    automate(this.comp.threshold, night ? -24 : -10, t, .05);
    automate(this.comp.ratio, night ? 7 : 2.5, t, .05);
    for (const key of Object.keys(this.buses)) automate(this.buses[key].gain, mixLevel(this.config, key), t, .04);
    automate(this.previewVoiceMix.gain, mixLevel(this.config, 'engineVolume'), t, .04);
  }

  resetVoices() {
    this._prev = null;
    this._lastT = 0;
    this.voiceCount = 0;
    this._near.length = 0;
    if (!this.ctx) return;
    const t = this.ctx.currentTime;
    this.player?.quiet(t);
    this.tyres?.quiet(t);
    for (const voice of this._voices) {
      voice.quiet(t);
      voice.skid.set(1200, .83, 0, t);
      voice.targetCar = null;
    }
  }

  setRaceActive(active) {
    if (this.raceActive === active) return;
    this.raceActive = active;
    if (!active) this.resetVoices();
    if (this.mix) automate(this.mix.gain, active ? 1 : 0, this.ctx.currentTime, .035);
  }

  prepareGrid() {
    this.resetVoices();
    this._pendingStart = true;
    this._popCool = this._limiterCool = 0;
    this.eventUntil = 0;
  }

  mark(name, t) {
    this.event = name;
    this.eventUntil = t + 1.3;
  }

  startSound(profile, out, t) {
    if (profile.electric) return;
    const cold = clamp((55 - this.temperature) / 35, 0, 1);
    knock(out, this.grain, t, { dur: .14 + cold * .1, freq: 630, noise: .095, thud: 105, thudGain: .12, glide: 59 });
    this.mark('Запуск', t);
  }

  setVolume(v) {
    this.volume = Number.isFinite(v) ? clamp(v, 0, 1) : .6;
    if (!this.volume) { this.resetVoices(); this.stopEnginePreview(); }
    this.rampMaster();
  }

  rampMaster() {
    if (!this.master || !this.ctx) return;
    const t = this.ctx.currentTime;
    const target = this.muted ? 0 : this.volume;
    automate(this.master.gain, target, t, 0.018);
  }

  /** A short, repeatable idle-to-redline sample lets drivers compare cars in the garage. */
  previewEngine(spec, setup) {
    if (!this.ready || !spec || this.muted || !this.volume) return false;
    this.resume();
    this.stopEnginePreview();
    if (!this.previewVoice) {
      this.previewVoice = new EngineVoice(this.ctx, this.previewVoiceMix);
      this.previewVoice.sampleBank = this.sampleBuffers;
      this.previewTurboOsc = filteredTone(this.ctx, this.previewVoiceMix, 'triangle', 2700, 5.5);
      this.previewTurboOsc2 = filteredTone(this.ctx, this.previewVoiceMix, 'sine', 4000, 7);
      this.previewTurboAir = makeBed(this.ctx, this.previewVoiceMix, { type: 'bandpass', buffer: this.grain, q: .7 });
    }
    const voice = this.previewVoice;
    const started = this.ctx.currentTime;
    const profile = engineProfile(spec);
    this.startSound(profile, this.previewVoiceMix, started);
    const sample = { spec, powertrain: drivetrain(spec, setup), audioFreeRev: !profile.electric,
      throttle: 0, rpm: 0, speed: 0 };
    const options = { level: .91, lp: 7600, rear: .67 };
    let last = started;
    const tick = () => {
      if (this.ctx.state === 'closed' || document.hidden) return;
      if (this.ctx.state !== 'running') {
        this._previewRaf = requestAnimationFrame(tick);
        return;
      }
      const now = this.ctx.currentTime;
      const elapsed = now - started;
      if (elapsed >= 3.3) { this.stopEnginePreview(); return; }
      if (now - last >= .028) {
        sample.throttle = clamp((elapsed - .5) * 1.05, 0, 1) * (elapsed < 1.86 ? 1 : Math.exp(-(elapsed - 1.86) * 19));
        sample.rpm = lerp(sample.rpm, sample.throttle * .97, 1 - Math.exp(-(now - last) * (elapsed < 1.86 ? 4.2 : 2.7)));
        sample.speed = profile.electric ? sample.rpm * 25 : 0;
        options.dt = now - last;
        voice.set(sample, now, options);
        this.setTurboTones(sample, voice.boost, this.previewTurboOsc, this.previewTurboOsc2, this.previewTurboAir, now);
        last = now;
      }
      this._previewRaf = requestAnimationFrame(tick);
    };
    this._previewRaf = requestAnimationFrame(tick);
    return true;
  }

  stopEnginePreview() {
    if (this._previewRaf) cancelAnimationFrame(this._previewRaf);
    this._previewRaf = 0;
    if (this.previewVoice && this.ctx) {
      const t = this.ctx.currentTime;
      this.previewVoice.quiet(t);
      this.previewTurboOsc?.set(2700, 0, t);
      this.previewTurboOsc2?.set(4000, 0, t);
      this.previewTurboAir?.set(1500, 0.7, 0, t);
    }
  }

  // ------------------------------------------------------------------ per frame
  update(car, mode, world) {
    if (!this.ready || !car || this.ctx.state !== 'running' || !this.raceActive || this.muted || this.volume <= 0 || world?.state === 'idle') return;
    const start = performance.now();
    const ctx = this.ctx;
    const t = ctx.currentTime;
    const dt = clamp(t - (this._lastT || t), 0, .12);
    const profile = engineProfile(car.spec);
    this._lastT = t;
    this.mode = mode;
    if (this._pendingStart || this._activeSpec !== car.spec.id || (world?.state === 'countdown' && this._state && this._state !== 'countdown')) {
      if (this._activeSpec !== car.spec.id) this.temperature = 25;
      this._thermalT = t;
      this._activeSpec = car.spec.id;
      this._pendingStart = false;
      this._prev = null;
      this.startSound(profile, this.buses.engineVolume, t);
    }
    this._state = world?.state;
    this.listener(world, t);
    const m = MODE_TONE[mode] || MODE_TONE.chase;
    const underGantry = car.track?.theme === 'park' && car.surface && (car.surface.s < 11 || car.track.length - car.surface.s < 12);
    automate(this.wet.gain, this.maxRivals > 1 && underGantry ? .105 : 0, t, .15);
    const opts = this.vehicleOptions;
    opts.level = mode === 'tv' && world?.camera ? m.level / (1 + ((world.camera.distanceTo?.(car.pos) ?? 0) / 16) ** 2) : m.level;
    opts.lp = mode === 'cockpit' ? profile.cabin : m.lp;
    opts.rear = mode === 'chase' ? .95 : mode === 'hood' ? .1 : mode === 'cockpit' ? .42 : .7;
    opts.dt = dt;
    this.player.set(car, t, opts);
    this.textures(car, t, mode);
    this.transients(car, dt);
    this.rivals(car, world, t, dt);
    this.ambience(car, world, t);
    this.updateMs = lerp(this.updateMs, performance.now() - start, .07);
    if (this.config.audioQuality === 'auto' && this.updateMs > 1.2 && this.maxRivals > 2) this.maxRivals = 2;
    this.publishDiagnostics(car, t);
  }

  listener(world, t) {
    const node = this.ctx.listener;
    if (!node || !world?.camera || !world.fwd) return;
    const { camera: p, fwd: f } = world;
    if (node.positionX) {
      automate(node.positionX, p.x, t, .025);
      automate(node.positionY, p.y, t, .025);
      automate(node.positionZ, p.z, t, .025);
      automate(node.forwardX, f.x, t, .025);
      automate(node.forwardY, f.y, t, .025);
      automate(node.forwardZ, f.z, t, .025);
    } else {
      node.setPosition(p.x, p.y, p.z);
      node.setOrientation(f.x, f.y, f.z, 0, 1, 0);
    }
  }

  publishDiagnostics(car, t) {
    if (!this.config.audioDiagnostics || t < (this._diagnosticsAt || 0)) return;
    this._diagnosticsAt = t + .22;
    const panel = document.getElementById('audio-diagnostics');
    if (!panel) return;
    const s = this.player.signal;
    const c = this.roadContact;
    const surface = c.kerb > .2 ? 'поребрик' : c.runoff > .2 ? c.material : c.rough > .5 ? 'грубый асфальт' : 'асфальт';
    const tyre = Math.max(this.tyres.levels.front, this.tyres.levels.rear);
    const layers = [engineProfile(car.spec).electric ? 'мотор / инвертор' : 'впуск / выпуск'];
    if (car.electric?.regenKw > 2) layers.push('рекуперация '+Math.round(car.electric.regenKw)+' кВт');
    if (this.player.recorded) layers.push('запись');
    if (this.player.boost > .08) layers.push('турбо');
    if (tyre > .03) layers.push('скольжение');
    if (Math.abs(car.speed) > 12) layers.push('качение / воздух');
    panel.textContent = [
      car.spec.name + ' · ' + this.ctx.state,
      `${Math.round(s.rpm)} RPM · ${car.electric ? (car.reverse ? 'R' : 'D') : car.gear + ' пер.'} · ${Math.round(Math.abs(car.speed) * 3.6)} км/ч`,
      `Газ ${Math.round(s.throttle * 100)}% · нагрузка ${Math.round(s.load * 100)}% · ${Math.round(s.torque)} Н·м`,
      `${surface} · скольжение ${Math.round(tyre * 100)}% · ${Math.round(this.temperature)} °C (аудиомодель)`,
      layers.join(' · '),
      `${1 + this.voiceCount} машин · ${this.updateMs.toFixed(2)} мс / обновление`,
      t < this.eventUntil ? this.event : '',
    ].filter(Boolean).join('\n');
  }

  /**
   * The parts of the sound that are events rather than a bed: a gearbox that clacks whether the
   * driver or the automatic changed it, the wastegate letting go when the throttle closes, unburnt
   * fuel cracking on the overrun. Reading them off the car state means the game does not have to
   * remember to tell the audio about each one.
   */
  transients(car, dt) {
    this._popCool = Math.max(0, this._popCool - dt);
    this._limiterCool = Math.max(0, this._limiterCool - dt);
    const prev = this._prev || (this._prev = { gear: car.gear, throttle: car.throttle || 0, rpm: car.rpm });
    const throttle = car.throttle || 0;
    const profile = engineProfile(car.spec);
    if (profile.electric) return;
    const t = this.ctx.currentTime;

    if (car.gear !== prev.gear) {
      this.gearShift(car.gear, prev.gear, !!car.manual, profile);
      this.mark(car.gear > prev.gear ? 'Передача вверх' : 'Передача вниз', t);
      prev.gear = car.gear;
    }

    const boost = this.boost(car);
    // pressure escaping the intake the moment the driver lifts
    if (prev.throttle > 0.55 && throttle < 0.18 && prev.rpm > 0.42 && boost > 0.25) {
      this.blowOff(boost, profile);
      this.mark('Сброс наддува', t);
    }
    // crackle out of the exhaust on the overrun of a revvy engine
    if (prev.throttle > 0.6 && throttle < 0.1 && prev.rpm > 0.55 && this._popCool <= 0) {
      this.overrunPop(clamp((prev.rpm - 0.5) * 2, 0, 1), profile);
    }
    // the limiter stutters while it is held, it does not pop once and stop
    if (car.overRev && (car.powerCut ?? 1) < .2 && this._limiterCool <= 0) {
      this._limiterCool = 0.06 + Math.random() * 0.07;
      this.limiterPop(0.55 + Math.random() * 0.45, profile);
      this.mark('Отсечка', t);
    }
    prev.throttle = throttle;
    prev.rpm = car.rpm;
  }

  /** The spool estimate comes from the engine voice; physics has no pressure sensor. */
  boost(car) {
    return this.player?.profileId === car.spec?.id ? this.player.boost : 0;
  }

  textures(car, t, mode) {
    const speed = Math.abs(car.speed || 0);
    const contact = contactMix(car, this.roadContact);
    const rough = contact.runoff;
    const grip = contact.road;
    const profile = engineProfile(car.spec);
    const cabin = mode === 'cockpit' ? .72 + .19 * profile.transfer : 1;
    const cornerLoad = clamp(Math.abs(car.lastLatAccel || 0) / 3.4, 0, 1);

    this.road.set(145 + speed * 3 + cornerLoad * 28 + contact.rough * 160, .75,
      Math.min(.045, (speed / 44) ** 1.5 * .024) * grip * cabin, t);
    const runoff = rough * clamp(speed / 32, 0, 1);
    const grass = contact.material === 'трава';
    this.surface.set((grass ? 430 : 970) + speed * 18, 1.1, runoff * (grass ? .045 : .075) * cabin, t);
    this.surfaceLow.set(175 + speed * 10, .75, runoff * .079 * cabin, t);
    this.surfaceGrain.set(2500 + speed * 22, .55, grass ? 0 : runoff * .025 * cabin, t);
    if (this.kerbPanner) automate(this.kerbPanner.pan, clamp((contact.right - contact.left) * 1.4, -.55, .55), t, .06);
    this.kerb.set(105 + speed * 6, .78, contact.kerb * clamp(speed / 24, 0, 1) *
      (.045 + .022 * Math.sin((car.surface?.s ?? 0) * 6)) * cabin, t);

    this.tyres.update(car, mode, t, contact);
    const brake = clamp(car.brake || 0, 0, 1);
    const lock = clamp((-Math.min(car.kapF || 0, car.kapR || 0) - .17) * 2, 0, 1);
    this.brakes.set(1100 + speed * 18, 1.35, brake ** 2 * clamp(speed / 23, 0, 1) * (.008 + lock * .017) * cabin, t);
    const unload = 1 - Math.min(car.contact?.[0] ?? 1, car.contact?.[1] ?? 1);
    if (unload > .15 && (this._lastUnload ?? 0) < .11 && speed > 7 && t > (this._nextBump || 0)) {
      this._nextBump = t + .20;
      knock(this.buses.roadVolume, this.grain, t, { dur: .09, freq: 430, noise: unload * .22, thud: 78, thudGain: unload * .31 });
      this.mark('Ход подвески', t);
    }
    this._lastUnload = unload;

    // Relative airflow is driven by speed and sideslip. Slow, shallow frequency movement gives it
    // a changing rush; cockpit gets muffled pressure, while exterior cameras retain more airy top.
    const lateral = Math.abs(car.lateralSpeed || 0);
    const sideSlip = clamp(lateral / Math.max(10, speed * 0.42), 0, 1);
    const airSpeed = speed * (1 + sideSlip * 0.12);
    if (this.windPanner) {
      const pan = clamp(-(car.lateralSpeed || 0) / 52, -0.24, 0.24);
      automate(this.windPanner.pan, pan, t, 0.16);
    }
    const windPower = Math.pow(clamp(airSpeed / 76, 0, 1.05), 1.9);
    // Several slow, non-synchronous pressure changes keep the airflow from sounding like a flat
    // noise generator. Speed sets the bed; sideslip and gusts change its shape around the car.
    const gust = 0.84 + 0.12 * Math.sin(t * 0.31) + 0.055 * Math.sin(t * 0.79 + 1.2)
      + 0.025 * Math.sin(t * 1.63 + 0.4);
    const windMode = WIND_MIX[mode] || WIND_MIX.chase;
    const turbulence = .82 + .18 * Math.sin(t * (1.7 + airSpeed * .016) + Math.sin(t * .41) * 2.2);
    const seal = mode === 'cockpit' ? clamp(profile.cabin / 4100, .42, 1) : 1;
    const highSpeed = clamp((airSpeed - 34) / 39, 0, 1);
    const aero = clamp(((car.setup?.values?.wing ?? 10) - 10) / 15, -.4, .6);
    this.windBody.set(125 + airSpeed * 3.7 + 24 * gust, .52,
      .03 * windPower * gust * windMode.body * turbulence, t);
    this.windAir.set(260 + airSpeed * 13 + sideSlip * 140 + 38 * gust, .56,
      windPower * (.005 + highSpeed * .004 + sideSlip * .003) * windMode.air * seal * gust, t);
    this.windBuffet.set(63 + airSpeed * 1.32 + sideSlip * 42, .67,
      this.maxRivals > 1 ? windPower * (.002 + sideSlip * .005 + rough * .001) * windMode.buffet *
        (1 + highSpeed * aero * .23) * (1.76 - turbulence) : 0, t);

    // barrier scrape while a flank is rubbing and the car is still sliding sideways
    const lat = car.impact > 0.05
      ? Math.abs((car.vx || 0) * (car.right ? car.right.x : 1) + (car.vz || 0) * (car.right ? car.right.z : 0))
      : 0;
    const want = car.impact > 0.05 && lat > 2.2 ? clamp(lat / 12, 0, 1) : 0;
    this._scrapeLevel = lerp(this._scrapeLevel, want, 0.2);
    this.scrape.set(2600 + this._scrapeLevel * 900, 2.4, this._scrapeLevel * 0.09, t);

    // Turbo follows the spool estimate; gearbox mesh follows the driven wheels.
    const b = this.boost(car);
    this.setTurboTones(car, b, this.turboOsc, this.turboOsc2, this.turboAir, t);
    const signal = this.player.signal;
    const diff = clamp(Math.abs((car.kapF || 0) - (car.kapR || 0)), 0, .6);
    const whine = clamp(speed / 13, 0, 1) * (.0018 + signal.effort * .013 + signal.coast * .004 + diff * .009);
    this.gearWhine.set(clamp(signal.meshHz, 48, 4600), whine * profile.whine * (mode === 'cockpit' ? 1.18 : .75), t);
    const coolTarget = 25 + (profile.electric ? 42 : 76) * (.50 + signal.effort * .70) - Math.min(speed * .29, 19);
    this.temperature = lerp(this.temperature, coolTarget, clamp((this._thermalT ? t - this._thermalT : 0) / 49, 0, .01));
    this._thermalT = t;
    const fanOn = clamp((this.temperature - (profile.electric ? 47 : 81)) / 12, 0, 1);
    this.fan.set(385 + fanOn * 330, .64, fanOn * .014 / (1 + speed * .08), t);
  }

  setTurboTones(car, boost, primary, overtone, air, t) {
    const p = engineProfile(car.spec);
    const whistle = p.whistleHz + boost * p.whistleSweep + (car.rpm || 0) * p.whistleSweep * 0.16;
    primary.set(whistle, boost * p.whistleGain * 0.46, t);
    overtone.set(whistle * 1.47, boost * p.whistleGain * 0.12, t);
    air.set(1250 + boost * 1800 + (car.rpm || 0) * 420, 0.7, boost * 0.021, t);
  }

  rivals(car, world, t, dt) {
    const list = world?.cars || [];
    const cam = world?.camera || car.pos;
    const forward = world?.fwd || car.forward;
    const cockpit = this.mode === 'cockpit';
    const limit = this.config.rivalVolume > .001 ? this.maxRivals : 0;
    const range = limit > 2 ? 125 : limit > 1 ? 90 : 58;
    const chosen = this._near;
    chosen.length = 0;
    for (const rival of list) {
      if (rival === car || !rival.pos) continue;
      const d = Math.hypot(rival.pos.x - cam.x, rival.pos.z - cam.z);
      if (d > range) continue;
      const retained = this._voices.some(voice => voice.targetCar === rival);
      const priority = d * (retained ? .83 : 1);
      let i = chosen.length;
      while (i > 0 && chosen[i - 1].priority > priority) i--;
      if (i >= limit) continue;
      const entry = this._candidates.get(rival) || {};
      entry.car = rival;
      entry.d = d;
      entry.priority = priority;
      this._candidates.set(rival, entry);
      chosen.splice(i, 0, entry);
      if (chosen.length > limit) chosen.pop();
    }
    while (this._voices.length < chosen.length) {
      const voice = new EngineVoice(this.ctx, this.buses.rivalVolume, { spatial: true });
      voice.sampleBank = this.sampleBuffers;
      if (voice.panner) voice.panner.panningModel = this.panningModel;
      voice.skid = makeBed(this.ctx, voice.panner || this.buses.rivalVolume, { buffer: this.grain, q: .83 });
      this._voices.push(voice);
    }
    for (const voice of this._voices) {
      if (!chosen.some(entry => entry.car === voice.targetCar)) voice.targetCar = null;
    }
    for (const entry of chosen) {
      const rival = entry.car;
      const voice = this._voices.find(v => v.targetCar === rival) || this._voices.find(v => !v.targetCar);
      voice.targetCar = rival;
      const d = Math.max(1, entry.d);
      const dx = rival.pos.x - cam.x;
      const dz = rival.pos.z - cam.z;
      const profile = engineProfile(rival.spec);
      const exhaustZ = profile.electric ? profile.motorZ : profile.exhaustZ;
      const direction = rival.forward;
      voice.position(rival.pos.x + (direction?.x || 0) * exhaustZ, rival.pos.y + .55,
        rival.pos.z + (direction?.z || 0) * exhaustZ, t);
      const closing = -(((rival.vx || 0) - (car.vx || 0)) * dx + ((rival.vz || 0) - (car.vz || 0)) * dz) / d;
      const behind = forward && dx * forward.x + dz * forward.z < 0;
      const facing = direction ? (dx * direction.x + dz * direction.z) / d : 0;
      const opts = this.rivalOptions;
      opts.dop = clamp(343 / (343 - closing * .75), .86, 1.17);
      opts.lp = clamp((cockpit ? 2950 : 7700) - d * 31 - (behind ? 450 : 0), 850, 7600);
      opts.level = .76 / (1 + (d / 12) ** 2) * (cockpit ? .62 : 1) * (behind ? .8 : 1);
      opts.rear = clamp(.5 + facing * .5, 0, 1);
      opts.intake = d < 32 && limit > 1;
      opts.recordings = d < (voice.recorded ? 32 : 26) && limit > 1;
      opts.dt = dt;
      voice.set(rival, t, opts);
      const slip = clamp((rival.drifting || 0) - .13, 0, .78);
      voice.skid.set(1150 + Math.abs(rival.speed || 0) * 25, .83, d < 32 ? slip * opts.level * .08 : 0, t);
    }
    for (const voice of this._voices) {
      if (voice.targetCar) continue;
      voice.quiet(t);
      voice.skid.set(1200, .83, 0, t);
    }
    this.voiceCount = chosen.length;
  }

  ambience(car, world, t) {
    const state = world && world.state;
    const near = car.surface && car.surface.s !== undefined
      ? Math.min(car.surface.s, world && world.length ? Math.max(0, world.length - car.surface.s) : 1e9)
      : 1e9;
    // the grandstand is at the start line: the crowd swells there, and again at the flag
    let level = car.track?.theme === 'park' ? clamp(1 - near / 190, 0, 1) : 0;
    if (state === 'countdown' && car.track?.theme === 'park') level = Math.max(level, 0.75);
    if (state === 'finished' && car.track?.theme === 'park') level = Math.max(level, 0.55);
    // Three distant bands and slow crowd swells read as a grandstand, not a static noise loop.
    const swell = 0.78 + 0.16 * Math.sin(t * 0.83) + 0.06 * Math.sin(t * 2.1 + 0.7);
    const bed = level * swell * (this.mode === 'cockpit' ? .4 : 1);
    this.crowdLow.set(210, 0.75, Math.min(0.008, bed * 0.007), t);
    this.crowd.set(760 + 95 * Math.sin(t * 0.37), 1.05, Math.min(0.016, bed * 0.014), t);
    this.crowdAir.set(1840 + 210 * Math.sin(t * 0.61 + 1.3), 0.9, this.maxRivals > 1 ? Math.min(0.007, bed * 0.006) : 0, t);
  }

  // ------------------------------------------------------------------ one-shots
  /** Gear change: a mechanical clack, softer if an automatic box did it. */
  gearShift(to, from, manual, prof = FALLBACK) {
    if (!this.ready) return;
    const up = to > from;
    const sequential = manual && prof.gearbox === 'sequential';
    const t = this.ctx.currentTime;
    knock(this.buses.gearboxVolume, this.noise, t, {
      dur: sequential ? .034 : manual ? .07 : .045,
      freq: (manual ? (up ? prof.shiftHz : prof.shiftHz * 0.72) : prof.shiftHz * 0.58),
      noise: (manual ? 0.16 : 0.1) * prof.shift,
      thud: sequential ? 174 : manual ? 150 : 95,
      thudGain: (manual ? 0.16 : 0.09) * prof.shift,
    });
    burst(this.ctx, this.buses.gearboxVolume, this.noise, t + 0.006, {
      dur: manual ? 0.022 : 0.016,
      freq: prof.shiftHz * (up ? 1.2 : 0.8),
      glide: prof.shiftHz * (up ? 0.78 : 0.56),
      q: 2.8,
      gain: (manual ? 0.045 : 0.026) * prof.shift,
    });
  }

  /** Grinding into a gear that is not there: a short, unsatisfying clunk. */
  shiftRefused() {
    if (!this.ready || this.muted || this.ctx.state !== 'running') return;
    const t = this.ctx.currentTime;
    knock(this.buses.gearboxVolume, this.grain, t, { dur: 0.09, freq: 700, noise: 0.05, thud: 110, thudGain: 0.05 });
  }

  /** Rev limiter: a burst of unburnt fuel popping in the exhaust. */
  limiterPop(strength, prof = FALLBACK) {
    if (!this.ready) return;
    this.pop(Math.min(1, strength) * prof.crackle, prof);
  }

  /** Lift-off after a hard pull -- crackle on the overrun. */
  overrunPop(strength, prof = FALLBACK) {
    if (!this.ready) return;
    if (this._popCool > 0) return;
    this._popCool = 0.12;
    this.pop(strength * prof.crackle, prof);
  }

  pop(strength, prof = FALLBACK) {
    if (strength < 0.08) return;
    const t = this.ctx.currentTime;
    // Exhaust afterfire is a short pressure crack with a low pipe body, not a square-wave beep.
    burst(this.ctx, this.buses.engineVolume, this.noise, t, {
      dur: 0.035 + strength * 0.025,
      freq: clamp(prof.bovHz * 0.32 + strength * 620, 680, 3200),
      glide: Math.max(240, prof.bovHz * 0.21),
      q: 1.3,
      gain: 0.18 * strength,
    });
    burst(this.ctx, this.buses.engineVolume, this.grain, t + 0.003, {
      dur: 0.07,
      freq: clamp(prof.pipeHz * (0.8 + strength * 0.25), 180, 1400),
      glide: Math.max(100, prof.pipeHz * 0.55),
      q: 1.1,
      gain: 0.07 * strength,
    });
  }

  /** Turbo blow-off: the pressure escaping, right after the throttle snaps shut. */
  blowOff(level, prof = FALLBACK) {
    if (!this.ready || this.muted || this.ctx.state !== 'running') return;
    const t = this.ctx.currentTime;
    burst(this.ctx, this.buses.engineVolume, this.noise, t, {
      dur: 0.2 + (prof.spoolOut || 0.2) * 0.35, freq: prof.bovHz, glide: prof.bovHz * 0.38, q: 3.2, gain: 0.095 * clamp(level, 0, 1),
    });
  }

  /** Into the barriers: low composite thud with a debris tail. */
  wallHit(strength) {
    if (!this.ready || !this.raceActive || this.muted || this.ctx.state !== 'running') return;
    const t = this.ctx.currentTime;
    if (t < (this._impactAt || 0)) return;
    this._impactAt = t + .14;
    this.mark('Ограждение', t);
    const out = this.buses.impactVolume;
    const s = clamp(strength, .04, 1);
    knock(out, this.noise, t, { dur: 0.16, freq: 420, noise: 0.3 * s, thud: 96, thudGain: 0.3 * s, glide: 44 });
    burst(this.ctx, out, this.grain, t + 0.05, { dur: 0.42 * s + 0.1, freq: 1700, glide: 500, q: 0.9, gain: 0.1 * s });
  }

  /** Wheel-to-wheel: sheet metal, so inharmonic rings rather than a thud. */
  contactHit(strength, position) {
    if (!this.ready || !this.raceActive || this.muted || this.ctx.state !== 'running') return;
    const t = this.ctx.currentTime;
    if (t < (this._impactAt || 0)) return;
    this._impactAt = t + .14;
    const out = position && this.contactPanner ? this.contactPanner : this.buses.impactVolume;
    if (out === this.contactPanner) {
      if (out.positionX) {
        out.positionX.setValueAtTime(position.x, t);
        out.positionY.setValueAtTime(position.y + .6, t);
        out.positionZ.setValueAtTime(position.z, t);
      } else out.setPosition(position.x, position.y + .6, position.z);
    }
    this.mark('Контакт машин', t);
    const s = clamp(strength, .04, 1);
    burst(this.ctx, out, this.noise, t, { dur: 0.045, freq: 2850, glide: 820, q: 1.4, gain: 0.25 * s });
    knock(out, this.grain, t + 0.004, { dur: 0.11, freq: 480, noise: 0.13 * s, thud: 94, thudGain: 0.18 * s, glide: 66 });
    // Inharmonic body-panel modes sit in the midrange; the former 1.6 and 2.4 Hz "resonances"
    // were subsonic and could never make a believable metal contact.
    for (const [freq, dur, gain, q] of [[390, 0.22, 0.12, 3.2], [780, 0.17, 0.075, 2.6], [1460, 0.1, 0.045, 2]]) {
      burst(this.ctx, out, this.grain, t + 0.008, { dur, freq, glide: freq * 0.9, q, gain: gain * s });
    }
  }

  /** Short UI tone, independent of the race bus. */
  blip(freq = 620, dur = 0.09, type = 'square', gain = 0.16, out = this.uiMix) {
    if (!this.ready) return;
    const ctx = this.ctx;
    const o = ctx.createOscillator();
    const g = ctx.createGain();
    const f = ctx.createBiquadFilter();
    f.type = 'lowpass';
    f.frequency.value = Math.min(9000, freq * 3.2);
    o.type = type;
    o.frequency.value = freq;
    o.connect(g).connect(f).connect(out);
    const t = ctx.currentTime;
    g.gain.setValueAtTime(0.0001, t);
    g.gain.linearRampToValueAtTime(gain, t + 0.008);
    g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    o.start(t);
    o.stop(t + dur + 0.02);
    o.onended = () => { o.disconnect(); g.disconnect(); f.disconnect(); };
  }

  ui(kind) {
    if (!this.ready || this.muted || this.ctx.state !== 'running') return;
    const t = this.ctx.currentTime;
    if (kind === 'click') {
      burst(this.ctx, this.uiMix, this.noise, t, { dur: 0.016, freq: 2350, q: 1.7, gain: 0.035 });
    } else if (kind === 'back') {
      knock(this.uiMix, this.grain, t, { dur: 0.04, freq: 520, noise: 0.024, thud: 150, thudGain: 0.025, glide: 110 });
    } else if (kind === 'select') {
      burst(this.ctx, this.uiMix, this.noise, t, { dur: 0.022, freq: 1500, q: 1.4, gain: 0.03 });
    } else if (kind === 'error') {
      knock(this.uiMix, this.grain, t, { dur: 0.08, freq: 320, noise: 0.05, thud: 88, thudGain: 0.04, glide: 76 });
    }
  }

  countdownStep(index) {
    if (!this.ready) return;
    if (index < 5) {
      // A restrained timing signal with a physical relay tick; avoid the long arcade triangle beep.
      this.blip(760 + index * 34, 0.16, 'sine', 0.055);
      burst(this.ctx, this.uiMix, this.noise, this.ctx.currentTime, { dur: 0.018, freq: 1950, q: 1.5, gain: 0.045 });
    } else {
      this.blip(1040, 0.3, 'sine', 0.085);
      this.blip(1560, 0.24, 'sine', 0.035);
      knock(this.uiMix, this.noise, this.ctx.currentTime, { dur: 0.11, freq: 720, noise: 0.08, thud: 66, thudGain: 0.12 });
    }
  }

  /** Crossing the line: a short swell, not a beep. */
  lapChime() {
    if (!this.ready || this.muted || this.ctx.state !== 'running') return;
    const t = this.ctx.currentTime;
    burst(this.ctx, this.uiMix, this.grain, t, { dur: 0.24, freq: 620, glide: 2200, q: 0.65, gain: 0.036 });
  }

  finishFanfare(rank) {
    if (!this.ready || this.muted || this.ctx.state !== 'running') return;
    const t = this.ctx.currentTime;
    const podium = rank === 1 ? 1 : rank <= 3 ? 0.78 : 0.58;
    burst(this.ctx, this.uiMix, this.grain, t, { dur: 0.64, freq: 420, glide: 1760, q: 0.6, gain: 0.055 * podium });
    knock(this.uiMix, this.noise, t + 0.035, { dur: 0.14, freq: 360, noise: 0.04 * podium, thud: 64, thudGain: 0.09 * podium, glide: 48 });
  }

  respawn() {
    if (!this.ready || this.muted || this.ctx.state !== 'running') return;
    const t = this.ctx.currentTime;
    burst(this.ctx, this.uiMix, this.grain, t, { dur: 0.3, freq: 440, glide: 2400, q: 0.65, gain: 0.075 });
    knock(this.uiMix, this.noise, t + 0.02, { dur: 0.1, freq: 260, noise: 0.06, thud: 72, thudGain: 0.11, glide: 54 });
  }

  horn() {
    if (!this.ready || this.muted || this.ctx.state !== 'running') return;
    const t = this.ctx.currentTime;
    for (const fundamental of [405, 480]) {
      for (const [partial, level] of [[1, 0.043], [2, 0.009]]) {
        const o = this.ctx.createOscillator();
        const g = this.ctx.createGain();
        const f = this.ctx.createBiquadFilter();
        o.type = 'sine';
        o.frequency.value = fundamental * partial;
        o.detune.value = Math.random() * 5 - 2.5;
        f.type = 'lowpass';
        f.frequency.value = 1900;
        g.gain.setValueAtTime(0.0001, t);
        g.gain.linearRampToValueAtTime(level, t + 0.018);
        g.gain.setValueAtTime(level, t + 0.29);
        g.gain.exponentialRampToValueAtTime(0.0001, t + 0.39);
        o.connect(f).connect(g).connect(this.mix);
        o.start(t);
        o.stop(t + 0.42);
        o.onended = () => { o.disconnect(); f.disconnect(); g.disconnect(); };
      }
    }
  }
}

// ---------------------------------------------------------------- voices
/**
 * One engine. A recorded loop carries the rough, physical engine body; harmonic orders follow the
 * firing rate, with filtered exhaust/intake textures and a changing spectrum for revs and load.
 */
function makeBed(ctx, out, o = {}) {
  const src = ctx.createBufferSource();
  src.buffer = o.buffer || ctx._sharedNoise;
  src.loop = true;
  src.loopStart = src.buffer.apexLoopStart || 0;
  const f = ctx.createBiquadFilter();
  f.type = o.type || 'bandpass';
  f.Q.value = o.q === undefined ? 1 : o.q;
  f.frequency.value = 800;
  const g = ctx.createGain();
  g.gain.value = 0;
  if (o.highpass) {
    const hp = ctx.createBiquadFilter();hp.type = 'highpass';hp.frequency.value = o.highpass;hp.Q.value = 0.55;
    src.connect(hp).connect(f);
  } else src.connect(f);
  f.connect(g).connect(out);
  src.start(ctx.currentTime, src.loopStart + Math.random() * 2.4);
  return {
    set(freq, q, gain, t) {
      automate(f.frequency, clamp(freq, 20, 19000), t, 0.05);
      if (q !== undefined) automate(f.Q, clamp(q, 0.2, 20), t, 0.06);
      automate(g.gain, clamp(gain, 0, 0.5), t, 0.06);
    },
  };
}

function filteredTone(ctx, out, type, freq, q) {
  const o = ctx.createOscillator();
  o.type = type;
  const f = ctx.createBiquadFilter();
  f.type = 'bandpass';
  f.frequency.value = freq;
  f.Q.value = q || 3;
  const g = ctx.createGain();
  g.gain.value = 0;
  o.connect(f).connect(g).connect(out);
  o.start(ctx.currentTime);
  return {
    set(hz, gain, t) {
      automate(o.frequency, clamp(hz, 20, 19000), t, 0.04);
      automate(f.frequency, clamp(hz * 1.02, 20, 19000), t, 0.04);
      automate(g.gain, clamp(gain, 0, 0.3), t, 0.05);
    },
  };
}

/** One-shot filtered noise: the shape of a scrape, a snap, a wash of debris. */
function burst(ctx, out, buffer, t, o) {
  const src = ctx.createBufferSource();
  src.buffer = buffer;
  const f = ctx.createBiquadFilter();
  f.type = o.type || 'bandpass';
  f.Q.value = o.q === undefined ? 1 : o.q;
  f.frequency.setValueAtTime(o.freq, t);
  if (o.glide) f.frequency.exponentialRampToValueAtTime(Math.max(60, o.glide), t + o.dur);
  const g = ctx.createGain();
  g.gain.setValueAtTime(0.0001, t);
  g.gain.linearRampToValueAtTime(Math.max(0.0002, o.gain), t + 0.006);
  g.gain.exponentialRampToValueAtTime(0.0001, t + o.dur);
  src.connect(f).connect(g).connect(out);
  src.start(t, Math.random() * (buffer.duration - o.dur - 0.05));
  src.stop(t + o.dur + 0.05);
  src.onended = () => { src.disconnect(); f.disconnect(); g.disconnect(); };
}

/** A hit: a body note falling in pitch under a snap of noise. */
function knock(out, buffer, t, o) {
  const ctx = out.context;
  const src = ctx.createBufferSource();
  src.buffer = buffer;
  const f = ctx.createBiquadFilter();
  f.type = 'lowpass';
  f.frequency.setValueAtTime(o.freq, t);
  f.frequency.exponentialRampToValueAtTime(Math.max(80, o.freq * 0.25), t + o.dur);
  const ng = ctx.createGain();
  ng.gain.setValueAtTime(Math.max(0.0001, o.noise), t);
  ng.gain.exponentialRampToValueAtTime(0.0001, t + o.dur);
  src.connect(f).connect(ng).connect(out);
  src.start(t, 0.2);
  src.stop(t + o.dur + 0.05);

  const o2 = ctx.createOscillator();
  const g2 = ctx.createGain();
  o2.type = 'sine';
  o2.frequency.setValueAtTime(o.thud, t);
  o2.frequency.exponentialRampToValueAtTime(o.glide || o.thud * 0.55, t + o.dur);
  g2.gain.setValueAtTime(0.0001, t);
  g2.gain.linearRampToValueAtTime(Math.max(0.0002, o.thudGain), t + 0.005);
  g2.gain.exponentialRampToValueAtTime(0.0001, t + o.dur * 1.6);
  o2.connect(g2).connect(out);
  o2.start(t);
  o2.stop(t + o.dur * 1.7);
  src.onended = () => { src.disconnect(); f.disconnect(); ng.disconnect(); };
  o2.onended = () => { o2.disconnect(); g2.disconnect(); };
}

function prepareLoopBuffer(buffer, seconds = 0.025, normalize = false) {
  const fade = Math.min(Math.floor(buffer.sampleRate * seconds), Math.floor(buffer.length / 4));
  for (let channel = 0; channel < buffer.numberOfChannels; channel++) {
    const data = buffer.getChannelData(channel);
    for (let i = 0; i < fade; i++) {
      const u = i / Math.max(1, fade - 1);
      data[data.length - fade + i] = data[data.length - fade + i] * (1 - u) + data[i] * u;
    }
  }
  if (normalize) {
    let energy = 0, peak = 0;
    for (let channel = 0; channel < buffer.numberOfChannels; channel++) for (const value of buffer.getChannelData(channel)) {
      energy += value * value;peak = Math.max(peak, Math.abs(value));
    }
    const rms = Math.sqrt(energy / (buffer.length * buffer.numberOfChannels));
    const gain = Math.min(2.1, 0.13 / Math.max(0.001, rms), 0.88 / Math.max(0.001, peak));
    for (let channel = 0; channel < buffer.numberOfChannels; channel++) {
      const data = buffer.getChannelData(channel);for (let i = 0; i < data.length; i++) data[i] *= gain;
    }
  }
  buffer.apexLoopStart = fade / buffer.sampleRate;
}

function noiseBuffer(ctx, seconds, kind) {
  const len = Math.floor(ctx.sampleRate * seconds);
  const buf = ctx.createBuffer(2, len, ctx.sampleRate);
  for (let ch = 0; ch < 2; ch++) {
    const d = buf.getChannelData(ch);
    const raw = new Float32Array(len);
    if (kind === 'pink') {
      // Paul-Kellet's multi-pole pink-noise filter keeps energy across the low and mid air bands.
      // The old one-pole smoother was then hard-clipped, which reintroduced a fizzy top end and
      // made airflow resemble static. Soft saturation keeps the bed safely below full scale.
      let b0 = 0; let b1 = 0; let b2 = 0; let b3 = 0; let b4 = 0; let b5 = 0; let b6 = 0;
      for (let i = 0; i < len; i++) {
        const w = Math.random() * 2 - 1;
        b0 = 0.99886 * b0 + w * 0.0555179;
        b1 = 0.99332 * b1 + w * 0.0750759;
        b2 = 0.96900 * b2 + w * 0.1538520;
        b3 = 0.86650 * b3 + w * 0.3104856;
        b4 = 0.55000 * b4 + w * 0.5329522;
        b5 = -0.7616 * b5 - w * 0.0168980;
        const pink = b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362;
        b6 = w * 0.115926;
        raw[i] = Math.tanh(pink * 0.34);
      }
    } else {
      for (let i = 0; i < len; i++) raw[i] = Math.random() * 2 - 1;
    }

    if (kind === 'pink') {
      let mean = 0, energy = 0;for (const value of raw) mean += value;mean /= len;
      for (const value of raw) energy += (value - mean) ** 2;
      const gain = 0.2 / Math.max(0.001, Math.sqrt(energy / len));
      for (let i = 0; i < len; i++) raw[i] = (raw[i] - mean) * gain;
    }
    d.set(raw);
  }
  prepareLoopBuffer(buf, 0.035);
  if (!ctx._sharedNoise) ctx._sharedNoise = buf;
  return buf;
}

/**
 * Room, built rather than recorded: an exponential noise tail with a handful of discrete
 * early reflections, which is what a car driving past an earth bank actually returns.
 */
function corridorImpulse(ctx) {
  const sr = ctx.sampleRate;
  const dur = 0.3;
  const len = Math.floor(sr * dur);
  const out = ctx.createBuffer(2, len, sr);
  const taps = [[0.008, 0.5], [0.017, 0.36], [0.031, 0.28], [0.052, 0.2], [0.079, 0.14], [0.13, 0.09]];
  for (let ch = 0; ch < 2; ch++) {
    const d = out.getChannelData(ch);
    for (let i = 0; i < len; i++) {
      const tt = i / sr;
      const decay = Math.exp(-tt * 16);
      // noise whose own high end fades with the tail, like real air absorption
      d[i] = (Math.random() * 2 - 1) * decay * (i % 3 === 0 ? 1 : 0.55);
    }
    for (const [at, amp] of taps) {
      const idx = Math.floor((at + ch * 0.0022) * sr);
      if (idx < len) d[idx] += amp * (ch ? -1 : 1);
    }
  }
  return out;
}

function softCurve() {
  const n = 2048;
  const c = new Float32Array(n);
  for (let i = 0; i < n; i++) {
    const x = (i / (n - 1)) * 2 - 1;
    c[i] = Math.tanh(x * 1.25) / 1.06;
  }
  return c;
}
