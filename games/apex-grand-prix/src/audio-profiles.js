/** Each car has its own engine layout, harmonic signature, intake and exhaust resonances. */
const PROFILES = {
  aurora: {
    layout: 'turbo-inline-four', cyl: 4, idle: 900, redline: 7300,
    sampleGain: 1.08, sub: 0.32, bump: 205, grit: 0.2, lope: 0.34,
    intakeHz: 1420, intakeSweep: 1720, intakeGain: 0.32, pipeHz: 720, pipeSweep: 1480,
    whistleHz: 2600, whistleSweep: 400, whistleGain: 0.004, bovHz: 3600,
    spoolIn: 0.18, spoolOut: 0.2, crackle: 0.25, shift: 0.82, shiftHz: 1420,
  },
  veloce: {
    layout: 'turbo-inline-six-gt', cyl: 6, idle: 720, redline: 6900,
    sampleGain: 1.18, sub: 0.96, bump: 118, grit: 0.28, lope: 1.12,
    intakeHz: 840, intakeSweep: 900, intakeGain: 0.2, pipeHz: 390, pipeSweep: 920,
    whistleHz: 2150, whistleSweep: 420, whistleGain: 0.003, bovHz: 3200,
    spoolIn: 0.16, spoolOut: 0.18, crackle: 0.3, shift: 1.08, shiftHz: 980,
  },
  nord: {
    layout: 'turbo-inline-six', cyl: 6, idle: 780, redline: 6800,
    sampleGain: 1.02, sub: 0.48, bump: 170, grit: 0.16, lope: 0.28,
    intakeHz: 1840, intakeSweep: 2460, intakeGain: 0.72, pipeHz: 780, pipeSweep: 1680,
    whistleHz: 2800, whistleSweep: 2400, whistleGain: 0.016, bovHz: 4300,
    spoolIn: 0.34, spoolOut: 0.3, crackle: 0.44, shift: 0.9, shiftHz: 1680,
  },
  tempest: {
    layout: 'naturally-aspirated-v8', cyl: 8, idle: 850, redline: 8600,
    sampleGain: 1.18, sub: 0.48, bump: 230, grit: 0.24, lope: 0.26,
    intakeHz: 1960, intakeSweep: 2900, intakeGain: 0.4, pipeHz: 1060, pipeSweep: 2380,
    whistleHz: 3050, whistleSweep: 600, whistleGain: 0.003, bovHz: 3800,
    spoolIn: 0.14, spoolOut: 0.16, crackle: 0.38, shift: 0.9, shiftHz: 2040,
  },
  pinnacle: {
    layout: 'naturally-aspirated-v12', cyl: 12, idle: 900, redline: 9000,
    sampleGain: 1.22, sub: 0.4, bump: 252, grit: 0.19, lope: 0.18,
    intakeHz: 2240, intakeSweep: 3100, intakeGain: 0.46, pipeHz: 1240, pipeSweep: 2700,
    whistleHz: 3400, whistleSweep: 650, whistleGain: 0.003, bovHz: 3900,
    spoolIn: 0.12, spoolOut: 0.14, crackle: 0.22, shift: 0.82, shiftHz: 2280,
  },
  kerbside: {
    layout: 'rally-turbo-four', cyl: 4, idle: 1120, redline: 8000,
    sampleGain: 1.2, sub: 0.78, bump: 146, grit: 0.36, lope: 0.9,
    intakeHz: 1240, intakeSweep: 2260, intakeGain: 0.9, pipeHz: 610, pipeSweep: 1260,
    whistleHz: 2380, whistleSweep: 3000, whistleGain: 0.02, bovHz: 4700,
    spoolIn: 0.2, spoolOut: 0.33, crackle: 0.9, shift: 1.18, shiftHz: 1250,
  },
};

// Profiles that inherit a base engine must be added after the base object exists. Keeping them
// inside its initializer hits the temporal dead zone for PROFILES in native ES modules.
Object.assign(PROFILES, {
  cinder: {
    layout: 'cross-plane-v8-muscle', cyl: 8, idle: 650, redline: 6400,
    sampleGain: 1.24, sub: 1.08, bump: 104, grit: 0.32, lope: 1.3,
    intakeHz: 740, intakeSweep: 820, intakeGain: .24, pipeHz: 360, pipeSweep: 850,
    whistleHz: 2150, whistleSweep: 420, whistleGain: 0, bovHz: 3200,
    spoolIn: .16, spoolOut: .18, crackle: .42, shift: .99, shiftHz: 930,
  },
  volt: {
    ...PROFILES.aurora, layout: 'electric-awd', cyl: 0, idle: 0, redline: 9800,
    sampleGain: 0.32, sub: 0.12, bump: 360, grit: 0.04, lope: 0,
    intakeHz: 470, intakeSweep: 2300, intakeGain: 0.18, pipeHz: 1350, pipeSweep: 2800,
    whistleHz: 1750, whistleSweep: 3600, whistleGain: 0.009, crackle: 0.02,
  },
  stratos: {
    layout: 'mid-engine-inline-six', cyl: 6, idle: 1000, redline: 8800,
    sampleGain: 1.14, sub: .35, bump: 238, grit: .18, lope: .12,
    intakeHz: 2100, intakeSweep: 3200, intakeGain: .60, pipeHz: 1120, pipeSweep: 2520,
    whistleHz: 3050, whistleSweep: 600, whistleGain: 0, bovHz: 3800,
    spoolIn: .14, spoolOut: .16, crackle: .24, shift: .88, shiftHz: 1920,
  },
  'apex-gt': {
    layout: 'twin-turbo-v8-aero', cyl: 8, idle: 780, redline: 8200,
    sampleGain: 1.18, sub: .58, bump: 210, grit: .27, lope: .35,
    intakeHz: 1680, intakeSweep: 2680, intakeGain: .58, pipeHz: 920, pipeSweep: 2180,
    whistleHz: 3000, whistleSweep: 2450, whistleGain: .017, bovHz: 3550,
    spoolIn: .16, spoolOut: .24, crackle: .36, shift: .94, shiftHz: 1730,
  },
});

// Optional calibrated recordings use ordered RPM anchors for both power and coast.
// With no anchors, the available CC0 field clip supplies texture only.
export const ENGINE_RECORDINGS = {
  aurora: { texture: 'assets/audio/engines/aurora.wav' },
  veloce: { texture: 'assets/audio/engines/veloce.wav' },
  nord: { texture: 'assets/audio/engines/nord.wav' },
  tempest: { texture: 'assets/audio/engines/tempest.wav' },
  pinnacle: { texture: 'assets/audio/engines/pinnacle.wav' },
  kerbside: { texture: 'assets/audio/engines/kerbside.wav' },
};

export function recordingsFor(id, rpm, load, out) {
  const bank = ENGINE_RECORDINGS[id];
  for (let i = 0; i < 4; i++) { out[i].clip = null; out[i].gain = 0; }
  if (!bank) return out;
  for (let i = 0; i < 2; i++) {
    const list = i === 0 ? bank.coast : bank.power;
    if (!list?.length) continue;
    const blend = i === 0 ? Math.sqrt(1 - load) : Math.sqrt(load);
    let index = list.findIndex(clip => clip.rpm >= rpm);
    if (index < 0) index = list.length - 1;
    const hi = list[index], lo = list[Math.max(0, index - 1)];
    const u = hi === lo ? 1 : Math.max(0, Math.min(1, (rpm - lo.rpm) / (hi.rpm - lo.rpm)));
    out[i * 2].clip = lo;
    out[i * 2].gain = blend * Math.sqrt(1 - u);
    out[i * 2 + 1].clip = hi;
    out[i * 2 + 1].gain = blend * Math.sqrt(u);
  }
  return out;
}

// Exhaust bank pulse weights over a complete four-stroke cycle, in firing order.
// Companion values describe acoustic geometry and transmission hardware.
const identities = {
  aurora:   [[1,.84,.96,.88],                       .22, 2900,  .80, .75,  .38, 'road'],
  veloce:   [[1,.74,.92,.79,1,.81],                  .45, 2350,  .92, .82,  .48, 'road'],
  nord:     [[1,.86,.98,.85,.94,.90],                .76, 2050,  .74, .87,  .62, 'road'],
  kerbside: [[1,.63,1,.78],                         1.00, 3450,  .91, .98,  .87, 'rally'],
  tempest:  [[1,.81,1,.91,.83,1,.90,.94],            0,   3300, -.53, .80,  .78, 'sequential'],
  cinder:   [[1,.50,.91,1,.73,1,.52,.90],           0,   2480, 1.10, .91,  .38, 'road'],
  pinnacle: [[1,.92,1,.90,1,.94,1,.93,1,.92,1,.94], 0,   4100, -.65, .93,  .94, 'sequential'],
  volt:     [[],                                   0,   2050,  .30, .77,  .40, 'reduction'],
  stratos:  [[1,.92,.74,1,.91,.78],                 0,   3950, -.62, .98,  .69, 'road'],
  'apex-gt':[[1,.74,.94,1,.76,.94,.81,.94],          .62, 3800, -.50, .97, 1.00, 'sequential'],
};

const exhaustPositions = { cinder: -2.39, pinnacle: -2.36, stratos: -2.04, 'apex-gt': -2.27 };
for (const [id, profile] of Object.entries(PROFILES)) {
  const [pulses, turbo, cabin, motorZ, transfer, whine, gearbox] = identities[id];
  Object.assign(profile, { pulses, turbo, cabin, motorZ, transfer, whine, gearbox,
    electric: id === 'volt', exhaustZ: exhaustPositions[id] ?? -1.65 });
}

export function engineProfile(spec) {
  return Object.hasOwn(PROFILES, spec?.id) ? PROFILES[spec.id] : PROFILES.aurora;
}

