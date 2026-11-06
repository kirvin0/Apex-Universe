import * as THREE from '../../vendor/three.module.js';
import { prepareStaticInstances } from './spatialbatches.js';

function skipShadowBatchColour() { this.geometry.setDrawRange(0, 0); }
function restoreShadowBatchRange() { this.geometry.setDrawRange(0, Infinity); }

/** The rigid shell casts one silhouette even though its paint, carbon and trim use many materials.
 * Batch the exact opaque caster triangles by face-side setting. An invisible colour/depth-write
 * material keeps this mesh out of the image while one depth draw replaces many shadow draws.
 * Animated and camera-hidden parts retain their original independent shadow behaviour. */
function batchRigidShadows(root, exclude) {
  if (!root) return [];
  root.updateWorldMatrix(true, true);
  const inverse = root.matrixWorld.clone().invert();
  const excluded = new Set(exclude.filter(Boolean));
  const batches = new Map();
  const proxies = [];
  const visit = node => {
    if (excluded.has(node) || !node.visible) return;
    const material = node.material;
    if (node.isMesh && !node.isInstancedMesh && node.castShadow && material && !Array.isArray(material)
      && material.visible && !material.transparent && material.opacity === 1 && material.alphaTest === 0
      && !material.displacementMap && !material.clippingPlanes && !node.customDepthMaterial
      && !node.geometry.morphAttributes.position) {
      const key = `${material.side}:${material.shadowSide}`;
      if (!batches.has(key)) batches.set(key, { side:material.side, shadowSide:material.shadowSide, meshes:[] });
      batches.get(key).meshes.push(node);
    }
    for (const child of node.children) visit(child);
  };
  visit(root);
  const point = new THREE.Vector3();
  for (const batch of batches.values()) {
    if (batch.meshes.length < 3) continue;
    const vertexCount = batch.meshes.reduce((n,m) => n + m.geometry.attributes.position.count, 0);
    const indexCount = batch.meshes.reduce((n,m) => n + (m.geometry.index?.count ?? m.geometry.attributes.position.count), 0);
    const positions = new Float32Array(vertexCount * 3);
    const indices = new (vertexCount > 65535 ? Uint32Array : Uint16Array)(indexCount);
    let vertexOffset = 0, indexOffset = 0;
    for (const mesh of batch.meshes) {
      const geometry = mesh.geometry;
      const p = geometry.attributes.position;
      const transform = inverse.clone().multiply(mesh.matrixWorld);
      for (let i=0; i<p.count; i++) {
        point.fromBufferAttribute(p,i).applyMatrix4(transform).toArray(positions,(vertexOffset+i)*3);
      }
      const count = geometry.index?.count ?? p.count;
      for (let i=0; i<count; i++) indices[indexOffset+i] = vertexOffset + (geometry.index?.getX(i) ?? i);
      vertexOffset += p.count;
      indexOffset += count;
      mesh.castShadow = false;
    }
    const geometry = new THREE.BufferGeometry();
    geometry.setAttribute('position', new THREE.BufferAttribute(positions,3));
    geometry.setIndex(new THREE.BufferAttribute(indices,1));
    geometry.computeBoundingBox();
    geometry.computeBoundingSphere();
    const material = new THREE.MeshBasicMaterial({ colorWrite:false, depthWrite:false, side:batch.side });
    material.shadowSide = batch.shadowSide;
    const proxy = new THREE.Mesh(geometry,material);
    proxy.name = 'rigid-shell-shadow-batch';
    proxy.castShadow = true;
    // Shadow rendering has its own callbacks. Suppress the colour-pass draw entirely, then
    // restore the range for the next shadow pass; no duplicate vertices reach the main framebuffer.
    proxy.onBeforeRender = skipShadowBatchColour;
    proxy.onAfterRender = restoreShadowBatchRange;
    // The source list is also useful for checking pixel equivalence against the unbatched shell.
    proxy.userData.shadowSources = batch.meshes;
    root.add(proxy);
    proxies.push(proxy);
  }
  return proxies;
}

/** Keep r160's shadow shader state stable across textured, plain and instanced casters. Its
 * default shared depth material otherwise changes variants repeatedly within every shadow pass.
 * The renderer still copies alpha, displacement, clipping and face-side settings from the source. */
function prepareShadowMaterials(root) {
  const variants = new Map();
  root.traverse(node => {
    if (!node.isMesh || !node.castShadow || node.customDepthMaterial || Array.isArray(node.material)) return;
    const material = node.material;
    if (!material) return;
    const key = `${material.id}:${!!node.isInstancedMesh}:${!!node.instanceColor}:${!!node.isSkinnedMesh}`;
    let depth = variants.get(key);
    if (!depth) {
      depth = new THREE.MeshDepthMaterial({ depthPacking: THREE.RGBADepthPacking });
      depth.userData.apexPreparedDepth = true;
      variants.set(key, depth);
    }
    node.customDepthMaterial = depth;
  });
}

/** The circuit never moves. Bake its world matrices once; the scene's identity transform is also
 * fixed so Three.js does not force a complete update of this subtree on every frame. */
export function prepareStaticWorld(root) {
  prepareStaticInstances(root);
  root.updateMatrixWorld(true);
  root.traverse(node => { node.matrixAutoUpdate = false; });
  root.matrixWorldAutoUpdate = false;
  prepareShadowMaterials(root);
  return root;
}

/** Panels, seats and lamps keep fixed local transforms. Only the chassis, sprung shell, steering,
 * hands and wheel pivots move. Their descendants still inherit world transforms every frame. */
export function prepareCarRendering(root, { batchShadows = true } = {}) {
  const data = root.userData;
  data.shadowBatches = batchShadows ? batchRigidShadows(data.shell, [data.cockpit?.userData.steering, data.headliner, data.headerRail,
    data.pillars, data.driver, data.fullSkinLayer, data.cockpitSkinLayer, data.roofPanel, data.visualLOD, data.activeWing,
    ...(data.exteriorMirrors || []), ...(data.mirrorSurfaces || []).map(m=>m.mesh)]) : [];
  root.traverse(node => {
    node.updateMatrix();
    node.matrixAutoUpdate = false;
  });
  const animated = [root, data.shell, data.cockpit?.userData.steering, data.driverHands, data.activeWing];
  for (const wheel of data.wheels || []) animated.push(wheel, wheel.userData.spin);
  for (const node of animated) if (node) node.matrixAutoUpdate = true;
  prepareShadowMaterials(root);
  return root;
}

export function disposePreparedDepth(root) {
  const materials = new Set();
  root.traverse(node => {
    const depth = node.customDepthMaterial;
    if (depth?.userData.apexPreparedDepth) materials.add(depth);
  });
  for (const material of materials) material.dispose();
}
