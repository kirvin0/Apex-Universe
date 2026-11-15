import * as THREE from '../vendor/three.module.js';

function canvas(size = 256, h = size) {
  const c = document.createElement('canvas');
  c.width = size;
  c.height = h;
  return c;
}

function tex(c, repeatWrapping = true) {
  const t = new THREE.CanvasTexture(c);
  t.wrapS = t.wrapT = repeatWrapping ? THREE.RepeatWrapping : THREE.ClampToEdgeWrapping;
  t.anisotropy = 4;
  t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

function noise(ctx, w, h, amount, base) {
  const img = ctx.createImageData(w, h);
  for (let i = 0; i < w * h; i++) {
    const n = (Math.random() - 0.5) * amount;
    img.data[i * 4 + 0] = Math.max(0, Math.min(255, base[0] + n));
    img.data[i * 4 + 1] = Math.max(0, Math.min(255, base[1] + n));
    img.data[i * 4 + 2] = Math.max(0, Math.min(255, base[2] + n));
    img.data[i * 4 + 3] = 255;
  }
  ctx.putImageData(img, 0, 0);
}

/** Noise that darkens or lightens whatever is already on the canvas. `noise()` above replaces the
 *  whole surface, so calling it after a drawing is the same as erasing the drawing. */
function grain(ctx, w, h, amount) {
  const img = ctx.getImageData(0, 0, w, h);
  const d = img.data;
  for (let i = 0; i < w * h; i++) {
    const n = (Math.random() - 0.5) * amount;
    for (let k = 0; k < 3; k++) {
      const o = i * 4 + k;
      d[o] = Math.max(0, Math.min(255, d[o] + n));
    }
  }
  ctx.putImageData(img, 0, 0);
}

/** A soft round tint, drawn nine times so it wraps cleanly across the tile edge. */
function blob(ctx, w, h, px, py, r, rgb, a) {
  for (let ox = -1; ox <= 1; ox++) {
    for (let oy = -1; oy <= 1; oy++) {
      const cx = px + ox * w;
      const cy = py + oy * h;
      if (cx < -r || cx > w + r || cy < -r || cy > h + r) continue;
      const g = ctx.createRadialGradient(cx, cy, 0, cx, cy, r);
      g.addColorStop(0, `rgba(${rgb},${a})`);
      g.addColorStop(1, `rgba(${rgb},0)`);
      ctx.fillStyle = g;
      ctx.fillRect(cx - r, cy - r, r * 2, r * 2);
    }
  }
}

function blobs(ctx, w, h, count, lights, darks, rMin, rMax, aMin, aMax) {
  for (let i = 0; i < count; i++) {
    const rgb = Math.random() > 0.5 ? lights : darks;
    blob(ctx, w, h, Math.random() * w, Math.random() * h, rMin + Math.random() * (rMax - rMin),
      rgb, aMin + Math.random() * (aMax - aMin));
  }
}

/** Cracks and seams that carry straight across the tile instead of stopping dead in the tarmac. */
function wrappableLine(ctx, w, h, draw) {
  for (const [ox, oy] of [[0, 0], [w, 0], [-w, 0], [0, h], [0, -h]]) {
    ctx.save();
    ctx.translate(ox, oy);
    draw();
    ctx.restore();
  }
}

const pbrTextureCache = new Map();

// Phones gain little from 2K surface maps at their capped render resolution, but still pay their
// full decoded-memory cost. Keep desktop high at 2K and cap every touch layout to 1K.
const highTier = (quality) => quality === 'high' || quality === 'cinematic';
const pbrResolution = (quality, mobile = false) => highTier(quality) && !mobile ? '2k' : '1k';

function loadPbrTexture(asset, map, quality, fallback, colorSpace, {
  anisotropy = 4, fallbackUrl = null, mobile = false,
} = {}) {
  const resolution = pbrResolution(quality, mobile);
  const key = `${asset}:${map}:${resolution}`;
  if (pbrTextureCache.has(key)) {
    const cached = pbrTextureCache.get(key);
    cached.anisotropy = anisotropy;
    return cached;
  }

  const t = fallback;
  t.wrapS = t.wrapT = THREE.RepeatWrapping;
  t.colorSpace = colorSpace;
  t.anisotropy = anisotropy;
  t.userData.apexShared = true;
  pbrTextureCache.set(key, t);

  const loader = new THREE.TextureLoader();
  let upgraded = false;
  const applyImage = (source, isUpgrade) => {
    if (!isUpgrade && upgraded) {
      source.dispose();
      return;
    }
    if (isUpgrade) upgraded = true;
    t.image = source.image;
    t.needsUpdate = true;
    source.dispose();
  };
  if (fallbackUrl) loader.load(fallbackUrl, (source) => applyImage(source, false));
  const url = new URL(`../assets/graphics/pbr/${asset}_${map}_${resolution}.jpg`, import.meta.url).href;
  loader.load(url, (source) => applyImage(source, true), undefined, () => {
    console.warn(`PBR texture ${asset}/${map} failed to load; keeping the local fallback.`);
  });
  return t;
}

function grayscaleFallback(value, amount = 0) {
  const S = 64;
  const c = canvas(S);
  const ctx = c.getContext('2d');
  noise(ctx, S, S, amount, [value, value, value]);
  const t = tex(c);
  t.colorSpace = THREE.NoColorSpace;
  return t;
}

const seatTextileCache = new Map();

/** Fabric PBR is only enabled on desktop high/cinematic quality. The maps are bundled locally, so
 *  a cockpit never adds a network dependency and touch devices keep the lighter solid material. */
export function seatTextileMaps(quality = 'high', mobile = false) {
  if (mobile || quality !== 'high') return null;
  const key = 'scuba_suede:1k';
  if (seatTextileCache.has(key)) return seatTextileCache.get(key);

  const diffuseCanvas = canvas(64);
  const diffuseCtx = diffuseCanvas.getContext('2d');
  noise(diffuseCtx, 64, 64, 8, [45, 50, 56]);
  grain(diffuseCtx, 64, 64, 8);
  const diffuseFallback = tex(diffuseCanvas);
  diffuseFallback.colorSpace = THREE.SRGBColorSpace;

  const normalCanvas = canvas(64);
  const normalCtx = normalCanvas.getContext('2d');
  const normalPixels = normalCtx.createImageData(64, 64);
  for (let i = 0; i < normalPixels.data.length; i += 4) {
    normalPixels.data[i] = 128;
    normalPixels.data[i + 1] = 128;
    normalPixels.data[i + 2] = 255;
    normalPixels.data[i + 3] = 255;
  }
  normalCtx.putImageData(normalPixels, 0, 0);
  const normalFallback = tex(normalCanvas);
  normalFallback.colorSpace = THREE.NoColorSpace;

  const maps = {
    map: loadPbrTexture('scuba_suede', 'diff', 'medium', diffuseFallback, THREE.SRGBColorSpace, { anisotropy: 8 }),
    roughnessMap: loadPbrTexture('scuba_suede', 'rough', 'medium', grayscaleFallback(196, 12), THREE.NoColorSpace, { anisotropy: 8 }),
    normalMap: loadPbrTexture('scuba_suede', 'nor_gl', 'medium', normalFallback, THREE.NoColorSpace, { anisotropy: 8 }),
  };
  for (const map of Object.values(maps)) map.repeat.set(1.5, 1.5);
  seatTextileCache.set(key, maps);
  return maps;
}

const asphaltColorCache = new Map();

/** Local PBR albedo keeps the surface detailed without the old, high-contrast procedural gravel. */
export function asphaltTexture(quality = 'high', mobile = false) {
  const anisotropy = quality === 'cinematic' ? 12 : quality === 'high' ? 8 : quality === 'medium' ? 4 : 2;
  const resolution = pbrResolution(quality, mobile);
  if (asphaltColorCache.has(resolution)) {
    const cached = asphaltColorCache.get(resolution);
    cached.anisotropy = anisotropy;
    return cached;
  }
  const S = 128;
  const c = canvas(S);
  const x = c.getContext('2d');
  noise(x, S, S, 6, [86, 89, 94]);
  const localFallback = new URL('../assets/graphics/asphalt-race-albedo.jpg', import.meta.url).href;
  const t = loadPbrTexture('clean_asphalt', 'diff', quality, tex(c), THREE.SRGBColorSpace, {
    anisotropy, fallbackUrl: localFallback, mobile,
  });
  // The source scan represents a 2 m patch. The road UVs span 6 m per tile, so repeat three
  // times to keep aggregate size and rubber grain close to real track scale.
  t.repeat.set(3, 3);
  asphaltColorCache.set(resolution, t);
  return t;
}

/** Rubber-polished tarmac reflects, dusty aggregate does not — so roughness needs its own map. */
const asphaltRoughnessCache = new Map();
export function asphaltRoughnessTexture(quality = 'high', mobile = false) {
  const resolution = pbrResolution(quality, mobile);
  const anisotropy = quality === 'cinematic' ? 12 : quality === 'high' ? 8 : quality === 'medium' ? 4 : 2;
  if (asphaltRoughnessCache.has(resolution)) {
    const cached = asphaltRoughnessCache.get(resolution);
    cached.anisotropy = anisotropy;
    return cached;
  }
  const S = 256;
  const c = canvas(S);
  const x = c.getContext('2d');
  noise(x, S, S, 26, [212, 212, 212]);
  blobs(x, S, S, 16, '255,255,255', '150,150,150', 30, 110, 0.14, 0.3);
  grain(x, S, S, 16);
  // Roughness is data, not a colour. Sampling it as sRGB compresses the useful range and makes
  // the racing line read as a uniform grey strip under grazing light.
  const t = loadPbrTexture('clean_asphalt', 'roughness', quality, tex(c), THREE.NoColorSpace, {
    anisotropy, mobile,
  });
  t.repeat.set(3, 3);
  asphaltRoughnessCache.set(resolution, t);
  return t;
}

const asphaltNormalCache = new Map();

/** Tileable micro-normal for aggregate, rubber and the fine undulations in track asphalt. */
export function asphaltNormalTexture(quality = 'high', mobile = false) {
  const resolution = pbrResolution(quality, mobile);
  if (asphaltNormalCache.has(resolution)) {
    const cached = asphaltNormalCache.get(resolution);
    cached.anisotropy = quality === 'cinematic' ? 12 : quality === 'high' ? 8 : quality === 'medium' ? 4 : 2;
    return cached;
  }
  const S = 256;
  const c = canvas(S);
  const ctx = c.getContext('2d');
  const pixels = ctx.createImageData(S, S);
  const height = new Float32Array(S * S);
  const smooth = (t) => t * t * (3 - 2 * t);
  const hash = (x, y, cells, seed) => {
    let n = Math.imul((x + seed * 73) | 0, 0x45d9f3b);
    n = Math.imul(n ^ Math.imul((y + seed * 151) | 0, 0x45d9f3b), 0x45d9f3b);
    n ^= n >>> 16;
    return (n >>> 0) / 4294967295;
  };
  const valueNoise = (x, y, cells, seed) => {
    const fx = (x / S) * cells;
    const fy = (y / S) * cells;
    const ix = Math.floor(fx);
    const iy = Math.floor(fy);
    const tx = smooth(fx - ix);
    const ty = smooth(fy - iy);
    const x0 = ((ix % cells) + cells) % cells;
    const y0 = ((iy % cells) + cells) % cells;
    const x1 = (x0 + 1) % cells;
    const y1 = (y0 + 1) % cells;
    const a = hash(x0, y0, cells, seed) * (1 - tx) + hash(x1, y0, cells, seed) * tx;
    const b = hash(x0, y1, cells, seed) * (1 - tx) + hash(x1, y1, cells, seed) * tx;
    return a * (1 - ty) + b * ty;
  };
  for (let y = 0; y < S; y++) {
    for (let x = 0; x < S; x++) {
      const i = y * S + x;
      height[i] = valueNoise(x, y, 7, 1) * 0.38
        + valueNoise(x, y, 23, 2) * 0.28
        + valueNoise(x, y, 67, 3) * 0.22
        + valueNoise(x, y, 131, 4) * 0.12;
    }
  }
  for (let y = 0; y < S; y++) {
    const ym = ((y - 1 + S) % S) * S;
    const yp = ((y + 1) % S) * S;
    for (let x = 0; x < S; x++) {
      const xm = (x - 1 + S) % S;
      const xp = (x + 1) % S;
      const i = (y * S + x) * 4;
      const dx = (height[y * S + xp] - height[y * S + xm]) * 62;
      const dy = (height[yp + x] - height[ym + x]) * 62;
      const nx = -dx;
      const ny = -dy;
      const inv = 1 / Math.hypot(nx, ny, 1);
      pixels.data[i] = Math.round((nx * inv * 0.5 + 0.5) * 255);
      pixels.data[i + 1] = Math.round((ny * inv * 0.5 + 0.5) * 255);
      pixels.data[i + 2] = Math.round((inv * 0.5 + 0.5) * 255);
      pixels.data[i + 3] = 255;
    }
  }
  ctx.putImageData(pixels, 0, 0);
  const t = loadPbrTexture('clean_asphalt', 'normal', quality, tex(c), THREE.NoColorSpace, {
    anisotropy: quality === 'cinematic' ? 12 : quality === 'high' ? 8 : 4, mobile,
  });
  t.repeat.set(3, 3);
  asphaltNormalCache.set(resolution, t);
  return t;
}

let paintRoughnessCache = null;

/** Fine clear-coat variation keeps painted panels from reflecting like one sheet of plastic. */
export function paintRoughnessTexture() {
  if (paintRoughnessCache) return paintRoughnessCache;
  const S = 256;
  const c = canvas(S);
  const x = c.getContext('2d');
  noise(x, S, S, 28, [218, 218, 218]);
  x.globalAlpha = 0.22;
  for (let i = 0; i < 5200; i++) {
    const value = 176 + Math.random() * 72;
    x.fillStyle = `rgb(${value},${value},${value})`;
    x.fillRect(Math.random() * S, Math.random() * S, 1, 1);
  }
  x.globalAlpha = 1;
  const t = tex(c);
  t.colorSpace = THREE.NoColorSpace;
  t.anisotropy = 8;
  t.userData.apexShared = true;
  paintRoughnessCache = t;
  return t;
}

let paintClearcoatNormalCache = null;

/**
 * A very shallow, tileable orange-peel normal for the clear coat. Broad studio and sky reflections
 * stay readable; this only breaks the unnaturally perfect highlight at close range. It is shared
 * by every car and only bound on desktop, so it adds one small texture rather than geometry or
 * extra draw calls.
 */
export function paintClearcoatNormalTexture() {
  if (paintClearcoatNormalCache) return paintClearcoatNormalCache;
  const S = 256;
  const c = canvas(S);
  const ctx = c.getContext('2d');
  const pixels = ctx.createImageData(S, S);
  const height = new Float32Array(S * S);
  const smooth = (t) => t * t * (3 - 2 * t);
  const hash = (x, y, seed) => {
    let n = Math.imul((x + seed * 67) | 0, 0x45d9f3b);
    n = Math.imul(n ^ Math.imul((y - seed * 109) | 0, 0x45d9f3b), 0x45d9f3b);
    n ^= n >>> 16;
    return (n >>> 0) / 4294967295;
  };
  const valueNoise = (x, y, cells, seed) => {
    const fx = (x / S) * cells;
    const fy = (y / S) * cells;
    const ix = Math.floor(fx);
    const iy = Math.floor(fy);
    const tx = smooth(fx - ix);
    const ty = smooth(fy - iy);
    const wrap = (n) => ((n % cells) + cells) % cells;
    const x0 = wrap(ix);
    const y0 = wrap(iy);
    const x1 = wrap(ix + 1);
    const y1 = wrap(iy + 1);
    const a = hash(x0, y0, seed) * (1 - tx) + hash(x1, y0, seed) * tx;
    const b = hash(x0, y1, seed) * (1 - tx) + hash(x1, y1, seed) * tx;
    return a * (1 - ty) + b * ty;
  };
  for (let y = 0; y < S; y++) {
    for (let x = 0; x < S; x++) {
      height[y * S + x] = valueNoise(x, y, 7, 1) * 0.58
        + valueNoise(x, y, 23, 2) * 0.29
        + valueNoise(x, y, 71, 3) * 0.13;
    }
  }
  for (let y = 0; y < S; y++) {
    const ym = ((y - 1 + S) % S) * S;
    const yp = ((y + 1) % S) * S;
    for (let x = 0; x < S; x++) {
      const xm = (x - 1 + S) % S;
      const xp = (x + 1) % S;
      const i = (y * S + x) * 4;
      const nx = -(height[y * S + xp] - height[y * S + xm]) * 28;
      const ny = -(height[yp + x] - height[ym + x]) * 28;
      const inv = 1 / Math.hypot(nx, ny, 1);
      pixels.data[i] = Math.round((nx * inv * 0.5 + 0.5) * 255);
      pixels.data[i + 1] = Math.round((ny * inv * 0.5 + 0.5) * 255);
      pixels.data[i + 2] = Math.round((inv * 0.5 + 0.5) * 255);
      pixels.data[i + 3] = 255;
    }
  }
  ctx.putImageData(pixels, 0, 0);
  const t = tex(c);
  t.colorSpace = THREE.NoColorSpace;
  t.anisotropy = 4;
  t.userData.apexShared = true;
  paintClearcoatNormalCache = t;
  return t;
}

export function grassTexture() {
  const S = 512;
  const c = canvas(S);
  const x = c.getContext('2d');
  noise(x, S, S, 24, [78, 133, 55]);
  // mown stripes read as "grass that someone looks after", dry patches as "grass in August"
  for (let i = 0; i < S; i += 64) {
    x.fillStyle = 'rgba(255,255,255,0.065)';
    x.fillRect(i, 0, 32, S);
  }
  blobs(x, S, S, 26, '103,158,73', '39,82,34', 40, 170, 0.12, 0.3);
  blobs(x, S, S, 7, '144,116,66', '144,116,66', 16, 54, 0.3, 0.5);
  x.globalAlpha = 0.55;
  for (let i = 0; i < 11000; i++) {
    const g = 78 + Math.random() * 96;
    x.fillStyle = Math.random() > 0.88
      ? `rgb(${g * 1.18},${g * 1.04},${g * 0.52})`
      : `rgb(${g * 0.43},${g},${g * 0.37})`;
    x.fillRect(Math.random() * S, Math.random() * S, 1.5, Math.random() * 4 + 1);
  }
  x.globalAlpha = 1;
  grain(x, S, S, 16);
  return tex(c);
}

const grassGroundCache = new Map();

function turfHash(x, y, seed) {
  let n = Math.imul((x + seed * 71) | 0, 0x45d9f3b);
  n = Math.imul(n ^ Math.imul((y - seed * 113) | 0, 0x45d9f3b), 0x45d9f3b);
  n ^= n >>> 16;
  return ((n >>> 0) / 4294967295) * 2 - 1;
}

function turfNoise(u, v, cells, seed) {
  const x = u * cells;
  const y = v * cells;
  const ix = Math.floor(x);
  const iy = Math.floor(y);
  const tx0 = x - ix;
  const ty0 = y - iy;
  const tx = tx0 * tx0 * (3 - 2 * tx0);
  const ty = ty0 * ty0 * (3 - 2 * ty0);
  const wrap = (n) => (n % cells + cells) % cells;
  const a = turfHash(wrap(ix), wrap(iy), seed) * (1 - tx)
    + turfHash(wrap(ix + 1), wrap(iy), seed) * tx;
  const b = turfHash(wrap(ix), wrap(iy + 1), seed) * (1 - tx)
    + turfHash(wrap(ix + 1), wrap(iy + 1), seed) * tx;
  return a * (1 - ty) + b * ty;
}

/** A race-field turf tile with seeded broad colour drift, fine blades, and matching surface maps.
 *  The old downloaded grass scan was actually a close-up of leafy litter; it covered the entire
 *  infield in brown leaf fragments. This local tile is authored once per quality tier, wraps
 *  cleanly, and needs no network request. */
function makeTurfMaps(size, anisotropy, includePbr = true) {
  const albedoCanvas = canvas(size);
  const albedoCtx = albedoCanvas.getContext('2d');
  const albedo = albedoCtx.createImageData(size, size);
  const height = includePbr ? new Float32Array(size * size) : null;
  const roughness = includePbr ? albedoCtx.createImageData(size, size) : null;
  const smooth = (a, b, x) => {
    const t0 = Math.max(0, Math.min(1, (x - a) / (b - a)));
    return t0 * t0 * (3 - 2 * t0);
  };

  for (let y = 0; y < size; y++) {
    const v = y / size;
    for (let x = 0; x < size; x++) {
      const u = x / size;
      const i = y * size + x;
      const broad = turfNoise(u, v, 7, 1);
      const patch = turfNoise(u, v, 23, 2);
      const clump = turfNoise(u, v, 71, 3);
      const blade = turfNoise(u, v, 191, 4);
      const grain = turfNoise(u, v, 503, 5);
      const dry = smooth(0.12, 0.78, broad * 0.62 + patch * 0.32 + clump * 0.13);
      const shade = 0.92 + patch * 0.075 + clump * 0.05 + blade * 0.026 + grain * 0.018;
      const green = [
        (34 + dry * 29 + clump * 5) * shade,
        (67 + dry * 13 + patch * 7 + blade * 3) * shade,
        (34 + dry * 4 + patch * 4) * shade,
      ];
      const p = i * 4;
      albedo.data[p] = Math.max(0, Math.min(255, green[0]));
      albedo.data[p + 1] = Math.max(0, Math.min(255, green[1]));
      albedo.data[p + 2] = Math.max(0, Math.min(255, green[2]));
      albedo.data[p + 3] = 255;
      if (includePbr) {
        roughness.data[p] = roughness.data[p + 1] = roughness.data[p + 2]
          = Math.max(0, Math.min(255, 226 + clump * 5 - dry * 4));
        roughness.data[p + 3] = 255;
        height[i] = broad * 0.2 + patch * 0.16 + clump * 0.1 + blade * 0.04;
      }
    }
  }
  albedoCtx.putImageData(albedo, 0, 0);

  // Sparse curved blades add close-range structure without a dense grid of geometric grass.
  const seed = 0x41504558;
  let state = seed >>> 0;
  const rng = () => {
    state = (Math.imul(state ^ (state >>> 15), 1 | state) + 0x6d2b79f5) | 0;
    state ^= state + Math.imul(state ^ (state >>> 7), 61 | state);
    return ((state ^ (state >>> 14)) >>> 0) / 4294967296;
  };
  const colors = ['#739e51', '#315f3a', '#557f43', '#91a45a', '#466d3d', '#a09b5b'];
  albedoCtx.globalAlpha = 0.23;
  for (let i = 0; i < Math.round(size * size / 82); i++) {
    const x = rng() * size;
    const y = rng() * size;
    const length = 3 + rng() * 10;
    const angle = (rng() - 0.5) * 1.05;
    const dx = Math.cos(angle) * length;
    const dy = Math.sin(angle) * length;
    const sway = (rng() - 0.5) * 2.8;
    albedoCtx.strokeStyle = colors[Math.floor(rng() * colors.length)];
    albedoCtx.lineWidth = 0.5 + rng() * 0.9;
    for (const ox of [-size, 0, size]) {
      for (const oy of [-size, 0, size]) {
        const px = x + ox;
        const py = y + oy;
        if (px < -length || px > size + length || py < -length || py > size + length) continue;
        albedoCtx.beginPath();
        albedoCtx.moveTo(px, py);
        albedoCtx.quadraticCurveTo(px + dx * 0.52 + sway, py + dy * 0.52, px + dx, py + dy);
        albedoCtx.stroke();
      }
    }
  }
  albedoCtx.globalAlpha = 1;

  let normalMap;
  let roughnessMap;
  if (includePbr) {
    const normalCanvas = canvas(size);
    const normalCtx = normalCanvas.getContext('2d');
    const normal = normalCtx.createImageData(size, size);
    for (let y = 0; y < size; y++) {
      const ym = ((y - 1 + size) % size) * size;
      const yp = ((y + 1) % size) * size;
      for (let x = 0; x < size; x++) {
        const xm = (x - 1 + size) % size;
        const xp = (x + 1) % size;
        const p = (y * size + x) * 4;
        const nx = -(height[y * size + xp] - height[y * size + xm]) * 18;
        const ny = -(height[yp + x] - height[ym + x]) * 18;
        const inv = 1 / Math.hypot(nx, ny, 1);
        normal.data[p] = (nx * inv * 0.5 + 0.5) * 255;
        normal.data[p + 1] = (ny * inv * 0.5 + 0.5) * 255;
        normal.data[p + 2] = (inv * 0.5 + 0.5) * 255;
        normal.data[p + 3] = 255;
      }
    }
    normalCtx.putImageData(normal, 0, 0);
    const roughCtx = canvas(size).getContext('2d');
    roughCtx.putImageData(roughness, 0, 0);
    normalMap = tex(normalCanvas);
    normalMap.colorSpace = THREE.NoColorSpace;
    roughnessMap = tex(roughCtx.canvas);
    roughnessMap.colorSpace = THREE.NoColorSpace;
  }

  const colorMap = tex(albedoCanvas);
  colorMap.colorSpace = THREE.SRGBColorSpace;
  const maps = includePbr ? [colorMap, normalMap, roughnessMap] : [colorMap];
  for (const map of maps) {
    // Ten-metre patches survive mipmapping at the far edge of the valley. The old four-metre
    // tiling averaged into one bright green wash at normal race-camera distances.
    map.repeat.set(300, 300);
    map.anisotropy = anisotropy;
    map.userData.apexShared = true;
  }
  return { map: colorMap, ...(includePbr ? { normalMap, roughnessMap } : {}) };
}

function flatNormalFallback() {
  const c = canvas(4);
  const ctx = c.getContext('2d');
  ctx.fillStyle = 'rgb(128,128,255)';
  ctx.fillRect(0, 0, 4, 4);
  const t = tex(c);
  t.colorSpace = THREE.NoColorSpace;
  return t;
}

/** Scanned turf PBR set for the broad infield; the narrow sloped banks keep their lighter canvas texture. */
export function grassGroundMaps(quality = 'high', mobile = false) {
  const resolution = pbrResolution(quality, mobile);
  const cacheKey = `${quality}:${resolution}:${mobile ? 'mobile' : 'desktop'}`;
  const anisotropy = quality === 'cinematic' ? 12 : quality === 'high' ? 8 : quality === 'medium' ? 4 : 2;
  if (grassGroundCache.has(cacheKey)) {
    const cached = grassGroundCache.get(cacheKey);
    for (const map of Object.values(cached)) map.anisotropy = anisotropy;
    return cached;
  }
  // This generated racing turf replaces a leafy-litter scan that made the entire infield look
  // autumn brown. It is periodic and deterministic, with PBR maps at the same memory tier on all
  // devices; lower presets simply use a smaller source image.
  const size = quality === 'low' ? 384 : mobile ? 512 : quality === 'medium' ? 768 : quality === 'cinematic' ? 1536 : 1024;
  const maps = makeTurfMaps(size, anisotropy, quality !== 'low');
  grassGroundCache.set(cacheKey, maps);
  return maps;
}

export function gravelTexture() {
  const S = 512;
  const c = canvas(S);
  const x = c.getContext('2d');
  noise(x, S, S, 18, [140, 130, 114]);
  // Run-off should read as compacted earth at racing speed; isolated black stones alias into spots
  // on mobile screens and make the apron look damaged. Keep the aggregate tightly graded.
  blobs(x, S, S, 16, '163,153,136', '116,107,94', 42, 168, 0.07, 0.16);
  x.globalAlpha = 0.13;
  for (let i = 0; i < 2100; i++) {
    const v = Math.random();
    x.fillStyle = v > 0.66 ? '#c0b5a2' : v > 0.3 ? '#a09482' : '#817866';
    const s = Math.random() * 2.2 + 0.55;
    x.fillRect(Math.random() * S, Math.random() * S, s, s);
  }
  x.globalAlpha = 0.09;
  x.strokeStyle = '#766d5f';
  // Subtle rake marks break up the broad dirt apron without drawing dark, repeated bands.
  for (let i = 0; i < 54; i++) {
    x.lineWidth = Math.random() * 2.2 + 0.8;
    const px = Math.random() * S;
    x.beginPath();
    x.moveTo(px, 0);
    x.lineTo(px + (Math.random() - 0.5) * 30, S);
    x.stroke();
  }
  x.globalAlpha = 1;
  grain(x, S, S, 5);
  return tex(c);
}

export function kerbTexture() {
  const W = 64;
  const H = 256;
  const c = canvas(W, H);
  const x = c.getContext('2d');
  // x runs across the kerb, y along the track over one 4 m tile: two 2 m bands, the rhythm a
  // driver actually reads as "this is the edge of the usable road"
  x.fillStyle = '#c61f2b';
  x.fillRect(0, 0, W, H);
  x.fillStyle = '#eef0ee';
  x.fillRect(0, 0, W, 128);
  // the moulded ridges that turn a kerb into a rumble strip
  for (let y = 0; y < H; y += 9) {
    x.fillStyle = 'rgba(0,0,0,0.17)';
    x.fillRect(0, y, W, 2);
    x.fillStyle = 'rgba(255,255,255,0.14)';
    x.fillRect(0, y + 2, W, 2);
  }
  const dirt = x.createLinearGradient(W - 14, 0, W, 0);
  dirt.addColorStop(0, 'rgba(74,68,52,0)');
  dirt.addColorStop(1, 'rgba(74,68,52,0.55)');
  x.fillStyle = dirt;
  x.fillRect(W - 14, 0, 14, H);
  x.globalAlpha = 0.35;
  for (let i = 0; i < 260; i++) {
    x.fillStyle = Math.random() > 0.5 ? '#4a4640' : '#d9d6cf';
    x.fillRect(Math.random() * W, Math.random() * H, Math.random() * 3 + 1, Math.random() * 3 + 1);
  }
  x.globalAlpha = 1;
  grain(x, W, H, 22);
  return tex(c);
}

export function checkerTexture() {
  const S = 512;
  const c = canvas(S);
  const x = c.getContext('2d');
  const n = 16;
  const s = S / n;
  for (let i = 0; i < n; i++) {
    for (let j = 0; j < n; j++) {
      x.fillStyle = (i + j) % 2 ? '#191a1c' : '#f3f3ef';
      x.fillRect(i * s, j * s, s, s);
    }
  }
  x.globalAlpha = 0.3;
  for (let i = 0; i < 900; i++) {
    x.fillStyle = Math.random() > 0.5 ? '#000' : '#8a8782';
    x.fillRect(Math.random() * S, Math.random() * S, 3, 3);
  }
  x.globalAlpha = 1;
  grain(x, S, S, 14);
  return tex(c);
}

/** The painted band along the edge of the tarmac. Solid, worn and chipped, so it reads as paint
 *  rather than as a strip of plastic lying on top of the road. */
export function edgePaintTexture() {
  const W = 32;
  const H = 512;
  const c = canvas(W, H);
  const x = c.getContext('2d');
  x.fillStyle = '#f2f2ec';
  x.fillRect(0, 0, W, H);
  blobs(x, W, H, 30, '214,212,204', '96,98,102', 4, 26, 0.2, 0.5);
  x.globalAlpha = 0.5;
  for (let i = 0; i < 220; i++) {
    x.fillStyle = Math.random() > 0.4 ? '#6a6c70' : '#c9c6bd';
    x.fillRect(Math.random() * W, Math.random() * H, Math.random() * 5 + 1, Math.random() * 4 + 1);
  }
  x.globalAlpha = 1;
  // the tarmac shows through the worn outside of the line
  const fade = x.createLinearGradient(0, 0, W, 0);
  fade.addColorStop(0, 'rgba(120,120,118,0.45)');
  fade.addColorStop(0.22, 'rgba(120,120,118,0)');
  fade.addColorStop(0.78, 'rgba(120,120,118,0)');
  fade.addColorStop(1, 'rgba(120,120,118,0.45)');
  x.fillStyle = fade;
  x.fillRect(0, 0, W, H);
  grain(x, W, H, 12);
  return tex(c);
}

const SPONSORS = [
  ['APEX FUEL', '#141414', '#e8b21f'],
  ['VELOCE', '#ffffff', '#c8202c'],
  ['TREAD', '#1f6feb', '#f4f4f4'],
  ['NORDWIND', '#f4f4f4', '#17c3b2'],
  ['GRAND PRIX', '#1b1d22', '#e9eae4'],
  ['BOLT TYRES', '#ffffff', '#ff8a1f'],
];

/**
 * One full height of the barrier, top of the wall at canvas row 0. A real circuit wall is three
 * things stacked: a cap rail, the advertising hoarding that carries the sponsors, and a ribbed
 * plastic base that takes the hit — so the height is split that way instead of text pasted over
 * the whole 1.2 m.
 */
export function wallTexture() {
  const W = 1024;
  const H = 256;
  const c = canvas(W, H);
  const x = c.getContext('2d');
  const CAP = 40;
  const BOARD = 176;
  const RAIL = 200;

  x.fillStyle = '#2c2f34';
  x.fillRect(0, 0, W, H);

  // cap rail
  const capg = x.createLinearGradient(0, 0, 0, CAP);
  capg.addColorStop(0, '#e7e9ec');
  capg.addColorStop(0.55, '#b9bec6');
  capg.addColorStop(1, '#6c717a');
  x.fillStyle = capg;
  x.fillRect(0, 4, W, CAP - 4);

  // hoarding
  const pw = W / SPONSORS.length;
  SPONSORS.forEach(([label, fg, bg], i) => {
    x.fillStyle = bg;
    x.fillRect(i * pw, CAP, pw, BOARD - CAP);
    x.fillStyle = fg;
    x.font = 'bold 52px "Segoe UI", Arial, sans-serif';
    x.textAlign = 'center';
    x.textBaseline = 'middle';
    x.fillText(label, i * pw + pw / 2, CAP + (BOARD - CAP) / 2 + 2);
    // panel seam, so the board reads as separate sheets bolted to the wall
    x.fillStyle = 'rgba(0,0,0,0.35)';
    x.fillRect(i * pw, CAP, 2, BOARD - CAP);
    x.globalAlpha = 0.16;
    x.fillStyle = '#000';
    x.fillRect(i * pw + 6, BOARD - 16, pw - 12, 12);
    x.globalAlpha = 1;
  });

  // support rail behind the boards
  x.fillStyle = '#1e2126';
  x.fillRect(0, BOARD, W, RAIL - BOARD);
  x.fillStyle = '#454a52';
  x.fillRect(0, BOARD, W, 4);

  // impact-absorbing base: moulded plastic, ribbed horizontally
  const baseCols = ['#d8dbe0', '#c22732'];
  for (let i = 0; i < 16; i++) {
    x.fillStyle = baseCols[i % 2];
    x.fillRect((i * W) / 16, RAIL, W / 16, H - RAIL);
  }
  for (let y = RAIL + 6; y < H; y += 10) {
    x.fillStyle = 'rgba(0,0,0,0.2)';
    x.fillRect(0, y, W, 3);
    x.fillStyle = 'rgba(255,255,255,0.16)';
    x.fillRect(0, y + 3, W, 2);
  }

  blobs(x, W, H, 26, '90,86,80', '40,40,42', 20, 90, 0.06, 0.16);
  grain(x, W, H, 14);
  const t = tex(c);
  t.wrapS = THREE.RepeatWrapping;
  t.wrapT = THREE.ClampToEdgeWrapping;
  return t;
}

export function skidTexture() {
  const c = canvas(64, 128);
  const x = c.getContext('2d');
  const image = x.createImageData(64, 128);
  // Full-length rubber, soft only across the width: the old short stamp left gaps at every join.
  for (let y = 0; y < 128; y++) for (let u = 0; u < 64; u++) {
    const edge = Math.min(1, u / 6, (63 - u) / 6);
    const groove = u % 13 < 2 ? .68 : 1;
    const grain = .84 + .16 * Math.sin(u * 17.13 + y * 8.71) ** 2;
    const at = (y * 64 + u) * 4;
    image.data[at] = image.data[at + 1] = image.data[at + 2] = 255;
    image.data[at + 3] = Math.round(255 * edge * groove * grain);
  }
  x.putImageData(image, 0, 0);
  const t = new THREE.CanvasTexture(c);
  t.wrapS = t.wrapT = THREE.ClampToEdgeWrapping;
  return t;
}

/** Woven twill, drawn the way the sheets actually come: 2x2 checks offset every row. */
export function carbonTexture() {
  const c = canvas(32, 32);
  const x = c.getContext('2d');
  x.fillStyle = '#22242a';
  x.fillRect(0, 0, 32, 32);
  for (let r = 0; r < 4; r++) {
    for (let q = 0; q < 4; q++) {
      const up = (r + q) % 2 === 0;
      const g = x.createLinearGradient(q * 8, r * 8, q * 8 + 8, r * 8 + 8);
      if (up) {
        g.addColorStop(0, '#3a3f47');
        g.addColorStop(1, '#191b1f');
      } else {
        g.addColorStop(0, '#141619');
        g.addColorStop(1, '#33383f');
      }
      x.fillStyle = g;
      x.fillRect(q * 8, r * 8, 8, 8);
    }
  }
  const t = tex(c);
  t.repeat.set(26, 26);
  return t;
}

let tyreSidewallMap = null;

/** A subtle, seamless racing slick map. The tyre lathe maps U around its circumference and V across
 *  the section; mould lines and small sidewall marks add scale without extra wheel meshes. */
export function tyreSurfaceTexture() {
  if (tyreSidewallMap) return tyreSidewallMap;
  const w = 768;
  const h = 192;
  const c = canvas(w, h);
  const x = c.getContext('2d');
  x.fillStyle = '#17191c';
  x.fillRect(0, 0, w, h);

  // Fine rubber grain stays low contrast: strong noise looks like stone when the sidewall rolls
  // through a moving highlight.
  let seed = 0x41a7;
  const rand = () => {
    seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
    return seed / 4294967296;
  };
  for (let i = 0; i < 5600; i++) {
    const light = rand() > 0.58;
    x.fillStyle = light ? 'rgba(132,141,150,0.055)' : 'rgba(0,0,0,0.09)';
    const size = 0.45 + rand() * 1.1;
    x.fillRect(rand() * w, rand() * h, size, size);
  }

  // Shallow moulded rings frame the shoulder. The centre remains smooth as on a racing slick.
  for (const y of [25, 31, 161, 167]) {
    x.fillStyle = 'rgba(0,0,0,0.34)';
    x.fillRect(0, y, w, 1);
    x.fillStyle = 'rgba(190,198,205,0.085)';
    x.fillRect(0, y + 1, w, 1);
  }
  for (let px = 0; px < w; px += 20) {
    x.fillStyle = 'rgba(190,198,205,0.11)';
    x.fillRect(px, 35, 1, 7);
    x.fillRect(px, h - 42, 1, 7);
  }

  const sidewall = (cy) => {
    for (const cx of [w * 0.25, w * 0.75]) {
      x.save();
      x.translate(cx, cy);
      x.textAlign = 'center';
      x.textBaseline = 'middle';
      x.fillStyle = '#70767d';
      x.font = '700 13px Arial, sans-serif';
      x.fillText('APEX  •  GT', 0, 0);
      x.fillStyle = '#4b5158';
      x.font = '600 7px Arial, sans-serif';
      x.fillText('TRACK COMPOUND  •  235/40 R18', 0, 10);
      x.restore();
    }
  };
  sidewall(15);
  sidewall(h - 15);

  const t = tex(c, false);
  t.wrapS = THREE.RepeatWrapping;
  t.wrapT = THREE.ClampToEdgeWrapping;
  t.colorSpace = THREE.SRGBColorSpace;
  t.anisotropy = 8;
  t.userData.apexShared = true;
  tyreSidewallMap = t;
  return t;
}

/**
 * The body is lofted with u running once around the cross-section and v from nose to tail, so a
 * livery is just a flat drawing in that space: u 0 and 0.5 are the two flanks at the belt line,
 * 0.25 is the roof and 0.75 the floor. Everything below is painted with those coordinates.
 */
export function liveryTexture(spec, size = 512) {
  const S = size;
  const c = canvas(S, S);
  const x = c.getContext('2d');
  const lv = spec.livery || {};
  const hex = (n) => `#${n.toString(16).padStart(6, '0')}`;
  const shade = (value, factor) => {
    const r = (value >> 16) & 255;
    const g = (value >> 8) & 255;
    const b = value & 255;
    return `rgb(${Math.round(r * factor)},${Math.round(g * factor)},${Math.round(b * factor)})`;
  };
  // The UV starts and ends at the same point around the belt. A closed value gradient gives the
  // roof crown a broad reflected highlight and keeps the body seam continuous instead of flat.
  const paint = x.createLinearGradient(0, 0, S, 0);
  for (const [at, value] of [[0, 0.94], [0.12, 1.0], [0.25, 1.075], [0.38, 1.0], [0.5, 0.93], [0.62, 1.0], [0.75, 1.075], [0.88, 1.0], [1, 0.94]]) {
    paint.addColorStop(at, shade(spec.color, value));
  }
  x.fillStyle = paint;
  x.fillRect(0, 0, S, S);

  const strip = (u, w, v0, v1, col) => {
    x.fillStyle = col;
    const a = ((((u - w / 2) % 1) + 1) % 1) * S;
    const y = v0 * S;
    const h = (v1 - v0) * S;
    const wid = w * S;
    if (a + wid <= S) x.fillRect(a, y, wid, h);
    else {
      x.fillRect(a, y, S - a, h);
      x.fillRect(0, y, a + wid - S, h);
    }
  };

  /* two-tone: everything under a break line takes the second colour. u 0..0.5 is the shoulder and
     roof, and the flank at the waist sits exactly on u=0 and u=0.5, so a rectangle from 0.5 to 1.0
     would start the dark half at the belt -- level with the window edge, which buries the doors.
     Insetting it drops the break to mid-flank, where a real two-tone car puts it. */
  if (lv.lower) {
    const inset = lv.lowerInset === undefined ? 0.06 : lv.lowerInset;
    x.fillStyle = hex(lv.lower);
    x.fillRect(S * (0.5 + inset), 0, S * (1 - 2 * inset), S);
  }
  if (lv.shoulder) strip(0, lv.shoulderW || 0.018, 0.16, 0.86, hex(lv.shoulder));
  if (lv.shoulder) strip(0.5, lv.shoulderW || 0.018, 0.16, 0.86, hex(lv.shoulder));
  // a crown band covers the whole flat top of the section, so `crown` chooses how much of the
  // length it runs over: a stripe down the whole car, or a painted roof panel over the cabin
  const cv = lv.crownV || [0.02, 0.98];
  if (lv.crown) strip(0.25, lv.crown, cv[0], cv[1], hex(lv.crownColor));
  if (lv.crown && lv.stripeEdges) {
    for (const side of [-1, 1]) strip(0.25 + side * lv.crown * 0.40, 0.003, cv[0], cv[1], hex(lv.stripeEdgeColor ?? spec.color));
  }
  if (lv.twin) {
    strip(0.25 - lv.twin, lv.twin * 0.55, cv[0], cv[1], hex(lv.crownColor));
    strip(0.25 + lv.twin, lv.twin * 0.55, cv[0], cv[1], hex(lv.crownColor));
  }
  if (lv.doors) {
    for (const u of [0, 0.5]) strip(u, lv.doors, 0.30, 0.66, hex(lv.doorColor));
  }

  // Factory race-package graphics are baked into the existing UV map. They add layered, model-
  // specific paint to every car and AI livery without new materials or per-frame GPU work.
  const kits = {
    aurora: { main: 0xffffff, secondary: 0x35c6ef, shadow: 0x123454 },
    veloce: { main: 0xf3f3f3, secondary: 0x22252b, shadow: 0x50131b },
    nord: { main: 0x20252b, secondary: 0xc6ff63, shadow: 0x474b50 },
    tempest: { main: 0x22252b, secondary: 0xffe38b, shadow: 0x8e5d0c },
    pinnacle: { main: 0x0c2b28, secondary: 0xe8fff9, shadow: 0x07574e },
    kerbside: { main: 0x22c55e, secondary: 0xf2f1ea, shadow: 0x38236d },
    cinder: { main: 0xf2f2f2, secondary: 0x1f2328, shadow: 0x903d29 },
    volt: { main: 0x0e5f5e, secondary: 0x94ffe8, shadow: 0x1a3a3f },
    stratos: { main: 0xffffff, secondary: 0xb7b8c6, shadow: 0x2e2b42 },
    'apex-gt': { main: 0xffffff, secondary: 0x252d20, shadow: 0x444b25 },
  };
  const kit = kits[spec.id] || { main: spec.accent, secondary: 0xffffff, shadow: 0x20252b };
  const flank = (center, draw) => {
    for (const offset of [-S, 0, S]) {
      x.save();
      x.translate(offset, 0);
      draw(center * S);
      x.restore();
    }
  };
  for (const center of [0, 0.5]) {
    flank(center, (u) => {
      const point = (du, v) => [u + du * S, v * S];
      const blade = (shape, color, alpha = 1) => {
        x.globalAlpha = alpha;
        x.fillStyle = hex(color);
        x.beginPath();
        shape.forEach(([du, v], i) => {
          const [px, py] = point(du, v);
          if (i === 0) x.moveTo(px, py); else x.lineTo(px, py);
        });
        x.closePath();
        x.fill();
        x.globalAlpha = 1;
      };
      // A dark undercut, satin accent blade and fine highlight follow the door shoulder.
      blade([[-0.045, 0.255], [0.016, 0.25], [0.055, 0.41], [0.023, 0.73], [-0.045, 0.77], [-0.003, 0.49]], kit.shadow, 0.72);
      blade([[-0.028, 0.28], [0.008, 0.278], [0.04, 0.42], [0.012, 0.69], [-0.027, 0.72], [0.005, 0.48]], kit.main, 0.92);
      blade([[0.018, 0.30], [0.03, 0.31], [0.007, 0.48], [-0.012, 0.67], [-0.025, 0.68], [-0.002, 0.47]], kit.secondary, 0.84);
      // Fine sill tape carries the livery into the wheelbase without covering the door number.
      blade([[-0.12, 0.78], [0.115, 0.78], [0.108, 0.795], [-0.115, 0.795]], kit.main, 0.82);
    });
  }

  // Keep the paint clear here. The body is a closed cross-section, and readable side decals need
  // an explicit mapping per flank; drawing text into the shared UV image mirrored/stretched it.
  // the loft closes on itself at u=0, so a hair of blur keeps the seam from reading as a shut line
  x.globalCompositeOperation = 'multiply';
  x.fillStyle = 'rgba(0,0,0,0.10)';
  x.fillRect(0, 0, S * 0.006, S);
  x.fillRect(S * 0.994, 0, S * 0.006, S);
  x.globalCompositeOperation = 'source-over';

  const t = tex(c, false);
  t.wrapS = THREE.RepeatWrapping;
  // the loft's v runs 0 at the nose, and with flipY off canvas row 0 is v=0, so the drawing below
  // reads top-to-bottom the way the car reads front-to-back
  t.flipY = false;
  return t;
}

export function numberDecalTexture(num, color = '#ffffff') {
  const c = canvas(128);
  const x = c.getContext('2d');
  const accent = color.startsWith('#') ? color : `#${color}`;
  x.clearRect(0, 0, 128, 128);

  // Give the number the layered print used by a real door roundel: a dark, chamfered backing keeps
  // it legible over every paint, while the team colour is held to a fine perimeter stripe instead
  // of turning the whole panel into a flat badge.
  x.beginPath();
  x.moveTo(15, 7); x.lineTo(113, 7); x.lineTo(121, 15); x.lineTo(121, 108);
  x.lineTo(111, 121); x.lineTo(8, 121); x.lineTo(8, 17); x.closePath();
  x.fillStyle = 'rgba(9, 14, 19, 0.86)';
  x.fill();
  x.strokeStyle = 'rgba(239, 243, 240, 0.9)';
  x.lineWidth = 2;
  x.stroke();
  x.strokeStyle = accent;
  x.lineWidth = 4;
  x.beginPath();
  x.moveTo(17, 10); x.lineTo(110, 10); x.lineTo(118, 18); x.lineTo(118, 31);
  x.stroke();

  x.fillStyle = accent;
  x.font = '900 10px "Arial Narrow", Arial, sans-serif';
  x.textAlign = 'left';
  x.textBaseline = 'middle';
  x.letterSpacing = '1.3px';
  x.fillText('APEX MOTORSPORT', 19, 23);

  x.textAlign = 'center';
  x.textBaseline = 'middle';
  x.font = '900 78px "Arial Black", "Segoe UI", Arial, sans-serif';
  x.lineJoin = 'round';
  x.strokeStyle = '#05080b';
  x.lineWidth = 7;
  x.strokeText(String(num), 64, 72, 96);
  x.fillStyle = '#f4f6f3';
  x.fillText(String(num), 64, 72, 96);

  x.fillStyle = 'rgba(224, 231, 233, 0.72)';
  x.font = '700 8px Arial, sans-serif';
  x.letterSpacing = '2px';
  x.fillText('APEX RACING SERIES', 64, 108);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

const teamBadgeCache = new Map();

/** Small, restrained team-mark decal shared across body panels and opponent liveries. */
export function teamBadgeTexture(color = 0xc4ef3b) {
  const key = Number(color).toString(16);
  if (teamBadgeCache.has(key)) return teamBadgeCache.get(key);
  const c = canvas(384, 96);
  const x = c.getContext('2d');
  const accent = `#${key.padStart(6, '0')}`;
  x.fillStyle = 'rgba(8, 13, 17, 0.86)';
  x.beginPath();
  x.moveTo(11, 0); x.lineTo(373, 0); x.lineTo(363, 96); x.lineTo(0, 96);
  x.closePath(); x.fill();
  x.strokeStyle = accent;
  x.lineWidth = 3;
  x.beginPath();
  x.moveTo(10, 2); x.lineTo(371, 2); x.lineTo(361, 94); x.stroke();
  x.fillStyle = accent;
  for (let i = 0; i < 3; i++) {
    x.beginPath();
    x.moveTo(20 + i * 16, 20);
    x.lineTo(31 + i * 16, 20);
    x.lineTo(20 + i * 16, 76);
    x.lineTo(9 + i * 16, 76);
    x.closePath(); x.fill();
  }
  x.fillStyle = '#f4f7f3';
  x.textAlign = 'left';
  x.textBaseline = 'middle';
  x.font = '900 45px Arial, sans-serif';
  x.fillText('APEX', 72, 43);
  x.fillStyle = accent;
  x.font = '700 13px Arial, sans-serif';
  x.letterSpacing = '4px';
  x.fillText('RACING  ·  GRAND PRIX', 74, 76);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  t.anisotropy = 4;
  t.userData.apexShared = true;
  teamBadgeCache.set(key, t);
  return t;
}

const BOARD_CACHE = new Map();

/**
 * The counting-down boards at the braking point of a hard corner. They are the single most
 * informative piece of scenery on a real circuit, so they get their own artwork rather than a
 * shared sign: bleached vinyl, taped corners, a number that has been repainted over itself.
 */
export function distanceBoardTexture(label) {
  if (BOARD_CACHE.has(label)) return BOARD_CACHE.get(label);
  const S = 128;
  const c = canvas(S);
  const x = c.getContext('2d');
  x.fillStyle = '#efece0';
  x.fillRect(0, 0, S, S);
  blobs(x, S, S, 5, '214,206,186', '255,255,255', 16, 44, 0.1, 0.3);
  x.strokeStyle = '#15171b';
  x.lineWidth = 8;
  x.strokeRect(4, 4, S - 8, S - 8);
  x.fillStyle = '#15171b';
  x.font = 'bold 50px "Arial Black", Arial, sans-serif';
  x.textAlign = 'center';
  x.textBaseline = 'middle';
  x.fillText(String(label), S / 2, S / 2 + 1);
  // the tape holding the numbers on is the part that peels first
  x.fillStyle = 'rgba(226,222,208,0.9)';
  x.fillRect(S / 2 - 34, 8, 14, 7);
  x.fillRect(S / 2 + 20, S - 15, 14, 7);
  grain(x, S, S, 12);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  t.anisotropy = 4;
  BOARD_CACHE.set(label, t);
  return t;
}
