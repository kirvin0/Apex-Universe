import * as THREE from '../vendor/three.module.js';
function skipColour() { this.geometry.setDrawRange(0, 0); }
function restoreRange() { this.geometry.setDrawRange(0, Infinity); }

/** Keep authored instances in small cells, then compact visible cells into one draw per material. */
export function prepareStaticInstances(root, cellSize = 64) {
  root.updateWorldMatrix(true, true);
  const inverse = root.matrixWorld.clone().invert(), groups = new Map();
  root.traverse(source => {
    if (!source.isInstancedMesh || source.count === 0 || !source.visible || !source.frustumCulled
      || source.morphTexture || Array.isArray(source.material) || source.material.transparent
      || source.onBeforeRender !== THREE.Object3D.prototype.onBeforeRender) return;
    const key = `${source.geometry.id}:${source.material.id}:${source.castShadow}:${source.receiveShadow}:${source.renderOrder}:${source.layers.mask}:${!!source.instanceColor}`;
    if (!groups.has(key)) groups.set(key, []);
    groups.get(key).push(source);
  });
  const matrix = new THREE.Matrix4(), color = new THREE.Color(), sphere = new THREE.Sphere(), replacements = [];
  for (const sources of groups.values()) {
    const capacity = sources.reduce((n, source) => n + source.count, 0);
    if (capacity < 64) continue;
    const buckets = new Map();
    for (const source of sources) {
      const transform = inverse.clone().multiply(source.matrixWorld);
      for (let index = 0; index < source.count; index++) {
        source.getMatrixAt(index, matrix);matrix.premultiply(transform);
        const key = `${Math.floor(matrix.elements[12] / cellSize)}:${Math.floor(matrix.elements[14] / cellSize)}`;
        if (!buckets.has(key)) buckets.set(key, []);
        buckets.get(key).push({ source, index, transform });
      }
    }
    if (buckets.size < 2) continue;
    const first = sources[0], cells = [];
    if (!first.geometry.boundingSphere) first.geometry.computeBoundingSphere();
    for (const entries of buckets.values()) {
      const cell = { count: entries.length, matrices: new Float32Array(entries.length * 16),
        colors: first.instanceColor ? new Float32Array(entries.length * 3) : null,
        sphere: new THREE.Sphere().makeEmpty(), visible: true, shadowVisible: true };
      for (let index = 0; index < entries.length; index++) {
        const entry = entries[index];
        entry.source.getMatrixAt(entry.index, matrix);matrix.premultiply(entry.transform);
        matrix.toArray(cell.matrices, index * 16);
        sphere.copy(first.geometry.boundingSphere).applyMatrix4(matrix);cell.sphere.union(sphere);
        if (cell.colors) { entry.source.getColorAt(entry.index, color);color.toArray(cell.colors, index * 3); }
      }
      cell.sphere.radius += 0.05;
      cell.worldSphere = cell.sphere.clone().applyMatrix4(root.matrixWorld);
      cells.push(cell);
    }
    const mesh = new THREE.InstancedMesh(first.geometry, first.material, capacity);
    mesh.name = first.name || 'spatial-world-instances';
    mesh.castShadow = false;mesh.receiveShadow = first.receiveShadow;
    mesh.renderOrder = first.renderOrder;mesh.layers.mask = first.layers.mask;
    mesh.frustumCulled = false;
    mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    if (first.instanceColor) { mesh.setColorAt(0, color);mesh.instanceColor.setUsage(THREE.DynamicDrawUsage); }
    let distantMesh=null;
    if (first.geometry.userData.makeDistant) {
      distantMesh=new THREE.InstancedMesh(first.geometry.userData.makeDistant(),first.material,capacity);
      distantMesh.receiveShadow=mesh.receiveShadow;
      distantMesh.layers.mask=mesh.layers.mask;
      distantMesh.renderOrder=mesh.renderOrder;
      distantMesh.frustumCulled=false;
      distantMesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
      if(first.instanceColor){distantMesh.setColorAt(0,color);distantMesh.instanceColor.setUsage(THREE.DynamicDrawUsage);}
      distantMesh.name='distant-tree-crowns';
      distantMesh.count=0;
      distantMesh.visible=false;
      root.add(distantMesh);
    }
    let shadowMesh = null;
    if (first.castShadow) {
      const material = first.material.clone();material.colorWrite = false;material.depthWrite = false;
      shadowMesh = new THREE.InstancedMesh(first.geometry, material, capacity);
      shadowMesh.name = 'spatial-world-shadow';shadowMesh.castShadow = true;shadowMesh.frustumCulled = false;
      shadowMesh.layers.mask = first.layers.mask;shadowMesh.renderOrder = first.renderOrder;
      shadowMesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
      shadowMesh.onBeforeRender = skipColour;shadowMesh.onAfterRender = restoreRange;
      root.add(shadowMesh);
    }
    const group = { originals: sources.map(source => ({ source, parent: source.parent })), mesh, shadowMesh, distantMesh, cells,
      initialized: false, shadowInitialized: false };
    for (const original of group.originals) original.parent.remove(original.source);
    root.add(mesh);replacements.push(group);copyVisibleCells(group);
    if (shadowMesh) copyVisibleCells(group, true);
  }
  root.userData.spatialInstances = { replacements, enabled: true, view: new THREE.Frustum(),
    projection: new THREE.Matrix4(), sphere: new THREE.Sphere() };
}

function copyVisibleCells(group, shadow = false, distant = false) {
  const mesh = shadow ? group.shadowMesh : distant ? group.distantMesh : group.mesh;
  let offset = 0;
  for (const cell of group.cells) if (shadow ? cell.shadowVisible : cell.visible && !!cell.distant === distant) {
    mesh.instanceMatrix.array.set(cell.matrices, offset * 16);
    if (cell.colors && mesh.instanceColor) mesh.instanceColor.array.set(cell.colors, offset * 3);
    offset += cell.count;
  }
  mesh.count = offset;mesh.visible = offset > 0;
  mesh.instanceMatrix.needsUpdate = true;
  if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true;
  if (shadow) group.shadowInitialized = true;
  else group.initialized = true;
}

export function updateStaticInstances(root, camera, sun) {
  const data = root.userData.spatialInstances;
  if (!data?.enabled) return;
  camera.updateWorldMatrix(true, false);
  data.projection.multiplyMatrices(camera.projectionMatrix, camera.matrixWorldInverse);
  data.view.setFromProjectionMatrix(data.projection);
  let shadow = null;
  if (sun?.castShadow) {
    sun.updateWorldMatrix(true, false);sun.target.updateWorldMatrix(true, false);
    sun.shadow.updateMatrices(sun);shadow = sun.shadow.getFrustum();
  }
  data.shadow = shadow;
  for (const group of data.replacements) {
    let changed = !group.initialized, shadowChanged = !group.shadowInitialized;
    for (const cell of group.cells) {
      const visible = data.view.intersectsSphere(cell.worldSphere);
      const shadowVisible = !!shadow && shadow.intersectsSphere(cell.worldSphere);
      if (visible && group.distantMesh) {
        // Test the nearest edge of a cell. Separate thresholds keep detail stable near a boundary.
        const range=(cell.distant ? 112 : 138)+cell.worldSphere.radius;
        const distant=cell.worldSphere.center.distanceToSquared(camera.position)>range*range;
        if (!!cell.distant!==distant) {cell.distant=distant;changed=true;}
      }
      if (cell.visible !== visible) { cell.visible = visible;changed = true; }
      if (cell.shadowVisible !== shadowVisible) { cell.shadowVisible = shadowVisible;shadowChanged = true; }
    }
    if (changed) {copyVisibleCells(group);if(group.distantMesh)copyVisibleCells(group,false,true);}
    if (group.shadowMesh && shadowChanged) copyVisibleCells(group, true);
  }
}

export function setStaticInstancesEnabled(root, enabled) {
  const data = root.userData.spatialInstances;
  if (!data) return;
  data.enabled = enabled;
  for (const group of data.replacements) {
    if(group.distantMesh) group.distantMesh.visible=false;
    group.mesh.visible = enabled;group.initialized = false;
    if (group.shadowMesh) { group.shadowMesh.visible = enabled;group.shadowInitialized = false; }
    for (const original of group.originals) {
      if (enabled) original.source.removeFromParent();
      else original.parent.add(original.source);
    }
  }
  root.updateMatrixWorld(true);
}

export function disposeStaticInstances(root) {
  const data = root.userData.spatialInstances;
  if (!data) return;
  for (const group of data.replacements) for (const original of group.originals) {
    if (!original.source.parent) original.source.dispose();
  }
  delete root.userData.spatialInstances;
}
