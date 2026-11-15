import { clamp, lerp } from './utils.js';

// [x, y, z] centreline control points, metres. Closed loop, ~2.66 km, 29 bends.
export const TRACK_POINTS = [
  [-60, 0, 260], [90, 0, 260], [230, 1, 258],
  [330, 3, 240], [410, 6, 195],
  [462, 8, 120], [452, 6, 35], [400, 2, -35],
  [325, -2, -60], [258, -4, -40],
  [200, -4, -70], [196, -3, -140],
  [228, 3, -205], [196, 8, -272],
  [128, 9, -318], [52, 6, -300],
  [8, 2, -250], [-46, -1, -244], [-86, -2, -282], [-142, -1, -288],
  [-196, 1, -252], [-286, 1, -246],
  [-356, 3, -278], [-398, 5, -214],
  [-362, 4, -140], [-372, 0, -56],
  [-430, -2, 18], [-406, -1, 108],
  [-330, 1, 158], [-232, 2, 158], [-158, 2, 208],
];

export const TRACK = {
  // wide asphalt and a generous run-off: the circuit has plenty of bends, and a narrow ribbon
  // of tarmac made every one of them a penalty instead of a line you can drive.
  halfWidth: 7.4,
  crown: 0.05,
  kerbWidth: 1.6,
  apron: 12.6,
  wallHeight: 1.2,
  ds: 1,
  gates: 10,
};

const SIERRA_POINTS = [
  [-310, 4, 280], [-150, 5, 280], [20, 10, 255], [150, 22, 185],
  [270, 38, 105], [320, 44, 35], [275, 48, 10], [180, 51, 55],
  [60, 58, 95], [-50, 65, 65], [-135, 71, 5], [-155, 75, -55],
  [-100, 79, -85], [30, 84, -55], [165, 89, -105], [285, 94, -195],
  [275, 94, -265], [200, 88, -290], [65, 73, -260], [-90, 55, -240],
  [-240, 36, -190], [-330, 20, -100], [-375, 9, 30], [-365, 4, 170],
];

const PORT_POINTS = [
  [-430, 0, 210], [-200, 0, 210], [50, 0, 210], [300, 0, 210], [430, 0, 195],
  [470, 0, 145], [455, 0, 75], [380, 0, 55], [325, 0, 10], [380, 0, -40],
  [440, 0, -95], [430, 0, -165], [360, 0, -205], [160, 0, -205],
  [-50, 0, -205], [-235, 0, -205], [-285, 0, -145], [-245, 0, -90],
  [-295, 0, -35], [-410, 0, -35], [-475, 0, 15], [-480, 0, 125],
];

// The timed section is a straight 402 m drag strip. TrackData needs a closed spline for projection,
// so the unused return road runs parallel behind a wide safety field, beyond the finish markers.
const DRAG_POINTS = [
  [-30, 0, 0], [110, 0, 0], [250, 0, 0], [400, 0, 0], [470, 0, 0], [540, 0, 0], [570, 0, 0],
  [590, 0, -18], [590, 0, -50], [560, 0, -68],
  [400, 0, -68], [250, 0, -68], [110, 0, -68], [-30, 0, -68],
  [-80, 0, -68], [-115, 0, -50], [-115, 0, -25], [-90, 0, 0], [-45, 0, 0],
];

export const TRACKS = [
  { id: 'apex-park', name: 'APEX Park', short: 'Парк', description: 'Клубный автодром · 2,66 км', lengthKm: 2.656, points: TRACK_POINTS, theme: 'park' },
  { id: 'sierra-alta', name: 'Sierra Alta', short: 'Сьерра-Альта', description: 'Горный перевал · шпильки и подъём на 90 м', points: SIERRA_POINTS, theme: 'mountain', halfWidth: 5.8, apron: 13, kerbWidth: 0.65, crown: 0.025 },
  { id: 'port-aurora', name: 'Port Aurora', short: 'Порт Аврора', description: 'Морской порт · скоростная набережная и грузовой шикан', points: PORT_POINTS, theme: 'harbor', halfWidth: 8.4, apron: 16, kerbWidth: 1.1, crown: 0.018 },
  { id: 'drag-strip', name: 'APEX Drag Strip', short: 'Драг-полоса', description: 'Две подготовленные дорожки · четверть мили', lengthKm: 0, points: DRAG_POINTS, theme: 'drag', mode: 'drag', halfWidth: 6.5, apron: 15, kerbWidth: 0.45, wallHeight: 1.1, crown: 0.008, gates: 10, dragStartS: 8 },
];

export function trackById(id) {
  return TRACKS.find((track) => track.id === id) || TRACKS[0];
}

function chord(a, b) {
  return Math.max(1e-3, Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]) ** 0.5);
}

/** Centripetal Catmull-Rom (Barry-Goldman): no cusps on unevenly spaced control points. */
function crSegment(p0, p1, p2, p3, t) {
  const t1 = chord(p0, p1);
  const t2 = t1 + chord(p1, p2);
  const t3 = t2 + chord(p2, p3);
  const u = t1 + t * (t2 - t1);
  const A = (a, b, ta, tb) => {
    const w = (u - ta) / (tb - ta);
    return [lerp(a[0], b[0], w), lerp(a[1], b[1], w), lerp(a[2], b[2], w)];
  };
  const a1 = A(p0, p1, 0, t1);
  const a2 = A(p1, p2, t1, t2);
  const a3 = A(p2, p3, t2, t3);
  return A(A(a1, a2, 0, t2), A(a2, a3, t1, t3), t1, t2);
}

function denseSamples(points) {
  const n = points.length;
  const out = [];
  const steps = 60;
  for (let i = 0; i < n; i++) {
    out.push(
      ...Array.from({ length: steps }, (_, s) =>
        crSegment(points[(i - 1 + n) % n], points[i], points[(i + 1) % n], points[(i + 2) % n], s / steps)
      )
    );
  }
  return out;
}

function resample(dense, spacing) {
  const m = dense.length;
  const cum = [0];
  for (let i = 0; i < m; i++) {
    const a = dense[i];
    const b = dense[(i + 1) % m];
    cum.push(cum[i] + Math.hypot(b[0] - a[0], b[1] - a[1], b[2] - a[2]));
  }
  // Include the closing edge. Omitting it makes the last road segment at the
  // start/finish line almost three metres long while all other samples are 1 m.
  const total = cum[m];
  const count = Math.max(4, Math.round(total / spacing));
  const out = [];
  let j = 0;
  for (let k = 0; k < count; k++) {
    const target = (k / count) * total;
    while (j < m - 1 && cum[j + 1] < target) j++;
    const f = (target - cum[j]) / (cum[j + 1] - cum[j] || 1);
    const a = dense[j];
    const b = dense[(j + 1) % m];
    out.push([lerp(a[0], b[0], f), lerp(a[1], b[1], f), lerp(a[2], b[2], f)]);
  }
  return out;
}

function smoothCircular(values, radius, sigma) {
  const n = values.length;
  const kernel = [];
  let sum = 0;
  for (let k = -radius; k <= radius; k++) {
    const w = Math.exp(-(k * k) / (2 * sigma * sigma));
    kernel.push(w);
    sum += w;
  }
  const out = new Float64Array(n);
  for (let i = 0; i < n; i++) {
    let acc = 0;
    for (let k = 0; k < kernel.length; k++) acc += values[(i + k - radius + n) % n] * kernel[k];
    out[i] = acc / sum;
  }
  return out;
}

function mengerCurvature(ax, az, bx, bz, cx, cz) {
  const d1 = Math.hypot(bx - ax, bz - az);
  const d2 = Math.hypot(cx - bx, cz - bz);
  const d3 = Math.hypot(cx - ax, cz - az);
  if (Math.min(d1, d2, d3) < 1e-3) return 0;
  const s = (d1 + d2 + d3) / 2;
  const area2 = s * (s - d1) * (s - d2) * (s - d3);
  if (area2 <= 0) return 0;
  return (4 * Math.sqrt(area2)) / (d1 * d2 * d3);
}

export class TrackData {
  constructor(track = TRACKS[0]) {
    const config = Array.isArray(track) ? { id: 'custom', points: track } : trackById(track?.id);
    const points = Array.isArray(track) ? track : (track?.points || config.points);
    this.id = config.id || track?.id || 'custom';
    this.name = config.name || 'Трасса';
    this.short = config.short || this.name;
    this.description = config.description || '';
    this.theme = config.theme || 'park';
    this.mode = config.mode || 'circuit';
    this.ds = config.ds || TRACK.ds;
    this.halfWidth = config.halfWidth || TRACK.halfWidth;
    this.apron = config.apron || Math.max(TRACK.apron, this.halfWidth + 5.2);
    this.kerbWidth = config.kerbWidth || TRACK.kerbWidth;
    this.wallHeight = config.wallHeight || TRACK.wallHeight;
    this.crown = config.crown ?? TRACK.crown;
    this.gates = config.gates || TRACK.gates;
    this.dragStartS = Math.max(0, Number(config.dragStartS) || 0);
    const rs = resample(denseSamples(points), this.ds);
    const n = rs.length;
    this.n = n;
    this.length = n * this.ds;
    // The drag spline closes out of sight for projection and recovery, but only the outbound
    // quarter-mile plus its braking run-off is rendered. Players see a drag strip, never an oval.
    this.renderLength = this.mode === 'drag' ? 525 : this.length;

    this.px = new Float64Array(n);
    this.py = new Float64Array(n);
    this.pz = new Float64Array(n);
    this.tx = new Float64Array(n);
    this.tz = new Float64Array(n);
    this.rx = new Float64Array(n);
    this.rz = new Float64Array(n);
    this.curv = new Float64Array(n);
    this.radius = new Float64Array(n);
    this.kerb = new Float64Array(n);
    this.lineOffset = new Float64Array(n);
    this.lineCurv = new Float64Array(n);
    this.speedLimit = new Float64Array(n);

    for (let i = 0; i < n; i++) {
      this.px[i] = rs[i][0];
      this.py[i] = rs[i][1];
      this.pz[i] = rs[i][2];
    }
    for (let i = 0; i < n; i++) {
      const a = (i - 4 + n) % n;
      const b = (i + 4) % n;
      let dx = this.px[b] - this.px[a];
      let dz = this.pz[b] - this.pz[a];
      const l = Math.hypot(dx, dz) || 1;
      dx /= l;
      dz /= l;
      this.tx[i] = dx;
      this.tz[i] = dz;
      this.rx[i] = -dz;
      this.rz[i] = dx;
    }

    // signed curvature: positive bends toward +side of the right vector
    for (let i = 0; i < n; i++) {
      const w = 9;
      const a = (i - w + n) % n;
      const b = (i + w) % n;
      const k = mengerCurvature(this.px[a], this.pz[a], this.px[i], this.pz[i], this.px[b], this.pz[b]);
      const ox = this.px[b] - this.px[a];
      const oz = this.pz[b] - this.pz[a];
      const side = Math.sign(ox * this.rx[i] + oz * this.rz[i]) || 1;
      this.curv[i] = side * k;
      this.radius[i] = k > 1e-5 ? 1 / k : Infinity;
    }
    const smoothed = smoothCircular(this.curv, 5, 3.2);
    for (let i = 0; i < n; i++) this.curv[i] = smoothed[i];
    for (let i = 0; i < n; i++) this.radius[i] = Math.abs(this.curv[i]) > 1e-5 ? 1 / Math.abs(this.curv[i]) : Infinity;
    this.kerb.set(smoothCircular(this.radius, 12, 9));

    this.buildRacingLine();
    this.buildSpeedLimits();

    this.gateStep = Math.floor(n / this.gates);
    this.bounds = this.computeBounds();
  }

  buildRacingLine() {
    const n = this.n;
    const raw = new Float64Array(n);
    const maxOff = this.halfWidth * 0.6;
    for (let i = 0; i < n; i++) {
      const r = this.radius[i];
      const strength = clamp(1 - r / 260, 0, 1);
      raw[i] = Math.sign(this.curv[i]) * strength * maxOff;
    }
    const off = smoothCircular(raw, 22, 15);
    for (let i = 0; i < n; i++) {
      this.lineOffset[i] = clamp(off[i], -maxOff, maxOff);
    }
    for (let i = 0; i < n; i++) {
      const w = 9;
      const lx = (idx) => this.px[idx] + this.rx[idx] * this.lineOffset[idx];
      const lz = (idx) => this.pz[idx] + this.rz[idx] * this.lineOffset[idx];
      const a = (i - w + n) % n;
      const b = (i + w) % n;
      const k = mengerCurvature(lx(a), lz(a), lx(i), lz(i), lx(b), lz(b));
      const ox = lx(b) - lx(a);
      const oz = lz(b) - lz(a);
      const side = Math.sign(ox * this.rx[i] + oz * this.rz[i]) || 1;
      this.lineCurv[i] = side * k;
    }
  }

  buildSpeedLimits() {
    const n = this.n;
    // Below what the tyres can actually hold (~14 m/s^2), so the limit line leaves room for
    // a small mistake instead of putting every car on the friction circle.
    const latAccel = 11.0;
    const topSpeed = 72;
    const brake = 9.2;
    const accel = 6.4;
    const v = new Float64Array(n);
    for (let i = 0; i < n; i++) {
      const k = Math.max(Math.abs(this.lineCurv[i]), 1e-5);
      v[i] = clamp(Math.sqrt(latAccel / k), 12, topSpeed);
    }
    for (let pass = 0; pass < 3; pass++) {
      for (let step = 1; step < n; step++) {
        const i = (n - step) % n;
        const j = (i + 1) % n;
        v[i] = Math.min(v[i], Math.sqrt(v[j] * v[j] + 2 * brake * this.ds));
      }
      for (let i = 1; i < n; i++) {
        const j = (i - 1 + n) % n;
        v[i] = Math.min(v[i], Math.sqrt(v[j] * v[j] + 2 * accel * this.ds));
      }
      // keep the finish straight honest after wrap-around propagation
      v[0] = Math.min(v[0], v[n - 1] + 0.001);
    }
    this.speedLimit.set(v);
    // Mean speed of a perfect run along the limit curve: the yardstick gaps are quoted against.
    let lapSec = 0;
    for (let i = 0; i < n; i++) lapSec += this.ds / v[i];
    this.idealPace = this.length / lapSec;
  }

  computeBounds() {
    let minX = Infinity, maxX = -Infinity, minZ = Infinity, maxZ = -Infinity;
    for (let i = 0; i < this.n; i++) {
      minX = Math.min(minX, this.px[i]);
      maxX = Math.max(maxX, this.px[i]);
      minZ = Math.min(minZ, this.pz[i]);
      maxZ = Math.max(maxZ, this.pz[i]);
    }
    return { minX, maxX, minZ, maxZ, cx: (minX + maxX) / 2, cz: (minZ + maxZ) / 2 };
  }

  idx(s) {
    const n = this.n;
    return ((Math.round(s / this.ds) % n) + n) % n;
  }

  /** Interpolated frame at arc length s. */
  at(s, out) {
    const n = this.n;
    const f = (((s / this.ds) % n) + n) % n;
    const i = Math.floor(f) % n;
    const j = (i + 1) % n;
    const t = f - Math.floor(f);
    const o = out || {};
    o.x = lerp(this.px[i], this.px[j], t);
    o.y = lerp(this.py[i], this.py[j], t);
    o.z = lerp(this.pz[i], this.pz[j], t);
    o.tx = lerp(this.tx[i], this.tx[j], t);
    o.tz = lerp(this.tz[i], this.tz[j], t);
    o.rx = lerp(this.rx[i], this.rx[j], t);
    o.rz = lerp(this.rz[i], this.rz[j], t);
    o.speed = lerp(this.speedLimit[i], this.speedLimit[j], t);
    o.radius = Math.min(this.radius[i], this.radius[j]);
    o.index = i;
    return o;
  }

  /** Position on the racing line at arc length s. */
  lineAt(s, out) {
    const f = this.at(s, out);
    f.x += f.rx * this.lineOffset[f.index];
    f.z += f.rz * this.lineOffset[f.index];
    return f;
  }

  /** Local scan around a hint index; keeps progress continuous. */
  nearest(x, z, hint) {
    const n = this.n;
    let bestI = hint == null ? 0 : hint;
    let bestD = Infinity;
    if (hint == null) {
      for (let i = 0; i < n; i += 1) {
        const d = (this.px[i] - x) ** 2 + (this.pz[i] - z) ** 2;
        if (d < bestD) { bestD = d; bestI = i; }
      }
      return bestI;
    }
    const range = 40;
    for (let k = -range; k <= range; k++) {
      const i = (hint + k + n) % n;
      const d = (this.px[i] - x) ** 2 + (this.pz[i] - z) ** 2;
      if (d < bestD) { bestD = d; bestI = i; }
    }
    return bestI;
  }

  /** Full surface query: arc position, lateral offset and height. */
  project(x, z, hint, out) {
    const i = this.nearest(x, z, hint);
    const dx = x - this.px[i];
    const dz = z - this.pz[i];
    const lateral = dx * this.rx[i] + dz * this.rz[i];
    const along = dx * this.tx[i] + dz * this.tz[i];
    const s = (i * this.ds + along + this.length) % this.length;
    /* The nearest node lies ahead of the point half the time and behind it the other half, so the
       segment the height is read from has to follow the sign of the tangential offset. Reading
       forwards from the node whichever way the point fell put every sample half a segment out of
       place, and the height then stepped by the whole change of grade at each node: eighteen
       millimetres every metre against a surface that really moves one. The four probes under the
       tyres turned that into a three-degree roll twitch, which the cockpit camera passed straight to
       the horizon. */
    const back = along < 0;
    const i0 = back ? (i - 1 + this.n) % this.n : i;
    const frac = clamp((along + (back ? this.ds : 0)) / this.ds, 0, 1);
    const p = out || {};
    p.index = i;
    p.s = s;
    p.lateral = lateral;
    p.y = lerp(this.py[i0], this.py[(i0 + 1) % this.n], frac);
    p.radius = this.radius[i];
    p.curv = this.curv[i];
    p.speedLimit = this.speedLimit[i];
    return p;
  }

  heightAt(s) {
    const f = this.at(s);
    return f.y;
  }

  /** Wall face positions used for collisions and meshes. */
  wallLimit() {
    return this.apron;
  }
}
