const clamp01 = value => Math.max(0, Math.min(1, value));
const AUXILIARY_W = 620;
const DRIVE_EFFICIENCY = .89;
const REGEN_EFFICIENCY = .74;
const REGEN_LIMIT_W = 145000;

export function createElectricState(capacityKwh) {
  const capacityJ = capacityKwh * 3600000;
  return { capacityJ, energyJ:capacityJ, soc:1, packC:29, limitKw:0, driveKw:0, regenKw:0 };
}

export function electricDemand(ev, motor, speed, throttle, brake, setup, networkStock) {
  const heat = 1 - .65 * clamp01((ev.packC - 53) / 17);
  const charge = clamp01(ev.soc / .085);
  const limit = networkStock ? 1 : Math.min(heat, charge);
  const nominalW = motor.peakTorque * .42 * motor.redline * Math.PI / 30 * motor.ecu * motor.efficiency;
  ev.limitKw = nominalW * limit / (DRIVE_EFFICIENCY * 1000);
  const pedal = throttle ** (100 / (setup.pedalMap ?? 100));
  const strength = (setup.regen ?? 60) / 100;
  const accepts = clamp01((1-ev.soc)/.004) * (1 - clamp01((ev.packC-50)/18));
  const fade = clamp01((speed-1.8)/5.5);
  const forceCap = Math.min(3000, REGEN_LIMIT_W * accepts / (REGEN_EFFICIENCY * Math.max(2,speed)));
  const lift = networkStock ? 0 : forceCap / motor.mass * .62 * strength * (1-clamp01(throttle/.10)) * fade;
  const braking = Math.max(brake, lift);
  const regen = throttle > .10 ? 0 : Math.min(braking, forceCap / motor.mass * strength * fade);
  return { limit, pedal, braking, regen };
}

export function stepElectricEnergy(ev, mass, driveA, regenA, frontA, rearA, v0, v1, dt) {
  const speed = Math.abs((v0+v1)*.5);
  const contactPower = mass * (frontA + rearA) * Math.sign(v0) * speed;
  const tractionW = driveA * v0 >= 0 ? Math.min(Math.abs(driveA)*mass*speed,Math.max(0,contactPower)) : 0;
  // Use realised braking work and bound it by the actual drop in longitudinal kinetic energy.
  const removedJ = Math.max(0,.5*mass*(v0*v0-v1*v1));
  const brakeW = Math.min(regenA*mass*speed,Math.max(0,-contactPower),removedJ/dt);
  const drawW = tractionW/DRIVE_EFFICIENCY + AUXILIARY_W;
  const recoverW = Math.min(brakeW*REGEN_EFFICIENCY, REGEN_LIMIT_W, (ev.capacityJ-ev.energyJ)/dt);
  ev.energyJ = Math.max(0,Math.min(ev.capacityJ,ev.energyJ+(recoverW-drawW)*dt));
  ev.soc = ev.energyJ / ev.capacityJ;
  ev.driveKw += drawW*dt/1000;
  ev.regenKw += recoverW*dt/1000;
  const heatW = drawW - tractionW + brakeW - recoverW;
  ev.packC += (heatW*.44 - (ev.packC-24)*(55+speed*3.2)) * dt / 385000;
}
