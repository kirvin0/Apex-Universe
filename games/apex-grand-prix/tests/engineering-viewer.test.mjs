import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { buildAssembly, applyAssemblyComponents, setAssemblyExplosion, updateAssemblyHeat, disposeAssembly, AssemblyViewer } from '../src/engineering-viewer.js';
import { engineeringProfile } from '../src/engineering.js';
import * as THREE from '../vendor/three.module.js';

const ids = ['aurora', 'veloce', 'nord', 'kerbside', 'tempest', 'pinnacle', 'cinder', 'volt', 'stratos', 'apex-gt'];
const sections = ['engine', 'gearing', 'suspension', 'chassis'];
const signatures = Object.fromEntries(sections.map(section => [section, new Set()]));
const metrics = [];
for (const id of ids) {
  const profile = engineeringProfile(id);
  for (const section of sections) {
    const assembly = buildAssembly(id, section);
    assert(assembly.isGroup);
    assert.equal(assembly.userData.descriptor.carId, id);
    assert.equal(assembly.userData.explosion, 0, 'new assembly starts assembled');
    for (const node of assembly.userData.explodable) {
      assert(node.position.equals(node.userData.rest), 'initial positions contain no explosion offset');
      if (Number.isFinite(node.userData.revealAt)) assert.equal(node.visible, false, 'combustion internals are covered until disassembly');
    }
    const records = [], names = [];
    let meshes = 0, triangles = 0;
    assembly.traverse(node => {
      names.push(node.name);
      const transform = [...node.position.toArray(), ...node.quaternion.toArray(), ...node.scale.toArray()];
      assert(transform.every(Number.isFinite), `${id}/${section}: finite transform`);
      records.push([node.name, transform, node.geometry?.type, node.geometry?.parameters]);
      if (!node.isMesh) return;
      meshes++;
      const geometry = node.geometry;
      triangles += geometry.index ? geometry.index.count / 3 : geometry.attributes.position.count / 3;
      for (const attribute of Object.values(geometry.attributes)) assert(attribute.array.every(Number.isFinite), `${id}/${section}: finite vertices`);
      if (node.userData.sensor) assert(assembly.userData.hotspots.includes(node));
    });
    assert(meshes >= 15 && meshes < 600, `${id}/${section}: bounded actual geometry (${meshes})`);
    assert(triangles < 150000, `${id}/${section}: bounded triangle count (${triangles})`);
    signatures[section].add(createHash('sha256').update(JSON.stringify(records)).digest('hex'));
    metrics.push({ id, section, meshes, triangles });
    if (section === 'engine') {
      assert.equal(names.filter(name => name === 'cylinder-liner').length, profile.engine.cylinders);
      assert.equal(names.filter(name => name === 'electric-motor').length, profile.engine.motors);
      assert.equal(names.includes('turbocharger'), profile.engine.turbo);
      assert.equal(names.includes('piston'), !profile.electric);
      if (!profile.electric) {
        assert(names.includes('ignition-wire') && names.includes('drive-belt') && names.includes('coolant-hose'));
        const plenum = assembly.getObjectByName('plenum');
        assert.equal(plenum.geometry.type, 'CylinderGeometry', 'intake uses round pipe with no coplanar box/runner end caps');
        const cover = assembly.getObjectByName('cam-cover');
        assert.equal(cover.geometry.type, 'ExtrudeGeometry', 'cast cover has softened edges');
      }
      if (profile.electric) {
        assert(names.includes('inverter') && names.includes('copper-winding'));
        assert(!assembly.userData.hotspots.some(mesh => ['clutch', 'oil'].includes(mesh.userData.sensor)));
      }
    }
    if (section === 'gearing') {
      assert.equal(names.filter(name => name.startsWith('gear-pair-')).length, profile.transmission.gears * 2);
      assert.equal(names.includes('clutch-pack'), !profile.electric);
      if (profile.electric) assert(names.includes('reduction-differential'));
    }
    if (section === 'suspension' || section === 'chassis') {
      assert.equal(names.filter(name => name === 'brake-disc').length, 4);
      assert(assembly.userData.hotspots.some(mesh => mesh.userData.sensor === 'damperF'));
      assert(assembly.userData.hotspots.some(mesh => mesh.userData.sensor === 'damperR'));
    }
    if (id === 'aurora' && section === 'suspension') assert(names.includes('axle-beam'));
    if (id === 'volt' && section === 'suspension') assert(names.includes('air-spring-bellows'));
    if (id === 'apex-gt' && section === 'suspension') assert(names.includes('pushrod') && names.includes('pullrod'));
    if (id === 'volt' && section === 'chassis') assert.equal(names.filter(name => name === 'battery-module').length, 8);
    setAssemblyExplosion(assembly, 1);
    for (const node of assembly.userData.explodable) {
      assert(node.position.equals(node.userData.rest.clone().add(node.userData.explosion)), 'disassembly applies the specified separation');
      if (Number.isFinite(node.userData.revealAt)) assert.equal(node.visible, true);
    }
    setAssemblyExplosion(assembly, 0);
    for (const node of assembly.userData.explodable) assert(node.position.equals(node.userData.rest), 'assembly reset removes every separation');

    // Warm/hot colors derive from exact telemetry keys and thresholds, including isolated axles.
    const sensor = assembly.userData.hotspots[0]?.userData.sensor;
    if (sensor) {
      const hot = { [sensor]: profile.thermal.hot[sensor] };
      updateAssemblyHeat(assembly, hot, true);
      assert(assembly.userData.hotspots.filter(mesh => mesh.userData.sensor === sensor).every(mesh => mesh.userData.heat === 1));
      assert(assembly.userData.hotspots.filter(mesh => mesh.userData.sensor !== sensor).every(mesh => mesh.userData.heat === 0));
      updateAssemblyHeat(assembly, hot, false);
      for (const mesh of assembly.userData.hotspots) {
        assert(mesh.material.color.equals(mesh.userData.baseColor));
        assert.equal(mesh.userData.heat, 0);
      }
      updateAssemblyHeat(assembly, { [sensor]: NaN }, true);
      assert(assembly.userData.hotspots.every(mesh => mesh.userData.heat === 0));
    }
    let geometries = 0, materials = 0;
    assembly.traverse(node => {
      node.geometry?.addEventListener('dispose', () => geometries++);
      node.material?.addEventListener('dispose', () => materials++);
    });
    disposeAssembly(assembly);
    assert.equal(geometries, meshes, `${id}/${section}: every geometry disposed`);
    assert.equal(materials, meshes, `${id}/${section}: every material disposed`);
    assert.equal(assembly.userData.disposed, true);
  }
}
for (const section of sections) assert.equal(signatures[section].size, 10, `${section}: ten structurally distinct assemblies`);

// Installed component tiers change the actual inspected hardware and never rebuild on sensor ticks.
const fullComponents = { induction: 2, internals: 2, cooling: 2, transmission: 2, clutch: 2, dampers: 2, brakeCooling: 2 };
for (const id of ids) for (const section of sections) {
  const assembly = buildAssembly(id, section);
  const stockSignature = assembly.userData.componentSignature;
  const firstCooler = assembly.getObjectByName('heat-exchanger-core');
  let oldCoolerDisposed = false;
  firstCooler?.geometry.addEventListener('dispose', () => { oldCoolerDisposed = true; });
  setAssemblyExplosion(assembly, 1);
  assert.equal(applyAssemblyComponents(assembly, fullComponents), true);
  assert.notEqual(assembly.userData.componentSignature, stockSignature);
  assert.equal(assembly.userData.explosion, 1, 'installing hardware preserves the exploded pose');
  let count = 0, triangles = 0;
  const geometries = [];
  assembly.traverse(node => {
    if (!node.isMesh) return;
    count++;
    geometries.push(node.geometry);
    triangles += node.geometry.index ? node.geometry.index.count / 3 : node.geometry.attributes.position.count / 3;
    assert(node.geometry.attributes.position.array.every(Number.isFinite));
  });
  assert(count < 650 && triangles < 160000, `${id}/${section}: upgrades stay within rendering budget`);
  metrics.push({ id, section: section + '-tier2', meshes: count, triangles });
  const revision = assembly.userData.componentRevision;
  assert.equal(applyAssemblyComponents(assembly, { ...fullComponents }), false, 'identical installed tiers do no geometry work');
  assert.equal(assembly.userData.componentRevision, revision);
  const unchanged = [];
  assembly.traverse(node => { if (node.isMesh) unchanged.push(node.geometry); });
  assert.deepEqual(unchanged, geometries);
  if (section === 'engine') {
    assert(oldCoolerDisposed, 'replaced cooling geometry is disposed');
    assert(assembly.getObjectByName('coolant-expansion-reservoir'));
    assert.equal(!!assembly.getObjectByName('intake-resonance-chamber'), id !== 'volt');
    assert.equal(!!assembly.getObjectByName('piston-valve-pocket'), id !== 'volt');
    if (id === 'volt') assert(assembly.getObjectByName('high-current-busbar'));
  }
  if (section === 'gearing') {
    assert(assembly.getObjectByName('dog-engagement-lug'));
    assert.equal(!!assembly.getObjectByName('performance-friction-disc'), id !== 'volt');
  }
  if (section === 'suspension' || section === 'chassis') {
    assert(assembly.getObjectByName('remote-damper-reservoir'));
    assert(assembly.getObjectByName('brake-air-scoop'));
  }
  updateAssemblyHeat(assembly, engineeringProfile(id).thermal.hot, true);
  assert(assembly.userData.hotspots.every(mesh => mesh.userData.heat === 1), 'new hardware joins sensor heat mapping');
  applyAssemblyComponents(assembly, {});
  assert.equal(assembly.userData.componentSignature, stockSignature, 'removing upgrades restores stock installation');
  assert(!assembly.getObjectByName('remote-damper-reservoir') && !assembly.getObjectByName('performance-friction-disc'));
  disposeAssembly(assembly);
}
const coolerStages = buildAssembly('aurora');
const stockCoreHeight = coolerStages.getObjectByName('heat-exchanger-core').geometry.parameters.shapes.getPoints().reduce((m, p) => Math.max(m, p.y), -Infinity);
applyAssemblyComponents(coolerStages, { cooling: 1 });
const sportCoreHeight = coolerStages.getObjectByName('heat-exchanger-core').geometry.parameters.shapes.getPoints().reduce((m, p) => Math.max(m, p.y), -Infinity);
assert(sportCoreHeight > stockCoreHeight, 'tier1 has a larger actual cooling core');
assert(coolerStages.getObjectByName('radiator-fan-shroud'));
assert(!coolerStages.getObjectByName('coolant-expansion-reservoir'), 'tier1 and tier2 cooling circuits visibly differ');
disposeAssembly(coolerStages);

// Renderer-independent scheduling regression: idle/hidden/disposed bays cannot retain a loop.
let requested = 0, cancelled = 0;
globalThis.document = { hidden: false };
globalThis.requestAnimationFrame = () => ++requested;
globalThis.cancelAnimationFrame = () => cancelled++;
const viewer = Object.assign(Object.create(AssemblyViewer.prototype), {
  disposed: false, visible: true, hasSize: true, frame: null, container: { isConnected: true }, previousTime: 1,
});
viewer.invalidate();
viewer.invalidate();
assert.equal(requested, 1, 'multiple invalidations coalesce into one frame');
viewer.visible = false;
viewer._visibility();
assert.equal(cancelled, 1);
assert.equal(viewer.frame, null);
viewer.invalidate();
assert.equal(requested, 1, 'hidden bay schedules no frames');
viewer.visible = true;
document.hidden = true;
viewer.invalidate();
assert.equal(requested, 1, 'hidden document schedules no frames');
document.hidden = false;
viewer.disposed = true;
viewer.invalidate();
assert.equal(requested, 1, 'disposed bay schedules no frames');

// A rendered idle frame settles, explosion transitions finish, and paused pistons stop.
const animated = Object.assign(Object.create(AssemblyViewer.prototype), {
  disposed: false, visible: true, hasSize: true, frame: null, container: { isConnected: true }, previousTime: null,
  state: { exploded: false, running: false, telemetry: { rpm: 6000 } }, reducedMotion: false,
  assembly: buildAssembly('aurora'), explosion: 0, clock: 0, renderer: { render() {} }, scene: {}, camera: {},
});
const beforeIdle = requested;
animated._render(0);
assert.equal(requested, beforeIdle, 'rendering an idle assembly leaves no loop');
animated.state.exploded = true;
for (let time = 16; time <= 600; time += 16) animated._render(time);
assert.equal(animated.explosion, 1);
assert.equal(animated.frame, null, 'finite exploded transition stops scheduling');
animated.state.running = true;
animated.state.working = true;
animated._render(700);
assert(animated.frame !== null, 'explicit bench running schedules animation');
const movingClock = animated.clock;
const movingPiston = animated.assembly.getObjectByName('piston-assembly').position.clone();
const movingCam = animated.assembly.getObjectByName('camshaft').quaternion.clone();
animated.state.running = false;
animated.state.telemetry = { rpm: 2000, suspensionPhase: 99 };
animated._render(716);
assert.equal(animated.clock, movingClock, 'pause freezes rotation');
assert(animated.assembly.getObjectByName('piston-assembly').position.equals(movingPiston), 'paused redraw preserves piston travel');
assert(animated.assembly.getObjectByName('camshaft').quaternion.equals(movingCam), 'paused redraw preserves cam orientation');
assert.equal(animated.frame, null, 'pause cancels continuous rendering');
animated.reducedMotion = true;
animated.state.running = true;
animated.state.exploded = false;
animated._render(732);
assert.equal(animated.explosion, 0, 'reduced motion immediately settles exploded positions');
assert.equal(animated.clock, movingClock, 'reduced motion suppresses continuous mechanical animation');
assert.equal(animated.frame, null);
animated.reducedMotion = false;
animated.visible = false;
const hiddenClock = animated.clock;
animated._render(20000);
assert.equal(animated.clock, hiddenClock, 'hidden render advances no mechanism time');
assert.equal(animated.frame, null, 'hidden running rig retains no RAF');
animated.disposed = true;
animated.visible = true;
animated._render(21000);
assert.equal(animated.clock, hiddenClock, 'disposed render advances no mechanism time');
assert.equal(animated.frame, null, 'disposed running rig retains no RAF');
disposeAssembly(animated.assembly);

// Section rebuilds inject a freshly owned real model and can replace it without leaving the old rig alive.
let suppliedModels = 0;
const dynoViewer = Object.assign(Object.create(AssemblyViewer.prototype), {
  disposed: false, spec: 'aurora', state: { section: 'vehicle', setup: {}, telemetry: {}, heat: false },
  scene: new THREE.Group(), ground: { position: new THREE.Vector3() }, resetView() {}, invalidate() {},
  modelFactory: () => { suppliedModels++; return new THREE.Group(); },
});
dynoViewer._build('vehicle');
assert.equal(suppliedModels, 1, 'viewer passes modelFactory into its whole-car builder');
const oldDyno = dynoViewer.assembly;
dynoViewer.setState({ modelRevision: 1 });
assert.equal(suppliedModels, 2, 'explicit model revision refreshes the tuned real car');
assert.equal(oldDyno.userData.disposed, true);
dynoViewer.setState({ section: 'brakes' });
assert.equal(dynoViewer.assembly.userData.descriptor.section, 'brakes');
assert.equal(suppliedModels, 2, 'detached brake inspection builds no complete car');
disposeAssembly(dynoViewer.assembly);
console.log('PASS 40 finite, distinct subsystem assemblies; EV architecture, exact sensor heat, disposal and hidden renderer lifecycle');
console.log(JSON.stringify({ maxMeshes: Math.max(...metrics.map(row => row.meshes)), maxTriangles: Math.max(...metrics.map(row => row.triangles)) }));
