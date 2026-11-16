import fs from 'node:fs/promises';
import path from 'node:path';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { parseGlb } from './pipeline.mjs';

const assets = fileURLToPath(new URL('../../games/apex-grand-prix-godot/assets/', import.meta.url));
const manifest = JSON.parse(await fs.readFile(path.join(assets, 'manifest.json'), 'utf8'));
assert.equal(manifest.cars.length, 10);
assert.equal(manifest.tracks.length, 4);
assert.equal(manifest.assemblies.length, 180);
const paths = [
  ...manifest.cars.flatMap(car => [car.path, car.player_path, car.race_path]),
  ...manifest.tracks.flatMap(track => [track.path, track.prototypes]),
  ...manifest.assemblies.map(assembly => assembly.path),
];
assert.equal(new Set(paths).size, 218);
const components = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT4: 16 };
const bytes = { 5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4 };
const totals = { scenes: 0, mesh_nodes: 0, surfaces: 0, textures: 0, bytes: 0 };
for (const resource of paths) {
  assert.equal(typeof resource, 'string', 'Every generated variant needs an explicit manifest path');
  assert.ok(resource.startsWith('res://assets/'));
  const filename = path.resolve(assets, resource.replace('res://assets/', ''));
  assert.ok(filename.startsWith(path.resolve(assets) + path.sep));
  const data = await fs.readFile(filename);
  const { json, binary } = parseGlb(data);
  assert.equal(json.asset.version, '2.0');
  assert.ok(!(json.extensionsRequired || []).includes('EXT_mesh_gpu_instancing'), `${resource}: native import cannot require Three instancing`);
  for (const view of json.bufferViews || []) assert.ok((view.byteOffset || 0) + view.byteLength <= binary.length, `${resource}: valid binary range`);
  for (const mesh of json.meshes || []) for (const primitive of mesh.primitives) {
    const positions = json.accessors[primitive.attributes.POSITION];
    assert.ok(positions.count > 0);
    if ((primitive.mode ?? 4) === 4) assert.equal(json.accessors[primitive.indices ?? primitive.attributes.POSITION].count % 3, 0, `${resource}: complete triangles`);
    for (const key of ['POSITION', 'NORMAL', 'TEXCOORD_0', 'TANGENT']) {
      if (primitive.attributes[key] === undefined) continue;
      const attribute = json.accessors[primitive.attributes[key]];
      const view = json.bufferViews[attribute.bufferView];
      const width = components[attribute.type];
      const size = bytes[attribute.componentType];
      assert.ok(width && size);
      const stride = view.byteStride || width * size;
      const start = (view.byteOffset || 0) + (attribute.byteOffset || 0);
      assert.ok(start + (attribute.count - 1) * stride + width * size <= binary.length);
      if (attribute.componentType === 5126) for (let index = 0; index < attribute.count; index++) for (let component = 0; component < width; component++) assert.ok(Number.isFinite(binary.readFloatLE(start + index * stride + component * size)), `${resource}: finite ${key}`);
    }
  }
  for (const image of json.images || []) {
    assert.ok(image.bufferView !== undefined, `${resource}: texture must be embedded`);
    assert.ok(json.bufferViews[image.bufferView].byteLength > 20);
    assert.ok(['image/png', 'image/jpeg'].includes(image.mimeType));
  }
  const nodes = (json.nodes || []).filter(node => node.mesh !== undefined);
  totals.scenes++;
  totals.mesh_nodes += nodes.length;
  totals.surfaces += nodes.flatMap(node => json.meshes[node.mesh].primitives).length;
  totals.textures += (json.images || []).length;
  totals.bytes += data.length;
}
for (const track of manifest.tracks) {
  const metadata = JSON.parse(await fs.readFile(path.join(assets, `tracks/${track.id}.json`), 'utf8'));
  for (const key of ['px', 'py', 'pz', 'tx', 'tz', 'rx', 'rz', 'curv', 'lineOffset', 'speedLimit']) {
    assert.equal(metadata[key].length, metadata.n);
    assert.ok(metadata[key].every(Number.isFinite));
  }
}
console.log(JSON.stringify({ ok: true, ...totals, mib: Math.round(totals.bytes / 1048576 * 10) / 10 }));
