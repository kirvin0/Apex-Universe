import { CAR_SPECS, specById } from './cars.js';
import { factorySetup, forecast } from './tuning.js';
import { eventRegulation, inspect } from './motorsport.js';

export const TECHNICAL_CLASSES = [
  { id: 'C', name: 'Class C', maxRating: 650 },
  { id: 'B', name: 'Class B', maxRating: 725 },
  { id: 'A', name: 'Class A', maxRating: 805 },
  { id: 'S', name: 'Class S', maxRating: 850 },
  { id: 'X', name: 'Class X', maxRating: 1000 },
];

const clamp = (value, min, max) => Math.max(min, Math.min(max, value));
const ratingCache = new Map();

/**
 * Deterministic, transparent 0–1000 estimate from the same published vehicle and setup data used
 * by the simulation. It is a rules rating, not a claim of measured lap-time equivalence.
 */
export function performanceRating(spec, setup) {
  if (!spec?.stats || !spec?.phys) return 0;
  const safeSetup = setup || factorySetup(spec);
  const key = JSON.stringify([spec.id, spec.stats, spec.phys, safeSetup.values, safeSetup.installed, safeSetup.components]);
  if (ratingCache.has(key)) return ratingCache.get(key);

  const stats = spec.stats;
  const predicted = forecast(spec, safeSetup);
  const topSpeed = clamp(predicted.topKmh / 2.85, 0, 100);
  const powerWeight = clamp((predicted.powerWeight - 40) / 2.2, 0, 100);
  const aero = clamp((Number(spec.phys.down) || 0) / 0.00027 * 100, 0, 100);
  const mass = clamp((1.25 - predicted.mass / 1180) / 0.45 * 100, 0, 100);
  // Contact support is useful over uneven track rather than extra smooth-road tyre grip. Weight
  // that limited benefit at 15% of the damper support gain, using the actual installed hardware.
  const grip = clamp(stats.grip * (1 + .15 * (predicted.model.effects.damperSupport - 1)), 0, 100);
  const score =
    0.22 * clamp(stats.accel, 0, 100) +
    0.20 * clamp(stats.speed, 0, 100) +
    0.20 * grip +
    0.14 * clamp(stats.brake, 0, 100) +
    0.10 * topSpeed +
    0.07 * powerWeight +
    0.04 * aero +
    0.03 * mass;
  const rating = Math.round(clamp(score * 10, 0, 1000));
  if (ratingCache.size > 256) ratingCache.clear();
  ratingCache.set(key, rating);
  return rating;
}
export function technicalClass(rating) {
  return TECHNICAL_CLASSES.find((item) => rating <= item.maxRating)?.id || 'X';
}

export function vehicleClassification(spec, setup) {
  const rating = performanceRating(spec, setup);
  return { rating, classId: technicalClass(rating), label: `Class ${technicalClass(rating)}` };
}

/** The same check is used by the event card, garage and final race-entry gate. */
export function inspectLeagueEntry(spec, setup, purchased, event) {
  const baseRule = eventRegulation(event);
  const rule = event?.maxUpgrade === undefined
    ? baseRule
    : { ...baseRule, maxUpgrade: Math.min(baseRule.maxUpgrade, event.maxUpgrade) };
  const baseInspection = inspect(spec, setup, purchased, rule);
  const vehicle = vehicleClassification(spec, setup);
  const checks = [...baseInspection.checks];
  if (Array.isArray(event?.allowedClasses)) {
    checks.push({
      name: 'Спортивный класс',
      ok: event.allowedClasses.includes(vehicle.classId),
      detail: `${vehicle.label} · допуск: ${event.allowedClasses.map((id) => `Class ${id}`).join(' / ')}.`,
      section: 'overview',
    });
  }
  if (event?.monocupCar) {
    const requiredCar = specById(event.monocupCar);
    checks.push({
      name: 'Монокубок',
      ok: spec.id === event.monocupCar,
      detail: `Для этой серии нужен стандартный ${requiredCar.name}.`,
      section: 'overview',
    });
  }
  if (Number.isFinite(event?.maxRating)) {
    checks.push({
      name: 'Performance Rating',
      ok: vehicle.rating <= event.maxRating,
      detail: `${vehicle.rating} / ${event.maxRating} PR. Снижение рейтинга должно быть связано с фактической конфигурацией машины.`,
      section: 'overview',
    });
  }
  return { ...baseInspection, ok: checks.every((check) => check.ok), checks, ...vehicle };
}

export function entryReasons(inspection) {
  return inspection.checks.filter((check) => !check.ok).map((check) => `${check.name}: ${check.detail}`);
}

/** Stock legal cars for AI fields; monocup fields use one common model. */
export function eligibleRoster(event, specs = CAR_SPECS) {
  if (event?.monocupCar) return [specById(event.monocupCar)];
  return specs.filter((spec) => {
    const setup = factorySetup(spec);
    const vehicle = vehicleClassification(spec, setup);
    return !Array.isArray(event?.allowedClasses) || event.allowedClasses.includes(vehicle.classId);
  });
}
