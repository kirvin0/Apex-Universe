import * as THREE from '../vendor/three.module.js';
import { carbonTexture, liveryTexture, paintClearcoatNormalTexture, paintRoughnessTexture, seatTextileMaps, teamBadgeTexture, tyreSurfaceTexture } from './textures.js';
import { clamp } from './utils.js';

/**
 * Car art.
 *
 * A body is built by lofting cross-sections along its length, the way a clay model is carved:
 * each station says how wide and how tall the car is at that point, and the surface is stretched
 * over them. That matters for one reason above all others — a shape is only legible if its
 * surfaces curve. Flat panels reflect a flat slice of the sky and read as a box; curved ones
 * carry a gradient across themselves and read as a car.
 */

const TAU = Math.PI * 2;

/* ------------------------------------------------------------------ sections */

/**
 * One point of a cross-section. `u` runs 0..1 around the outline. The section is a superellipse —
 * `n` sets how boxy it is (2 an ellipse, 6 a brick with rounded corners) — and it tapers from
 * `hw` at the widest point to `hwTop` at the crown, which is what gives a body its hips.
 */
function sectionPoint(st, u) {
  const th = u * TAU;
  const c = Math.cos(th);
  const s = Math.sin(th);
  const p = 2 / st.n;
  const k = Math.abs(s) ** p;
  const w = st.hw + (st.hwTop - st.hw) * k;
  return [w * Math.sign(c) * Math.abs(c) ** p, st.yc + st.hh * Math.sign(s) * Math.abs(s) ** p];
}

function sectionPoints(st, seg, half) {
  const pts = [];
  for (let i = 0; i < seg; i++) {
    // a canopy is only the upper half of the ellipse: the sides, the crown, and nothing below
    pts.push(sectionPoint(st, half ? (i / (seg - 1)) * 0.5 : i / seg));
  }
  return pts;
}

/**
 * Loft a list of stations into a geometry.
 * opts: { seg, half, band: index window along the section, caps, outward }
 */
function loftGeometry(stations, opts = {}) {
  const { seg = 26, half = false, band = null, caps = true, outward = 0, skipBand = null, cockpitOpening = null } = opts;
  const rings = stations.map((st) => {
    const s = outward ? { ...st, hw: st.hw + outward, hwTop: st.hwTop + outward, yc: st.yc + outward * 0.5 } : st;
    return sectionPoints(s, seg, half);
  });
  const per = rings[0].length;
  const lo = band ? band[0] : 0;
  const hi = band ? band[1] : per - 1;
  const span = hi - lo + 1;

  const pos = [];
  const uv = [];
  for (let r = 0; r < rings.length; r++) {
    const v = r / (rings.length - 1);
    for (let i = lo; i <= hi; i++) {
      pos.push(rings[r][i][0], rings[r][i][1], stations[r].z);
      // absolute position around the section, so a panel cut out with `band` still lands on the
      // same part of the livery as the body it sits on
      uv.push(i / (per - 1), v);
    }
  }
  const idx = [];
  for (let r = 0; r < rings.length - 1; r++) {
    for (let i = 0; i < span - 1; i++) {
      const sourceSection = lo + i;
      if (skipBand && sourceSection >= skipBand[0] && sourceSection < skipBand[1]) continue;
      if (cockpitOpening) {
        const zMid = (stations[r].z + stations[r + 1].z) * 0.5;
        const uMid = (sourceSection + 0.5) / per;
        if (zMid < cockpitOpening.front && zMid > cockpitOpening.rear &&
            uMid > cockpitOpening.sideStart && uMid < 0.5 - cockpitOpening.sideStart) continue;
      }
      const a = r * span + i;
      const b = a + 1;
      const c = a + span;
      const d = c + 1;
      idx.push(a, c, b, b, c, d);
    }
  }
  if (caps && !band && !half) {
    // blunt ends, with their own copy of the rim so the crease where they meet the side stays sharp
    for (const end of [0, 1]) {
      const r = end ? rings.length - 1 : 0;
      const base = pos.length / 3;
      const z = stations[r].z;
      pos.push(0, stations[r].yc, z);
      uv.push(0.5, end ? 1 : 0);
      for (let i = 0; i < per; i++) {
        pos.push(rings[r][i][0], rings[r][i][1], z);
        uv.push(i / per, end ? 1 : 0);
      }
      for (let i = 0; i < per; i++) {
        const a = base + 1 + i;
        const b = base + 1 + ((i + 1) % per);
        // the section walks counter-clockwise seen from the front, so the front fan inherits that
        // order and the rear one reverses it, or one of the two faces points into the car
        if (end) idx.push(base, b, a);
        else idx.push(base, a, b);
      }
    }
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
  g.setIndex(idx);
  g.computeVertexNormals();
  return g;
}

/* ------------------------------------------------------------------ keyframes */

/** A keyframe: z and the two widths are fractions of the car's length and half-width; the heights
 *  are fractions of the belt line, which is the number the cameras are built around. */
// The design keys intentionally describe broad, easy-to-edit proportions. Ease their superellipse
// exponent toward an ellipse at build time: the softer shoulder transition keeps long reflections
// flowing over the fenders and roof instead of breaking into the hard, toy-like shelf seen on the
// earlier body lofts. The original key values still control how recognisably boxy each car is.
const T = (z, hw, hwTop, y0, y1, n) => [z, hw, hwTop, y0, y1, 2 + (Math.max(2.6, n ?? 5) - 2) * 0.84];

function resample(keys, count) {
  const cols = keys[0].length;
  const interval = keys.slice(0, -1).map((key, i) => Math.abs(keys[i + 1][0] - key[0]));
  const slopes = Array.from({ length: cols }, (_, col) => {
    const secants = keys.slice(0, -1).map((key, i) =>
      (keys[i + 1][col] - key[col]) / (keys[i + 1][0] - key[0])
    );
    const tangent = new Array(keys.length);
    tangent[0] = secants[0];
    tangent[keys.length - 1] = secants[secants.length - 1];
    for (let i = 1; i < keys.length - 1; i++) {
      const before = secants[i - 1];
      const after = secants[i];
      if (before * after <= 0) {
        tangent[i] = 0;
        continue;
      }
      // Shape-preserving cubic Hermite interpolation joins the design stations with continuous
      // tangents. Unlike smoothstep on every interval, it does not flatten at every station; unlike
      // Catmull-Rom, it cannot overshoot a deliberate width or height keyframe.
      const h0 = interval[i - 1];
      const h1 = interval[i];
      const w0 = 2 * h1 + h0;
      const w1 = h1 + 2 * h0;
      tangent[i] = (w0 + w1) / (w0 / before + w1 / after);
    }
    return tangent;
  });
  const out = [];
  const zs = keys.map((k) => k[0]);
  for (let s = 0; s < count; s++) {
    const z = keys[0][0] + ((keys[keys.length - 1][0] - keys[0][0]) * s) / (count - 1);
    let i = 0;
    while (i < keys.length - 2 && zs[i + 1] > z) i++;
    const a = keys[i];
    const b = keys[i + 1];
    const h = b[0] - a[0];
    const t = h === 0 ? 0 : Math.max(0, Math.min(1, (z - a[0]) / h));
    const t2 = t * t;
    const t3 = t2 * t;
    const h00 = 2 * t3 - 3 * t2 + 1;
    const h10 = t3 - 2 * t2 + t;
    const h01 = -2 * t3 + 3 * t2;
    const h11 = t3 - t2;
    const row = [];
    for (let c = 0; c < cols; c++) {
      row.push(h00 * a[c] + h10 * h * slopes[c][i] + h01 * b[c] + h11 * h * slopes[c][i + 1]);
    }
    out.push(row);
  }
  return out;
}

function toStations(keys, L, halfW, belt, count) {
  return resample(keys, count).map(([z, hw, hwTop, y0, y1, n]) => ({
    z: z * L,
    hw: hw * halfW,
    hwTop: hwTop * halfW,
    yc: ((y0 + y1) / 2) * belt,
    hh: ((y1 - y0) / 2) * belt,
    n,
  }));
}

/* ------------------------------------------------------------------ materials */

let honeycombGrilleMap = null;
function honeycombGrilleTexture() {
  if (honeycombGrilleMap) return honeycombGrilleMap;
  const canvas = document.createElement('canvas');
  canvas.width = 256;
  canvas.height = 80;
  const ctx = canvas.getContext('2d');
  const background = ctx.createLinearGradient(0, 0, 0, canvas.height);
  background.addColorStop(0, '#20262d');
  background.addColorStop(0.5, '#101418');
  background.addColorStop(1, '#252a30');
  ctx.fillStyle = background;
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  // Fine dark hex openings and a thin steel edge make the nose read as an intake rather than a
  // flat black bumper sticker. The pattern is baked once and shared by every car.
  const radius = 5.4;
  const rowStep = radius * 1.52;
  const colStep = radius * 2.63;
  for (let row = -1; row * rowStep < canvas.height + rowStep; row++) {
    const offset = Math.abs(row) % 2 ? colStep * 0.5 : 0;
    for (let col = -1; col * colStep < canvas.width + colStep; col++) {
      const cx = col * colStep + offset;
      const cy = row * rowStep;
      ctx.beginPath();
      for (let corner = 0; corner < 6; corner++) {
        const angle = Math.PI / 3 * corner + Math.PI / 6;
        const x = cx + Math.cos(angle) * radius;
        const y = cy + Math.sin(angle) * radius;
        if (corner === 0) ctx.moveTo(x, y);
        else ctx.lineTo(x, y);
      }
      ctx.closePath();
      ctx.fillStyle = '#0a0d10';
      ctx.fill();
      ctx.strokeStyle = 'rgba(126, 139, 151, 0.48)';
      ctx.lineWidth = 1;
      ctx.stroke();
    }
  }
  honeycombGrilleMap = new THREE.CanvasTexture(canvas);
  honeycombGrilleMap.colorSpace = THREE.SRGBColorSpace;
  honeycombGrilleMap.anisotropy = 4;
  honeycombGrilleMap.userData.apexShared = true;
  return honeycombGrilleMap;
}

let quality = 'high';
let cinematicDetail = false;
let artMobile = false;
export function setArtQuality(q, cinematic = false, mobile = false) {
  quality = q;
  cinematicDetail = !!cinematic;
  artMobile = !!mobile;
}

export function getArtQuality() {
  return quality;
}

export function getArtDetailBoost() {
  return cinematicDetail;
}

export function getArtMobile() {
  return artMobile;
}

/** Independently animated lamps are needed even by models with their own paint and glazing. */
export function carLamps() {
  const headlightEmitter = new THREE.MeshStandardMaterial({
    color: 0xdde8ed, emissive: 0xb5d9ef, emissiveIntensity: 0.36,
    roughness: 0.22, metalness: 0.08,
  });
  const redlight = new THREE.MeshPhysicalMaterial({
    // A tail-light is dark ruby glass until its internal emitters catch the eye. The previous
    // near-neon emissive red washed the rear into a single toy-like block even in daylight.
    color: 0x64121a, emissive: 0x6c0810, emissiveIntensity: 0.24, roughness: 0.18,
    metalness: 0.06, clearcoat: 0.82, clearcoatRoughness: 0.12,
  });
  const tailEmitter = new THREE.MeshStandardMaterial({
    color: 0x7a1018, emissive: 0xff2638, emissiveIntensity: 0.34, roughness: 0.22,
  });
  const reverseLens = new THREE.MeshPhysicalMaterial({
    color: 0xc8d3d9, emissive: 0x26323a, emissiveIntensity: 0.1, roughness: 0.18,
    metalness: 0.04, clearcoat: 0.9, clearcoatRoughness: 0.08,
  });
  return { headlightEmitter, redlight, tailEmitter, reverseLens };
}

export function carMaterials(spec) {
  const hi = quality !== 'low';
  // Desktop high/ultra-close garage views need more texel density on the hood and doors. Keep the
  // mobile and balanced presets at 1K so the clearer paint does not increase phone memory use.
  const liveryResolution = artMobile
    ? (quality === 'low' ? 512 : 1024)
    : (cinematicDetail ? 2048 : quality === 'high' ? 1536 : quality === 'low' ? 512 : 1024);
  const livery = liveryTexture(spec, liveryResolution);
  const paintFinish = hi ? paintRoughnessTexture() : null;
  const clearcoatNormal = hi && !artMobile ? paintClearcoatNormalTexture() : null;
  // A factory pearl, metallic red, satin white and rally enamel should not all catch the studio
  // light with the same response. Keep each finish in a restrained automotive range so the base
  // colour stays rich in shade while broad environment reflections describe the body volume.
  const finish = ({
    aurora: { metalness: 0.18, roughness: 0.275, clearcoat: 0.9, clearcoatRoughness: 0.105 },
    veloce: { metalness: 0.22, roughness: 0.235, clearcoat: 1, clearcoatRoughness: 0.075 },
    nord: { metalness: 0.12, roughness: 0.28, clearcoat: 0.88, clearcoatRoughness: 0.11 },
    tempest: { metalness: 0.28, roughness: 0.22, clearcoat: 1, clearcoatRoughness: 0.07 },
    pinnacle: { metalness: 0.26, roughness: 0.205, clearcoat: 1, clearcoatRoughness: 0.065 },
    kerbside: { metalness: 0.18, roughness: 0.27, clearcoat: 0.9, clearcoatRoughness: 0.11 },
  })[spec.id] || { metalness: 0.18, roughness: 0.27, clearcoat: 0.9, clearcoatRoughness: 0.1 };
  // Car paint is a dielectric under a clear coat, not a metal. At 0.32 metalness it shed a third of
  // its own diffuse colour, and the lower flank -- whose normal points at the road rather than the
  // sky -- came back near black under a low sun, so every car looked like it had a grey skirt.
  const paint = hi
    ? new THREE.MeshPhysicalMaterial({
        map: livery, roughnessMap: paintFinish, color: 0xffffff,
        ...finish, clearcoatNormalMap: clearcoatNormal,
        clearcoatNormalScale: new THREE.Vector2(0.045, 0.045), envMapIntensity: 1.22,
      })
    : new THREE.MeshStandardMaterial({ map: livery, roughnessMap: paintFinish, color: 0xffffff, metalness: 0.18, roughness: 0.4, envMapIntensity: 1.1 });
  // arch trims and mirrors take the colour but not the pattern — a stripe wrapped round a torus
  // is noise, and the body already carries the design
  const paintPlain = hi
    ? new THREE.MeshPhysicalMaterial({
        color: spec.color, ...finish, clearcoatNormalMap: clearcoatNormal,
        clearcoatNormalScale: new THREE.Vector2(0.045, 0.045), envMapIntensity: 1.2,
      })
    : new THREE.MeshStandardMaterial({ color: spec.color, metalness: 0.18, roughness: 0.38, envMapIntensity: 1.05 });
  // A canopy is tinted glass, not a visor. At the old values it reflected the sky hard and went
  // nearly black in transmission, so every car wore a crash helmet: the interior, the roof line and
  // the A-pillars all disappeared.
  //
  // One-sided on purpose. Glass is a mirror at a graze, and from the driver's seat the near face of a
  // windscreen is seen at nothing but a graze: rendered double-sided it threw the whole sunset back
  // into the cabin and the first view of every car was a pink slab. Dropping the inner face is what
  // lets the tint go back up -- a sunned window only ever reads as dark from the outside anyway, and
  // from the inside there is no surface to get in the way of the road.
  const glass = new THREE.MeshPhysicalMaterial({
    // A lighter laminated tint lets the instrument panel and bucket seats read through the glass,
    // while clearcoat keeps the windscreen reflective instead of turning it into an open frame.
    color: 0x687f8e, metalness: 0, roughness: 0.08, transparent: true, opacity: 0.24,
    envMapIntensity: 0.92, clearcoat: 0.85, clearcoatRoughness: 0.05, depthWrite: false,
  });
  const carbon = new THREE.MeshStandardMaterial({
    map: carbonTexture(), color: 0x565d66, roughness: 0.34, metalness: 0.5, envMapIntensity: 1.2,
  });
  const trim = new THREE.MeshStandardMaterial({ color: 0x1a1d22, roughness: 0.48, metalness: 0.35, envMapIntensity: 1 });
  const grille = new THREE.MeshStandardMaterial({
    map: honeycombGrilleTexture(), color: 0xffffff, roughness: 0.78, metalness: 0.28,
    envMapIntensity: 0.55,
  });
  const matte = new THREE.MeshStandardMaterial({ color: 0x0e1013, roughness: 0.95, metalness: 0.02 });
  const chrome = new THREE.MeshPhysicalMaterial({ color: 0xdfe4ea, metalness: 1, roughness: 0.12, envMapIntensity: 1.9 });
  // A headlight reads as a lamp only when the eye can separate its reflector, light guide and
  // cover. The old white emissive block flattened all three into a bright sticker in daylight.
  const bulb = new THREE.MeshPhysicalMaterial({
    color: 0xb9c8d1, roughness: 0.1, metalness: 0.02,
    transparent: true, opacity: 0.28, depthWrite: false,
    clearcoat: 1, clearcoatRoughness: 0.045, envMapIntensity: 1.25,
  });
  const headlightReflector = new THREE.MeshPhysicalMaterial({
    color: 0xc3cbd0, roughness: 0.2, metalness: 0.86, envMapIntensity: 1.35,
  });
  const lamps = carLamps();
  const amber = new THREE.MeshStandardMaterial({ color: 0xffb43a, emissive: 0xff9500, emissiveIntensity: 0.4, roughness: 0.4 });
  return {
    paint, paintPlain, glass, carbon, trim, grille, matte, chrome,
    bulb, headlightReflector, ...lamps, amber,
  };
}

/* ------------------------------------------------------------------ wheels */

function tyreGeometry(r, w, segments = 28, beadRatio = .74) {
  // a lathe, not a cylinder: the shoulder has to curve or the tyre reads as a coin.
  // The bead sits at 0.74r -- a deeper sidewall than that is a tractor tyre, and the reason these
  // wheels read as "black ring with something in the middle" rather than as low-profile rubber.
  const g = new THREE.LatheGeometry(
    [
      new THREE.Vector2(r * beadRatio, -w / 2),
      new THREE.Vector2(r * 0.9, -w / 2),
      new THREE.Vector2(r * 0.99, -w * 0.32),
      new THREE.Vector2(r, -w * 0.16),
      new THREE.Vector2(r, w * 0.16),
      new THREE.Vector2(r * 0.99, w * 0.32),
      new THREE.Vector2(r * 0.9, w / 2),
      new THREE.Vector2(r * beadRatio, w / 2),
    ],
    segments
  );
  g.rotateZ(Math.PI / 2);
  return g;
}

const RUBBER = new THREE.MeshStandardMaterial({
  map: tyreSurfaceTexture(), color: 0xd0d2d4, roughness: 0.96, metalness: 0,
});
const TYRE_DETAIL = new THREE.MeshStandardMaterial({ color: 0x090b0d, roughness: 0.98, metalness: 0 });
// Module-owned tyre art is reused by the race, showroom and engineering viewer.
RUBBER.userData.apexShared = true;
TYRE_DETAIL.userData.apexShared = true;

/** A forged spoke: narrower at the hub, flared where it meets the lip, and thinning as it goes out.
 *  A box gave every rim on this car the same flat ceiling-fan look. */
function spokeGeometry(len, rootW, tipW, rootT, tipT) {
  const g = new THREE.BoxGeometry(rootT, len, rootW);
  const p = g.attributes.position;
  for (let i = 0; i < p.count; i++) {
    if (p.getY(i) > 0) {
      p.setX(i, p.getX(i) * (tipT / rootT));
      p.setZ(i, p.getZ(i) * (tipW / rootW));
    }
  }
  g.translate(0, len * 0.5, 0);
  g.computeVertexNormals();
  return g;
}

/** Batch static parts under one parent by material. The car art is authored from small pieces so
 * each panel, seat and rim component can be shaped independently; submitting every box as its own
 * draw call, though, overwhelms low-power GPUs long before the triangle count does. Bake each
 * piece's transform into a shared buffer while preserving its material and shadow flags. Animated
 * groups, transparent glass and meshes with child objects stay separate. */
export function mergeMeshes(parent, { recursive = false, exclude = [], target = parent } = {}) {
  parent.updateWorldMatrix(true, true);
  target.updateWorldMatrix(true, true);
  for (let node = parent; node; node = node.parent) {
    if (node.userData.preserveEditableParts) return;
  }
  const parentInverse = target.matrixWorld.clone().invert();
  const batches = new Map();
  const sources = [];
  const candidates = [];
  const excluded = new Set(exclude);
  if (recursive) {
    const visit = (node) => {
      for (const child of [...node.children]) {
        if (excluded.has(child)) continue;
        if (child.isMesh && !child.isInstancedMesh && !child.children.length) candidates.push(child);
        if (child.children.length) visit(child);
      }
    };
    visit(parent);
  } else {
    candidates.push(...parent.children);
  }
  for (const child of candidates) {
    if (!child.isMesh || child.isInstancedMesh || child.children.length || !child.visible || child.renderOrder !== 0) continue;
    const material = child.material;
    if (!material || Array.isArray(material) || material.transparent || material.opacity < 1 || material.visible === false) continue;
    const geometry = child.geometry;
    const names = Object.keys(geometry.attributes).sort();
    if (!geometry.attributes.position || !geometry.attributes.normal) continue;
    const key = [material.id, child.castShadow ? 1 : 0, child.receiveShadow ? 1 : 0, child.renderOrder, names.join(',')].join('|');
    let batch = batches.get(key);
    if (!batch) {
      batch = { material, castShadow: child.castShadow, receiveShadow: child.receiveShadow, names, geometries: [] };
      batches.set(key, batch);
    }
    const baked = geometry.clone();
    baked.applyMatrix4(parentInverse.clone().multiply(child.matrixWorld));
    batch.geometries.push(baked);
    sources.push(child);
  }
  if (!sources.length) return;

  for (const batch of batches.values()) {
    const geometries = batch.geometries;
    const vertexCount = geometries.reduce((sum, geometry) => sum + geometry.attributes.position.count, 0);
    const merged = new THREE.BufferGeometry();
    for (const name of batch.names) {
      const first = geometries[0].attributes[name];
      const ArrayType = first.array.constructor;
      const values = new ArrayType(vertexCount * first.itemSize);
      let offset = 0;
      for (const geometry of geometries) {
        const attribute = geometry.attributes[name];
        values.set(attribute.array, offset);
        offset += attribute.array.length;
      }
      merged.setAttribute(name, new THREE.BufferAttribute(values, first.itemSize, first.normalized));
    }
    const indexCount = geometries.reduce((sum, geometry) => sum + (geometry.index?.count ?? geometry.attributes.position.count), 0);
    const IndexType = vertexCount > 65535 ? Uint32Array : Uint16Array;
    const indices = new IndexType(indexCount);
    let vertexOffset = 0;
    let indexOffset = 0;
    for (const geometry of geometries) {
      const count = geometry.index?.count ?? geometry.attributes.position.count;
      if (geometry.index) {
        for (let i = 0; i < count; i++) indices[indexOffset + i] = geometry.index.getX(i) + vertexOffset;
      } else {
        for (let i = 0; i < count; i++) indices[indexOffset + i] = i + vertexOffset;
      }
      vertexOffset += geometry.attributes.position.count;
      indexOffset += count;
      geometry.dispose();
    }
    merged.setIndex(new THREE.BufferAttribute(indices, 1));
    merged.computeBoundingBox();
    merged.computeBoundingSphere();
    const mesh = new THREE.Mesh(merged, batch.material);
    mesh.castShadow = batch.castShadow;
    mesh.receiveShadow = batch.receiveShadow;
    target.add(mesh);
  }

  for (const source of sources) {
    source.parent?.remove(source);
    source.geometry.dispose();
  }
}

const mergeDirectMeshes = (parent) => mergeMeshes(parent);
const mergeOpaqueSubtree = (parent, exclude = []) => mergeMeshes(parent, { recursive: true, exclude });

/** `dir` is +1 on the car's left and -1 on its right. Local +X is left, so without the mirror the
 *  whole decorated face of the right-hand wheels points inboard at the gearbox and the road only
 *  ever sees a blank barrel -- which is why half of every car looked like it had black discs on. */
function rimGroup(r, w, style, spokes, accent, dir = 1, detail = 'full') {
  const g = new THREE.Group();
  const radial = cinematicDetail ? 80 : quality === 'high' ? 64 : quality === 'medium' ? 56 : 28;
  /* An alloy is a mid-grey that catches the light on its flat faces. The old near-white at
     envMapIntensity 1.6 blew the spokes into one shapeless highlight; the first fix over-corrected
     into a full metal, which has no diffuse at all and went black under a sky whose lower half is
     deliberately dark. Somewhere in between is the only place a wheel reads as a wheel. */
  const alloy = new THREE.MeshStandardMaterial({
    color: style === 'dark' ? 0x4a5058 : 0xb2bac4, metalness: 0.5,
    roughness: 0.3, envMapIntensity: 1.15,
  });
  const barrel = new THREE.Mesh(new THREE.CylinderGeometry(r, r, w * 0.9, radial, 1, true), alloy);
  barrel.rotation.z = Math.PI / 2;
  if (detail === 'full') {
    const back = new THREE.Mesh(new THREE.CylinderGeometry(r * 0.96, r * 0.96, w * 0.1, radial), new THREE.MeshStandardMaterial({ color: 0x1d2126, roughness: 0.7, metalness: 0.5 }));
    back.rotation.z = Math.PI / 2;
    back.position.x = -w * 0.4 * dir;
    g.add(back);
  }

  /* The whole depth of a real wheel is the step between the spoke face and the outer lip. The old
     rim put both at x = w*0.3, so there was no step, no shadow and nothing for the eye to lock on.
     The first fix dished the spokes back to the centre plane, which buried them in the barrel: at
     arcade scale the step wants to be a third of the rim width, not half of it. */
  const dish = w * 0.17;
  const lip = new THREE.Mesh(new THREE.TorusGeometry(r * 0.985, w * 0.07, cinematicDetail ? 16 : quality === 'high' ? 12 : 8, radial), alloy);
  lip.rotation.y = dir * Math.PI / 2;
  lip.position.x = w * 0.36 * dir;
  const flange = new THREE.Mesh(new THREE.RingGeometry(r * 0.9, r * 0.955, radial), alloy);
  flange.rotation.y = dir * Math.PI / 2;
  flange.position.x = w * 0.36 * dir;
  g.add(barrel, lip, flange);

  if (style === 'dish' && detail === 'full') {
    // a covered turbofan: the plate is the design, the spokes are the ribs standing out of it
    const cover = new THREE.Mesh(new THREE.CylinderGeometry(r * 0.86, r * 0.86, w * 0.05, radial),
      new THREE.MeshStandardMaterial({ color: 0x6d757f, metalness: 0.45, roughness: 0.44, envMapIntensity: 0.95 }));
    cover.rotation.z = Math.PI / 2;
    cover.position.x = (dish - w * 0.06) * dir;
    g.add(cover);
  }

  // spoke widths follow the arc pitch, so a 9-spoke mesh stays open and a 5-spoke stays forged
  const pitch = (TAU * r * 0.55) / spokes;
  const rootW = Math.min(pitch * 0.5, r * 0.2);
  const tipW = Math.min(pitch * 0.95, r * 0.46);
  const len = r * 0.86;
  for (let i = 0; i < spokes; i++) {
    const spoke = new THREE.Mesh(spokeGeometry(len, rootW, tipW, w * 0.2, w * 0.13), alloy);
    spoke.position.x = dish * dir;
    spoke.rotation.x = (i / spokes) * TAU;
    spoke.translateY(r * 0.1);
    spoke.castShadow = true;
    g.add(spoke);
  }

  const hubMat = detail === 'reduced'
    ? alloy
    : new THREE.MeshStandardMaterial({ color: accent, metalness: 0.7, roughness: 0.3 });
  const hub = new THREE.Mesh(new THREE.CylinderGeometry(r * 0.15, r * 0.19, w * 0.2, 12), hubMat);
  hub.rotation.z = Math.PI / 2;
  hub.position.x = (dish + w * 0.1) * dir;
  g.add(hub);

  /* Five studs on a bolt circle. Nothing else this small says "this wheel is attached to a car". */
  if (detail === 'full') {
    const nutGeo = new THREE.CylinderGeometry(r * 0.05, r * 0.05, w * 0.06, 6);
    const nutMat = new THREE.MeshStandardMaterial({ color: 0x31363c, metalness: 0.9, roughness: 0.38 });
    for (let i = 0; i < spokes; i++) {
      const a = (i / spokes) * TAU + Math.PI / spokes;
      const n = new THREE.Mesh(nutGeo, nutMat);
      n.rotation.z = Math.PI / 2;
      n.position.set((dish + w * 0.17) * dir, Math.cos(a) * r * 0.26, -Math.sin(a) * r * 0.26);
      g.add(n);
    }
  }
  mergeDirectMeshes(g);
  return g;
}

export function wheelAssembly({ r, width, style = 'spoke', spokes = 5, caliper = 0xd42a2a, hubColor = caliper, dir = 1, detail = 'full', surfaceDetail = true, tyreMaterial = RUBBER, rimRatio = .74, buildRim = rimGroup, discColor = 0x494e55, radialSegments, buildCaliper }) {
  const g = new THREE.Group();
  const spin = new THREE.Group();
  const tyreSegments = radialSegments ?? (cinematicDetail ? 112 : quality === 'high' ? 84 : quality === 'medium' ? 64 : 36);
  const tyre = new THREE.Mesh(tyreGeometry(r, width, tyreSegments, rimRatio), tyreMaterial);
  tyre.castShadow = true;
  spin.add(tyre, buildRim(r * rimRatio, width, style, spokes, hubColor, dir, detail));

  if (detail === 'full' && surfaceDetail) {
    // Four narrow circumferential channels break up the smooth black tyre crown. Raised sidewall
    // beads are kept on the same dark rubber, so they catch a grazing studio light without reading
    // as painted whitewalls. The group is merged once to avoid one draw call for every ring.
    const tyreLines = new THREE.Group();
    for (const band of [-0.28, -0.095, 0.095, 0.28]) {
      const groove = new THREE.Mesh(new THREE.TorusGeometry(r * 1.002, 0.0032, 5, tyreSegments), TYRE_DETAIL);
      groove.rotation.y = Math.PI / 2;
      groove.position.x = band * width;
      tyreLines.add(groove);
    }
    for (const side of [-1, 1]) {
      const bead = new THREE.Mesh(new THREE.TorusGeometry(r * 0.84, 0.0035, 5, tyreSegments), TYRE_DETAIL);
      bead.rotation.y = Math.PI / 2;
      bead.position.x = side * width * 0.43;
      tyreLines.add(bead);
    }
    mergeDirectMeshes(tyreLines);
    spin.add(tyreLines);
  }

  // Emissive starts at zero and is driven from the brake model; a cold disc is plain steel.
  // A near-pure metal here turned the disc into a mirror of the sky that out-shone the rim in
  // front of it, so the wheel read as a bright card with some bars across it.
  const discMat = new THREE.MeshStandardMaterial({
    color: discColor, roughness: 0.52, metalness: 0.5, envMapIntensity: 0.6,
    emissive: 0xd92c08, emissiveIntensity: 0,
  });
  const disc = new THREE.Mesh(
    new THREE.CylinderGeometry(r * 0.6, r * 0.6, width * 0.09, 22),
    discMat
  );
  disc.rotation.z = Math.PI / 2;
  disc.position.x = width * 0.06 * dir;
  /* A caliper is a casting bolted over the disc edge, not a plaque facing the camera. Painted in
     the car's accent at full brightness it was the loudest thing behind the spokes and read as a
     card wedged into the wheel. */
  const authoredCaliper = buildCaliper?.(r, width, dir);
  const cal = authoredCaliper ?? new THREE.Mesh(
    new THREE.BoxGeometry(width * 0.3, r * 0.34, r * 0.3),
    new THREE.MeshStandardMaterial({
      color: new THREE.Color(caliper).multiplyScalar(0.5), roughness: 0.52, metalness: 0.3,
    })
  );
  if (!authoredCaliper) cal.position.set(-width * 0.1 * dir, r * 0.5, 0);
  // A caliper is bolted to the upright, not to the disc: spinning it with the wheel throws away
  // the one detail that tells you the corner of the car is a suspension and not a fidget spinner.
  // The disc itself does turn -- it is bolted to the hub.
  spin.add(disc);
  if (detail === 'full') {
    // Drilled rotors give the wheel openings a metal surface and a scale cue instead of a blank
    // grey plate. One small instanced batch preserves the single-draw-call detail budget per wheel.
    const holes = 14;
    const rotorHoleGeo = new THREE.CylinderGeometry(r * 0.026, r * 0.026, width * 0.009, 8);
    const rotorHoleMat = new THREE.MeshStandardMaterial({ color: 0x171b20, roughness: 0.88, metalness: 0.08 });
    const rotorHoles = new THREE.InstancedMesh(rotorHoleGeo, rotorHoleMat, holes);
    const stamp = new THREE.Object3D();
    const faceX = width * 0.06 * dir + dir * width * 0.047;
    for (let i = 0; i < holes; i++) {
      const angle = (i / holes) * TAU;
      stamp.position.set(faceX, Math.cos(angle) * r * 0.47, Math.sin(angle) * r * 0.47);
      stamp.rotation.set(0, 0, Math.PI / 2);
      stamp.updateMatrix();
      rotorHoles.setMatrixAt(i, stamp.matrix);
    }
    rotorHoles.instanceMatrix.needsUpdate = true;
    spin.add(rotorHoles);
  }
  g.add(spin);
  g.add(cal);
  g.userData.spin = spin;
  g.userData.discMat = discMat;
  return g;
}

/* ------------------------------------------------------------------ details */

function box(w, h, d, mat, x = 0, y = 0, z = 0) {
  const width = Math.abs(w);
  const height = Math.abs(h);
  const depth = Math.abs(d);
  // Sharp accessory boxes were the strongest remaining toy cue on otherwise smoothly lofted
  // bodies. Use the same small, automotive-scale bevel as the dash panels on medium and above;
  // low keeps the cheaper box primitive for weak GPUs.
  const m = quality === 'low'
    ? new THREE.Mesh(new THREE.BoxGeometry(width, height, depth), mat)
    : roundedPanel(width, height, depth, mat);
  m.position.set(x, y, z);
  m.castShadow = true;
  m.receiveShadow = true;
  return m;
}

function roundedPanel(w, h, d, mat, x = 0, y = 0, z = 0) {
  const r = Math.min(0.04, h * 0.28, w * 0.045);
  const bevel = Math.min(0.012, d * 0.12);
  const shape = new THREE.Shape();
  shape.moveTo(-w / 2 + r, -h / 2);
  shape.lineTo(w / 2 - r, -h / 2);
  shape.quadraticCurveTo(w / 2, -h / 2, w / 2, -h / 2 + r);
  shape.lineTo(w / 2, h / 2 - r);
  shape.quadraticCurveTo(w / 2, h / 2, w / 2 - r, h / 2);
  shape.lineTo(-w / 2 + r, h / 2);
  shape.quadraticCurveTo(-w / 2, h / 2, -w / 2, h / 2 - r);
  shape.lineTo(-w / 2, -h / 2 + r);
  shape.quadraticCurveTo(-w / 2, -h / 2, -w / 2 + r, -h / 2);
  const geo = new THREE.ExtrudeGeometry(shape, {
    depth: d - bevel * 2,
    bevelEnabled: true,
    bevelSegments: 2,
    bevelSize: bevel,
    bevelThickness: bevel,
    curveSegments: 4,
    steps: 1,
  });
  geo.translate(0, 0, -d / 2 + bevel);
  geo.computeVertexNormals();
  const mesh = new THREE.Mesh(geo, mat);
  mesh.position.set(x, y, z);
  mesh.castShadow = true;
  mesh.receiveShadow = true;
  return mesh;
}

/** How far the finished body surface reaches to one side at a given height. Panels that hug the
 *  sill have to be measured off the loft, not off a station's nominal width: the section narrows
 *  fast below the waist, and a plate sized from the waist comes out wider than the car's own
 *  flank down there. */
function flankHalfWidthAt(geo, y) {
  const p = geo.attributes.position;
  let w = 0;
  for (let i = 0; i < p.count; i++) {
    if (Math.abs(p.getY(i) - y) < 0.05) w = Math.max(w, Math.abs(p.getX(i)));
  }
  return w;
}

/** A very fine strip laid on the lofted flank, so a door gap follows each car's actual section. */
function doorGapGeometry(stations, z, side) {
  let i = 0;
  while (i < stations.length - 2 && stations[i + 1].z > z) i++;
  const a = stations[i];
  const b = stations[i + 1];
  const t = Math.max(0, Math.min(1, (z - a.z) / (b.z - a.z)));
  const st = {};
  for (const key of ['hw', 'hwTop', 'yc', 'hh', 'n']) st[key] = a[key] + (b[key] - a[key]) * t;
  const positions = [];
  const indices = [];
  const steps = 28;
  const halfGap = 0.0045;
  for (let j = 0; j <= steps; j++) {
    const f = j / steps;
    // Walk from the lower sill, around the waist, to the shoulder on the same side of the shell.
    const u = side > 0 ? 0.86 + f * 0.28 : 0.64 - f * 0.28;
    const [x, y] = sectionPoint(st, u);
    const zBend = z + 0.012 * Math.sin(Math.PI * f);
    positions.push(x + side * 0.0065, y, zBend - halfGap, x + side * 0.0065, y, zBend + halfGap);
    if (j < steps) {
      const p = j * 2;
      indices.push(p, p + 1, p + 3, p, p + 3, p + 2);
    }
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
  g.setIndex(indices);
  g.computeVertexNormals();
  return g;
}

/** Rear wing. An airfoil section costs more triangles than it reads for at this distance, so
 *  the plane is a thin slab and the shape is carried by the endplates and the mounts. */
function wingGroup({ type, span, chord, lift, mats, z }) {
  if (type === 'none') return null;
  const g = new THREE.Group();
  const main = box(span, 0.045, chord, mats.carbon);
  main.position.y = lift;
  main.rotation.x = -0.14;
  g.add(main);
  if (type === 'gt' || type === 'apex') {
    const flap = box(span, 0.035, chord * 0.36, mats.carbon);
    flap.position.set(0, lift + 0.07, -chord * 0.52);
    flap.rotation.x = -0.7;
    g.add(flap);
  }
  if (type !== 'lip') {
    for (const s of [1, -1]) {
      const plateHeight = type === 'apex' || type === 'veloce' ? 0.12 : lift * 0.72;
      const plate = box(0.03, plateHeight, chord * 1.15, mats.trim);
      plate.position.set(s * span * 0.48, type === 'apex' || type === 'veloce' ? lift - plateHeight * 0.5 : lift * 0.36, -chord * 0.04);
      g.add(plate);
    }
    for (const s of [-1, 1]) {
      const st = box(0.055, lift, chord * 0.24, type === 'swan' ? mats.chrome : mats.trim);
      st.position.set(s * span * 0.2, lift * 0.5, chord * 0.12);
      g.add(st);
    }
  }
  g.position.set(0, 0, z);
  return g;
}

/* ------------------------------------------------------------------ forms */

/**
 * One entry per car. `tub` is the side profile as keyframes from nose to tail, `cab` the
 * greenhouse, and the rest is what each car is known for. Heights are multiples of the belt line,
 * so a car's art and its camera can never disagree about where the roof is.
 */
export const FORMS = {
  aurora: {
    tub: [
      T(0.50, 0.78, 0.68, 0.40, 0.83, 5),
      T(0.45, 0.91, 0.84, 0.32, 0.91, 6),
      T(0.34, 0.97, 0.92, 0.28, 1.00, 7),
      T(0.18, 1.00, 0.97, 0.27, 1.08, 7),
      T(0.00, 1.00, 0.98, 0.27, 1.12, 7),
      T(-0.16, 1.00, 0.97, 0.27, 1.12, 7),
      T(-0.30, 0.99, 0.95, 0.29, 1.10, 7),
      T(-0.44, 0.95, 0.90, 0.33, 1.06, 6),
      T(-0.50, 0.87, 0.82, 0.40, 1.00, 5),
    ],
    cab: { z0: 0.22, z1: -0.44, hw: 0.88, hwTop: 0.76, yTop: 1.78, n: 5.0, roof: 0.40, rake: [0.20, 0.16] },
    wheels: { style: 'spoke', spokes: 5, flare: 0.035, archMat: 'paint' },
    wing: 'gt',
    nose: { splitter: 0.35, grille: 'slat', lights: 'wedge' },
    tail: { bar: false, diffuser: 0.25, exhausts: 1 },
    clearance: 0.145,
  },
  veloce: {
    tub: [
      T(0.50, 0.78, 0.67, 0.28, 0.76, 5),
      T(0.46, 0.91, 0.83, 0.24, 0.86, 6),
      T(0.32, 0.98, 0.93, 0.22, 0.96, 7),
      T(0.14, 1.00, 0.97, 0.21, 1.05, 7),
      T(-0.04, 1.00, 0.98, 0.21, 1.08, 7),
      T(-0.22, 1.00, 0.97, 0.21, 1.09, 7),
      T(-0.36, 0.99, 0.94, 0.24, 1.05, 7),
      T(-0.47, 0.94, 0.88, 0.28, 0.99, 6),
      T(-0.50, 0.86, 0.80, 0.34, 0.94, 5),
    ],
    cab: { z0: 0.08, z1: -0.42, hw: 0.86, hwTop: 0.74, yTop: 1.74, n: 4.6, roof: 0.24, rake: [0.30, 0.40] },
    wheels: { style: 'spoke', spokes: 5, flare: 0.05, archMat: 'paint' },
    wing: 'gt',
    nose: { splitter: 0.85, grille: 'mouth', lights: 'slash' },
    tail: { bar: true, diffuser: 0.7, exhausts: 0 },
    clearance: 0.125,
  },
  nord: {
    tub: [
      T(0.50, 0.77, 0.68, 0.38, 0.79, 5),
      T(0.45, 0.90, 0.83, 0.29, 0.90, 6),
      T(0.33, 0.97, 0.93, 0.25, 1.00, 7),
      T(0.16, 1.00, 0.97, 0.24, 1.08, 7),
      T(0.00, 1.00, 0.98, 0.24, 1.12, 7),
      T(-0.18, 1.00, 0.97, 0.24, 1.11, 7),
      T(-0.32, 0.99, 0.93, 0.26, 1.02, 7),
      T(-0.45, 0.94, 0.87, 0.30, 0.96, 6),
      T(-0.50, 0.85, 0.78, 0.38, 0.90, 5),
    ],
    // a three-box: the cabin stops well short of the tail, leaving a boot lid behind it
    cab: { z0: 0.16, z1: -0.31, hw: 0.88, hwTop: 0.78, yTop: 1.72, n: 5.2, roof: 0.44, rake: [0.24, 0.36] },
    wheels: { style: 'spoke', spokes: 6, flare: 0.03, archMat: 'paint' },
    wing: 'gt',
    nose: { splitter: 0.4, grille: 'slat', lights: 'rect' },
    tail: { bar: false, diffuser: 0.2, exhausts: 2 },
    clearance: 0.135,
  },
  tempest: {
    tub: [
      T(0.50, 0.70, 0.60, 0.18, 0.66, 5),
      T(0.46, 0.85, 0.75, 0.16, 0.74, 6),
      T(0.34, 0.95, 0.88, 0.15, 0.82, 7),
      T(0.16, 1.00, 0.95, 0.14, 0.88, 6),
      T(-0.02, 1.00, 0.99, 0.14, 0.96, 6),
      T(-0.20, 1.00, 0.98, 0.14, 1.00, 6),
      T(-0.36, 0.99, 0.93, 0.16, 1.00, 5),
      T(-0.47, 0.92, 0.82, 0.20, 0.95, 4),
      T(-0.50, 0.80, 0.70, 0.26, 0.90, 3),
    ],
    // cab-forward mid-engined: the cabin sits over the front axle and stops dead at the hips
    cab: { z0: 0.26, z1: -0.26, hw: 0.84, hwTop: 0.72, yTop: 1.60, n: 4.4, roof: 0.30, foot: 1.14, rake: [0.28, 0.30] },
    wheels: { style: 'mesh', spokes: 9, flare: 0.07, archMat: 'paint' },
    wing: 'gt',
    nose: { splitter: 1.0, grille: 'vents', lights: 'slash' },
    tail: { bar: true, diffuser: 1.0, exhausts: 2 },
    clearance: 0.112,
    sideIntake: true,
  },
  pinnacle: {
    tub: [
      T(0.50, 0.50, 0.36, 0.22, 0.44, 3),
      T(0.46, 0.74, 0.56, 0.12, 0.58, 5),
      T(0.34, 0.91, 0.81, 0.10, 0.70, 6),
      T(0.14, 1.00, 0.93, 0.10, 0.84, 6),
      T(-0.04, 1.00, 1.00, 0.10, 0.94, 6),
      T(-0.24, 1.00, 1.00, 0.10, 1.00, 6),
      T(-0.38, 1.00, 0.95, 0.12, 1.02, 5),
      T(-0.47, 0.93, 0.85, 0.16, 0.98, 4),
      T(-0.50, 0.82, 0.74, 0.22, 0.92, 3),
    ],
    cab: { z0: 0.22, z1: -0.22, hw: 0.82, hwTop: 0.70, yTop: 1.48, n: 4.2, roof: 0.26, foot: 1.12, rake: [0.30, 0.34] },
    wheels: { style: 'dish', spokes: 5, flare: 0.09, archMat: 'matte' },
    wing: 'swan',
    nose: { splitter: 1.25, grille: 'none', lights: 'bar' },
    tail: { bar: true, diffuser: 1.3, exhausts: 0 },
    clearance: 0.098,
    sideIntake: true,
    fin: true,
  },
  kerbside: {
    tub: [
      T(0.50, 0.78, 0.68, 0.40, 0.87, 5),
      T(0.45, 0.91, 0.83, 0.34, 0.99, 6),
      T(0.33, 0.97, 0.92, 0.31, 1.10, 7),
      T(0.16, 1.00, 0.96, 0.30, 1.15, 7),
      T(0.00, 1.00, 0.97, 0.30, 1.16, 7),
      T(-0.18, 1.00, 0.96, 0.30, 1.15, 7),
      T(-0.32, 0.99, 0.93, 0.31, 1.11, 7),
      T(-0.45, 0.94, 0.87, 0.34, 1.04, 6),
      T(-0.50, 0.84, 0.78, 0.40, 0.97, 5),
    ],
    cab: { z0: 0.18, z1: -0.42, hw: 0.90, hwTop: 0.80, yTop: 1.83, n: 5.4, roof: 0.42, rake: [0.20, 0.18] },
    wheels: { style: 'spoke', spokes: 5, flare: 0.11, archMat: 'matte' },
    wing: 'gt',
    nose: { splitter: 0.5, grille: 'mouth', lights: 'wedge', lightPod: true },
    tail: { bar: false, diffuser: 0.3, exhausts: 1, mudflaps: true },
    clearance: 0.235,
    roofScoops: true,
  },
};

// The later cars have their own profiles and hardware; they no longer inherit Veloce's coupe.
FORMS.cinder = {
  ...FORMS.veloce,
  tub: [T(.50,.83,.76,.34,.86,6),T(.45,.94,.88,.28,.97,7),T(.32,.99,.96,.23,1.04,7),T(.12,1,.98,.21,1.10,7),T(-.08,1,.98,.21,1.10,7),T(-.26,.99,.96,.23,1.07,7),T(-.40,.97,.90,.27,1.00,6),T(-.50,.86,.80,.34,.93,5)],
  cab: { z0:.08,z1:-.35,hw:.84,hwTop:.73,yTop:1.55,n:5.0,roof:.25,rake:[.31,.37] },
  wheels: { style:'spoke',spokes:5,flare:.065,archMat:'paint' },
  wing:'lip', nose:{splitter:.75,grille:'mouth',lights:'rect'}, tail:{bar:false,diffuser:.7,exhausts:4}, clearance:.13,
};
FORMS.volt = {
  ...FORMS.aurora,
  tub: [T(.50,.78,.69,.36,.80,5),T(.45,.92,.85,.29,.92,6),T(.30,.98,.94,.25,1.03,7),T(.12,1,.98,.24,1.09,7),T(-.08,1,.98,.24,1.12,7),T(-.27,.99,.96,.26,1.09,7),T(-.42,.96,.90,.30,1.02,6),T(-.50,.85,.78,.37,.95,5)],
  cab: { z0:.20,z1:-.40,hw:.89,hwTop:.78,yTop:1.85,n:5.0,roof:.39,rake:[.25,.22] },
  wheels:{style:'dish',spokes:5,flare:.065,archMat:'matte'}, wing:'low',
  nose:{splitter:.55,grille:'vents',lights:'slash'}, tail:{bar:true,diffuser:.55,exhausts:0}, clearance:.15,
};
FORMS.stratos = {
  ...FORMS.tempest,
  tub: [T(.50,.75,.64,.24,.69,5),T(.45,.90,.81,.20,.78,6),T(.31,.98,.93,.16,.90,7),T(.12,1,.97,.15,1.01,7),T(-.08,1,.99,.15,1.06,7),T(-.27,.99,.97,.17,1.08,7),T(-.42,.96,.91,.20,1.03,6),T(-.50,.85,.77,.27,.95,5)],
  cab: { z0:.18,z1:-.27,hw:.86,hwTop:.74,yTop:1.70,n:4.5,roof:.28,foot:1.14,rake:[.29,.34] },
  wheels:{style:'spoke',spokes:5,flare:.065,archMat:'paint'}, wing:'gt',
  nose:{splitter:.8,grille:'mouth',lights:'rect'}, tail:{bar:false,diffuser:.9,exhausts:1}, clearance:.12,sideIntake:true,
};
FORMS['apex-gt'] = {
  ...FORMS.pinnacle,
  tub: [T(.50,.77,.67,.20,.64,5),T(.46,.88,.79,.16,.74,6),T(.33,.97,.92,.13,.87,7),T(.14,1,.98,.12,.99,7),T(-.06,1,.99,.12,1.04,7),T(-.25,1,.98,.13,1.07,7),T(-.40,.98,.93,.16,1.04,6),T(-.50,.87,.80,.22,.96,5)],
  cab:{z0:.17,z1:-.28,hw:.84,hwTop:.72,yTop:1.62,n:4.4,roof:.27,foot:1.13,rake:[.30,.35]},
  wheels:{style:'spoke',spokes:5,flare:.075,archMat:'paint'}, wing:'gt',
  nose:{splitter:1.1,grille:'mouth',lights:'rect'}, tail:{bar:true,diffuser:1.2,exhausts:2}, clearance:.105, sideIntake:true,fin:false,
};

export function formFor(spec) {
  return FORMS[spec.id] || FORMS.veloce;
}

/* ------------------------------------------------------------------ interior */

/**
 * A band of the canopy's own surface, hung a given distance under whatever the crown is doing.
 *
 * Neither of the two obvious cuts works. A band of fixed section width is a ribbon that wanders
 * across the cabin as the roof rakes away; a band at a fixed height thickens and thins with the
 * curvature and buries the windscreen. Hanging it under the crown instead gives a parallel edge that
 * closes to nothing exactly where the glass starts, which is the shape both a roof panel and its
 * headliner actually have.
 *
 * `hang` may be a function of the row so a panel can narrow as the greenhouse falls away from it.
 * Rows that cannot clear `minAbove` are dropped, which is what ends the strip instead of trailing it
 * down the screen.
 */
function crownBandGeometry(stations, { seg = 25, outward = -0.05, hang = 0.13, minAbove = 0, sub = 3 } = {}) {
  // The body is lofted from about twenty rows, which is plenty for a paint surface but leaves a
  // cut edge as a staircase. Interpolating extra rows is what makes the trim's lower edge a line.
  const rows = [];
  for (let i = 0; i < stations.length; i++) {
    const a = stations[i];
    rows.push(a);
    const b = stations[i + 1];
    if (!b) continue;
    for (let k = 1; k < sub; k++) {
      const f = k / sub;
      rows.push({
        z: a.z + (b.z - a.z) * f,
        hw: a.hw + (b.hw - a.hw) * f,
        hwTop: a.hwTop + (b.hwTop - a.hwTop) * f,
        yc: a.yc + (b.yc - a.yc) * f,
        hh: a.hh + (b.hh - a.hh) * f,
        n: a.n + (b.n - a.n) * f,
      });
    }
  }
  const rings = [];
  for (const st of rows) {
    const s = { ...st, hw: st.hw + outward, hwTop: st.hwTop + outward, yc: st.yc + outward * 0.5 };
    const crown = s.yc + s.hh;
    const drop = typeof hang === 'function' ? hang(st.z, crown) : hang;
    const floor = crown - drop;
    if (floor < minAbove) continue;
    const pts = sectionPoints(s, seg, true);
    let lo = -1;
    let hi = -1;
    for (let i = 0; i < pts.length; i++) {
      if (pts[i][1] < floor) continue;
      if (lo < 0) lo = i;
      hi = i;
    }
    if (lo < 0 || hi - lo < 2) continue;
    rings.push({ pts: pts.slice(lo, hi + 1), z: st.z, lo, seg });
  }
  if (rings.length < 2) return null;
  /* Weld the rows onto the widest one. Welding onto the narrowest would let a single pinched row --
     the tip where a tapering panel closes -- strangle the whole surface down to a ribbon. Narrower
     rows repeat their end points instead, which is what fans a panel shut. */
  const n = Math.max(...rings.map((r) => r.pts.length));
  const pos = [];
  const uv = [];
  rings.forEach((ring, ri) => {
    const v = rings.length > 1 ? ri / (rings.length - 1) : 0;
    for (let i = 0; i < n; i++) {
      const local = Math.round((i / (n - 1)) * (ring.pts.length - 1));
      pos.push(ring.pts[local][0], ring.pts[local][1], ring.z);
      // the same section coordinate the body loft uses, so a panel cut off the crown lands on the
      // same part of the livery as the car it belongs to rather than sampling one flat texel
      uv.push(((ring.lo + local) / (ring.seg - 1)) * 0.5, v);
    }
  });
  const idx = [];
  for (let r = 0; r < rings.length - 1; r++) {
    for (let i = 0; i < n - 1; i++) {
      const a = r * n + i;
      const b = a + 1;
      const c = a + n;
      const d = c + 1;
      idx.push(a, c, b, b, c, d);
    }
  }
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  geo.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
  geo.setIndex(idx);
  geo.computeVertexNormals();
  return geo;
}

/** A rounded seat cushion, extruded with real edge radii instead of a stack of square boxes. */
function seatPanGeometry(width, depth, thickness) {
  const front = width * 0.38;
  const rear = width * 0.5;
  const r = Math.min(0.075, depth * 0.16);
  const s = new THREE.Shape();
  // The negative shape-y edge becomes the front of the seat after the X rotation below.
  s.moveTo(-front + r, -depth / 2);
  s.lineTo(front - r, -depth / 2);
  s.quadraticCurveTo(front, -depth / 2, front + r * 0.2, -depth / 2 + r);
  s.lineTo(rear - r, depth / 2 - r);
  s.quadraticCurveTo(rear, depth / 2 - r, rear - r, depth / 2);
  s.lineTo(-rear + r, depth / 2);
  s.quadraticCurveTo(-rear, depth / 2 - r, -rear + r, depth / 2 - r);
  s.lineTo(-front - r * 0.2, -depth / 2 + r);
  s.quadraticCurveTo(-front, -depth / 2, -front + r, -depth / 2);
  const geo = new THREE.ExtrudeGeometry(s, {
    depth: thickness,
    steps: 1,
    curveSegments: 8,
    bevelEnabled: true,
    bevelSegments: 3,
    bevelSize: 0.014,
    bevelThickness: 0.012,
  });
  geo.translate(0, 0, -thickness / 2);
  geo.rotateX(-Math.PI / 2);
  return geo;
}

/** Sculpted shoulder wings and headrest, with the seat-back thickness kept inside its shell. */
function seatBackGeometry(width, height, thickness) {
  const s = new THREE.Shape();
  s.moveTo(-width * 0.34, 0);
  s.quadraticCurveTo(-width * 0.49, height * 0.025, -width * 0.48, height * 0.18);
  s.lineTo(-width * 0.42, height * 0.68);
  s.quadraticCurveTo(-width * 0.41, height * 0.79, -width * 0.30, height * 0.82);
  s.lineTo(-width * 0.27, height * 0.96);
  s.quadraticCurveTo(-width * 0.25, height, 0, height);
  s.quadraticCurveTo(width * 0.25, height, width * 0.27, height * 0.96);
  s.lineTo(width * 0.30, height * 0.82);
  s.quadraticCurveTo(width * 0.41, height * 0.79, width * 0.42, height * 0.68);
  s.lineTo(width * 0.48, height * 0.18);
  s.quadraticCurveTo(width * 0.49, height * 0.025, width * 0.34, 0);
  s.quadraticCurveTo(0, -height * 0.025, -width * 0.34, 0);
  const geo = new THREE.ExtrudeGeometry(s, {
    depth: thickness,
    steps: 1,
    curveSegments: 10,
    bevelEnabled: true,
    bevelSegments: 3,
    bevelSize: 0.014,
    bevelThickness: 0.012,
  });
  geo.translate(0, 0, -thickness / 2);
  return geo;
}

/**
 * The cabin. The body is a shell whose faces point outward, so from the driver's seat it simply is
 * not there and the eye falls through the floor onto the road. Everything that closes that box is
 * built here off the same stations the outside is lofted from, which is the only way to guarantee
 * the interior can never end up a different shape from the car around it.
 */
function buildInterior(spec, mats, { belt, L, halfW, c, cabStations, stations, arches, sillY, zHeader, roofDrop }, detail = 'full') {
  const b = spec.body;
  const g = new THREE.Group();
  g.name = 'cabin';

  // Trim has to read as plastic in a sunlit cabin, not as a silhouette: the body around it is a
  // shell lit from outside, so anything darker than this disappears and the cockpit is a black hole.
  // The emissive term stands in for the bounce light the cabin would be full of.
  const hide = new THREE.MeshStandardMaterial({
    color: 0x4a505a, roughness: 0.9, side: THREE.DoubleSide, emissive: 0x2b3038, emissiveIntensity: 0.75,
  });
  const carpet = new THREE.MeshStandardMaterial({ color: 0x30343b, roughness: 1, emissive: 0x191c21, emissiveIntensity: 0.7 });
  const seatMaps = seatTextileMaps(quality, artMobile);
  // Give every trim package its own restrained material family. On a dark, compact cockpit the
  // colour is a close-up detail, not a bright colour block, so keep the suede map in control.
  const interiorTone = ({
    aurora: 0x5b6879, veloce: 0x70504b, nord: 0x626a70,
    tempest: 0x756043, pinnacle: 0x426a68, kerbside: 0x596c4c,
    cinder: 0x604741, volt: 0x42645f, stratos: 0x5d4e71, 'apex-gt': 0x626949,
  })[spec.id] || 0x646b72;
  const leather = new THREE.MeshPhysicalMaterial({
    ...(seatMaps ? { map: seatMaps.map, roughnessMap: seatMaps.roughnessMap, normalMap: seatMaps.normalMap } : {}),
    color: seatMaps ? interiorTone : 0x3a4048,
    roughness: seatMaps ? 0.9 : 0.76, metalness: 0,
    clearcoat: seatMaps ? 0.035 : 0, clearcoatRoughness: 0.88,
    emissive: 0x1d2126, emissiveIntensity: 0.7,
  });
  if (seatMaps) leather.normalScale.set(0.17, 0.17);
  const switchgear = new THREE.MeshStandardMaterial({ color: 0x22262c, roughness: 0.45, metalness: 0.3, emissive: 0x14171b, emissiveIntensity: 0.7 });
  const glassDark = new THREE.MeshStandardMaterial({ color: 0x0b0d10, roughness: 0.25, metalness: 0.5 });
  /* The underside of a roof points away from the sun, so a physically lit trim is the colour of the
     shadow it is in. It still has to sit below the sky in value or the top of a first-person frame
     reads as cloud all the way to the edge -- but a felt that renders as a black hole eats the view
     worse than a bright one, so the bounce term is generous. */
  const trimMat = new THREE.MeshStandardMaterial({
    color: 0x565d68, roughness: 0.95, side: THREE.DoubleSide, emissive: 0x424a56, emissiveIntensity: 0.9,
  });
  /* The dash and the headliner are both moulded trim, but a first-person frame puts them one above
     the other with nothing between them, and two panels of the same value read as one slab that
     fills the view. The dash takes the darker half of the range because it is the surface the sun
     never reaches. */
  // Use the same shared twill weave as the carbon trim, but soften its reflectance for a molded
  // race dashboard. The untextured mid-grey slab looked like a floating block against the hood.
  const dashMat = mats.carbon.clone();
  dashMat.color.setHex(0x8a929e);
  dashMat.roughness = 0.62;
  dashMat.metalness = 0.18;
  dashMat.envMapIntensity = 0.72;
  dashMat.side = THREE.DoubleSide;
  if (spec.id === 'veloce') {
    // Veloce has a molded graphite dashboard, not a carbon-fibre race tub.
    dashMat.map = null;
    dashMat.color.setHex(0x292f36);
    dashMat.roughness = 0.76;
    dashMat.metalness = 0.05;
  }

  /* the lining: the body's own surface, shrunk toward its centreline, so the doors and the floor
     exist from the inside without any of it sagging through the underside of the car */
  const lining = stations.map((s) => ({ ...s, hw: s.hw - 0.062, hwTop: s.hwTop - 0.062, hh: s.hh - 0.05 }));
  const interiorSegments = detail === 'reduced'
    ? (cinematicDetail ? 34 : quality === 'high' ? 26 : 20)
    : (cinematicDetail ? 58 : quality === 'high' ? 44 : quality === 'medium' ? 36 : 30);
  const interiorArchCuts = arches.map((a) => ({ ...a, r: a.r - 0.055 }));
  const fullSkinLayer = new THREE.Group();
  fullSkinLayer.name = 'cabin-full-lining';
  const fullSkinGeo = loftGeometry(lining, { seg: interiorSegments, caps: false });
  cutArchWalls(fullSkinGeo, interiorArchCuts, halfW);
  fullSkinLayer.add(new THREE.Mesh(fullSkinGeo, hide));
  // The full inner tub is correct from outside and in chase view, but its upper arc sits directly
  // over the camera eye and becomes a broad opaque ceiling in first person. Build a second, static
  // shell with only the roof arc omitted; switching layers preserves the doors and floor without
  // asking the driver to look through the car's own bodywork.
  const cockpitSkinLayer = new THREE.Group();
  cockpitSkinLayer.name = 'cabin-cockpit-lining';
  cockpitSkinLayer.visible = false;
  const roofArcStart = Math.floor(interiorSegments * 0.12);
  const roofArcEnd = Math.ceil(interiorSegments * 0.38);
  const cockpitSkinGeo = loftGeometry(lining, {
    seg: interiorSegments, caps: false, skipBand: [roofArcStart, roofArcEnd],
  });
  cutArchWalls(cockpitSkinGeo, interiorArchCuts, halfW);
  cockpitSkinLayer.add(new THREE.Mesh(cockpitSkinGeo, hide));
  g.add(fullSkinLayer, cockpitSkinLayer);

  /* headliner and pillars: one strip of the canopy's own surface, hung under the painted roof. */
  const floorY = sillY + 0.06;
  const driverX = b.W * 0.21;
  const zFront = c.z0 * L;
  const zRear = c.z1 * L;

  /* Set the eye back into the seat, not directly under the windscreen header. At 38 cm the nearby
     roof rail projected as a beam across the top of the road view. A 62 cm seat-to-header distance
     gives the driver a natural sightline while keeping the wheel, dash and canopy attached to this
     same car-specific eye point. */
  const eyeZ = Math.min(zFront - 0.62, zHeader - 0.62);
  /* Headroom is off the roof above the driver's own head, not off the crown of the greenhouse. The
     canopy peaks a few centimetres forward of the seat and falls away behind it, so a driver placed
     from the peak sits 8 cm under his headliner -- and because the dash is pinned to the body, the
     only way to bring a dashboard into a first-person frame is to bring the eye down to meet it. */
  const crownHere = nearest(cabStations, eyeZ);
  const eye = {
    x: driverX,
    /* Two anthropometric facts, measured against the two surfaces of the cabin. A seated driver's
       eyes sit about a quarter of a metre under the roof lining and a fifth to a quarter over the
       waistline -- and a low car's cabin is only about forty centimetres deep between those two
       surfaces, so the two rules have to be met at once or the driver ends up outside his own
       bodywork. The old numbers (a third of a head of clearance, six centimetres over the belt)
       satisfied the roof and failed the waistline: the eye landed barely fifteen centimetres over
       the bonnet line, which is low enough that the hood hides the dashboard and fills the bottom
       of the frame with paint. */
    y: Math.max(belt + 0.16, Math.min(crownHere.yc + crownHere.hh - 0.24, belt + 0.40)),
    z: eyeZ,
  };
  const seatPanY = floorY + 0.2;
  const zWheel = eye.z + 0.62;
  const zHip = eye.z - 0.14;
  const zBack = Math.max(zRear + 0.12, zHip - 0.42);
  // Keep the cowl far enough ahead of the driver's eye that its near edge does not project across
  // the road. The original 24 cm wheel-to-dash offset put a 1.3 m-wide panel less than an arm's
  // length from the camera; even at the widest cockpit FOV it became a pair of black bars.
  const dashZ = Math.min(zFront - 0.03, zWheel + 0.7);

  /* The dash stands ON the body's spine rather than hiding under it. Clamping it below the crown of
     the tub -- which is what kept it from ever showing through the paint -- put the whole panel inside
     the bodywork, and the first-person frame became a slab of bonnet. What a dashboard really has to
     clear going up is the foot of the canopy over it, and what it has to stand above is the deck it is
     bolted to. Between those two, a hand below the eye is where a driver actually sees an instrument
     panel: high enough to read, low enough that the road is still over it rather than through it. */
  const deck = nearest(stations, dashZ);
  const cowl = nearest(cabStations, dashZ);
  const dashTop = Math.min(
    Math.max(cowl.yc + cowl.hh - 0.06, deck.yc + deck.hh + 0.02),
    eye.y - 0.25,
  );
  const dashY = dashTop - 0.055;
  /* The dash is measured narrower than the cabin. A panel that runs flank to flank fills the whole
     lower half of a first-person frame and the wheel in front of it loses its outline, because there
     is no bright background left for the rim to read against. */
  const dashW = Math.min(b.W * 0.44, deck.hw * 2 - 0.36);

  // An empty shell makes even a carefully modelled road car read like a showroom toy. Give each
  // cockpit a compact, car-scaled driver with a team helmet, visor, harness and hands on the wheel.
  // Keep this as its own group so the first-person camera can hide only the close figure.
  const driverFigure = (() => {
    const figure = new THREE.Group();
    figure.name = 'cockpit-driver';
    const body = new THREE.Group();
    body.name = 'cockpit-driver-body';
    const arms = new THREE.Group();
    arms.name = 'cockpit-driver-arms';
    const hands = new THREE.Group();
    hands.name = 'cockpit-driver-hands';
    const suit = new THREE.MeshStandardMaterial({
      color: 0x202832, roughness: 0.74, metalness: 0.03,
      emissive: 0x10151b, emissiveIntensity: 0.28,
    });
    const helmet = new THREE.MeshPhysicalMaterial({
      // A racing shell has a satin composite finish. The lower environment response keeps the
      // studio softboxes from turning it into a silver ball and gives the visor a clear silhouette.
      color: new THREE.Color(0x0a1118).lerp(new THREE.Color(spec.accent), 0.035), roughness: 0.68, metalness: 0.01,
      clearcoat: 0.2, clearcoatRoughness: 0.36, envMapIntensity: 0.12,
    });
    const visor = new THREE.MeshPhysicalMaterial({
      color: 0x07131c, roughness: 0.18, metalness: 0.08,
      clearcoat: 0.92, clearcoatRoughness: 0.075, envMapIntensity: 0.48,
    });
    const gloves = new THREE.MeshStandardMaterial({
      color: new THREE.Color(spec.accent).lerp(new THREE.Color(0x252c34), 0.74), roughness: 0.72,
    });
    const torsoZ = (zHip + zBack) * 0.5 + 0.07;
    const torsoY = seatPanY + 0.34;
    const add = (geometry, material, x, y, z, sx = 1, sy = 1, sz = 1, target = body) => {
      const part = new THREE.Mesh(geometry, material);
      part.position.set(x, y, z);
      part.scale.set(sx, sy, sz);
      part.castShadow = false;
      part.receiveShadow = false;
      target.add(part);
      return part;
    };
    const limb = (from, to, radius, material, target = body) => {
      const start = new THREE.Vector3(...from);
      const end = new THREE.Vector3(...to);
      const direction = end.clone().sub(start);
      const part = new THREE.Mesh(
        new THREE.CylinderGeometry(radius * 0.82, radius, direction.length(), 10, 1), material,
      );
      part.position.copy(start).add(end).multiplyScalar(0.5);
      part.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), direction.normalize());
      part.castShadow = false;
      part.receiveShadow = false;
      target.add(part);
    };

    add(new THREE.SphereGeometry(1, 20, 14), suit,
      driverX, torsoY, torsoZ, 0.235, 0.33, 0.18);
    add(new THREE.CylinderGeometry(0.078, 0.095, 0.12, 14), suit,
      driverX, torsoY + 0.29, eye.z - 0.025);
    const helmetY = eye.y - 0.04;
    const helmetZ = eye.z - 0.025;
    const helmetGeometry = new THREE.SphereGeometry(0.16, quality === 'low' ? 18 : 32, quality === 'low' ? 12 : 22);
    const helmetPosition = helmetGeometry.attributes.position;
    for (let i = 0; i < helmetPosition.count; i++) {
      const y = helmetPosition.getY(i) / 0.16;
      const x = helmetPosition.getX(i);
      const z = helmetPosition.getZ(i);
      // Narrow the jaw and taper the brow into an aerodynamic, human-scale full-face shell.
      helmetPosition.setX(i, x * (1 - Math.max(0, -y) * 0.12));
      helmetPosition.setZ(i, z * (1.06 - y * 0.025) + (z > 0 ? Math.max(0, -y) * 0.012 : 0));
    }
    helmetPosition.needsUpdate = true;
    helmetGeometry.computeVertexNormals();
    add(helmetGeometry, helmet, driverX, helmetY, helmetZ, 0.96, 1.04, 1.08);
    // A cut from the same sphere as the shell gives the face shield a true wraparound curve. The
    // old flattened sphere looked like a nose dot from the side and disappeared behind the glass.
    const visorGeometry = new THREE.SphereGeometry(
      0.165,
      cinematicDetail ? 40 : quality === 'low' ? 18 : 30,
      cinematicDetail ? 20 : quality === 'low' ? 10 : 16,
      0.64, 1.86,
      1.12, 0.9,
    );
    add(visorGeometry, visor, driverX, helmetY, helmetZ, 0.99, 1.04, 1.13);
    const helmetStripe = new THREE.Color(spec.accent);
    const helmetStripeHsl = {};
    helmetStripe.getHSL(helmetStripeHsl);
    if (helmetStripeHsl.l < 0.32) helmetStripe.set(spec.color);
    const crownStripe = new THREE.MeshPhysicalMaterial({
      color: helmetStripe, roughness: 0.34, metalness: 0.12, clearcoat: 0.55,
    });
    body.add(box(0.022, 0.006, 0.18, crownStripe,
      driverX, helmetY + 0.148, helmetZ - 0.01));

    for (const side of [-1, 1]) {
      const strap = box(0.042, 0.32, 0.014, gloves,
        driverX + side * 0.075, torsoY + 0.01, torsoZ + 0.115);
      strap.rotation.z = side * -0.26;
      body.add(strap);
    }
    const wheelY = eye.y - 0.225;
    const wheelZ = zWheel + 0.015;
    for (const side of [-1, 1]) {
      const shoulder = [driverX + side * 0.155, torsoY + 0.15, torsoZ + 0.08];
      const elbow = [driverX + side * 0.22, wheelY + 0.06, wheelZ - 0.12];
      const hand = [driverX + side * 0.105, wheelY + 0.015, wheelZ + 0.115];
      limb(shoulder, elbow, 0.045, suit, arms);
      limb(elbow, hand, 0.033, suit, arms);
      // The glove sits over the near side of the rim, close enough to read from the seat without
      // the forearm starting in the camera plane. Its group pivots at the steering hub so the hands
      // follow wheel input without allocating a pose on every render frame.
      add(new THREE.SphereGeometry(0.04, 12, 8), gloves,
        side * 0.13, 0.015, -0.025, 1, 0.7, 0.58, hands);
    }
    // Keep the head/torso separate from the forearms: exterior cameras see a seated driver, while
    // cockpit view can hide the head that would otherwise sit inside the lens and retain hands on
    // the steering rim.
    mergeDirectMeshes(body);
    mergeDirectMeshes(arms);
    mergeDirectMeshes(hands);
    // The gloves need the same rake as the wheel and sit on its ten and two o'clock positions.
    // Visible hands are a strong scale cue in first person and keep the rim from floating alone.
    hands.position.set(driverX, wheelY, wheelZ);
    hands.rotation.x = -0.55;
    figure.add(body, arms, hands);
    figure.userData.body = body;
    figure.userData.arms = arms;
    figure.userData.hands = hands;
    return figure;
  })();

  /* A headliner that hugs the crown is invisible from the seat. The crown is a round arc, so a
     lining a centimetre under it is a hairline as wide as a hand: the driver looks up and sees sky
     where his ceiling should be, with the mirror hanging off nothing. A real headliner is a nearly
     flat panel a fist under the skin, and the line that actually tells the eye the car is closed is
     its FRONT edge -- the header rail across the top of the windscreen. So the ceiling is a flat
     slab under the lowest crown over the roofed rows, spanning the cabin flank to flank, with a
     fascia on its front edge for the rail and the mirror to hang from. */
  const roofRows = cabStations.filter((st) => roofDrop(st.z, st.yc + st.hh) > 0);
  const crownLow = roofRows.length ? Math.min(...roofRows.map((st) => st.yc + st.hh)) : belt * c.yTop;
  const ceilY = Math.min(crownLow - 0.05, eye.y + 0.14);
  const headW = nearest(cabStations, zHeader).hwTop * 0.94;
  const ceilBack = cabStations[cabStations.length - 1].z * 0.9;
  const headerRail = new THREE.Group();
  headerRail.name = 'cockpit-header-rail';
  headerRail.add(box(headW * 2, 0.008, 0.018, trimMat, 0, ceilY - 0.004, zHeader + 0.015));
  g.add(headerRail);
  if (detail === 'reduced') {
    g.add(
      box(dashW, 0.12, 0.26, dashMat, 0, dashY, dashZ),
      box(b.W * 0.76, 0.05, L * 0.5, carpet, 0, floorY, -L * 0.03)
    );
    const steering = new THREE.Group();
    steering.add(new THREE.Mesh(new THREE.TorusGeometry(0.15, 0.021, 6, 20), leather));
    for (const ang of [Math.PI / 2, Math.PI * 7 / 6, Math.PI * 11 / 6]) {
      const spoke = box(0.145, 0.022, 0.022, switchgear, 0, 0, 0);
      spoke.rotation.z = ang;
      spoke.position.set(Math.cos(ang) * 0.073, Math.sin(ang) * 0.073, 0);
      steering.add(spoke);
    }
    steering.add(box(0.08, 0.07, 0.04, switchgear));
    steering.position.set(driverX, eye.y - 0.225, zWheel);
    steering.rotation.x = -0.55;
    const seats = new THREE.Group();
    for (const sx of [driverX, -driverX]) {
      seats.add(box(0.43, 0.08, 0.46, leather, sx, seatPanY, (zHip + zBack) * 0.5));
      seats.add(box(0.43, 0.46, 0.09, leather, sx, seatPanY + 0.28, zBack));
      seats.add(box(0.22, 0.14, 0.1, leather, sx, seatPanY + 0.56, zBack - 0.06));
    }
    mergeDirectMeshes(steering);
    mergeDirectMeshes(seats);
    g.add(steering, seats, driverFigure);
    g.userData.steering = steering;
    g.userData.driver = driverFigure;
    g.userData.driverBody = driverFigure.userData.body;
    g.userData.driverArms = driverFigure.userData.arms;
    g.userData.driverHands = driverFigure.userData.hands;
    g.userData.eye = eye;
    g.userData.headerRail = headerRail;
    g.userData.fullSkinLayer = fullSkinLayer;
    g.userData.cockpitSkinLayer = cockpitSkinLayer;
    mergeDirectMeshes(g);
    return g;
  }
  // Keep the inner roof as a separate part. It remains in the exterior model and in every other
  // camera, but a racing driver's eye line sits close enough to it that a full-width slab fills the
  // top third of the windscreen. The camera hides just this liner in cockpit view; the header rail
  // and the painted roof frame still establish the cabin without blocking the circuit.
  const headliner = new THREE.Group();
  headliner.name = 'cockpit-headliner';
  headliner.add(box(headW * 2, 0.02, zHeader - ceilBack, trimMat, 0, ceilY, (zHeader + ceilBack) / 2));
  g.add(headliner);
  /* A-pillars: a straight bar from the corner of the cowl to the corner of the header rail. The
     canopy is one smooth arch, so it has no edge for a pillar to follow -- a strip cut off the arch
     is a sail, because the arch's corner sweeps inward as the crown rises, and from the seat that
     sail stands in the middle of the road. A bar between the two corners is what a pillar actually
     is, and it is the frame around the glass that tells the eye it is inside a car. Its top lands on
     the glass edge, a hair inside it: pulled inboard to meet a narrow headliner, the bar leaves the
     edge of the screen and crosses the driver's view instead of framing it. */
  const pilMat = new THREE.MeshStandardMaterial({
    color: 0x22262c, roughness: 0.9, side: THREE.DoubleSide, emissive: 0x101318, emissiveIntensity: 0.6,
  });
  const pillars = new THREE.Group();
  pillars.name = 'cockpit-a-pillars';
  const cowlSt = cabStations[0];
  const headSt = nearest(cabStations, zHeader);
  const cowlDeck = nearest(stations, cowlSt.z);
  for (const side of [1, -1]) {
    const ax = side * cowlSt.hw * 0.94;
    const ay = cowlDeck.yc + cowlDeck.hh + 0.02;
    const bx = side * headSt.hwTop * 0.93;
    const by = headSt.yc + headSt.hh - 0.02;
    const dir = new THREE.Vector3(bx - ax, by - ay, headSt.z - cowlSt.z);
    const len = dir.length();
    // A narrow inner edge frames the windscreen without the solid exterior-sized bar taking over
    // the driver's near-field view. The roof and header remain in the exterior silhouette only.
    const pil = box(0.010, len, 0.012, pilMat, (ax + bx) / 2, (ay + by) / 2, (cowlSt.z + headSt.z) / 2);
    pil.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), dir.normalize());
    pillars.add(pil);
  }
  g.add(pillars);

  const floor = box(b.W * 0.76, 0.05, L * 0.5, carpet, 0, floorY, -L * 0.03);
  const tunnel = box(0.24, 0.19, L * 0.44, carpet, 0, floorY + 0.1, -L * 0.05);

  /* dash: a slab under the windscreen base with a cowl over the instruments, so the eye has
     something to sit above and the hood has something to appear behind */
  const dash = roundedPanel(dashW, 0.068, 0.24, dashMat, 0, dashY, dashZ);
  dash.rotation.x = -0.3;
  // A lower fascia connects the wheel and instruments to the interior instead of letting the
  // opened body loft expose the empty space under them. It is only drawn from the seat.
  const lowerDash = new THREE.Group();
  lowerDash.name = 'cockpit-lower-dashboard';
  const lowerZ = zWheel + 0.46;
  const lowerTop = eye.y - 0.28;
  const lowerHeight = 0.38;
  lowerDash.add(roundedPanel(b.W * 0.77, lowerHeight, 0.11, dashMat,
    0, lowerTop - lowerHeight / 2, lowerZ));
  lowerDash.add(roundedPanel(0.28, 0.27, 0.07, switchgear,
    -0.05, lowerTop - 0.24, lowerZ - 0.07));
  const dialMaterial = spec.id === 'veloce'
    ? new THREE.MeshStandardMaterial({ color: 0xadb6bd, roughness: 0.4, metalness: 0.35 }) : mats.chrome;
  for (let i = -1; i <= 1; i++) {
    const dial = new THREE.Mesh(new THREE.CylinderGeometry(0.028, 0.028, 0.018, 14), dialMaterial);
    dial.rotation.x = Math.PI / 2;
    dial.position.set(-0.05 + i * 0.075, lowerTop - 0.17, lowerZ - 0.115);
    lowerDash.add(dial);
  }
  mergeDirectMeshes(lowerDash);
  cockpitSkinLayer.add(lowerDash);
  // Only the short upper fascia belongs in the sightline. Extending this panel to the floor made
  // the dashboard fill the entire lower half of the first-person view on every vehicle.
  const fascia = roundedPanel(dashW * 0.48, 0.078, 0.06, dashMat, 0, dashY - 0.068, dashZ - 0.11);
  const defrost = box(dashW * 0.76, 0.016, 0.045, switchgear, 0, dashY + 0.037, dashZ + 0.11);
  /* the cluster is a window you read for a second, not a screen. At arm's reach a panel's angular
     size goes with its width, so a lit slab becomes the brightest thing in the frame and the driver
     ends up steering around a glowing tablet. A hooded binnacle carrying one thin rev bar says
     "instruments" in a couple of texels and stays below the top of the rim, which is where a driver
     actually reads it -- anything taller stands up over the wheel and blocks the road he is aiming
     at, and a black box on the horizon is the one thing a cockpit frame cannot survive. */
  const binnacle = roundedPanel(0.36, 0.085, 0.13, dashMat, driverX, dashY + 0.065, dashZ - 0.13);
  binnacle.rotation.x = -0.3;
  const cluster = box(0.32, 0.075, 0.014,
    new THREE.MeshStandardMaterial({ color: 0x0a0e13, emissive: 0x16272f, emissiveIntensity: 0.5, roughness: 0.4 }),
    0, 0.004, -0.064);
  binnacle.add(cluster);
  let cockpitDisplay = null;
  if (detail === 'full') {
    const displayCanvas = document.createElement('canvas');
    displayCanvas.width = artMobile ? 320 : 512;
    displayCanvas.height = artMobile ? 80 : 128;
    const displayContext = displayCanvas.getContext('2d', { alpha: false });
    const displayTexture = new THREE.CanvasTexture(displayCanvas);
    displayTexture.colorSpace = THREE.SRGBColorSpace;
    displayTexture.anisotropy = artMobile ? 1 : 4;
    const displaySurface = new THREE.Mesh(
      new THREE.PlaneGeometry(0.29, 0.072),
      new THREE.MeshBasicMaterial({ map: displayTexture, toneMapped: false })
    );
    displaySurface.name = 'cockpit-instrument-display';
    // The driver sits behind the cluster on local -Z; face the screen into the cabin, not through
    // the windscreen. A forward-facing plane existed in the model but was backface-culled in-game.
    // Stand a few millimetres proud of the cluster's near face. Sitting behind that face made
    // the canvas texture disappear into the instrument housing at cockpit angles.
    displaySurface.position.z = -0.010;
    displaySurface.rotation.y = Math.PI;
    displaySurface.renderOrder = 1;
    cluster.add(displaySurface);
    cockpitDisplay = {
      canvas: displayCanvas, context: displayContext, texture: displayTexture,
      lastUpdate: -Infinity, lastSpeed: -1, lastGear: -1, lastRpmBand: -1, lastShift: false,
      label: `${spec.name.toUpperCase()} / RACE`,
      accent: spec.id === 'nord' ? '#8ed4df' : spec.id === 'tempest' ? '#ffc35b'
        : spec.id === 'pinnacle' ? '#4bd6bd' : `#${spec.accent.toString(16).padStart(6, '0')}`,
    };
    updateCockpitDisplay(cockpitDisplay, { speed: 0, gear: 1, revFrac: 0 }, performance.now());
  }
  const vents = new THREE.Group();
  for (let i = 0; i < 3; i++) {
    const v = box(0.13, 0.055, 0.03, switchgear, (i - 1) * 0.19, dashY + 0.06, dashZ + 0.11);
    v.rotation.x = -0.2;
    vents.add(v);
  }

  /* steering wheel on a column: 300 mm, the size a race car actually uses, because a road-car rim
     at this stand-off fills the windscreen instead of framing it.
     Three spokes out from the hub, not three bars across the diameter: the bars made a six-armed
     asterisk that read as a games controller rather than a wheel. */
  const wheel = new THREE.Group();
  const rim = new THREE.Mesh(new THREE.TorusGeometry(0.15, 0.021, 8, spec.id === 'veloce' ? 10 : 30), leather);
  wheel.add(rim);
  const spokeAngles = spec.id === 'veloce' ? [0, Math.PI, Math.PI * 1.5] : [Math.PI / 2, Math.PI * 7 / 6, Math.PI * 11 / 6];
  for (const ang of spokeAngles) {
    const spoke = box(0.145, 0.022, 0.022, spec.id === 'veloce' ? mats.chrome : switchgear, 0, 0, 0);
    spoke.rotation.z = ang;
    spoke.position.set(Math.cos(ang) * 0.073, Math.sin(ang) * 0.073, 0);
    wheel.add(spoke);
  }
  const wheelHub = new THREE.Mesh(new THREE.CylinderGeometry(spec.id === 'veloce' ? 0.057 : 0.047,
    spec.id === 'veloce' ? 0.057 : 0.052, 0.034, spec.id === 'veloce' ? 6 : 14), new THREE.MeshStandardMaterial({
    color: 0x15181c, roughness: 0.4, metalness: 0.3, emissive: spec.accent, emissiveIntensity: 0.07,
  }));
  wheelHub.rotation.x = Math.PI / 2;
  wheelHub.position.z = spec.id === 'veloce' ? -0.015 : 0.012;
  wheel.add(wheelHub);
  if (spec.id === 'veloce') {
    const logoCanvas = document.createElement('canvas');
    logoCanvas.width = 128;
    logoCanvas.height = 64;
    const logoContext = logoCanvas.getContext('2d');
    logoContext.clearRect(0, 0, 128, 64);
    logoContext.fillStyle = '#f4f5f4';
    logoContext.textAlign = 'center';
    logoContext.textBaseline = 'middle';
    logoContext.font = 'bold 30px sans-serif';
    logoContext.fillText('APEX', 64, 33);
    const logoTexture = new THREE.CanvasTexture(logoCanvas);
    logoTexture.colorSpace = THREE.SRGBColorSpace;
    const logo = new THREE.Mesh(new THREE.PlaneGeometry(0.067, 0.033),
      new THREE.MeshBasicMaterial({ map: logoTexture, transparent: true, depthWrite: false, toneMapped: false }));
    logo.rotation.y = Math.PI;
    logo.position.z = -0.034;
    logo.name = 'veloce-steering-emblem';
    wheel.add(logo);
  }
  /* Paddles behind the rim: the one pair of shapes that says "sequential gearbox" at a glance,
     and the player is shifting by hand, so the wheel should show what the buttons are for. */
  for (const s of [-1, 1]) {
    const pad = box(0.052, 0.014, 0.03, switchgear, s * 0.128, 0.052, -0.03);
    pad.rotation.z = s * 0.34;
    wheel.add(pad);
  }
  const column = box(0.05, 0.05, 0.16, switchgear, 0, 0, 0.11);
  wheel.add(column);
  /* A dead-centre mark on the rim. A black ring against a black dash is a blob; one pale index at
     twelve o'clock is what tells the eye it is looking at a wheel, and it is the only part of the
     rim that visibly sweeps when the driver steers. */
  const trimAccent = ({ aurora:0xc4d3df, veloce:0xd93838, nord:0xbce74b, kerbside:0x82df47, tempest:0xf5a51d, cinder:0xe65d39, pinnacle:0x1bb5a4, volt:0x71ecdc, stratos:0x7958c8, 'apex-gt':0xd5df35 })[spec.id] || spec.accent;
  const mark = box(0.022, 0.012, 0.006,
    new THREE.MeshStandardMaterial({ color: trimAccent, roughness: 0.62, emissive: 0x3a4048, emissiveIntensity: 0.5 }),
    0, 0.152, -0.026);
  wheel.add(mark);
  wheel.position.set(driverX, eye.y - 0.225, zWheel);
  /* Height and rake both come down to the same thing: the hub has to be in the picture and the top
     of the rim must not be. A wheel set so low that only its upper tube clears the bottom of the
     frame is a featureless black arc nobody reads as a steering wheel; set so high that the rim
     crosses the horizon, it is a bar laid across the road the driver is aiming at. Between those
     two sits the real thing, where the eye looks over the rim at the road and through it at the
     hub. A rim laid back past about thirty degrees shows its edge rather than its face. */
  wheel.rotation.x = -0.55;

  const consoleBox = box(0.26, 0.1, Math.abs(zHip - zBack) + 0.3, hide, 0, floorY + 0.16, (zHip + zBack) * 0.5);
  const lever = new THREE.Mesh(new THREE.CylinderGeometry(0.016, 0.02, 0.19, 8), switchgear);
  lever.position.set(0, floorY + 0.3, zHip + 0.12);
  lever.rotation.x = -0.3;
  const knob = new THREE.Mesh(new THREE.SphereGeometry(0.032, 10, 8), glassDark);
  knob.position.set(0, floorY + 0.39, zHip + 0.06);
  if (spec.id === 'veloce') {
    // The reference has a raised centre tunnel, a silver manual shifter and red switch surround.
    const tunnel = new THREE.Group();
    tunnel.name = 'veloce-centre-console';
    const topY = eye.y - 0.53;
    const centreZ = eye.z + 0.62;
    const consoleBody = roundedPanel(0.28, 0.12, 0.44, dashMat, -0.035, topY, centreZ);
    consoleBody.rotation.x = -0.10;
    tunnel.add(consoleBody);
    const bezel = box(0.13, 0.012, 0.19, mats.chrome, -0.035, topY + 0.068, eye.z + 0.50);
    tunnel.add(bezel);
    const redTrim = new THREE.MeshStandardMaterial({ color: 0xbb202f, roughness: 0.45, metalness: 0.15 });
    tunnel.add(box(0.10, 0.015, 0.145, redTrim, -0.035, topY + 0.078, eye.z + 0.50));
    tunnel.add(box(0.075, 0.017, 0.11, switchgear, -0.035, topY + 0.09, eye.z + 0.50));
    const shift = new THREE.Mesh(new THREE.CylinderGeometry(0.012, 0.018, 0.14, 10), mats.chrome);
    shift.position.set(-0.035, topY + 0.15, eye.z + 0.50);
    shift.rotation.x = -0.18;
    tunnel.add(shift);
    const shiftKnob = new THREE.Mesh(new THREE.SphereGeometry(0.026, 12, 8), switchgear);
    shiftKnob.position.set(-0.035, topY + 0.225, eye.z + 0.487);
    tunnel.add(shiftKnob);
    for (const side of [-1, 1]) for (let i = 0; i < 2; i++) {
      tunnel.add(box(0.035, 0.012, 0.04, switchgear, -0.035 + side * 0.09,
        topY + 0.071, eye.z + 0.68 + i * 0.065));
    }
    mergeDirectMeshes(tunnel);
    fullSkinLayer.add(tunnel);
    cockpitSkinLayer.add(tunnel.clone(true));
  }

  const seats = new THREE.Group();
  const panLen = Math.max(0.42, Math.abs(zHip - zBack) * 0.95);
  const strapMat = new THREE.MeshStandardMaterial({ color: trimAccent, roughness: 0.9 });
  const stitchColor = new THREE.Color(spec.accent).lerp(new THREE.Color(0x77828d), 0.58);
  const stitching = new THREE.MeshStandardMaterial({ color: stitchColor, roughness: 0.88, metalness: 0.02 });
  const seatPan = seatPanGeometry(0.45, panLen, 0.085);
  const seatBack = seatBackGeometry(0.45, 0.64, 0.105);
  const bolsterGeo = new THREE.SphereGeometry(1, cinematicDetail ? 24 : quality === 'high' ? 18 : 12,
    cinematicDetail ? 16 : quality === 'high' ? 12 : 8);
  for (const sx of [driverX, -driverX]) {
    const seatZ = (zHip + zBack) * 0.5 + 0.06;
    const pan = new THREE.Mesh(seatPan, leather);
    pan.position.set(sx, seatPanY + 0.025, seatZ);
    pan.castShadow = true;
    seats.add(pan);
    const back = new THREE.Mesh(seatBack, leather);
    back.position.set(sx, seatPanY + 0.075, zBack);
    back.rotation.x = -0.19;
    seats.add(back);
    // Soft side bolsters add a shoulder shape to the bucket and keep the seating silhouette from
    // reading as a rectangular block through the side glass.
    for (const side of [-1, 1]) {
      const backBolster = new THREE.Mesh(bolsterGeo, leather);
      backBolster.scale.set(0.073, 0.235, 0.074);
      backBolster.position.set(sx + side * 0.165, seatPanY + 0.32, zBack + 0.044);
      backBolster.rotation.x = -0.19;
      seats.add(backBolster);
      const panBolster = new THREE.Mesh(bolsterGeo, leather);
      panBolster.scale.set(0.064, 0.052, panLen * 0.38);
      panBolster.position.set(sx + side * 0.165, seatPanY + 0.085, seatZ + 0.018);
      seats.add(panBolster);
    }
    // Fine contrasting stitch lines, only a few millimetres wide, catch the showroom key light.
    for (const side of [-1, 1]) {
      const seam = box(0.006, 0.38, 0.006, stitching, sx + side * 0.115, seatPanY + 0.31, zBack + 0.06);
      seam.rotation.x = -0.19;
      seats.add(seam);
    }
    // a belt is the one thing that makes a cockpit read as occupied from the outside too
    const strap = box(0.05, 0.5, 0.012, strapMat, sx + 0.13, seatPanY + 0.29, zBack + 0.03);
    strap.rotation.set(-0.19, 0, 0.34);
    seats.add(strap);
    const buckle = box(0.075, 0.055, 0.025, mats.chrome, sx + 0.12, seatPanY + 0.065, seatZ + 0.06);
    seats.add(buckle);
  }

  /* The mirror belongs at the top of the windscreen, and the top of the windscreen is the header rail.
     Measuring it back from the windscreen base instead puts it a fixed distance in front of the
     cowl, which on a long-nosed car is a metre ahead of the driver at his own eye height -- and a
     black box floating on the sightline reads as an object lying on the bonnet. Under the headliner
     at the header it hangs where a mirror actually mounts and never stands through the paint. */
  const mz = zHeader - 0.02;
  /* Measured up from the eye, then hung off the header rail, because the two do not agree: pinned to
     the roof alone, a shallow cabin drops the mirror onto the sightline and a black box sits in the
     middle of the road. And it hangs over the DRIVER, not over the middle of the car: the first-person
     camera rides the seat, which is a third of the car's width off the centreline, so a mirror on the
     centreline sits thirty degrees to his right -- at the edge of the frame, where it is scenery
     rather than a mirror. Its foot lands in the rail's fascia, not on bare glass: a foot that touches
     nothing the eye can see makes the mirror float. */
  const mirror = box(0.058, 0.018, 0.014, switchgear, driverX * 0.45, ceilY - 0.035, mz + 0.12);
  mirror.name = 'cockpit-rear-view-mirror';
  mirror.rotation.x = -0.12;
  // a foot on the lining is what lets a screen sit below a roof without reading as a loose box
  mirror.add(box(0.016, 0.028, 0.014, switchgear, 0, 0.021, 0.004));
  // the face a driver sees is the road behind him, not the sky: chrome threw the sunset back at him,
  // and a black slab reads as a hole -- a dark metal face catches the sky the way glass does
  const mirrorGlass = box(0.046, 0.012, 0.006,
    new THREE.MeshStandardMaterial({ color: 0x2a333c, roughness: 0.1, metalness: 0.9, emissive: 0x141a20, emissiveIntensity: 0.5 }),
    0, 0, -0.016);
  mirror.add(mirrorGlass);

  /* door cards: a panel standing on the sill up to the belt, so the side of the cabin is a wall
     with a shape to it rather than a strip of plastic floating in the middle of the doorway. It
     stops at the driver's shoulder -- a door that reaches past the eye puts a slab in the window. */
  const cardH = Math.max(0.12, belt - floorY - 0.07);
  const cardLen = (zFront - zRear) * 0.55;
  const cardZ = eye.z - 0.06 - cardLen / 2;
  for (const sx of [1, -1]) {
    const card = box(0.03, cardH, cardLen, hide, sx * (b.W * 0.39), floorY + cardH / 2, cardZ);
    card.rotation.z = sx * 0.07;
    g.add(card);
    g.add(box(0.07, 0.05, cardLen * 0.42, switchgear, sx * (b.W * 0.375), floorY + cardH - 0.06, cardZ + 0.05));
  }

  mergeDirectMeshes(vents);
  mergeDirectMeshes(seats);
  mergeDirectMeshes(wheel);
  if (binnacle.children[0]) mergeDirectMeshes(binnacle.children[0]);
  mergeDirectMeshes(mirror);
  // A compact centre display and coloured trim distinguish each cabin without blocking the road.
  const consoleDisplay = new THREE.Group();
  consoleDisplay.name = `${spec.id}-centre-display`;
  const screenWidth = spec.id === 'volt' ? 0.31 : 0.23;
  consoleDisplay.add(box(screenWidth + 0.025, 0.105, 0.024, switchgear, 0, 0, 0));
  const screenCanvas = document.createElement('canvas');
  screenCanvas.width = 256;
  screenCanvas.height = 96;
  const screenContext = screenCanvas.getContext('2d');
  screenContext.fillStyle = '#10191e';
  screenContext.fillRect(0, 0, 256, 96);
  screenContext.fillStyle = spec.id === 'veloce' ? '#bce85d' : `#${trimAccent.toString(16).padStart(6, '0')}`;
  screenContext.font = 'bold 20px sans-serif';
  screenContext.fillText(spec.id === 'volt' ? 'EV  100%' : 'APEX', 12, 28);
  screenContext.globalAlpha = 0.7;
  for (let i = 0; i < 3; i++) screenContext.fillRect(14, 39 + i * 15, 110 - i * 18, 4);
  screenContext.globalAlpha = 1;
  if (spec.id === 'volt') {
    screenContext.strokeStyle = '#94ffe8';
    screenContext.lineWidth = 3;
    screenContext.strokeRect(176, 20, 54, 32);
    screenContext.fillRect(181, 25, 44, 22);
  } else {
    screenContext.fillRect(172, 20, 54, 4);
    screenContext.fillRect(172, 31, 38, 4);
  }
  const screenTexture = new THREE.CanvasTexture(screenCanvas);
  screenTexture.colorSpace = THREE.SRGBColorSpace;
  const screenFace = new THREE.Mesh(new THREE.PlaneGeometry(screenWidth, 0.075),
    new THREE.MeshBasicMaterial({ map: screenTexture, toneMapped: false }));
  screenFace.rotation.y = Math.PI;
  screenFace.position.set(0, 0.003, -0.018);
  screenFace.name = 'centre-screen-face';
  consoleDisplay.add(screenFace);
  consoleDisplay.position.set(0.12, dashY + 0.035, dashZ - 0.13);
  g.add(consoleDisplay);
  const cockpitParts = [floor, tunnel, dash, fascia, defrost, binnacle, vents, wheel, seats, mirror, driverFigure];
  if (spec.id !== 'veloce') cockpitParts.push(consoleBox);
  if (spec.id !== 'volt' && spec.id !== 'veloce') cockpitParts.push(lever, knob);
  g.add(...cockpitParts);
  mergeDirectMeshes(g);
  g.userData.steering = wheel;
  g.userData.driver = driverFigure;
  g.userData.driverBody = driverFigure.userData.body;
  g.userData.driverArms = driverFigure.userData.arms;
  g.userData.driverHands = driverFigure.userData.hands;
  g.userData.eye = eye;
  g.userData.cockpitMirror = mirror;
  g.userData.headliner = headliner;
  g.userData.headerRail = headerRail;
  g.userData.pillars = pillars;
  g.userData.fullSkinLayer = fullSkinLayer;
  g.userData.cockpitSkinLayer = cockpitSkinLayer;
  g.userData.cockpitDisplay = cockpitDisplay;
  return g;
}

/** Update the physical instrument panel only in cockpit view, and at a restrained 10 Hz cadence. */
export function updateCockpitDisplay(display, car, now = performance.now()) {
  if (!display?.context || !display.texture || !car || now - display.lastUpdate < 100) return;
  if (display.draw) {
    display.draw(car);
    display.lastUpdate = now;
    return;
  }
  display.updateExtra?.(car);
  const speed = Math.round(Math.abs(car.speed) * 3.6);
  const gear = car.reverse ? 'R' : String(car.gear || 1);
  const rpmBand = Math.round(clamp(car.revFrac ?? car.rpm ?? 0, 0, 1.12) * 10);
  const shift = car.shiftFlash > 0 || car.overRev;
  if (speed === display.lastSpeed && gear === display.lastGear && rpmBand === display.lastRpmBand
      && shift === display.lastShift) {
    display.lastUpdate = now;
    return;
  }

  const { canvas: c, context: x } = display;
  const scale = c.width / 384;
  x.textAlign = 'left';
  x.setTransform(scale, 0, 0, scale, 0, 0);
  x.fillStyle = '#071116';
  x.fillRect(0, 0, 384, 96);
  x.fillStyle = shift ? '#17281f' : '#0a171d';
  x.fillRect(2, 2, 380, 92);
  x.strokeStyle = shift ? 'rgba(190,236,91,0.52)' : 'rgba(128,173,190,0.22)';
  x.lineWidth = 1;
  x.strokeRect(2.5, 2.5, 379, 91);

  x.fillStyle = '#8fa7b0';
  x.font = '700 9px Arial, sans-serif';
  x.textBaseline = 'middle';
  x.fillText(display.label || 'APEX  /  GT COCKPIT', 15, 16);
  x.fillStyle = '#607780';
  x.fillText('RPM', 233, 16);
  for (let i = 0; i < 10; i++) {
    const active = i < rpmBand;
    const color = i < 6 ? (display.accent || '#77cad2') : i < 8 ? '#c4e95e' : '#ff7968';
    x.fillStyle = active ? color : 'rgba(115,143,151,0.18)';
    x.fillRect(258 + i * 11, 11, 7, 9);
  }

  x.fillStyle = '#f0f4f2';
  x.font = '600 54px "Segoe UI", Arial, sans-serif';
  x.fillText(String(speed).padStart(3, '0'), 14, 69);
  x.fillStyle = '#99adb3';
  x.font = '700 11px Arial, sans-serif';
  x.fillText('KM/H', 150, 76);
  x.fillStyle = 'rgba(139,168,176,0.3)';
  x.fillRect(205, 30, 1, 54);
  x.fillStyle = '#9bb0b6';
  x.font = '700 8px Arial, sans-serif';
  x.fillText('GEAR', 229, 37);
  x.fillStyle = shift ? '#c4e95e' : '#f0f4f2';
  x.font = '700 43px "Segoe UI", Arial, sans-serif';
  x.fillText(gear, 228, 76);

  display.lastUpdate = now;
  display.lastSpeed = speed;
  display.lastGear = gear;
  display.lastRpmBand = rpmBand;
  display.lastShift = shift;
  display.texture.needsUpdate = true;
}

/* ------------------------------------------------------------------ assembly */

function nearest(stations, z) {
  let best = stations[0];
  for (const s of stations) if (Math.abs(s.z - z) < Math.abs(best.z - z)) best = s;
  return best;
}

/**
 * Wheel arches without a boolean operator. The two side walls of the loft are lifted onto the
 * arch circle while the floor between them is left alone, so the cut fades out toward the
 * centreline instead of punching a tunnel you can see through.
 *
 * The same walls are then pushed outward into a blister over each wheel. A tyre that pokes out
 * past the body reads as a go-kart; a fender that swells to meet it reads as a car.
 */
function cutArchWalls(geo, arches, halfW, { bulge = 1, lo = 0, hi = 1 } = {}) {
  const pos = geo.attributes.position;
  const span = Math.max(1e-3, hi - lo);
  for (let i = 0; i < pos.count; i++) {
    const x = pos.getX(i);
    const t = (Math.abs(x) / halfW - 0.5) / 0.36;
    if (t <= 0) continue;
    const w = t >= 1 ? 1 : t * t * (3 - 2 * t);
    const y = pos.getY(i);
    const z = pos.getZ(i);
    let top = y;
    let near = 0;
    for (const a of arches) {
      const dz = z - a.z;
      const s = a.r * a.r - dz * dz;
      if (s > 0) top = Math.max(top, a.y + Math.sqrt(s));
      const q = 1 - Math.min(1, Math.abs(dz) / (a.r * 1.55));
      near = Math.max(near, q * q * (3 - 2 * q));
    }
    if (near > 0 && bulge > 1) {
      const hf = Math.min(1, Math.max(0, (y - lo) / span));
      pos.setX(i, x * (1 + (bulge - 1) * w * near * hf));
    }
    if (top > y) pos.setY(i, y + (top - y) * w);
  }
  pos.needsUpdate = true;
  geo.computeVertexNormals();
}

export function buildBody(spec, mats, options = {}) {
  const detail = options.detail === 'reduced' ? 'reduced' : 'full';
  const detailScale = detail === 'reduced' ? 0.74 : 1;
  // The top preset spends geometry on the silhouette where it survives close garage and chase
  // views: long body curves and glass edges get a denser loft without changing any car's design.
  const bodySegments = Math.round((cinematicDetail ? 142 : quality === 'high' ? 104 : quality === 'medium' ? 68 : 38) * detailScale);
  const bodyRows = Math.round((cinematicDetail ? 140 : quality === 'high' ? 108 : quality === 'medium' ? 76 : 46) * detailScale);
  const glassSegments = Math.round((cinematicDetail ? 84 : quality === 'high' ? 64 : quality === 'medium' ? 48 : 28) * detailScale);
  const b = spec.body;
  const form = formFor(spec);
  const L = b.L;
  const halfW = b.W / 2;
  const belt = b.wheelR * 0.8 + b.H;
  const root = new THREE.Group();

  /* The root's y=0 is the plane the tyres touch, not the bottom of the body. That is what lets the
     car be dropped onto the road: each wheel hangs off the root at its own suspension height while
     the body pitches and rolls inside `shell`, exactly as it does on real springs. */
  const shell = new THREE.Group();
  shell.name = 'shell';
  root.add(shell);
  const exteriorMirrors = [];

  /* the wheels come first because the body surface has to be carved around them */
  const wr = b.wheelR;
  // a 255 section on the front and a 295 on the rear, scaled to how wide the car actually is
  const wScale = b.W / 1.9;
  // Align the rendered axles and their arches with the car's actual wheelbase.
  const halfWheelbase = Math.min(spec.phys.wb / 2, L / 2 - wr * 0.55);
  const axles = [
    { z: halfWheelbase, w: 0.25 * wScale, front: true },
    { z: -halfWheelbase, w: 0.29 * wScale, front: false },
  ];
  const wheelOut = halfW * (1.006 + form.wheels.flare * 0.8);
  const archR = wr * (1.1 + form.wheels.flare * 1.15);

  const stations = toStations(form.tub, L, halfW, belt, bodyRows);
  const midStation = nearest(stations, 0);
  const sillY = midStation.yc - midStation.hh;
  const shellY = form.clearance - sillY;
  shell.position.y = shellY;
  // the arch is cut where the wheel centre actually sits, which is a fixed height above the road
  const archY = wr - shellY;
  const arches = axles.map((a) => ({ z: a.z, y: archY, r: archR }));
  const bodyHalf = Math.max(...stations.map((s) => s.hw));
  const bulge = Math.min(1.3, Math.max(1, (wheelOut + 0.018) / bodyHalf));

  const tubGeo = loftGeometry(stations, {
    seg: bodySegments,
    // Open the top of the body within the greenhouse. A closed loft passes through the cabin,
    // putting painted bodywork between the driver and the dashboard.
    cockpitOpening: { front: form.cab.z0 * L - 0.03, rear: form.cab.z1 * L + 0.03, sideStart: 0.135 },
  });
  cutArchWalls(tubGeo, arches, halfW, { bulge, lo: sillY, hi: archY });
  const tub = new THREE.Mesh(tubGeo, mats.paint);
  tub.castShadow = true;
  tub.receiveShadow = true;
  shell.add(tub);

  // Door shut-lines and flush handles give the broad painted flanks a real panel scale. The strips
  // sit a few millimetres above the loft, so they remain crisp without z-fighting at every preset.
  const panelGap = new THREE.MeshBasicMaterial({
    color: 0x111519, transparent: true, opacity: quality === 'high' ? 0.36 : 0.28,
    depthWrite: false, side: THREE.DoubleSide, toneMapped: false, forceSinglePass: true,
  });
  for (const side of [1, -1]) {
    for (const z of [L * 0.2, -L * 0.22]) {
      const seam = new THREE.Mesh(doorGapGeometry(stations, z, side), panelGap);
      seam.name = `body-panel-gap-${side}-${z > 0 ? 'front' : 'rear'}`;
      seam.renderOrder = 1;
      shell.add(seam);
    }
    const handleZ = -L * 0.045;
    const handleStation = nearest(stations, handleZ);
    const waist = sectionPoint(handleStation, side > 0 ? 0 : 0.5);
    const x = waist[0] + side * 0.009;
    const y = waist[1] + 0.065;
    shell.add(box(0.025, 0.034, 0.17, mats.trim, x, y, handleZ));
    shell.add(box(0.01, 0.009, 0.105, mats.chrome, x + side * 0.014, y + 0.002, handleZ));
  }
  const badgeY = belt * 0.48 - shellY;
  const badgeX = flankHalfWidthAt(tubGeo, badgeY) + 0.012;
  const badgeMat = new THREE.MeshStandardMaterial({
    map: teamBadgeTexture(spec.accent), color: 0xffffff, roughness: 0.62, metalness: 0.02,
    transparent: true, depthWrite: false, side: THREE.DoubleSide, forceSinglePass: true,
  });
  for (const side of [1, -1]) {
    const badge = new THREE.Mesh(new THREE.PlaneGeometry(0.48, 0.12), badgeMat);
    badge.position.set(side * badgeX, badgeY, -L * 0.16);
    badge.rotation.y = side * Math.PI / 2;
    badge.renderOrder = 4;
    badge.name = 'apex-team-mark';
    shell.add(badge);
  }

  /* greenhouse: a glass canopy with a painted panel laid over the crown */
  const c = form.cab;
  // A real cabin is a trapezoid seen from the side — raked screen, flat roof, raked backlight —
  // so height and width are separate curves. Scaling both by one bump gives a bathtub.
  const rf = c.rake[0];
  const rb = c.rake[1];
  /* The canopy's foot stands above the body's spine, and it has to. The body is lofted as a closed
     arch whose crown runs the whole length of the car at the beltline, so a canopy that starts below
     that crown is buried in its own bodywork -- and the dashboard, which has to sit under the glass,
     is then squeezed under the crown as well. The driver looks forward and sees painted bonnet where
     his instruments should be, because every surface in front of him is the outside of the shell. */
  const foot = c.foot ?? 1.2;
  const cabStations = [];
  const cabRows = Math.round((cinematicDetail ? 72 : quality === 'high' ? 56 : quality === 'medium' ? 42 : 24) * detailScale);
  for (let i = 0; i <= cabRows; i++) {
    const t = i / cabRows;
    const s = Math.min(Math.min(1, t / rf), Math.min(1, (1 - t) / rb)) ** 0.55;
    const yTop = (foot + (c.yTop - foot) * s) * belt;
    cabStations.push({
      /* The screen is nearly as wide at its foot as it is at the roof, because that is where a real
         windscreen is widest -- and because the A-pillars are lofted off this arch, a canopy that
         pinches at the cowl buries the driver's own pillar under his dashboard. Tapering the foot hard
         makes the glass a slot and the cockpit an open tub however much roof there is above.
         The roof itself has to stand outboard of the driver's head: he sits a seat's width off the
         centreline, so a crown narrower than his shoulder offset puts the near pillar -- the frame of
         his own windscreen -- squarely in the middle of the road he is aiming at. */
      z: (c.z0 - t * (c.z0 - c.z1)) * L,
      hw: c.hw * (0.92 + 0.08 * s) * halfW,
      hwTop: c.hwTop * (0.88 + 0.12 * s) * halfW,
      yc: yTop / 2,
      hh: yTop / 2,
      n: 2 + (Math.max(2.6, c.n) - 2) * 0.84,
    });
  }
  const greenhouse = new THREE.Group();
  greenhouse.name = 'greenhouse';
  const canopy = new THREE.Mesh(loftGeometry(cabStations, { seg: glassSegments, half: true, caps: false }), mats.glass);
  canopy.renderOrder = 2;
  greenhouse.add(canopy);
  greenhouse.userData.exteriorCanopy = canopy;

  /* Roof panel: a cap that starts at the header and runs back. Two wrong shapes bracket it. Cutting
     it at a constant gutter height lets its leading edge creep down the windscreen to the door line,
     which is level with the driver's eye and buries the road; tapering it along the rake paints a
     beak. A real roof has neither: it stops at the header rail, a transverse line where the crown
     arrives, and the glass in front of that is the windscreen. So the panel takes the full depth of
     the greenhouse from the header back, and nothing in front of it. */
  const peak = belt * c.yTop;
  const span = belt * (0.11 + c.roof * 0.08);
  const roofed = (crown) => crown >= peak * 0.995;
  let zHeader = cabStations[cabStations.length - 1].z;
  for (const st of cabStations) {
    if (roofed(st.yc + st.hh)) { zHeader = st.z; break; }
  }
  // tested on the row's own crown rather than on its z, so the header line lands between the coarse
  // cabin stations instead of snapping to one
  const roofDrop = (z, crown) => (roofed(crown) ? span : 0);
  const roofGeo = crownBandGeometry(cabStations, { seg: glassSegments, outward: 0.014, hang: roofDrop });
  let roofPanel = null;
  if (roofGeo) {
    roofPanel = new THREE.Mesh(roofGeo, ['nord', 'volt'].includes(spec.id) ? mats.trim : mats.paint);
    roofPanel.name = 'body-roof-panel';
    roofPanel.castShadow = true;
    greenhouse.add(roofPanel);
  }
  greenhouse.userData.roofPanel = roofPanel;
  /* From the outside the canopy is glass and reads as glass. From the seat it was nothing: the shell
     is one-sided, so the driver looked straight through his own windscreen at the sky, and a cockpit
     with no glass in it is a convertible however much roof there is above. A second skin a centimetre
     inside, drawn only from behind, lays a faint sheen over everything the driver looks through --
     the cue the eye reads as glass -- without throwing a second sunset into the cabin, which is
     exactly what the same surface drawn from both sides did. */
  const shrink = (st) => ({ ...st, hw: st.hw * 0.97, hwTop: st.hwTop * 0.97, hh: st.hh * 0.97 });
  /* One uniform tint over the whole view reads as fog, and no tint at all reads as an open car: what
     the eye actually keys on is the difference between panes. A windscreen is laminated clear while
     the door glass is tinted, so the same trees are two different colours left and centre of the
     pillar, and that contrast is what says closed windows. Hence two skins, split at the header. */
  const hSt = shrink(nearest(cabStations, zHeader));
  const k = cabStations.filter((st) => st.z > zHeader).length;
  const pane = (rows, mat) => {
    const m = new THREE.Mesh(loftGeometry(rows, { seg: glassSegments, half: true, caps: false }), mat);
    m.renderOrder = 3;
    greenhouse.add(m);
    return m;
  };
  greenhouse.userData.frontGlass = pane(
    cabStations.slice(0, k).concat([hSt]).map(shrink),
    new THREE.MeshStandardMaterial({
      color: 0x6d8496, roughness: 0.08, metalness: 0, transparent: true, opacity: 0.18,
      envMapIntensity: 1, side: THREE.BackSide, depthWrite: false,
    })
  );
  greenhouse.userData.sideGlass = pane(
    [hSt].concat(cabStations.slice(k)).map(shrink),
    new THREE.MeshStandardMaterial({
      color: 0x2e3a44, roughness: 0.08, metalness: 0, transparent: true, opacity: 0.28,
      envMapIntensity: 1.2, side: THREE.BackSide, depthWrite: false,
    })
  );
  shell.add(greenhouse);

  const cabin = buildInterior(spec, mats, { belt, L, halfW, c, cabStations, stations, arches, sillY, zHeader, roofDrop }, detail);
  shell.add(cabin);

  // Exterior window frames make the body styles readable in the garage. They are grouped with
  // the existing pillars so cockpit mode can hide the near-field bars without blocking the road.
  if (cabin.userData.pillars) {
    const frames = new THREE.Group();
    frames.name = 'exterior-window-frames';
    const frameMat = mats.trim;
    const addFrame = (a, b, width) => {
      const start = new THREE.Vector3(...a), end = new THREE.Vector3(...b);
      const direction = end.clone().sub(start);
      const bar = box(width, direction.length(), width, frameMat,
        (a[0] + b[0]) / 2, (a[1] + b[1]) / 2, (a[2] + b[2]) / 2);
      bar.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), direction.normalize());
      frames.add(bar);
    };
    const topFor = (st, side) => {
      const p = sectionPoint(st, side > 0 ? 0.13 : 0.37);
      return [p[0], p[1] + 0.012, st.z];
    };
    const baseFor = (st, side) => {
      const deck = nearest(stations, st.z);
      return [side * st.hw * 0.98, deck.yc + deck.hh + 0.015, st.z];
    };
    const front = cabStations[0];
    const header = nearest(cabStations, zHeader);
    const back = cabStations[cabStations.length - 1];
    const roofBack = nearest(cabStations, (c.z0 - (c.z0 - c.z1) * (1 - c.rake[1])) * L);
    const hasCenterPillar = ['aurora', 'nord', 'kerbside', 'volt', 'cinder', 'veloce'].includes(spec.id);
    for (const side of [-1, 1]) {
      addFrame(baseFor(front, side), topFor(header, side), 0.075);
      addFrame(topFor(roofBack, side), baseFor(back, side), 0.085);
      addFrame(topFor(header, side), topFor(roofBack, side), 0.045);
      if (hasCenterPillar) {
        const mid = nearest(cabStations, (header.z + roofBack.z) / 2);
        addFrame(baseFor(mid, side), topFor(mid, side), 0.060);
      }
    }
    cabin.userData.pillars.add(frames);
  }

  /* the arch lip traces the cut, and a liner closes the well behind it */
  const archMat = form.wheels.archMat === 'matte' ? mats.matte : mats.paintPlain;
  const wellMat = mats.matte.clone();
  wellMat.side = THREE.DoubleSide;
  const wheels = [];
  for (const ax of axles) {
    for (const side of [1, -1]) {
      // a hub group per corner: the suspension puts it at the road, the steering yaws it, and the
      // wheel inside it spins. Keeping them apart is what stops a steered wheel from leaning.
      const hub = new THREE.Group();
      hub.rotation.order = 'YXZ';
      hub.position.set(side * (wheelOut - ax.w / 2), wr, ax.z);
      const caliper = ({ veloce: 0xbb202f, nord: 0xc6ff63, kerbside: 0x22c55e, 'apex-gt': 0xe02828 })[spec.id] ?? spec.accent;
      const w = wheelAssembly({ r: wr, width: ax.w, style: form.wheels.style, spokes: form.wheels.spokes, caliper, dir: side, detail });
      hub.add(w);
      hub.userData.front = ax.front;
      hub.userData.spin = w.userData.spin;
      hub.userData.discMat = w.userData.discMat;
      hub.userData.hx = hub.position.x;
      hub.userData.hz = ax.z;
      root.add(hub);
      wheels.push(hub);

      const liner = new THREE.Mesh(
        new THREE.CylinderGeometry(archR * 0.97, archR * 0.97, ax.w + 0.06, 18, 1, true, -0.22, Math.PI + 0.44),
        wellMat
      );
      liner.rotation.z = Math.PI / 2;
      liner.position.set(side * (wheelOut - ax.w / 2), archY, ax.z);
      shell.add(liner);

      const lip = new THREE.Mesh(new THREE.TorusGeometry(archR, 0.013 + form.wheels.flare * 0.16, 6, 26, Math.PI * 0.8), archMat);
      lip.rotation.y = Math.PI / 2;
      lip.rotation.z = Math.PI * 0.1;
      lip.position.set(side * (wheelOut + 0.012), archY, ax.z);
      lip.castShadow = true;
      shell.add(lip);
    }
  }

  /* front end */
  const n = form.nose;
  const nz = nearest(stations, L * 0.44);
  const noseZ = L * 0.5;
  const noseH = nz.yc + nz.hh;
  /* A lamp is a lens sunk into a housing. A bare emissive box was the biggest toy tell on these
     cars: it sat on top of the paint like a sticker, because a real headlight is an opening with a
     dark surround, and it only reads bright where the reflector points. */
  const lampCase = new THREE.MeshStandardMaterial({ color: 0x12161b, roughness: 0.32, metalness: 0.45 });
  const noseW = nz.hw;
  const sillFront = nz.yc - nz.hh;
  if (n.grille !== 'none' && !['aurora', 'veloce', 'nord', 'tempest', 'cinder', 'volt', 'stratos', 'apex-gt'].includes(spec.id)) {
    const gh = (noseH - sillFront) * 0.4;
    shell.add(box(noseW * 1.06, gh, 0.1, mats.matte, 0, sillFront + gh * 0.62, noseZ - 0.03));
    const mesh = new THREE.Mesh(
      new THREE.PlaneGeometry(noseW * 0.98, gh * 0.86),
      mats.grille,
    );
    mesh.name = 'front-honeycomb-grille';
    mesh.position.set(0, sillFront + gh * 0.62, noseZ + 0.0215);
    shell.add(mesh);
    if (n.grille === 'slat') {
      for (let i = 0; i < 3; i++) {
        shell.add(box(noseW * 0.98, 0.014, 0.04, mats.chrome, 0, sillFront + gh * (0.36 + i * 0.2), noseZ + 0.02));
      }
    }
  }
  if (n.splitter) {
    // A splitter is the bottom of the front bumper, not a shelf in front of it. Wider than the nose
    // and hanging past the tip, it reads as a ski jump that arrived before the car.
    shell.add(box(noseW * 1.16, 0.045, 0.1 + n.splitter * 0.16, mats.carbon, 0, sillFront + 0.018, noseZ - 0.035));
  }
  if (spec.id === 'aurora') {
    // The hatch has two distinct black openings: a shallow headlamp bar and a wide lower
    // trapezoid. Keep them on the front plane, above the painted bumper and splitter.
    const panel = (points, material, z) => {
      const shape = new THREE.Shape();
      shape.moveTo(points[0][0], points[0][1]);
      for (const p of points.slice(1)) shape.lineTo(p[0], p[1]);
      shape.closePath();
      const mesh = new THREE.Mesh(new THREE.ShapeGeometry(shape), material);
      mesh.position.z = z;
      shell.add(mesh);
      return mesh;
    };
    const upperY = nz.yc + nz.hh * 0.36;
    const lowerY = sillFront + (noseH - sillFront) * 0.22;
    panel([[-noseW * .82, upperY + .075], [noseW * .82, upperY + .075],
      [noseW * .70, upperY - .075], [-noseW * .70, upperY - .075]], lampCase, noseZ + .014);
    panel([[-noseW * .72, lowerY + .07], [noseW * .72, lowerY + .07],
      [noseW * .62, lowerY - .045], [-noseW * .62, lowerY - .045]], mats.matte, noseZ + .016);
    const badgeOuter = panel([[0, upperY + .055], [-.047, upperY - .035], [.047, upperY - .035]], mats.chrome, noseZ + .023);
    badgeOuter.name = 'aurora-triangle-badge';
    panel([[0, upperY + .025], [-.021, upperY - .020], [.021, upperY - .020]], lampCase, noseZ + .025);
  }
  if (spec.id === 'veloce' || spec.id === 'nord' || spec.id === 'stratos' || spec.id === 'apex-gt') {
    // The GT's lower intake is a broad trapezoid set into a dark front bumper.
    const grille = new THREE.Shape();
    const bottom = sillFront + 0.05;
    const top = sillFront + (noseH - sillFront) * 0.45;
    grille.moveTo(-noseW * 0.72, bottom);
    grille.lineTo(noseW * 0.72, bottom);
    grille.lineTo(noseW * 0.58, top);
    grille.lineTo(-noseW * 0.58, top);
    grille.closePath();
    const opening = new THREE.Mesh(new THREE.ShapeGeometry(grille), mats.matte);
    opening.name = `${spec.id}-front-intake`;
    opening.position.z = noseZ + 0.018;
    shell.add(opening);
    const grilleMesh = new THREE.Mesh(new THREE.PlaneGeometry(noseW * 0.96, (top - bottom) * 0.62), mats.grille);
    grilleMesh.position.set(0, (top + bottom) / 2, noseZ + 0.021);
    shell.add(grilleMesh);
  }
  if (spec.id === 'tempest') {
    // The X uses two angular openings separated by a central nose blade.
    const tip = nearest(stations, noseZ);
    const bottom = tip.yc - tip.hh + 0.035;
    const top = tip.yc + tip.hh * 0.12;
    for (const side of [-1, 1]) {
      const shape = new THREE.Shape();
      shape.moveTo(side * tip.hw * 0.12, bottom);
      shape.lineTo(side * tip.hw * 0.83, bottom);
      shape.lineTo(side * tip.hw * 0.70, top);
      shape.lineTo(side * tip.hw * 0.20, top - 0.015);
      shape.closePath();
      const intake = new THREE.Mesh(new THREE.ShapeGeometry(shape), mats.matte);
      intake.name = `tempest-front-intake-${side}`;
      intake.position.z = noseZ + 0.008;
      shell.add(intake);
    }
    const blade = box(0.055, top - bottom + 0.04, 0.08, mats.carbon, 0, (top + bottom) / 2, noseZ + 0.015);
    blade.name = 'tempest-front-centre-blade';
    shell.add(blade);
  }
  if (spec.id === 'cinder') {
    const fasciaY = nz.yc + nz.hh * 0.36;
    shell.add(box(noseW * 1.56, 0.17, 0.045, lampCase, 0, fasciaY, noseZ + 0.007));
    const centralGrille = new THREE.Mesh(new THREE.PlaneGeometry(noseW * 0.65, 0.115), mats.grille);
    centralGrille.name = 'cinder-upper-grille';
    centralGrille.position.set(0, fasciaY, noseZ + 0.034);
    shell.add(centralGrille);
    const lowerY = sillFront + 0.10;
    shell.add(box(noseW * 1.25, 0.14, 0.045, mats.matte, 0, lowerY, noseZ + 0.015));
    const lowerGrille = new THREE.Mesh(new THREE.PlaneGeometry(noseW * 1.10, 0.10), mats.grille);
    lowerGrille.name = 'cinder-lower-grille';
    lowerGrille.position.set(0, lowerY, noseZ + 0.043);
    shell.add(lowerGrille);
  }
  if (spec.id === 'nord') {
    const accentMat = new THREE.MeshStandardMaterial({ color: 0xc6ff63, emissive: 0x4a6c12, emissiveIntensity: 0.35, roughness: 0.48 });
    const hoodZ = L * 0.24;
    const hood = nearest(stations, hoodZ);
    for (const side of [-1, 1]) {
      const vent = box(0.16, 0.018, 0.32, mats.trim, side * halfW * 0.43, hood.yc + hood.hh + 0.012, hoodZ);
      vent.rotation.y = side * 0.12;
      shell.add(vent);
      const insert = box(0.025, 0.16, 0.018, accentMat, side * noseW * 0.88,
        sillFront + 0.13, noseZ + 0.025);
      insert.rotation.z = side * 0.28;
      shell.add(insert);
    }
  }
  if (spec.id === 'volt') {
    const electricLight = new THREE.MeshStandardMaterial({ color: 0x94ffe8, emissive: 0x38e8cb, emissiveIntensity: 0.55, roughness: 0.3 });
    const tip = nearest(stations, noseZ);
    const low = tip.yc - tip.hh + 0.02;
    const high = tip.yc + tip.hh * 0.12;
    const opening = new THREE.Shape();
    opening.moveTo(-tip.hw * 0.76, low); opening.lineTo(tip.hw * 0.76, low);
    opening.lineTo(tip.hw * 0.62, high); opening.lineTo(-tip.hw * 0.62, high); opening.closePath();
    const intake = new THREE.Mesh(new THREE.ShapeGeometry(opening), mats.matte);
    intake.name = 'volt-lower-intake';
    intake.position.z = noseZ + 0.018;
    shell.add(intake);
    for (const side of [-1, 1]) {
      const strip = box(0.024, 0.17, 0.018, electricLight, side * noseW * 0.83,
        sillFront + 0.13, noseZ + 0.025);
      strip.rotation.z = -side * 0.48;
      shell.add(strip);
    }
    const bolt = new THREE.Shape();
    bolt.moveTo(0.02, 0.055); bolt.lineTo(-0.035, 0); bolt.lineTo(-0.005, 0);
    bolt.lineTo(-0.025, -0.055); bolt.lineTo(0.04, 0.015); bolt.lineTo(0.008, 0.015); bolt.closePath();
    const badge = new THREE.Mesh(new THREE.ShapeGeometry(bolt), electricLight);
    const hoodZ = L * 0.28;
    const hood = nearest(stations, hoodZ);
    badge.rotation.x = -Math.PI / 2;
    badge.position.set(0, hood.yc + hood.hh + 0.012, hoodZ);
    badge.name = 'volt-lightning-badge';
    shell.add(badge);
  }
  const lampY = nz.yc + nz.hh * 0.36;
  for (const side of [1, -1]) {
    const lamp = new THREE.Group();
    if (n.lights === 'round') {
      const barrel = new THREE.Mesh(new THREE.CylinderGeometry(0.088, 0.088, 0.07, 18), lampCase);
      barrel.rotation.x = Math.PI / 2;
      lamp.add(barrel);
      const reflector = new THREE.Mesh(new THREE.CylinderGeometry(0.058, 0.058, 0.012, 24), mats.headlightReflector);
      reflector.rotation.x = Math.PI / 2;
      reflector.position.z = 0.018;
      lamp.add(reflector);
      const projector = new THREE.Mesh(new THREE.CylinderGeometry(0.026, 0.026, 0.016, 20), mats.headlightEmitter);
      projector.rotation.x = Math.PI / 2;
      projector.position.z = 0.027;
      lamp.add(projector);
      const lens = new THREE.Mesh(new THREE.CylinderGeometry(0.068, 0.068, 0.012, 28), mats.bulb);
      lens.rotation.x = Math.PI / 2;
      lens.position.z = 0.038;
      lamp.add(lens);
    } else {
      const h = n.lights === 'slash' ? 0.055 : n.lights === 'bar' ? 0.04 : 0.085;
      const w = noseW * (spec.id === 'aurora' ? 0.48 : n.lights === 'bar' ? 0.58 : 0.36);
      lamp.add(box(w + 0.034, h + 0.034, 0.06, lampCase, 0, 0, -0.008));
      lamp.add(roundedPanel(w * 0.91, h * 0.78, 0.012, mats.headlightReflector, 0, 0, 0.022));
      const bladeH = Math.max(0.009, Math.min(0.018, h * 0.25));
      lamp.add(roundedPanel(w * 0.74, bladeH, 0.01, mats.headlightEmitter, 0, -h * 0.12, 0.032));
      // A small projector gives the larger rectangular units a second optical depth cue; slim
      // wedge/slash signatures keep their uninterrupted LED blade instead.
      if (n.lights === 'rect' || n.lights === 'wedge' || n.lights === 'bar') {
        const projectorR = Math.min(0.024, h * 0.24);
        const projector = new THREE.Mesh(
          new THREE.CylinderGeometry(projectorR, projectorR, 0.012, cinematicDetail ? 24 : 16),
          mats.headlightEmitter
        );
        projector.rotation.x = Math.PI / 2;
        projector.position.set(w * 0.25, h * 0.18, 0.035);
        lamp.add(projector);
      }
      lamp.add(roundedPanel(w * 0.98, h * 0.93, 0.01, mats.bulb, 0, 0, 0.042));
      // a wedge trails the fender's sweep; a slash leans into it and reads as a canard
      if (n.lights === 'wedge') lamp.rotation.z = side * 0.17;
      if (n.lights === 'slash') lamp.rotation.z = -side * 0.2;
    }
    const lowNose = ['veloce', 'tempest', 'pinnacle', 'stratos', 'apex-gt'].includes(spec.id);
    lamp.position.set(side * noseW * (lowNose ? 0.49 : spec.id === 'aurora' ? 0.54 : 0.56),
      lampY, noseZ + (lowNose ? -0.012 : 0.012));
    shell.add(lamp);
    shell.add(box(noseW * 0.05, 0.04, 0.05, mats.amber, side * noseW * 0.88, lampY - 0.05, noseZ - 0.05));

    /* A mirror is an arm off the shoulder of the body with a pad of glass on the end, and the pad has
       to face back at the driver. Hard-coded +x offsets pointed the passenger's mirror into his own
       bodywork and parked both heads out over the bonnet, which from the cockpit reads as two black
       boxes lying on the racing line. The arm is measured off the body's own half-width at the station
       it stands on, not off the widest point of the car: a fender sweeps in as it rises, and a mirror
       pinned to the widest half-width floats a hand's span outside the paint at hood height. */
    const mz = L * (c.z0 - 0.05);
    const mAt = nearest(stations, mz);
    const mir = new THREE.Group();
    mir.name = 'exterior-side-mirror';
    mir.add(box(0.1, 0.045, 0.06, mats.trim, side * 0.05, 0.012, 0));
    mir.add(box(0.045, 0.09, 0.17, mats.trim, side * 0.135, 0, 0));
    mir.add(box(0.014, 0.066, 0.14, mats.chrome, side * 0.108, 0.002, 0));
    mir.position.set(side * mAt.hw, Math.min(belt * 0.99, mAt.yc + mAt.hh - 0.08), mz);
    mergeDirectMeshes(mir);
    exteriorMirrors.push(mir);
    shell.add(mir);
  }
  if (n.lightPod) {
    const pod = new THREE.Group();
    const podLens = new THREE.MeshPhysicalMaterial({
      color: 0xcbd8df, roughness: 0.18, metalness: 0.16,
      clearcoat: 1, clearcoatRoughness: 0.06, envMapIntensity: 1.1,
    });
    const podRim = new THREE.MeshStandardMaterial({ color: 0x8d969c, roughness: 0.24, metalness: 0.86 });
    for (let i = 0; i < 4; i++) {
      const x = (i - 1.5) * 0.17;
      const housing = new THREE.Mesh(new THREE.CylinderGeometry(0.071, 0.071, 0.082, 24), lampCase);
      housing.rotation.x = Math.PI / 2;
      housing.position.set(x, 0, 0.006);
      housing.castShadow = true;
      pod.add(housing);
      const lens = new THREE.Mesh(new THREE.CylinderGeometry(0.054, 0.054, 0.014, 24), podLens);
      lens.rotation.x = Math.PI / 2;
      lens.position.set(x, 0, 0.054);
      pod.add(lens);
      const rim = new THREE.Mesh(new THREE.TorusGeometry(0.058, 0.008, 8, 24), podRim);
      rim.position.set(x, 0, 0.052);
      pod.add(rim);
    }
    pod.add(box(0.82, 0.06, 0.12, mats.trim, 0, -0.08, -0.004));
    /* On the roof, not on the windscreen. The cabin's crown is a curve, so a pod measured from the
     * car's nose lands where the glass is still raking up and floats half a metre over the roof it is
     * bolted to. The header is where the crown arrives, and a hand's span behind it is the flat. */
    pod.position.set(0, belt * c.yTop + 0.075, zHeader - 0.1);
    shell.add(pod);
    // Three auxiliary lamps on the rally bumper complement the four roof lamps.
    for (let i = -1; i <= 1; i++) {
      const lamp = new THREE.Group();
      const housing = new THREE.Mesh(new THREE.CylinderGeometry(0.105, 0.105, 0.11, 20), lampCase);
      housing.rotation.x = Math.PI / 2;
      const lens = new THREE.Mesh(new THREE.CylinderGeometry(0.082, 0.082, 0.015, 20), mats.headlightEmitter);
      lens.rotation.x = Math.PI / 2;
      lens.position.z = 0.063;
      const rim = new THREE.Mesh(new THREE.TorusGeometry(0.089, 0.008, 8, 20), podRim);
      rim.position.z = 0.071;
      lamp.add(housing, lens, rim);
      lamp.position.set(i * 0.22, lampY - 0.09, noseZ + 0.07);
      shell.add(lamp);
    }
  }

  /* rear end */
  const t = form.tail;
  const tz = nearest(stations, -L * 0.44);
  const tailZ = -L * 0.5;
  const tailH = tz.yc + tz.hh;
  const tailW = tz.hw;
  const sillRear = tz.yc - tz.hh;
  if (spec.id === 'veloce') {
    const y = tailH * 0.87;
    shell.add(box(tailW * 1.72, 0.12, 0.06, lampCase, 0, y, tailZ - 0.018));
    for (const side of [-1, 1]) {
      shell.add(box(tailW * 0.55, 0.048, 0.018, mats.redlight,
        side * tailW * 0.53, y, tailZ - 0.056));
      shell.add(box(tailW * 0.50, 0.010, 0.008, mats.tailEmitter,
        side * tailW * 0.53, y, tailZ - 0.069));
    }
    shell.add(box(0.36, 0.16, 0.07, mats.trim, 0, sillRear + 0.12, tailZ - 0.045));
    shell.add(box(0.26, 0.08, 0.012, mats.matte, 0, sillRear + 0.12, tailZ - 0.085));
  } else if (spec.id === 'apex-gt') {
    // Full-width red tail light over the dark diffuser, with a central twin exhaust.
    const y = tailH * 0.88;
    const fasciaH = Math.max(0.20, y - sillRear + 0.06);
    shell.add(box(tailW * 1.75, fasciaH, 0.09, mats.matte, 0, y - fasciaH / 2 + 0.025, tailZ - 0.025));
    shell.add(box(tailW * 1.55, 0.075, 0.02, mats.redlight, 0, y, tailZ - 0.08));
    shell.add(box(tailW * 1.48, 0.018, 0.01, mats.tailEmitter, 0, y, tailZ - 0.095));
  } else if (t.bar) {
    const width = tailW * 1.52;
    const y = tailH * 0.88;
    // The full-width lamp is a shallow smoked housing, ruby lens and two recessed LED rows.
    // Layering a few batched strips keeps the distinct Veloce/Tempest/Pinnacle rear signatures
    // readable at race distance without adding a material draw call for every diode.
    shell.add(box(width, 0.102, 0.065, lampCase, 0, y, tailZ + 0.018));
    shell.add(box(width * 0.94, 0.074, 0.022, mats.redlight, 0, y, tailZ - 0.026));
    for (const row of [-1, 1]) {
      shell.add(box(width * 0.82, 0.009, 0.008, mats.tailEmitter, 0, y + row * 0.018, tailZ - 0.042));
    }
    // A small central reverse-light segment breaks up the red band and makes the rear panel legible.
    shell.add(box(width * 0.11, 0.018, 0.01, mats.reverseLens, 0, y, tailZ - 0.044));
  } else if (spec.id === 'cinder') {
    const y = tailH * 0.84;
    shell.add(box(tailW * 1.72, 0.16, 0.06, lampCase, 0, y, tailZ - 0.015));
    for (const side of [-1, 1]) for (const row of [-1, 0, 1]) {
      shell.add(box(tailW * 0.47, 0.018, 0.014, mats.tailEmitter,
        side * tailW * 0.53, y + row * 0.038, tailZ - 0.052));
    }
    shell.add(box(tailW * 1.72, 0.15, 0.12, mats.matte, 0, sillRear + 0.11, tailZ - 0.015));
  } else if (spec.id === 'kerbside') {
    const y = tailH * 0.86;
    shell.add(box(tailW * 1.62, 0.14, 0.07, lampCase, 0, y, tailZ - 0.018));
    for (const side of [-1, 1]) {
      const x = side * tailW * 0.56;
      for (const row of [-1, 1]) {
        shell.add(box(tailW * 0.42, 0.028, 0.018, mats.tailEmitter,
          x, y + row * 0.030, tailZ - 0.061));
      }
    }
    shell.add(box(tailW * 1.75, 0.20, 0.17, mats.matte, 0, sillRear + 0.15, tailZ - 0.02));
    shell.add(box(tailW * 0.70, 0.10, 0.04, mats.chrome, 0, sillRear + 0.095, tailZ - 0.115));
  } else if (spec.id === 'aurora') {
    // The S1's tail lamps sit in a single dark fascia and turn down at the outer corners.
    const y = tailH * 0.84;
    shell.add(box(tailW * 1.68, 0.16, 0.06, lampCase, 0, y, tailZ - 0.014));
    for (const side of [-1, 1]) {
      const x = side * tailW * 0.55;
      shell.add(box(tailW * 0.46, 0.043, 0.016, mats.tailEmitter, x, y + 0.025, tailZ - 0.051));
      shell.add(box(0.043, 0.12, 0.016, mats.tailEmitter, side * tailW * 0.76, y - 0.015, tailZ - 0.051));
    }
    const triangle = new THREE.Shape();
    triangle.moveTo(-0.075, 0.04); triangle.lineTo(0.075, 0.04); triangle.lineTo(0, -0.055); triangle.closePath();
    const marker = new THREE.Mesh(new THREE.ShapeGeometry(triangle), mats.redlight);
    marker.rotation.y = Math.PI;
    marker.position.set(0, sillRear + 0.11, tailZ - 0.105);
    marker.name = 'aurora-rear-triangle';
    shell.add(marker);
  } else {
    for (const side of [1, -1]) {
      const width = tailW * 0.46;
      const x = side * tailW * 0.58;
      const y = tailH * 0.84;
      shell.add(box(width * 1.14, 0.172, 0.065, lampCase, x, y, tailZ + 0.018));
      shell.add(box(width, 0.132, 0.022, mats.redlight, x, y, tailZ - 0.026));
      // Two fine light guides and an inner white reverse strip follow the shoulder of each model.
      for (const row of [-1, 1]) {
        shell.add(box(width * 0.78, 0.012, 0.008, mats.tailEmitter, x, y + row * 0.034, tailZ - 0.042));
      }
      shell.add(box(width * 0.23, 0.022, 0.01, mats.reverseLens, -side * width * 0.22 + x, y, tailZ - 0.044));
    }
  }
  shell.add(box(tailW * 1.9, 0.05, 0.12, mats.trim, 0, sillRear + 0.05, tailZ + 0.03));
  if (t.diffuser) {
    const dh = 0.09 + t.diffuser * 0.1;
    shell.add(box(tailW * 1.5, dh, 0.24, mats.carbon, 0, sillRear + 0.01, tailZ + 0.13));
    for (let i = 0; i < 4; i++) {
      shell.add(box(0.022, dh, 0.24, mats.trim, (i - 1.5) * tailW * 0.34, sillRear + 0.01, tailZ + 0.13));
    }
  }
  if (spec.id === 'stratos') {
    // Central rectangular outlet under the engine cover, framed in bare metal.
    shell.add(roundedPanel(0.22, 0.11, 0.06, mats.chrome, 0, sillRear + 0.14, tailZ - 0.065));
    shell.add(roundedPanel(0.16, 0.065, 0.012, mats.matte, 0, sillRear + 0.14, tailZ - 0.102));
  }
  for (let i = 0; i < (spec.id === 'stratos' ? 0 : t.exhausts); i++) {
    const ex = new THREE.Mesh(new THREE.CylinderGeometry(0.055, 0.062, 0.16, 14), mats.chrome);
    ex.rotation.x = Math.PI / 2;
    const exhaustX = spec.id === 'apex-gt' ? (i - 0.5) * 0.15 : t.exhausts === 1 ? (spec.id === 'aurora' ? tailW * 0.62 : 0) : t.exhausts === 4
      ? (i < 2 ? -1 : 1) * tailW * (0.40 + (i % 2) * 0.16)
      : (i - (t.exhausts - 1) / 2) * tailW * 0.9;
    ex.position.set(exhaustX, sillRear + 0.13, tailZ + (spec.id === 'apex-gt' ? -0.11 : spec.id === 'cinder' ? -0.07 : 0.04));
    shell.add(ex);
  }
  if (t.mudflaps) {
    // a flap that stops halfway down the tyre looks like a sticker; it has to hang within a couple
    // of centimetres of the road, which in shell coordinates is below the body floor
    const low = 0.05 - shellY;
    for (const side of [1, -1]) {
      const f = box(0.3, low - sillRear + 0.06, 0.02, mats.matte, side * tailW * 0.6, (sillRear + low) / 2, tailZ - 0.01);
      f.rotation.x = 0.06;
      shell.add(f);
    }
  }

  if (form.sideIntake) {
    const s = nearest(stations, -L * 0.1);
    const intakeHeight = s.hh * 0.42;
    const intakeLength = L * 0.13;
    const ventFrame = mats.carbon;
    for (const side of [1, -1]) {
      const z = -L * 0.12;
      const y = s.yc + s.hh * 0.22;
      const x = side * s.hwTop * 0.99;
      const vent = new THREE.Group();
      vent.name = `side-intake-${side > 0 ? 'left' : 'right'}`;
      // A carbon bezel, recessed dark throat and separated horizontal vanes give the side duct real
      // depth. The old single black box read as a sticker and had no airflow direction at all.
      vent.add(box(0.035, intakeHeight * 1.12, intakeLength * 1.08, ventFrame, 0, 0, 0));
      vent.add(box(0.012, intakeHeight * 0.82, intakeLength * 0.9, mats.matte, side * 0.021, 0, 0));
      for (let vane = 0; vane < 3; vane++) {
        const vaneY = (vane - 1) * intakeHeight * 0.24;
        const blade = box(0.014, 0.012, intakeLength * (0.68 + (vane === 1 ? 0.08 : 0)), mats.chrome,
          side * 0.03, vaneY, 0);
        blade.rotation.z = side * (vane === 1 ? 0.02 : -0.025);
        vent.add(blade);
      }
      vent.position.set(x, y, z);
      vent.rotation.y = side * 0.12;
      shell.add(vent);
    }
  }
  if (form.roofScoops) {
    // Kerbside's rally rack has two rails and crossbars, rather than a solid roof scoop.
    const rackY = belt * c.yTop + 0.055;
    const rackZ = L * (c.z0 - (c.z0 - c.z1) * 0.48);
    for (const side of [-1, 1]) {
      shell.add(box(0.055, 0.07, L * 0.32, mats.trim, side * halfW * 0.55, rackY, rackZ));
    }
    for (const end of [-1, 1]) {
      shell.add(box(halfW * 1.15, 0.045, 0.055, mats.trim, 0, rackY, rackZ + end * L * 0.13));
    }
    const towMat = new THREE.MeshStandardMaterial({ color: 0x9bef36, roughness: 0.42, metalness: 0.25 });
    for (const side of [-1, 1]) {
      const hook = new THREE.Mesh(new THREE.TorusGeometry(0.045, 0.012, 8, 16, Math.PI * 1.5), towMat);
      hook.position.set(side * noseW * 0.56, sillFront + 0.09, noseZ + 0.045);
      hook.rotation.z = Math.PI * 0.75;
      shell.add(hook);
    }
  }
  if (form.fin) {
    for (const side of [-1, 1]) {
      const fin = box(0.035, 0.19, L * 0.19, mats.trim, side * halfW * 0.55, tailH + 0.095, tailZ * 0.72);
      fin.rotation.x = -0.17;
      shell.add(fin);
    }
  }
  if (spec.id === 'tempest' || spec.id === 'pinnacle') {
    // The rear engine cover has separate dark cooling louvres on each shoulder.
    const deckZ = -L * 0.34;
    const deck = nearest(stations, deckZ);
    const vents = new THREE.Group();
    vents.name = `${spec.id}-engine-louvres`;
    for (const side of [-1, 1]) {
      for (let i = 0; i < 4; i++) {
        const z = (i - 1.5) * 0.105;
        const slat = box(halfW * 0.32, 0.025, 0.045, mats.trim, side * halfW * 0.36, 0, z);
        slat.rotation.x = -0.20;
        vents.add(slat);
      }
    }
    vents.position.set(0, deck.yc + deck.hh + 0.022, deckZ);
    shell.add(vents);
    if (spec.id === 'tempest') {
      const scoop = new THREE.Group();
      scoop.name = 'tempest-roof-intake';
      scoop.add(box(0.31, 0.055, 0.25, mats.trim, 0, 0, 0));
      scoop.add(box(0.23, 0.023, 0.015, mats.matte, 0, 0.005, 0.132));
      scoop.position.set(0, belt * c.yTop + 0.035, zHeader - 0.14);
      shell.add(scoop);
    }
  }
  if (spec.id === 'cinder') {
    const hood = nearest(stations, L * 0.22);
    const scoop = new THREE.Group();
    scoop.name = 'cinder-hood-scoop';
    scoop.add(box(0.48, 0.09, 0.34, mats.trim, 0, 0, 0));
    for (let i = -1; i <= 1; i++) scoop.add(box(0.12, 0.028, 0.012, mats.matte, i * 0.15, 0.015, 0.18));
    scoop.position.set(0, hood.yc + hood.hh + 0.045, L * 0.22);
    shell.add(scoop);
    for (const side of [-1, 1]) for (let i = 0; i < 2; i++) {
      const pipe = new THREE.Mesh(new THREE.CylinderGeometry(0.046, 0.046, 0.16, 12), mats.chrome);
      pipe.rotation.z = Math.PI / 2;
      pipe.position.set(side * (halfW + 0.035), sillY + 0.13, -L * 0.19 - i * 0.13);
      shell.add(pipe);
    }
  }
  if (spec.id === 'volt') {
    for (const side of [-1, 1]) shell.add(box(0.045, 0.035, L * 0.35, mats.trim, side * halfW * 0.54, belt * c.yTop + 0.025, -L * 0.08));
  }
  if (spec.id === 'stratos') {
    const deck = nearest(stations, -L * 0.32);
    const vents = new THREE.Group();
    vents.name = 'stratos-engine-deck-vents';
    for (let i = 0; i < 4; i++) {
      const slat = box(halfW * 0.75, 0.025, 0.055, mats.trim, 0, 0, i * 0.105);
      slat.rotation.x = -0.18;
      vents.add(slat);
    }
    vents.position.set(0, deck.yc + deck.hh + 0.025, -L * 0.36);
    shell.add(vents);
  }
  if (spec.id === 'apex-gt') {
    const deckZ = -L * 0.34;
    const deck = nearest(stations, deckZ);
    const engine = new THREE.Group();
    engine.name = 'apex-gt-engine-cover';
    engine.add(box(0.46, 0.075, 0.42, mats.trim));
    engine.add(box(0.23, 0.025, 0.34, mats.matte, 0, 0.052, 0));
    for (const side of [-1, 1]) for (let i = 0; i < 3; i++) {
      engine.add(box(0.065, 0.025, 0.045, mats.chrome, side * 0.17, 0.052, (i - 1) * 0.10));
    }
    engine.position.set(0, deck.yc + deck.hh + 0.04, deckZ);
    shell.add(engine);
  }
  /* Side skirt: a rocker panel under the doors, so the body looks like it is standing on something.
     It is a plate, and a plate seen from a driver's eye height is nearly edge-on, so the few
     millimetres it sticks out past the flank smear into a dark board the whole length of the car.
     Tucked inside the surface at its own height it does the same job and stays invisible. */
  const skirtY = sillY + 0.055;
  const skirtHW = flankHalfWidthAt(tubGeo, skirtY) - 0.03;
  if (skirtHW > 0.25) {
    shell.add(box(skirtHW * 2, 0.07, L * 0.42, mats.trim, 0, skirtY, 0));
  }

  const roofWing = ['aurora', 'kerbside', 'volt'].includes(spec.id);
  let wing;
  if (roofWing) {
    // Hatchback spoilers are fixed to the back of the roof, not raised on deck-wing pylons.
    const roofBackZ = (c.z0 - (c.z0 - c.z1) * (1 - c.rake[1])) * L;
    const roofY = belt * c.yTop;
    const span = halfW * 1.45;
    wing = new THREE.Group();
    wing.name = 'roof-spoiler';
    for (const side of [-1, 1]) {
      const mount = box(0.07, 0.11, 0.16, mats.trim, side * span * 0.32, 0.045, 0.04);
      mount.rotation.x = -0.22;
      wing.add(mount);
    }
    const blade = box(span, 0.045, 0.31, mats.carbon, 0, 0.105, -0.06);
    blade.rotation.x = -0.12;
    wing.add(blade);
    wing.position.set(0, roofY, roofBackZ - 0.04);
  } else wing = wingGroup({
    type: spec.id === 'apex-gt' ? 'apex' : spec.id === 'veloce' ? 'veloce' : form.wing,
    span: tailW * (spec.id === 'veloce' ? 1.90 : form.wing === 'lip' ? 1.24 : 1.52),
    chord: L * 0.105,
    lift: form.wing === 'lip' ? 0.08 : belt * (spec.id === 'apex-gt' ? 0.8 : spec.id === 'veloce' ? 0.64 : 0.26),
    mats,
    z: tailZ + L * 0.05,
  });
  if (wing) {
    if (!roofWing) wing.position.y = spec.id === 'apex-gt' ? belt * (c.yTop - 0.8) + 0.025
      : spec.id === 'veloce' ? belt * (c.yTop - 0.64) - 0.02 : tailH * 0.86;
    shell.add(wing);
  }

  // The shell moves as one unit, so all opaque pieces can be batched across nested static groups.
  // Keep the steering wheel as its own group because the driver animates it every physics step.
  mergeOpaqueSubtree(shell, [
    cabin.userData.steering, cabin.userData.headliner, cabin.userData.headerRail, cabin.userData.pillars,
    cabin.userData.fullSkinLayer, cabin.userData.cockpitSkinLayer, cabin.userData.driver, ...exteriorMirrors,
    ...(spec.id === 'veloce' ? [cabin.userData.cockpitMirror] : []),
    greenhouse.userData.roofPanel,
  ]);

  return { group: root, shell, stations, wheels, belt, greenhouse, roofPanel: greenhouse.userData.roofPanel, tub, cabin, shellY, wr, exteriorMirrors };
}
