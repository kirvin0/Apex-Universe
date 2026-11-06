import test from 'node:test';
import assert from 'node:assert/strict';
import { audioSettings, contactMix, engineState } from '../src/audio-state.js';
import { ENGINE_RECORDINGS, engineProfile, recordingsFor } from '../src/audio-profiles.js';
import { drivetrain, factorySetup, rpmAt } from '../src/tuning.js';

const ids = ['aurora','veloce','nord','kerbside','tempest','cinder','pinnacle','volt','stratos','apex-gt'];
const specFor = id => ({ id, body: { track: 1.6, wheelR: .34 }, phys: { top: 75, base: 9, mass: 1, wb: 2.65 } });
const carFor = id => {
  const spec = specFor(id);
  return { spec, phys: spec.phys, powertrain: drivetrain(spec), rpm: .4, gear: 2, speed: 20,
    drivenWheelSpeed: 20, throttle: .8, contact: [1, 1] };
};

test('ten powertrain profiles are distinct and align with hardware; Volt has no combustion assets', () => {
  const profiles = ids.map(id => engineProfile({ id }));
  assert.equal(new Set(profiles.map(p => p.layout)).size, 10);
  assert.equal(new Set(profiles.map(p => JSON.stringify(p.pulses))).size, 10);
  ids.forEach((id, i) => {
    const car = carFor(id);
    const p = profiles[i];
    assert.equal(p.pulses.length, p.cyl);
    assert.equal(p.electric, car.powertrain.electric);
    assert.equal(p.turbo > 0, car.powertrain.turbo);
    assert.equal(p.idle, car.powertrain.idle);
    assert.equal(p.redline, car.powertrain.redline);
  });
  assert.equal(ENGINE_RECORDINGS.volt, undefined);
  assert.equal(ENGINE_RECORDINGS.cinder, undefined);
});

test('sound follows crank RPM from actual ratios, torque cut, coast and driven wheel speed', () => {
  const car = carFor('nord');
  const profile = engineProfile(car.spec);
  const motor = car.powertrain;
  function rpmFromGearing() {
    car.rpm = (rpmAt(car.powertrain, car.drivenWheelSpeed, car.gear) - motor.idle) / (motor.redline - motor.idle);
    return engineState(car, profile, {});
  }
  const second = rpmFromGearing();
  car.gear = 3;
  const third = rpmFromGearing();
  assert.ok(third.rpm < second.rpm);
  const setup = factorySetup(car.spec);
  setup.values.finalDrive *= 1.08;
  car.powertrain = drivetrain(car.spec, setup);
  const shorter = rpmFromGearing();
  assert.ok(Math.abs(shorter.rpm / third.rpm - 1.08) < 1e-9);
  assert.ok(shorter.meshHz > third.meshHz);
  car.drivenWheelSpeed *= 1.16;
  const spinning = rpmFromGearing();
  assert.ok(spinning.rpm > shorter.rpm);
  car.shiftFlash = .1;
  car.powerCut = .18;
  const shift = engineState(car, profile, {});
  assert.ok(shift.torque < spinning.torque * .2 && shift.engagement === .18);
  car.powerCut = 1;
  car.shiftFlash = 0;
  car.throttle = 0;
  const coast = engineState(car, profile, {});
  assert.ok(coast.coast > .5 && coast.torque === 0 && coast.load < spinning.load);
  car.throttle = .9;
  car.audioFreeRev = true;
  const free = engineState(car, profile, {});
  assert.ok(free.load < spinning.load && free.engagement === 0);
});

test('wheel footprint mixes asphalt, kerb and runoff; straights without kerbs stay gravel', () => {
  const car = carFor('nord');
  Object.assign(car, { forward: { x: 0, z: 1 }, right: { x: 1, z: 0 },
    track: { theme: 'park', halfWidth: 6, kerbWidth: 1, apron: 11, rx: [1], rz: [0], radius: [100] },
    surface: { index: 0, lateral: 5.8 } });
  const both = contactMix(car, {});
  assert.equal(both.road, .5);
  assert.equal(both.kerb, .5);
  assert.equal(both.left, 0);
  assert.equal(both.right, .5);
  car.track.radius[0] = 500;
  const straight = contactMix(car, {});
  assert.equal(straight.kerb, 0);
  assert.equal(straight.runoff, .5);
  assert.equal(straight.material, 'гравий');
  car.surface.lateral = 13;
  const grass = contactMix(car, {});
  assert.equal(grass.material, 'трава');
  assert.equal(grass.runoff, 1);
});

test('recording anchors crossfade continuously over RPM and load', () => {
  ENGINE_RECORDINGS.fixture = {
    coast: [{ file: 'coast-a.wav', rpm: 1000 }, { file: 'coast-b.wav', rpm: 3000 }],
    power: [{ file: 'power-a.wav', rpm: 1000 }, { file: 'power-b.wav', rpm: 3000 }],
  };
  try {
    const slots = Array.from({ length: 4 }, () => ({}));
    const mix = recordingsFor('fixture', 2000, .5, slots);
    assert.ok(mix.every(v => Math.abs(v.gain - .5) < 1e-9));
    recordingsFor('fixture', 6000, 1, slots);
    assert.equal(slots[3].clip.file, 'power-b.wav');
    assert.equal(slots[3].gain, 1);
    assert.ok(slots.slice(0, 3).every(v => v.gain === 0));
  } finally { delete ENGINE_RECORDINGS.fixture; }
});

test('audio settings preserve independent faders and sanitize old saves', () => {
  const defaults = audioSettings();
  assert.equal(defaults.engineVolume, 1);
  assert.equal(defaults.audioQuality, 'auto');
  const settings = audioSettings({ audioQuality: '__proto__', audioOutput: 'mono', engineVolume: .5, roadVolume: 2, rivalVolume: 0 });
  assert.equal(settings.audioQuality, 'auto');
  assert.equal(settings.audioOutput, 'mono');
  assert.equal(settings.engineVolume, .5);
  assert.equal(settings.roadVolume, 1);
  assert.equal(settings.rivalVolume, 0);
});
