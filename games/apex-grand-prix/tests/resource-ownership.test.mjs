import test from 'node:test';
import assert from 'node:assert/strict';

const noop = () => {}, gradient = { addColorStop: noop };
const context = new Proxy({
  createImageData: (w, h) => ({ data: new Uint8ClampedArray(w * h * 4) }),
  createLinearGradient: () => gradient, createRadialGradient: () => gradient,
  measureText: () => ({ width: 20 }),
}, { get: (target, key) => target[key] || noop });
globalThis.document = { createElement: () => ({ getContext: () => context }) };
globalThis.window = { innerWidth: 1280, innerHeight: 720, devicePixelRatio: 1 };
Object.defineProperty(globalThis, 'navigator', { value: { maxTouchPoints: 0 }, configurable: true });
const THREE = await import('../vendor/three.module.js');
THREE.TextureLoader.prototype.load = () => new THREE.Texture();
const { CAR_SPECS, buildCarModel } = await import('../src/cars.js');
const { wheelAssembly, setArtQuality } = await import('../src/carart.js');
const { tyreSurfaceTexture } = await import('../src/textures.js');
const { buildAssembly, disposeAssembly } = await import('../src/engineering-viewer.js');
const { Preview } = await import('../src/menu.js');
const { Race } = await import('../src/game.js');
const { disposeCarBatches } = await import('../src/renderbatch.js');
const spec = CAR_SPECS.find(car => car.id === 'nord');
setArtQuality('low');

function materials(root) {
  const result = new Set();
  root.traverse(node => { if (node.material) result.add(node.material); });
  return result;
}

function disposals(resources) {
  const events = [];
  const listeners = [...resources].map(resource => {
    const listener = () => events.push(resource);
    resource.addEventListener('dispose', listener);
    return () => resource.removeEventListener('dispose', listener);
  });
  return { events, remove() { for (const remove of listeners) remove(); } };
}

test('disposing a full-car dyno preserves tyre resources still used by another live car', () => {
  const live = buildCarModel(spec, 1, { detail: 'reduced' });
  const dyno = buildAssembly(spec, 'vehicle', { modelFactory: () => buildCarModel(spec, 1, { detail: 'reduced' }) });
  const liveMaterials = materials(live);
  const shared = [...materials(dyno)].filter(material => liveMaterials.has(material));
  assert(shared.length > 0, 'the real model must exercise its shared tyre material');
  const resources = new Set(shared.flatMap(material => [material, ...Object.values(material).filter(value => value?.isTexture)]));
  const observed = disposals(resources);
  try {
    disposeAssembly(dyno);
    assert.equal(observed.events.length, 0, 'dyno teardown must not release resources owned by the shared car art');
  } finally { observed.remove(); }
});

test('an owned material can release its resources while a cached tyre map remains shared', () => {
  const map = tyreSurfaceTexture(), material = new THREE.MeshBasicMaterial({ map });
  const root = new THREE.Group();
  root.add(new THREE.Mesh(new THREE.BoxGeometry(), material));
  const shared = disposals([map]), owned = disposals([material]);
  try {
    disposeAssembly(root);
    assert.equal(shared.events.length, 0, 'cached tyre maps belong to all live models, even through an owned material');
    assert.equal(owned.events.length, 1);
  } finally { shared.remove(); owned.remove(); }
});

const removals = {
  assembly: root => disposeAssembly(root),
  showroom: root => Preview.prototype.setSpec.call({
    group: root, mobile: true, lookTarget: new THREE.Vector3(), contactShadow: new THREE.Object3D(), scene: new THREE.Scene(),
    yaw: 0, applyCamera: noop,
  }, spec, spec.color),
  race: root => Race.prototype.assembleField.call({
    cars: [{ mesh: root }], settings: {}, gridSlots: () => [], resortStandings: noop, createOpponentLod: noop,
  }, []),
};

for (const [name, remove] of Object.entries(removals)) {
  test(`${name} teardown preserves shared tyre resources and releases owned resources`, () => {
    const first = wheelAssembly({ r: .34, width: .23 });
    const second = wheelAssembly({ r: .34, width: .23 });
    const liveMaterials = materials(second);
    const shared = [...materials(first)].filter(material => liveMaterials.has(material));
    assert.equal(shared.length, 2, 'rubber and moulded tyre detail are shared by live models');
    const sharedResources = new Set(shared.flatMap(material => [material, ...Object.values(material).filter(value => value?.isTexture)]));
    const ownedTexture = new THREE.Texture(), ownedMaterial = new THREE.MeshBasicMaterial({ map: ownedTexture });
    const ownedGeometry = new THREE.BoxGeometry();
    first.add(new THREE.Mesh(ownedGeometry, ownedMaterial));
    const observedShared = disposals(sharedResources), observedOwned = disposals([ownedTexture, ownedMaterial, ownedGeometry]);
    try {
      remove(first);
      assert.equal(observedShared.events.length, 0, 'another live model still owns each shared resource');
      assert.deepEqual(new Set(observedOwned.events), new Set([ownedTexture, ownedMaterial, ownedGeometry]));
      assert.equal(observedOwned.events.length, 3, 'owned material, map and geometry are released exactly once');
    } finally { observedShared.remove(); observedOwned.remove(); }
  });
}

test('detached race batches preserve shared materials while releasing owned source materials', () => {
  const first = wheelAssembly({ r: .34, width: .23 });
  const secondMaterials = materials(wheelAssembly({ r: .34, width: .23 }));
  const shared = [...materials(first)].filter(material => secondMaterials.has(material));
  const ownedMaterial = new THREE.MeshBasicMaterial(), ownedGeometry = new THREE.BoxGeometry();
  first.add(new THREE.Mesh(ownedGeometry, ownedMaterial));
  const entries = [];
  first.traverse(node => { if (node.isMesh) entries.push({ source: node }); });
  for (const { source } of entries) source.removeFromParent();
  first.userData.renderBatches = { batches: [{ entries }] };
  const observedShared = disposals(shared), observedOwned = disposals([ownedMaterial, ownedGeometry]);
  try {
    disposeCarBatches(first);
    assert.equal(observedShared.events.length, 0);
    assert.deepEqual(new Set(observedOwned.events), new Set([ownedMaterial, ownedGeometry]));
    assert.equal(observedOwned.events.length, 2);
  } finally { observedShared.remove(); observedOwned.remove(); }
});
