import assert from 'node:assert/strict';
import test from 'node:test';

test('exports native GLB with original hidden parts, real texture pixels and safe metadata', async () => {
  const api = await import('../pipeline.mjs').catch(() => null);
  assert.ok(api, 'native asset pipeline must exist');
  const { installCanvasDOM, exportGlb, parseGlb } = api;
  await installCanvasDOM();
  const THREE = await import('../../../games/apex-grand-prix/vendor/three.module.js');
  const root = new THREE.Group();
  root.name = 'car-test';
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = 4;
  canvas.getContext('2d').fillStyle = '#ff0000';
  canvas.getContext('2d').fillRect(0, 0, 4, 4);
  const mesh = new THREE.Mesh(new THREE.BoxGeometry(1, 2, 3), new THREE.MeshStandardMaterial({ map: new THREE.CanvasTexture(canvas) }));
  mesh.name = 'Cockpit'; mesh.visible = false; mesh.userData.self = mesh;
  root.add(mesh);
  const result = await exportGlb(root);
  const { json, binary } = parseGlb(result);
  assert.equal(json.asset.version, '2.0');
  assert.ok(binary.byteLength > 0);
  const cockpit = json.nodes.find(node => node.name === 'Cockpit');
  assert.ok(cockpit, 'hidden cockpit is retained');
  assert.equal(cockpit.extras.source_visible, false);
  assert.equal(json.images.length, 1);
  assert.equal(json.images[0].mimeType, 'image/png');
  assert.ok(json.bufferViews[json.images[0].bufferView].byteLength > 20, 'PNG has real pixels');
  const { loadImage, createCanvas } = await import('@napi-rs/canvas');
  const view = json.bufferViews[json.images[0].bufferView];
  const decoded = await loadImage(binary.subarray(view.byteOffset, view.byteOffset + view.byteLength));
  const sample = createCanvas(4, 4);
  sample.getContext('2d').drawImage(decoded, 0, 0);
  assert.deepEqual([...sample.getContext('2d').getImageData(0, 0, 1, 1).data], [255, 0, 0, 255], 'actual authored color pixels survive GLB export');
  assert.ok(mesh.userData.self === mesh, 'source metadata remains untouched');
});

test('converts Three instancing to plain glTF for the native Godot importer', async () => {
  const api = await import('../pipeline.mjs');
  assert.equal(typeof api.expandInstances, 'function', 'native instance conversion is required');
  const THREE = await import('../../../games/apex-grand-prix/vendor/three.module.js');
  const root = new THREE.Group();
  const mesh = new THREE.InstancedMesh(new THREE.BoxGeometry(), new THREE.MeshStandardMaterial(), 2);
  mesh.position.x = 3;
  mesh.setMatrixAt(0, new THREE.Matrix4().makeTranslation(1, 0, 0));
  mesh.setMatrixAt(1, new THREE.Matrix4().makeTranslation(2, 0, 0));
  root.add(mesh);
  api.expandInstances(root);
  const { json } = api.parseGlb(await api.exportGlb(root));
  assert.ok(!(json.extensionsRequired || []).includes('EXT_mesh_gpu_instancing'));
  const positions = [];
  root.updateMatrixWorld(true);
  root.traverse(node => { if (node.isMesh) positions.push(node.matrixWorld.elements[12]); });
  assert.deepEqual(positions, [4, 5]);
});

test('drops fully clipped empty indexed road strips instead of exporting invalid triangles', async () => {
  const api = await import('../pipeline.mjs');
  const THREE = await import('../../../games/apex-grand-prix/vendor/three.module.js');
  const root = new THREE.Group();
  const empty = new THREE.BufferGeometry();
  empty.setAttribute('position', new THREE.Float32BufferAttribute(new Float32Array(352 * 3), 3));
  empty.setIndex([]);
  root.add(new THREE.Mesh(empty, new THREE.MeshStandardMaterial()));
  api.prepareForExport(root);
  const { json } = api.parseGlb(await api.exportGlb(root));
  assert.equal(json.meshes?.length || 0, 0, 'clipped strip contains no renderable triangles');
});
