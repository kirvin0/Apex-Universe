import * as THREE from '../vendor/three.module.js';
import { clamp, rand } from './utils.js';
import { prepareStaticWorld } from './renderprep.js';
import {
  asphaltTexture, asphaltRoughnessTexture, asphaltNormalTexture, grassGroundMaps, grassTexture, gravelTexture, kerbTexture,
  checkerTexture, edgePaintTexture, wallTexture, distanceBoardTexture,
} from './textures.js';

const GROUND_Y = -25;
const highTier = (quality) => quality === 'high' || quality === 'cinematic';
const SKIRT_DROP = [0.002, 0.035, 0.11, 0.3, 0.63, 1];

function skirtOffsets(track) {
  const apron = track.apron;
  return [apron + 0.1, Math.max(apron + 6.4, 19), Math.max(apron + 16, 30),
    Math.max(apron + 32, 46), Math.max(apron + 54, 68), Math.max(apron + 80, 100)];
}

function skirtDrop(a, track) {
  const offsets = skirtOffsets(track);
  if (a >= offsets[offsets.length - 1]) return 1;
  let k = 0;
  while (k < offsets.length - 2 && a > offsets[k + 1]) k++;
  const t = clamp((a - offsets[k]) / (offsets[k + 1] - offsets[k]), 0, 1);
  return SKIRT_DROP[k] + t * (SKIRT_DROP[k + 1] - SKIRT_DROP[k]);
}

/** Ground level on the bank at lateral distance `off` from the racing line at sample `i`. */
function besideY(track, i, off) {
  if (track.theme === 'harbor') return track.py[i] - 0.18;
  const total = Math.max(4, track.py[i] - GROUND_Y);
  return track.py[i] - skirtDrop(Math.abs(off), track) * total;
}

function ribbonGeometry(track, rails, yFn, uvFn, skipFn, colFn, stride = 1) {
  const n = track.n;
  const samples = Math.max(1, Math.floor(stride));
  const renderN = track.mode === 'drag'
    ? Math.min(Math.ceil(n / samples), Math.floor(track.renderLength / (track.ds * samples)) + 1)
    : Math.ceil(n / samples);
  const openEnd = track.mode === 'drag';
  const sourceAt = (i) => Math.min(i * samples, n - 1);
  const R = rails.length;
  const pos = new Float32Array(renderN * R * 3);
  const uv = new Float32Array(renderN * R * 2);
  const col = colFn ? new Float32Array(renderN * R * 3) : null;
  for (let i = 0; i < renderN; i++) {
    const source = sourceAt(i);
    for (let k = 0; k < R; k++) {
      const o = rails[k];
      const v = i * R + k;
      pos[v * 3 + 0] = track.px[source] + track.rx[source] * o;
      pos[v * 3 + 1] = yFn(o, source, track);
      pos[v * 3 + 2] = track.pz[source] + track.rz[source] * o;
      const uvc = uvFn(o, source, track);
      uv[v * 2 + 0] = uvc[0];
      uv[v * 2 + 1] = uvc[1];
      if (col) {
        const cc = colFn(o, source, track);
        col[v * 3 + 0] = cc[0];
        col[v * 3 + 1] = cc[1];
        col[v * 3 + 2] = cc[2];
      }
    }
  }
  const idx = [];
  for (let i = 0; i < renderN; i++) {
    if (openEnd && i === renderN - 1) continue;
    const i2 = openEnd ? i + 1 : (i + 1) % renderN;
    if (skipFn && skipFn(sourceAt(i))) continue;
    for (let k = 0; k < R - 1; k++) {
      const a = i * R + k;
      const b = i * R + k + 1;
      const c = i2 * R + k + 1;
      const d = i2 * R + k;
      idx.push(a, b, c, a, c, d);
    }
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  g.setAttribute('uv', new THREE.BufferAttribute(uv, 2));
  if (col) g.setAttribute('color', new THREE.BufferAttribute(col, 3));
  g.setIndex(idx);
  g.computeVertexNormals();
  return g;
}

function verticalWall(track, offset, height, bottomFn, side, stride = 1, uvMeters = 42) {
  const n = track.n;
  const samples = Math.max(1, Math.floor(stride));
  const renderN = track.mode === 'drag'
    ? Math.min(Math.ceil(n / samples), Math.floor(track.renderLength / (track.ds * samples)) + 1)
    : Math.ceil(n / samples);
  const openEnd = track.mode === 'drag';
  const sourceAt = (i) => Math.min(i * samples, n - 1);
  const pos = new Float32Array(renderN * 2 * 3);
  const uv = new Float32Array(renderN * 2 * 2);
  // Which way the artwork has to run is a property of the side, not of the corner: the barrier the
  // driver reads is the one on the outside of the turn they are in, and that alternates with hand.
  const uSign = side > 0 ? -1 : 1;
  for (let i = 0; i < renderN; i++) {
    const source = sourceAt(i);
    const x = track.px[source] + track.rx[source] * offset;
    const z = track.pz[source] + track.rz[source] * offset;
    const y0 = bottomFn(source);
    const a = i * 2;
    const b = a + 1;
    pos[a * 3 + 0] = x; pos[a * 3 + 1] = y0; pos[a * 3 + 2] = z;
    pos[b * 3 + 0] = x; pos[b * 3 + 1] = y0 + height; pos[b * 3 + 2] = z;
    const s = (source * track.ds * uSign) / uvMeters;
    uv[a * 2 + 0] = s; uv[a * 2 + 1] = 0;
    uv[b * 2 + 0] = s; uv[b * 2 + 1] = 1;
  }
  const idx = [];
  for (let i = 0; i < renderN; i++) {
    if (openEnd && i === renderN - 1) continue;
    const i2 = openEnd ? i + 1 : (i + 1) % renderN;
    if (uSign < 0) idx.push(i2 * 2, i * 2, i * 2 + 1, i2 * 2, i * 2 + 1, i2 * 2 + 1);
    else idx.push(i * 2, i2 * 2, i2 * 2 + 1, i * 2, i2 * 2 + 1, i * 2 + 1);
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  g.setAttribute('uv', new THREE.BufferAttribute(uv, 2));
  g.setIndex(idx);
  g.computeVertexNormals();
  return g;
}

/**
 * The tarmac tile is shared by the whole circuit, so anything that varies along the lap has to be
 * carried by vertex colours: rubber laid down by thousands of laps, dirt creeping in from the
 * edges, and the slow tonal drift of a surface that has been patched and resurfaced over the years.
 */
function asphaltColor(track, o, i) {
  const hw = track.halfWidth;
  const d = o - track.lineOffset[i];
  const s = i * track.ds;
  const twin = Math.exp(-((d - 1.05) ** 2) / 0.72) + Math.exp(-((d + 1.05) ** 2) / 0.72);
  const band = Math.exp(-(d * d) / 10);
  const corner = clamp(1 - track.radius[i] / 340, 0.08, 1);
  const wear = 0.7 + 0.3 * (terrainNoise(s / 13 + 18.2, d * 0.72 - 4.7) * 0.5 + 0.5);
  // The racing line should read as polished rubber, not a pair of black painted stripes. Keep the
  // broad line and twin wheel paths visible while leaving enough base asphalt albedo to retain
  // surface grain and colour under the sun.
  const rubber = clamp((twin * 0.8 + band * 0.21) * (0.38 + 0.62 * corner) * wear, 0, 0.9);
  const edge = clamp((Math.abs(o) - hw * 0.68) / (hw * 0.32), 0, 1);
  const aggregate = terrainNoise(s / 17 + 51.6, o / 2.2 - 7.4) * 0.07
    + terrainNoise(s / 5.5 - 13.8, o / 0.82 + 2.1) * 0.03;
  const resurfacing = terrainNoise(s / 43 + 12.6, o / 6.8 - 3.9) * 0.05;
  const tone = 1
    + 0.03 * Math.sin(s * 0.019)
    + 0.022 * Math.sin(s * 0.0131 + 2.1)
    + 0.018 * Math.sin(s * 0.0047 + 0.7)
    + aggregate + resurfacing;
  const k = (1 - 0.64 * rubber - 0.15 * edge * edge) * tone;
  return [k * (1 + 0.07 * edge), k, k * (1 - 0.06 * edge)];
}

/** Subtle twin rubber deposits make the preferred line readable at speed on desktop high tiers. */
function racingRubberGeometry(track) {
  const halfWidth = 0.105;
  const tireOffsets = [-0.82, 0.82];
  const positions = new Float32Array(track.n * tireOffsets.length * 2 * 3);
  const colors = new Float32Array(positions.length);
  const indices = [];
  for (let tire = 0; tire < tireOffsets.length; tire++) {
    for (let i = 0; i < track.n; i++) {
      const s = i * track.ds;
      const center = track.lineOffset[i] + tireOffsets[tire];
      const grain = 0.72 + 0.22 * (terrainNoise(s / 17 + tire * 8.7, center * 1.8) * 0.5 + 0.5);
      const base = (tire * track.n + i) * 2;
      for (let side = 0; side < 2; side++) {
        const o = center + (side ? halfWidth : -halfWidth);
        const p = base + side;
        const v = clamp(1 - (o / track.halfWidth) ** 2, 0, 1);
        positions[p * 3] = track.px[i] + track.rx[i] * o;
        positions[p * 3 + 1] = track.py[i] + 0.028 + track.crown * v;
        positions[p * 3 + 2] = track.pz[i] + track.rz[i] * o;
        colors[p * 3] = grain;
        colors[p * 3 + 1] = grain;
        colors[p * 3 + 2] = grain;
      }
      const next = (i + 1) % track.n;
      const a = base;
      const b = base + 1;
      const c = (tire * track.n + next) * 2;
      const d = c + 1;
      indices.push(a, b, d, a, d, c);
    }
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.BufferAttribute(positions, 3));
  geometry.setAttribute('color', new THREE.BufferAttribute(colors, 3));
  geometry.setIndex(indices);
  geometry.computeVertexNormals();
  return geometry;
}

function apronColor(track, o, i) {
  const inner = track.halfWidth + track.kerbWidth;
  const t = clamp((Math.abs(o) - inner) / 3.2, 0, 1);
  const s = i * track.ds;
  const k = (0.74 + 0.26 * t) * (1 + 0.05 * Math.sin(s * 0.014 + 0.4));
  return [k * (1 + 0.06 * (1 - t)), k, k * (1 - 0.05 * (1 - t))];
}

function fieldColor(track, o, i) {
  if (track.theme === 'harbor') return [0.57, 0.61, 0.63];
  if (track.theme === 'mountain') {
    const k = 0.76 + 0.14 * Math.sin(i * 0.027 + o * 0.13);
    return [k, k * 0.88, k * 0.69];
  }
  const a = Math.abs(o);
  const t = clamp((a - track.apron) / 11, 0, 1);
  const s = i * track.ds;
  // a field is never one colour. The wobble in `o` breaks the rings up along the width so the
  // blotches do not stack into the concentric target a pure along-track sine always makes.
  const blot = 0.5 + 0.5 * Math.sin(s * 0.019 + Math.sin(o * 0.083) * 2.4);
  const dry = clamp(0.55 * blot + 0.45 * Math.sin(s * 0.0061 + o * 0.047) + 0.2, 0, 1);
  const k = (0.86 + 0.16 * t) * (0.9 + 0.2 * blot)
    * (1 + 0.07 * Math.sin(s * 0.011 + 1.3) + 0.05 * Math.sin(s * 0.0043));
  return [
    // Pull red and blue out of the old pale yellow-green field. Green now owns the mid-tone,
    // while dry patches stay olive instead of bleaching into the same lime band as the hills.
    k * (0.88 + 0.08 * (1 - t) + 0.08 * dry),
    k * (0.96 + 0.04 * dry),
    k * (0.72 + 0.06 * (1 - t) - 0.04 * dry),
  ];
}

function terrainHash(x, z) {
  let h = (Math.imul(x | 0, 374761393) + Math.imul(z | 0, 668265263) + 1442695041) | 0;
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  h ^= h >>> 16;
  return ((h >>> 0) / 4294967295) * 2 - 1;
}

function terrainNoise(x, z) {
  const ix = Math.floor(x);
  const iz = Math.floor(z);
  const fx0 = x - ix;
  const fz0 = z - iz;
  const fx = fx0 * fx0 * (3 - 2 * fx0);
  const fz = fz0 * fz0 * (3 - 2 * fz0);
  const a = terrainHash(ix, iz) * (1 - fx) + terrainHash(ix + 1, iz) * fx;
  const b = terrainHash(ix, iz + 1) * (1 - fx) + terrainHash(ix + 1, iz + 1) * fx;
  return a * (1 - fz) + b * fz;
}

function smoothstep(a, b, x) {
  const t = clamp((x - a) / (b - a), 0, 1);
  return t * t * (3 - 2 * t);
}

/** A rolling, track-shaped infield replaces the flat green plate behind the circuit. The first
 *  100 m stays level with the terrain skirt, then the surface rises into broad, seeded ridges.
 *  A sparse centreline lookup keeps the one-time mesh build bounded even on phones. */
function rollingTerrain(track, quality, mobile) {
  // The infield spans three kilometres. A 16 m grid left visible polygon facets in the hills even
  // on desktop; spend the static vertex budget here, where the silhouette occupies half the view.
  // Phones keep their compact mesh because its far-field triangles collapse to sub-pixel detail.
  const segments = mobile ? 76 : quality === 'low' ? 80 : quality === 'medium' ? 144
    : quality === 'high' ? 288 : 352;
  const halfSize = 1500;
  // grassGroundMaps authors its own 300x tiling for a 10 m turf patch. Keep these terrain UVs at
  // 0..1 across the 3 km field: multiplying them again by the former quality-tier repeat caused
  // over 7,000 tiny tiles, which mipmapped into a flat green wash at race-camera distance.
  const turfRepeat = 1;
  const bounds = track.bounds;
  const anchors = [];
  const anchorStride = Math.max(1, Math.round(24 / track.ds));
  for (let i = 0; i < track.n; i += anchorStride) anchors.push([track.px[i], track.pz[i]]);

  const row = segments + 1;
  const count = row * row;
  const positions = new Float32Array(count * 3);
  const colors = new Float32Array(count * 3);
  const uvs = new Float32Array(count * 2);
  const index = [];
  const vertexColor = new THREE.Color();
  let v = 0;
  for (let z = 0; z <= segments; z++) {
    const worldZ = bounds.cz - halfSize + (z / segments) * halfSize * 2;
    for (let x = 0; x <= segments; x++, v++) {
      const worldX = bounds.cx - halfSize + (x / segments) * halfSize * 2;
      let distanceSq = Infinity;
      for (let a = 0; a < anchors.length; a++) {
        const dx = worldX - anchors[a][0];
        const dz = worldZ - anchors[a][1];
        const d2 = dx * dx + dz * dz;
        if (d2 < distanceSq) distanceSq = d2;
      }
      const distance = Math.sqrt(distanceSq);
      const riseNear = smoothstep(115, 430, distance) * 16;
      const riseFar = smoothstep(430, 1320, distance) * 23;
      const blend = smoothstep(92, 260, distance);
      const broad = terrainNoise(worldX / 210 + 37.4, worldZ / 210 - 18.2);
      const medium = terrainNoise(worldX / 82 - 11.7, worldZ / 82 + 29.3);
      const fine = terrainNoise(worldX / 34 + 3.1, worldZ / 34 + 8.8);
      const y = GROUND_Y + riseNear + riseFar
        + blend * (broad * (2.2 + distance / 170) + medium * 3.2 + fine * 0.7);
      positions[v * 3] = worldX;
      positions[v * 3 + 1] = y;
      positions[v * 3 + 2] = worldZ;
      uvs[v * 2] = ((worldX - bounds.cx + halfSize) / (halfSize * 2)) * turfRepeat;
      uvs[v * 2 + 1] = ((worldZ - bounds.cz + halfSize) / (halfSize * 2)) * turfRepeat;

      const patch = clamp(0.5 + broad * 0.22 + medium * 0.18 + fine * 0.1, 0, 1);
      const altitude = clamp((y - GROUND_Y) / 45, 0, 1);
      const dry = clamp(patch * 0.7 + altitude * 0.32, 0, 1);
      // Keep the sunlit infield in a natural olive/forest range. Near-white green vertex tint was
      // pushing the whole valley toward lime once the HDR sky and directional light were combined.
      vertexColor.setRGB(
        0.54 + dry * 0.06,
        0.57 - dry * 0.03,
        0.42 + dry * 0.03
      );
      colors[v * 3] = vertexColor.r;
      colors[v * 3 + 1] = vertexColor.g;
      colors[v * 3 + 2] = vertexColor.b;
    }
  }
  for (let z = 0; z < segments; z++) {
    for (let x = 0; x < segments; x++) {
      const a = z * row + x;
      const b = a + row;
      index.push(a, b, a + 1, a + 1, b, b + 1);
    }
  }

  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.BufferAttribute(positions, 3));
  geometry.setAttribute('uv', new THREE.BufferAttribute(uvs, 2));
  geometry.setAttribute('color', new THREE.BufferAttribute(colors, 3));
  geometry.setIndex(index);
  geometry.computeVertexNormals();
  return geometry;
}

// Cull the three-kilometre infield by area while retaining the original vertices,
 // border normals and colour on both sides of every tile.
function addTerrainTiles(root, source, material, receiveShadow) {
  const row = Math.round(Math.sqrt(source.attributes.position.count));
  const cells = row - 1;
  for (let z = 0; z < cells; z += 64) {
    for (let x = 0; x < cells; x += 64) {
      const width = Math.min(64, cells - x) + 1;
      const height = Math.min(64, cells - z) + 1;
      const tile = new THREE.BufferGeometry();
      for (const [name, attribute] of Object.entries(source.attributes)) {
        const size = attribute.itemSize;
        const data = new Float32Array(width * height * size);
        for (let j = 0; j < height; j++) {
          const from = ((z + j) * row + x) * size;
          data.set(attribute.array.subarray(from, from + width * size), j * width * size);
        }
        tile.setAttribute(name, new THREE.BufferAttribute(data, size));
      }
      const indices = [];
      for (let j = 0; j < height - 1; j++) for (let i = 0; i < width - 1; i++) {
        const a = j * width + i, b = a + width;
        indices.push(a, b, a + 1, a + 1, b, b + 1);
      }
      tile.setIndex(indices);
      tile.computeBoundingSphere();
      const patch = new THREE.Mesh(tile, material);
      patch.name = 'infield-terrain-tile';
      patch.receiveShadow = receiveShadow;
      root.add(patch);
    }
  }
  source.dispose();
}

function rollingTerrainHeight(track, worldX, worldZ, anchors) {
  let distanceSq = Infinity;
  for (const [x, z] of anchors) {
    const dx = worldX - x;
    const dz = worldZ - z;
    distanceSq = Math.min(distanceSq, dx * dx + dz * dz);
  }
  const distance = Math.sqrt(distanceSq);
  const riseNear = smoothstep(115, 430, distance) * 16;
  const riseFar = smoothstep(430, 1320, distance) * 23;
  const blend = smoothstep(92, 260, distance);
  const broad = terrainNoise(worldX / 210 + 37.4, worldZ / 210 - 18.2);
  const medium = terrainNoise(worldX / 82 - 11.7, worldZ / 82 + 29.3);
  const fine = terrainNoise(worldX / 34 + 3.1, worldZ / 34 + 8.8);
  return GROUND_Y + riseNear + riseFar
    + blend * (broad * (2.2 + distance / 170) + medium * 3.2 + fine * 0.7);
}

function mesh(geo, mat, { receive = true, cast = false } = {}) {
  const m = new THREE.Mesh(geo, mat);
  m.receiveShadow = receive;
  m.castShadow = cast;
  return m;
}

/** Put a group beside the circuit: its local +Z runs with the track, its local +X points away
 *  from the tarmac, so authoring "outward" always means outward no matter which side it sits on. */
function placeBesideTrack(g, frame, off, yDrop = 0) {
  g.position.set(frame.x + frame.rx * off, frame.y + yDrop, frame.z + frame.rz * off);
  g.rotation.y = Math.atan2(frame.tx, frame.tz) + (off > 0 ? Math.PI : 0);
  return g;
}

/** One InstancedMesh per part of a tree: three.js has no geometry merger in the vendored build,
 *  and a handful of instanced parts is cheaper than one merged mesh per species anyway. */
function instancedParts(geo, mat, list, xform, colour, cast) {
  const m = new THREE.InstancedMesh(geo, mat, Math.max(1, list.length));
  const d = new THREE.Object3D();
  const c = new THREE.Color();
  list.forEach((t, i) => {
    xform(d, t);
    d.updateMatrix();
    m.setMatrixAt(i, d.matrix);
    if (colour) m.setColorAt(i, colour(c, t));
  });
  m.count = list.length;
  m.instanceMatrix.needsUpdate = true;
  if (m.instanceColor) m.instanceColor.needsUpdate = true;
  m.castShadow = cast && list.length > 0;
  return m;
}

/** Keep long-course foliage in spatially bounded batches so the renderer can frustum-cull it. */
function trackInstanceChunks(list, track, maxChunkMeters = 520) {
  const count = Math.max(1, Math.ceil(track.length / maxChunkMeters));
  const chunks = Array.from({ length: count }, () => []);
  for (const item of list) {
    const sample = Number.isFinite(item.i) ? item.i : 0;
    const chunk = Math.min(count - 1, Math.floor(sample / track.n * count));
    chunks[chunk].push(item);
  }
  return chunks;
}

let catchFenceTextureCache = null;

/** Fine galvanized catch-netting gives the circuit a believable scale cue above the concrete
 *  walls. The alpha-tested canvas is shared and the supports are instanced in bounded chunks. */
function catchFenceTexture() {
  if (catchFenceTextureCache) return catchFenceTextureCache;
  const size = 256;
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = size;
  const ctx = canvas.getContext('2d');
  ctx.clearRect(0, 0, size, size);
  ctx.strokeStyle = 'rgba(150, 165, 174, 0.8)';
  ctx.lineWidth = 1.35;
  // A pair of opposing diagonals reads as diamond mesh from the chase camera. Repeating the
  // texture every few metres keeps the wire size stable around the full track.
  const spacing = 16;
  for (let start = -size; start < size * 2; start += spacing) {
    ctx.beginPath(); ctx.moveTo(start, 0); ctx.lineTo(start + size, size); ctx.stroke();
    ctx.beginPath(); ctx.moveTo(start, 0); ctx.lineTo(start - size, size); ctx.stroke();
  }
  const texture = new THREE.CanvasTexture(canvas);
  texture.wrapS = texture.wrapT = THREE.RepeatWrapping;
  texture.repeat.set(1, 1.8);
  texture.colorSpace = THREE.SRGBColorSpace;
  texture.anisotropy = 4;
  texture.userData.apexShared = true;
  catchFenceTextureCache = texture;
  return texture;
}

function addCatchFences(group, track, quality, mobile) {
  if (quality === 'low') return;
  const height = mobile ? 1.9 : quality === 'cinematic' ? 3.2 : 2.7;
  const fenceMap = catchFenceTexture();
  const netMaterial = new THREE.MeshStandardMaterial({
    map: fenceMap,
    color: 0xb3bdc4,
    roughness: 0.78,
    metalness: 0.24,
    transparent: true,
    alphaTest: 0.22,
    side: THREE.DoubleSide,
    forceSinglePass: true,
    depthWrite: true,
  });
  const railMaterial = new THREE.MeshStandardMaterial({
    color: 0x78848b, roughness: 0.68, metalness: 0.42, side: THREE.DoubleSide,
  });
  const postMaterial = new THREE.MeshStandardMaterial({
    color: 0x697780, roughness: 0.7, metalness: 0.38,
  });
  const postGeometry = new THREE.BoxGeometry(0.075, 1, 0.09);
  const postStride = Math.max(1, Math.round((mobile ? 8 : 6) / track.ds));
  const postSites = [];
  for (let i = 0; i < track.n; i += postStride) {
    for (const side of [1, -1]) postSites.push({ i, side });
  }
  const postXform = new THREE.Object3D();
  const offset = track.apron;

  for (const side of [1, -1]) {
    const wallOffset = side * offset;
    const base = (i) => track.py[i] + track.wallHeight - 0.025;
    const panel = mesh(
      verticalWall(track, wallOffset, height, base, side, quality === 'medium' ? 2 : 1, 1.5),
      netMaterial,
      { receive: false, cast: false },
    );
    panel.name = `catch-fence-net-${side}`;
    group.add(panel);

    // The three longitudinal rails sit just proud of the mesh so they catch a thin highlight.
    for (const level of [0.05, height * 0.55, height - 0.05]) {
      const rail = mesh(
        verticalWall(track, wallOffset + side * 0.035, 0.055,
          (i) => base(i) + level - 0.0275, side, quality === 'medium' ? 2 : 1, 1.5),
        railMaterial,
        { receive: false, cast: false },
      );
      rail.name = `catch-fence-rail-${side}`;
      group.add(rail);
    }
  }

  const chunks = trackInstanceChunks(postSites, track);
  for (const chunk of chunks) {
    if (!chunk.length) continue;
    const posts = new THREE.InstancedMesh(postGeometry, postMaterial, chunk.length);
    for (let index = 0; index < chunk.length; index++) {
      const site = chunk[index];
      const sideOffset = site.side * offset;
      const x = track.px[site.i] + track.rx[site.i] * sideOffset;
      const z = track.pz[site.i] + track.rz[site.i] * sideOffset;
      const y = track.py[site.i] + track.wallHeight;
      postXform.position.set(x, y + height * 0.5, z);
      postXform.rotation.set(0, Math.atan2(track.tx[site.i], track.tz[site.i]), 0);
      postXform.scale.set(1, height, 1);
      postXform.updateMatrix();
      posts.setMatrixAt(index, postXform.matrix);
    }
    posts.instanceMatrix.needsUpdate = true;
    posts.name = 'catch-fence-supports';
    posts.castShadow = false;
    posts.receiveShadow = false;
    group.add(posts);
  }
}

const PINE = [
  { r: 0.19, rt: 0.34, h: 2.8, y: 1.4, kind: 'trunk' },
  // One continuous crown avoids the four obvious toy-like tiers. The bough geometry below has
  // its own irregular branch whorls, while the tapered silhouette remains cheaper to instance.
  { cone: 2.25, h: 9.25, y: 4.68, kind: 'leaf' },
];
const OAK = [
  { r: 0.22, rt: 0.42, h: 3.8, y: 1.9, kind: 'trunk' },
  { blob: 2.0, y: 4.9, sy: 0.86, kind: 'leaf' },
  { blob: 1.45, x: 1.25, z: 0.35, y: 5.9, kind: 'leaf' },
  { blob: 1.3, x: -1.05, z: -0.75, y: 5.5, kind: 'leaf' },
  { blob: 1.1, x: 0.2, z: -1.3, y: 6.3, kind: 'leaf' },
];

function partGeometry(p, quality) {
  const radial = quality === 'cinematic' ? 48 : quality === 'high' ? 32 : quality === 'medium' ? 22 : 12;
  if (p.cone) return coniferBoughGeometry(p.cone, p.h, quality);
  if (p.blob) {
    const seed = p.seed ?? (p.y + (p.x || 0) * 3 + (p.z || 0) * 5);
    return canopyGeometry(p.blob, quality, seed);
  }
  return new THREE.CylinderGeometry(p.r, p.rt, p.h,
    quality === 'cinematic' ? 24 : quality === 'high' ? 16 : quality === 'medium' ? 12 : 7);
}

const foliageTextureCache = new Map();
const coniferTextureCache = new Map();
const barkTextureCache = new Map();
function foliageTexture(quality) {
  const size = quality === 'cinematic' ? 768 : quality === 'high' ? 512 : 256;
  if (foliageTextureCache.has(size)) {
    const cached = foliageTextureCache.get(size);
    cached.anisotropy = quality === 'cinematic' ? 12 : quality === 'high' ? 8 : quality === 'medium' ? 4 : 2;
    return cached;
  }
  const c = document.createElement('canvas');
  c.width = c.height = size;
  const ctx = c.getContext('2d');
  const rng = rand(58127 + size);
  const scale = size / 256;
  const base = ctx.createLinearGradient(0, 0, size, size);
  base.addColorStop(0, '#87a955');
  base.addColorStop(0.5, '#a5bd6d');
  base.addColorStop(1, '#718f48');
  ctx.fillStyle = base;
  ctx.fillRect(0, 0, size, size);
  const shades = ['#607e3e', '#75944a', '#91ad59', '#b3c877', '#cad887'];
  const leaves = size >= 768 ? 7400 : size === 512 ? 3200 : 1100;
  for (let i = 0; i < leaves; i++) {
    const x = rng() * size;
    const y = rng() * size;
    const len = (4.5 + rng() * 6.5) * scale;
    const wide = (1.5 + rng() * 2.3) * scale;
    const angle = rng() * Math.PI * 2;
    ctx.save();
    ctx.translate(x, y);
    ctx.rotate(angle);
    ctx.globalAlpha = 0.48 + rng() * 0.42;
    ctx.fillStyle = shades[Math.floor(rng() * shades.length)];
    ctx.beginPath();
    ctx.moveTo(-len * 0.52, 0);
    ctx.quadraticCurveTo(-len * 0.15, -wide, len * 0.5, -wide * 0.08);
    ctx.quadraticCurveTo(len * 0.16, wide * 0.95, -len * 0.52, 0);
    ctx.fill();
    ctx.globalAlpha *= 0.6;
    ctx.strokeStyle = '#415c31';
    ctx.lineWidth = 0.42 * scale;
    ctx.beginPath();
    ctx.moveTo(-len * 0.42, 0);
    ctx.lineTo(len * 0.36, 0);
    ctx.stroke();
    ctx.restore();
  }
  const map = new THREE.CanvasTexture(c);
  map.colorSpace = THREE.SRGBColorSpace;
  map.wrapS = map.wrapT = THREE.RepeatWrapping;
  map.anisotropy = quality === 'cinematic' ? 12 : quality === 'high' ? 8 : quality === 'medium' ? 4 : 2;
  map.userData.apexShared = true;
  foliageTextureCache.set(size, map);
  return map;
}

/** Seamless, vertically-grained bark for close desktop trunks; mobile keeps the single-colour path. */
function barkTexture(quality) {
  const size = quality === 'cinematic' ? 512 : 384;
  if (barkTextureCache.has(size)) return barkTextureCache.get(size);
  const canvas = document.createElement('canvas');
  canvas.width = size;
  canvas.height = size;
  const ctx = canvas.getContext('2d');
  const rng = rand(71039 + size);
  const base = ctx.createLinearGradient(0, 0, 0, size);
  base.addColorStop(0, '#614a35');
  base.addColorStop(0.46, '#4a3829');
  base.addColorStop(1, '#392b22');
  ctx.fillStyle = base;
  ctx.fillRect(0, 0, size, size);

  // Long, broken fibres wrap across the cylinder seam. Layered widths and warm/cool values give
  // nearby trunks scale without a second normal-map sample on every foliage pixel.
  for (let i = 0; i < Math.round(size * 0.72); i++) {
    const x = rng() * size;
    const y = rng() * size;
    const drift = (rng() - 0.5) * size * 0.018;
    const width = 0.5 + rng() * (size > 400 ? 3.6 : 2.8);
    const light = rng() > 0.54;
    ctx.strokeStyle = light
      ? `rgba(176, 133, 91, ${0.035 + rng() * 0.085})`
      : `rgba(17, 15, 13, ${0.06 + rng() * 0.13})`;
    ctx.lineWidth = width;
    for (const wrap of [-size, 0, size]) {
      ctx.beginPath();
      ctx.moveTo(x + wrap, y - size * 0.12);
      ctx.bezierCurveTo(x + wrap + drift, y + size * 0.22,
        x + wrap - drift * 0.6, y + size * 0.66, x + wrap + drift * 0.35, y + size * 1.12);
      ctx.stroke();
    }
  }

  // Sparse shallow bark plates break up the long grain; avoid evenly spaced rings, which make
  // the trunk look turned on a lathe instead of grown outdoors.
  for (let i = 0; i < Math.round(size * 0.085); i++) {
    const x = rng() * size;
    const y = rng() * size;
    const rx = 2 + rng() * 10;
    const ry = 5 + rng() * 24;
    ctx.strokeStyle = `rgba(20, 17, 14, ${0.12 + rng() * 0.16})`;
    ctx.lineWidth = 0.7 + rng() * 1.1;
    for (const wrap of [-size, 0, size]) {
      ctx.beginPath();
      ctx.ellipse(x + wrap, y, rx, ry, (rng() - 0.5) * 0.24, 0, Math.PI * 2);
      ctx.stroke();
    }
  }

  const map = new THREE.CanvasTexture(canvas);
  map.colorSpace = THREE.SRGBColorSpace;
  map.wrapS = THREE.RepeatWrapping;
  map.wrapT = THREE.ClampToEdgeWrapping;
  map.anisotropy = size > 400 ? 8 : 6;
  map.userData.apexShared = true;
  barkTextureCache.set(size, map);
  return map;
}

/** Fine needle breakup for the conifer crowns; the broadleaf texture uses leaf-shaped marks. */
function coniferTexture(quality) {
  const size = quality === 'cinematic' ? 768 : quality === 'high' ? 512 : 256;
  if (coniferTextureCache.has(size)) return coniferTextureCache.get(size);
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = size;
  const ctx = canvas.getContext('2d');
  const rng = rand(8441 + size);
  const scale = size / 256;
  const base = ctx.createLinearGradient(0, 0, 0, size);
  base.addColorStop(0, '#b8b8b8');
  base.addColorStop(0.35, '#898989');
  base.addColorStop(1, '#6f6f6f');
  ctx.fillStyle = base;
  ctx.fillRect(0, 0, size, size);
  const needles = size >= 768 ? 9600 : size === 512 ? 4600 : 1500;
  const shades = ['#626262', '#747474', '#858585', '#a0a0a0', '#b4b4b4'];
  for (let i = 0; i < needles; i++) {
    const x = rng() * size;
    const y = rng() * size;
    const len = (2.4 + rng() * 7.2) * scale;
    const angle = (rng() - 0.5) * 1.8;
    ctx.save();
    ctx.translate(x, y);
    ctx.rotate(angle);
    ctx.globalAlpha = 0.35 + rng() * 0.5;
    ctx.strokeStyle = shades[Math.floor(rng() * shades.length)];
    ctx.lineWidth = (0.55 + rng() * 0.9) * scale;
    for (const wrap of [-size, 0, size]) {
      if (x + wrap < -len || x + wrap > size + len) continue;
      ctx.beginPath();
      ctx.moveTo(wrap - len * 0.5, 0);
      ctx.quadraticCurveTo(wrap, (rng() - 0.5) * 1.8 * scale, wrap + len * 0.5, (rng() - 0.5) * 1.5 * scale);
      ctx.stroke();
    }
    ctx.restore();
  }
  const map = new THREE.CanvasTexture(canvas);
  map.colorSpace = THREE.SRGBColorSpace;
  map.wrapS = map.wrapT = THREE.RepeatWrapping;
  map.anisotropy = quality === 'cinematic' ? 12 : quality === 'high' ? 8 : quality === 'medium' ? 4 : 2;
  map.userData.apexShared = true;
  coniferTextureCache.set(size, map);
  return map;
}

/** An irregular, overlapping bough instead of a mathematically perfect cone. The restrained
 *  scallops keep conifers legible at racing distance without making the silhouette spiky. */
function coniferBoughGeometry(radius, height, quality) {
  const radial = quality === 'cinematic' ? 56 : quality === 'high' ? 40 : quality === 'medium' ? 24 : 14;

  // Several irregular branch rings replace the clean stacked-cone outline. These reuse one mesh
  // per species and remain instanced, so the richer medium/high silhouette adds no extra draw calls.
  const rows = quality === 'cinematic' ? 28 : quality === 'high' ? 20 : quality === 'medium' ? 12 : 7;
  const phase = radius * 17.3 + height * 4.1;
  const pos = [];
  const colors = [];
  const uvs = [];
  const indices = [];
  for (let y = 0; y <= rows; y++) {
    const t = y / rows;
    const taper = Math.pow(Math.max(0, 1 - t), 0.66);
    for (let x = 0; x <= radial; x++) {
      const a = (x / radial) * Math.PI * 2;
      // The crown's branch rhythm twists as it climbs: that keeps whorls visible without making
      // perfect horizontal rings that look like stacked toy-tree layers.
      const branch = 0.9 + 0.11 * Math.sin(t * Math.PI * 8 + phase + 0.38 * Math.sin(a * 3 + phase))
        + 0.035 * Math.sin(t * Math.PI * 17 - phase * 0.7 + a * 2);
      const lobes = 0.92 + 0.055 * Math.sin(a * 5 + phase)
        + 0.032 * Math.sin(a * 11 - phase * 1.3)
        + 0.018 * Math.sin(a * 19 + t * 7)
        + 0.012 * Math.sin(a * 27 - t * 13 + phase);
      const r = radius * taper * branch * lobes;
      pos.push(Math.cos(a) * r, (t - 0.5) * height, Math.sin(a) * r);
      uvs.push(x / radial, t);
      const needleBreakup = 0.035 * Math.sin(a * 13 + t * 31 + phase)
        + 0.02 * Math.sin(a * 23 - t * 19 - phase * 0.4);
      const shade = 0.58 + 0.31 * (1 - t) + 0.055 * Math.sin(a * 3 + phase + t * 5) + needleBreakup;
      colors.push(shade * 0.72, shade, shade * 0.68);
    }
  }
  const stride = radial + 1;
  for (let y = 0; y < rows; y++) {
    for (let x = 0; x < radial; x++) {
      const a = y * stride + x;
      const b = a + 1;
      const c = a + stride;
      const d = c + 1;
      indices.push(a, c, b, b, c, d);
    }
  }

  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  geo.setAttribute('color', new THREE.Float32BufferAttribute(colors, 3));
  geo.setAttribute('uv', new THREE.Float32BufferAttribute(uvs, 2));
  geo.setIndex(indices);
  geo.computeVertexNormals();
  if (highTier(quality) || quality === 'medium') geo.userData.makeDistant = () => coniferBoughGeometry(radius,height,'low');
  return geo;
}

/** Smooth multi-lobed leaf masses. Small, deterministic deformations break the repeated perfect
 *  spheres while vertex shading gives the crown depth even when the sun-facing side is distant. */
function canopyGeometry(radius, quality, seed) {
  const radial = quality === 'cinematic' ? 34 : quality === 'high' ? 24 : quality === 'medium' ? 20 : 12;
  const rows = quality === 'cinematic' ? 24 : quality === 'high' ? 16 : quality === 'medium' ? 14 : 8;
  const phase = seed * 1.6180339;
  const positions = [];
  const uvs = [];
  const colors = [];
  const indices = [];
  for (let y = 0; y <= rows; y++) {
    const v = y / rows;
    const theta = v * Math.PI;
    const sy = Math.cos(theta);
    const ring = Math.sin(theta);
    for (let x = 0; x <= radial; x++) {
      const a = (x / radial) * Math.PI * 2;
      // Break the near-perfect sphere into small branch masses. The broad lobes establish the
      // crown silhouette; finer, deterministic variation keeps it from reading as stacked balls.
      const lobes = 1
        + 0.11 * Math.sin(3 * a + phase) * ring
        + 0.062 * Math.sin(7 * a - phase * 1.7) * ring * ring
        + 0.044 * Math.sin(5 * theta + 2 * a + phase * 0.6)
        + 0.024 * Math.sin(13 * a + 11 * theta + phase * 2.1) * ring
        // The extra short-scale breakup replaces the perfect sphere outline with small branch
        // tips. It reuses the existing vertices, so the medium/mobile geometry budget is unchanged.
        + 0.026 * Math.sin(17 * a + 19 * theta + phase * 0.8) * ring * ring
        + 0.014 * Math.sin(23 * a - 7 * theta + phase * 1.3) * ring;
      const r = radius * lobes;
      positions.push(Math.cos(a) * ring * r, sy * r * 0.88, Math.sin(a) * ring * r);
      uvs.push(x / radial, v);
      const light = 0.72 + 0.23 * Math.max(0, sy) + 0.065 * Math.sin(3 * a + phase)
        + 0.025 * Math.sin(11 * a - phase)
        + 0.018 * Math.sin(17 * a + 19 * theta + phase * 0.8);
      colors.push(light * 0.88, light, light * 0.78);
    }
  }
  for (let y = 0; y < rows; y++) {
    for (let x = 0; x < radial; x++) {
      const a = y * (radial + 1) + x;
      const b = a + radial + 1;
      // theta advances from the north pole to the south; this winding points away from the crown.
      indices.push(a, b + 1, b, a, a + 1, b + 1);
    }
  }
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
  geo.setAttribute('uv', new THREE.Float32BufferAttribute(uvs, 2));
  geo.setAttribute('color', new THREE.Float32BufferAttribute(colors, 3));
  geo.setIndex(indices);
  geo.computeVertexNormals();
  if (highTier(quality) || quality === 'medium') geo.userData.makeDistant = () => canopyGeometry(radius,'low',seed);
  return geo;
}

let oakLeafMap = null;

/** Fine grayscale leaf tissue keeps instance tint species-specific while veins catch real light. */
function oakLeafTexture() {
  if (oakLeafMap) return oakLeafMap;
  const width = 96;
  const height = 192;
  const canvas = document.createElement('canvas');
  canvas.width = width;
  canvas.height = height;
  const ctx = canvas.getContext('2d');
  const base = ctx.createLinearGradient(10, height, width - 8, 0);
  base.addColorStop(0, '#b3b3b3');
  base.addColorStop(0.5, '#e1e1e1');
  base.addColorStop(1, '#a6a6a6');
  ctx.fillStyle = base;
  ctx.fillRect(0, 0, width, height);

  // Draw a curved midrib with paired side veins. The geometry supplies the serrated outline;
  // this restrained normal-like value pattern adds leaf scale without another draw call.
  ctx.lineCap = 'round';
  ctx.strokeStyle = 'rgba(72,72,72,0.52)';
  ctx.lineWidth = 2.1;
  ctx.beginPath();
  ctx.moveTo(width * 0.5, height * 0.97);
  ctx.quadraticCurveTo(width * 0.43, height * 0.5, width * 0.5, height * 0.04);
  ctx.stroke();
  for (let row = 1; row <= 7; row++) {
    const y = height * (0.12 + row * 0.105);
    const t = y / height;
    const half = (Math.sin(t * Math.PI) * 0.38 + 0.08) * width;
    for (const side of [-1, 1]) {
      ctx.strokeStyle = row % 2 ? 'rgba(86,86,86,0.35)' : 'rgba(245,245,245,0.52)';
      ctx.lineWidth = 0.85;
      ctx.beginPath();
      ctx.moveTo(width * 0.5, y);
      ctx.quadraticCurveTo(width * 0.5 + side * half * 0.46, y - 3.5, width * 0.5 + side * half, y - 12);
      ctx.stroke();
    }
  }
  // Tiny irregular flecks break the smooth card highlight, with a fixed seed for stable builds.
  const rng = rand(71821);
  for (let i = 0; i < 240; i++) {
    const v = 132 + Math.floor(rng() * 96);
    ctx.fillStyle = `rgba(${v},${v},${v},${0.12 + rng() * 0.2})`;
    ctx.fillRect(rng() * width, rng() * height, 1, 1 + (rng() > 0.7 ? 1 : 0));
  }
  oakLeafMap = new THREE.CanvasTexture(canvas);
  oakLeafMap.colorSpace = THREE.SRGBColorSpace;
  oakLeafMap.wrapS = oakLeafMap.wrapT = THREE.ClampToEdgeWrapping;
  oakLeafMap.anisotropy = 4;
  oakLeafMap.userData.apexShared = true;
  return oakLeafMap;
}

/** A curved, pointed leaf card. Individual cards sit just proud of oak foliage masses and make
 *  the nearby treeline read as leaves instead of smooth green spheres, with one batched draw call. */
function oakLeafGeometry() {
  const positions = [
    0, -0.5, 0,
    -0.18, -0.25, 0,
    -0.13, 0.08, 0.018,
    0, 0.52, 0,
    0.13, 0.08, -0.018,
    0.18, -0.25, 0,
    0, 0, 0.075,
  ];
  const indices = [];
  const uvs = [
    0.5, 0,
    0.04, 0.25,
    0.14, 0.58,
    0.5, 1,
    0.86, 0.58,
    0.96, 0.25,
    0.5, 0.5,
  ];
  for (let i = 0; i < 6; i++) indices.push(i, (i + 1) % 6, 6);
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
  geo.setAttribute('uv', new THREE.Float32BufferAttribute(uvs, 2));
  geo.setIndex(indices);
  geo.computeVertexNormals();
  return geo;
}

/** Five bent grass blades in one tiny mesh, instanced along the verge without per-blade objects. */
function grassTuftGeometry() {
  const positions = [];
  const indices = [];
  for (let blade = 0; blade < 5; blade++) {
    const a = (blade / 5) * Math.PI * 2;
    const sideX = -Math.sin(a) * 0.045;
    const sideZ = Math.cos(a) * 0.045;
    const dx = Math.cos(a) * (0.045 + (blade % 2) * 0.018);
    const dz = Math.sin(a) * (0.045 + (blade % 2) * 0.018);
    const base = positions.length / 3;
    positions.push(
      -sideX, 0, -sideZ,
      sideX, 0, sideZ,
      dx - sideX * 0.2, 1, dz - sideZ * 0.2,
    );
    indices.push(base, base + 1, base + 2);
  }
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
  geo.setIndex(indices);
  geo.computeVertexNormals();
  return geo;
}

function addTrees(group, track, quality, mobile = false, cinematic = false) {
  const rng = rand(20261028);
  const target = mobile
    ? (highTier(quality) ? 300 : quality === 'medium' ? 240 : 210)
    : (cinematic ? 1000 : quality === 'low' ? 210 : quality === 'medium' ? 420 : 640);
  const treeQuality = mobile ? (highTier(quality) ? 'medium' : 'low') : cinematic ? 'cinematic' : quality;
  const n = track.n;
  const trees = [];
  const keep = (i, off) => {
    // The start/finish straight wraps across sample zero. Keep its inside verge open on both sides
    // of the seam so nearby groves do not intrude into the chase camera's view at the grid.
    if (i < 360 || i > n - 360) return false;
    if (i > 70 && i < 265 && off > 0) return false; // the pit building and its control tower
    return true;
  };

  // Woodland in groves. A uniform scatter of the same count always reads as an orchard, because
  // the eye is very good at spotting even spacing; clusters with gaps between them do not.
  const groves = Math.max(10, Math.round(target / 22));
  for (let g = 0; g < groves && trees.length < target; g++) {
    const ci = Math.floor(rng() * n);
    const cOff = (19 + rng() * 44) * (rng() > 0.5 ? 1 : -1);
    const rad = 10 + rng() * 22;
    const count = 12 + Math.floor(rng() * 26);
    for (let k = 0; k < count; k++) {
      const a = rng() * Math.PI * 2;
      const rr = Math.sqrt(rng()) * rad;
      const i = (ci + Math.round(Math.cos(a) * rr) + n) % n;
      const off = cOff + Math.sin(a) * rr * 0.8;
      if (Math.abs(off) < 15.5 || Math.abs(off) > 74 || !keep(i, off)) continue;
      trees.push({
        i,
        x: track.px[i] + track.rx[i] * off,
        y: besideY(track, i, off) - 0.8,
        z: track.pz[i] + track.rz[i] * off,
        s: 0.7 + rng() * 1.05, tint: rng(), rot: rng() * Math.PI * 2,
        pine: rng() > 0.42,
      });
    }
  }
  // the belt that closes on the barrier itself, so there is no strip of bare lawn in between
  for (let i = 0; i < n; i += quality === 'low' ? 8 : 4) {
    if (trees.length >= target * (highTier(quality) ? 1.5 : 1.25)) break;
    for (const side of [1, -1]) {
      const off = (15.6 + rng() * 4.5) * side;
      if (!keep(i, off) || rng() > 0.62) continue;
      trees.push({
        i,
        x: track.px[i] + track.rx[i] * off,
        y: besideY(track, i, off) - 0.8,
        z: track.pz[i] + track.rz[i] * off,
        s: 0.62 + rng() * 0.8, tint: rng(), rot: rng() * Math.PI * 2,
        pine: rng() > 0.5,
      });
    }
  }

  const trunkMat = new THREE.MeshStandardMaterial({
    ...(!mobile && quality !== 'low' ? { map: barkTexture(treeQuality) } : {}),
    color: 0xffffff, roughness: 0.96,
  });
  const leafMat = new THREE.MeshStandardMaterial({
    map: foliageTexture(treeQuality), color: 0xffffff, roughness: 0.92, vertexColors: true,
  });
  const pineMat = new THREE.MeshStandardMaterial({
    map: coniferTexture(treeQuality), color: 0xffffff, roughness: 0.96, vertexColors: true,
  });
  const trunkCol = (c, t) => c.setHSL(0.075 + t.tint * 0.03, 0.31, 0.2 + t.tint * 0.07);
  const leafCol = (c, t) => c.setHSL(
    t.pine ? 0.29 + t.tint * 0.035 : 0.265 + t.tint * 0.055,
    t.pine ? 0.29 + t.tint * 0.07 : 0.32 + t.tint * 0.09,
    t.pine ? 0.25 + t.tint * 0.08 : 0.28 + t.tint * 0.1
  );
  const treeChunks = trackInstanceChunks(trees, track);

  for (const [parts, pine] of [[PINE, true], [OAK, false]]) {
    parts.forEach((p, pi) => {
      const geo = partGeometry(p, treeQuality);
      const mat = p.kind === 'trunk' ? trunkMat : (pine ? pineMat : leafMat);
      const col = p.kind === 'trunk' ? trunkCol : leafCol;
      // Desktop high/cinematic also cast the larger branch masses. This gives the treeline a
      // grounded, layered read in the directional pass; the much finer leaf cards stay out of the
      // shadow map so their thin silhouettes do not turn into noisy foliage shimmer.
      const castsShadow = quality !== 'low' && (p.kind === 'trunk'
        || (!mobile && cinematic && p.kind === 'leaf'));
      for (const chunk of treeChunks) {
        const list = chunk.filter((tree) => tree.pine === pine);
        if (!list.length) continue;
        const treePart = instancedParts(
          geo, mat, list,
          (d, t) => {
            const sy = (p.sy || 1) * (0.86 + t.tint * 0.36);
            d.position.set(t.x + (p.x || 0) * t.s, t.y + p.y * t.s * sy, t.z + (p.z || 0) * t.s);
            d.rotation.set(0, t.rot + pi * 0.7, 0);
            d.scale.set(t.s, t.s * sy, t.s);
          },
          col, castsShadow
        );
        treePart.receiveShadow = castsShadow;
        group.add(treePart);
      }
    });
  }

  // The shaded branch masses provide the crown volume. Leaf instances only break its silhouette;
  // hundreds on every tree across the full circuit cost millions of triangles for sub-pixel leaves.
  // Keep a useful close silhouette while reserving the larger branch meshes for nearby trees.
  const leavesPerTree = mobile
    ? (highTier(quality) ? 32 : quality === 'medium' ? 20 : 14)
    : (cinematic ? 108 : highTier(quality) ? 56 : quality === 'medium' ? 32 : 12);
  if (trees.length && leavesPerTree > 0) {
    const leafGeometry = oakLeafGeometry();
    const leafMaterial = new THREE.MeshStandardMaterial({
      map: oakLeafTexture(), color: 0xffffff, roughness: 0.86, metalness: 0, side: THREE.DoubleSide,
    });
    const d = new THREE.Object3D();
    const color = new THREE.Color();
    const parts = OAK.filter((part) => part.blob);
    const normal = new THREE.Vector3();
    const target = new THREE.Vector3();
    for (const chunk of treeChunks) {
      const oaks = chunk.filter((tree) => !tree.pine);
      if (!oaks.length) continue;
      const leaves = new THREE.InstancedMesh(leafGeometry, leafMaterial, oaks.length * leavesPerTree);
      leaves.name = 'oak-leaf-detail';
      let leafIndex = 0;
      for (const tree of oaks) {
        const stretchY = (0.86 + tree.tint * 0.36) * (parts[0].sy || 1);
        const c = Math.cos(tree.rot);
        const s = Math.sin(tree.rot);
        for (let leaf = 0; leaf < leavesPerTree; leaf++) {
          const part = parts[Math.floor(rng() * parts.length)];
          let nx = rng() * 2 - 1;
          let ny = rng() * 2 - 1;
          let nz = rng() * 2 - 1;
          const inv = 1 / Math.max(1e-4, Math.hypot(nx, ny, nz));
          nx *= inv; ny *= inv; nz *= inv;
          const shell = 0.82 + rng() * 0.24;
          const lx = (part.x || 0) + nx * part.blob * shell;
          const ly = part.y + ny * part.blob * (part.sy || 1) * shell;
          const lz = (part.z || 0) + nz * part.blob * shell;
          const px = lx * c + lz * s;
          const pz = -lx * s + lz * c;
          d.position.set(tree.x + px * tree.s, tree.y + ly * tree.s * (0.86 + tree.tint * 0.36), tree.z + pz * tree.s);
          normal.set(nx * c + nz * s, ny * stretchY, -nx * s + nz * c).normalize();
          target.copy(d.position).add(normal);
          d.up.set(0, 1, 0);
          d.lookAt(target);
          d.rotateZ(rng() * Math.PI * 2);
          const length = (0.22 + rng() * 0.12) * tree.s;
          d.scale.set(length * (0.38 + rng() * 0.12), length, length * 0.12);
          d.updateMatrix();
          leaves.setMatrixAt(leafIndex, d.matrix);
          color.setHSL(0.235 + rng() * 0.075, 0.42 + rng() * 0.16, 0.29 + rng() * 0.11);
          leaves.setColorAt(leafIndex++, color);
        }
      }
      leaves.count = leafIndex;
      leaves.instanceMatrix.needsUpdate = true;
      if (leaves.instanceColor) leaves.instanceColor.needsUpdate = true;
      leaves.castShadow = false;
      leaves.receiveShadow = false;
      group.add(leaves);
    }
  }

  // Small turf clumps soften the hard edge between the safety fence, gravel and treeline. The
  // instances follow the actual sloped bank, and lower presets reduce density rather than remove
  // the verge entirely.
  const grassStride = cinematic ? 2 : highTier(quality) ? 3 : quality === 'medium' ? 4 : 8;
  const grassPatches = [];
  for (let i = 0; i < n; i += grassStride) {
    for (const side of [1, -1]) {
      if (i < 360 && side < 0) continue;
      if (i > 70 && i < 265 && side > 0) continue;
      if (rng() > 0.9) continue;
      const off = (17 + rng() * 5) * side;
      grassPatches.push({
        i,
        x: track.px[i] + track.rx[i] * off,
        y: besideY(track, i, off) + 0.012,
        z: track.pz[i] + track.rz[i] * off,
        scale: 0.55 + rng() * 0.85,
        height: 0.18 + rng() * 0.24,
        tint: rng(),
        rot: rng() * Math.PI * 2,
      });
    }
  }
  if (grassPatches.length) {
    const grassMaterial = new THREE.MeshStandardMaterial({
      color: 0xffffff, roughness: 1, side: THREE.DoubleSide,
    });
    const geometry = grassTuftGeometry();
    for (const chunk of trackInstanceChunks(grassPatches, track)) {
      if (!chunk.length) continue;
      const grass = instancedParts(
        geometry, grassMaterial, chunk,
        (d, patch) => {
          d.position.set(patch.x, patch.y, patch.z);
          d.rotation.set(0, patch.rot, 0);
          d.scale.set(patch.scale, patch.height, patch.scale);
        },
      (c, patch) => c.setHSL(0.23 + patch.tint * 0.08, 0.46 + patch.tint * 0.16, 0.31 + patch.tint * 0.12),
        false
      );
      grass.name = 'verge-grass-detail';
      grass.receiveShadow = false;
      group.add(grass);
    }
  }

  // low scrub along the fence line, so the treeline does not start as a hard wall of trunks
  const bushList = [];
  for (let i = 0; i < n; i += quality === 'low' ? 9 : 3) {
    for (const side of [1, -1]) {
      const off = (14.2 + rng() * 6) * side;
      if (!keep(i, off) || rng() > (quality === 'low' ? 0.62 : 0.8)) continue;
      bushList.push({
        i,
        x: track.px[i] + track.rx[i] * off,
        z: track.pz[i] + track.rz[i] * off,
        y: besideY(track, i, off),
        s: 0.5 + rng() * 0.8,
        tint: rng(),
        tilt: (rng() - 0.5) * 0.55,
        rot: rng() * Math.PI * 2,
      });
    }
  }
  // detail 1, or the raw icosahedron sinks into the bank and what is left above the grass is a
  // flat hexagon that reads as a paving slab rather than a shrub
  const bushGeo = quality === 'low'
    ? new THREE.IcosahedronGeometry(1, 1)
    : new THREE.SphereGeometry(1, highTier(quality) ? 16 : 12, highTier(quality) ? 10 : 8);
  // The bush spheres have no vertex-color attribute. Reusing leafMat (vertexColors: true for the
  // custom tree lofts) made missing vertex colors multiply every shrub to black. Keep the scanned
  // leaf texture and instance tint, but use a material that only asks for instance colors.
  const bushMat = new THREE.MeshStandardMaterial({
    map: foliageTexture(treeQuality), color: 0xffffff, roughness: 0.92, side: THREE.DoubleSide,
  });
  for (const chunk of trackInstanceChunks(bushList, track)) {
    if (!chunk.length) continue;
    group.add(instancedParts(
      bushGeo, bushMat, chunk,
      (d, b) => {
        d.position.set(b.x, b.y + b.s * 0.04, b.z);
        d.rotation.set(b.tilt, b.rot, b.tilt * 0.6);
        d.scale.set(b.s * 1.4, b.s * 0.66, b.s * 1.15);
      },
      // Bushes share the scanned leaf albedo with the trees. The old 0.12–0.22 instance
      // brightness multiplied that texture into near-black clumps under daylight lighting.
      // Keep scrub in the same shaded green range as the canopy, but a touch darker.
      (c, b) => c.setHSL(0.26 + b.tint * 0.05, 0.48 + b.tint * 0.08, 0.3 + b.tint * 0.09),
      false
    ));
  }
}

/** Low-cost treeline silhouettes carry the infield to the horizon without filling phone GPUs. */
function addDistantForest(group, track, quality, mobile) {
  if (quality === 'low') return;
  // The older 640–860 silhouettes left whole stretches of the infield empty from the low chase
  // camera. These are static, chunked instances outside the live shadow map, so a denser tree line
  // adds depth without turning into hundreds of scene objects or per-frame draw work. Phones get
  // a smaller, coarser far tree belt instead of an empty horizon; near trees retain their own LOD.
  const target = mobile
    ? (quality === 'high' ? 720 : 420)
    : quality === 'cinematic' ? 4000 : quality === 'high' ? 2200 : 420;
  const rng = rand(20261102);
  const anchorStride = Math.max(1, Math.round(24 / track.ds));
  const anchors = [];
  for (let i = 0; i < track.n; i += anchorStride) anchors.push([track.px[i], track.pz[i]]);
  const trees = [];
  const b = track.bounds;
  if (mobile) {
    // Place paired, irregular groves on both sides of the short circuit. Random one-sided clusters
    // often left the phone horizon bare along the start straight, even with the same tree budget.
    const groveStride = Math.max(1, Math.round(96 / track.ds));
    for (let center = 0; center < track.n && trees.length < target; center += groveStride) {
      for (const side of [-1, 1]) {
        const count = 11 + Math.floor(rng() * 4);
        for (let k = 0; k < count && trees.length < target; k++) {
          const i = (center + Math.round((rng() - 0.5) * 26) + track.n) % track.n;
          const offset = side * (142 + rng() * 222) + (rng() - 0.5) * 42;
          const x = track.px[i] + track.rx[i] * offset;
          const z = track.pz[i] + track.rz[i] * offset;
          if (Math.abs(x - b.cx) > 1450 || Math.abs(z - b.cz) > 1450) continue;
          trees.push({
            i, x, z, y: rollingTerrainHeight(track, x, z, anchors),
            h: 8.5 + rng() * 6.5, spread: 0.82 + rng() * 0.52,
            tint: rng(), pine: rng() > 0.38,
          });
        }
      }
    }
  } else {
    const maxGroves = Math.ceil(target / 14);
    for (let grove = 0; grove < maxGroves && trees.length < target; grove++) {
      const center = Math.floor(rng() * track.n);
      const side = rng() > 0.5 ? 1 : -1;
      const baseOffset = 118 + rng() * 282;
      const radius = 12 + Math.floor(rng() * 24);
      const count = 16 + Math.floor(rng() * 15);
      for (let k = 0; k < count && trees.length < target; k++) {
        const angle = rng() * Math.PI * 2;
        const i = (center + Math.round(Math.cos(angle) * radius) + track.n) % track.n;
        const offset = side * baseOffset + Math.sin(angle) * radius * 1.25;
        if (Math.abs(offset) < 108 || Math.abs(offset) > 470) continue;
        const x = track.px[i] + track.rx[i] * offset;
        const z = track.pz[i] + track.rz[i] * offset;
        if (Math.abs(x - b.cx) > 1450 || Math.abs(z - b.cz) > 1450) continue;
        trees.push({
          i, x, z, y: rollingTerrainHeight(track, x, z, anchors),
          h: 8.5 + rng() * 6.5, spread: 0.82 + rng() * 0.52,
          tint: rng(), pine: rng() > 0.38,
        });
      }
    }
  }
  if (!trees.length) return;

  const trunkGeometry = new THREE.CylinderGeometry(0.075, 0.14, 1, mobile ? 5 : 6, 1);
  const pineGeometry = new THREE.ConeGeometry(1, 1, mobile ? 7 : 9, mobile ? 3 : 4);
  // These crowns are placed 118–470 m from the circuit. A level-2 icosphere
  // spends 320 triangles per distant oak, four times the silhouette budget of
  // level 1, even though neither shadow nor close-up detail is rendered here.
  const oakGeometry = new THREE.IcosahedronGeometry(1, 1);
  const trunkMaterial = new THREE.MeshStandardMaterial({ color: 0x75604c, roughness: 0.98 });
  const pineMaterial = new THREE.MeshStandardMaterial({
    map: coniferTexture(quality), color: 0xffffff, roughness: 0.96,
  });
  const oakMaterial = new THREE.MeshStandardMaterial({
    map: foliageTexture(quality), color: 0xffffff, roughness: 0.94,
  });
  const dummy = new THREE.Object3D();
  const tint = new THREE.Color();
  for (const chunk of trackInstanceChunks(trees, track)) {
    if (!chunk.length) continue;
    const trunks = new THREE.InstancedMesh(trunkGeometry, trunkMaterial, chunk.length);
    const pines = new THREE.InstancedMesh(pineGeometry, pineMaterial, chunk.length);
    const oaks = new THREE.InstancedMesh(oakGeometry, oakMaterial, chunk.length);
    let trunkIndex = 0;
    let pineIndex = 0;
    let oakIndex = 0;
    for (const tree of chunk) {
      const trunkHeight = tree.h * 0.38;
      dummy.position.set(tree.x, tree.y + trunkHeight * 0.5, tree.z);
      dummy.rotation.set(0, 0, 0);
      dummy.scale.set(tree.spread, trunkHeight, tree.spread);
      dummy.updateMatrix();
      trunks.setMatrixAt(trunkIndex, dummy.matrix);
      tint.setHSL(0.075 + tree.tint * 0.025, 0.24, 0.22 + tree.tint * 0.07);
      trunks.setColorAt(trunkIndex++, tint);

      if (tree.pine) {
        dummy.position.set(tree.x, tree.y + tree.h * 0.64, tree.z);
        dummy.scale.set(tree.h * 0.16 * tree.spread, tree.h * 0.72, tree.h * 0.16 * tree.spread);
        dummy.updateMatrix();
        pines.setMatrixAt(pineIndex, dummy.matrix);
        tint.setHSL(0.285 + tree.tint * 0.035, 0.36 + tree.tint * 0.12, 0.19 + tree.tint * 0.09);
        pines.setColorAt(pineIndex++, tint);
      } else {
        dummy.position.set(tree.x, tree.y + tree.h * 0.72, tree.z);
        dummy.scale.set(tree.h * 0.17 * tree.spread, tree.h * 0.16, tree.h * 0.17 * tree.spread);
        dummy.updateMatrix();
        oaks.setMatrixAt(oakIndex, dummy.matrix);
        tint.setHSL(0.275 + tree.tint * 0.05, 0.34 + tree.tint * 0.12, 0.23 + tree.tint * 0.08);
        oaks.setColorAt(oakIndex++, tint);
      }
    }
    trunks.count = trunkIndex;
    pines.count = pineIndex;
    oaks.count = oakIndex;
    for (const [mesh, name] of [[trunks, 'distant-forest-trunks'], [pines, 'distant-pine-canopies'], [oaks, 'distant-oak-canopies']]) {
      mesh.name = name;
      mesh.instanceMatrix.needsUpdate = true;
      if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true;
      mesh.castShadow = false;
      mesh.receiveShadow = false;
      group.add(mesh);
    }
  }
}

function addScenery(group, track, quality, mobile = false, cinematic = false) {
  addTrees(group, track, quality, mobile, cinematic);
  addDistantForest(group, track, quality, mobile);

  // Sparse, single-height tire stacks keep tight corners legible without a continuous dark wall.
  const tyreGeo = new THREE.TorusGeometry(0.39, 0.13,
    cinematic ? 10 : 6,
    cinematic ? 24 : 16);
  const tyreMat = new THREE.MeshStandardMaterial({
    color: 0x3d4147, roughness: 0.9, metalness: 0.01, envMapIntensity: 0.2,
  });
  const spots = [];
  const tyreStride = quality === 'low' ? 12 : 9;
  for (let i = 0; i < track.n; i += tyreStride) {
    if (track.radius[i] < 60) spots.push({ i, side: -Math.sign(track.curv[i]) });
  }
  const placement = new THREE.Object3D();
  const chunks = trackInstanceChunks(spots, track);
  for (const chunk of chunks) {
    if (!chunk.length) continue;
    const tyres = new THREE.InstancedMesh(tyreGeo, tyreMat, chunk.length * 2);
    let index = 0;
    for (const spot of chunk) {
      const off = (track.apron + 1.6) * spot.side;
      placement.position.set(
        track.px[spot.i] + track.rx[spot.i] * off,
        besideY(track, spot.i, off) + 0.47,
        track.pz[spot.i] + track.rz[spot.i] * off,
      );
      placement.rotation.set(0, Math.atan2(track.rx[spot.i], track.rz[spot.i]), 0);
      placement.updateMatrix();
      tyres.setMatrixAt(index++, placement.matrix);
      placement.position.add(new THREE.Vector3(
        track.rx[spot.i] * spot.side * 0.96, 0, track.rz[spot.i] * spot.side * 0.96,
      ));
      placement.updateMatrix();
      tyres.setMatrixAt(index++, placement.matrix);
    }
    tyres.instanceMatrix.needsUpdate = true;
    tyres.computeBoundingSphere();
    tyres.name = 'corner-tire-stacks';
    tyres.castShadow = false;
    group.add(tyres);
  }

  // grandstands + pit building on the main straight
  const concrete = new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.95 });
  // half-metal paint under a sky-only environment map comes back near black, so the structural
  // steel stays a dielectric that the hemisphere term can actually light
  const steel = new THREE.MeshStandardMaterial({ color: 0xa8aeb7, roughness: 0.62, metalness: 0.12 });
  const paint = new THREE.MeshStandardMaterial({ color: 0xdfe2e6, roughness: 0.7 });
  const shadowed = new THREE.MeshStandardMaterial({ color: 0x14161a, roughness: 1 });
  const detailedCrowd = !mobile && quality !== 'low';
  const crowdMat = new THREE.MeshStandardMaterial({
    map: crowdTexture(), roughness: 1, transparent: detailedCrowd, opacity: detailedCrowd ? 0.34 : 1,
  });
  // A small number of real silhouettes gives the main straight parallax and scale. Bodies are
  // instanced in two batches per stand and never cast shadows, so the crowd reads at speed without
  // becoming thousands of independent scene objects or a new shadow-map cost.
  const spectatorBody = new THREE.CylinderGeometry(0.105, 0.15, 0.38, 6, 1);
  const spectatorHead = new THREE.IcosahedronGeometry(0.092, 0);
  const spectatorBodyMat = new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.88 });
  const spectatorHeadMat = new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.9 });
  const shirtPalette = [0xc64043, 0xe2e4e8, 0x356a9d, 0x4e6954, 0xd1ae48, 0x333943, 0x9256a0];

  const buildStand = (s, side, len) => {
    const f = track.at(s);
    const g = new THREE.Group();
    const ROWS = quality === 'low' ? 9 : 16;
    const dx = 0.94;
    const dy = 0.72;
    const x0 = 1.8;
    const y0 = 2.6;
    const run = ROWS * dx;
    const rise = ROWS * dy;
    const angle = Math.atan2(rise, run);
    const slope = Math.hypot(run, rise);
    const box = new THREE.BoxGeometry(1, 1, 1);

    // Each row is a riser built from the ground up to its own tread, which is how the
    // substructure of a real grandstand actually looks from the track.
    const steps = [];
    for (let k = 0; k < ROWS; k++) steps.push({ k, top: y0 + k * dy });
    const risers = instancedParts(box, concrete, steps, (d, st) => {
      d.position.set(x0 + st.k * dx, st.top / 2, 0);
      d.scale.set(dx, st.top, len);
    }, (c, st) => c.setHSL(0.085, 0.035, 0.47 + (st.k % 4) * 0.022), false);
    risers.receiveShadow = true;
    g.add(risers);

    // the crowd sits on the rake, so it has to be tilted by the same angle the steps climb at
    const seats = new THREE.Mesh(new THREE.PlaneGeometry(slope, len), crowdMat);
    seats.rotation.x = -Math.PI / 2;
    seats.position.set(slope / 2, 0.08, 0);
    const rake = new THREE.Group();
    rake.rotation.z = angle;
    rake.position.set(x0, y0, 0);
    rake.add(seats);
    g.add(rake);

    if (detailedCrowd) {
      const spacing = cinematic ? 1.9 : highTier(quality) ? 2.7 : 3.8;
      const maxPeople = ROWS * (Math.ceil((len - 8) / spacing) + 1);
      const bodies = new THREE.InstancedMesh(spectatorBody, spectatorBodyMat, maxPeople);
      const heads = new THREE.InstancedMesh(spectatorHead, spectatorHeadMat, maxPeople);
      const person = new THREE.Object3D();
      const shirt = new THREE.Color();
      const skin = new THREE.Color();
      let count = 0;
      for (let row = 0; row < ROWS; row++) {
        for (let z = -len / 2 + 4; z <= len / 2 - 4; z += spacing) {
          // Empty seats and varied posture break up the perfect checkerboard at racing distance.
          if (Math.random() < 0.11) continue;
          const seatZ = z + (Math.random() - 0.5) * spacing * 0.42;
          const baseY = y0 + row * dy;
          const lean = (Math.random() - 0.5) * 0.075;
          person.position.set(x0 + row * dx + 0.08, baseY + 0.22, seatZ);
          person.rotation.set(lean, Math.random() * Math.PI * 2, 0);
          person.scale.set(0.9 + Math.random() * 0.18, 0.84 + Math.random() * 0.22, 0.9 + Math.random() * 0.18);
          person.updateMatrix();
          bodies.setMatrixAt(count, person.matrix);
          shirt.setHex(shirtPalette[Math.floor(Math.random() * shirtPalette.length)]);
          bodies.setColorAt(count, shirt);

          person.position.set(x0 + row * dx + 0.08, baseY + 0.51, seatZ);
          person.scale.set(0.9, 0.94 + Math.random() * 0.12, 0.9);
          person.updateMatrix();
          heads.setMatrixAt(count, person.matrix);
          skin.setHSL(0.075 + Math.random() * 0.035, 0.22 + Math.random() * 0.15, 0.38 + Math.random() * 0.18);
          heads.setColorAt(count, skin);
          count++;
        }
      }
      bodies.count = heads.count = count;
      bodies.name = 'grandstand-spectator-bodies';
      heads.name = 'grandstand-spectator-heads';
      bodies.instanceMatrix.needsUpdate = heads.instanceMatrix.needsUpdate = true;
      if (bodies.instanceColor) bodies.instanceColor.needsUpdate = true;
      if (heads.instanceColor) heads.instanceColor.needsUpdate = true;
      bodies.castShadow = heads.castShadow = false;
      bodies.receiveShadow = heads.receiveShadow = false;
      g.add(bodies, heads);
    }

    const front = new THREE.Mesh(new THREE.BoxGeometry(0.5, y0, len), paint);
    front.position.set(0.25, y0 / 2, 0);
    const back = new THREE.Mesh(new THREE.BoxGeometry(0.7, rise + 2.4, len), concrete);
    back.position.set(x0 + run + 0.35, (rise + 2.4) / 2, 0);
    // canopy over the upper rows only: a roof that spans the whole rake shadows the crowd out of
    // existence, and real stands leave the front rows open to the weather
    const roof = new THREE.Mesh(new THREE.BoxGeometry(10.5, 0.42, len + 1.2), steel);
    roof.position.set(x0 + run * 0.72, rise + 3.6, 0);
    roof.rotation.z = -0.07;
    const cols = [];
    for (let z = -len / 2 + 6; z <= len / 2 - 6; z += 12) {
      cols.push({ x: x0 + 0.6, z }, { x: x0 + run - 1.6, z });
    }
    const columns = instancedParts(new THREE.BoxGeometry(0.42, 1, 0.42), steel, cols, (d, c) => {
      d.position.set(c.x, (rise + 3.4) / 2, c.z);
      d.scale.set(1, rise + 3.4, 1);
    }, (c) => c.setRGB(0.6, 0.63, 0.67), quality !== 'low');
    columns.receiveShadow = true;
    g.add(front, back, roof, columns);
    g.traverse((o) => {
      if (o.isMesh) {
        const spectator = o.name === 'grandstand-spectator-bodies' || o.name === 'grandstand-spectator-heads';
        o.castShadow = quality !== 'low' && !spectator;
        o.receiveShadow = true;
      }
    });
    // the crowd is a painted rake: letting the canopy shadow it turns a full stand into a black slab
    seats.castShadow = false;
    seats.receiveShadow = false;
    placeBesideTrack(g, f, 21 * side, -2.6);
    return g;
  };
  group.add(buildStand(118, -1, 150), buildStand(292, -1, 128));
  group.add(buildPitBuilding(track, shadowed, paint, steel, glassMat()));

  addFloodlights(group, track, quality);
  addBrakeBoards(group, track);
}

function limestoneOutcrop(detail) {
  const stone=new THREE.IcosahedronGeometry(1,detail);
  const pos=stone.attributes.position;
  const tones=[];
  for(let i=0;i<pos.count;i++){
    const x=pos.getX(i),y=pos.getY(i),z=pos.getZ(i);
    const fracture=Math.sin(x*11+z*6)*.08+Math.sin(y*15+x*4)*.055;
    const radius=.86+fracture+.14*Math.cos(z*6-y*2.3);
    // Angular shoulders, inclined bedding and a broken crest instead of a spherical cap.
    const crest=Math.min(y,.61+.14*x-.18*z+.09*Math.sin(7*x));
    pos.setXYZ(i,x*radius+.23*crest,crest+fracture*.33,z*(radius-.12*y));
    const band=.74+.12*Math.sin(y*24+x*4-z*3)+.07*Math.cos(17*z+x*8);
    tones.push(band*.99,band*.97,band*.91);
  }
  stone.setAttribute('color',new THREE.Float32BufferAttribute(tones,3));
  stone.computeVertexNormals();
  return stone;
}

function addVenueEnvironment(group, track, mobile) {
  if (track.theme === 'mountain') {
    const poses = [];
    for (let s = 20; s < track.length; s += mobile ? 65 : 34) {
      const f = track.at(s);
      const side = Math.floor(s / 200) % 2 ? -1 : 1;
      const off = side * (track.apron + 15);
      const x = f.x + f.rx * off, z = f.z + f.rz * off;
      const nearest = track.nearest(x, z);
      if (Math.hypot(x - track.px[nearest], z - track.pz[nearest]) < 19) continue;
      poses.push({ x, z, y: f.y, h: 14 + 14 * (0.5 + 0.5 * Math.sin(s * 0.03)), angle: s * 0.014 });
    }
    const cliffs = new THREE.InstancedMesh(limestoneOutcrop(mobile?1:3), new THREE.MeshStandardMaterial({ color:0xbfb9a7, vertexColors:true, map:ridgeRockTexture(), roughness:.96 }), poses.length);
    const pose = new THREE.Object3D();
    poses.forEach((p, i) => {
      pose.position.set(p.x, p.y - p.h * .16, p.z);
      pose.rotation.set(0.15, p.angle, 0.08);
      pose.scale.set(11.5, p.h * .74, 10);
      pose.updateMatrix(); cliffs.setMatrixAt(i, pose.matrix);
    });
    cliffs.name = 'sierra-roadside-cliffs'; cliffs.castShadow = !mobile; cliffs.receiveShadow = true;
    group.add(cliffs);
  } else if (track.theme === 'harbor') {
    const b = track.bounds;
    const edge = b.maxZ + 55;
    const dock = new THREE.Mesh(new THREE.PlaneGeometry(b.maxX - b.minX + 650, b.maxZ - b.minZ + 300), new THREE.MeshStandardMaterial({ color: 0x6c7678, map: gravelTexture(), roughness: 0.95 }));
    dock.rotation.x = -Math.PI / 2;
    dock.position.set(b.cx, -0.22, b.cz - 95);
    const uv = dock.geometry.attributes.uv;
    for (let i = 0; i < uv.count; i++) { uv.setXY(i, uv.getX(i) * 80, uv.getY(i) * 50); }
    dock.name = 'port-concrete-quays'; dock.receiveShadow = true; group.add(dock);
    const sea = new THREE.Mesh(new THREE.PlaneGeometry(3500, 2200, 1, 1), new THREE.MeshStandardMaterial({ color: 0x48767a, roughness: 0.34, metalness: 0.18 }));
    sea.rotation.x = -Math.PI / 2; sea.position.set(b.cx, -2.2, edge + 1100); sea.name = 'port-open-sea'; group.add(sea);
    const quay = new THREE.Mesh(new THREE.BoxGeometry(3500, 3, 4), new THREE.MeshStandardMaterial({ color: 0x8e9690, roughness: 0.93 }));
    quay.position.set(b.cx, -1.6, edge); quay.name = 'port-seawall'; group.add(quay);
    const count = mobile ? 12 : 24;
    const facade=warehouseFacade();
    const buildings = new THREE.InstancedMesh(warehouseBox(), new THREE.MeshStandardMaterial({map:facade, color:0xc0c7c6, roughness: 0.78, metalness: 0.1 }), count);
    const pose = new THREE.Object3D();
    for (let i = 0; i < count; i++) {
      const h = 12 + (i % 5) * 7;
      pose.position.set(b.minX - 100 + (i / count) * (b.maxX - b.minX + 200), h / 2 - 0.3, b.minZ - 120 - (i % 3) * 36);
      pose.scale.set(28 + (i % 3) * 9, h, 30); pose.updateMatrix(); buildings.setMatrixAt(i, pose.matrix);
    }
    buildings.name = 'port-industrial-skyline'; buildings.receiveShadow = true; group.add(buildings);
    const sheds = new THREE.InstancedMesh(warehouseBox(), new THREE.MeshStandardMaterial({map:facade, color:0xffffff, roughness: 0.82, metalness: 0.12 }), 4);
    const palette = [0x758a91, 0xab7860, 0x889a9b, 0x8b9277];
    const color = new THREE.Color();
    for (let i = 0; i < 4; i++) {
      const h = 21 + (i % 2) * 10;
      pose.position.set(-275 + i * 160, h / 2 - 0.2, 120);
      pose.scale.set(58, h, 38); pose.updateMatrix(); sheds.setMatrixAt(i, pose.matrix);
      sheds.setColorAt(i, color.setHex(palette[i]));
    }
    sheds.name = 'port-waterfront-warehouses'; sheds.receiveShadow = true; group.add(sheds);
  }
}

// Shallow ribs, doors and lower corrosion are baked once into each shipping box.
// One baked facade per industrial district. Window frames and roller-door slats
// stay in the diffuse map, so the skyline remains two instanced draws.
function warehouseFacade() {
  const c=document.createElement('canvas');c.width=512;c.height=256;
  const g=c.getContext('2d');
  g.fillStyle='#d7d8d2';g.fillRect(0,0,512,256);
  for(let x=0;x<512;x+=8){g.fillStyle='#bdbeb7';g.fillRect(x,10,1,219);}
  g.fillStyle='#90948f';g.fillRect(0,227,512,29);
  g.fillStyle='#a9aca8';g.fillRect(0,0,512,9);
  for(let x=13;x<510;x+=32){
    g.fillStyle='#8c9492';g.fillRect(x,53,25,34);
    g.fillStyle='#546366';g.fillRect(x+2,55,21,28);
    g.fillStyle='#829194';g.fillRect(x+3,55,18,9);
    g.fillStyle='#d5d7cf';g.fillRect(x+12,55,2,28);
  }
  for(const x of [32,178,325]){
    g.fillStyle='#565f60';g.fillRect(x,153,115,81);
    for(let y=157;y<231;y+=6){g.fillStyle='#828c88';g.fillRect(x+4,y,107,4);}
  }
  const map=new THREE.CanvasTexture(c);map.colorSpace=THREE.SRGBColorSpace;map.anisotropy=4;return map;
}
function warehouseBox() {
  const box=new THREE.BoxGeometry(1,1,1);
  const {normal,uv}=box.attributes;
  for(let i=0;i<normal.count;i++)if(Math.abs(normal.getY(i))>.9)uv.setXY(i,.01,.94);
  return box;
}

function containerCladding() {
  const canvas=document.createElement('canvas');
  canvas.width=256;canvas.height=128;
  const c=canvas.getContext('2d');
  c.fillStyle='#f5f4ee';c.fillRect(0,0,256,128);
  for(let x=5;x<251;x+=10){
    c.fillStyle='#bebfba';c.fillRect(x,6,3,114);
    c.fillStyle='#ffffff';c.fillRect(x+3,6,2,114);
  }
  c.fillStyle='#a0a5a0';c.fillRect(2,4,252,3);c.fillRect(2,120,252,5);
  const map=new THREE.CanvasTexture(canvas);map.colorSpace=THREE.SRGBColorSpace;return map;
}

// Low-cost architectural landmarks. All steelwork and painted panels at a venue
// share a single box mesh with per-instance colours.
function addVenueStructures(group,track) {
  const parts=[];
  function at(distance,offset,build) {
    const frame=track.at(distance);
    const x=frame.x+frame.rx*offset,z=frame.z+frame.rz*offset;
    const nearest=track.nearest(x,z);
    if(Math.hypot(x-track.px[nearest],z-track.pz[nearest])<track.apron+6)return;
    const heading=Math.atan2(frame.tx,frame.tz);
    const base=track.theme==='harbor'?-.16:besideY(track,nearest,offset);
    build((across,up,along,w,h,l,color)=>{
      parts.push({x:x+frame.rx*across+frame.tx*along,y:base+up,z:z+frame.rz*across+frame.tz*along,w,h,l,heading,color});
    });
  }
  if(track.theme==='park'){
    // Glazed marshal posts identify sectors without a screen-space marker.
    for(const fraction of [.085,.39,.73])at(track.length*fraction,track.apron+11,box=>{
      box(0,.95,0,3.5,1.9,5.1,0xcbc6ad);
      box(0,2.55,0,3.35,1.35,4.9,0x516c70);
      box(0,3.33,0,4.4,.24,5.9,0x48604a);
      for(const end of [-2.2,0,2.2])box(-1.7,2.55,end,.14,1.4,.14,0xe0dfd1);
    });
  }else if(track.theme==='harbor'){
    // Quayside loading booms form an identifiable silhouette beside the first straight.
    for(const distance of [105,170,235])at(distance,track.apron+39,box=>{
      for(const a of [-7,7])for(const z of [-4,4])box(a,9,z,.95,18,1.1,0x657e80);
      box(-3,18.4,0,33,1.25,8.9,0xaa7653);
      box(-11,16.9,0,4,2,3.7,0x879799);
      box(-11,12.5,0,.1,8,.13,0x494d49);
      box(-11,8.5,0,4.5,.5,1.4,0xb18e59);
    });
  }else if(track.theme==='mountain'){
    // Short snow poles follow the edge of the pass; the bend remains legible against rock.
    for(let d=12;d<track.length;d+=29)for(const side of [-1,1]){
      const f=track.at(d),off=side*(track.apron+1.4);
      const x=f.x+f.rx*off,z=f.z+f.rz*off,y=besideY(track,Math.floor(d/track.ds)%track.n,off);
      parts.push({x,y:y+.58,z,w:.16,h:1.16,l:.16,heading:0,color:0xe7e6db});
      parts.push({x,y:y+1.26,z,w:.17,h:.2,l:.17,heading:0,color:0xaa4832});
    }
  }else if(track.theme==='drag'){
    // Low trackside timing huts look onto the staging lanes and finish.
    for(const d of [60,402])at(d,track.apron+11,box=>{
      box(0,1.4,0,5.8,2.8,7.8,0xc4bfb1);
      box(-2.92,1.9,0,.1,.95,6.6,0x455d65);
      box(0,2.94,0,6.6,.26,8.6,0x57645b);
    });
  }
  if(!parts.length)return;
  const blocks=instancedParts(new THREE.BoxGeometry(1,1,1),
    new THREE.MeshStandardMaterial({color:0xffffff,roughness:.84}),parts,(pose,item)=>{
      pose.position.set(item.x,item.y,item.z);pose.scale.set(item.w,item.h,item.l);pose.rotation.y=item.heading;
    },(color,item)=>color.setHex(item.color),false);
  blocks.name='venue-architecture';group.add(blocks);
}

function addTrackLandmarks(group, track, mobile = false) {
  if (track.theme === 'mountain') {
    const geometry = limestoneOutcrop(mobile?1:2);
    const material = new THREE.MeshStandardMaterial({color:0xffffff,map:ridgeRockTexture(),vertexColors:true,roughness:.97});
    const count = mobile ? 14 : 28;
    const rocks = new THREE.InstancedMesh(geometry, material, count);
    const xform = new THREE.Object3D();
    const tint = new THREE.Color();
    for (let i = 0; i < count; i++) {
      const s = track.length * (i + 0.5) / count;
      const f = track.at(s);
      const side = i % 2 ? 1 : -1;
      const off = side * (track.apron + 24 + (i % 4) * 6);
      const h = 8 + (i % 5) * 3.2;
      xform.position.set(f.x + f.rx * off, besideY(track, f.index ?? Math.floor(s / track.ds), off) + h * 0.32, f.z + f.rz * off);
      xform.rotation.set((i % 3) * 0.08, Math.atan2(f.tx, f.tz) + i * 0.61, (i % 2 ? 1 : -1) * 0.11);
      xform.scale.set(7 + (i % 3) * 2.2, h, 6 + (i % 4) * 1.8);
      xform.updateMatrix();
      rocks.setMatrixAt(i, xform.matrix);
      tint.setHSL(0.09 + (i % 4) * 0.012, 0.08, 0.28 + (i % 3) * 0.045);
      rocks.setColorAt(i, tint);
    }
    rocks.name = 'sierra-alta-rock-spires';
    rocks.castShadow = !mobile;
    rocks.receiveShadow = true;
    rocks.instanceMatrix.needsUpdate = true;
    if (rocks.instanceColor) rocks.instanceColor.needsUpdate = true;
    group.add(rocks);

    // One high, open rock cut frames a real mountain road landmark without adding collision walls.
    const f = track.at(track.length * 0.56);
    const yaw = Math.atan2(-f.tx, -f.tz);
    const arch = new THREE.Group();
    arch.position.set(f.x, f.y, f.z);
    arch.rotation.y = yaw;
    const concrete=new THREE.MeshStandardMaterial({color:0xb9b8a9,roughness:.91,map:ridgeRockTexture()});
    const span=track.halfWidth*2+11,deckLength=22;
    const roof=new THREE.Mesh(new THREE.BoxGeometry(span,1.1,deckLength),concrete);
    roof.position.y=8.3;arch.add(roof);
    const posts=[];
    for(const side of [-1,1])for(const z of [-9,-3,3,9])posts.push({x:side*(span/2-1.1),z});
    arch.add(instancedParts(new THREE.BoxGeometry(.95,8.2,1.1),concrete,posts,(pose,post)=>{
      pose.position.set(post.x,3.9,post.z);
    },null,!mobile));
    const beams=instancedParts(new THREE.BoxGeometry(span-.8,.6,.9),concrete,[-9,-3,3,9],(pose,z)=>{
      pose.position.set(0,7.5,z);
    },null,!mobile);
    arch.add(beams);
    arch.name = 'sierra-alta-rock-cut';
    arch.traverse((node) => { if (node.isMesh) { node.castShadow = !mobile; node.receiveShadow = true; } });
    group.add(arch);
  } else if (track.theme === 'harbor') {
    const box = new THREE.BoxGeometry(1, 1, 1);
    const containerMat = new THREE.MeshStandardMaterial({ map:containerCladding(), color: 0xffffff, roughness: 0.76, metalness: 0.08 });
    const palette = [0xc75c45, 0x3d7185, 0xd3a34c, 0x566b58, 0x9a604e];
    const containers = new THREE.InstancedMesh(box, containerMat, mobile ? 10 : 20);
    const xform = new THREE.Object3D();
    const tint = new THREE.Color();
    for (let i = 0; i < containers.count; i++) {
      const s = track.length * (0.08 + 0.84 * ((i * 0.61803398875) % 1));
      const f = track.at(s);
      const side = i % 2 ? 1 : -1;
      const off = side * (track.apron + 30 + Math.floor(i / 5) * 7);
      const height = i % 3 ? 2.7 : 5.4;
      xform.position.set(track.bounds.minX + 80 + (i % 5) * 175, height / 2 - 0.2, track.bounds.minZ - 40 - Math.floor(i / 5) * 16);
      xform.rotation.set(0, Math.atan2(-f.tx, -f.tz), 0);
      xform.scale.set(i % 4 ? 12 : 15, height, 2.8);
      xform.updateMatrix();
      containers.setMatrixAt(i, xform.matrix);
      tint.setHex(palette[i % palette.length]);
      containers.setColorAt(i, tint);
    }
    containers.name = 'port-aurora-container-yards';
    containers.castShadow = !mobile;
    containers.receiveShadow = true;
    containers.instanceMatrix.needsUpdate = true;
    if (containers.instanceColor) containers.instanceColor.needsUpdate = true;
    group.add(containers);

    const steel = new THREE.MeshStandardMaterial({ color: 0x53656c, roughness: 0.58, metalness: 0.46 });
    const craneSites = [track.length * 0.25, track.length * 0.72];
    for (const s of craneSites) {
      const f = track.at(s);
      const crane = new THREE.Group();
      crane.position.set(track.bounds.minX + (s / track.length) * (track.bounds.maxX - track.bounds.minX), -0.2, track.bounds.maxZ + 31);
      crane.rotation.y = 0;
      const width = 26;
      for (const side of [-1, 1]) {
        const leg = new THREE.Mesh(new THREE.BoxGeometry(1.3, 22, 1.4), steel);
        leg.position.set(side * width * 0.38, 11, 0);
        crane.add(leg);
      }
      const beam = new THREE.Mesh(new THREE.BoxGeometry(width, 1.8, 2.1), steel);
      beam.position.set(0, 22, 0);
      const trolley = new THREE.Mesh(new THREE.BoxGeometry(4.2, 1.2, 3.6), new THREE.MeshStandardMaterial({ color: 0xd1993d, roughness: 0.64, metalness: 0.24 }));
      trolley.position.set(5, 20.4, 0);
      const cable = new THREE.Mesh(new THREE.BoxGeometry(0.12, 7.5, 0.12), steel);
      cable.position.set(5, 16.1, 0);
      const hook = new THREE.Mesh(new THREE.BoxGeometry(2.4, 0.6, 2), steel);
      hook.position.set(5, 12.2, 0);
      crane.add(beam, trolley, cable, hook);
      crane.name = 'port-aurora-gantry-crane';
      crane.traverse((node) => { if (node.isMesh) { node.castShadow = !mobile; node.receiveShadow = true; } });
      group.add(crane);
    }
  }
}

/** A mast is a tapered tube, a head frame, and an array of lamps aimed at the road. Instanced
 *  three ways rather than one group per tower, or seven towers cost a hundred draw calls. */
function addFloodlights(group, track, quality) {
  const steel = new THREE.MeshStandardMaterial({ color: 0xb3b9c2, roughness: 0.66, metalness: 0.1 });
  const lampMat = new THREE.MeshStandardMaterial({
    color: 0x22262c, emissive: 0xfff3d2, emissiveIntensity: 0.5, roughness: 0.4, metalness: 0.1,
  });
  const sites = [];
  const spots = [
    [300, 1], [520, -1], [760, 1], [1000, -1],
    [1260, 1], [1520, -1], [1780, 1], [2040, -1], [2320, 1], [2560, -1],
  ];
  for (const [i, side] of spots) {
    // Keep 24 m lighting masts out of the start camera's near field. The first mast at 36 m
    // filled the left third of the frame during grid formation, reading as a clipped blue wall.
    const fromStart = Math.min(i % track.n, track.n - (i % track.n));
    if (fromStart < 150) continue;
    const off = 18.5 * side;
    if (i < 360 && side < 0) continue;
    if (i > 70 && i < 265 && side > 0) continue;
    sites.push({ i: i % track.n, off, h: 24 });
  }
  const masts = instancedParts(
    new THREE.CylinderGeometry(0.32, 0.72, 1, 8), steel, sites,
    (d, p) => {
      d.position.set(track.px[p.i] + track.rx[p.i] * p.off, besideY(track, p.i, p.off) + p.h / 2, track.pz[p.i] + track.rz[p.i] * p.off);
      d.scale.set(1, p.h, 1);
    },
    (c) => c.setRGB(0.66, 0.69, 0.73), highTier(quality)
  );
  masts.receiveShadow = true;
  group.add(masts);

  const COLS = 6;
  const ROWS = 3;
  const PITCH = 0.8;
  const rigs = [];
  const lamps = [];
  for (const p of sites) {
    const i = p.i;
    const inward = -Math.sign(p.off);
    const rig = new THREE.Object3D();
    rig.position.set(track.px[i] + track.rx[i] * p.off, besideY(track, i, p.off), track.pz[i] + track.rz[i] * p.off);
    rig.rotation.y = Math.atan2(track.rx[i] * inward, track.rz[i] * inward);
    const head = new THREE.Object3D();
    head.position.set(0, p.h, 0);
    head.rotation.x = 0.46;
    rig.add(head);
    rigs.push(rig);
    for (let a = 0; a < COLS; a++) {
      for (let b = 0; b < ROWS; b++) lamps.push({ rig: rigs.length - 1, a, b });
    }
  }
  for (const r of rigs) r.updateMatrixWorld(true);
  const d = new THREE.Object3D();
  const place = (l, ox, oy, oz) => {
    d.position.set((l.a - (COLS - 1) / 2) * PITCH + ox, (l.b - (ROWS - 1) / 2) * PITCH + oy, oz);
    d.rotation.set(0, 0, 0);
    d.scale.setScalar(1);
    d.updateMatrix();
    return rigs[l.rig].children[0].matrixWorld.clone().multiply(d.matrix);
  };

  const fill = (geo, mat, list, matrixOf, colourOf) => {
    const m = new THREE.InstancedMesh(geo, mat, Math.max(1, list.length));
    list.forEach((it, idx) => m.setMatrixAt(idx, matrixOf(it)));
    if (colourOf) list.forEach((it, idx) => m.setColorAt(idx, colourOf(new THREE.Color(), it)));
    m.instanceMatrix.needsUpdate = true;
    if (m.instanceColor) m.instanceColor.needsUpdate = true;
    m.frustumCulled = false;
    group.add(m);
    return m;
  };

  // the trough behind the lamps, so the array is a fitting and not a sheet of white in the sky
  fill(
    new THREE.BoxGeometry(COLS * PITCH + 0.5, ROWS * PITCH + 0.5, 0.3),
    new THREE.MeshStandardMaterial({ color: 0x929aa3, roughness: 0.72, metalness: 0.08 }),
    lamps, (l) => place(l, 0, 0, -0.3)
  );
  fill(
    new THREE.BoxGeometry(0.56, 0.56, 0.22), lampMat, lamps, (l) => place(l, 0, 0, 0)
  );
  // two collars and a service platform: a plain tube is a flagpole, not a lighting mast
  fill(
    new THREE.BoxGeometry(1.9, 0.16, 1.9), steel, sites,
    (p) => {
      d.position.set(track.px[p.i] + track.rx[p.i] * p.off, besideY(track, p.i, p.off) + p.h - 1.1, track.pz[p.i] + track.rz[p.i] * p.off);
      d.rotation.set(0, 0, 0);
      d.scale.setScalar(1);
      d.updateMatrix();
      return d.matrix.clone();
    }
  );
}

/**
 * The countdown boards. They belong on the outside of the corner, in the order the driver meets
 * them, and they are stacked one-two-three-four deep for 200-150-100-50: at 150 metres the number
 * itself is unreadable, and the count of boards is what actually tells you how hard to brake.
 */
function addBrakeBoards(group, track) {
  const postMat = new THREE.MeshStandardMaterial({ color: 0xc9ccd1, roughness: 0.8 });
  const corners = [];
  let run = -1;
  for (let i = 0; i < track.n; i++) {
    const hard = track.radius[i] < 105;
    if (hard && run < 0) run = i;
    if (!hard && run >= 0) {
      if (i - run > 24) corners.push(run + Math.round((i - run) / 2));
      run = -1;
    }
  }
  const PLAN = [[200, 200, 1], [150, 150, 2], [100, 100, 3], [50, 50, 4]];
  const posts = [];
  const byLabel = new Map(PLAN.map(([l]) => [l, []]));
  for (const apex of corners) {
    const side = -Math.sign(track.curv[apex] || 1);
    for (const [label, back, count] of PLAN) {
      const i = (apex - back + track.n) % track.n;
      const off = (track.apron + 0.8) * side;
      const base = {
        x: track.px[i] + track.rx[i] * off,
        y: besideY(track, i, off),
        z: track.pz[i] + track.rz[i] * off,
        yaw: Math.atan2(-track.tx[i], -track.tz[i]),
        count,
      };
      posts.push(base);
      for (let k = 0; k < count; k++) byLabel.get(label).push({ ...base, k });
    }
  }
  group.add(instancedParts(
    new THREE.CylinderGeometry(0.06, 0.06, 1, 5), postMat, posts,
    (d, p) => {
      const h = 1.05 + (p.count - 1) * 0.84 + 0.52;
      d.position.set(p.x, p.y + h / 2, p.z);
      d.rotation.order = 'YXZ';
      d.rotation.set(0, p.yaw, 0);
      d.scale.set(1, h, 1);
    },
    (c) => c.setRGB(0.74, 0.75, 0.77), false
  ));
  for (const [label, list] of byLabel) {
    group.add(instancedParts(
      new THREE.PlaneGeometry(0.84, 0.84),
      new THREE.MeshStandardMaterial({ map: distanceBoardTexture(label), roughness: 0.82, side: THREE.DoubleSide }),
      list,
      (d, p) => {
        d.position.set(p.x, p.y + 1.05 + p.k * 0.84, p.z);
        d.rotation.order = 'YXZ';
        d.rotation.set(-0.13, p.yaw, 0);
        d.scale.setScalar(1);
      },
      (c) => c.setRGB(1, 1, 1), false
    ));
  }
}

function glassMat() {
  return new THREE.MeshStandardMaterial({ color: 0x16222e, roughness: 0.12, metalness: 0.75, envMapIntensity: 1.4 });
}

function buildPitBuilding(track, shadowed, paint, steel, glass) {
  const f = track.at(170);
  const g = new THREE.Group();
  const LEN = 150;
  const DEPTH = 16;
  const body = paint;
  // the garages face the track from behind the barrier. Kept to 150 m and well clear: the
  // building is straight, the circuit is not, and a longer block starts cutting into the corridor.
  const block = new THREE.Mesh(new THREE.BoxGeometry(DEPTH, 7, LEN), body);
  block.position.y = 3.5;
  const roof = new THREE.Mesh(new THREE.BoxGeometry(DEPTH + 1.6, 0.6, LEN + 1.4), steel);
  roof.position.y = 7.3;
  const hosp = new THREE.Mesh(new THREE.BoxGeometry(DEPTH - 2, 4.6, 104), glass);
  hosp.position.set(1.2, 9.8, -14);
  const hospRoof = new THREE.Mesh(new THREE.BoxGeometry(DEPTH, 0.5, 108), body);
  hospRoof.position.set(1.2, 12.3, -14);
  g.add(block, roof, hosp, hospRoof);

  // Break the two long box faces into the cues of a real pit complex: a dark glass grid upstairs,
  // a continuous illuminated pit-wall fascia, and a service-coloured plinth at ground level.
  // Instancing keeps the added architecture to a few draw calls even at the cinematic preset.
  const facadeX = -DEPTH / 2 - 0.11;
  const mullions = [];
  for (let z = -64; z <= 64; z += 10.5) mullions.push({ z });
  const mullion = instancedParts(
    new THREE.BoxGeometry(0.18, 4.35, 0.2), steel, mullions,
    (d, p) => { d.position.set(facadeX + 1.4, 9.8, p.z - 14); },
    (c) => c.setRGB(0.56, 0.62, 0.67), false
  );
  mullion.name = 'pit-control-room-mullions';
  const sill = new THREE.Mesh(new THREE.BoxGeometry(0.22, 0.24, 106), steel);
  sill.position.set(facadeX + 1.4, 7.48, -14);
  const pitSign = new THREE.Mesh(
    new THREE.PlaneGeometry(LEN - 10, 1.34),
    new THREE.MeshBasicMaterial({ map: pitBuildingSignTexture(), side: THREE.DoubleSide, toneMapped: false })
  );
  pitSign.position.set(facadeX - 0.04, 6.78, 0);
  pitSign.rotation.y = -Math.PI / 2;
  const plinth = new THREE.Mesh(
    new THREE.BoxGeometry(0.34, 0.55, LEN - 2),
    new THREE.MeshStandardMaterial({ color: 0x202932, roughness: 0.42, metalness: 0.55, envMapIntensity: 0.9 })
  );
  plinth.position.set(facadeX - 0.08, 0.34, 0);
  g.add(mullion, sill, pitSign, plinth);

  // bay openings: dark recesses rather than a flat wall with stripes painted on it, so the
  // shadow inside a half-open garage is there when the sun moves
  const bays = [];
  for (let z = -LEN / 2 + 7; z < LEN / 2 - 5; z += 11.5) bays.push({ z });
  const openings = instancedParts(
    new THREE.PlaneGeometry(8.6, 4.9), shadowed, bays,
    (d, b) => { d.position.set(-DEPTH / 2 - 0.04, 2.55, b.z); d.rotation.set(0, -Math.PI / 2, 0); },
    (c) => c.setRGB(1, 1, 1), false
  );
  g.add(openings);
  const fins = instancedParts(
    new THREE.BoxGeometry(0.9, 6.4, 0.7), body, bays,
    (d, b) => { d.position.set(-DEPTH / 2 - 0.3, 3.2, b.z + 5.75); },
    (c) => c.setRGB(0.86, 0.87, 0.89), true
  );
  fins.receiveShadow = true;
  g.add(fins);
  const awning = new THREE.Mesh(new THREE.BoxGeometry(3.4, 0.3, LEN), steel);
  awning.position.set(-DEPTH / 2 - 1.9, 6.6, 0);
  awning.rotation.z = 0.06;
  g.add(awning);

  const bayLights = instancedParts(
    new THREE.BoxGeometry(0.12, 0.08, 4.6),
    new THREE.MeshStandardMaterial({ color: 0xc5e2e9, emissive: 0x74cfe0, emissiveIntensity: 0.36, roughness: 0.32 }),
    bays,
    (d, b) => { d.position.set(-DEPTH / 2 - 0.18, 5.22, b.z); },
    (c) => c.setRGB(0.72, 0.86, 0.92), false
  );
  bayLights.name = 'pit-garage-work-lights';
  g.add(bayLights);

  const tower = new THREE.Mesh(new THREE.BoxGeometry(10, 13, 13), body);
  tower.position.set(2, 6.5, LEN / 2 - 2);
  const cab = new THREE.Mesh(new THREE.BoxGeometry(13.5, 4.6, 16.5), glass);
  cab.position.set(1.4, 15, LEN / 2 - 2);
  const cap = new THREE.Mesh(new THREE.BoxGeometry(15, 0.5, 18), steel);
  cap.position.set(1.4, 17.5, LEN / 2 - 2);
  g.add(tower, cab, cap);

  g.traverse((o) => { if (o.isMesh) { o.castShadow = true; o.receiveShadow = true; } });
  placeBesideTrack(g, f, 28, -2.6);
  return g;
}

/**
 * Rows of heads, not television static. Canvas X runs up the rake and Y along the stand, so a
 * row of spectators is a vertical strip: the riser shows through as a dark line, then a band of
 * shoulders, then the next riser.
 */
function crowdTexture() {
  const W = 512;
  const H = 128;
  const c = document.createElement('canvas');
  c.width = W;
  c.height = H;
  const x = c.getContext('2d');
  x.fillStyle = '#1d222a';
  x.fillRect(0, 0, W, H);
  const seats = ['#8d3640', '#3c4f6b', '#5a5f66', '#7d4a34', '#436055'];
  const cols = ['#eceae4', '#d8595c', '#5aa7d8', '#e3c15a', '#8fd48f', '#c58fe0', '#f0f0f0',
    '#a3a7b0', '#7c5f4d', '#3f6f8f', '#d98f4a'];
  const ROWS = 16;
  const band = W / ROWS;
  for (let r = 0; r < ROWS; r++) {
    const bx = r * band;
    x.fillStyle = seats[((r / 3) | 0) % seats.length];
    x.fillRect(bx, 0, band, H);
    x.fillStyle = 'rgba(8,10,14,0.62)';
    x.fillRect(bx, 0, 7, H);
    for (let k = 0; k < 34; k++) {
      const px = bx + 9 + Math.random() * (band - 20);
      const py = Math.random() * (H - 6);
      x.fillStyle = cols[(Math.random() * cols.length) | 0];
      x.globalAlpha = 0.55 + Math.random() * 0.45;
      x.fillRect(px, py + 2.5, 10, 4.5);
      x.fillStyle = 'rgba(26,21,19,0.9)';
      x.fillRect(px + 2.6, py, 5, 3);
    }
  }
  x.globalAlpha = 1;
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  t.wrapS = THREE.ClampToEdgeWrapping;
  t.wrapT = THREE.RepeatWrapping;
  t.repeat.set(1, 8);
  return t;
}

function startGantry(track) {
  const g = new THREE.Group();
  const steel = new THREE.MeshStandardMaterial({ color: 0x252f38, roughness: 0.36, metalness: 0.62, envMapIntensity: 1.05 });
  const accent = new THREE.MeshStandardMaterial({ color: 0xb9d956, roughness: 0.3, metalness: 0.22, emissive: 0x3c4b14, emissiveIntensity: 0.28 });
  // legs outside the barriers, beam across the track: local X is the lateral axis here, so the
  // posts must sit on X and not on Z, or they land in the middle of the racing line.
  const span = track.apron + 1.8;
  const mk = (side) => {
    const t = new THREE.Mesh(new THREE.BoxGeometry(1.6, 12, 2.4), steel);
    t.position.set(side * span, 6, 0);
    t.castShadow = true;
    return t;
  };
  const beam = new THREE.Mesh(new THREE.BoxGeometry(span * 2, 3.4, 3.4), steel);
  beam.position.y = 12;
  beam.castShadow = true;
  const cap = new THREE.Mesh(new THREE.BoxGeometry(span * 2 - 0.5, 0.11, 3.52), accent);
  cap.position.set(0, 13.72, 0);
  const signBacking = new THREE.Mesh(new THREE.BoxGeometry(span * 2 - 2.8, 2.88, 0.16), steel);
  signBacking.position.set(0, 12, 1.82);
  const bannerMap = bannerTexture();
  const bannerGeometry = new THREE.PlaneGeometry(span * 2 - 3, 2.6);
  const bannerMaterial = new THREE.MeshBasicMaterial({
    map: bannerMap, toneMapped: false,
  });
  const banner = new THREE.Mesh(bannerGeometry, bannerMaterial);
  banner.position.set(0, 12, 1.91);
  // Put each sign outside its beam face. Standard depth testing keeps the sign
  // behind the cockpit roof and any intervening cars.
  const approachBanner = new THREE.Mesh(bannerGeometry, bannerMaterial);
  approachBanner.position.set(0, 12, -1.71);
  approachBanner.rotation.y = Math.PI;
  const lightBar = new THREE.Mesh(new THREE.BoxGeometry(4.4, 0.45, 0.42), steel);
  lightBar.position.set(0, 9.9, 1.35);
  const startLens = new THREE.MeshStandardMaterial({
    color: 0x9d2631, emissive: 0xff2638, emissiveIntensity: 0.48, roughness: 0.2, metalness: 0.08,
  });
  const startLamps = new THREE.InstancedMesh(new THREE.SphereGeometry(0.17, 16, 12), startLens, 5);
  const lampPose = new THREE.Object3D();
  for (let i = 0; i < 5; i++) {
    lampPose.position.set((i - 2) * 0.72, 9.9, 1.59);
    lampPose.updateMatrix();
    startLamps.setMatrixAt(i, lampPose.matrix);
  }
  startLamps.instanceMatrix.needsUpdate = true;
  startLamps.name = 'start-lights';
  g.add(mk(1), mk(-1), beam, cap, signBacking, banner, approachBanner, lightBar, startLamps);
  const f = track.at(track.mode === 'drag' ? track.dragStartS : 0);
  g.position.set(f.x, f.y - 0.2, f.z);
  g.rotation.y = Math.atan2(f.tx, f.tz);
  return g;
}

function dragStripe(track, s, color) {
  const half = track.halfWidth;
  const f = track.at(s);
  const point = (lateral, along) => [
    f.x + f.rx * lateral + f.tx * along,
    f.y + 0.052,
    f.z + f.rz * lateral + f.tz * along,
  ];
  const positions = new Float32Array([
    ...point(-half, -1.1), ...point(half, -1.1),
    ...point(-half, 1.1), ...point(half, 1.1),
  ]);
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
  geometry.setIndex([0, 2, 1, 1, 2, 3]);
  geometry.computeVertexNormals();
  const stripe = new THREE.Mesh(geometry, new THREE.MeshBasicMaterial({ color, side: THREE.DoubleSide, toneMapped: false }));
  stripe.name = s < track.dragStartS + 10 ? 'drag-stage-line' : 'drag-quarter-mile-finish';
  stripe.renderOrder = 3;
  return stripe;
}

function dragStartTree(track) {
  const tree = new THREE.Group();
  tree.name = 'drag-start-tree';
  const frame = track.at(track.dragStartS+13);
  tree.position.set(frame.x, frame.y, frame.z);
  tree.rotation.y = Math.atan2(frame.tx, frame.tz) + Math.PI;
  const post = new THREE.Mesh(
    new THREE.CylinderGeometry(0.09, 0.16, 4.8, 8),
    new THREE.MeshStandardMaterial({ color: 0x303a3e, roughness: 0.52, metalness: 0.48 })
  );
  post.position.y = 2.4;
  tree.add(post);
  const housing = new THREE.Mesh(
    new THREE.BoxGeometry(0.84, 2.5, 0.42),
    new THREE.MeshStandardMaterial({ color: 0x11181c, roughness: 0.36, metalness: 0.32 })
  );
  housing.position.set(0, 4.6, 0.17);
  tree.add(housing);
  const amber = [];
  const makeLamp = (color, y) => {
    const material = new THREE.MeshStandardMaterial({
      color, emissive: color, emissiveIntensity: 0.015, roughness: 0.2, metalness: 0.04,
    });
    const lamp = new THREE.Mesh(new THREE.SphereGeometry(0.23, 12, 8), material);
    lamp.position.set(0, y, 0.43);
    tree.add(lamp);
    return lamp;
  };
  amber.push(makeLamp(0xffa12f, 5.35), makeLamp(0xffa12f, 4.72), makeLamp(0xffa12f, 4.09));
  const green = makeLamp(0x69e28f, 3.31);
  const red = makeLamp(0xff4952, 2.68);
  tree.userData.dragLamps = { amber, green, red };
  return tree;
}

function dragLaneMarkings(track) {
  const positions = [];
  const indices = [];
  const add = (s, length, offset, width) => {
    const a = track.at(s);
    const b = track.at(s + length);
    const base = positions.length / 3;
    for (const [f, side] of [[a, -1], [a, 1], [b, -1], [b, 1]]) {
      const lateral = offset + side * width * 0.5;
      positions.push(f.x + f.rx * lateral, f.y + 0.06, f.z + f.rz * lateral);
    }
    indices.push(base, base + 2, base + 1, base + 1, base + 2, base + 3);
  };
  // Outbound lane boundaries and a broken centre line make the side-by-side start unmistakable.
  for (const offset of [-5.15, 5.15]) add(3, 522, offset, 0.12);
  const finishS = track.dragStartS + 402.336;
  for (let s = track.dragStartS + 4; s < finishS; s += 8) add(s, Math.min(4, finishS - s), 0, 0.12);
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
  geometry.setIndex(indices);
  geometry.computeVertexNormals();
  const marking = new THREE.Mesh(geometry, new THREE.MeshBasicMaterial({
    color: 0xe8eadf, side: THREE.DoubleSide, toneMapped: false,
  }));
  marking.name = 'drag-two-lane-markings';
  marking.renderOrder = 3;
  return marking;
}

let dragTimingBoardMap = null;
function dragTimingTexture() {
  if (dragTimingBoardMap) return dragTimingBoardMap;
  const canvas = document.createElement('canvas');
  canvas.width = 768;
  canvas.height = 256;
  const ctx = canvas.getContext('2d');
  const bg = ctx.createLinearGradient(0, 0, 768, 256);
  bg.addColorStop(0, '#0b1318');
  bg.addColorStop(0.55, '#1a272d');
  bg.addColorStop(1, '#080e12');
  ctx.fillStyle = bg;
  ctx.fillRect(0, 0, 768, 256);
  ctx.fillStyle = '#b9d956';
  ctx.fillRect(0, 0, 768, 9);
  ctx.fillRect(0, 247, 768, 9);
  ctx.fillStyle = 'rgba(185,217,86,.12)';
  ctx.fillRect(0, 32, 768, 3);
  ctx.fillRect(0, 218, 768, 3);
  ctx.fillStyle = '#f3f5ee';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.font = '800 49px Segoe UI, Arial, sans-serif';
  ctx.fillText('APEX  ·  DRAG CONTROL', 384, 82);
  ctx.fillStyle = '#d5e88e';
  ctx.font = '900 76px Segoe UI, Arial, sans-serif';
  ctx.fillText('402.336 m', 384, 163);
  dragTimingBoardMap = new THREE.CanvasTexture(canvas);
  dragTimingBoardMap.colorSpace = THREE.SRGBColorSpace;
  dragTimingBoardMap.anisotropy = 4;
  dragTimingBoardMap.userData.apexShared = true;
  return dragTimingBoardMap;
}

/** A purpose-built drag venue: timing boards beyond the stripe and evenly spaced LED poles. */
function addDragScenery(group, track, quality, mobile) {
  const poleGeo = new THREE.CylinderGeometry(0.11, 0.22, 8.6, mobile ? 6 : 8);
  const poleMat = new THREE.MeshStandardMaterial({ color: 0x737f82, roughness: 0.62, metalness: 0.5 });
  const armGeo = new THREE.BoxGeometry(4.6, 0.16, 0.18);
  const armMat = new THREE.MeshStandardMaterial({ color: 0x8d9999, roughness: 0.52, metalness: 0.42 });
  const lampGeo = new THREE.BoxGeometry(1.35, 0.2, 0.55);
  const lampMat = new THREE.MeshBasicMaterial({ color: 0xdfffc0, toneMapped: false });
  const cadence = mobile ? 128 : 96;
  const lamps = [];
  for (let s=56;s<500;s+=cadence) {
    const frame=track.at(s);
    for(const side of [-1,1]) lamps.push({frame,side});
  }
  function mount(geometry, material, inward, height, cast) {
    const lights = instancedParts(geometry,material,lamps,(pose,{frame,side})=>{
      const offset=side*(track.apron+11-inward);
      pose.position.set(frame.x+frame.rx*offset,frame.y+height,frame.z+frame.rz*offset);
      pose.rotation.y=Math.atan2(frame.tx,frame.tz);
    },null,cast);
    group.add(lights);
  }
  mount(poleGeo,poleMat,0,4.3,!mobile);
  mount(armGeo,armMat,1.35,8.45,false);
  mount(lampGeo,lampMat,2.8,8.27,false);

  const boardGeo = new THREE.BoxGeometry(9.5, 3.8, 0.55);
  const boardBody = new THREE.MeshStandardMaterial({ color: 0x12191d, roughness: 0.4, metalness: 0.3 });
  const display = new THREE.MeshBasicMaterial({ map: dragTimingTexture(), side: THREE.DoubleSide, toneMapped: false });
  const displayGeo = new THREE.PlaneGeometry(9.1, 3.05);
  const finish = track.at(track.dragStartS + 414);
  const yaw = Math.atan2(finish.tx, finish.tz) + Math.PI;
  for (const side of [-1, 1]) {
    const sign = new THREE.Group();
    sign.position.set(
      finish.x + finish.rx * side * (track.apron + 6),
      finish.y + 5.9,
      finish.z + finish.rz * side * (track.apron + 6),
    );
    sign.rotation.y = yaw;
    const body = new THREE.Mesh(boardGeo, boardBody);
    body.castShadow = !mobile;
    const face = new THREE.Mesh(displayGeo, display);
    face.position.z = 0.29;
    sign.add(body, face);
    group.add(sign);
  }
}

function bannerTexture() {
  const c = document.createElement('canvas');
  c.width = 1024;
  c.height = 192;
  const x = c.getContext('2d');
  const bg = x.createLinearGradient(0, 0, 0, 192);
  bg.addColorStop(0, '#0b1117');
  bg.addColorStop(0.55, '#18232a');
  bg.addColorStop(1, '#090d12');
  x.fillStyle = bg;
  x.fillRect(0, 0, 1024, 192);
  x.fillStyle = '#b9d956';
  x.fillRect(0, 0, 1024, 8);
  x.fillStyle = '#d52836';
  x.fillRect(0, 184, 1024, 8);
  x.fillStyle = '#b9d956';
  for (let i = 0; i < 3; i++) {
    x.beginPath();
    x.moveTo(54 + i * 25, 40);
    x.lineTo(70 + i * 25, 40);
    x.lineTo(53 + i * 25, 152);
    x.lineTo(37 + i * 25, 152);
    x.closePath();
    x.fill();
  }
  x.fillStyle = '#f4f5ef';
  x.textAlign = 'left';
  x.textBaseline = 'middle';
  x.font = '900 98px "Segoe UI", Arial, sans-serif';
  x.fillText('APEX', 148, 88);
  x.fillStyle = '#b9d956';
  x.font = '700 25px "Segoe UI", Arial, sans-serif';
  x.letterSpacing = '10px';
  x.fillText('GRAND PRIX  ·  RACE CONTROL', 154, 150);
  x.textAlign = 'right';
  x.fillStyle = 'rgba(235,241,243,0.76)';
  x.font = '700 20px "Segoe UI", Arial, sans-serif';
  x.fillText('START / FINISH', 970, 100);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

let pitBuildingSignCache = null;
function pitBuildingSignTexture() {
  if (pitBuildingSignCache) return pitBuildingSignCache;
  const c = document.createElement('canvas');
  c.width = 1024;
  c.height = 128;
  const x = c.getContext('2d');
  const bg = x.createLinearGradient(0, 0, 1024, 0);
  bg.addColorStop(0, '#111920');
  bg.addColorStop(0.62, '#202b33');
  bg.addColorStop(1, '#121920');
  x.fillStyle = bg;
  x.fillRect(0, 0, 1024, 128);
  x.fillStyle = '#b9d956';
  x.fillRect(0, 0, 1024, 5);
  x.fillRect(0, 123, 1024, 5);
  x.fillStyle = '#b9d956';
  for (let i = 0; i < 3; i++) {
    x.beginPath();
    x.moveTo(32 + i * 15, 28);
    x.lineTo(42 + i * 15, 28);
    x.lineTo(30 + i * 15, 100);
    x.lineTo(20 + i * 15, 100);
    x.closePath();
    x.fill();
  }
  x.fillStyle = '#f3f5ee';
  x.textAlign = 'left';
  x.textBaseline = 'middle';
  x.font = '900 62px "Segoe UI", Arial, sans-serif';
  x.fillText('APEX RACING', 92, 58);
  x.fillStyle = '#aab7be';
  x.font = '600 17px "Segoe UI", Arial, sans-serif';
  x.letterSpacing = '5px';
  x.fillText('ENGINEERING  ·  PERFORMANCE  ·  RACE CONTROL', 96, 99);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  t.anisotropy = 4;
  t.userData.apexShared = true;
  pitBuildingSignCache = t;
  return pitBuildingSignCache;
}

export function buildTrack(track, quality = 'high', mobile = false, cinematic = false) {
  const group = new THREE.Group();
  group.name = 'track';
  const hw = track.halfWidth;
  const ap = track.apron;
  const ds = track.ds;
  // Rendering may be simplified on a low preset; TrackData and every physics lookup stay at full
  // one-metre resolution. Two-metre visual segments are below the pixel footprint on a phone.
  const meshStride = cinematic ? 1 : track.mode === 'drag' ? 3 : 2;

  const camber = (o) => track.crown * Math.max(0, 1 - (o / hw) ** 2);
  // Finer across-road sampling preserves the camber and the two polished tyre lanes at speed.
  // Phones keep the original vertex budget; desktop high/cinematic use the extra cross-sections.
  const ACROSS = mobile || quality === 'low' ? 12
    : cinematic ? 32 : highTier(quality) ? 18 : 14;
  const asphaltRails = [];
  for (let k = 0; k <= ACROSS; k++) asphaltRails.push(-hw + (2 * hw * k) / ACROSS);

  const asphaltMat = highTier(quality)
    ? new THREE.MeshPhysicalMaterial({
      map: asphaltTexture(quality, mobile),
      roughnessMap: asphaltRoughnessTexture(quality, mobile),
      normalMap: asphaltNormalTexture(quality, mobile),
      normalScale: new THREE.Vector2(mobile ? 0.14 : quality === 'cinematic' ? 0.22 : 0.19,
        mobile ? 0.14 : quality === 'cinematic' ? 0.22 : 0.19),
      roughness: 0.92,
      metalness: 0.025,
      clearcoat: 0.08,
      clearcoatRoughness: 0.74,
      side: THREE.DoubleSide,
      color: 0xb2b5bb,
      vertexColors: true,
      envMapIntensity: 0.82,
    })
    : new THREE.MeshStandardMaterial({
    map: asphaltTexture(quality, mobile),
    // The mobile/low tier keeps the scanned colour texture but skips two full-screen material
    // lookups. At phone resolution the micro-normal is barely resolved, while those samples are
    // paid for across every visible road pixel on every frame.
    ...(quality === 'low' ? {} : {
      roughnessMap: asphaltRoughnessTexture(quality, mobile),
      normalMap: asphaltNormalTexture(quality, mobile),
      normalScale: new THREE.Vector2(0.13, 0.13),
    }),
    roughness: 0.94, metalness: 0.02, side: THREE.DoubleSide,
    color: 0xb2b5bb, vertexColors: true, envMapIntensity: 0.82,
  });
  group.add(mesh(
    ribbonGeometry(track, asphaltRails, (o, i) => track.py[i] + 0.02 + camber(o),
      (o, i) => [(o + hw) / 6, (i * ds) / 6], null, (o, i) => asphaltColor(track, o, i), meshStride),
    asphaltMat
  ));

  // painted edge lines: coplanar with the crowned tarmac and lit like everything else, or they
  // float above the road as two unbearably bright slabs
  const lineMat = new THREE.MeshStandardMaterial({
    map: edgePaintTexture(), roughness: 0.52, metalness: 0.02, side: THREE.DoubleSide,
    polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2,
  });
  const LINE_W = 0.22;
  for (const side of [1, -1]) {
    const o = side * (hw - 0.42);
    group.add(mesh(
      ribbonGeometry(track, [o - LINE_W / 2, o + LINE_W / 2],
        (op, i) => track.py[i] + 0.024 + camber(op),
        (op, i) => [(op - o + LINE_W / 2) / LINE_W, (i * ds) / 8], null, null, meshStride),
      lineMat
    ));
  }

  // kerbs: raised red/white stripes inside slow corners
  const kerbMat = new THREE.MeshStandardMaterial({ map: kerbTexture(), roughness: 0.58, side: THREE.DoubleSide });
  const skipKerb = (i) => track.radius[i] > 250;
  for (const side of [1, -1]) {
    const rails = side > 0 ? [hw - 0.1, hw + track.kerbWidth] : [-hw - track.kerbWidth, -hw + 0.1];
    group.add(mesh(
      ribbonGeometry(
        track, rails,
        (o, i) => track.py[i] + 0.02 + camber(o) + (Math.abs(o) > hw + 0.2 ? 0.05 : 0)
          + 0.035 * Math.sin((i * ds) / 1.6),
        (o, i) => [(Math.abs(o) - hw + 0.1) / (track.kerbWidth + 0.1), (i * ds) / 4],
        skipKerb, null, meshStride
      ),
      kerbMat
    ));
  }

  // run-off apron, broken into rails so the fringe where it meets the tarmac can be dirtied
  const apronMat = new THREE.MeshStandardMaterial({
    map: track.theme==='park'?grassTexture():gravelTexture(), roughness:1, side:THREE.DoubleSide,
    color: track.theme==='park'?0xa7b399:track.theme === 'harbor' ? 0xbfc4c0 : track.theme === 'drag' ? 0xa5a39c : 0xc6b8a0, vertexColors: true,
  });
  for (const side of [-1,1]) {
    const rails=[hw-.1,hw+.4,(hw+ap)/2,ap].map(offset=>side*offset).sort((a,b)=>a-b);
    group.add(mesh(ribbonGeometry(track, rails, (o,i)=>track.py[i]-.025,
      (o,i)=>[(o+ap)/11,(i*ds)/11], null,(o,i)=>apronColor(track,o,i),meshStride),apronMat));
  }

  const grassMaps = !mobile && highTier(quality) ? grassGroundMaps(quality, mobile) : null;
  // The rolling infield already uses this authored turf normal/roughness pair. Reuse its pixels
  // for the track-side banks at a separate physical scale so close grass catches light without
  // repeating at the 750x world scale used by the distant terrain. Clones keep each UV scale local
  // to this material; mobile retains the single-sample grass path for its thermal budget.
  const bankNormal = grassMaps?.normalMap?.clone() ?? null;
  const bankRoughness = grassMaps?.roughnessMap?.clone() ?? null;
  for (const map of [bankNormal, bankRoughness]) {
    if (!map) continue;
    map.repeat.set(4, 4);
    map.anisotropy = 8;
    map.userData.apexShared = false;
  }
  const grassMat = new THREE.MeshStandardMaterial({
    map: track.theme === 'park' || track.theme === 'drag' ? grassTexture() : gravelTexture(),
    ...(bankNormal && bankRoughness ? {
      normalMap: bankNormal,
      normalScale: new THREE.Vector2(0.18, 0.18),
      roughnessMap: bankRoughness,
    } : {}),
    roughness: 1, side: THREE.DoubleSide, color: 0xffffff, vertexColors: true,
  });
  for (const side of [1, -1]) {
    const rails = skirtOffsets(track).map((o) => o * side);
    group.add(mesh(
      ribbonGeometry(
        track, rails,
        (o, i) => besideY(track, i, o),
        (o, i) => [Math.abs(o) / 11, (i * ds) / 11],
        null,
        (o, i) => fieldColor(track, o, i),
        meshStride
      ),
      grassMat
    ));
  }

  // retaining wall + sponsor boards
  const wallMat = new THREE.MeshStandardMaterial({ map: wallTexture(), roughness: 0.72, side: THREE.DoubleSide, color: 0xffffff });
  const capMat = new THREE.MeshStandardMaterial({ color: 0xdedfE3, roughness: 0.5, metalness: 0.3, side: THREE.DoubleSide });
  for (const side of [1, -1]) {
    const o = ap * side;
    group.add(mesh(verticalWall(track, o, track.wallHeight, (i) => track.py[i], side, meshStride), wallMat, { receive: true, cast: quality !== 'low' }));
    const cap = ribbonGeometry(
      track, [o - 0.22, o + 0.22],
      (op, i) => track.py[i] + track.wallHeight + 0.06,
      (op, i) => [op / 2, (i * ds) / 2], null, null, meshStride
    );
    group.add(mesh(cap, capMat));
  }

  // Fine road-side mesh and supports give the barriers proper height and scale in chase and
  // cockpit views. It is omitted only on the lowest preset; mobile uses shorter mesh and fewer
  // posts while keeping the same recognizable circuit silhouette.
  if (track.mode !== 'drag') addCatchFences(group, track, quality, mobile);

  // start / finish: squares stay square, so the tile is sized to the width of the road
  const sfLen = 4;
  const checkerMat = new THREE.MeshStandardMaterial({ map: checkerTexture(), roughness: 0.68, side: THREE.DoubleSide });
  const n = track.n;
  const sfStart = n - Math.round(sfLen / 2) % n;
  const sfGeo = (() => {
    const rows = Math.round(sfLen / ds);
    const pos = [];
    const uv = [];
    const idx = [];
    for (let r = 0; r <= rows; r++) {
      const i = (sfStart + r) % n;
      // same lateral rails as the tarmac: a single quad across 15 m would cut the chord of the
      // camber and sink straight through the road it is supposed to be painted on
      for (let k = 0; k <= ACROSS; k++) {
        const o = -hw + (2 * hw * k) / ACROSS;
        pos.push(track.px[i] + track.rx[i] * o, track.py[i] + 0.026 + camber(o), track.pz[i] + track.rz[i] * o);
        uv.push(k / ACROSS, (r * ds) / (hw * 2));
      }
    }
    for (let r = 0; r < rows; r++) {
      for (let k = 0; k < ACROSS; k++) {
        const a = r * (ACROSS + 1) + k;
        const b = a + 1;
        const c = a + ACROSS + 1;
        const d = c + 1;
        idx.push(a, b, d, a, d, c);
      }
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
    g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
    g.setIndex(idx);
    g.computeVertexNormals();
    return g;
  })();
  if (track.mode !== 'drag') group.add(mesh(sfGeo, checkerMat));
  group.add(track.mode === 'drag' ? dragStartTree(track) : startGantry(track));
  if (track.mode === 'drag') {
    group.add(dragStripe(track, track.dragStartS, 0xf2f4e9));
    group.add(dragStripe(track, track.dragStartS + 402.336, 0xe1c960));
    group.add(dragLaneMarkings(track));
  }

  if (track.mode === 'drag') addDragScenery(group, track, quality, mobile);
  else if (track.theme === 'park') addScenery(group, track, quality, mobile, cinematic && !mobile);
  else if (track.theme === 'mountain') {
    addTrees(group, track, quality, mobile, cinematic && !mobile);
    addDistantForest(group, track, quality, mobile);
    addBrakeBoards(group, track);
  }
  addVenueEnvironment(group, track, mobile);
  addTrackLandmarks(group, track, mobile);
  addVenueStructures(group,track);

  if (track.theme !== 'harbor') {
  const grassPbr = grassGroundMaps(quality, mobile);
  addTerrainTiles(group, rollingTerrain(track, quality, mobile),
    new THREE.MeshStandardMaterial({
      ...grassPbr,
      normalScale: new THREE.Vector2(highTier(quality) ? 0.2 : quality === 'medium' ? 0.15 : 0.1,
        highTier(quality) ? 0.2 : quality === 'medium' ? 0.15 : 0.1),
      roughness: 1,
      metalness: 0,
      color: 0xffffff,
      vertexColors: true,
    }),
    !mobile && quality !== 'low'
  );
  }

  if (track.theme !== 'harbor') group.add(distantHills(track, quality, mobile));
  if (track.mode !== 'drag' && !mobile && highTier(quality)) {
    const rubber = new THREE.Mesh(racingRubberGeometry(track), new THREE.MeshBasicMaterial({
      color: 0x34383b,
      vertexColors: true,
      transparent: true,
      opacity: 0.18,
      depthWrite: false,
      polygonOffset: true,
      polygonOffsetFactor: -2,
      polygonOffsetUnits: -2,
      side: THREE.DoubleSide,
      toneMapped: false,
      forceSinglePass: true,
    }));
    rubber.name = 'racing-line-rubber-deposits';
    rubber.renderOrder = 1;
    group.add(rubber);
  }
  return prepareStaticWorld(group);
}

/**
 * A continuous, folded mountain range with radial shoulders and atmospheric colour falloff. The
 * ridge closes exactly at its seam, and its small mesh remains effectively free beside the track.
 */
function ridgeRing(cx, cz, r0, spread, height, seed, segs, yTop, yBottom, hi, lo, quality, mobile = false) {
  const rng = rand(seed);
  const ph = [0, 1, 2, 3, 4, 5, 6, 7].map(() => rng() * Math.PI * 2);
  // Break the old repeating sine-wave skyline into separate, irregular summits. Each range has
  // its own seeded peaks, so the horizon reads as landforms instead of a ring of identical humps.
  // Desktop high/cinematic gets a more broken alpine silhouette. Keep the existing phone peak
  // budget: this is a one-time mesh-build refinement, not extra frame work on mobile.
  const desktopRidgeDetail = highTier(quality) && !mobile;
  const peakCount = desktopRidgeDetail ? (quality === 'cinematic' ? 28 : 23) : highTier(quality) ? 17 : 10;
  const peaks = Array.from({ length: peakCount }, () => ({
    angle: rng() * Math.PI * 2,
    width: desktopRidgeDetail ? 0.055 + rng() * 0.11 : 0.1 + rng() * 0.17,
    height: 0.52 + rng() * 0.43,
  }));
  const sourceProfile = [-0.72, -0.45, -0.2, 0, 0.28, 0.82];
  const sourceElevation = [0, 0.1, 0.52, 1, 0.62, 0.06];
  // The distant range used to be a smooth folded tube: its 250–300 angular segments were fine,
  // but only 18 cross-sections left the slopes looking like soft, toy hills. More profile samples
  // let the same cheap, static mesh carry actual ridgelines; the extra work is a few thousand
  // vertices at load time and no additional per-frame shader cost.
  const rows = highTier(quality) ? 96 : quality === 'medium' ? 24 : 10;
  const smoothElevation = (profile) => {
    let k = 0;
    while (k < sourceProfile.length - 2 && profile > sourceProfile[k + 1]) k++;
    const t = clamp((profile - sourceProfile[k]) / (sourceProfile[k + 1] - sourceProfile[k]), 0, 1);
    const eased = t * t * (3 - 2 * t);
    return sourceElevation[k] + (sourceElevation[k + 1] - sourceElevation[k]) * eased;
  };
  const pos = new Float32Array((segs + 1) * rows * 3);
  const col = new Float32Array((segs + 1) * rows * 3);
  const uv = new Float32Array((segs + 1) * rows * 2);
  const up = new THREE.Color(hi);
  const dn = new THREE.Color(lo);
  for (let k = 0; k <= segs; k++) {
    const a = (k / segs) * Math.PI * 2;
    // Sample the skyline from a world-space field. Periodic sine rings made identical vertical
    // bands all the way around the circuit, which looked like pleated fabric instead of terrain.
    const ridgeX = cx + Math.sin(a) * (r0 + spread * 0.05);
    const ridgeZ = cz + Math.cos(a) * (r0 + spread * 0.05);
    const broadNoise = terrainNoise(ridgeX / 360 + seed * 0.013, ridgeZ / 360 - seed * 0.009);
    let summit = 0;
    for (const peak of peaks) {
      const delta = Math.abs(a - peak.angle);
      const arc = Math.min(delta, Math.PI * 2 - delta);
      const shoulder = Math.exp(-((arc / peak.width) ** 2) * 0.62);
      // Soft-union neighbouring massifs instead of max()'s hard ridge where two Gaussians meet.
      const lobe = clamp(peak.height * shoulder * 0.78, 0, 0.95);
      summit = 1 - (1 - summit) * (1 - lobe);
    }
    const broad = 0.5 + broadNoise * 0.5;
    const ridgeGrain = desktopRidgeDetail
      ? terrainNoise(ridgeX / 126 + seed * 0.021, ridgeZ / 126 - seed * 0.017) * 0.035
      : 0;
    let h = clamp(summit * (desktopRidgeDetail ? 0.72 : 0.67)
      + broad * (desktopRidgeDetail ? 0.26 : 0.33) + ridgeGrain, 0, 1);
    h = Math.pow(h, desktopRidgeDetail ? 1.2 : highTier(quality) ? 1.04 : 1.16);
    const crest = yTop + height * (0.22 + 0.78 * h);
    for (let j = 0; j < rows; j++) {
      const v = k * rows + j;
      const profile = -0.72 + (1.54 * j) / (rows - 1);
      const altitude = smoothElevation(profile);
      const detail = highTier(quality) ? 1 : quality === 'medium' ? 0.52 : 0;
      const shoulder = 0.32 + altitude * 0.68;
      const baseRadius = r0 + spread * profile;
      const baseX = cx + Math.sin(a) * baseRadius;
      const baseZ = cz + Math.cos(a) * baseRadius;
      const broadShape = terrainNoise(baseX / 430 + seed * 0.011, baseZ / 430 - seed * 0.017);
      const mediumShape = terrainNoise(baseX / 190 - seed * 0.019, baseZ / 190 + seed * 0.013);
      const r = baseRadius + spread * detail * (broadShape * 0.2 + mediumShape * 0.055);
      const x = cx + Math.sin(a) * r;
      const z = cz + Math.cos(a) * r;
      const macroRelief = terrainNoise(x / 220 + seed * 0.013, z / 220 - seed * 0.009);
      const fineRelief = terrainNoise(x / 118 - seed * 0.017, z / 118 + seed * 0.011);
      // Broad erosion survives at the horizon; sub-mesh waves made long vertical grooves.
      const relief = height * detail * (macroRelief * 0.01 + fineRelief * 0.0015) * shoulder;
      const y = yBottom + Math.max(0, crest - yBottom) * altitude + relief;
      pos[v * 3] = x;
      pos[v * 3 + 1] = y;
      pos[v * 3 + 2] = z;
      // World-aligned UVs make the fine rock breakup continuous across both overlapping ranges.
      uv[v * 2] = pos[v * 3] / 36;
      uv[v * 2 + 1] = pos[v * 3 + 2] / 36;
      const rockGrain = highTier(quality) ? macroRelief * 0.72 + fineRelief * 0.28 : 0;
      const shade = (0.83 + 0.16 * altitude)
        * (1 + rockGrain * detail * 0.035 * shoulder);
      const colour = dn.clone().lerp(up, 0.18 + altitude * 0.74).multiplyScalar(shade);
      col[v * 3] = colour.r;
      col[v * 3 + 1] = colour.g;
      col[v * 3 + 2] = colour.b;
    }
  }
  const idx = [];
  for (let k = 0; k < segs; k++) {
    for (let j = 0; j < rows - 1; j++) {
      const a = k * rows + j;
      const b = (k + 1) * rows + j;
      idx.push(a, b, b + 1, a, b + 1, a + 1);
    }
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  g.setAttribute('color', new THREE.BufferAttribute(col, 3));
  g.setAttribute('uv', new THREE.BufferAttribute(uv, 2));
  g.setIndex(idx);
  g.computeVertexNormals();
  return new THREE.Mesh(g, new THREE.MeshStandardMaterial({
    ...(highTier(quality) && !mobile ? { map: ridgeRockTexture() } : {}),
    vertexColors: true, side: THREE.DoubleSide, roughness: 0.96, metalness: 0, fog: true,
  }));
}

let ridgeRockMap = null;

/** A subtle, seamless mineral grain for the far ridges; generated once and shared by both meshes. */
function ridgeRockTexture() {
  if (ridgeRockMap) return ridgeRockMap;
  const size = 512;
  const c = document.createElement('canvas');
  c.width = c.height = size;
  const ctx = c.getContext('2d', { alpha: false });
  const image = ctx.createImageData(size, size);
  const wrap = (n, period) => ((n % period) + period) % period;
  const hash = (x, y, periodX, periodY, seed) => {
    const value = terrainHash(wrap(x + seed * 31, periodX), wrap(y + seed * 17, periodY));
    return value * 0.5 + 0.5;
  };
  const tileNoise = (u, v, cells, seed) => {
    const x = u * cells;
    const y = v * cells;
    const ix = Math.floor(x);
    const iy = Math.floor(y);
    const fx0 = x - ix;
    const fy0 = y - iy;
    const fx = fx0 * fx0 * (3 - 2 * fx0);
    const fy = fy0 * fy0 * (3 - 2 * fy0);
    const a = hash(ix, iy, cells, cells, seed) * (1 - fx) + hash(ix + 1, iy, cells, cells, seed) * fx;
    const b = hash(ix, iy + 1, cells, cells, seed) * (1 - fx) + hash(ix + 1, iy + 1, cells, cells, seed) * fx;
    return (a * (1 - fy) + b * fy) * 2 - 1;
  };
  for (let y = 0; y < size; y++) {
    const v = y / size;
    for (let x = 0; x < size; x++) {
      const u = x / size;
      const grain = tileNoise(u, v, 6, 1) * 0.48
        + tileNoise(u, v, 17, 2) * 0.28
        + tileNoise(u, v, 47, 3) * 0.16
        + tileNoise(u, v, 127, 4) * 0.08;
      const value = Math.round(clamp(240 + grain * 24, 208, 255));
      const i = (y * size + x) * 4;
      image.data[i] = value;
      image.data[i + 1] = value;
      image.data[i + 2] = value;
      image.data[i + 3] = 255;
    }
  }
  ctx.putImageData(image, 0, 0);
  ridgeRockMap = new THREE.CanvasTexture(c);
  ridgeRockMap.wrapS = ridgeRockMap.wrapT = THREE.RepeatWrapping;
  ridgeRockMap.colorSpace = THREE.SRGBColorSpace;
  ridgeRockMap.anisotropy = 4;
  ridgeRockMap.userData.apexShared = true;
  return ridgeRockMap;
}

function distantHills(track, quality, mobile = false) {
  const g = new THREE.Group();
  const b = track.bounds;
  const span = Math.max(b.maxX - b.minX, b.maxZ - b.minZ);
  const foot = GROUND_Y - 12;
  // Keep the far skyline from collapsing into long triangular facets at desktop resolution. The
  // extra rings add only static vertices; phones retain the lighter silhouette at their capped DPR.
  const highDetail = highTier(quality) && !mobile;
  const innerSegments = highDetail ? 620 : 250;
  const outerSegments = highDetail ? 760 : 300;
  // Let the rolling infield carry the nearby horizon; the mountains sit farther back and lower so
  // their continuous shells read as a layered range instead of a close, vertical wall. More varied
  // summit widths keep the silhouette legible through the atmospheric falloff.
  const alpine = track.theme === 'mountain';
  g.add(ridgeRing(b.cx, b.cz, span * 1.18, 260, alpine ? 330 : 108, 4001, innerSegments, foot + 8, foot, alpine ? 0xa6a49c : 0x78926d, alpine ? 0x655e54 : 0x4a6652, quality, mobile));
  g.add(ridgeRing(b.cx, b.cz, span * 2.0, 380, alpine ? 470 : 172, 9007, outerSegments, foot + 4, foot, alpine ? 0xc7d1d4 : 0x9db9cb, alpine ? 0x737e89 : 0x5f788a, quality, mobile));
  return g;
}
