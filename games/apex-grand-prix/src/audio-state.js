import { clamp } from './audio-param.js';
import { torqueAt } from './tuning.js';

export const AUDIO_BUSES = {
  engineVolume: 'Двигатель', rivalVolume: 'Соперники', gearboxVolume: 'Трансмиссия',
  roadVolume: 'Шины и дорога', impactVolume: 'Удары', ambientVolume: 'Окружение',
  uiVolume: 'Интерфейс',
};

export const AUDIO_QUALITY = { low: 1, medium: 2, high: 4, auto: 4 };
const PRESETS = {
  standard: {},
  competitive: { engineVolume: .84, rivalVolume: 1, gearboxVolume: 1, roadVolume: 1, ambientVolume: .42 },
  cinema: { engineVolume: 1, rivalVolume: 1, impactVolume: 1, ambientVolume: 1, uiVolume: .74 },
};

export function audioSettings(s = {}) {
  const result = {
    audioQuality: Object.hasOwn(AUDIO_QUALITY, s.audioQuality) ? s.audioQuality : 'auto',
    audioOutput: ['headphones', 'speakers', 'mono'].includes(s.audioOutput) ? s.audioOutput : 'speakers',
    audioRange: s.audioRange === 'night' ? 'night' : 'full',
    audioPreset: Object.hasOwn(PRESETS, s.audioPreset) ? s.audioPreset : 'standard',
    audioDiagnostics: s.audioDiagnostics === true,
  };
  for (const key of Object.keys(AUDIO_BUSES)) result[key] = Number.isFinite(s[key]) ? clamp(s[key], 0, 1) : 1;
  return result;
}

export function mixLevel(settings, key) {
  return settings[key] * (PRESETS[settings.audioPreset][key] ?? 1);
}

export function engineState(car, profile, out) {
  const motor = car.powertrain;
  const idle = motor?.idle ?? profile.idle;
  const redline = motor?.redline ?? profile.redline;
  const rev = clamp(car.rpm || 0, 0, 1.05);
  const throttle = clamp(car.throttle || 0, 0, 1);
  const cut = clamp(car.powerCut ?? 1, 0, 1);
  const rpm = idle + rev * (redline - idle);
  const wheelSpeed = car.drivenWheelSpeed ?? Math.abs(car.speed || 0);
  const electric = profile.electric;
  const naturalCoast = wheelSpeed > 2 && throttle < .12 ? (1 - throttle / .12) * Math.min(rev * 1.7, 1) : 0;
  const coast = electric && car.electric ? clamp(car.electric.regenKw / 85, 0, 1) : naturalCoast;
  const normalizedTorque = motor ? torqueAt(motor, rpm) / motor.peakTorque : .65 + rev * .3;
  const effort = electric && car.electric?.effort !== undefined ? car.electric.effort : throttle * normalizedTorque * cut;
  // The existing gearbox models a torque interruption, not an analogue clutch pedal.
  const engagement = car.audioFreeRev ? 0 : car.shiftFlash > 0 ? cut : 1;
  const coupled = engagement * clamp(wheelSpeed / 9, 0, 1);
  const load = clamp(effort * (.23 + .77 * coupled) + coast * .09, 0, 1);

  out.rpm = rpm;
  out.rev = rev;
  out.load = load;
  out.throttle = throttle;
  out.coast = coast;
  out.effort = effort;
  out.engagement = engagement;
  out.torque = motor ? effort * motor.peakTorque : 0;
  out.wheelSpeed = wheelSpeed;
  out.meshHz = wheelSpeed * (motor?.final ?? 3.5) * 18 / (2 * Math.PI * (motor?.radius ?? .33));
  out.boost = electric ? 0 : profile.turbo * clamp(rev * .54 + load * .82 - .25, 0, 1);
  return out;
}

const RUNOFF = { park: 'гравий', drag: 'гравий', mountain: 'гравий', harbor: 'портовый отсев' };
export function contactMix(car, out) {
  const track = car.track;
  out.road = out.kerb = out.runoff = out.left = out.right = 0;
  out.material = RUNOFF[track?.theme] || 'грунт';
  out.rough = track?.theme === 'mountain' ? 1 : track?.theme === 'harbor' ? .54 : .18;
  if (!track || !car.surface || !car.forward || !car.right) {
    out.runoff = clamp(car.offTrack || 0, 0, 1);
    out.road = 1 - out.runoff;
    return out;
  }
  const body = car.spec.body;
  const i = car.surface.index;
  const nx = track.rx[i], nz = track.rz[i];
  const side = (car.right.x * nx + car.right.z * nz) * (body.track || 1.55) / 2;
  const axle = (car.forward.x * nx + car.forward.z * nz) * car.phys.wb / 2;
  const y = car.surface.lateral;
  let total = 0;
  let grass = 0;
  for (let n = 0; n < 4; n++) {
    const left = n % 2 === 0;
    const front = n < 2;
    const lateral = Math.abs(y + (left ? -side : side) + (front ? axle : -axle));
    const weight = car.contact?.[front ? 0 : 1] ?? 1;
    const off = clamp((lateral - track.halfWidth + .08) / .16, 0, 1);
    const kerb = (track.radius[i] <= 250 ? off : 0) * clamp((track.halfWidth + track.kerbWidth + .08 - lateral) / .16, 0, 1);
    if (lateral > track.apron && (track.theme === 'park' || track.theme === 'drag')) grass += weight;
    total += weight;
    out.road += (1 - off) * weight;
    out.kerb += kerb * weight;
    out.runoff += (off - kerb) * weight;
    if (left) out.left += kerb * weight;
    else out.right += kerb * weight;
  }
  if (grass > out.runoff * .5) out.material = 'трава';
  const scale = 1 / Math.max(.01, total);
  out.road *= scale;
  out.kerb *= scale;
  out.runoff *= scale;
  out.left *= scale;
  out.right *= scale;
  return out;
}
