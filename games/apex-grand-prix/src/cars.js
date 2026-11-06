import * as THREE from '../vendor/three.module.js';
import { numberDecalTexture } from './textures.js';
import { buildBody, carLamps, carMaterials, getArtMobile } from './carart.js';
import { prepareCarRendering } from './renderprep.js';
import { buildNordRS } from './models/nord-rs.js';
import { buildAuroraS1 } from './models/aurora-s1.js';
import { buildVeloceGT } from './models/veloce-gt.js';
import { buildKerbsideTurbo } from './models/kerbside-turbo.js';
import { buildTempestX } from './models/tempest-x.js';
import { buildCinderV8 } from './models/cinder-v8.js';
import { buildPinnacleV12 } from './models/pinnacle-v12.js';
import { buildVoltERS } from './models/volt-ers.js';
import { buildStratosR } from './models/stratos-r.js';
import { buildApexGTR } from './models/apex-gt-r.js';
import { attachCockpitLayout } from './cockpit-layout.js';

const KMH = 1 / 3.6;

/** Height of the belt/hood line — the model and the first-person cameras share this. */
export const bodyTopY = (b) => b.wheelR * 0.8 + b.H;

export const CAR_SPECS = [
  {
    id: 'aurora', name: 'Aurora S1', klass: 'Street Hatch', color: 0x67a8e8, accent: 0xffffff,
    body: { L: 4.115, W: 1.79, H: 0.56, nose: 0.72, tail: 0.86, cabin: 0.86, cabinL: 1.9, roof: 'hatch', wheelR: 0.33, track: 1.545, spoiler: true },
    stats: { speed: 52, accel: 55, grip: 74, brake: 72, drift: 62 },
    phys: { top: 178 * KMH, base: 11.2, grip: 6.4, down: 0.00006, brake: 12.5, steer: 49, wb: 2.5, mass: 1.0, drift: 0.55, offroad: 0.55 },
    livery: { crown: 0.028, crownColor: 0xffffff, crownV: [0.30, 0.74], shoulder: 0xf2f4f8, shoulderW: 0.012 },
    blurb: 'Прощает ошибки, цепляется за асфальт, но на прямых пасёт всем.',
  },
  {
    id: 'veloce', name: 'Veloce GT', klass: 'Grand Tourer', color: 0xd8022f, accent: 0xf3f3f3,
    body: { L: 4.64, W: 1.86, H: 0.50, nose: 0.66, tail: 0.9, cabin: 0.8, cabinL: 1.7, roof: 'coupe', wheelR: 0.35, track: 1.58, spoiler: true },
    stats: { speed: 70, accel: 72, grip: 70, brake: 70, drift: 68 },
    phys: { top: 232 * KMH, base: 12.6, grip: 6.2, down: 0.00010, brake: 13.2, steer: 45, wb: 2.7, mass: 1.05, drift: 0.6, offroad: 0.45 },
    livery: { crown: 0.075, crownColor: 0xf3f3f3, stripeEdges: true, crownV: [0.02, 0.98], shoulder: 0xf3f3f3, shoulderW: 0.010 },
    blurb: 'Универсал: быстрый, стабильный, предсказуемый. Хороший первый выбор.',
  },
  {
    id: 'nord', name: 'Nord RS', klass: 'Sport Sedan', color: 0xf2f1ea, accent: 0x1a1a1a,
    body: { L: 4.64, W: 1.86, H: 0.53, nose: 0.7, tail: 0.92, cabin: 0.84, cabinL: 2.0, roof: 'sedan', wheelR: 0.34, track: 1.58, spoiler: true },
    stats: { speed: 66, accel: 64, grip: 86, brake: 82, drift: 58 },
    phys: { top: 218 * KMH, base: 11.8, grip: 7.4, down: 0.00015, brake: 14.4, steer: 44, wb: 2.72, mass: 1.08, drift: 0.5, offroad: 0.5 },
    livery: { lower: 0x1a1a1a, shoulder: 0xf2f1ea, shoulderW: 0.014 },
    blurb: 'Максимальное сцепление и тормоза. Выигрывает там, где повороты.',
  },
  {
    id: 'tempest', name: 'Tempest X', klass: 'Supercar', color: 0xf2b010, accent: 0x1e2328,
    body: { L: 4.62, W: 2.06, H: 0.43, nose: 0.6, tail: 0.94, cabin: 0.76, cabinL: 1.55, roof: 'mid', wheelR: 0.36, track: 1.76, spoiler: true },
    stats: { speed: 84, accel: 88, grip: 66, brake: 68, drift: 74 },
    phys: { top: 258 * KMH, base: 15.4, grip: 5.6, down: 0.00018, brake: 12.8, steer: 46, wb: 2.55, mass: 0.95, drift: 0.72, offroad: 0.35 },
    livery: { crown: 0.024, crownColor: 0x22252b, crownV: [0.26, 0.80], doors: 0.055, doorColor: 0x22252b },
    blurb: 'Дикая тяга, острый нос. Быстр, но не прощает резких движений.',
  },
  {
    id: 'pinnacle', name: 'Pinnacle V12', klass: 'Hypercar', color: 0x14b8a6, accent: 0x0f172a, activeAero: true,
    body: { L: 4.72, W: 1.96, H: 0.40, nose: 0.55, tail: 0.96, cabin: 0.72, cabinL: 1.5, roof: 'low', wheelR: 0.37, track: 1.68, spoiler: true },
    stats: { speed: 97, accel: 95, grip: 58, brake: 62, drift: 80 },
    phys: { top: 285 * KMH, base: 16.8, grip: 5.0, down: 0.00022, brake: 12.2, steer: 48, wb: 2.62, mass: 0.92, drift: 0.8, offroad: 0.28 },
    livery: { crown: 0.034, crownColor: 0x0c2b28, crownV: [0.24, 0.72], shoulder: 0xe8fff9, shoulderW: 0.010 },
    blurb: '285 км/час и мало прижимной силы на медленных участках. Для профи.',
  },
  {
    id: 'kerbside', name: 'Kerbside Turbo', klass: 'Rally Spec', color: 0x8b5cf6, accent: 0x22c55e,
    body: { L: 4.31, W: 1.78, H: 0.56, nose: 0.78, tail: 0.9, cabin: 0.88, cabinL: 1.85, roof: 'hatch', wheelR: 0.38, track: 1.52, spoiler: true },
    stats: { speed: 60, accel: 70, grip: 62, brake: 66, drift: 96 },
    phys: { top: 202 * KMH, base: 12.2, grip: 5.4, down: 0.00008, brake: 11.6, steer: 55, wb: 2.46, mass: 1.0, drift: 0.95, offroad: 0.85 },
    livery: { crown: 0.026, crownColor: 0x22c55e, crownV: [0.28, 0.76], doors: 0.062, doorColor: 0xf2f1ea, shoulder: 0x22c55e, shoulderW: 0.014 },
    blurb: 'Дрейфует по бордюрам и газону, не теряя ход. Медленнее всех на асфальте.',
  },
  {
    id: 'cinder', name: 'Cinder V8', klass: 'Muscle Coupe', color: 0xe85b34, accent: 0x1f2328,
    body: { L: 4.93, W: 1.86, H: 0.59, nose: 0.88, tail: 0.96, cabin: 0.72, cabinL: 1.56, roof: 'coupe', wheelR: 0.37, track: 1.58, spoiler: false },
    stats: { speed: 78, accel: 91, grip: 61, brake: 65, drift: 87 },
    phys: { top: 244 * KMH, base: 15.2, grip: 5.3, down: 0.00009, brake: 12.1, steer: 42, wb: 2.84, mass: 1.22, drift: 0.88, offroad: 0.38 },
    livery: { crown: 0.075, crownColor: 0x241b19, stripeEdges: true, stripeEdgeColor: 0xf2f2f2, crownV: [0.02, 0.98], shoulder: 0xf4d4c7, shoulderW: 0.012 },
    blurb: 'Тяжёлое заднеприводное купе: сильный старт, длинная передача и заметный занос на выходе.',
  },
  {
    id: 'volt', name: 'Volt E-RS', klass: 'Electric AWD', color: 0x69d6c1, accent: 0x0e5f5e, batteryKwh: 82,
    body: { L: 4.48, W: 1.92, H: 0.57, nose: 0.74, tail: 0.9, cabin: 0.9, cabinL: 2.02, roof: 'hatch', wheelR: 0.35, track: 1.64, spoiler: true },
    stats: { speed: 69, accel: 98, grip: 83, brake: 77, drift: 52 },
    phys: { top: 214 * KMH, base: 17.1, grip: 7.0, down: 0.00013, brake: 13.8, steer: 46, wb: 2.78, mass: 1.18, drift: 0.42, offroad: 0.42 },
    livery: { lower: 0x102d35, shoulder: 0x69d6c1, shoulderW: 0.014, doors: 0.035, doorColor: 0xe7fff9 },
    blurb: 'Полный привод и мгновенная тяга с места; тяжёлая батарея помогает держать траекторию, но ограничивает скорость.',
  },
  {
    id: 'stratos', name: 'Stratos R', klass: 'Mid-engine Club Sport', color: 0x7958c8, accent: 0x2e2b42,
    body: { L: 4.09, W: 1.64, H: 0.43, nose: 0.58, tail: 0.94, cabin: 0.7, cabinL: 1.48, roof: 'mid', wheelR: 0.34, track: 1.42, spoiler: true },
    stats: { speed: 73, accel: 77, grip: 94, brake: 91, drift: 60 },
    phys: { top: 224 * KMH, base: 13.6, grip: 8.0, down: 0.00019, brake: 15.8, steer: 51, wb: 2.48, mass: 0.86, drift: 0.49, offroad: 0.3 },
    livery: { crown: 0.055, crownColor: 0xffffff, crownV: [0.08, 0.92], doors: 0.046, doorColor: 0xffffff, shoulder: 0xffffff, shoulderW: 0.014 },
    blurb: 'Лёгкий среднемоторный спорткар: позднее торможение и быстрые связки, но требует точной руки на пределе.',
  },
  {
    id: 'apex-gt', name: 'Apex GT-R', klass: 'Aero Track Special', color: 0xd2dc32, accent: 0x252d20,
    body: { L: 4.56, W: 2.01, H: 0.39, nose: 0.54, tail: 0.98, cabin: 0.74, cabinL: 1.52, roof: 'low', wheelR: 0.36, track: 1.76, spoiler: true },
    stats: { speed: 91, accel: 82, grip: 89, brake: 88, drift: 57 },
    phys: { top: 272 * KMH, base: 14.1, grip: 7.65, down: 0.00027, brake: 15.2, steer: 47, wb: 2.68, mass: 0.98, drift: 0.46, offroad: 0.22 },
    livery: { crown: 0.075, crownColor: 0xf5f7df, stripeEdges: true, stripeEdgeColor: 0x252d20, crownV: [0.02, 0.98], shoulder: 0xf5f7df, shoulderW: 0.012 },
    blurb: 'Прижимная сила и мощные тормоза делают его быстрым в длинных поворотах; на грунте почти не прощает ошибок.',
  },
];

export function specById(id) {
  return CAR_SPECS.find((c) => c.id === id) || CAR_SPECS[0];
}

export function topSpeedKmh(spec) {
  return Math.round(spec.phys.top * 3.6);
}

/**
 * The interior lives in carart.js with the rest of the model, because it is lofted off the same
 * stations as the body panels around it. Only the number roundels, the contact shadow and the
 * root's userData are assembled here.
 */
export function buildCarModel(spec, num, options = {}) {
  const b = spec.body;
  const mats = ['veloce','kerbside','tempest','cinder','pinnacle','volt','stratos','apex-gt'].includes(spec.id) ? carLamps() : carMaterials(spec);

  const art = spec.id === 'nord' ? buildNordRS(spec, mats, options)
    : spec.id === 'aurora' ? buildAuroraS1(spec, mats, {...options,number:num})
    : spec.id === 'veloce' ? buildVeloceGT(spec, mats, {...options,number:num})
    : spec.id === 'kerbside' ? buildKerbsideTurbo(spec, mats, {...options,number:num})
    : spec.id === 'tempest' ? buildTempestX(spec, mats, {...options,number:num})
    : spec.id === 'cinder' ? buildCinderV8(spec, mats, {...options,number:num})
    : spec.id === 'pinnacle' ? buildPinnacleV12(spec, mats, {...options,number:num})
    : spec.id === 'volt' ? buildVoltERS(spec, mats, {...options,number:num})
    : spec.id === 'stratos' ? buildStratosR(spec, mats, {...options,number:num})
    : spec.id === 'apex-gt' ? buildApexGTR(spec, mats, {...options,number:num})
    : buildBody(spec, mats, options);
  const g = art.group;
  g.name = `car-${spec.id}`;
  // everything bolted to the chassis goes in the shell so it leans with the body; anything that
  // belongs to the road (the shadow) stays on the root
  const shell = art.shell;

  if (num && !art.handlesNumberDecals) {
    const decalMat = new THREE.MeshBasicMaterial({
      map: numberDecalTexture(num, '#' + spec.accent.toString(16).padStart(6, '0')), transparent: true,
      side: ['veloce','nord'].includes(spec.id) ? THREE.FrontSide : THREE.DoubleSide, depthWrite: false, forceSinglePass: true,
    });
    for (const s of [1, -1]) {
      const d = new THREE.Mesh(new THREE.PlaneGeometry(0.5, 0.5), decalMat);
      d.position.set(s * (b.W / 2 + 0.016), bodyTopY(b) * 0.62, b.L * 0.03);
      d.rotation.y = s * Math.PI / 2;
      shell.add(d);
    }
  }

  g.userData = {
    wheels: art.wheels, shell, cockpit: art.cabin, greenhouse: art.greenhouse, visualLOD: art.visualLOD,
    mirrorSurfaces: art.mirrorSurfaces || [], cockpitLayout:attachCockpitLayout(spec,art),
    paint: mats.paint, spec, shellY: art.shellY, eye: art.cabin.userData.eye,
    cockpitMirror: art.cabin.userData.cockpitMirror,
    // The rear lamp materials belong to this car instance. The physics step can therefore drive
    // brake and reverse illumination without touching any other car's finish or adding lights.
    lamps: { tailEmitter: mats.tailEmitter, tailLens: mats.redlight, reverseLens: mats.reverseLens },
    auxLights: art.auxLights, activeWing: art.activeWing, farSilhouette: art.farSilhouette,
    headliner: art.cabin.userData.headliner,
    headerRail: art.cabin.userData.headerRail,
    pillars: art.cabin.userData.pillars,
    driver: art.cabin.userData.driver,
    driverBody: art.cabin.userData.driverBody,
    driverArms: art.cabin.userData.driverArms,
    driverHands: art.cabin.userData.driverHands,
    exteriorMirrors: art.exteriorMirrors,
    roofPanel: art.roofPanel,
    fullSkinLayer: art.cabin.userData.fullSkinLayer,
    cockpitSkinLayer: art.cabin.userData.cockpitSkinLayer,
    cockpitDisplay: art.cabin.userData.cockpitDisplay,
  };
  return prepareCarRendering(g, { batchShadows: !getArtMobile() });
}

export const AI_LIVERY = [
  { color: 0x1f6feb, accent: 0xffffff, id: 'veloce' },
  { color: 0xf59e0b, accent: 0x22252b, id: 'nord' },
  { color: 0x10b981, accent: 0x0c2b28, id: 'aurora' },
  { color: 0xec4899, accent: 0x191919, id: 'tempest' },
  { color: 0x64748b, accent: 0xf2f1ea, id: 'pinnacle' },
  { color: 0xa349ff, accent: 0x22c55e, id: 'kerbside' },
  { color: 0xe85b34, accent: 0x1f2328, id: 'cinder' },
  { color: 0x69d6c1, accent: 0x0e5f5e, batteryKwh: 82, id: 'volt' },
  { color: 0x7958c8, accent: 0x2e2b42, id: 'stratos' },
  { color: 0xc5d246, accent: 0x252d20, id: 'apex-gt' },
];

