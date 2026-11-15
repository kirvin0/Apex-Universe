import test from 'node:test';
import assert from 'node:assert/strict';
import * as THREE from '../vendor/three.module.js';
import { buildRaceHdrEnvironment } from '../src/envmap.js';

const noop = () => {}, gradient = { addColorStop: noop };
const context = new Proxy({
  createImageData: (w, h) => ({ data: new Uint8ClampedArray(w * h * 4) }),
  createLinearGradient: () => gradient, createRadialGradient: () => gradient,
  measureText: () => ({ width: 20 }),
}, { get: (target, key) => target[key] || noop });
globalThis.document = { createElement: () => ({ getContext: () => context }) };
const { Race } = await import('../src/game.js');

const deferred = () => {
  let resolve, reject;
  const promise = new Promise((done, fail) => { resolve = done; reject = fail; });
  return { promise, resolve, reject };
};
const nextTurn = () => new Promise(resolve => setImmediate(resolve));

function raceFixture(quality = 'high') {
  const race = Object.create(Race.prototype);
  const compiledEnvironments = [];
  Object.assign(race, {
    settings: { quality }, mobile: false,
    scene: new THREE.Scene(), camera: new THREE.PerspectiveCamera(),
    proceduralEnvironmentTarget: { texture: new THREE.Texture() },
    graphicsWarmupPending: true, idleCamera() {},
    renderer: {
      capabilities: { isWebGL2: true }, extensions: { has: () => true },
      toneMapping: THREE.AgXToneMapping,
      getRenderTarget: () => null, setRenderTarget() {}, render() {},
      async compileAsync(scene) { compiledEnvironments.push(scene.environment); },
    },
  });
  race.scene.environment = race.proceduralEnvironmentTarget.texture;
  return { race, compiledEnvironments };
}

test('graphics warmup waits for the pending HDR probe before compiling the race scene', async () => {
  const { race, compiledEnvironments } = raceFixture();
  const hdr = deferred(), target = { texture: new THREE.Texture() };
  race.raceHdrLoadPromise = hdr.promise.then(() => {
    race.raceHdrTarget = target;
    race.scene.environment = target.texture;
  });
  const warmup = race.warmupRenderer();
  try {
    await nextTurn();
    assert.equal(race.graphicsWarmupPending, true, 'the loader must keep the scene covered while HDR is pending');
    assert.equal(compiledEnvironments.length, 0, 'compile only after the reflection map is installed');
  } finally { hdr.resolve(); await warmup; }
  assert.deepEqual(compiledEnvironments, [target.texture]);
  assert.equal(race.graphicsWarmupPending, false);
});

test('failed optional HDR loading settles warmup with the procedural reflection map', async t => {
  t.mock.method(globalThis, 'fetch', async () => { throw new Error('probe unavailable'); });
  t.mock.method(console, 'info', () => {});
  const { race, compiledEnvironments } = raceFixture();
  race.syncRaceHdrEnvironment();
  await race.warmupRenderer();
  assert.equal(race.raceHdrLoadPromise, null, 'warmup must await the handled fallback, not leave an HDR task running');
  assert.deepEqual(compiledEnvironments, [race.proceduralEnvironmentTarget.texture]);
  assert.equal(race.warmingGraphics, false);
});

test('concurrent HDR readiness requests share the same handled load instead of starting another probe', async t => {
  const request = deferred();
  let fetches = 0;
  t.mock.method(globalThis, 'fetch', () => { fetches++; return request.promise; });
  t.mock.method(console, 'info', () => {});
  const { race } = raceFixture();
  const first = race.syncRaceHdrEnvironment();
  try {
    const second = race.syncRaceHdrEnvironment();
    assert.equal(typeof first?.then, 'function', 'readiness callers must be able to await the full load');
    assert.equal(second, first);
    assert.equal(fetches, 1);
  } finally {
    request.reject(new Error('probe unavailable'));
    await race.raceHdrLoadPromise;
  }
  assert.equal(race.raceHdrLoadPromise, null);
  assert.equal(fetches, 2, 'only the original primary probe and its fallback should run');
});

for (const quality of ['medium', 'low']) {
  test(`${quality} warmup keeps its immediate procedural environment without fetching HDR`, async t => {
    let fetches = 0;
    t.mock.method(globalThis, 'fetch', async () => { fetches++; throw new Error('unexpected HDR request'); });
    const { race, compiledEnvironments } = raceFixture(quality);
    await race.warmupRenderer();
    assert.equal(fetches, 0);
    assert.deepEqual(compiledEnvironments, [race.proceduralEnvironmentTarget.texture]);
    assert.equal(race.graphicsWarmupPending, false);
  });
}

test('a stalled HDR body reaches a bounded deadline and cannot resume decoding after fallback', async t => {
  const body = deferred();
  let signal, fetches = 0;
  t.mock.method(globalThis, 'fetch', async (_url, options) => {
    fetches++; signal = options?.signal;
    return { ok: true, arrayBuffer: () => body.promise };
  });
  const renderer = { capabilities: { isWebGL2: true }, extensions: { has: () => true } };
  const loading = buildRaceHdrEnvironment(renderer, { timeoutMs: 10 });
  const outcome = await Promise.race([
    loading.then(value => ({ value }), error => ({ error })),
    new Promise(resolve => setTimeout(() => resolve({ stalled: true }), 150)),
  ]);
  try {
    assert.equal(outcome.stalled, undefined, 'a stalled optional HDR request must not deadlock the loader');
    assert(outcome.error instanceof Error);
    assert.equal(signal?.aborted, true);
    assert.equal(fetches, 1, 'an exhausted shared deadline must not start the fallback request');
  } finally { body.resolve(new ArrayBuffer(0)); }
  await nextTurn();
  assert.equal(fetches, 1, 'a late body completion must not restart HDR work during the race');
});
