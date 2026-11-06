// Degrees at the physical hinge. A driver can restrict the adaptive excursion in the workshop.
const saturate = value => Math.max(0, Math.min(1, value));

export function wingDragFactor(angle) {
  return 1 + (angle - 10) * .008 + (angle * angle - 100) * .00025;
}

export function adaptiveWingAngle(base, authority, current, speed, steer, brake, dt) {
  const fast = saturate((speed - 23) / 29);
  const corner = saturate(Math.abs(steer) / .13);
  const braking = saturate((brake - .35) / .60);
  const adjustment = fast * (-2.5 * (1 - corner) + 3 * corner + 5.5 * braking);
  const target = 20 * saturate((base + adjustment * authority / 100) / 20);
  return current + (target - current) * (1 - Math.exp(-4.2 * dt));
}
