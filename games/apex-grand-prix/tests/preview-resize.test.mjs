import test from 'node:test';
import assert from 'node:assert/strict';

const noop = () => {}, gradient = { addColorStop: noop };
const context = new Proxy({ createImageData(w, h) { return { data: new Uint8ClampedArray(w * h * 4) }; },
  createLinearGradient: () => gradient, createRadialGradient: () => gradient, measureText: () => ({ width: 20 }) },
  { get: (target, key) => key in target ? target[key] : noop });
globalThis.document = { createElement: () => ({ getContext: () => context }) };
globalThis.window = { innerWidth: 1280, innerHeight: 720, devicePixelRatio: 1 };
Object.defineProperty(globalThis, 'navigator', { value: { maxTouchPoints: 0 }, configurable: true });
const THREE = await import('../vendor/three.module.js');
THREE.TextureLoader.prototype.load = () => new THREE.Texture();
const { AssemblyViewer } = await import('../src/engineering-viewer.js');
const { Preview } = await import('../src/menu.js');

function clock() {
  let id = 0;
  const frames = new Map();
  globalThis.requestAnimationFrame = callback => { frames.set(++id, callback); return id; };
  globalThis.cancelAnimationFrame = frame => frames.delete(frame);
  return { pending: () => frames.size, tick() { const batch = [...frames.values()]; frames.clear(); for (const callback of batch) callback(16); } };
}

for (const [name, Type] of [['assembly', AssemblyViewer], ['car preview', Preview]]) {
  test(`${name}: resize notifications defer and coalesce layout writes, unchanged size is ignored`, () => {
    assert.equal(typeof Type?.prototype.queueResize, 'function', 'observer callback must have a deferred path');
    const scheduler = clock(), sizes = [], element = { clientWidth: 390, clientHeight: 300, parentElement: {} };
    let inObserver = false;
    const view = Object.assign(Object.create(Type.prototype), {
      disposed: false, running: true, container: element, canvas: element, resizeFrame: null,
      renderer: { setSize(w, h) { assert.equal(inObserver, false, 'no canvas mutation during observer delivery'); sizes.push([w, h]); } },
      camera: { updateProjectionMatrix: noop }, resetView: noop, _visibility: noop, applyCamera: noop,
    });
    inObserver = true;
    view.queueResize(); view.queueResize(); view.queueResize();
    inObserver = false;
    assert.equal(sizes.length, 0);
    assert.equal(scheduler.pending(), 1);
    scheduler.tick();
    assert.deepEqual(sizes, [[390, 300]]);
    view.queueResize(); scheduler.tick();
    assert.equal(sizes.length, 1, 'equal CSS dimensions do not rewrite the backing canvas');
    element.clientWidth = 1280; element.clientHeight = 430;
    view.queueResize(); view.queueResize(); scheduler.tick();
    assert.deepEqual(sizes.at(-1), [1280, 430]);
    assert.equal(sizes.length, 2, 'mobile to desktop transition writes exactly one new size');
    element.clientWidth = 0; element.clientHeight = 0;
    view.queueResize(); scheduler.tick();
    assert.equal(sizes.length, 2, 'hidden/zero-sized views do not resize to invented fallback dimensions');
    element.clientWidth = 1280; element.clientHeight = 430;
    view.queueResize(); scheduler.tick();
    assert.equal(sizes.length, 2, 'showing the same size preserves its existing backing store');
    element.clientWidth = 400;
    view.queueResize();
    if (name === 'car preview') view.stop();
    else { view.disposed = true; view.cancelResize(); }
    assert.equal(scheduler.pending(), 0, 'stop/dispose cancels the pending resize frame');
    scheduler.tick();
    assert.equal(sizes.length, 2);
  });
}
