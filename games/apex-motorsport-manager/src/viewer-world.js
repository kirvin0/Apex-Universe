import * as THREE from '../vendor/three.module.js';
import {trackPose} from './viewer-motion.js';

function material(color, extra = {}) {
  return new THREE.MeshStandardMaterial({color, roughness: .92, ...extra});
}

function mesh(parent, name, geometry, finish) {
  const object = new THREE.Mesh(geometry, finish); object.name = name; parent.add(object); return object;
}

function batch(parent, name, items, geometry, extra = {}) {
  if (!items.length) { geometry.dispose(); return; }
  const object = new THREE.InstancedMesh(geometry, material(0xffffff, extra), items.length);
  object.name = name;
  const pose = new THREE.Object3D(), color = new THREE.Color();
  items.forEach(([x, y, z, w, h, l, yaw, tint], index) => {
    pose.position.set(x, y, z); pose.rotation.set(0, yaw, 0); pose.scale.set(w, h, l); pose.updateMatrix();
    object.setMatrixAt(index, pose.matrix); object.setColorAt(index, color.setHex(tint));
  });
  object.computeBoundingSphere(); parent.add(object); return object;
}

function roadGeometry(coords, edges = [-7, 7], height = 0) {
  const positions = [], indices = [];
  for (let i = 0; i < coords.length; i++) {
    const point = coords[i], before = coords[(i + coords.length - 1) % coords.length], after = coords[(i + 1) % coords.length];
    const dx = after[0] - before[0], dz = after[1] - before[1], length = Math.hypot(dx, dz) || 1;
    for (const offset of edges) positions.push(point[0] - dz / length * offset, height, point[1] + dx / length * offset);
    const a = i * 2, b = ((i + 1) % coords.length) * 2;
    indices.push(a, a + 1, b, a + 1, b + 1, b);
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3)); geometry.setIndex(indices); geometry.computeVertexNormals();
  return geometry;
}

function distanceToRoad(track, x, z) {
  let distance = Infinity;
  for (let i = 0; i < track.coords.length; i++) {
    const a = track.coords[i], b = track.coords[(i + 1) % track.coords.length], dx = b[0] - a[0], dz = b[1] - a[1];
    const t = Math.min(1, Math.max(0, ((x - a[0]) * dx + (z - a[1]) * dz) / (dx * dx + dz * dz || 1)));
    distance = Math.min(distance, Math.hypot(x - a[0] - dx * t, z - a[1] - dz * t));
  }
  return distance;
}

function at(track, distance, lane, y, width, height, length, tint) {
  const pose = trackPose(track, distance, lane);
  return [pose.x, y, pose.z, width, height, length, pose.heading, tint];
}

function raceFurniture(group, track, alpine, coastal) {
  const curbs = [], barriers = [], furniture = [], checkers = [], tents = [];
  for (let i = 0; i < track.coords.length; i++) {
    const segment = track.segments[i], start = segment.start, length = segment.length;
    const next = track.segments[(i + 1) % track.segments.length];
    for (const side of [-1, 1]) {
      for (let offset = 5; offset < length - 3; offset += 13) {
        barriers.push(at(track, start + offset, side * 12.8, .47, .34, .95, Math.min(12.6, length - offset), coastal ? 0xc7c5b6 : 0xb7bcb3));
      }
      if (segment.angle > .24 || next.angle > .24) {
        for (let offset = 1; offset < length - 1; offset += 2.6) {
          if (offset > 19 && offset < length - 19) continue;
          curbs.push(at(track, start + offset, side * 7.55, .055, 1.02, .10, 2.5, Math.floor(offset / 2.6) % 2 ? 0xd4d3c5 : 0x985447));
        }
      }
    }
  }
  for (let row = 0; row < 2; row++) for (let column = 0; column < 10; column++) {
    checkers.push(at(track, 1 + row * .65, -6.3 + column * 1.4, .04, 1.4, .025, .65, (row + column) % 2 ? 0xdddccf : 0x343b3b));
  }
  const pitLength = Math.min(135, track.segments[0].length - 15);
  const pit = mesh(group, 'pit-lane', new THREE.BoxGeometry(5, .045, pitLength), material(coastal ? 0x666b67 : 0x626962));
  const pitPose = trackPose(track, 5 + pitLength / 2, 9.5);
  pit.position.set(pitPose.x, -.006, pitPose.z); pit.rotation.y = pitPose.heading;
  for (let i = 0; i < 6; i++) {
    const distance = 26 + i * 16;
    furniture.push(at(track, distance, 19.5, 2.1, 8, 4.2, 13.8, coastal ? 0xb0ac98 : alpine ? 0xa49b87 : 0xaeb6a4));
    furniture.push(at(track, distance, 19.5, 4.35, 8.5, .3, 14.3, coastal ? 0x777b72 : 0x737f75));
    furniture.push(at(track, distance, 15.43, 1.6, .12, 2.8, 10.4, 0x434f4b));
  }
  // Terraced stands and a thin canopy face the start straight without billboard clutter.
  for (let tier = 0; tier < 4; tier++) furniture.push(at(track, 76, -22 - tier * 2, .4 + tier * .6, 2, .8 + tier * 1.2, 38, tier % 2 ? 0x7b8780 : 0x9eaaa0));
  furniture.push(at(track, 76, -25, 4.7, 11, .22, 40, 0xbac1b2));
  for (const distance of [58, 94]) furniture.push(at(track, distance, -29.6, 2.4, .24, 4.8, .24, 0x6b7770));
  for (const side of [-1, 1]) furniture.push(at(track, 7, side * 9.4, 3.1, .32, 6.2, .32, 0x7e8983));
  furniture.push(at(track, 7, 0, 6.12, 19.2, .45, .5, 0x7e8983));
  if (!coastal && !alpine) for (const distance of [33, 57, 81, 105]) {
    furniture.push(at(track, distance, 33, 1.5, 6.8, 3, 6.8, 0xd0cbb6));
    tents.push(at(track, distance, 33, 3.75, 5.2, 1.5, 5.2, distance % 3 ? 0x9ba99b : 0xb5ad91));
  }
  batch(group, 'circuit-curbs', curbs, new THREE.BoxGeometry(1, 1, 1));
  batch(group, 'circuit-barriers', barriers, new THREE.BoxGeometry(1, 1, 1));
  batch(group, 'start-finish-checkers', checkers, new THREE.BoxGeometry(1, 1, 1));
  batch(group, alpine ? 'sierra-paddock' : coastal ? 'port-paddock' : 'park-paddock', furniture, new THREE.BoxGeometry(1, 1, 1));
  batch(group, 'park-canopies', tents, new THREE.ConeGeometry(1, 1, 4));
}

function vegetation(group, track, alpine, coastal) {
  const trunks = [], crowns = [], rocks = [];
  for (let i = 0; i < track.segments.length; i++) {
    const segment = track.segments[i];
    for (let offset = 16; offset < segment.length; offset += coastal ? 67 : 29) {
      const seed = i * 31 + Math.floor(offset), side = seed % 3 ? 1 : -1;
      const pose = trackPose(track, segment.start + offset, side * (30 + seed % 33));
      if (distanceToRoad(track, pose.x, pose.z) < 23 || (i === 0 && offset < 135)) continue;
      if (coastal && pose.z > 225) continue;
      const height = alpine ? 8 + seed % 6 : coastal ? 5 + seed % 3 : 5.5 + (seed % 8) * .35;
      trunks.push([pose.x, 1.45, pose.z, .44, 2.9, .44, 0, 0x6d6651]);
      crowns.push([pose.x, 2 + height / 2, pose.z, alpine ? height * .34 : height * .53, height, alpine ? height * .34 : height * .53, seed, alpine ? [0x3f5d4b, 0x526c53, 0x465c4b][seed % 3] : [0x75835c, 0x687f5a, 0x7f8e61][seed % 3]]);
      if (alpine && seed % 2) rocks.push([pose.x + 5, .7, pose.z - 3, 2.4 + seed % 3, 1.5 + seed % 2, 2, seed, 0x8c8a79]);
    }
  }
  batch(group, 'tree-trunks', trunks, new THREE.BoxGeometry(1, 1, 1));
  batch(group, alpine ? 'sierra-evergreens' : coastal ? 'port-trees' : 'park-deciduous', crowns, alpine ? new THREE.ConeGeometry(1, 1, 7) : new THREE.IcosahedronGeometry(.72, 1));
  batch(group, 'sierra-stone', rocks, new THREE.IcosahedronGeometry(1, 0));
}

function mountains(group, bounds) {
  const rock = [], snow = [];
  for (let i = 0; i < 15; i++) {
    const angle = i * Math.PI * 2 / 15, width = 90 + i * 13 % 55, height = 65 + i * 19 % 69;
    const x = bounds.cx + Math.cos(angle) * (bounds.width / 2 + 190), z = bounds.cz + Math.sin(angle) * (bounds.depth / 2 + 190);
    rock.push([x, height / 2 - 3, z, width, height, width * .84, angle, [0x8b8e80, 0x999a89, 0x818979][i % 3]]);
    if (height > 93) snow.push([x, height * .86 - 3, z, width * .28, height * .28, width * .84 * .28, angle, 0xd1d0bc]);
  }
  batch(group, 'sierra-mountains', rock, new THREE.ConeGeometry(1, 1, 7), {flatShading: true});
  batch(group, 'sierra-high-stone', snow, new THREE.ConeGeometry(1, 1, 7), {flatShading: true});
}

function harbor(group, bounds) {
  const water = mesh(group, 'port-water', new THREE.PlaneGeometry(2100, 950), material(0x5b8587, {roughness: .48, metalness: .16}));
  water.rotation.x = -Math.PI / 2; water.position.set(bounds.cx, -.21, bounds.maxZ + 40 + 475);
  const quay = mesh(group, 'port-quay', new THREE.BoxGeometry(bounds.width + 130, .2, 28), material(0xaaa58f));
  quay.position.set(bounds.cx, -.18, bounds.maxZ + 29);
  const cranes = [], containers = [], buildings = [], boats = [];
  for (let i = 0; i < 5; i++) {
    const x = bounds.minX + 115 + i * 165, z = bounds.maxZ + 29;
    cranes.push([x, 9.5, z, .65, 19, .65, 0, 0x9f8b57], [x, 18.8, z + 11, .65, .55, 28, 0, 0x9f8b57], [x, 15, z + 24, .1, 7, .1, 0, 0x676d61]);
    for (let j = 0; j < 5; j++) containers.push([x + 14 + j * 6.4, 1.4, z - 4, 6, 2.8, 2.8, Math.PI / 2, [0x956f59, 0x728b7c, 0x737f86][(i + j) % 3]]);
  }
  for (let i = 0; i < 13; i++) {
    const x = bounds.minX + 22 + i * 76, height = 7 + i * 7 % 12, z = bounds.minZ - 51 - i % 3 * 7;
    buildings.push([x, height / 2, z, 48 + i % 3 * 8, height, 24, 0, [0xb0a993, 0x8d9b98, 0xa4917d][i % 3]]);
    buildings.push([x, height + .35, z, 49 + i % 3 * 8, .7, 25, 0, 0x6e7b77]);
  }
  for (let i = 0; i < 3; i++) {
    const x = bounds.minX + 145 + i * 285, z = bounds.maxZ + 85 + i % 2 * 65;
    boats.push([x, 1.2, z, 15, 3, 62, Math.PI / 2, 0x465d61], [x - 17, 4.1, z, 12.5, 4, 14, Math.PI / 2, 0xc2c2af]);
  }
  batch(group, 'port-cranes', cranes, new THREE.BoxGeometry(1, 1, 1));
  batch(group, 'port-containers', containers, new THREE.BoxGeometry(1, 1, 1));
  batch(group, 'port-warehouses', buildings, new THREE.BoxGeometry(1, 1, 1));
  batch(group, 'port-moored-ships', boats, new THREE.BoxGeometry(1, 1, 1));
}

/** Static context uses original circuit X/Z coordinates and a handful of instanced scenery draws. */
export function createCircuitContext(track) {
  const group = new THREE.Group(); group.name = 'manager-circuit-context';
  const alpine = track.id === 'sierra-alta', coastal = track.id === 'port-aurora';
  const xs = track.coords.map(point => point[0]), zs = track.coords.map(point => point[1]);
  const bounds = {minX: Math.min(...xs), maxX: Math.max(...xs), minZ: Math.min(...zs), maxZ: Math.max(...zs)};
  Object.assign(bounds, {cx: (bounds.minX + bounds.maxX) / 2, cz: (bounds.minZ + bounds.maxZ) / 2, width: bounds.maxX - bounds.minX, depth: bounds.maxZ - bounds.minZ});
  const groundColor = alpine ? 0x96917b : coastal ? 0x9b9e8a : 0x778a64;
  group.userData.environment = {sky: alpine ? 0xd9ded4 : coastal ? 0xd5e1df : 0xd9e3d8, fog: alpine ? 0xc8cec1 : coastal ? 0xc3d5d0 : 0xc7d3c1};
  const ground = mesh(group, 'circuit-ground', new THREE.PlaneGeometry(2500, 2500), material(groundColor));
  ground.rotation.x = -Math.PI / 2; ground.position.y = -.3;
  mesh(group, 'circuit-shoulder', roadGeometry(track.coords, [-8.7, 8.7], -.055), material(alpine ? 0xb6ad92 : coastal ? 0xb4b19b : 0x989d7b, {side: THREE.DoubleSide}));
  mesh(group, 'circuit-asphalt', roadGeometry(track.coords), material(0x444d4e, {side: THREE.DoubleSide}));
  const paint = new THREE.MeshBasicMaterial({color: 0xd8d9c8, side: THREE.DoubleSide});
  for (const side of [-1, 1]) mesh(group, 'circuit-edge-line', roadGeometry(track.coords, [6.62 * side, 6.79 * side], .026), paint);
  raceFurniture(group, track, alpine, coastal); vegetation(group, track, alpine, coastal);
  if (alpine) mountains(group, bounds);
  if (coastal) harbor(group, bounds);
  group.updateMatrixWorld(true);
  group.traverse(node => { node.matrixAutoUpdate = false; });
  group.matrixWorldAutoUpdate = false;
  return group;
}
