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
  return { parts, extents, one: name => parts(name,1)[0] };
}

function mountedOn(n, anchor) {
  for (let p = n.parent; p; p = p.parent) if (p === anchor) return true;
  return false;
}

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
