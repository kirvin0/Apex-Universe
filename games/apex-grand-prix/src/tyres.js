const clamp01 = value => Math.max(0, Math.min(1, value));

/** Shared physical trigger for tyre sound and rubber: steering alone is not a skid. */
export function tyreSlipLevels(car, out = {}) {
  const moving = clamp01((Math.abs(car.speed || 0) - 1.5) / 8);
  const asphalt = 1 - clamp01((car.offTrack || 0) * 2.5);
  const frontAngle = Math.abs(car.afRel ?? 0);
  const rearAngle = Math.abs(car.arRel ?? car.slipRear ?? car.slip ?? 0);
  const front = Math.max((frontAngle - .075) / .21, (Math.abs(car.kapF || 0) - .13) / .42);
  const rear = Math.max((rearAngle - .085) / .25, (Math.abs(car.kapR || 0) - .14) / .48,
    (car.drifting || 0) * .96);
  out.front = clamp01(front) * moving * asphalt;
  out.rear = clamp01(rear) * moving * asphalt;
  return out;
}
