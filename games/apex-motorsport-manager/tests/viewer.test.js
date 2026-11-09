import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as THREE from '../vendor/three.module.js';
import * as viewer from '../src/viewer-model.js';
import * as motion from '../src/viewer-motion.js';
import * as world from '../src/viewer-world.js';

function requireFunction(module, name) {
  assert.equal(typeof module[name], 'function', `${name} implements the viewer contract`);
  return module[name];
}

function closeBox(actual, expected, label) {
  for (const end of ['min', 'max']) for (const axis of ['x', 'y', 'z']) {
    assert.ok(Math.abs(actual[end][axis] - expected[end][axis]) < 0.00002, `${label}: ${end}.${axis}`);
  }
}

function triangles(root) {
  let count = 0;
  root.traverse(node => {
    if (node.isMesh) count += (node.geometry.index?.count ?? node.geometry.attributes.position.count) / 3;
  });
  return count;
}

test('static material batching preserves transformed surfaces and reflected front faces', () => {
  const batch = requireFunction(viewer, 'batchStaticModel');
  const root = new THREE.Group();
  root.position.set(9, 2, -4);
  root.rotation.y = 0.4;
  const parent = new THREE.Group();
  parent.position.set(2, 1, -3);
  parent.rotation.z = 0.3;
  root.add(parent);
  const paint = new THREE.MeshStandardMaterial({color: 0x345678});
  for (const [x, sx] of [[-2, 1], [2, -1], [0, 1]]) {
    const mesh = new THREE.Mesh(new THREE.BoxGeometry(1, 2, 3), paint);
    mesh.position.set(x, 0, 0);
    mesh.scale.set(sx, 1.4, 0.8);
    parent.add(mesh);
  }
  const beforeBox = new THREE.Box3().setFromObject(root, true);
  const beforeTriangles = triangles(root);
  const stats = batch(root);
  assert.equal(stats.before.meshes, 3);
  assert.equal(stats.after.meshes, 1);
  assert.equal(triangles(root), beforeTriangles);
  closeBox(new THREE.Box3().setFromObject(root, true), beforeBox, 'rigid transform');
  root.updateMatrixWorld(true);
  const ray = new THREE.Raycaster(new THREE.Vector3(2, 1, 8).applyMatrix4(root.matrixWorld), new THREE.Vector3(0, 0, -1).transformDirection(root.matrixWorld));
  assert.ok(ray.intersectObject(root, true).length > 0, 'front-facing reflected panel remains pickable');
  root.traverse(node => {
    if (!node.isMesh) return;
    const p = node.geometry.attributes.position, n = node.geometry.attributes.normal, index = node.geometry.index;
    for (let i = 0; i < index.count; i += 3) {
      const a = new THREE.Vector3().fromBufferAttribute(p, index.getX(i));
      const b = new THREE.Vector3().fromBufferAttribute(p, index.getX(i + 1));
      const c = new THREE.Vector3().fromBufferAttribute(p, index.getX(i + 2));
      const face = b.sub(a).cross(c.sub(a)).normalize();
      const normal = new THREE.Vector3().fromBufferAttribute(n, index.getX(i));
      assert.ok(face.dot(normal) > 0.999, 'baked winding follows the transformed outward normal');
    }
  });
});

test('batching keeps transparent decals, material identity and LOD visibility independent', () => {
  const batch = requireFunction(viewer, 'batchStaticModel');
  const root = new THREE.Group(), fine = new THREE.Group(), lod = new THREE.LOD();
  lod.addLevel(fine, 0); lod.addLevel(new THREE.Group(), 20); root.add(lod);
  const paint = new THREE.MeshStandardMaterial({color: 0x506070});
  const glass = new THREE.MeshStandardMaterial({transparent: true, opacity: 0.45, depthWrite: false});
  const decal = new THREE.MeshBasicMaterial({transparent: true, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -1});
  const equalButIndependent = paint.clone();
  for (const parent of [root, fine]) for (let i = 0; i < 3; i++) parent.add(new THREE.Mesh(new THREE.BoxGeometry(1, 1, 1), paint));
  const panes = [new THREE.Mesh(new THREE.PlaneGeometry(1, 1), glass), new THREE.Mesh(new THREE.PlaneGeometry(1, 1), glass)];
  const number = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), decal);
  root.add(...panes, number, new THREE.Mesh(new THREE.BoxGeometry(1, 1, 1), equalButIndependent));
  batch(root);
  assert.ok(panes.every(pane => pane.parent === root && pane.material === glass));
  assert.equal(number.material, decal);
  assert.equal(number.material.polygonOffsetFactor, -1);
  let sameMaterial = 0, independentMaterial = 0;
  root.traverse(node => { if (node.isMesh && node.material === paint) sameMaterial++; if (node.material === equalButIndependent) independentMaterial++; });
  assert.equal(sameMaterial, 2, 'near detail keeps a batch inside its own LOD level');
  assert.equal(independentMaterial, 1, 'look-alike materials are not silently canonicalized');
  const camera = new THREE.PerspectiveCamera(); camera.position.z = 50; camera.updateMatrixWorld(); lod.update(camera);
  assert.equal(fine.visible, false);
  assert.ok(fine.children.some(node => node.isMesh), 'detail did not move outside the hidden level');
});

test('orphan buffers are disposed once while shared buffers and cached textures survive', () => {
  const batch = requireFunction(viewer, 'batchStaticModel');
  const dispose = requireFunction(viewer, 'disposeObjectResources');
  const root = new THREE.Group();
  const geometry = new THREE.BoxGeometry(1, 1, 1), unique = new THREE.BoxGeometry(1, 1, 1);
  const sharedMap = new THREE.Texture(); sharedMap.userData.apexShared = true;
  const privateMap = new THREE.Texture();
  const paint = new THREE.MeshStandardMaterial({map: sharedMap});
  const glass = new THREE.MeshBasicMaterial({map: privateMap, transparent: true});
  const depth = new THREE.MeshDepthMaterial();
  let buffers = 0, orphan = 0, shared = 0, privateTextures = 0, orphanDepth = 0;
  geometry.addEventListener('dispose', () => buffers++); unique.addEventListener('dispose', () => orphan++);
  sharedMap.addEventListener('dispose', () => shared++); privateMap.addEventListener('dispose', () => privateTextures++);
  depth.addEventListener('dispose', () => orphanDepth++);
  const a = new THREE.Mesh(geometry, paint), b = new THREE.Mesh(unique, paint), retained = new THREE.Mesh(geometry, glass);
  a.customDepthMaterial = depth; b.customDepthMaterial = depth; root.add(a, b, retained);
  batch(root);
  assert.equal(buffers, 0, 'geometry used by glass is still alive');
  assert.equal(orphan, 1); assert.equal(orphanDepth, 1);
  assert.equal(shared, 0); assert.equal(privateTextures, 0);
  dispose(root);
  assert.equal(buffers, 1); assert.equal(orphan, 1); assert.equal(orphanDepth, 1);
  assert.equal(shared, 0); assert.equal(privateTextures, 1);
});

test('distance interpolation crosses the start line and preserves unwrapped multi-lap progress', () => {
  const distance = requireFunction(motion, 'interpolatedDistance');
  for (const [current, previous, alpha, wanted] of [[103, 98, .5, .5], [3, 98, .5, .5], [-9, -18, .5, 86.5], [305, 95, .5, 0], [103, 98, 0, 98], [103, 98, 1, 3], [103, undefined, .5, 3], [103, 98, -2, 98], [103, 98, 2, 3]]) {
    assert.equal(distance(current, previous, alpha, 100), wanted);
  }
});

test('presentation reads player and leader identities without changing race state', () => {
  const poses = requireFunction(motion, 'presentedRacePoses');
  const focus = requireFunction(motion, 'selectFocusIndex');
  const colour = requireFunction(motion, 'participantColour');
  const key = requireFunction(motion, 'raceSceneKey');
  const track = {id: 'test', length: 40, coords: [[0, 0], [10, 0], [10, 10], [0, 10]], segments: [0, 10, 20, 30].map(start => ({start, length: 10}))};
  const race = {clock: 2, track, teamColor: '#123456', participants: [{id: 'rival', position: 1, distance: 15, color: '#fedcba', spec: {id: 'aurora', color: 1}}, {id: 'player', position: 2, player: true, distance: 4, color: '#123456', spec: {id: 'nord', color: 2}}]};
  const before = JSON.stringify(race), previous = new Map([['rival', 11], ['player', 0]]);
  assert.equal(focus(race, 'follow'), 1); assert.equal(focus(race, 'overhead'), 1); assert.equal(focus(race, 'leader'), 0);
  const presented = poses(race, {previous, alpha: .5});
  assert.deepEqual(presented[1], {id: 'player', x: 2, y: .02, z: 1, heading: Math.PI / 2});
  assert.deepEqual(presented[0], {id: 'rival', x: 9, y: .02, z: 3, heading: 0});
  assert.equal(colour(race, race.participants[0]), '#fedcba'); assert.equal(colour(race, race.participants[1]), '#123456');
  assert.notEqual(key(race), key({...race, participants: race.participants.slice(1)}));
  assert.notEqual(key(race), key({...race, participants: [{...race.participants[0], color: '#abcdef'}, race.participants[1]]}));
  assert.equal(JSON.stringify(race), before); assert.deepEqual([...previous], [['rival', 11], ['player', 0]]);
  assert.deepEqual(poses(race)[1], {id: 'player', x: 4, y: .02, z: 1, heading: Math.PI / 2});
});

function canvasContext() {
  const noop = () => {}, pixels = (w, h) => ({data: new Uint8ClampedArray(w * h * 4)}), gradient = () => ({addColorStop: noop});
  const context = new Proxy({createImageData: pixels, getImageData: (_x, _y, w, h) => pixels(w, h), createLinearGradient: gradient, createRadialGradient: gradient, measureText: () => ({width: 30})}, {get: (target, name) => target[name] ?? noop});
  return {createElement: () => ({width: 256, height: 256, getContext: () => context})};
}

test('all ten real reduced GP models retain geometry, bounds, glass and decals after batching', async t => {
  const batch = requireFunction(viewer, 'batchStaticModel');
  const stats = requireFunction(viewer, 'modelStats');
  globalThis.document = canvasContext();
  const {CAR_SPECS, buildCarModel} = await import('../src/grand-prix/cars.js');
  const {setArtQuality} = await import('../src/grand-prix/carart.js');
  setArtQuality('low', false, true);
  assert.equal(CAR_SPECS.length, 10);
  let totalBefore = 0, totalAfter = 0;
  for (const spec of CAR_SPECS) {
    const car = buildCarModel(spec, 7, {detail: 'reduced'});
    const bounds = new THREE.Box3().setFromObject(car, true), beforeTriangles = triangles(car), transparent = [];
    car.traverse(node => { if (node.isMesh && node.material?.transparent) transparent.push([node, node.material]); });
    const start = performance.now(), result = batch(car), batchMs = performance.now() - start;
    totalBefore += result.before.estimatedDrawCalls; totalAfter += result.after.estimatedDrawCalls;
    assert.equal(triangles(car), beforeTriangles, `${spec.id}: every real source triangle remains`);
    closeBox(new THREE.Box3().setFromObject(car, true), bounds, spec.id);
    assert.ok(transparent.every(([mesh, material]) => mesh.parent && mesh.material === material), `${spec.id}: pane/roundel sorting retained`);
    car.traverse(node => {
      if (!node.isMesh) return;
      for (const attribute of Object.values(node.geometry.attributes)) assert.ok(attribute.array.every(Number.isFinite), spec.id + ': finite attributes');
      const p = node.geometry.attributes.position;
      if (node.geometry.index) assert.ok(node.geometry.index.array.every(index => index < p.count), spec.id + ': valid indices');
    });
    assert.ok(result.after.estimatedDrawCalls < result.before.estimatedDrawCalls, spec.id + ': fewer submissions');
    assert.equal(stats(car).triangles, beforeTriangles);
    if (spec.id === 'aurora') assert.ok(result.after.estimatedDrawCalls < result.before.estimatedDrawCalls * .25, 'Aurora fragmented shell has a substantial reduction');
    t.diagnostic(JSON.stringify({id: spec.id, before: result.before, after: result.after, batchMs: +batchMs.toFixed(2)}));
    viewer.disposeObjectResources(car);
  }
  assert.ok(totalAfter < totalBefore * .5, 'whole model collection reduces estimated draws by at least half');
});

test('all ten original full showroom models also keep their surfaces and prepared shadow callbacks', async () => {
  globalThis.document = canvasContext();
  const {CAR_SPECS, buildCarModel} = await import('../src/grand-prix/cars.js');
  const {setArtQuality} = await import('../src/grand-prix/carart.js');
  setArtQuality('medium', false, false);
  for (const spec of CAR_SPECS) {
    const car = buildCarModel(spec, 1, {showroom: true}), bounds = new THREE.Box3().setFromObject(car, true);
    const originalTriangles = triangles(car), callbacks = [];
    car.traverse(node => { if (node.isMesh && node.onBeforeRender !== THREE.Object3D.prototype.onBeforeRender) callbacks.push(node); });
    viewer.batchStaticModel(car);
    assert.equal(triangles(car), originalTriangles, spec.id + ': full showroom triangles');
    closeBox(new THREE.Box3().setFromObject(car, true), bounds, spec.id + ': full showroom');
    assert.ok(callbacks.every(node => node.parent), spec.id + ': custom depth/render callback retained');
    car.traverse(node => {
      if (node.isMesh) assert.ok(node.geometry.attributes.position.array.every(Number.isFinite), spec.id + ': full showroom finite');
    });
    viewer.disposeObjectResources(car);
  }
});

test('three circuit contexts preserve road coordinates and build finite lightweight distinct scenery', async t => {
  const build = requireFunction(world, 'createCircuitContext');
  const {trackModel} = await import('../src/race.js');
  const data = JSON.parse(readFileSync(new URL('../src/universe.json', import.meta.url)));
  const wanted = {'apex-park': ['park-paddock', 'park-deciduous'], 'sierra-alta': ['sierra-mountains', 'sierra-evergreens'], 'port-aurora': ['port-water', 'port-cranes']};
  for (const raw of data.tracks) {
    const track = trackModel(raw), original = JSON.stringify(track), context = build(track);
    assert.equal(JSON.stringify(track), original);
    for (const name of wanted[track.id]) assert.ok(context.getObjectByName(name), track.id + ': ' + name);
    const road = context.getObjectByName('circuit-asphalt');
    const p = road.geometry.attributes.position;
    for (let i = 0; i < track.coords.length; i++) {
      assert.ok(Math.abs((p.getX(i * 2) + p.getX(i * 2 + 1)) / 2 - track.coords[i][0]) < .00003);
      assert.ok(Math.abs((p.getZ(i * 2) + p.getZ(i * 2 + 1)) / 2 - track.coords[i][1]) < .00003);
    }
    let draws = 0;
    context.traverse(node => {
      if (!node.isMesh) return;
      draws++;
      assert.ok(node.geometry.attributes.position.array.every(Number.isFinite));
      if (node.isInstancedMesh) assert.ok(node.instanceMatrix.array.every(Number.isFinite));
    });
    assert.ok(draws < 30, `${track.id}: ${draws} static scene draws`);
    t.diagnostic(`${track.id}: ${draws} static scene mesh submissions`);
    viewer.disposeObjectResources(context);
  }
});
