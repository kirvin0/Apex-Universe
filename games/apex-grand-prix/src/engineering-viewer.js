import * as THREE from '../vendor/three.module.js';
import { engineeringProfile } from './engineering.js';
import { prepareAssemblyMotion, updateAssemblyMotion } from './assembly-motion.js';
export { updateAssemblyMotion } from './assembly-motion.js';

const SECTIONS = ['engine', 'gearing', 'suspension', 'chassis', 'brakes', 'vehicle'];
const Y = new THREE.Vector3(0, 1, 0);
const PALETTE = { alloy: 0xaeb7bd, dark: 0x30363b, steel: 0x737e85, rubber: 0x171b1e, copper: 0xb7784e, red: 0x9d3335 };
// Wheelbase and track use the same dimensions as the driving cars; no car-art/DOM dependency.
const DIMENSIONS = { aurora: [1.545, 2.50], veloce: [1.58, 2.70], nord: [1.58, 2.72],
  kerbside: [1.52, 2.46], tempest: [1.76, 2.55], pinnacle: [1.68, 2.62],
  cinder: [1.58, 2.84], volt: [1.64, 2.78], stratos: [1.42, 2.48], 'apex-gt': [1.76, 2.68] };
const clamp = (v, min, max) => Math.max(min, Math.min(max, v));
const COMPONENT_KEYS = ['induction', 'internals', 'cooling', 'transmission', 'clutch', 'dampers', 'brakeCooling'];
// Matches the cars' existing mass / brake / top-speed classes without loading DOM-bound car art.
const BRAKE_LOAD = { aurora: [1, 12.5, 178], veloce: [1.05, 13.2, 232], nord: [1.08, 14.4, 218],
  kerbside: [1, 11.6, 202], tempest: [.95, 12.8, 258], pinnacle: [.92, 12.2, 285],
  cinder: [1.22, 12.1, 244], volt: [1.18, 13.8, 214], stratos: [.86, 15.8, 224], 'apex-gt': [.98, 15.2, 272] };

function material(color, metalness = .60, roughness = .43) {
  if (color === PALETTE.dark || color === PALETTE.rubber) { metalness = .18; roughness = .57; }
  else if (color === PALETTE.alloy) { metalness = .78; roughness = .30; }
  else if (color === PALETTE.steel) { metalness = .84; roughness = .34; }
  return new THREE.MeshStandardMaterial({ color, metalness, roughness });
}

function part(parent, name, geometry, color = PALETTE.alloy, at = [0, 0, 0], sensor) {
  const mesh = new THREE.Mesh(geometry, material(color));
  mesh.name = name;
  mesh.position.fromArray(at);
  mesh.castShadow = true;
  mesh.receiveShadow = true;
  if (sensor) mesh.userData.sensor = sensor;
  mesh.userData.baseColor = mesh.material.color.clone();
  parent.add(mesh);
  return mesh;
}

function box(parent, name, size, at, color, sensor) {
  return part(parent, name, new THREE.BoxGeometry(...size), color, at, sensor);
}

function casting(parent, name, size, at, color = PALETTE.alloy, sensor) {
  const [w, h, d] = size, r = Math.min(.045, w * .12, h * .20), x = -w / 2, y = -h / 2;
  const shape = new THREE.Shape();
  shape.moveTo(x + r, y); shape.lineTo(x + w - r, y); shape.quadraticCurveTo(x + w, y, x + w, y + r);
  shape.lineTo(x + w, y + h - r); shape.quadraticCurveTo(x + w, y + h, x + w - r, y + h);
  shape.lineTo(x + r, y + h); shape.quadraticCurveTo(x, y + h, x, y + h - r);
  shape.lineTo(x, y + r); shape.quadraticCurveTo(x, y, x + r, y);
  const bevel = Math.min(.012, d * .10, h * .10);
  const geometry = new THREE.ExtrudeGeometry(shape, { depth: d - bevel * 2, steps: 1,
    bevelEnabled: true, bevelSize: bevel, bevelThickness: bevel, bevelSegments: 2, curveSegments: 4 });
  geometry.translate(0, 0, -d / 2 + bevel);
  const mesh = part(parent, name, geometry, color, at, sensor);
  mesh.material.roughness = color === PALETTE.dark ? .60 : .48;
  return mesh;
}

function pipe(parent, name, points, radius, color, sensor) {
  return part(parent, name, new THREE.TubeGeometry(new THREE.CatmullRomCurve3(points.map(p => new THREE.Vector3(...p))),
    24, radius, 8, false), color, [0, 0, 0], sensor);
}

function cylinder(parent, name, radius, length, at, color, sensor, radiusTop = radius) {
  return part(parent, name, new THREE.CylinderGeometry(radiusTop, radius, length, 32), color, at, sensor);
}

function rod(parent, name, start, end, radius = .025, color = PALETTE.steel, sensor) {
  const a = new THREE.Vector3(...start), b = new THREE.Vector3(...end), delta = b.clone().sub(a);
  const mesh = cylinder(parent, name, radius, delta.length(), a.clone().add(b).multiplyScalar(.5).toArray(), color, sensor);
  mesh.quaternion.setFromUnitVectors(Y, delta.normalize());
  mesh.userData.linkStart = start;
  mesh.userData.linkEnd = end;
  mesh.userData.linkLength = a.distanceTo(b);
  return mesh;
}

function ring(parent, name, radius, thickness, at, color, sensor) {
  return part(parent, name, new THREE.TorusGeometry(radius, thickness, 8, 48), color, at, sensor);
}

function assemblyGroup(parent, name, at, explosion) {
  const group = new THREE.Group();
  group.name = name;
  group.position.fromArray(at);
  group.userData.rest = group.position.clone();
  group.userData.explosion = new THREE.Vector3(...explosion);
  parent.add(group);
  return group;
}

function bolts(parent, center, radius, count = 8, axis = 'y') {
  for (let i = 0; i < count; i++) {
    const t = i / count * Math.PI * 2;
    const at = axis === 'z' ? [center[0] + Math.cos(t) * radius, center[1] + Math.sin(t) * radius, center[2]]
      : [center[0] + Math.cos(t) * radius, center[1], center[2] + Math.sin(t) * radius];
    const bolt = part(parent, 'fastener', new THREE.CylinderGeometry(.018, .018, .025, 6), PALETTE.dark, at);
    if (axis === 'z') bolt.rotation.x = Math.PI / 2;
  }
}

function fins(parent, name, size, at, count, sensor) {
  box(parent, name, size, at, PALETTE.dark, sensor);
  for (let i = 0; i < count; i++) box(parent, 'cooling-fin', [size[0], .018, size[2]],
    [at[0], at[1] + size[1] / 2 + .018 + i * .033, at[2]], PALETTE.alloy, sensor);
}

function turbo(parent, x, z) {
  const g = assemblyGroup(parent, 'turbocharger', [x, .52, z], [Math.sign(x) * .35, .12, 0]);
  ring(g, 'compressor-volute', .16, .065, [0, 0, 0], PALETTE.alloy, 'oil');
  cylinder(g, 'compressor-hub', .10, .10, [0, 0, 0], PALETTE.steel, 'oil').rotation.x = Math.PI / 2;
  rod(g, 'compressor-outlet', [.13, .12, 0], [.38, .12, 0], .06, PALETTE.alloy, 'coolant');
  ring(g, 'turbine-volute', .14, .052, [0, 0, -.19], PALETTE.copper, 'oil');
  rod(g, 'turbine-shaft', [0, 0, -.27], [0, 0, .07], .035, PALETTE.steel, 'oil');
  const impeller = assemblyGroup(g, 'turbo-impeller', [0, 0, .065], [0, 0, .08]);
  impeller.userData.motion = 'turbo';
  for (let i = 0; i < 9; i++) {
    const angle = i / 9 * Math.PI * 2;
    box(impeller, 'compressor-blade', [.10, .018, .018], [Math.cos(angle) * .065, Math.sin(angle) * .065, 0], PALETTE.alloy, 'oil').rotation.z = angle + .5;
  }
}

function combustion(root, profile) {
  const e = profile.engine, banks = e.architecture === 'inline' ? 1 : 2, perBank = e.cylinders / banks;
  const spacing = .225, length = Math.max(.64, perBank * spacing + .14);
  const crank = assemblyGroup(root, 'crankshaft', [0, .15, 0], [0, -.24, 0]);
  crank.userData.revealAt = .12;
  const shaft = cylinder(crank, 'main-journal', .052, length + .14, [0, 0, 0], PALETTE.steel, 'oil');
  shaft.rotation.x = Math.PI / 2;
  crank.userData.motion = 'shaft';
  for (let i = 0; i < perBank; i++) {
    const z = (i - (perBank - 1) / 2) * spacing;
    const weight = cylinder(crank, 'crank-counterweight', .105, .05, [0, 0, z], PALETTE.dark, 'oil');
    weight.rotation.x = Math.PI / 2;
    box(crank, 'crank-throw', [.055, .09, .055], [Math.sin(i * Math.PI) * .055, Math.cos(i * Math.PI) * .055, z], PALETTE.copper, 'oil');
  }
  const sump = assemblyGroup(root, 'oil-sump', [0, .025, 0], [0, -.33, 0]);
  casting(sump, 'cast-sump', [.43, .16, length], [0, 0, 0], PALETTE.steel, 'oil');
  for (let i = 0; i < 6; i++) casting(sump, 'sump-rib', [.44, .024, .025], [0, -.080, (i - 2.5) * length / 7], PALETTE.alloy, 'oil');
  for (let b = 0; b < banks; b++) {
    const side = banks === 1 ? 0 : b === 0 ? -1 : 1;
    const angle = e.architecture === 'boxer' ? side * -Math.PI / 2 : side * -.48;
    const bank = assemblyGroup(root, 'cylinder-bank', [side * .09, .16, 0], [side * .24, .05, 0]);
    bank.rotation.z = angle;
    for (const s of [-1, 1]) {
      const jacket = assemblyGroup(bank, 'block-casting-half', [s * .17, .18, 0], [s * .28, 0, 0]);
      casting(jacket, 'water-jacket', [.065, .39, length], [0, 0, 0], PALETTE.steel, 'coolant');
      jacket.children[0].userData.cutawayOpacity = .10;
      for (let i = 0; i < perBank + 1; i++) casting(jacket, 'block-reinforcing-rib', [.025, .27, .027],
        [s * .044, -.015, (i - perBank / 2) * spacing], PALETTE.alloy, 'coolant');
      for (let i = 0; i < perBank; i++) {
        const z = (i - (perBank - 1) / 2) * spacing;
        const plug = cylinder(jacket, 'core-plug', .037, .018, [s * .041, .035, z], PALETTE.alloy, 'coolant');
        plug.rotation.z = Math.PI / 2;
      }
    }
    for (const s of [-1, 1]) casting(bank, 'block-end-casting', [.36, .37, .065], [0, .18, s * (length / 2 - .02)], PALETTE.steel, 'coolant').userData.cutawayOpacity = .10;
    for (let i = 0; i < perBank; i++) {
      const z = (i - (perBank - 1) / 2) * spacing;
      const internals = assemblyGroup(bank, 'cylinder-internals', [0, 0, z], [0, 0, 0]);
      internals.userData.revealAt = .12;
      const liner = cylinder(internals, 'cylinder-liner', .101, .045, [0, .35, 0], PALETTE.steel, 'coolant');
      liner.userData.cylinder = b * perBank + i + 1;
      const piston = assemblyGroup(internals, 'piston-assembly', [0, .25, 0], [0, .11, 0]);
      cylinder(piston, 'piston', .09, .12, [0, 0, 0], PALETTE.alloy, 'oil');
      for (const y of [.025, .043]) {
        const seal = ring(piston, 'piston-ring', .091, .005, [0, y, 0], PALETTE.dark, 'oil');
        seal.rotation.x = Math.PI / 2;
      }
      const connectingRod = rod(piston, 'connecting-rod', [0, -.02, 0], [0, -.25, 0], .023, PALETTE.steel, 'oil');
      connectingRod.userData.motion = 'connectingRod';
      connectingRod.userData.phase = (i + b * .5) * Math.PI;
      piston.userData.motion = 'piston'; piston.userData.phase = (i + b * .5) * Math.PI;
    }
    const head = assemblyGroup(bank, 'cylinder-head', [0, .425, 0], [0, .35, 0]);
    casting(head, 'head-casting', [.41, .10, length + .035], [0, 0, 0], PALETTE.alloy, 'coolant').userData.cutawayOpacity = .10;
    casting(head, 'cam-cover', [.35, .105, length - .035], [0, .105, 0], PALETTE.dark, 'oil').userData.cutawayOpacity = .10;
    casting(head, 'cover-inlay', [.075, .007, length * .70], [-.10, .164, 0], PALETTE.steel).userData.cutawayOpacity = .10;
    for (const side of [-1, 1]) {
      const cam = assemblyGroup(head, 'camshaft', [side * .09, .075, 0], [0, .12, 0]);
      cam.userData.motion = 'shaft'; cam.userData.ratio = .5; cam.userData.revealAt = .12;
      rod(cam, 'cam-journal', [0, 0, -length / 2], [0, 0, length / 2], .024, PALETTE.steel, 'oil');
      for (let i = 0; i < perBank; i++) {
        const z = (i - (perBank - 1) / 2) * spacing;
        cylinder(cam, 'cam-lobe', .043, .034, [0, .018, z], PALETTE.copper, 'oil').rotation.x = Math.PI / 2;
        const valve = assemblyGroup(head, 'valve-assembly', [side * .09, -.035, z], [0, 0, 0]);
        valve.userData.motion = 'valve'; valve.userData.phase = (i + side * .5) * Math.PI; valve.userData.revealAt = .12;
        cylinder(valve, 'valve-stem', .008, .115, [0, 0, 0], PALETTE.steel, 'oil');
        cylinder(valve, 'valve-head', .036, .012, [0, -.06, 0], PALETTE.alloy, 'oil');
      }
    }
    for (let i = 0; i < perBank; i++) {
      const z = (i - (perBank - 1) / 2) * spacing;
      for (const s of [-1, 1]) cylinder(head, 'cam-cover-bolt', .014, .012, [s * .135, .163, z], PALETTE.alloy);
      casting(head, 'ignition-coil', [.065, .027, .105], [.015, .172, z], PALETTE.dark);
      pipe(head, 'ignition-wire', [[.035, .175, z], [.10, .205, z], [.21, .14, z]], .008, PALETTE.rubber);
      pipe(bank, 'exhaust-primary', [[-.19, .39, z], [-.30, .36, z], [-.37, .18, z], [-.41, .18, -.20]], .030, PALETTE.copper, 'oil');
    }
  }
  const inline = banks === 1;
  const inlet = assemblyGroup(root, 'intake-plenum', [inline ? .37 : 0, e.architecture === 'boxer' ? .48 : inline ? .60 : .78, 0], [inline ? .15 : 0, .31, 0]);
  const plenum = cylinder(inlet, 'plenum', inline ? .09 : .13, length * .85, [0, 0, 0], PALETTE.steel, 'coolant');
  plenum.rotation.x = Math.PI / 2;
  const butterfly = cylinder(inlet, 'throttle-butterfly', .078, .012, [0, 0, length * .85 / 2 + .022], PALETTE.copper);
  butterfly.rotation.x = Math.PI / 2; butterfly.userData.motion = 'throttle';
  for (let i = 0; i < perBank; i++) {
    const z = (i - (perBank - 1) / 2) * spacing;
    if (inline) pipe(inlet, 'intake-runner', [[-.02, -.025, z], [-.12, -.05, z], [-.17, -.12, z]], .032, PALETTE.alloy, 'coolant');
    else for (const s of [-1, 1]) pipe(inlet, 'intake-runner', [[s * .06, -.04, z], [s * .20, -.09, z], [s * .25, -.17, z]], .033, PALETTE.alloy, 'coolant');
  }
  const timing = assemblyGroup(root, 'timing-drive', [0, .28, length / 2 + .085], [0, 0, .29]);
  casting(timing, 'timing-backplate', [.33, .42, .025], [0, .03, -.04], PALETTE.dark);
  for (const [x, y, r] of [[0, -.13, .10], [-.10, .19, .075], [.10, .19, .075]]) {
    const pulleyGroup = assemblyGroup(timing, 'timing-pulley-assembly', [x, y, 0], [0, 0, 0]);
    pulleyGroup.userData.motion = 'shaft'; pulleyGroup.userData.ratio = y < 0 ? 1 : .5;
    const pulley = cylinder(pulleyGroup, 'timing-pulley', r, .034, [0, 0, 0], PALETTE.steel, 'oil'); pulley.rotation.x = Math.PI / 2;
    ring(pulleyGroup, 'pulley-rim', r * .85, .010, [0, 0, .024], PALETTE.dark, 'oil');
    cylinder(pulleyGroup, 'pulley-hub', .026, .055, [0, 0, .020], PALETTE.alloy).rotation.x = Math.PI / 2;
    box(pulleyGroup, 'pulley-index', [.018, r * .6, .009], [0, r * .47, .025], PALETTE.copper);
  }
  pipe(timing, 'drive-belt', [[-.10, -.15, .034], [-.17, .18, .034], [-.10, .265, .034], [.10, .265, .034], [.17, .18, .034], [.10, -.15, .034], [0, -.235, .034], [-.10, -.15, .034]], .011, PALETTE.rubber);
  const accessory = assemblyGroup(root, 'alternator', [.30, .18, length / 2 + .015], [.18, -.05, .12]);
  cylinder(accessory, 'alternator-housing', .105, .16, [0, 0, 0], PALETTE.alloy).rotation.x = Math.PI / 2;
  for (let n = 0; n < 12; n++) {
    const a = n / 12 * Math.PI * 2;
    box(accessory, 'alternator-vent', [.020, .045, .018], [Math.cos(a) * .075, Math.sin(a) * .075, .089], PALETTE.dark).rotation.z = a;
  }
  const alternatorPulley = assemblyGroup(accessory, 'alternator-pulley-drive', [0, 0, .11], [0, 0, 0]);
  alternatorPulley.userData.motion = 'shaft'; alternatorPulley.userData.ratio = 1.5;
  cylinder(alternatorPulley, 'alternator-pulley', .07, .035, [0, 0, 0], PALETTE.dark).rotation.x = Math.PI / 2;
  box(alternatorPulley, 'alternator-pulley-index', [.018, .045, .008], [0, .035, .021], PALETTE.alloy);
  if (e.turbo) {
    turbo(root, -.52, -length * .19);
    if (banks === 2 && e.architecture !== 'boxer') turbo(root, .57, length * .18);
    pipe(root, 'charge-pipe', [[-.51, .63, -length * .19], [-.47, .80, -.12], [.25, .80, .13], [.37, .61, .17]], .043, PALETTE.alloy, 'coolant');
  }
  const coolant = assemblyGroup(root, 'coolant-rail', [.31, .25, -length / 2], [.15, .05, -.10]);
  pipe(coolant, 'coolant-hose', [[0, .20, .03], [.13, .16, -.06], [.17, -.05, -.08], [.04, -.12, .03]], .034, PALETTE.rubber, 'coolant');
  cylinder(root, 'oil-filter', .061, .16, [.29, .13, -.24], PALETTE.dark, 'oil');
  casting(root, 'engine-mount', [.18, .08, .15], [-.27, .10, length * .25], PALETTE.dark);
}

function electric(root, profile) {
  for (let i = 0; i < profile.engine.motors; i++) {
    const motor = assemblyGroup(root, 'electric-motor', [(i - .5) * 1.08, .35, 0], [(i - .5) * .55, 0, 0]);
    motor.userData.motor = i + 1;
    // Exposed copper end windings surround a permanent-magnet rotor.
    for (const z of [-.25, .25]) {
      ring(motor, 'stator-end-ring', .29, .034, [0, 0, z], PALETTE.alloy, 'motor');
      bolts(motor, [0, 0, z], .28, 8, 'z');
    }
    for (let n = 0; n < 16; n++) {
      const a = n / 16 * Math.PI * 2;
      box(motor, 'copper-winding', [.07, .07, .43], [Math.cos(a) * .245, Math.sin(a) * .245, 0], PALETTE.copper, 'motor').rotation.z = a;
    }
    const rotor = assemblyGroup(motor, 'permanent-magnet-rotor', [0, 0, 0], [0, 0, .40]);
    rotor.userData.motion = 'shaft';
    cylinder(rotor, 'rotor-core', .17, .42, [0, 0, 0], PALETTE.steel, 'motor').rotation.x = Math.PI / 2;
    rod(rotor, 'motor-shaft', [0, 0, -.38], [0, 0, .40], .044, PALETTE.alloy, 'motor');
    for (let n = 0; n < 8; n++) {
      const a = n / 8 * Math.PI * 2;
      box(rotor, 'rotor-magnet', [.05, .028, .35], [Math.cos(a) * .17, Math.sin(a) * .17, 0], PALETTE.dark, 'motor').rotation.z = a;
    }
    const inverter = assemblyGroup(root, 'inverter', [(i - .5) * 1.08, .94, -.02], [0, .30, 0]);
    fins(inverter, 'power-electronics', [.66, .13, .50], [0, 0, 0], 5, 'inverter');
    for (const x of [-.17, 0, .17]) rod(root, 'high-voltage-cable', [(i - .5) * 1.08 + x, .82, -.15], [(i - .5) * 1.08 + x, .54, -.25], .022, 0xb36b32, 'inverter');
  }
}

function gearGeometry(radius, teeth, thickness) {
  const shape = new THREE.Shape();
  for (let i = 0; i < teeth * 4; i++) {
    const a = i / (teeth * 4) * Math.PI * 2, r = radius * (i % 4 < 2 ? 1 : .89);
    if (!i) shape.moveTo(Math.cos(a) * r, Math.sin(a) * r);
    else shape.lineTo(Math.cos(a) * r, Math.sin(a) * r);
  }
  shape.closePath();
  const hole = new THREE.Path();
  hole.absarc(0, 0, radius * .24, 0, Math.PI * 2, true);
  shape.holes.push(hole);
  const geometry = new THREE.ExtrudeGeometry(shape, { depth: thickness, bevelEnabled: true, bevelSegments: 1, steps: 1, bevelSize: .004, bevelThickness: .004, curveSegments: 16 });
  geometry.translate(0, 0, -thickness / 2);
  return geometry;
}

function gearing(root, profile) {
  const count = profile.transmission.gears, length = count * .17 + .24;
  const carrier = assemblyGroup(root, 'transmission-cradle', [0, -.12, 0], [0, -.26, 0]);
  box(carrier, 'gearbox-case-base', [1.05, .14, length + .12], [0, 0, 0], PALETTE.dark, 'gearbox');
  for (const z of [-length / 2, length / 2]) {
    box(carrier, 'bearing-carrier', [.98, .39, .065], [0, .26, z], PALETTE.alloy, 'gearbox');
    for (const x of [-.24, .24]) {
      const race = ring(carrier, 'shaft-bearing', .11, .025, [x, .38, z + .04], PALETTE.dark, 'gearbox');
      race.userData.bearing = true;
    }
  }
  for (const side of [-1, 1]) {
    const train = assemblyGroup(root, side === -1 ? 'input-shaft' : 'output-shaft', [side * .24, .26, 0], [side * .21, .12, 0]);
    train.userData.motion = 'gearshaft';
    train.userData.direction = side;
    rod(train, 'splined-shaft', [0, 0, -length / 2 - .16], [0, 0, length / 2 + .16], .042, PALETTE.steel, 'gearbox');
    for (let i = 0; i < count; i++) {
      const variation = profile.engine.cylinders * .0015;
      const r = (side < 0 ? .14 + i / Math.max(1, count - 1) * .15 : .34 - i / Math.max(1, count - 1) * .15) + variation;
      const g = part(train, 'gear-pair-' + (i + 1), gearGeometry(r, Math.round(r * 90), .09), i % 2 ? PALETTE.steel : PALETTE.alloy, [0, 0, (i - (count - 1) / 2) * .17], 'gearbox');
      g.userData.gear = i + 1;
      ring(train, 'synchronizer', .087, .017, [0, 0, g.position.z + .06], PALETTE.copper, 'gearbox');
    }
  }
  if (!profile.electric) {
    const clutch = assemblyGroup(root, 'clutch-pack', [-.24, .26, -length / 2 - .28], [0, 0, -.35]);
    clutch.userData.motion = 'clutch';
    for (let i = 0; i < (profile.transmission.type.toLowerCase().includes('dct') ? 5 : 3); i++) {
      const disc = cylinder(clutch, 'clutch-disc', .28 - (i % 2) * .025, .025, [0, 0, i * .035], i % 2 ? PALETTE.dark : PALETTE.steel, 'clutch');
      disc.rotation.x = Math.PI / 2;
    }
    bolts(clutch, [0, 0, .13], .22, 8, 'z');
    box(clutch, 'clutch-index', [.035, .09, .015], [.16, .08, .15], PALETTE.copper, 'clutch');
    const sleeve = assemblyGroup(root, 'engagement-sleeve', [.24, .26, 0], [0, .04, 0]);
    sleeve.userData.motion = 'engagement';
    ring(sleeve, 'engagement-collar', .12, .024, [0, 0, .065], PALETTE.copper, 'gearbox');
    for (const side of [-1, 1]) box(sleeve, 'engagement-fork', [.033, .16, .026], [side * .13, .07, .065], PALETTE.copper, 'gearbox');
  } else {
    const diff = assemblyGroup(root, 'reduction-differential', [.24, .26, -.36], [.25, .10, -.22]);
    diff.userData.motion = 'differential';
    cylinder(diff, 'differential-case', .24, .32, [0, 0, 0], PALETTE.steel, 'gearbox').rotation.z = Math.PI / 2;
    rod(diff, 'half-shafts', [-.55, 0, 0], [.55, 0, 0], .036, PALETTE.alloy, 'gearbox');
    box(diff, 'differential-index', [.04, .08, .06], [.18, .18, 0], PALETTE.copper, 'gearbox');
  }
  const dct = profile.transmission.type.toLowerCase().includes('dct');
  const sequential = /seq|секвент/.test(profile.transmission.type.toLowerCase());
  if (dct) {
    const mechatronics = assemblyGroup(root, 'dual-clutch-mechatronics', [.57, .36, 0], [.25, .1, 0]);
    box(mechatronics, 'valve-body', [.22, .18, length * .7], [0, 0, 0], PALETTE.alloy, 'gearbox');
    for (let i = 0; i < 4; i++) cylinder(mechatronics, 'hydraulic-solenoid', .035, .19, [.04, .12, (i - 1.5) * .17], PALETTE.dark, 'gearbox');
  } else if (sequential) {
    const barrel = cylinder(root, 'sequential-selector-barrel', .095, length * .85, [.45, .62, 0], PALETTE.dark, 'gearbox');
    barrel.rotation.x = Math.PI / 2;
    barrel.userData.motion = 'selector';
    for (let i = 0; i < 4; i++) ring(root, 'selector-drum-groove', .097, .008, [.45, .62, (i - 1.5) * length / 5], PALETTE.alloy, 'gearbox');
  } else if (!profile.electric) {
    const selector = assemblyGroup(root, 'manual-shift-linkage', [.43, .60, 0], [0, .2, 0]);
    selector.userData.motion = 'selector';
    rod(selector, 'shift-lever', [0, 0, 0], [0, .32, .12], .023, PALETTE.steel);
    cylinder(selector, 'shift-knob', .055, .07, [0, .35, .13], PALETTE.dark);
  }
  if (!profile.electric) {
    rod(root, 'selector-rail', [.44, .66, -length / 2], [.44, .66, length / 2], .018, PALETTE.steel, 'gearbox');
    for (let i = 0; i < count; i++) box(root, 'selector-fork', [.16, .045, .035], [.37, .57, (i - (count - 1) / 2) * .17], PALETTE.copper, 'gearbox');
  }
}

function spring(parent, start, end, radius, turns = 8) {
  const a = new THREE.Vector3(...start), b = new THREE.Vector3(...end), direction = b.clone().sub(a), length = direction.length();
  const points = [];
  for (let i = 0; i <= turns * 16; i++) {
    const t = i / (turns * 16), angle = t * turns * Math.PI * 2;
    points.push(new THREE.Vector3(Math.cos(angle) * radius, t * length, Math.sin(angle) * radius));
  }
  const coil = part(parent, 'coil-spring', new THREE.TubeGeometry(new THREE.CatmullRomCurve3(points), turns * 16, .016, 8, false), PALETTE.red, start);
  coil.material.metalness = .54; coil.material.roughness = .27;
  coil.quaternion.setFromUnitVectors(Y, direction.normalize());
  Object.assign(coil.userData, { motion: 'link', linkStart: start, linkEnd: end, linkLength: length, linkAtStart: true });
  return coil;
}

function suspension(root, profile, chassis = false) {
  const frontType = profile.suspension.front.toLowerCase(), rearType = profile.suspension.rear.toLowerCase();
  const [track, actualWheelbase] = DIMENSIONS[profile.id];
  const wheelbase = chassis ? actualWheelbase : actualWheelbase * .56;
  for (const front of [true, false]) {
    const z = front ? wheelbase / 2 : -wheelbase / 2, type = front ? frontType : rearType, sensor = front ? 'damperF' : 'damperR';
    const axle = assemblyGroup(root, front ? 'front-suspension' : 'rear-suspension', [0, .08, z], [0, 0, front ? .24 : -.24]);
    axle.userData.construction = type;
    box(axle, 'subframe', [track * .60, .12, .25], [0, .02, 0], PALETTE.dark);
    rod(axle, 'anti-roll-bar', [-track * .38, .14, .14], [track * .38, .14, .14], .022, PALETTE.steel);
    for (const s of [-1, 1]) {
      const corner = assemblyGroup(axle, 'wheel-corner', [s * track / 2, .10, 0], [s * .28, 0, 0]);
      corner.userData.motion = 'suspension';
      corner.userData.phase = s < 0 ? 0 : Math.PI;
      const knuckle = assemblyGroup(corner, 'steering-knuckle', [0, 0, 0], [0, 0, 0]);
      knuckle.userData.motion = 'steering'; knuckle.userData.front = front;
      casting(knuckle, 'upright-casting', [.055, .29, .080], [-s * .065, .10, -.015], PALETTE.alloy);
      for (const y of [-.02, .22]) cylinder(knuckle, 'upright-ball-joint', .036, .045, [-s * .06, y, 0], PALETTE.steel);
      const wheel = assemblyGroup(knuckle, 'wheel-rotor', [0, 0, 0], [0, 0, 0]);
      wheel.userData.motion = 'wheel';
      const discRadius = brakeDimensions(profile, front).radius;
      const disc = cylinder(wheel, 'brake-disc', discRadius, .032, [0, .0, 0], PALETTE.steel, 'brakes');
      disc.rotation.z = Math.PI / 2;
      const hub = cylinder(wheel, 'wheel-hub', .065, .12, [s * .035, 0, 0], PALETTE.alloy, 'brakes');
      hub.rotation.z = Math.PI / 2;
      casting(knuckle, 'brake-caliper', [.10, discRadius * .9, .07], [s * .035, .03, discRadius * .84], PALETTE.red, 'brakes');
      const brakePiston = cylinder(knuckle, 'brake-piston', .032, .045, [s * .07, .03, discRadius * .84], PALETTE.alloy, 'brakes');
      brakePiston.rotation.z = Math.PI / 2;
      brakePiston.userData.motion = 'brake'; brakePiston.userData.side = s;
      ring(wheel, 'wheel-rim', .30, .022, [s * .065, 0, 0], PALETTE.alloy).rotation.y = Math.PI / 2;
      const tyre = ring(wheel, 'tyre-section', .35, .047, [s * .065, 0, 0], PALETTE.rubber);
      tyre.rotation.y = Math.PI / 2; tyre.userData.cutawayOpacity = .20;
      for (let n = 0; n < 5; n++) {
        const angle = n / 5 * Math.PI * 2;
        rod(wheel, 'wheel-spoke', [s * .075, Math.cos(angle) * .09, Math.sin(angle) * .09],
          [s * .075, Math.cos(angle) * .29, Math.sin(angle) * .29], .017, PALETTE.alloy);
      }
      for (let n = 0; n < 16; n++) {
        const a = n / 16 * Math.PI * 2;
        const hole = cylinder(wheel, 'disc-vent', .007, .034, [s * .017, Math.cos(a) * discRadius * .78, Math.sin(a) * discRadius * .78], PALETTE.dark);
        hole.rotation.z = Math.PI / 2;
      }
      const pushrod = /push|pull|rod|inboard/.test(type), pullrod = /pull/.test(type);
      const strut = /mac|strut|макферсон/.test(type), beam = /beam|torsion|solid|live|балка|торсион/.test(type);
      const pneumatic = /пневм|air/.test(type);
      const arm = (name, start, end, radius, color) => {
        rod(corner, name, start, end, radius, color).userData.motion = 'link';
        const pivot = assemblyGroup(corner, 'control-arm-bushing', end, [0, 0, 0]);
        pivot.userData.motion = 'fixedMount';
        ring(pivot, 'rubber-pivot-eye', .037, .012, [0, 0, 0], PALETTE.rubber);
        cylinder(pivot, 'pivot-bolt', .014, .055, [0, 0, 0], PALETTE.steel).rotation.x = Math.PI / 2;
      };
      if (beam) arm('trailing-arm', [-s * .06, -.02, 0], [-s * .06, -.02, .43], .032, PALETTE.steel);
      else for (const dz of [-.15, .15]) arm('lower-control-arm', [-s * .06, -.02, 0], [-s * .48, -.08, dz], .025, PALETTE.alloy);
      if (!strut && !beam) for (const dz of [-.13, .13]) arm('upper-control-arm', [-s * .06, .22, 0], [-s * .39, .27, dz], .018, PALETTE.steel);
      if (/multi|много|пятирычаж/.test(type)) rod(corner, 'toe-link', [-s * .02, .10, -.10], [-s * .52, .15, -.23], .016, PALETTE.steel).userData.motion = 'link';
      const rockerY = pullrod ? .02 : .52;
      const lower = pushrod ? [-s * .40, rockerY, -.07] : [-s * .10, .04, -.07];
      const upper = [-s * (pushrod ? .72 : .25), pushrod ? rockerY : profile.id === 'kerbside' ? .83 : .65, -.07];
      if (pushrod) rod(corner, pullrod ? 'pullrod' : 'pushrod', pullrod ? [-s * .10, .35, -.07] : [-s * .10, .04, -.07],
        [-s * .40, rockerY, -.07], .018, PALETTE.alloy).userData.motion = 'link';
      if (pushrod) {
        // The wheel's push/pullrod drives an inboard bellcrank and horizontal coilover.
        const rocker = assemblyGroup(corner, 'suspension-rocker', [-s * .40, rockerY, -.07], [0, 0, 0]);
        rocker.userData.motion = 'rocker'; rocker.userData.side = s;
        ring(rocker, 'rocker-bearing', .055, .018, [0, 0, 0], PALETTE.copper);
        casting(rocker, 'rocker-lever', [.12, .045, .04], [-s * .035, .02, 0], PALETTE.alloy);
      }
      const bodyEnd = lower.map((value, i) => value + (upper[i] - value) * .58);
      const damper = rod(corner, 'damper-body', lower, bodyEnd, .043, PALETTE.alloy, sensor);
      damper.userData.motion = 'link';
      damper.userData.linkEnd = upper; damper.userData.linkRigid = true;
      damper.userData.inboard = pushrod; damper.userData.side = s;
      damper.userData.compressionLength = new THREE.Vector3(...upper).distanceTo(new THREE.Vector3(...lower));
      damper.userData.localRest = damper.position.clone();
      const insertion = .48, rodStart = lower.map((value, i) => value + (upper[i] - value) * insertion);
      const damperRod = rod(corner, 'damper-rod', rodStart, upper, .018, PALETTE.steel, sensor);
      Object.assign(damperRod.userData, { motion: 'damperRod', damperLower: lower, damperUpper: upper,
        damperInsertion: damper.userData.compressionLength * insertion, inboard: pushrod, side: s });
      if (pneumatic) {
        cylinder(corner, 'air-spring-bellows', .105, .30, [-s * .17, .33, -.07], PALETTE.rubber, sensor).userData.motion = 'bellows';
        for (let n = 0; n < 6; n++) {
          const fold = ring(corner, 'air-spring-fold', .105, .012, [-s * .17, .21 + n * .045, -.07], PALETTE.dark, sensor);
          fold.rotation.x = Math.PI / 2;
          fold.userData.motion = 'bellowsFold';
        }
      } else {
        const coil = spring(corner, lower, upper, .072, profile.id === 'kerbside' ? 10 : 7);
        coil.userData.inboard = pushrod; coil.userData.side = s;
        coil.userData.compressionLength = damper.userData.compressionLength;
      }
      const top = cylinder(corner, 'top-mount', .11, .04, upper, PALETTE.dark, sensor);
      top.userData.fixedMount = top.position.clone();
      top.userData.motion = 'fixedMount';
      if (pushrod) top.rotation.z = Math.PI / 2;
    }
    if (/beam|torsion|solid|live|балка|торсион/.test(type)) {
      const beam = assemblyGroup(axle, 'torsion-beam-carrier', [0, .10, 0], [0, 0, 0]);
      beam.userData.motion = 'axleBeam'; beam.userData.track = track;
      const corners = axle.children.filter(node => node.name === 'wheel-corner');
      beam.userData.leftCorner = corners[0]; beam.userData.rightCorner = corners[1];
      rod(beam, 'axle-beam', [-track / 2, 0, 0], [track / 2, 0, 0], .055, PALETTE.dark);
      box(beam, 'torsion-beam-web', [track * .85, .055, .13], [0, 0, .045], PALETTE.steel);
    }
    const rack = rod(axle, 'steering-rack', [-track * .32, .04, -.17], [track * .32, .04, -.17], .028, PALETTE.steel);
    if (front) rack.userData.motion = 'rack';
  }
}

function chassis(root, profile) {
  const carbon = ['tempest', 'pinnacle', 'apex-gt'].includes(profile.id), x = DIMENSIONS[profile.id][0] * .40;
  const tub = assemblyGroup(root, profile.electric ? 'battery-skateboard' : carbon ? 'carbon-monocoque' : 'platform-frame', [0, -.07, 0], [0, -.18, 0]);
  for (const side of [-1, 1]) {
    box(tub, 'sill-rail', [.13, carbon ? .27 : .14, 2.35], [side * x, .11, 0], carbon ? PALETTE.dark : PALETTE.steel);
    for (const z of [-.72, .72]) rod(tub, 'diagonal-brace', [side * x, .08, z], [side * .23, .08, z + (z > 0 ? .30 : -.30)], .025, PALETTE.alloy);
  }
  for (const z of [-1.04, -.40, .40, 1.04]) box(tub, 'crossmember', [x * 2, .10, .09], [0, .06, z], PALETTE.steel);
  if (profile.electric) {
    box(tub, 'battery-tray', [1.16, .10, 1.80], [0, .04, 0], PALETTE.dark, 'coolant');
    for (let i = 0; i < 8; i++) box(tub, 'battery-module', [.50, .12, .39], [i % 2 ? .28 : -.28, .15, (Math.floor(i / 2) - 1.5) * .43], PALETTE.steel, 'coolant');
    rod(tub, 'battery-bus', [-.10, .23, -.84], [-.10, .23, .84], .018, PALETTE.copper, 'inverter');
  } else {
    for (const side of [-1, 1]) box(tub, 'floor-panel', [.46, .025, 1.25], [side * .33, .08, 0], carbon ? PALETTE.dark : PALETTE.alloy);
    box(tub, 'central-tunnel', [.20, .22, 1.50], [0, .12, 0], PALETTE.dark);
    if (carbon) for (let i = 0; i < 5; i++) box(tub, 'composite-rib', [1.18, .015, .016], [0, .10, (i - 2) * .24], PALETTE.steel);
    if (['kerbside', 'stratos', 'apex-gt'].includes(profile.id)) {
      for (const side of [-1, 1]) {
        rod(tub, 'roll-hoop-leg', [side * x * .8, .1, -.35], [side * x * .8, .85, -.35], .025, PALETTE.alloy);
        rod(tub, 'roll-cage-brace', [side * x * .8, .85, -.35], [-side * x * .8, .12, -.35], .018, PALETTE.steel);
      }
      rod(tub, 'roll-hoop', [-x * .8, .85, -.35], [x * .8, .85, -.35], .025, PALETTE.alloy);
    }
  }
  suspension(root, profile, true);
}

function brakeDimensions(profile, front = true, spec) {
  const fallback = BRAKE_LOAD[profile.id], mass = Number.isFinite(spec?.phys?.mass) ? spec.phys.mass : fallback[0];
  const force = Number.isFinite(spec?.phys?.brake) ? spec.phys.brake : fallback[1];
  const top = Number.isFinite(spec?.phys?.top) ? spec.phys.top * 3.6 : fallback[2];
  const radius = (.135 + mass * .019 + (force - 11.5) * .0045 + profile.engine.cylinders * .0007 + (profile.electric ? .004 : 0)) * (front ? 1 : .86);
  return { radius, pistons: (top >= 250 ? 6 : force >= 13 ? 4 : 2) - (front ? 0 : top >= 250 ? 2 : 0),
    race: top >= 250 || profile.id === 'stratos', thickness: .022 + mass * .006 + (front ? .005 : 0) };
}

/** Brake hardware only: no platform, suspension, wheel or fictional pressure instrumentation. */
function brakes(root, profile, spec) {
  for (const front of [true, false]) for (const side of [-1, 1]) {
    const hardware = brakeDimensions(profile, front, spec), r = hardware.radius;
    const corner = assemblyGroup(root, 'brake-corner', [side * .38, .18, front ? .36 : -.36], [side * .16, 0, front ? .14 : -.14]);
    corner.userData.front = front; corner.userData.side = side;
    const wheel = assemblyGroup(corner, 'wheel-rotor', [0, 0, 0], [0, 0, 0]);
    wheel.userData.motion = 'wheel';
    cylinder(wheel, 'brake-disc', r, hardware.thickness, [0, 0, 0], hardware.race ? PALETTE.steel : PALETTE.alloy, 'brakes').rotation.z = Math.PI / 2;
    cylinder(wheel, 'rotor-bell', r * .47, hardware.thickness * 1.7, [side * .012, 0, 0], PALETTE.dark, 'brakes').rotation.z = Math.PI / 2;
    cylinder(wheel, 'wheel-hub', r * .23, .092, [side * .033, 0, 0], PALETTE.alloy, 'brakes').rotation.z = Math.PI / 2;
    for (let n = 0; n < (hardware.race ? 16 : 12); n++) {
      const angle = n / (hardware.race ? 16 : 12) * Math.PI * 2;
      const slot = box(wheel, hardware.race ? 'rotor-cooling-slot' : 'rotor-vent', [.003, r * .24, .008],
        [side * (hardware.thickness / 2 + .001), Math.cos(angle) * r * .76, Math.sin(angle) * r * .76], PALETTE.dark);
      slot.rotation.x = angle + .35;
    }
    for (let n = 0; n < 5; n++) {
      const angle = n / 5 * Math.PI * 2;
      cylinder(wheel, 'hub-stud', .009, .04, [side * .075, Math.cos(angle) * r * .36, Math.sin(angle) * r * .36], PALETTE.steel).rotation.z = Math.PI / 2;
    }
    const caliper = assemblyGroup(corner, 'brake-caliper', [0, .03, r * .80], [0, 0, .12]);
    const length = r * (hardware.pistons >= 6 ? 1.05 : .84);
    for (const s of [-1, 1]) {
      casting(caliper, 'caliper-casting', [.045, length, .075], [s * .044, 0, 0], hardware.race ? PALETTE.copper : profile.electric ? PALETTE.steel : PALETTE.red, 'brakes').userData.cutawayOpacity = .18;
      const pad = casting(caliper, 'brake-pad', [.012, length * .76, .055], [s * .026, 0, -.013], PALETTE.dark, 'brakes');
      pad.userData.motion = 'brake'; pad.userData.side = -s; pad.userData.stroke = .0035;
      for (let n = 0; n < hardware.pistons / 2; n++) {
        const y = (n - (hardware.pistons / 2 - 1) / 2) * length / Math.max(2, hardware.pistons / 2);
        cylinder(caliper, 'caliper-piston-bore', .018, .048, [s * .045, y, 0], PALETTE.alloy, 'brakes').rotation.z = Math.PI / 2;
      }
    }
    for (const y of [-length * .38, length * .38]) rod(caliper, 'caliper-bridge', [-.061, y, .031], [.061, y, .031], .015, PALETTE.steel, 'brakes');
    pipe(corner, 'brake-air-duct', [[-side * .20, -.04, -.23], [-side * .13, -.02, -.12], [-side * .04, -.02, -.02]], .025, PALETTE.dark, 'brakes');
    pipe(corner, 'brake-hose', [[-side * .14, .12, .23], [-side * .16, .14, .10], [-side * .06, .06, r * .80]], .008, PALETTE.rubber);
  }
}

/** The caller owns car-art imports; this viewer only consumes the freshly supplied model. */
function vehicleDyno(root, profile, spec, modelFactory) {
  const dimensions = DIMENSIONS[profile.id], track = spec?.body?.track || dimensions[0], wb = spec?.phys?.wb || dimensions[1];
  root.userData.wheelRadius = spec?.body?.wheelR || .34;
  const rig = assemblyGroup(root, 'roller-dyno', [0, 0, 0], [0, 0, 0]);
  casting(rig, 'dyno-platform', [track + .92, .14, wb + 1.0], [0, -.26, 0], PALETTE.dark);
  for (const side of [-1, 1]) box(rig, 'dyno-service-walkway', [.26, .024, wb + .90], [side * (track / 2 + .34), -.176, 0], PALETTE.steel);
  let model;
  try { model = typeof modelFactory === 'function' ? modelFactory() : null; } catch { model = null; }
  root.userData.modelAvailable = Boolean(model?.isObject3D);
  root.userData.availabilityLabel = root.userData.modelAvailable ? '' : 'Модель автомобиля недоступна';
  if (!root.userData.modelAvailable) return;
  const parked = assemblyGroup(root, 'dyno-parked-vehicle', [0, .035, 0], [0, 0, 0]);
  parked.add(model);
  root.userData.vehicleModel = model;
  if (model.userData.shell?.isObject3D) model.userData.shell.userData.motion = 'dynoBody';
  const wheels = (model.userData.wheels || []).filter(wheel => wheel?.isObject3D);
  model.updateWorldMatrix(true, true);
  const location = new THREE.Vector3();
  for (const wheel of wheels) {
    const spin = wheel.userData.spin;
    if (spin?.isObject3D) spin.userData.motion = 'wheel';
    wheel.getWorldPosition(location); root.worldToLocal(location);
    for (const offset of [-.14, .14]) {
      const roller = assemblyGroup(rig, 'dyno-roller', [location.x, -.075, location.z + offset], [0, 0, 0]);
      roller.userData.motion = 'dynoRoller';
      cylinder(roller, 'knurled-roller-drum', .135, .44, [0, 0, 0], PALETTE.steel).rotation.z = Math.PI / 2;
      for (let n = 0; n < 12; n++) {
        const angle = n / 12 * Math.PI * 2;
        box(roller, 'roller-grip-flute', [.43, .008, .012], [0, Math.cos(angle) * .136, Math.sin(angle) * .136], PALETTE.dark).rotation.x = angle;
      }
      for (const end of [-1, 1]) cylinder(rig, 'roller-bearing', .065, .055, [location.x + end * .25, -.075, location.z + offset], PALETTE.alloy).rotation.z = Math.PI / 2;
    }
    for (const offset of [-.46, .46]) {
      const chock = box(rig, 'dyno-wheel-chock', [.26, .10, .12], [location.x, -.11, location.z + offset], PALETTE.dark);
      chock.rotation.x = Math.sign(offset) * -.35;
    }
    const side = Math.sign(location.x) || 1, end = Math.sign(location.z) || 1;
    const start = [location.x - side * .16, .15, location.z - end * .22], finish = [location.x + side * .28, -.16, location.z + end * .45];
    const strap = rod(rig, 'dyno-restraint-strap', start, finish, .018, 0xa18853);
    strap.scale.x = 1.6;
    ring(rig, 'restraint-floor-anchor', .045, .012, finish, PALETTE.alloy).rotation.x = Math.PI / 2;
  }
}

/** Detached procedural subsystem. No DOM, textures or renderer are needed to build it. */
export function buildAssembly(specOrId, section = 'engine', { modelFactory } = {}) {
  const profile = engineeringProfile(specOrId), root = new THREE.Group();
  section = SECTIONS.includes(section) ? section : 'engine';
  root.name = `${profile.id}-${section}-assembly`;
  root.userData.profile = profile;
  root.userData.descriptor = { carId: profile.id, section, architecture: profile.engine.architecture,
    cylinders: profile.engine.cylinders, motors: profile.engine.motors, turbo: profile.engine.turbo,
    gears: profile.transmission.gears, gearbox: profile.transmission.type,
    suspension: { ...profile.suspension } };
  if (section === 'engine') profile.electric ? electric(root, profile) : combustion(root, profile);
  else if (section === 'gearing') gearing(root, profile);
  else if (section === 'suspension') suspension(root, profile);
  else if (section === 'brakes') brakes(root, profile, typeof specOrId === 'object' ? specOrId : undefined);
  else if (section === 'vehicle') vehicleDyno(root, profile, typeof specOrId === 'object' ? specOrId : undefined, modelFactory);
  else chassis(root, profile);
  indexAssembly(root);
  applyAssemblyComponents(root);
  setAssemblyExplosion(root, 0);
  return root;
}

function indexAssembly(root) {
  root.userData.hotspots = [];
  root.userData.moving = [];
  root.userData.explodable = [];
  root.traverse(node => {
    if (node.userData.sensor) root.userData.hotspots.push(node);
    if (node.userData.motion) root.userData.moving.push(node);
    if (node.userData.explosion?.isVector3) root.userData.explodable.push(node);
  });
  prepareAssemblyMotion(root);
}

/** The visible hardware follows installed tiers. Identical thermal ticks do no geometry work. */
export function applyAssemblyComponents(assembly, components = {}) {
  const profile = assembly.userData.profile, section = assembly.userData.descriptor.section;
  const tiers = Object.fromEntries(COMPONENT_KEYS.map(key => [key,
    profile.electric && ['induction', 'clutch'].includes(key) ? 0 : clamp(Math.floor(Number(components?.[key]) || 0), 0, 2)]));
  const signature = COMPONENT_KEYS.map(key => tiers[key]).join(':');
  if (assembly.userData.componentSignature === signature) return false;
  if (section === 'vehicle') { assembly.userData.componentSignature = signature; assembly.userData.installedComponents = tiers; return false; }
  for (const group of assembly.userData.componentGroups || []) disposeAssembly(group);
  const groups = [];
  const module = (parent, category, at = [0, 0, 0]) => {
    const group = assemblyGroup(parent, `${category}-tier-${tiers[category]}`, at, [0, 0, 0]);
    group.userData.componentCategory = category;
    group.userData.componentTier = tiers[category];
    groups.push(group);
    return group;
  };
  const originals = [];
  assembly.traverse(node => {
    if (!node.isMesh) return;
    originals.push(node);
    node.userData.factoryColor ||= node.userData.baseColor.clone();
    node.userData.factoryScale ||= node.scale.clone();
    node.userData.factoryRoughness ??= node.material.roughness;
    node.scale.copy(node.userData.factoryScale);
    node.userData.baseColor.copy(node.userData.factoryColor);
    node.material.color.copy(node.userData.factoryColor);
    node.material.roughness = node.userData.factoryRoughness;
  });
  if (section === 'engine') {
    // This detached stand includes the installed cooling circuit, including the factory core.
    if (!assembly.userData.coolerAnchor) {
      const bounds = new THREE.Box3().setFromObject(assembly);
      assembly.userData.coolerAnchor = new THREE.Vector3(bounds.max.x + .23, .27, -.18);
    }
    const cooling = tiers.cooling, anchor = assembly.userData.coolerAnchor;
    const circuit = module(assembly, 'cooling', anchor.toArray());
    const width = .22 + cooling * .045, height = .34 + cooling * .065;
    casting(circuit, 'heat-exchanger-core', [width, height, .09 + cooling * .018], [0, 0, 0], PALETTE.dark, 'coolant').userData.cutawayOpacity = .12;
    for (let i = 0; i < 8 + cooling * 3; i++) box(circuit, 'radiator-fin', [width - .035, .008, .018],
      [0, -height / 2 + .025 + i * (height - .05) / (7 + cooling * 3), .058 + cooling * .009], PALETTE.steel, 'coolant').userData.cutawayOpacity = .18;
    for (const s of [-1, 1]) casting(circuit, 'radiator-end-tank', [.035, height + .025, .12], [s * width / 2, 0, 0], PALETTE.alloy, 'coolant');
    for (const s of [-1, 1]) pipe(circuit, 'coolant-circuit-hose', [[-width / 2, s * height * .32, -.01],
      [-width / 2 - .15, s * .10, -.07], [-anchor.x + .29, s * .10 + .04, -.12]], .017 + cooling * .004, PALETTE.rubber, 'coolant');
    {
      const fan = ring(circuit, 'radiator-fan-shroud', width * .36, .017, [0, 0, -.080], PALETTE.dark, 'coolant');
      const rotor = assemblyGroup(circuit, 'cooling-fan-rotor', [0, 0, -.08], [0, 0, 0]);
      rotor.userData.motion = 'fan';
      for (let n = 0; n < 5; n++) {
        const a = n / 5 * Math.PI * 2;
        box(rotor, 'radiator-fan-blade', [.055 + cooling * .01, .018, .012], [Math.cos(a) * .045, Math.sin(a) * .045, 0], PALETTE.steel).rotation.z = a + .5;
      }
      fan.userData.coolingTier = cooling;
    }
    if (cooling === 2) cylinder(circuit, 'coolant-expansion-reservoir', .045, .14, [width / 2 + .09, .10, 0], PALETTE.alloy, 'coolant');
    if (tiers.induction > 0 && !profile.electric) {
      const intake = assembly.getObjectByName('intake-plenum'), plenum = assembly.getObjectByName('plenum');
      plenum.scale.x *= 1 + tiers.induction * .08; plenum.scale.z *= 1 + tiers.induction * .08;
      const z = plenum.geometry.parameters.height / 2 + .11;
      const upgrade = module(intake, 'induction', [0, 0, z]);
      const filter = cylinder(upgrade, 'high-flow-intake-filter', .105 + tiers.induction * .012, .17, [0, 0, 0], PALETTE.dark, undefined, .073);
      filter.rotation.x = Math.PI / 2;
      for (const offset of [-.075, -.025, .025, .075]) ring(upgrade, 'filter-pleat-band', .090 + offset * .13, .008, [0, 0, offset], PALETTE.steel);
      if (tiers.induction === 2) casting(upgrade, 'intake-resonance-chamber', [.18, .11, .20], [.17, -.04, -.08], PALETTE.dark, 'coolant');
      for (const node of originals.filter(node => node.name === 'compressor-volute')) node.scale.multiplyScalar(1 + tiers.induction * .08);
    }
    if (tiers.internals > 0) {
      if (profile.electric) {
        const inverters = [];
        assembly.traverse(node => { if (node.name === 'inverter') inverters.push(node); });
        for (const inverter of inverters) {
          const upgrade = module(inverter, 'internals');
          for (let n = 0; n < tiers.internals * 2; n++) cylinder(upgrade, 'inverter-power-capacitor', .027, .095,
            [(n - (tiers.internals * 2 - 1) / 2) * .10, .10, .28], PALETTE.alloy, 'inverter');
          if (tiers.internals === 2) box(upgrade, 'high-current-busbar', [.40, .018, .035], [0, .17, .28], PALETTE.copper, 'inverter');
        }
      } else for (const piston of originals.filter(node => node.name === 'piston')) {
        const upgrade = module(piston.parent, 'internals');
        ring(upgrade, 'forged-piston-crown', .064, .006, [0, .063, 0], PALETTE.steel, 'oil').rotation.x = Math.PI / 2;
        if (tiers.internals === 2) for (const x of [-.034, .034]) for (const z of [-.026, .026])
          cylinder(upgrade, 'piston-valve-pocket', .016, .003, [x, .064, z], PALETTE.dark, 'oil');
        piston.material.roughness = .28;
      }
    }
  }
  if (section === 'gearing') {
    if (tiers.transmission > 0) for (const gear of originals.filter(node => node.userData.gear)) {
      const upgrade = module(gear, 'transmission');
      ring(upgrade, 'reinforced-synchronizer', .108, .013, [0, 0, .078], PALETTE.steel, 'gearbox');
      if (tiers.transmission === 2) for (let n = 0; n < 6; n++) {
        const a = n / 6 * Math.PI * 2;
        box(upgrade, 'dog-engagement-lug', [.033, .026, .035], [Math.cos(a) * .115, Math.sin(a) * .115, .084], PALETTE.alloy, 'gearbox').rotation.z = a;
      }
    }
    const clutch = assembly.getObjectByName('clutch-pack');
    if (clutch && tiers.clutch > 0) {
      const upgrade = module(clutch, 'clutch');
      for (let n = 0; n < tiers.clutch * 2; n++) {
        cylinder(upgrade, 'performance-friction-disc', .268, .016, [0, 0, .19 + n * .024], n % 2 ? PALETTE.dark : PALETTE.steel, 'clutch').rotation.x = Math.PI / 2;
      }
      ring(upgrade, 'clutch-pressure-ring', .22, .025, [0, 0, .20 + tiers.clutch * .048], PALETTE.alloy, 'clutch');
    }
  }
  if (section === 'suspension' || section === 'chassis' || section === 'brakes') {
    const corners = [];
    assembly.traverse(node => { if (node.name === 'wheel-corner' || node.name === 'brake-corner') corners.push(node); });
    for (const corner of corners) {
      const sensor = corner.parent.name === 'front-suspension' ? 'damperF' : 'damperR';
      const s = Math.sign(corner.userData.rest.x);
      if (section !== 'brakes' && tiers.dampers > 0) {
        const upgrade = module(corner, 'dampers');
        ring(upgrade, 'damper-adjustment-collar', .062, .014, [-s * .19, .29, -.07], PALETTE.copper, sensor).rotation.x = Math.PI / 2;
        if (tiers.dampers === 2) {
          cylinder(upgrade, 'remote-damper-reservoir', .042, .17, [-s * .31, .35, .11], PALETTE.alloy, sensor);
          cylinder(upgrade, 'reservoir-adjuster', .026, .025, [-s * .31, .448, .11], PALETTE.dark, sensor);
          pipe(upgrade, 'reservoir-hose', [[-s * .31, .26, .11], [-s * .23, .17, .10], [-s * .16, .16, -.07]], .010, PALETTE.rubber, sensor);
        }
      }
      if (tiers.brakeCooling > 0) {
        const upgrade = module(corner, 'brakeCooling');
        pipe(upgrade, 'brake-cooling-duct', [[-s * .28, .12, -.38], [-s * .18, .04, -.35], [-s * .065, .04, -.19]],
          tiers.brakeCooling === 2 ? .043 : .030, PALETTE.dark, 'brakes');
        if (tiers.brakeCooling === 2) casting(upgrade, 'brake-air-scoop', [.15, .10, .09], [-s * .28, .12, -.42], PALETTE.dark, 'brakes');
      }
    }
  }
  assembly.userData.componentGroups = groups;
  assembly.userData.componentSignature = signature;
  assembly.userData.installedComponents = tiers;
  assembly.userData.componentRevision = (assembly.userData.componentRevision || 0) + 1;
  indexAssembly(assembly);
  setAssemblyExplosion(assembly, assembly.userData.explosion || 0);
  return true;
}

/** Separation is independent of the working cutaway; either view can reveal the internals. */
export function setAssemblyExplosion(assembly, amount = 0) {
  amount = clamp(Number.isFinite(amount) ? amount : 0, 0, 1);
  for (const node of assembly.userData.explodable) {
    node.position.copy(node.userData.rest).addScaledVector(node.userData.explosion, amount);
    if (Number.isFinite(node.userData.revealAt)) node.visible = !!assembly.userData.working || amount > node.userData.revealAt;
  }
  assembly.userData.explosion = amount;
}

function studioEnvironment(renderer) {
  const room = new THREE.Scene();
  room.background = new THREE.Color(0x616973);
  // Large softbox reflections give cast/brushed metals volume without external HDR assets.
  for (const [position, scale, intensity] of [
    [[-3, 3, 1], [1.4, 4, 3], 2.0], [[3, 4, -2], [2, 3, 4], 2.5],
    [[0, 5, 0], [5, .1, 3], 2.4], [[0, .5, 5], [4, 2, .1], 1.3],
  ]) {
    const panel = new THREE.Mesh(new THREE.BoxGeometry(...scale), new THREE.MeshBasicMaterial({ color: new THREE.Color(intensity, intensity, intensity) }));
    panel.position.fromArray(position);
    room.add(panel);
  }
  const generator = new THREE.PMREMGenerator(renderer);
  // r160 captures 256px cube faces: .035rad needs 18 of its maximum 20 blur samples.
  const target = generator.fromScene(room, .035, .1, 20);
  generator.dispose();
  room.traverse(node => { node.geometry?.dispose(); node.material?.dispose(); });
  return target;
}

/** Sensor colors follow the shared car-specific warm/hot thresholds. Missing sensors stay neutral. */
export function updateAssemblyHeat(assembly, telemetry = {}, enabled = false) {
  telemetry ||= {};
  const thermal = assembly.userData.profile.thermal;
  for (const mesh of assembly.userData.hotspots) {
    const sensor = mesh.userData.sensor, value = telemetry[sensor];
    const warm = thermal.warm[sensor], hot = thermal.hot[sensor];
    const amount = enabled && Number.isFinite(value) && Number.isFinite(warm) && Number.isFinite(hot)
      ? clamp((value - warm) / Math.max(1, hot - warm), 0, 1) : 0;
    mesh.material.color.copy(mesh.userData.baseColor);
    mesh.material.emissive.setHex(0x000000);
    if (amount > 0) {
      const heat = new THREE.Color().setRGB(1, .40 * (1 - amount) + .08, .025);
      mesh.material.color.lerp(heat, amount * .87);
      mesh.material.emissive.copy(heat).multiplyScalar(amount * .17);
    }
    mesh.userData.heat = amount;
  }
}

export function disposeAssembly(assembly) {
  if (!assembly || assembly.userData.disposed) return;
  const geometries = new Set(), materials = new Set(), textures = new Set();
  assembly.traverse(node => {
    if (node.geometry) geometries.add(node.geometry);
    if (node.material) for (const m of Array.isArray(node.material) ? node.material : [node.material]) if (!m.userData?.apexShared) materials.add(m);
    if (node.customDepthMaterial?.userData?.apexPreparedDepth) materials.add(node.customDepthMaterial);
    if (node.isInstancedMesh) node.dispose();
  });
  for (const m of materials) for (const value of Object.values(m)) if (value?.isTexture && !value.userData?.apexShared) textures.add(value);
  for (const geometry of geometries) geometry.dispose();
  for (const texture of textures) texture.dispose();
  for (const m of materials) m.dispose();
  assembly.userData.disposed = true;
  assembly.removeFromParent();
}

/** On-demand renderer; only explicit running loads and a finite explosion transition animate. */
export class AssemblyViewer {
  constructor({ container, spec, section = 'engine', setup, modelFactory }) {
    this.container = container;
    this.spec = spec;
    this.modelFactory = modelFactory;
    this.state = { section, setup, telemetry: {}, exploded: false, heat: false, running: false, working: false };
    this.disposed = false;
    this.visible = true;
    this.explosion = 0;
    this.clock = 0;
    this.frame = null;
    this.previousTime = null;
    this.listeners = [];
    this.motionPreference = globalThis.matchMedia?.('(prefers-reduced-motion: reduce)');
    this.reducedMotion = this.motionPreference?.matches || false;
    this.scene = new THREE.Scene();
    this.scene.background = new THREE.Color(0x181d22);
    this.camera = new THREE.PerspectiveCamera(36, 1, .05, 40);
    this.renderer = new THREE.WebGLRenderer({ antialias: true, alpha: false, powerPreference: 'low-power' });
    this.renderer.setPixelRatio(Math.min(globalThis.devicePixelRatio || 1, container.clientWidth < 600 ? 1.5 : 2));
    this.renderer.outputColorSpace = THREE.SRGBColorSpace;
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;
    this.renderer.toneMappingExposure = 1.05;
    this.renderer.shadowMap.enabled = true;
    this.renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    this.environmentTarget = studioEnvironment(this.renderer);
    this.scene.environment = this.environmentTarget.texture;
    const canvas = this.renderer.domElement;
    canvas.style.cssText = 'display:block;width:100%;height:100%;touch-action:none;cursor:grab';
    canvas.setAttribute('role', 'img');
    canvas.setAttribute('aria-label', 'Трёхмерная модель узла. Перетащите для вращения, колесо для масштаба.');
    container.appendChild(canvas);
    this.scene.add(new THREE.HemisphereLight(0xeaf1f7, 0x282c31, 1.25));
    const key = new THREE.DirectionalLight(0xfff3e4, 2.5);
    key.position.set(3, 5, 2);
    key.castShadow = true;
    key.shadow.mapSize.set(1024, 1024);
    Object.assign(key.shadow.camera, { left: -3.5, right: 3.5, top: 3.5, bottom: -3.5, near: .2, far: 14 });
    key.shadow.normalBias = .025;
    key.shadow.bias = -.0002;
    key.shadow.radius = 4;
    this.scene.add(key);
    const rim = new THREE.DirectionalLight(0xc6d8e4, 1.5);
    rim.position.set(-3, 2, -3);
    this.scene.add(rim);
    this.ground = new THREE.Mesh(new THREE.PlaneGeometry(100, 100), material(0x191f24, .08, .92));
    this.ground.rotation.x = -Math.PI / 2;
    this.ground.receiveShadow = true;
    this.scene.add(this.ground);
    this._build(section);
    this._bind(canvas, 'pointerdown', event => {
      if (event.button !== 0) return;
      this.drag = { id: event.pointerId, x: event.clientX, y: event.clientY };
      canvas.setPointerCapture?.(event.pointerId);
      canvas.style.cursor = 'grabbing';
    });
    this._bind(canvas, 'pointermove', event => {
      if (!this.drag || event.pointerId !== this.drag.id) return;
      this.yaw -= (event.clientX - this.drag.x) * .009;
      this.pitch = clamp(this.pitch + (event.clientY - this.drag.y) * .007, .12, 1.35);
      this.drag.x = event.clientX;
      this.drag.y = event.clientY;
      this._camera();
      this.invalidate();
    });
    const release = event => {
      if (this.drag?.id !== event.pointerId) return;
      canvas.releasePointerCapture?.(event.pointerId);
      this.drag = null;
      canvas.style.cursor = 'grab';
    };
    this._bind(canvas, 'pointerup', release);
    this._bind(canvas, 'pointercancel', release);
    this._bind(canvas, 'wheel', event => {
      event.preventDefault();
      this.distance = clamp(this.distance * Math.exp(clamp(event.deltaY, -200, 200) * .0015), this.fitDistance * .55, this.fitDistance * 2.2);
      this._camera();
      this.invalidate();
    }, { passive: false });
    this._bind(document, 'visibilitychange', () => this._visibility());
    if (this.motionPreference?.addEventListener) this._bind(this.motionPreference, 'change', () => {
      this.reducedMotion = this.motionPreference.matches;
      this.invalidate();
    });
    if (globalThis.ResizeObserver) {
      this.resizeObserver = new ResizeObserver(() => this.queueResize());
      this.resizeObserver.observe(container);
    }
    if (globalThis.IntersectionObserver) {
      this.intersectionObserver = new IntersectionObserver(entries => {
        this.visible = entries[0]?.isIntersecting !== false;
        this._visibility();
      });
      this.intersectionObserver.observe(container);
    }
    this.resize();
  }

  _bind(target, event, fn, options) {
    target.addEventListener(event, fn, options);
    this.listeners.push(() => target.removeEventListener(event, fn, options));
  }

  _build(section) {
    if (this.assembly) disposeAssembly(this.assembly);
    this.assembly = buildAssembly(this.spec, section, { modelFactory: this.modelFactory });
    applyAssemblyComponents(this.assembly, this.state.setup?.components);
    this.scene.add(this.assembly);
    const bounds = new THREE.Box3().setFromObject(this.assembly), size = bounds.getSize(new THREE.Vector3());
    this.target = bounds.getCenter(new THREE.Vector3());
    this.radius = size.length() / 2;
    this.viewBounds = bounds;
    this.ground.position.y = bounds.min.y - .08;
    this.explosion = this.state.exploded ? 1 : 0;
    this.availabilityMessage?.remove();
    this.availabilityMessage = null;
    if (section === 'vehicle' && !this.assembly.userData.modelAvailable && this.container?.appendChild) {
      const owner = this.container.ownerDocument || globalThis.document;
      if (owner?.createElement) {
        this.availabilityMessage = owner.createElement('div');
        this.availabilityMessage.textContent = this.assembly.userData.availabilityLabel;
        this.availabilityMessage.style.cssText = 'position:absolute;inset:0;display:grid;place-items:center;color:#c5ced5;background:#181d22b8;font:14px sans-serif;pointer-events:none';
        this.container.appendChild(this.availabilityMessage);
      }
    }
    this.resetView();
    updateAssemblyHeat(this.assembly, this.state.telemetry, this.state.heat);
  }

  _camera() {
    this.camera.position.set(this.target.x + Math.sin(this.yaw) * Math.cos(this.pitch) * this.distance,
      this.target.y + Math.sin(this.pitch) * this.distance,
      this.target.z + Math.cos(this.yaw) * Math.cos(this.pitch) * this.distance);
    this.camera.lookAt(this.target);
  }

  resetView() {
    if (this.disposed) return;
    this.yaw = .76;
    this.pitch = .47;
    const tangent = Math.tan(this.camera.fov * Math.PI / 360), aspect = this.camera.aspect;
    let fit = this.radius / Math.sin(this.camera.fov * Math.PI / 360) / Math.min(1, aspect);
    if (this.viewBounds) {
      fit = 0;
      const sinY = Math.sin(this.yaw), cosY = Math.cos(this.yaw), sinP = Math.sin(this.pitch), cosP = Math.cos(this.pitch);
      for (const x of [this.viewBounds.min.x, this.viewBounds.max.x]) for (const y of [this.viewBounds.min.y, this.viewBounds.max.y]) for (const z of [this.viewBounds.min.z, this.viewBounds.max.z]) {
        const dx = x - this.target.x, dy = y - this.target.y, dz = z - this.target.z;
        const depth = dx * sinY * cosP + dy * sinP + dz * cosY * cosP;
        const horizontal = Math.abs(dx * cosY - dz * sinY), vertical = Math.abs(-dx * sinY * sinP + dy * cosP - dz * cosY * sinP);
        fit = Math.max(fit, depth + horizontal / (tangent * aspect), depth + vertical / tangent);
      }
    }
    this.fitDistance = Math.max(1.7, fit * 1.10);
    this.distance = this.fitDistance;
    this._camera();
    this.invalidate();
  }

  queueResize() {
    if (this.disposed || this.resizeFrame != null) return;
    // ResizeObserver runs during layout. Canvas backing-store writes belong in the next frame.
    this.resizeFrame = requestAnimationFrame(() => {
      this.resizeFrame = null;
      if (!this.disposed) this.resize();
    });
  }

  cancelResize() {
    if (this.resizeFrame != null) cancelAnimationFrame(this.resizeFrame);
    this.resizeFrame = null;
  }

  resize() {
    if (this.disposed) return;
    const width = this.container.clientWidth, height = this.container.clientHeight;
    this.hasSize = width > 0 && height > 0;
    if (!this.hasSize) { this._visibility(); return; }
    if (width === this.resizeWidth && height === this.resizeHeight) { this._visibility(); return; }
    this.resizeWidth = width;
    this.resizeHeight = height;
    this.renderer.setSize(width, height, false);
    this.camera.aspect = width / height;
    this.camera.updateProjectionMatrix();
    this.resetView();
    this._visibility();
  }

  _active() {
    return !this.disposed && this.visible && this.hasSize && !document.hidden && this.container.isConnected !== false;
  }

  _visibility() {
    if (!this._active()) {
      if (this.frame !== null) cancelAnimationFrame(this.frame);
      this.frame = null;
      this.previousTime = null;
    } else this.invalidate();
  }

  setState(next = {}) {
    if (this.disposed) return;
    const previous = this.state.section;
    const oldFactory = this.modelFactory, oldRevision = this.state.modelRevision;
    if (Object.hasOwn(next, 'modelFactory')) this.modelFactory = next.modelFactory;
    this.state = { ...this.state, ...next };
    if (previous !== this.state.section || this.state.section === 'vehicle' && (oldFactory !== this.modelFactory || oldRevision !== this.state.modelRevision)) this._build(this.state.section);
    else applyAssemblyComponents(this.assembly, this.state.setup?.components);
    updateAssemblyHeat(this.assembly, this.state.telemetry, this.state.heat);
    this.invalidate();
  }

  invalidate() {
    if (!this._active() || this.frame !== null) return;
    this.frame = requestAnimationFrame(time => this._render(time));
  }

  _render(time) {
    this.frame = null;
    if (!this._active()) { this.previousTime = null; return; }
    const dt = this.previousTime === null ? 1 / 60 : clamp((time - this.previousTime) / 1000, 0, .05);
    this.previousTime = time;
    const target = this.state.exploded ? 1 : 0;
    this.explosion = this.reducedMotion ? target : this.explosion + clamp(target - this.explosion, -dt * 2.8, dt * 2.8);
    if (Math.abs(this.explosion - target) < .002) this.explosion = target;
    const ease = this.explosion * this.explosion * (3 - 2 * this.explosion);
    setAssemblyExplosion(this.assembly, ease);
    updateAssemblyMotion(this.assembly, this.state.telemetry, dt, { running: this.state.running,
      reducedMotion: this.reducedMotion, working: this.state.working });
    this.clock = this.assembly.userData.motionState.phase;
    this.renderer.render(this.scene, this.camera);
    if ((this.state.running && !this.reducedMotion) || this.explosion !== target) this.invalidate();
    else this.previousTime = null;
  }

  dispose() {
    if (this.disposed) return;
    this.disposed = true;
    this.cancelResize();
    if (this.frame !== null) cancelAnimationFrame(this.frame);
    this.frame = null;
    this.resizeObserver?.disconnect();
    this.intersectionObserver?.disconnect();
    for (const remove of this.listeners) remove();
    this.listeners.length = 0;
    disposeAssembly(this.assembly);
    this.ground.geometry.dispose();
    this.ground.material.dispose();
    this.environmentTarget.dispose();
    this.scene.traverse(node => { if (node.shadow?.map) node.shadow.map.dispose(); });
    this.renderer.dispose();
    this.renderer.forceContextLoss();
    this.renderer.domElement.remove();
    this.availabilityMessage?.remove();
    this.scene.clear();
  }
}
