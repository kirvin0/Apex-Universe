import * as THREE from '../../../vendor/three.module.js';

export function region(parent, name) {
  const group = new THREE.Group();
  group.name = name;
  parent.add(group);
  return group;
}

// Flat-shaded triangles batched by material within a component. Mirrored panels
// use reversed winding, with separate render batches for glass, decals and lamps.
export function facets(parent, name) {
  const batches = new Map();
  function polygon(mat, points, uv) {
    let batch = batches.get(mat);
    if (!batch) batches.set(mat, batch = { positions: [], uvs: [] });
    for (let i = 1; i < points.length - 1; i++) {
      for (const j of [0, i, i + 1]) {
        batch.positions.push(...points[j]);
        if (uv) batch.uvs.push(...uv[j]);
      }
    }
  }
  function finish() {
    for (const [material, batch] of batches) {
      const geometry = new THREE.BufferGeometry();
      geometry.setAttribute('position', new THREE.Float32BufferAttribute(batch.positions, 3));
      if (batch.uvs.length) geometry.setAttribute('uv', new THREE.Float32BufferAttribute(batch.uvs, 2));
      geometry.computeVertexNormals();
      geometry.computeBoundingSphere();
      const mesh = new THREE.Mesh(geometry, material);
      mesh.name = name + '-' + material.name;
      mesh.castShadow = !material.transparent && !material.polygonOffset;
      mesh.receiveShadow = !material.transparent;
      parent.add(mesh);
    }
  }
  return { polygon, finish };
}

export function drawTexture(width, height, draw) {
  const canvas = document.createElement('canvas');
  canvas.width = width;
  canvas.height = height;
  const context = canvas.getContext('2d');
  draw(context, width, height);
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  texture.anisotropy = 4;
  return { texture, canvas, context };
}

export function material(color, name, roughness = .6, metalness = 0) {
  return new THREE.MeshStandardMaterial({ name, color, roughness, metalness, side: THREE.DoubleSide });
}

export function box(parent, name, size, position, mat) {
  const mesh = new THREE.Mesh(new THREE.BoxGeometry(...size), mat);
  mesh.name = name;
  mesh.position.fromArray(position);
  mesh.castShadow = true;
  parent.add(mesh);
  return mesh;
}

export function link(parent, name, a, b, width, mat, depth = width) {
  const delta = new THREE.Vector3(...b).sub(new THREE.Vector3(...a));
  const mesh = box(parent, name, [width, delta.length(), depth], a.map((v, i) => (v + b[i]) / 2), mat);
  mesh.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), delta.normalize());
  return mesh;
}

export function chamfered(parent, name, width, height, depth, bevel, position, mat) {
  const w = width / 2, h = height / 2;
  const outline = [[-w+bevel,-h],[w-bevel,-h],[w,-h+bevel],[w,h-bevel],[w-bevel,h],[-w+bevel,h],[-w,h-bevel],[-w,-h+bevel]];
  const shape = new THREE.Shape(outline.map(p => new THREE.Vector2(...p)));
  const geometry = new THREE.ExtrudeGeometry(shape, { depth, steps: 1, bevelEnabled: false });
  geometry.translate(0, 0, -depth/2);
  const mesh = new THREE.Mesh(geometry, mat);
  mesh.name = name;
  mesh.position.fromArray(position);
  mesh.castShadow = true;
  parent.add(mesh);
  return mesh;
}

