import test from 'node:test';
import assert from 'node:assert/strict';

const noop = () => {}, gradient = { addColorStop: noop };
const context = new Proxy({ createLinearGradient: () => gradient, createRadialGradient: () => gradient },
  { get: (target, key) => target[key] || noop });
globalThis.document = { hidden: false, hasFocus: () => true, createElement: () => ({ getContext: () => context }) };
globalThis.window = { innerWidth: 1280, innerHeight: 720, devicePixelRatio: 1 };
const { Race } = await import('../src/game.js');

function fixture() {
  document.hidden = false;
  document.hasFocus = () => true;
  const levels = [], scales = [];
  const race = Object.assign(Object.create(Race.prototype), {
    mobile: false, state: 'racing', settings: { adaptiveQuality: true, quality: 'cinematic' }, renderWarmupUntil: 0,
    adaptiveSlowSamples: 0, adaptiveFastSamples: 0, adaptiveLowFpsSamples: 0, adaptiveStableSamples: 0,
    adaptiveShadowsDisabled: false, qualityPixelRatio: 1.25, renderPixelRatio: 1.25,
    targetFrameRate: () => 60,
    renderer: { shadowMap: { enabled: true }, setPixelRatio: value => scales.push(value) },
    postFx: { performanceLevel: 0, setPerformanceLevel(level) { this.performanceLevel = level; levels.push(level); } },
  });
  return { race, levels, scales, sample(count, render = 22, update = 5, fps = 42, missed = 6) {
    for (let i = 0; i < count; i++) race.adaptRenderResolution(render, update, fps, missed);
  } };
}

test('sustained foreground frame pressure sheds FX in two stages and recovers one stage per stable period', () => {
  const { race, levels, scales, sample } = fixture();
  sample(2); assert.deepEqual(levels, []);
  sample(1); assert.deepEqual(levels, [1]);
  sample(2); assert.deepEqual(levels, [1]);
  sample(1); assert.deepEqual(levels, [1, 2]);
  sample(14, 6, 2, 60, 0); assert.deepEqual(levels, [1, 2]);
  sample(1, 6, 2, 60, 0); assert.deepEqual(levels, [1, 2, 1]);
  sample(14, 6, 2, 60, 0); assert.deepEqual(levels, [1, 2, 1]);
  sample(1, 6, 2, 60, 0); assert.deepEqual(levels, [1, 2, 1, 0]);
  assert.deepEqual(scales, [], 'desktop adaptation never reallocates the drawing buffer');
  assert.equal(race.renderPixelRatio, 1.25);
  assert.equal(race.settings.quality, 'cinematic');
});

test('stable 60 FPS never downgrades effects from CPU submission timing alone', () => {
  const { race, levels, sample } = fixture();
  sample(12, 25, 12, 60, 0);
  assert.deepEqual(levels, []);
  assert.equal(race.renderer.shadowMap.enabled, true);
});

for (const mode of ['adaptive off', 'hidden', 'unfocused', 'startup']) {
  test(`${mode} samples leave post-processing unchanged`, () => {
    const { race, levels, sample } = fixture();
    race.postFx.performanceLevel = 1;
    if (mode === 'adaptive off') race.settings.adaptiveQuality = false;
    if (mode === 'hidden') document.hidden = true;
    if (mode === 'unfocused') document.hasFocus = () => false;
    if (mode === 'startup') race.renderWarmupUntil = performance.now() + 10000;
    sample(20);
    assert.deepEqual(levels, []);
    assert.equal(race.postFx.performanceLevel, 1);
  });
}

test('an inactive visible screen restores FX once and requests only a fresh paused frame', () => {
  const { race, levels, sample } = fixture();
  race.state = 'paused'; race.postFx.performanceLevel = 2; race.pausedSceneRendered = true;
  sample(1);
  assert.deepEqual(levels, [0]);
  assert.equal(race.pausedSceneRendered, false);
  race.pausedSceneRendered = true;
  sample(5);
  assert.deepEqual(levels, [0]);
  assert.equal(race.pausedSceneRendered, true);
});

test('older post-processing stubs remain supported', () => {
  const { race, sample } = fixture();
  race.postFx = { resize: noop };
  assert.doesNotThrow(() => sample(8));
});

test('explicit quality application restores the full post-processing tier', () => {
  const { race, levels } = fixture();
  race.postFx.performanceLevel = 2;
  Object.assign(race, { computeQualityPixelRatio: () => 1.25, syncCinematicBloom: noop,
    applySkyQuality: noop, syncRaceHdrEnvironment: noop, syncRaceSkyPanorama: noop });
  race.renderer.setSize = noop;
  Race.prototype.applyQuality.call(race);
  assert.deepEqual(levels, [0]);
  assert.equal(race.postFx.performanceLevel, 0);
});
