import * as THREE from '../vendor/three.module.js';

function resources(root) {
  const geometry = new Set(), material = new Set(), texture = new Set();
  root?.traverse(node => {
    if (node.geometry) geometry.add(node.geometry);
    for (const item of [...(Array.isArray(node.material) ? node.material : [node.material]), node.customDepthMaterial, node.customDistanceMaterial]) {
      if (!item) continue;
      material.add(item);
      for (const value of Object.values(item)) if (value?.isTexture && !value.userData.apexShared) texture.add(value);
    }
  });
  return {geometry, material, texture};
}

function disposeDifference(before, after = {geometry: new Set(), material: new Set(), texture: new Set()}) {
  for (const type of ['geometry', 'material', 'texture']) {
    for (const resource of before[type]) if (!after[type].has(resource)) resource.dispose();
  }
}

/** Scene-owned GPU resources are released once. Cached GP texture maps explicitly retain ownership. */
export function disposeObjectResources(root) {
  root?.traverse(node => { if (node.isInstancedMesh) node.dispose(); });
  disposeDifference(resources(root));
}

/** CPU submission estimate, before frustum/LOD culling; this is deliberately not a frame-rate claim. */
export function modelStats(root) {
  let meshes = 0, triangles = 0, estimatedDrawCalls = 0;
  const materials = new Set();
  root.traverse(node => {
    if (!node.isMesh) return;
    meshes++;
    const geometry = node.geometry, count = geometry.index?.count ?? geometry.attributes.position?.count ?? 0;
    triangles += count / 3 * (node.isInstancedMesh ? node.count : 1);
    const list = Array.isArray(node.material) ? node.material : [node.material];
    for (const material of list) if (material) materials.add(material);
    let visible = true;
    for (let parent = node; parent; parent = parent.parent) visible &&= parent.visible;
    if (!visible || !count || geometry.drawRange.count === 0 || (node.isInstancedMesh && !node.count)) return;
    const draws = Array.isArray(node.material) ? geometry.groups.map(group => node.material[group.materialIndex]) : list;
    for (const material of draws) {
      if (!material?.visible || (!material.colorWrite && !material.depthWrite)) continue;
      estimatedDrawCalls += material.transparent && material.side === THREE.DoubleSide && !material.forceSinglePass ? 2 : 1;
    }
  });
  return {meshes, materials: materials.size, triangles, estimatedDrawCalls};
}

function attributeLayout(geometry) {
  const position = geometry.attributes.position;
  if (!position || !geometry.attributes.normal || geometry.drawRange.start !== 0 || geometry.drawRange.count !== Infinity || Object.keys(geometry.morphAttributes).length) return null;
  const names = Object.keys(geometry.attributes).sort();
  if (names.some(name => {
    const attribute = geometry.attributes[name];
    return attribute.isInterleavedBufferAttribute || attribute.count !== position.count || !attribute.array;
  })) return null;
  return names.map(name => {
    const attribute = geometry.attributes[name];
    return `${name}:${attribute.itemSize}:${attribute.array.constructor.name}:${attribute.normalized}:${attribute.gpuType}`;
  }).join('|');
}

function mergeGeometry(meshes, inverse) {
  const baked = meshes.map(mesh => {
    const transform = inverse.clone().multiply(mesh.matrixWorld), geometry = mesh.geometry.clone();
    geometry.applyMatrix4(transform);
    if (!geometry.index) geometry.setIndex(Array.from({length: geometry.attributes.position.count}, (_, i) => i));
    if (transform.determinant() < 0) {
      // Three normally flips front-face state for a reflected object. Once its matrix is baked,
      // that state has gone, so retain the outward faces by reversing each triangle instead.
      const index = geometry.index;
      for (let i = 0; i < index.count; i += 3) {
        const b = index.getX(i + 1); index.setX(i + 1, index.getX(i + 2)); index.setX(i + 2, b);
      }
      const tangent = geometry.attributes.tangent;
      if (tangent?.itemSize === 4) for (let i = 0; i < tangent.count; i++) tangent.setW(i, -tangent.getW(i));
    }
    return geometry;
  });
  const vertices = baked.reduce((sum, geometry) => sum + geometry.attributes.position.count, 0);
  const indices = baked.reduce((sum, geometry) => sum + geometry.index.count, 0);
  const merged = new THREE.BufferGeometry();
  for (const name of Object.keys(baked[0].attributes)) {
    const first = baked[0].attributes[name], values = new first.array.constructor(vertices * first.itemSize);
    let offset = 0;
    for (const geometry of baked) { values.set(geometry.attributes[name].array, offset); offset += geometry.attributes[name].array.length; }
    merged.setAttribute(name, new THREE.BufferAttribute(values, first.itemSize, first.normalized));
  }
  const values = new (vertices > 65535 ? Uint32Array : Uint16Array)(indices);
  let vertexOffset = 0, indexOffset = 0;
  for (const geometry of baked) {
    for (let i = 0; i < geometry.index.count; i++) values[indexOffset++] = vertexOffset + geometry.index.getX(i);
    vertexOffset += geometry.attributes.position.count;
    geometry.dispose();
  }
  merged.setIndex(new THREE.BufferAttribute(values, 1));
  merged.computeBoundingBox(); merged.computeBoundingSphere();
  return merged;
}

/** Manager cars are rigid presentation objects. Bake only opaque static meshes with the same
 * material identity and vertex format. Keep transparency, callbacks, and LOD/hidden subtrees
 * independent. No GP source geometry or material is simplified or recolored by this pass. */
export function batchStaticModel(root) {
  const before = modelStats(root), owned = resources(root), anchors = new Map();
  root.updateWorldMatrix(true, true);
  const visit = (node, anchor) => {
    if (node.isLOD) { for (const child of node.children) visit(child, child); return; }
    if (node !== anchor && (!node.visible || (node.isGroup && node.renderOrder !== 0))) anchor = node;
    const material = node.material;
    if (node !== anchor && node.isMesh && !node.isInstancedMesh && !node.isSkinnedMesh && !node.children.length && node.visible && node.renderOrder === 0
      && material && !Array.isArray(material) && material.visible && !material.transparent && material.opacity === 1 && !(material.transmission > 0)
      && node.onBeforeRender === THREE.Object3D.prototype.onBeforeRender && node.onAfterRender === THREE.Object3D.prototype.onAfterRender) {
      const layout = attributeLayout(node.geometry);
      if (layout) {
        if (!anchors.has(anchor)) anchors.set(anchor, new Map());
        const groups = anchors.get(anchor), key = `${material.id}:${node.castShadow}:${node.receiveShadow}:${node.layers.mask}:${layout}`;
        if (!groups.has(key)) groups.set(key, []);
        groups.get(key).push(node);
      }
    }
    for (const child of node.children) visit(child, anchor);
  };
  visit(root, root);
  for (const [anchor, groups] of anchors) {
    const inverse = anchor.matrixWorld.clone().invert();
    for (const sources of groups.values()) {
      if (sources.length < 2) continue;
      const first = sources[0], batch = new THREE.Mesh(mergeGeometry(sources, inverse), first.material);
      batch.name = 'manager-static-material-batch';
      batch.castShadow = first.castShadow; batch.receiveShadow = first.receiveShadow; batch.layers.mask = first.layers.mask;
      batch.updateMatrix(); batch.matrixAutoUpdate = false;
      anchor.add(batch);
      for (const source of sources) source.removeFromParent();
    }
  }
  disposeDifference(owned, resources(root));
  return {before, after: modelStats(root)};
}
