export const TAU = Math.PI * 2;
export const DEG = Math.PI / 180;

export const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
export const lerp = (a, b, t) => a + (b - a) * t;

export function damp(a, b, rate, dt) {
  return lerp(a, b, 1 - Math.exp(-rate * dt));
}

export function wrapAngle(a) {
  let x = a;
  while (x > Math.PI) x -= TAU;
  while (x < -Math.PI) x += TAU;
  return x;
}

/** Largest road-wheel angle at a given speed. Shared by the player car and the AI so both
 *  normalise steering against the same lock.
 *
 *  A steering wheel is not a cornering-force dial. Past the point where the tyres are already
 *  making everything they can, more wheel only scrubs them sideways and the car stops answering --
 *  which reads as a rack that has gone numb. So the lock is limited to what the tyres could
 *  actually use: the angle that would put the car on the tightest circle this speed allows, plus
 *  the wind-up the front patch needs to make that force. At walking pace the first term is huge
 *  and the mechanical stop decides, so hairpins still get full lock; at speed the first term
 *  vanishes and a few degrees are left, which is how much a real car has at 200 km/h. */
export function maxSteerAngle(phys, speed) {
  // mu * G, the lateral acceleration the tyres can make, from the same grip number vehicle.js uses.
  const latMax = phys.grip * 2.3;
  const geometric = (phys.wb * latMax) / Math.max(64, speed * speed);
  return Math.min(phys.steer * DEG, geometric + 0.18);
}

/** Heading of a track tangent under the car frame convention: forward = (-sin yaw, 0, cos yaw). */
export function tangentToYaw(tx, tz) {
  return Math.atan2(-tx, tz);
}

export function rand(seed) {
  let s = seed >>> 0;
  return () => {
    s = (s * 1664525 + 1013904223) >>> 0;
    return s / 4294967296;
  };
}

export function formatLapTime(ms) {
  if (!isFinite(ms) || ms <= 0) return '--:--.---';
  const m = Math.floor(ms / 60000);
  const s = Math.floor((ms % 60000) / 1000);
  const t = Math.floor(ms % 1000);
  return `${m}:${String(s).padStart(2, '0')}.${String(t).padStart(3, '0')}`;
}

export function formatTotal(ms) {
  if (!isFinite(ms) || ms <= 0) return '0:00.0';
  const m = Math.floor(ms / 60000);
  const s = (ms % 60000) / 1000;
  return `${m}:${s.toFixed(1).padStart(4, '0')}`;
}
