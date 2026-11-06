export const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
export const lerp = (a, b, k) => a + (b - a) * k;
const parameterTargets = new WeakMap();
export function automate(parameter, value, time, smoothing) {
  if (!Number.isFinite(value)) return;
  const previous = parameterTargets.get(parameter);
  if (previous !== undefined && Math.abs(previous - value) < Math.max(0.00001, Math.abs(value) * 0.00015)) return;
  // Keep the automation timeline bounded while holding the actual envelope value at each update.
  if (parameter.cancelAndHoldAtTime) parameter.cancelAndHoldAtTime(time);
  else { parameter.cancelScheduledValues(time);parameter.setValueAtTime(parameter.value, time); }
  parameter.setTargetAtTime(value, time, smoothing);
  parameterTargets.set(parameter, value);
}

