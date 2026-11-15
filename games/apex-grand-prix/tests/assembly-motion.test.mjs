import assert from 'node:assert/strict';
import * as THREE from '../vendor/three.module.js';
import * as viewer from '../src/engineering-viewer.js';

assert.equal(typeof viewer.updateAssemblyMotion, 'function', 'working mechanisms expose the deterministic motion update');
const { buildAssembly, applyAssemblyComponents, setAssemblyExplosion, updateAssemblyMotion, disposeAssembly } = viewer;
const ids = ['aurora', 'veloce', 'nord', 'kerbside', 'tempest', 'pinnacle', 'cinder', 'volt', 'stratos', 'apex-gt'];
const sections = ['engine', 'gearing', 'suspension', 'chassis'];
const frame = { elapsed: 4, rpm: 4200, gear: 3, suspensionPhase: 1.2, throttle: .8, brake: .3, slip: .2, roadLoad: 1.1, speedKmh: 90, coolant: 103 };
const pose = assembly => {
  const result = [];
  assembly.traverse(node => result.push([node.name, ...node.position.toArray(), ...node.quaternion.toArray(), ...node.scale.toArray()]));
  return result;
};
let checked = 0;
for (const tier of [0, 1, 2]) for (const id of ids) for (const section of sections) {
  const a = buildAssembly(id, section);
  applyAssemblyComponents(a, Object.fromEntries(['induction', 'internals', 'cooling', 'transmission', 'clutch', 'dampers', 'brakeCooling'].map(key => [key, tier])));
  const geometry = [];
  a.traverse(node => { if (node.geometry) geometry.push(node.geometry); });
  const activeNames = section === 'engine'
    ? (id === 'volt' ? ['permanent-magnet-rotor', 'cooling-fan-rotor'] : ['crankshaft', 'piston-assembly', 'connecting-rod', 'camshaft', 'timing-pulley-assembly', 'throttle-butterfly', 'cooling-fan-rotor', ...(a.userData.profile.engine.turbo ? ['turbo-impeller'] : [])])
    : section === 'gearing' ? ['input-shaft', 'output-shaft', ...(id === 'volt' ? ['reduction-differential'] : ['clutch-pack', 'engagement-sleeve'])]
      : ['wheel-corner', 'wheel-rotor', 'steering-knuckle', 'coil-spring', 'damper-rod', 'brake-piston'];
  if (tier > 0) {
    if (section === 'engine' && id !== 'volt') activeNames.push('forged-piston-crown');
    if (section === 'gearing') activeNames.push('reinforced-synchronizer', ...(id !== 'volt' ? ['performance-friction-disc'] : []));
    if (section === 'suspension' || section === 'chassis') activeNames.push('damper-adjustment-collar', 'brake-cooling-duct');
  }
  a.updateMatrixWorld(true);
  const initialHardware = activeNames.map(name => a.getObjectByName(name)?.matrixWorld.clone());
  const initial = pose(a);
  updateAssemblyMotion(a, frame, .05, { working: true });
  a.updateMatrixWorld(true);
  for (const [i, name] of activeNames.entries()) {
    const node = a.getObjectByName(name);
    assert(node, `${id}/${section}: ${name} exists`);
    assert(!node.matrixWorld.equals(initialHardware[i]), `${id}/${section}/tier${tier}: ${name} actually moves with its installed assembly`);
  }
  assert.notDeepEqual(pose(a), initial, `${id}/${section}/tier${tier}: actual mechanism moves`);
  assert(pose(a).every(row => row.slice(1).every(Number.isFinite)), 'every animated transform is finite');
  if (section === 'engine') {
    assert(a.getObjectByName('cooling-fan-rotor'), 'every installed cooling tier has a visible operating fan');
    if (id === 'volt') {
      assert(a.getObjectByName('permanent-magnet-rotor'));
      assert(!a.getObjectByName('piston') && !a.getObjectByName('camshaft') && !a.getObjectByName('clutch-pack'), 'EV has electric hardware only');
    } else {
      for (const name of ['crankshaft', 'piston-assembly', 'connecting-rod', 'camshaft', 'timing-pulley-assembly', 'throttle-butterfly']) assert(a.getObjectByName(name), `${id}: ${name}`);
      assert(a.getObjectByName('cylinder-internals').visible, 'working cutaway exposes pistons without mandatory explosion');
      assert(a.getObjectByName('cam-cover').material.opacity < .3, 'cutaway makes the cover readable through');
      assert(a.getObjectByName('crankshaft').visible);
      if (a.userData.profile.engine.turbo) assert(a.getObjectByName('turbo-impeller'));
    }
  } else if (section === 'gearing') {
    if (id === 'volt') assert(!a.getObjectByName('engagement-sleeve') && !a.getObjectByName('clutch-pack'), 'fixed EV reducer does not invent shifting or a clutch');
    else assert(a.getObjectByName('engagement-sleeve'), 'selected gear engagement is visible');
  } else {
    for (const name of ['wheel-rotor', 'wheel-rim', 'steering-knuckle', 'damper-rod', 'brake-piston']) assert(a.getObjectByName(name), `${id}/${section}: ${name}`);
  }
  const moving = pose(a);
  for (let i = 0; i < 24; i++) {
    setAssemblyExplosion(a, 0);
    updateAssemblyMotion(a, { ...frame, rpm: 9000, gear: 6, suspensionPhase: 20, brake: 1 }, .05, { running: false, working: true });
  }
  assert.deepEqual(pose(a), moving, 'pause preserves the complete pose even when explosion restoration and telemetry update run');
  updateAssemblyMotion(a, frame, .05, { reducedMotion: true, working: true });
  assert.deepEqual(pose(a), moving, 'reduced motion also freezes springs, steering, brakes and shafts');
  for (let i = 0; i < 160; i++) updateAssemblyMotion(a, frame, .016, { working: true });
  const animated = pose(a);
  for (const row of animated) assert(row.slice(1).every(v => Number.isFinite(v) && Math.abs(v) < 100), 'long running transforms remain anchored');
  const after = [];
  a.traverse(node => { if (node.geometry) after.push(node.geometry); });
  assert.deepEqual(after, geometry, 'motion never rebuilds geometry');
  updateAssemblyMotion(a, frame, 0, { running: false, working: false });
  if (section === 'engine' && id !== 'volt') {
    assert.equal(a.getObjectByName('cam-cover').material.opacity, 1, 'inspection mode restores opaque castings');
    assert.equal(a.getObjectByName('cylinder-internals').visible, false);
    setAssemblyExplosion(a, 1);
    assert.equal(a.getObjectByName('cylinder-internals').visible, true, 'ordinary exploded inspection still works');
  }
  disposeAssembly(a);
  const disposed = pose(a);
  updateAssemblyMotion(a, frame, .05, { working: true });
  assert.deepEqual(pose(a), disposed, 'disposed assemblies cannot advance');
  checked++;
}

// Same input sequence produces identical poses; a changed programme affects the corresponding hardware.
for (const section of sections) {
  const low = buildAssembly('aurora', section), high = buildAssembly('aurora', section), twin = buildAssembly('aurora', section);
  for (let i = 0; i < 20; i++) {
    updateAssemblyMotion(low, { ...frame, rpm: 900, gear: 1, speedKmh: 0, roadLoad: 0, brake: 0, throttle: .1 }, .016);
    updateAssemblyMotion(high, frame, .016);
    updateAssemblyMotion(twin, frame, .016);
  }
  assert.notDeepEqual(pose(low), pose(high), `${section}: RPM/gear/road/brake/speed inputs affect the mechanism`);
  assert.deepEqual(pose(high), pose(twin), `${section}: deterministic updates`);
  for (const a of [low, high, twin]) disposeAssembly(a);
}
const gearbox = buildAssembly('aurora', 'gearing');
updateAssemblyMotion(gearbox, { ...frame, gear: 1 }, .016);
const first = gearbox.getObjectByName('engagement-sleeve').position.z;
updateAssemblyMotion(gearbox, { ...frame, gear: 6 }, .016);
assert(gearbox.getObjectByName('engagement-sleeve').position.z > first, 'sleeve physically follows the selected gear along the shaft');
const output = gearbox.getObjectByName('output-shaft'), previous = output.quaternion.clone();
for (let i = 0; i < 400; i++) {
  updateAssemblyMotion(gearbox, frame, .016);
  assert(output.quaternion.angleTo(previous) < .1, 'output shaft remains continuous when crank phase wraps');
  previous.copy(output.quaternion);
}
disposeAssembly(gearbox);

// The damper has an exposed sliding rod and the spring keeps its body mount in place.
const suspension = buildAssembly('aurora', 'suspension');
const body = suspension.getObjectByName('damper-body'), rod = suspension.getObjectByName('damper-rod');
assert(body.geometry.parameters.height < rod.userData.linkLength * 1.8, 'damper body leaves a visible polished rod rather than enclosing the entire stroke');
const coil = suspension.getObjectByName('coil-spring'), top = suspension.getObjectByName('top-mount');
updateAssemblyMotion(suspension, frame, .02);
suspension.updateMatrixWorld(true);
const topY = top.matrixWorld.elements[13];
updateAssemblyMotion(suspension, { ...frame, suspensionPhase: 2.4 }, .02);
suspension.updateMatrixWorld(true);
assert(Math.abs(top.matrixWorld.elements[13] - topY) < 1e-12, 'suspension upper mount remains fixed to the car while the hub travels');
assert(coil.scale.y !== 1 && body.scale.y === 1 && rod.scale.y !== 1, 'spring compresses and the rod slides inside a rigid damper body');
disposeAssembly(suspension);

const cooling = buildAssembly('aurora');
updateAssemblyMotion(cooling, frame, .02, { working: true });
assert(cooling.getObjectByName('heat-exchanger-core').material.opacity < .3, 'working view exposes the cooling fan behind the radiator');
const connecting = cooling.getObjectByName('connecting-rod');
const endpoints = [-.115, .115].map(y => new THREE.Vector3(0, y, 0).applyQuaternion(connecting.quaternion).add(connecting.position));
const upper = endpoints.sort((a, b) => b.y - a.y)[0];
assert(Math.abs(upper.x) < 1e-12 && Math.abs(upper.y + .02) < 1e-12, 'connecting rod upper end stays on its piston pin as the crank turns');
disposeAssembly(cooling);

const brakeSizes = new Set();
for (const id of ids) {
  const brakes = buildAssembly(id, 'brakes');
  assert.equal(brakes.userData.descriptor.section, 'brakes', 'brakes are a separate inspected subsystem');
  const names = [];
  brakes.traverse(node => names.push(node.name));
  assert.equal(names.filter(name => name === 'brake-disc').length, 4, 'front and rear brake corners are present');
  for (const name of ['brake-pad', 'caliper-piston-bore', 'brake-air-duct', 'wheel-hub']) assert(names.includes(name), `${id}: ${name}`);
  assert(!names.includes('platform-frame') && !names.includes('coil-spring') && !names.includes('tyre-section'), 'brake inspection excludes the chassis, suspension and tyres');
  brakeSizes.add(brakes.getObjectByName('brake-disc').geometry.parameters.radiusTop);
  const rotor = brakes.getObjectByName('wheel-rotor'), pad = brakes.getObjectByName('brake-pad');
  const rest = rotor.quaternion.clone(), padX = pad.position.x;
  updateAssemblyMotion(brakes, frame, .05, { working: true });
  assert(!rotor.quaternion.equals(rest) && pad.position.x !== padX, 'disc rotates and pads apply braking force');
  assert(brakes.getObjectByName('caliper-casting').material.opacity < .3, 'working brake view reveals the pads and piston bores through the caliper');
  const stopped = pose(brakes);
  updateAssemblyMotion(brakes, { ...frame, brake: 1 }, .05, { running: false, working: true });
  assert.deepEqual(pose(brakes), stopped, 'brake rig freezes exactly on pause');
  applyAssemblyComponents(brakes, { brakeCooling: 2 });
  assert(brakes.getObjectByName('brake-air-scoop'), 'installed brake cooling joins the dedicated brakes assembly');
  disposeAssembly(brakes);
}
assert.equal(brakeSizes.size, 10, 'all cars have distinct brake sizing based on their construction/load');
for (const id of ids) {
  const assembly = buildAssembly(id, 'suspension');
  assert(assembly.getObjectByName('upright-casting') && assembly.getObjectByName('control-arm-bushing'), 'arms attach through visible pivots to an actual upright');
  if (id === 'aurora') assert(assembly.getObjectByName('trailing-arm'), 'torsion beam uses trailing arms');
  if (id === 'apex-gt' || id === 'pinnacle') {
    assert(assembly.getObjectByName('suspension-rocker'), 'push/pullrod operates a connected rocker');
    const inboard = assembly.getObjectByName('coil-spring');
    const delta = new THREE.Vector3(...inboard.userData.linkEnd).sub(new THREE.Vector3(...inboard.userData.linkStart));
    assert(Math.abs(delta.x) > Math.abs(delta.y) * 2, 'pushrod car has inboard springs instead of a strut beside the wheel');
  }
  updateAssemblyMotion(assembly, frame, .03, { working: true });
  assert(pose(assembly).every(row => row.slice(1).every(Number.isFinite)));
  disposeAssembly(assembly);
}

// Factory injection uses real wheel spin references without importing DOM-bound car art.
let factoryCalls = 0;
const supplied = new THREE.Group(), shell = new THREE.Group();
supplied.name = 'actual-supplied-car'; shell.name = 'actual-body';
supplied.add(shell);
shell.add(new THREE.Mesh(new THREE.BoxGeometry(1.8, .6, 4.2), new THREE.MeshStandardMaterial()));
supplied.userData.shell = shell;
supplied.userData.wheels = [];
for (const side of [-1, 1]) for (const z of [-1.3, 1.3]) {
  const hub = new THREE.Group(), spin = new THREE.Group();
  hub.position.set(side * .8, .34, z); hub.add(spin); supplied.add(hub);
  spin.add(new THREE.Mesh(new THREE.BoxGeometry(.2, .6, .6), new THREE.MeshStandardMaterial()));
  hub.userData = { spin, front: z > 0, hx: side * .8, hz: z };
  supplied.userData.wheels.push(hub);
}
const vehicle = buildAssembly('aurora', 'vehicle', { modelFactory: () => { factoryCalls++; return supplied; } });
assert.equal(vehicle.userData.descriptor.section, 'vehicle');
assert.equal(factoryCalls, 1);
assert.equal(vehicle.userData.modelAvailable, true);
assert.equal(vehicle.getObjectByName('actual-supplied-car'), supplied, 'dyno uses the supplied real model, without substituting a generic car');
for (const name of ['dyno-roller', 'dyno-wheel-chock', 'dyno-restraint-strap']) assert(vehicle.getObjectByName(name), name);
const parked = supplied.position.clone(), spinRest = supplied.userData.wheels[0].userData.spin.quaternion.clone();
updateAssemblyMotion(vehicle, frame, .05, { working: true });
assert(!supplied.userData.wheels[0].userData.spin.quaternion.equals(spinRest), 'actual car wheel references turn on the rollers');
assert(supplied.position.equals(parked), 'car stays parked on the rig');
const onRollers = pose(vehicle);
for (let i = 0; i < 20; i++) updateAssemblyMotion(vehicle, { ...frame, speedKmh: 0 }, .05, { running: false, working: true });
assert.deepEqual(pose(vehicle), onRollers, 'car, wheels and rollers keep the paused pose');
let disposedGeometry = 0;
supplied.traverse(node => node.geometry?.addEventListener('dispose', () => disposedGeometry++));
disposeAssembly(vehicle);
assert.equal(disposedGeometry, 5, 'closing the dyno disposes supplied car geometry');
const unavailable = buildAssembly('volt', 'vehicle');
assert.equal(unavailable.userData.modelAvailable, false);
assert.match(unavailable.userData.availabilityLabel, /недоступна/i);
assert(!unavailable.getObjectByName('electric-motor'), 'missing car factory never invents an engine or generic car');
disposeAssembly(unavailable);

// Actual existing ten-car factories, with only canvas/texture loading stubbed outside the mechanism.
const noop = () => {}, gradient = { addColorStop: noop };
const ctx = new Proxy({ createImageData(w, h) { return { data: new Uint8ClampedArray(w * h * 4) }; },
  getImageData(w, h) { return { data: new Uint8ClampedArray(w * h * 4) }; },
  createLinearGradient: () => gradient, createRadialGradient: () => gradient, measureText: () => ({ width: 20 }) },
{ get: (target, key) => key in target ? target[key] : noop, set: (target, key, value) => (target[key] = value, true) });
globalThis.document = { createElement: () => ({ width: 256, height: 256, getContext: () => ctx }) };
globalThis.window = { innerWidth: 1280, innerHeight: 720, devicePixelRatio: 1 };
Object.defineProperty(globalThis, 'navigator', { value: { maxTouchPoints: 0 }, configurable: true });
THREE.TextureLoader.prototype.load = function () { return new THREE.Texture(); };
const { CAR_SPECS, buildCarModel } = await import('../src/cars.js');
for (const spec of CAR_SPECS) {
  const actual = buildCarModel(spec, 1, { showroom: true });
  const assembly = buildAssembly(spec, 'vehicle', { modelFactory: () => actual });
  assert.equal(assembly.userData.modelAvailable, true, `${spec.id}: actual car model mounted`);
  assert.equal(actual.userData.wheels.length, 4);
  const rotations = actual.userData.wheels.map(wheel => wheel.userData.spin.quaternion.clone());
  const position = actual.position.clone();
  const platform = assembly.getObjectByName('dyno-platform'), platformPose = platform.position.clone();
  updateAssemblyMotion(assembly, frame, .025, { working: true });
  actual.userData.wheels.forEach((wheel, i) => assert(!wheel.userData.spin.quaternion.equals(rotations[i]), `${spec.id}: existing wheel ${i} spins`));
  assert(actual.position.equals(position) && platform.position.equals(platformPose), 'actual car and platform remain parked');
  const paused = pose(assembly);
  updateAssemblyMotion(assembly, frame, .025, { reducedMotion: true, working: true });
  assert.deepEqual(pose(assembly), paused, 'actual complete model respects reduced motion');
  disposeAssembly(assembly);
}
console.log(`PASS ${checked} stock/tier1/tier2 working assemblies; deterministic telemetry, cutaway, pause, reduced motion, drift, EV and geometry disposal`);
console.log('PASS ten distinct dedicated brake rigs, connected suspension architectures and ten actual car factories on parked roller dynos');
