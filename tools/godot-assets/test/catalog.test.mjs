import assert from 'node:assert/strict';
import test from 'node:test';
import fs from 'node:fs/promises';
import { parseGlb } from '../pipeline.mjs';

const assets = new URL('../../../games/apex-grand-prix-godot/assets/', import.meta.url);
test('all ten native cars have detailed player and material-batched AI race models', async () => {
  const manifest = JSON.parse(await fs.readFile(new URL('manifest.json', assets), 'utf8'));
  assert.equal(manifest.cars.length, 10);
  assert.equal(new Set(manifest.cars.map(car => car.geometry_sha256)).size, 10, 'all ten source silhouettes differ');
  for (const car of manifest.cars) {
    assert.ok(car.race_path, `${car.id} must have a native AI race model`);
    assert.ok(car.player_path, `${car.id} must have an optimized complete player model`);
    const full = parseGlb(await fs.readFile(new URL(car.path.replace('res://assets/', ''), assets))).json;
    const player = parseGlb(await fs.readFile(new URL(car.player_path.replace('res://assets/', ''), assets))).json;
    const race = parseGlb(await fs.readFile(new URL(car.race_path.replace('res://assets/', ''), assets))).json;
    assert.ok(full.nodes.some(node => node.name === 'Cockpit'), `${car.id}: full cockpit retained`);
    assert.ok(player.nodes.some(node => node.name === 'Cockpit'), `${car.id}: optimized player cockpit retained`);
    assert.ok(player.nodes.some(node => node.name === 'cockpit_steering'), `${car.id}: player steering retained`);
    const triangleCount = gltf => gltf.nodes.filter(node => node.mesh !== undefined).flatMap(node => gltf.meshes[node.mesh].primitives).reduce((sum, primitive) => sum + gltf.accessors[primitive.indices ?? primitive.attributes.POSITION].count / 3, 0);
    const authoredAurora = car.id === 'aurora' && car.art_revision >= 2;
    if (car.id === 'veloce') {
      assert.ok(full.nodes.some(n => n.name === 'V6-30TT'), 'Fitted V6 in the editable car');
      assert.ok(full.nodes.some(n => n.extras?.native_motion === 'spring'), 'Articulated fitted springs');
      assert.ok(player.nodes.some(n => n.extras?.native_cockpit_role === 'cluster_screen'), 'Player instruments');
      assert.ok(!race.nodes.some(n => n.extras?.omit_ai_internals), 'AI skips sealed powertrain');
    }
    if (authoredAurora) {
      assert.ok(triangleCount(player)>250000 && triangleCount(player)<triangleCount(full), 'Aurora native game mesh keeps the detailed visible car while omitting hidden cutaway internals');
      assert.ok(full.images?.length>0,'Aurora woven cabin normal texture must be embedded');
      if(full.nodes.some(n=>n.extras?.vehicle_cabin)) {
        assert.ok(full.nodes.some(n=>n.extras?.native_cockpit_role==='cluster_screen'),'Aurora retains its actual live instrument surface');
      } else assert.ok(full.nodes.some(n=>n.name?.startsWith('Centre display AURORA')),'Legacy Aurora instruments retain actual readable geometric lettering');
    } else assert.equal(triangleCount(player), triangleCount(full), `${car.id}: batching preserves every detailed triangle`);
    if (authoredAurora && car.art_revision >= 3) {
      assert.equal(full.nodes.filter(node => node.extras?.vehicle_geometry).length, 1, 'Aurora has one shared construction contract');
      for (const [gltf, field] of [[full, 'triangles'], [player, 'player_triangles'], [race, 'race_triangles']]) {
        assert.equal(triangleCount(gltf), car[field], `Actual exported complexity matches the installed manifest: ${field}`);
      }
      assert.match(car.art_source_sha256, /^[a-f0-9]{64}$/, 'Aurora records its exact artist source');
    }
    assert.ok(triangleCount(race) < triangleCount(player), `${car.id}: AI removes the actual cockpit geometry`);
    assert.ok(player.meshes.length < full.meshes.length, `${car.id}: player draws reduced`);
    for (const node of player.nodes.filter(node => node.extras?.native_role === 'driver_figure')) assert.ok(!/wind|mirror|door/i.test(node.name), `${car.id}: cockpit driver metadata must not hide glazing`);
    for (const screen of full.nodes.filter(node => !authoredAurora && node.name?.includes('display') && node.mesh !== undefined)) {
      const material = full.materials[full.meshes[screen.mesh].primitives[0].material];
      assert.ok(material.pbrMetallicRoughness?.baseColorTexture, `${car.id}: ${screen.name} retains its real display texture`);
    }
    assert.ok(!race.nodes.some(node => node.name === 'Cockpit'), `${car.id}: AI skips the hidden cockpit pass`);
    assert.ok(race.meshes.length < 120, `${car.id}: bounded AI draw submission`);
    assert.ok(race.meshes.length < full.meshes.length, `${car.id}: batching reduces actual draws`);
    for (const name of ['Shell', 'Glass', 'wheel_fl', 'wheel_fr', 'wheel_rl', 'wheel_rr', 'wheel_spin_fl', 'wheel_spin_fr', 'wheel_spin_rl', 'wheel_spin_rr']) {
      assert.ok(race.nodes.some(node => node.name === name), `${car.id}: ${name} animation anchor retained`);
    }
    assert.ok(!(race.extensionsRequired || []).includes('EXT_mesh_gpu_instancing'));
  }
});

test('all four native maps retain every authored instance in spatial MultiMeshes', async () => {
  const manifest = JSON.parse(await fs.readFile(new URL('manifest.json', assets), 'utf8'));
  assert.equal(manifest.tracks.length, 4);
  for (const track of manifest.tracks) {
    const data = JSON.parse(await fs.readFile(new URL(`tracks/${track.id}-instances.json`, assets), 'utf8'));
    const count = data.batches.reduce((sum, batch) => sum + batch.transforms.length / 16, 0);
    assert.equal(count + track.meshes, track.full_scene.instances, `${track.id}: source props retained exactly`);
    const glb = parseGlb(await fs.readFile(new URL(`tracks/${track.id}.glb`, assets))).json;
    assert.ok(!(glb.extensionsRequired || []).includes('EXT_mesh_gpu_instancing'));
    assert.ok(glb.images.length >= 10, `${track.id}: authored map textures exported`);
  }
});
