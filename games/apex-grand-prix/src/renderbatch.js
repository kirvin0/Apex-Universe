import * as THREE from '../vendor/three.module.js';

// Match every rendering property, including textures and shader flags, while leaving independently
// animated lamp materials out of the pool. The original meshes stay available as a complete fallback.
function materialKey(material) {
  if ((!material.isMeshStandardMaterial && !material.isMeshBasicMaterial) || material.transparent
    || material.opacity !== 1 || !material.depthWrite || !material.colorWrite
    || material.onBeforeCompile !== THREE.Material.prototype.onBeforeCompile) return null;
  const values = [];
  for (const key of Object.keys(material).sort()) {
    if (['id', 'uuid', 'name', 'userData', 'version', '_listeners'].includes(key)) continue;
    const value = material[key];
    if (value == null || ['number', 'string', 'boolean'].includes(typeof value)) values.push([key, value]);
    else if (value.isTexture) values.push([key, value.uuid]);
    else if (value.isColor) values.push([key, value.r, value.g, value.b]);
    else if (value.isVector2 || value.isVector3 || value.isVector4) values.push([key, ...value.toArray()]);
    else if (key === 'defines' || key === 'extensions') values.push([key, value]);
    else return null;
  }
  return JSON.stringify(values);
}

export function prepareCarBatches(root, renderer) {
  if (!THREE.BatchedMesh || !renderer.capabilities.isWebGL2 || !renderer.extensions.has('WEBGL_multi_draw')) return;
  const data = root.userData;
  if (data.renderBatches) return;
  root.updateWorldMatrix(true, true);
  const excluded = new Set([data.headliner, data.headerRail, data.pillars, data.driver,
    data.fullSkinLayer, data.cockpitSkinLayer, data.roofPanel, data.visualLOD, ...(data.exteriorMirrors || []), ...(data.mirrorSurfaces || []).map(m=>m.mesh)].filter(Boolean));
  const animated = new Set([root, data.shell, data.cockpit?.userData.steering, data.driverHands]);
  for (const wheel of data.wheels || []) { animated.add(wheel); animated.add(wheel.userData.spin); }
  const lamps = new Set(Object.values(data.lamps || {}));
  const anchors = new Map();
  const getAnchor = node => {
    while (!animated.has(node)) node = node.parent;
    if (!anchors.has(node)) {
      const chain = [];
      for (let parent = node; parent !== root; parent = parent.parent) chain.unshift(parent);
      anchors.set(node, { node, chain, matrix: new THREE.Matrix4() });
    }
    return anchors.get(node);
  };
  const groups = new Map(), materials = new Map();
  const visit = node => {
    if (!node.visible || excluded.has(node)) return;
    const material = node.material, geometry = node.geometry;
    if (node.isMesh && !node.isInstancedMesh && !node.isBatchedMesh && !node.children.length
      && node.renderOrder === 0 && material && !Array.isArray(material) && !lamps.has(material)
      && node.name !== 'rigid-shell-shadow-batch' && geometry.attributes.position && geometry.attributes.normal
      && !Object.keys(geometry.morphAttributes).length && geometry.drawRange.start === 0
      && (geometry.drawRange.count === Infinity || geometry.drawRange.count === (geometry.index?.count ?? geometry.attributes.position.count))
      && node.onBeforeRender === THREE.Object3D.prototype.onBeforeRender) {
      if (!materials.has(material)) materials.set(material, materialKey(material));
      const key = materials.get(material);
      const anchor = getAnchor(node.parent);
      const local = anchor.node.matrixWorld.clone().invert().multiply(node.matrixWorld);
      if (key && local.determinant() > 0) {
        const attributes = Object.keys(geometry.attributes).sort().map(name => {
          const a = geometry.attributes[name];
          return `${name}:${a.itemSize}:${a.normalized}:${a.array.constructor.name}:${a.gpuType}`;
        }).join('|');
        const groupKey = `${key}|${attributes}|${!!geometry.index}|${node.castShadow}|${node.receiveShadow}|${node.layers.mask}`;
        if (!groups.has(groupKey)) groups.set(groupKey, []);
        groups.get(groupKey).push({ source: node, parent: node.parent, anchor, local, matrix: new THREE.Matrix4() });
      }
    }
    for (const child of node.children) visit(child);
  };
  visit(root);
  const batches = [];
  for (const entries of groups.values()) {
    if (entries.length < 2) continue;
    const vertices = entries.reduce((n, e) => n + e.source.geometry.attributes.position.count, 0);
    const indices = entries.reduce((n, e) => n + (e.source.geometry.index?.count ?? 0), 0);
    const source = entries[0].source;
    const batch = new THREE.BatchedMesh(entries.length, vertices, indices, source.material);
    batch.name = 'car-multi-draw';
    batch.castShadow = source.castShadow;
    batch.receiveShadow = source.receiveShadow;
    batch.layers.mask = source.layers.mask;
    batch.frustumCulled = false;
    batch.sortObjects = false;
    batch.matrixAutoUpdate = false;
    for (let i = 0; i < entries.length; i++) {
      const entry = entries[i];
      entry.id = batch.addGeometry(entry.source.geometry);
      entry.parent.remove(entry.source);
    }
    if (batch.castShadow) {
      batch.customDepthMaterial = new THREE.MeshDepthMaterial({ depthPacking: THREE.RGBADepthPacking });
      batch.customDepthMaterial.userData.apexPreparedDepth = true;
    }
    root.add(batch);
    batches.push({ mesh: batch, entries });
  }
  data.renderBatches = { batches, anchors: [...new Set(batches.flatMap(batch => batch.entries.map(entry => entry.anchor)))], enabled: true };
  updateCarBatches(root);
}

export function updateCarBatches(root) {
  const data = root.userData.renderBatches;
  if (!data?.enabled || !data.batches.length) return;
  for (const anchor of data.anchors) {
    anchor.matrix.identity();
    for (const node of anchor.chain) {
      if (node.matrixAutoUpdate) node.updateMatrix();
      anchor.matrix.multiply(node.matrix);
    }
  }
  for (const batch of data.batches) {
    for (const entry of batch.entries) {
      entry.matrix.multiplyMatrices(entry.anchor.matrix, entry.local);
      batch.mesh.setMatrixAt(entry.id, entry.matrix);
    }
  }
}

// Useful for fallback validation; changing the draw submission never changes the original assets.
export function setCarBatchesEnabled(root, enabled) {
  const data = root.userData.renderBatches;
  if (!data) return;
  data.enabled = enabled;
  for (const batch of data.batches) {
    batch.mesh.visible = enabled;
    for (const entry of batch.entries) {
      if (enabled) entry.source.removeFromParent();
      else entry.parent.add(entry.source);
    }
  }
  if (enabled) updateCarBatches(root);
}

export function shareCarMaterials(root, pool) {
  const data = root.userData;
  const dynamic = new Set([data.paint, data.auxLights, ...Object.values(data.lamps || {}), ...(data.mirrorSurfaces || []).map(m=>m.mesh.material)]);
  for (const wheel of data.wheels || []) dynamic.add(wheel.userData.discMat);
  const keys = new Map();
  root.traverse(node => {
    const material = node.material;
    if (!node.isMesh || !material || Array.isArray(material) || dynamic.has(material)) return;
    if (!keys.has(material)) keys.set(material, materialKey(material));
    const key = keys.get(material);
    if (!key) return;
    if (!pool.has(key)) pool.set(key, material);
    else node.material = pool.get(key);
  });
}

export function disposeCarBatches(root) {
  const data = root.userData.renderBatches;
  if (!data) return;
  const geometries = new Set(), materials = new Set();
  for (const batch of data.batches) for (const entry of batch.entries) {
    if (entry.source.parent) continue; // The normal tree disposal handles the fallback path.
    geometries.add(entry.source.geometry);
    materials.add(entry.source.material);
    if (entry.source.customDepthMaterial?.userData.apexPreparedDepth) materials.add(entry.source.customDepthMaterial);
  }
  for (const geometry of geometries) geometry.dispose();
  for (const material of materials) if (!material.userData?.apexShared) material.dispose();
  delete root.userData.renderBatches;
}
