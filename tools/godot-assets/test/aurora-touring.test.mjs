// Check the delivered Aurora rather than fixtures made from primitives.
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { Box3, Matrix4, Quaternion, Vector3 } from '../../../games/apex-grand-prix/vendor/three.module.js';

const assets = new URL('../../../games/apex-grand-prix-godot/assets/', import.meta.url);
const tags = ['fl','fr','rl','rr'];

function model(file) {
  const bytes = readFileSync(new URL(file, assets));
  const gltf = JSON.parse(bytes.subarray(20, 20 + bytes.readUInt32LE(12)));
  const nodes = gltf.nodes;
  function visit(index, parent) {
    const n = nodes[index];
    n.parent = parent;
    n.world = n.matrix ? new Matrix4().fromArray(n.matrix) : new Matrix4().compose(
      new Vector3(...(n.translation || [0,0,0])),
      new Quaternion(...(n.rotation || [0,0,0,1])),
      new Vector3(...(n.scale || [1,1,1])));
    if (parent) n.world.premultiply(parent.world);
    for (const child of n.children || []) visit(child, n);
  }
  for (const root of gltf.scenes[gltf.scene || 0].nodes) visit(root, null);
  function parts(name, count) {
    const found = nodes.filter(n => n.name?.split('.')[0] === name);
    assert.equal(found.length, count, file + ' / ' + name);
    return found;
  }
  function extents(n) {
    const box = new Box3();
    for (const primitive of gltf.meshes[n.mesh].primitives) {
      const positions = gltf.accessors[primitive.attributes.POSITION];
      box.union(new Box3(new Vector3(...positions.min), new Vector3(...positions.max)).applyMatrix4(n.world));
    }
    return box;
  }
  // Iterate the actual indexed triangles so the hub, which is intentionally
  // recessed, does not get confused with the swept area over the pistons.
  function triangles(n, inspect) {
    const binary = 28 + bytes.readUInt32LE(12);
    function accessor(id, type, packed) {
      const a = gltf.accessors[id], view = gltf.bufferViews[a.bufferView];
      assert.equal(a.componentType, type);
      return {offset:binary + (view.byteOffset || 0) + (a.byteOffset || 0),
        stride:view.byteStride || packed, count:a.count};
    }
    for (const primitive of gltf.meshes[n.mesh].primitives) {
      const pos = accessor(primitive.attributes.POSITION,5126,12);
      const idx = accessor(primitive.indices,5123,2);
      function point(i) {
        const offset = pos.offset + pos.stride * bytes.readUInt16LE(idx.offset + idx.stride * i);
        return new Vector3(bytes.readFloatLE(offset), bytes.readFloatLE(offset+4),
          bytes.readFloatLE(offset+8)).applyMatrix4(n.world);
      }
      for (let i=0; i<idx.count; i+=3) inspect([point(i),point(i+1),point(i+2)]);
    }
  }
  return { parts, extents, triangles, one: name => parts(name,1)[0] };
}

function mountedOn(n, anchor) {
  for (let p = n.parent; p; p = p.parent) if (p === anchor) return true;
  return false;
}

test('S1 / 01 / the forks clear the stationary brake for a full turn', () => {
  const { one, parts, extents, triangles } = model('cars/aurora.glb');
  for (const tag of tags) {
    const spin = one('wheel_spin_'+tag);
    const hub = new Vector3().setFromMatrixPosition(spin.world);
    const side = Math.sign(hub.x);
    const caliper = new Box3();
    for (const fixed of [one('Four piston fixed caliper '+tag), ...parts('Caliper bridge '+tag,2),
      ...parts('Opposed piston casing '+tag,4)]) {
      assert.ok(!mountedOn(fixed,spin));
      caliper.union(extents(fixed));
    }
    const nearest = caliper.clampPoint(hub,new Vector3()).sub(hub);
    const minRadius = Math.hypot(nearest.y, nearest.z);
    const outer = side * (side > 0 ? caliper.max.x : caliper.min.x);
    let margin = Infinity;
    for (const spoke of parts('Forged split spoke '+tag,20)) {
      assert.ok(mountedOn(spoke,spin));
      triangles(spoke, face => {
        // Rotation preserves both radius and axle position. The whole face
        // is either inside the inner radius or must clear the outer plane.
        if (face.every(v => Math.hypot(v.y-hub.y,v.z-hub.z) < minRadius)) return;
        for (const v of face) margin = Math.min(margin, side*v.x - outer);
      });
    }
    assert.ok(Number.isFinite(margin) && margin >= .0019, tag+' axial margin '+margin);
  }
});

test('S1 / 01 / both light banks, harness hardware and separate instrument pivots', () => {
  const { one, parts } = model('cars/aurora.glb');
  parts('Pressed optical flutes',6);
  parts('Projector optical lens',6);
  parts('Stop filament',4);
  parts('Harness adjuster',4);
  parts('Webbing roller',8);
  assert.equal(new Set(parts('Drilled pedal pad',3).map(p=>p.parent)).size,3);
  assert.equal(one('S1 shift boot').extras.native_cockpit_role,'shift_boot');
  for (const [label,role] of [['OIL','oil'],['H2O','water'],['BRK','brake']]) {
    assert.equal(one('S1 '+label+' pointer').extras.native_cockpit_role,role+'_needle');
  }
});

test('S1 thermometers are fixed, selectors and scales share their own carrier', () => {
  const { one, parts } = model('cars/aurora.glb');
  const plate = one('S1 race console');
  for (const [sensor,rotor] of [['oil','fan'],['water','distribution'],['brake','temperature']]) {
    const gauge = one('S1 fixed '+sensor+' gauge');
    const dial = one('S1 selector '+rotor);
    const spindle = one('S1 selector rotor '+rotor);
    assert.equal(gauge.extras.native_cockpit_role, sensor+'_gauge');
    assert.equal(dial.extras.native_cockpit_role, rotor+'_dial');
    assert.equal(spindle.extras.native_cockpit_role, rotor+'_spindle');
    assert.ok(!mountedOn(gauge,plate) && !mountedOn(dial,gauge));
    assert.ok(mountedOn(dial,plate) && mountedOn(spindle,dial));
    assert.ok(gauge.world.elements[13]-dial.world.elements[13] > .12);
    assert.equal(parts('Selector white pointer',3).filter(n => mountedOn(n,spindle)).length,1);
    assert.equal(parts('Selector scale',27).filter(n => mountedOn(n,dial) && !mountedOn(n,spindle)).length,9);
  }
  parts('Fluted dial edge',0);
  parts('Adjuster enamel inlay',0);
});

test('S1 detail follows the manufactured links and both ends of each rear shaft', () => {
  const { one, parts } = model('cars/aurora.glb');
  assert.equal(one('Aurora_S1').extras.design_version, 'S1 Touring 01');
  for (const tag of tags) {
    const testMotion = (part, role, count = 1) => {
      for (const n of parts(part+' '+tag, count)) {
        assert.equal(n.parent.extras.native_motion, role, n.name);
        assert.equal(n.parent.extras.wheel_tag, tag, n.name);
      }
    };
    testMotion('Bearing seal','wheel_carrier');
    testMotion('Threaded shock sleeve','damper_body');
    testMotion('Coilover lock ring','damper_body',2);
    testMotion('Progressive bump stop','damper_rod');
    testMotion('Bonded rubber bushing','suspension_link',2);
    if (tag.startsWith('f')) {
      testMotion('Rack steering gaiter','suspension_link');
      testMotion('Drop link mounting ear','damper_body');
    } else {
      testMotion('Axle spring saddle','spring_seat_lower',2);
      testMotion('Rear spring upper cup','spring_seat_upper');
      const boots = parts('Halfshaft bellows '+tag,2);
      assert.deepEqual(boots.map(n=>n.parent.extras.native_motion).sort(),
        ['plunge_shaft_inner','plunge_shaft_outer']);
    }
  }
});

for (const section of ['suspension','brakes','chassis']) {
  for (const tier of [0,1,2]) {
    const id = section + (tier ? '-tier' + tier : '');
    test('S1 / ' + id + ' / pivots, pad travel and hardware', () => {
      const {parts,one,extents} = model('assemblies/aurora/'+id+'.glb');
      for (const tag of tags) {
        const wheel = one('wheel_'+tag), spin = one('wheel_spin_'+tag);
        const disc = one('Vented brake disc '+tag);
        assert.ok(mountedOn(disc,spin));
        assert.equal(one('Rotor mounting bell '+tag).parent,disc.parent);
        for (const piston of parts('Opposed piston casing '+tag,4)) {
          assert.ok(mountedOn(piston,wheel) && !mountedOn(piston,spin),piston.name);
        }
        const rotor = extents(disc);
        const sides = new Set();
        for (const i of [0,1]) {
          const pad = one('S1-'+tag+'-pad-'+i);
          const { native_motion:role, side, stroke } = pad.extras;
          assert.equal(pad.parent,wheel);
          assert.equal(role,'brake_pad');
          sides.add(side);
          const face = extents(pad);
          const gap = side > 0 ? rotor.min.x-face.max.x : face.min.x-rotor.max.x;
          assert.ok(gap > 0 && Math.abs(gap-stroke) < .00005, pad.name+' clearance '+gap);
        }
        assert.deepEqual(sides,new Set([-1,1]));
        if (section !== 'brakes') {
          one('S1-'+tag+'-side-rail');
          one('S1-'+tag+'-brace-foot');
          parts('Compression adjuster '+tag,tier ? 1 : 0);
          parts('External rebound dial '+tag,tier === 2 ? 1 : 0);
        }
      }
    });
  }
}
