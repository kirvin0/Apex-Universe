import * as THREE from '../vendor/three.module.js';
import { clamp, lerp, wrapAngle, maxSteerAngle, tangentToYaw } from './utils.js';
import { buildCarModel } from './cars.js';
import { factorySetup, drivetrain, rpmAt, wheelForce, COMPOUNDS } from './tuning.js';

import { createElectricState, electricDemand, stepElectricEnergy } from './electric-drive.js';
import { adaptiveWingAngle, wingDragFactor } from './active-aero.js';
import { createThermalState, stepThermal } from './engineering.js';

const G = 9.81;
/** Height of the centre of mass. Sets how hard weight moves fore and aft under the pedals,
 *  which is why the front tyres do the stopping and the rear tyres do the sliding. */
const CG_H = 0.45;

/** Stability control. How hard it twists the car back per radian/s of rotation nobody asked for,
 *  the most it may twist, and the fraction of the tyres' sideways limit it will let the driver aim
 *  at before it starts holding the car back. */
const ESP_GAIN = 26;
const ESP_MAX = 9;
const ESP_LAT = 0.85;

/** The handbrake. What slide it asks the rear wheels for, as a slip ratio -- a wheel locked flat is
 *  -1, and one still able to steer is a good deal short of that -- and how fast it walks them there. */
const HB_SLIP = 0.3;
const HB_RATE = 22;

/** Sideslip, in radians, past which a slide has stopped being a slide. The biggest angle a driver
 *  holds anywhere in this game is a good third below it, so nothing that is being driven reaches it;
 *  what does is a car coming round faster than the road is holding it, which is the definition of a
 *  spin, and the one thing that should never be allowed to run its course. */
const SPIN_BETA = 0.66;

/** Curve steepness factor of one shape: the normalised slip at which that curve peaks. */
const bnOf = (shape) => Math.tan(Math.PI / (2 * shape));

/** One contact patch. `alpha` is how far the wheel points away from the road it is rolling over,
 *  `kappa` how far it is spinning or locked against that road; together they are a single slip
 *  vector, and the patch answers with a single force vector aimed back along it, of the curve's
 *  magnitude at the vector's length. That one sentence is the whole of tyre behaviour here: spend
 *  the circle on power and the cornering is what gives way, so a spinning wheel pulls the car and
 *  barely steers it, a locked wheel drags and barely steers it, and a wheel rolling freely corners
 *  with everything it has. Past the peak the magnitude settles at the sliding value a real patch
 *  keeps, which is why a slide is still a steerable state instead of a fall. */
function patchForce(peak, k, shape, alpha, kappa, kapP, out) {
  const bn = bnOf(shape);
  const nx = Math.abs(kappa) / kapP;
  const ny = (Math.abs(alpha) * k) / (shape * bn);
  const n = Math.hypot(nx, ny);
  if (n < 1e-5) {
    out[0] = 0;
    out[1] = 0;
    return out;
  }
  const m = peak * Math.sin(shape * Math.atan(bn * n));
  out[0] = (m * nx / n) * Math.sign(kappa);
  out[1] = (m * ny / n) * Math.sign(alpha);
  return out;
}

export class Vehicle {
  constructor(spec, track, { num = 0, isPlayer = false, livery, detail = isPlayer ? 'full' : 'reduced' } = {}) {
    this.spec = spec;
    this.phys = spec.phys;
    this.setup = spec.setup || factorySetup(spec);
    this.powertrain = drivetrain(spec, this.setup);
    this.thermal = createThermalState(spec);
    this.thermalInput = {rpmFraction:0,throttle:0,speedKmh:0,brake:0,slip:0,roadLoad:0,ambient:25};
    this.wingAngle = this.setup.values.wing ?? 10;
    this.electric = spec.batteryKwh ? createElectricState(spec.batteryKwh) : null;
    this.tyreTemp = [65,65]; this.tyreWear = [0,0]; this.contact = [1,1];
    this.roadVelocity=0; this.lastRoadY=0;
    this.track = track;
    this.isPlayer = isPlayer;
    this.num = num;
    this.color = livery?.color ?? spec.color;

    this.pos = new THREE.Vector3();
    this.yaw = 0;
    this.vx = 0;
    this.vz = 0;
    this.omega = 0;
    this.steer = 0;
    this.steerInput = 0;
    this.throttle = 0;
    this.brake = 0;
    this.handbrake = false;
    this.reverse = false;
    this.pitch = 0;
    this.roll = 0;
    this.gPitch = 0;
    this.gRoll = 0;
    this.bodyDrop = 0;
    this.shellLift = 0;
    this.rpm = 0;
    this.drivenWheelSpeed = 0;
    this.gear = 1;
    this.gearSel = 1;
    this.manual = false;
    this.shiftFlash = 0;
    this.powerCut = 1;
    this.revFrac = 0;
    this.overRev = false;
    this.lugging = false;
    this.slip = 0;
    this.driftState = 0;
    this.drifting = 0;
    this.discGlow = 0;
    this.impact = 0;
    this.surface = { index: 0, s: 0, lateral: 0, y: 0 };
    this.offTrack = 0;
    this.lastLatAccel = 0;
    this.engineLoad = 0;
    this.meshDirty = true;
    this.wheelSurface = {};
    this.frontForce = [0, 0];
    this.rearForce = [0, 0];
    // Reused by the fixed-step tyre solver: allocating this per car per frame created avoidable
    // garbage during a full grid race, which is especially visible as periodic pauses on phones.
    this.tyreContext = {
      mu: 0, aero: 0, kf: 16, kr: 0, sf: 1.4, sr: 1.32,
      kapP: 0.12, relaxF: 0.75, relaxR: 0.95, yawDamp: 0.35,
      drive: 0, brake: 0, coast: 0, lock: 0, reverse: false,
    };

    // Centre of mass, rear-biased, and further back the more the car likes to slide. That single
    // number is why a rally car turns in on the throttle and a GT car ploughs.
    this.lf = this.phys.wb * (0.52 - 0.1 * this.phys.drift);
    this.lr = this.phys.wb - this.lf;
    // Integrator state in the car frame: forward speed, sideways speed, rotation rate.
    this.state = { vLong: 0, vLat: 0, omega: 0 };
    this.aLong = 0;
    this.slipRear = 0;
    // Contact-patch states: longitudinal slip ratio and relaxed slip angle per axle. A tyre needs
    // a fraction of a second of rolling to build both, and that lag is most of what makes a car
    // feel like a car rather than a slider on rails.
    this.kapF = 0;
    this.kapR = 0;
    this.afRel = 0;
    this.arRel = 0;

    this.forward = new THREE.Vector3(0, 0, 1);
    this.right = new THREE.Vector3(-1, 0, 0);

    this.mesh = buildCarModel({ ...spec, color: this.color }, num, { detail });

    // race bookkeeping
    this.lap = 0;
    this.lapsDone = 0;
    this.started = false;
    this.gateCount = 0;
    this.lapStart = 0;
    this.lapTimes = [];
    this.bestLap = 0;
    this.finished = false;
    this.finishTime = 0;
    this.progress = 0;
    this.position = 1;
  }

  placeAt(x, z, yaw) {
    this.pos.set(x, 0, z);
    this.yaw = yaw;
    this.vx = 0;
    this.vz = 0;
    this.omega = 0;
    this.reverse = false;
    this.state.vLong = 0;
    this.state.vLat = 0;
    this.state.omega = 0;
    this.aLong = 0;
    this.slipRear = 0;
    this.kapF = 0;
    this.kapR = 0;
    this.afRel = 0;
    this.arRel = 0;
    this.steer = 0;
    this.slip = 0;
    this.driftState = 0;
    this.drifting = 0;
    this.discGlow = 0;
    this.pitch = 0;
    this.roll = 0;
    this.gPitch = 0;
    this.gRoll = 0;
    this.bodyDrop = 0;
    this.shellLift = 0;
    this.rpm = 0;
    this.drivenWheelSpeed = 0;
    this.gearSel = 1;
    this.shiftFlash = 0;
    const p = this.track.project(x, z, null, this.surface);
    this.pos.y = p.y;
    this.lastRoadY=p.y;this.roadVelocity=0;
    this.contact.fill(1);
    this.wingAngle = this.setup.values.wing ?? 10;
    this.offTrack = clamp((Math.abs(p.lateral) - this.track.halfWidth) / (this.track.apron - this.track.halfWidth), 0, 1);
    this.impact = 0;
    this.sPrev = p.s;
    this.lastS = p.s;
    this.syncMesh();
  }

  resetEnergy() {
    if (this.electric) this.electric = createElectricState(this.spec.batteryKwh);
  }

  get speed() {
    return Math.hypot(this.vx, this.vz);
  }

  get speedKmh() {
    return this.speed * 3.6;
  }

  get forwardSpeed() {
    return this.vx * this.forward.x + this.vz * this.forward.z;
  }

  /** signed lateral component of world velocity, in car frame */
  get lateralSpeed() {
    return this.vx * this.right.x + this.vz * this.right.z;
  }

  /** Yaw convention: increasing yaw turns the nose toward the car's own right, so a positive
   *  steering input is a right turn and `right` really is the right-hand side. */
  refreshFrames() {
    const s = Math.sin(this.yaw);
    const c = Math.cos(this.yaw);
    this.forward.set(-s, 0, c);
    this.right.set(-c, 0, -s);
  }

  update(dt, input) {
    this.meshDirty = true;
    const p = this.phys;
    this.refreshFrames();

    this.throttle = input.throttle;
    this.brake = input.brake;
    this.handbrake = !!input.handbrake;
    this.reverse = !!input.reverse;

    // --- steering input -> wheel angle (speed sensitive)
    const vf = this.forwardSpeed;
    const speedAbs = this.speed;
    const maxSteer = maxSteerAngle(p, speedAbs);
    const targetSteer = clamp(input.steer, -1, 1) * maxSteer;
    this.steerInput = input.steer;
    // The wheel is carried over to its angle rather than snapping: a road steering rack takes a
    // couple of tenths of a second to wind up, and that carry is what makes turn-in a movement of
    // the car instead of a switch.
    this.steer = lerp(this.steer, targetSteer, 1 - Math.exp(-11 * dt));

    // --- surface lookup
    const surf = this.track.project(this.pos.x, this.pos.z, this.surface.index, this.surface);
    const lat = surf.lateral;
    const halfW = Math.abs(lat);
    const hw = this.track.halfWidth;
    this.offTrack = clamp((halfW - hw) / (this.track.apron - hw), 0, 1);

    // --- grip budget. Same ceiling the car always had, now split over two contact patches and
    //     moved around by weight transfer, so braking, cornering and pulling away compete for it.
    const surfaceGrip = lerp(1, 0.38, this.offTrack * (1 - p.offroad * 0.75));
    const mu = (p.grip * 2.3 / G) * surfaceGrip;
    const aero = p.down * vf * vf;
    // How fast each patch builds sideways force with slip angle, in units of its own peak per
    // radian. With the shape below this puts the peak at roughly ten degrees of wind-up, which is
    // where a loaded road tyre lives, and the first degrees of wheel are proportionally the first
    // degrees of force -- that proportion is what the steering wheel feels like.
    const kf = 16;
    // The rear is deliberately a touch stiffer per unit of its own load than the front -- what an
    // anti-roll bar and a tyre size buy. It decides which way the car fails: softer at the back and
    // the nose winds in past what the wheel ever asked for, stiffer and the car pushes wide instead,
    // which a driver can read and lift out of. Cars built to slide are given most of that back and
    // end up essentially neutral, which is the point: a car that is loose all the time is not a car
    // that drifts, it is a car that cannot be driven down a straight. What makes one slide is the
    // handbrake, the throttle, and how little of the stability control it carries.
    const kr = lerp(20, 15.5, p.drift);
    // Curve shape. A real patch does not fall off a cliff past its peak: it keeps most of its
    // force out to absurd angles, which is why a sliding car is still a steerable car. The rear
    // holds on a touch better than the front, so in a slide the tail keeps pushing and the nose
    // is the one that runs out first -- the reason a drift wants opposite lock at all.
    const sf = 1.4;
    const sr = 1.32;
    // Longitudinal slip ratio at which the patch peaks lengthwise. Past it the wheel is on its way
    // to being spun or locked, and both of those are ordinary points on the same curve here.
    const kapP = 0.12;
    // Metres of rolling a patch needs to build its sideways force (relaxation length). This lag
    // is where the car's natural yaw damping comes from: the force arrives a beat after the slip
    // that asked for it, and that beat is what settles a slide instead of letting it snake.
    const relaxF = 0.75;
    const relaxR = 0.95;
    // Only what the bearings and the air contribute. Everything else the tyres now do themselves.
    const yawDamp = 0.35;

    // --- rear axle lock. How much of the rear wheels the lever has, eased in and out over a tenth
    //     of a second: that ramp is what makes Space a control rather than a switch, so a short pull
    //     asks for a twitch and a long one asks for a slide, and letting go gives the wheels back.
    const hbWant = this.handbrake ? 1 : 0;
    this.driftState = lerp(this.driftState, hbWant, 1 - Math.exp(-(hbWant ? 14 : 10) * dt));

    // --- what the driver asks for, as an acceleration of the whole car
    // the gearbox runs ahead of the throttle: revs decide how much torque there is
    const drivenFront=this.powertrain.drive==='FWD'?1:this.powertrain.drive==='RWD'?0:this.setup.values.frontSplit/100;
    const wheelSpeed=speedAbs*(1+Math.max(0,this.kapF*drivenFront+this.kapR*(1-drivenFront)));
    this.drivenWheelSpeed = wheelSpeed;
    this.stepGearbox(dt, wheelSpeed, vf);
    const v = this.setup.values, motor = this.powertrain;
    let driveA = this.throttle * wheelForce(motor, wheelSpeed, this.gear) / motor.mass
      * lerp(1, .62, this.offTrack) * this.powerCut;
    if (input.reverse && vf < 1.2) driveA = -p.base * .42;
    let brakeA = this.brake * p.brake * v.brakeForce / 100 * lerp(1,.5,this.offTrack);
    const ev = this.electric;
    let regenA = 0, axleLimit = 0;
    if (ev) {
      ev.driveKw = ev.regenKw = 0;
      const demand = electricDemand(ev,motor,vf,this.throttle,brakeA,v,this.networkStock);
      const availableA = wheelForce(motor,wheelSpeed,1)/motor.mass;
      axleLimit = availableA * demand.limit * .72;
      ev.effort = demand.pedal * demand.limit * clamp(availableA/(p.base*.92),0,1);
      driveA = input.reverse && vf < 1.2 ? driveA * demand.limit
        : availableA * demand.pedal * demand.limit * lerp(1,.62,this.offTrack);
      brakeA = demand.braking;
      regenA = input.reverse ? 0 : demand.regen;
    }
    const baseWing = v.wing ?? 10;
    const activeWing = this.spec.activeAero && !this.networkStock;
    this.wingAngle = activeWing
      ? adaptiveWingAngle(baseWing, v.wingTravel ?? 100, this.wingAngle ?? baseWing, vf, this.steer, this.brake, dt)
      : baseWing;
    const drag = activeWing ? motor.drag * wingDragFactor(this.wingAngle) / wingDragFactor(baseWing) : motor.drag;
    const coastA = ((motor.rolling + drag*vf*vf)/motor.mass
      + (this.throttle < .02 && !motor.electric ? .35 + this.revFrac*.55 : 0)) * Math.sign(vf);
    // Lightweight two-axle thermal/wear and road-contact model. These states also feed telemetry.
    const compound=COMPOUNDS[this.setup.compound];
    const verticalSpeed=(this.surface.y-this.lastRoadY)/Math.max(.001,dt);
    const roadRate=Math.abs(verticalSpeed-this.roadVelocity)/Math.max(.001,dt);
    this.roadVelocity=verticalSpeed;
    this.lastRoadY=this.surface.y;
    if(!this.networkStock){
      const heat=this.thermalInput;
      heat.rpmFraction=this.revFrac;heat.throttle=this.throttle;heat.speedKmh=speedAbs*3.6;heat.brake=this.brake;
      heat.slip=Math.max(Math.abs(this.kapF),Math.abs(this.kapR));
      heat.roadLoad=Math.min(2,.04+roadRate*.02+Math.abs(this.lastLatAccel)*.035);
      stepThermal(this.thermal,this.spec,this.setup,heat,dt);
      driveA*=this.thermal.powerFactor;brakeA*=this.thermal.brakeFactor;
      axleLimit*=this.thermal.powerFactor;regenA*=this.thermal.powerFactor;
    }
    const damperSupport=this.networkStock?1:motor.effects.damperSupport*this.thermal.damperFactor;
    for(let i=0;i<2;i++) {
      const suffix=i===0?'F':'R';
      const slip=Math.abs(i===0?this.kapF:this.kapR)+Math.abs(i===0?this.afRel:this.arRel);
      // Online remains a factory class: no unsynchronised thermal/wear states in client prediction.
      if(!this.networkStock){
        this.tyreTemp[i]+=((25-this.tyreTemp[i])*.006+speedAbs*(.003+slip*.06))*dt;
        this.tyreWear[i]=clamp(this.tyreWear[i]+compound.wear*speedAbs*(.15+slip*2)*dt,0,.85);
      }
      const target=clamp(1-roadRate*.006*(v['bump'+suffix]/4)*(v['spring'+suffix]/70)*(100/v['ride'+suffix])/damperSupport,.65,1);
      this.contact[i]=lerp(this.contact[i],target,1-Math.exp(-dt*(12/(v['rebound'+suffix]/6))));
    }

    const t = this.tyreContext;
    t.mu = mu;
    t.aero = aero * (1 + (this.wingAngle - 10)*.035);
    t.kf = kf;
    t.kr = kr;
    t.sf = sf;
    t.sr = sr;
    t.kapP = kapP;
    t.relaxF = relaxF;
    t.relaxR = relaxR;
    t.yawDamp = yawDamp + lerp(v.coastLock,v.powerLock,this.throttle)*.006 + Math.max(0,v.toeR)*.6;
    t.frontSplit = motor.drive === 'FWD' ? 1 : motor.drive === 'RWD' ? 0 : v.frontSplit/100;
    t.brakeBias = v.brakeBias/100;
    t.aeroFront = (v.aeroBalance??45)/100;
    t.tc = v.tc;
    for(let i=0;i<2;i++) {
      const suffix=i===0?'F':'R', pressure=v['pressure'+suffix]+(this.tyreTemp[i]-65)*.035;
      const thermal=clamp(1-Math.max(0,Math.abs(this.tyreTemp[i]-compound.optimum)-compound.window)*.003,.72,1);
      const lateralLoad=Math.abs(this.lastLatAccel)*(v['spring'+suffix]/70+v['arb'+suffix]/25)*.011;
      const camber=Math.abs(v['camber'+suffix]);
      const grip=compound.grip*(1-Math.min(.16,((pressure-28)/20)**2))*thermal*(1-this.tyreWear[i]*.24)
        *this.contact[i]*(1-lateralLoad)*(1-camber*.006+Math.min(1,Math.abs(this.lastLatAccel))*camber*.014);
      if(i===0)t.muF=grip;else t.muR=grip;
    }
    t.relaxF *= (1+v.toeF)*28/v.pressureF;
    t.relaxR *= (1+v.toeR)*28/v.pressureR;
    t.drive = driveA;
    t.regen = regenA;
    t.axleLimit = axleLimit;
    t.brake = brakeA;
    t.coast = coastA;
    // A locked patch only means something once there is speed to slide over. Below about
    // 30 km/h the wheels are dragging at walking pace and the slip-angle picture has no room
    // to work in, so releasing the rear there would be a pirouette rather than a slide.
    t.lock = this.driftState * clamp((speedAbs - 2.5) / 6, 0, 1);
    t.reverse = input.reverse;

    // --- tyre forces are stiff, so the car is stepped a few times inside one frame
    const s = this.state;
    s.vLong = vf;
    s.vLat = this.lateralSpeed;
    s.omega = this.omega;
    const steps = clamp(Math.ceil(dt / 0.006), 1, 6);
    const sd = dt / steps;
    for (let k = 0; k < steps; k++) this.stepTyres(sd, s, t);
    if (ev) {
      ev.driveKw /= dt;
      ev.regenKw /= dt;
    }
    let vLong = s.vLong;
    let vl = s.vLat;
    let omega = s.omega;
    this.omega = omega;

    const beta = Math.atan2(vl, Math.max(2.5, Math.abs(vLong)));
    this.slip = beta;
    if (Math.abs(vLong) < 0.5 && Math.abs(vl) < 0.5 && Math.abs(omega) < 0.6) {
      // parked is parked: nothing should creep sideways or keep turning
      vLong *= Math.max(0, 1 - 8 * dt);
      vl *= Math.max(0, 1 - 8 * dt);
      omega *= Math.max(0, 1 - 6 * dt);
      this.omega = omega;
    }
    if (this.throttle < 0.02 && this.brake < 0.02 && !input.reverse && Math.abs(vLong) < 0.35) vLong = 0;
    if (!ev && input.reverse && vLong > -0.2 && this.throttle < 0.02) vLong = Math.max(vLong - 2.2 * dt, -9);

    // A slide pays for its angle by itself: the patches push against the direction the contact
    // points are really travelling, and the component of that along the road is the scrub. No
    // extra term is needed, and adding one would double-charge every drift.
    //
    // Backstop only, and it is the one place the game admits it is a game. Past an angle no driver
    // is holding any more the car is not sliding, it is coming round, and left alone that runs to a
    // stop facing the wrong way -- which is a fair outcome for a simulator and a dead end for a
    // race. So the slide is caught: the rotation is bled off over a few frames, and the sideways
    // speed with it, and what is left is a car pointed roughly where it was going and still moving.
    // The sideways speed is bled against the *whole* speed, not the forward one -- in a proper spin
    // the forward speed is exactly what has already gone away, and a wall that leans on it lets go
    // at the one moment it was needed. Nothing that is being driven reaches the threshold at all.
    const total = Math.hypot(vLong, vl);
    const spinAngle = total < 3 ? 0 : Math.atan2(vl, Math.abs(vLong));
    if (Math.abs(spinAngle) > SPIN_BETA) {
      const over = Math.abs(spinAngle) - SPIN_BETA;
      const bite = clamp(over / 0.4, 0, 1);
      const wall = over * (1 + over * 3) * total;
      vl -= clamp(wall, 0, Math.abs(vl)) * Math.sign(vl) * Math.min(1, 6 * dt);
      omega *= 1 - Math.min(1, (2.5 + 6 * bite) * dt);
      this.omega = omega;
    }

    this.vx = this.forward.x * vLong + this.right.x * vl;
    this.vz = this.forward.z * vLong + this.right.z * vl;
    this.yaw = wrapAngle(this.yaw + omega * dt);
    this.refreshFrames();

    // --- move
    this.pos.x += this.vx * dt;
    this.pos.z += this.vz * dt;

    // --- wall collision
    const wallAt = this.track.apron - 0.75;
    const after = this.track.project(this.pos.x, this.pos.z, this.surface.index, this.surface);
    let hit = 0;
    if (Math.abs(after.lateral) > wallAt) {
      const side = Math.sign(after.lateral);
      const nx = -side * this.track.rx[after.index];
      const nz = -side * this.track.rz[after.index];
      const excess = Math.abs(after.lateral) - wallAt;
      this.pos.x += nx * excess;
      this.pos.z += nz * excess;
      // Split velocity into wall-normal and along-wall parts. Only the normal part is destroyed:
      // scrubbing the tangential part every frame would glue the car to the barrier at walking pace.
      const vn = this.vx * nx + this.vz * nz;
      const vt = -this.vx * nz + this.vz * nx;
      if (vn < -0.12) {
        hit = Math.min(1, -vn / 18);
        const rest = lerp(0.32, 0.08, hit);
        const tangLoss = 1 - Math.min(0.45, hit * 0.5);
        this.vx = nx * (-vn * rest) - nz * vt * tangLoss;
        this.vz = nz * (-vn * rest) + nx * vt * tangLoss;
        // bleed off the heading that points into the wall, keeping the along-wall direction of travel
        let tangent = tangentToYaw(this.track.tx[after.index], this.track.tz[after.index]);
        if (Math.abs(wrapAngle(tangent - this.yaw)) > Math.PI / 2) tangent = wrapAngle(tangent + Math.PI);
        this.yaw = wrapAngle(this.yaw + wrapAngle(tangent - this.yaw) * lerp(0.35, 0.75, hit));
        this.omega *= 1 - 0.6 * hit;
        this.refreshFrames();
      } else if (vn < 0) {
        // riding the barrier: enforce the contact constraint plus a light constant scrape
        const drop = 1.4 * dt;
        const tAfter = Math.abs(vt) <= drop ? 0 : vt - Math.sign(vt) * drop;
        this.vx = nx * -vn - nz * tAfter;
        this.vz = nz * -vn + nx * tAfter;
      }
      const corrected = this.track.project(this.pos.x, this.pos.z, after.index, after);
      this.surface = corrected;
    }
    this.impact = Math.max(this.impact * Math.exp(-6 * dt), hit);

    // --- ride height, pitch and roll
    this.pos.y = lerp(this.pos.y, this.surface.y, 1 - Math.exp(-26 * dt));
    const targetPitch = clamp(-this.aLong * 0.005 + this.brake * 0.022, -0.05, 0.06);
    // The body leans on the force the patches actually made, so a scrubbed drift leans less than
    // the same steering angle gripped up -- the shot does not lie about how much tyre is working.
    const targetRoll = clamp(this.lastLatAccel * 0.05, -0.08, 0.08);
    this.pitch = lerp(this.pitch, targetPitch * 140/(this.setup.values.springF+this.setup.values.springR), 1 - Math.exp(-9 * dt*12/(this.setup.values.reboundF+this.setup.values.reboundR)));
    this.roll = lerp(this.roll, targetRoll*190/(this.setup.values.springF+this.setup.values.springR+this.setup.values.arbF+this.setup.values.arbR), 1 - Math.exp(-7 * dt));
    // The springs themselves take the load: whichever end is working sinks a little further and the
    // arch gap closes there. Without it the body pivots on air and the tyres never look pressed in.
    this.bodyDrop = lerp(this.bodyDrop, clamp(this.brake * 1.1 + this.throttle * 0.9, 0, 2) * 0.022, 1 - Math.exp(-8 * dt));

    // --- gearbox state (see stepGearbox above) feeds audio and the HUD
    this.engineLoad = clamp(this.throttle * 0.85 + this.rpm * 0.35, 0, 1);
    this.sPrev = this.surface.s;
  }

  /** Vertical load of one axle, divided by the car's mass so it reads as an acceleration. Braking
   *  and pulling away shift weight between the axles: that shift is why the front does most of the
   *  stopping and why the rear can sit on the throttle and still hold the car up. */
  axleLoad(front, aLong, aero) {
    const wb = this.phys.wb;
    const share = front ? this.lr / wb : this.lf / wb;
    const shift = (front ? -1 : 1) * aLong * (CG_H + ((this.setup.values.rideF+this.setup.values.rideR)/2-100)/1000) / wb;
    return Math.max(0.2, G * share + aero * G * (front ? (this.tyreContext.aeroFront??.5) : 1-(this.tyreContext.aeroFront??.5)) + shift);
  }

  /** One step of the two contact patches. The pedals ask each axle for a force along the wheel,
   *  the slip angle asks for one across it, and each patch answers with the nearest vector its
   *  circle allows -- so braking, pulling away and cornering genuinely compete for the same grip,
   *  and a drift is simply the rear axle spending its circle on the pedals until the cornering
   *  left over can no longer hold the tail on the line. Front and rear then fight over the
   *  rotation through their distance from the centre of mass, and the car's own inertia decides
   *  how fast it actually turns. Nothing here switches mode: a slide is a point on the curve. */
  stepTyres(sd, s, t) {
    const p = this.phys;
    const lf = this.lf;
    const lr = this.lr;
    const sgn = s.vLong >= 0 ? 1 : -1;
    const vden = Math.max(1.4, Math.abs(s.vLong));

    // A brake pushes against whichever way the wheel is rolling, and there is nothing left to push
    // against once the car has stopped -- so the demand is tapered over the last metre a second
    // instead of held flat. Held flat, the pedal keeps shoving and the car rolls backwards off its
    // own brakes, which is the one thing a brake has never done. Going back is the reverse gear's
    // job, and it has its own path below.
    const brk = t.brake * clamp(Math.abs(s.vLong) / 0.9, 0, 1);
    const aDem = t.drive - t.coast - brk * sgn;
    const peakF = t.mu * (t.muF??1) * this.axleLoad(true, aDem, t.aero);
    const peakR = t.mu * (t.muR??1) * this.axleLoad(false, aDem, t.aero);

    // What the pedals ask of each axle lengthwise. The engine drives the rear wheels alone and it
    // can out-pull them: left to itself the rear spins up on every corner exit and stays spun, a
    // permanent burnout, which is not a slide but the absence of one -- a wheel turning at twice the
    // road speed has no sideways grip left in it, so the car stops answering the wheel altogether.
    // Traction control is the torque fall-off that stops this: the engine's pull fades as those
    // wheels outrun the road, so the wheel is held just past the patch's peak, which is a chirp of
    // smoke and all of the acceleration.
    //
    // It stands down as the rear goes sideways, and that handover is the whole of the drift. Up to
    // a few degrees the wheel is held and the tail is caught; past them the engine is allowed to spin
    // the rear right up, the patch spends its circle on power instead of on cornering, and the slide
    // becomes the stable thing to be in. Nothing switches mode -- it is one curve, and where the car
    // sits along it is decided by the slip angle it is already carrying, which is why a small
    // nervous twitch settles and a committed one runs. The handbrake stands it down outright: a
    // driver who has asked for the tail is not having it taken back.
    const slide = clamp((Math.abs(this.arRel) - 0.1) / 0.2, 0, 1);
    const traction = (1 - slide) * (t.lock > 0 ? 0 : 1) * (t.tc??.8)/.8;
    const spinCut = lerp(0.95, 2.9, traction) * Math.min(1,(t.tc??.8)/.15);
    const split=t.frontSplit??0;
    // An open axle is limited by the lightly loaded inside tyre. A clutch LSD transfers part
    // of that otherwise unavailable wheel torque; in this two-contact-patch model we resolve
    // the inside/outside load analytically, rather than invent individual wheel telemetry.
    const lateralTransfer=clamp(Math.abs(this.lastLatAccel)*(CG_H+(this.setup.values.rideF+this.setup.values.rideR-200)/2000)/Math.max(.7,this.spec.body.track||1.6),0,.45);
    const diffTransfer=1-lateralTransfer*(1-this.setup.values.powerLock/100);
    let xF = t.drive * split * diffTransfer * clamp(1.05-Math.max(0,this.kapF)*spinCut,.12,1);
    let xR = t.drive * (1-split) * diffTransfer * clamp(1.05 - Math.max(0, this.kapR) * spinCut, 0.12, 1);
    const ev = this.electric;
    if (ev) {
      // Each axle motor has headroom over its normal half of the pack's combined output.
      // The requested split and the tyre limits still decide the realised torque.
      const limit = t.reverse ? Math.abs(t.drive) * .72 : t.axleLimit;
      xF = clamp(xF,-limit,limit);
      xR = clamp(xR,-limit,limit);
    }
    let regenShare = 0;
    if (brk > 0.0005) {
      // The tyres set how hard the car can stop, not the pedal -- and the air is already doing part
      // of it, so the brakes only ask for what is left inside that ceiling. Leave the ceiling high
      // and the stop puts nearly all the weight on the nose, the tail is left with nothing to steer
      // with, and the car turns its back on the corner it was aiming at.
      const room = Math.max(0, 0.62 * (peakF + peakR) - Math.max(0, t.coast * sgn));
      const bb = -Math.min(brk, room);
      const bias=t.brakeBias??.6;
      const holdF=1/(1+Math.max(0,Math.abs(this.kapF)-.14)*11);
      const holdR=1/(1+Math.max(0,Math.abs(this.kapR)-.14)*11);
      if (ev) regenShare = Math.min(t.regen / brk,1) * -bb * (bias*holdF+(1-bias)*holdR);
      xF+=sgn*bb*bias*holdF;
      xR+=sgn*bb*(1-bias)*holdR;
    }

    // How far each wheel points away from the road it is really rolling over, relaxed by the
    // metres of rolling a patch needs before it answers. That lag is the car's manners: it is
    // what spreads turn-in over a beat and what settles a slide instead of letting it snake.
    const af0 = sgn * this.steer - Math.atan((s.vLat + s.omega * lf) / vden);
    const ar0 = -Math.atan((s.vLat - s.omega * lr) / vden);
    this.afRel += (af0 - this.afRel) * Math.min(1, sd / clamp(t.relaxF / vden, 0.015, 0.25));
    this.arRel += (ar0 - this.arRel) * Math.min(1, sd / clamp(t.relaxR / vden, 0.015, 0.25));
    const af = this.afRel;
    const ar = this.arRel;

    const frontForce = patchForce(peakF, t.kf, t.sf, af, this.kapF, t.kapP, this.frontForce);
    const rearForce = patchForce(peakR, t.kr, t.sr, ar, this.kapR, t.kapP, this.rearForce);
    const fxf = frontForce[0], fyf = frontForce[1];
    const fxr = rearForce[0], fyr = rearForce[1];

    // Longitudinal slip each wheel ends up in, integrated from what the wheel itself feels: it
    // spins up in proportion to the torque the road will not take, and settles exactly where the
    // patch makes what was asked. A demand a hair past the peak therefore buys a hair of wheelspin
    // and a hair of lost cornering; only a demand far past it spins the wheel right up.
    const wi = 0.12;
    this.kapF = clamp(this.kapF + ((xF - fxf) / (peakF * wi)) * sd, -1, 1.6);

    // The handbrake is not another brake torque, and that is deliberate. Torque enough to beat the
    // engine -- which it has to be, or a driver who pulls it on the throttle gets back a wheel that
    // keeps turning and a tail that keeps gripping -- is torque enough to weld the wheel flat to the
    // road. And flat is the one state with nothing left in it: the patch has spent its whole circle
    // on dragging, the sideways share of that falls away to a tenth, and the car pivots round its
    // nose instead of sliding. That is the difference between a tail that steps out and a car that
    // is thrown sideways, and no amount of torque is ever going to sit between the two.
    //
    // So it asks for a slide rather than a stop, and it takes the wheel over to get one: the lever
    // owns that much of the rear wheels and walks them towards a set slip, well past the patch's
    // peak but short of flat. Enough of the circle goes to sliding for the tail to come light and
    // stay light; enough is left for the rear to still answer the wheel, which is the whole of
    // holding a drift and the whole of getting out of one. Letting go hands the wheels back to the
    // torque balance above over a tenth of a second, and they wind in on their own.
    this.kapR = clamp(this.kapR + ((xR - fxr) / (peakR * wi)) * (1 - t.lock) * sd, -1, 1.6);
    if (t.lock > 0) {
      const rate = HB_RATE * t.lock * sd;
      this.kapR += clamp(-HB_SLIP * sgn - this.kapR, -rate, rate);
    }

    // Forces only. The turn of the car frame these components are measured in is applied once,
    // down in update, when the world velocity is rebuilt against the heading the step ended on.
    // Charging it here too doubles it, and then a corner tightens itself: yaw feeds slip, slip
    // feeds yaw, and the car spins on a steering angle nobody turned.
    const aLong = fxf + fxr - t.coast;
    const speedBefore = s.vLong;
    s.vLong += aLong * sd;
    s.vLat += (fyf + fyr) * sd;
    if (brk > 0.0005 && !t.reverse && s.vLong < 0) s.vLong = 0;
    if (ev) stepElectricEnergy(ev,this.powertrain.mass,t.drive,regenShare,fxf,fxr,speedBefore,s.vLong,sd);

    // --- stability control. Stopping hard puts the weight on the nose and takes it off the tail,
    // and a tail with no load on it cannot answer whatever the front is doing: past a certain speed
    // a hard brake has no steady corner at all, and the nose just winds itself in. Every road car
    // stops that the same way -- the brakes watch the yaw and pinch a wheel to twist the car back.
    // It acts only on rotation nobody asked for, and lets go the moment the driver does ask: the
    // handbrake out, or the rear wheels spinning on the throttle. Wilder cars carry less of it.
    //
    // Less on the throttle, but on the brakes every car carries nearly all of it, and that is not a
    // fudge -- it is what the situation is. Weight on the nose and none on the tail turns *any* car
    // here into an oversteering one: the nose's grip times its arm ends up twice the tail's, so there
    // is no steady corner left to hold and the smallest turn of the wheel winds the car in. A car
    // built to slide has to survive being braked all the same, and the driver who wants a tail has
    // the handbrake and the throttle for it -- not the brake pedal, which is the one input that has
    // never been a way of asking for one. So the net rises with the deceleration actually being
    // achieved, and wantSlide still takes the whole of it back the moment a slide is asked for.
    const onBrakes = clamp(-aLong / 9, 0, 1);
    let mom = (lf * fyf - lr * fyr) / (0.36 * p.wb * p.wb) - t.yawDamp * s.omega;
    const wantSlide = Math.max(this.driftState, clamp((this.kapR - 0.22) / 0.25, 0, 1));
    const carAuth = clamp((1 - p.drift) * 2.2, 0.3, 1);
    const auth = Math.max(carAuth, 0.8 * onBrakes) * (1 - clamp(wantSlide, 0, 1));
    if (auth > 0.01) {
      const oCap = ESP_LAT * t.mu * G / Math.max(8, Math.abs(s.vLong));
      const asked = clamp((s.vLong * this.steer) / p.wb, -oCap, oCap);
      // Only the rotation nobody asked for. Turning less than the wheel says -- a push wide -- is
      // left well alone: that is the balance the car was built with, and a driver reads it and
      // lifts. Filling it in would flatten every car in the game onto the same neutral line.
      const side = asked === 0 ? Math.sign(s.omega) : Math.sign(asked);
      const over = Math.max(0, (s.omega - asked) * side);
      mom -= Math.min(over * ESP_GAIN, ESP_MAX) * auth * side;
    }
    s.omega += mom * sd;
    s.vLong = clamp(s.vLong, -12, 150);
    s.vLat = clamp(s.vLat, -40, 40);
    s.omega = clamp(s.omega, -4.5, 4.5);
    if (!ev && t.reverse && s.vLong > -0.2) s.vLong = Math.max(s.vLong - 2.2 * sd, -9);

    this.aLong = aLong;
    this.lastLatAccel = (fyf + fyr) / G;
    this.slipRear = ar;
    // A slide is the rear patch running past its peak wind-up, or a rear wheel that has stopped
    // rolling altogether. Smoke, marks and sound take the louder of the two.
    this.drifting = clamp(Math.max((Math.abs(ar) - 0.11) / 0.28, (Math.abs(this.kapR) / t.kapP - 1) / 4), 0, 1);
  }

  /** Engine RPM is coupled to the wheels through actual ratios. Auto shifts with hysteresis. */
  stepGearbox(dt, speedAbs, vf) {
    const m=this.powertrain;
    if(!this.manual && !m.electric && this.shiftFlash<=0) {
      const rev=rpmAt(m,speedAbs,this.gearSel);
      if(rev>m.shiftRpm && this.gearSel<m.gears) {this.gearSel++;this.shiftFlash=m.effects.shiftTime;}
      else if(this.gearSel>1 && rev<m.shiftRpm*.48 && rpmAt(m,speedAbs,this.gearSel-1)<m.shiftRpm*.92) {this.gearSel--;this.shiftFlash=m.effects.shiftTime;}
    }
    this.gear=clamp(this.gearSel,1,m.gears);this.gearSel=this.gear;
    const coupled=rpmAt(m,speedAbs,this.gear);
    const rev=Math.max(m.idle,coupled)/m.redline;
    this.revFrac=rev;this.overRev=rev>1;this.lugging=!m.electric&&rev<.25;
    this.shiftFlash=Math.max(0,this.shiftFlash-dt);
    this.powerCut=rev>1.015?0:this.shiftFlash>0?.18:1;
    const rpm=Math.max(m.idle,coupled,m.electric?0:Math.max(0,.3*m.redline*this.throttle*(1-speedAbs/8)));
    this.rpm=lerp(this.rpm,clamp((rpm-m.idle)/(m.redline-m.idle),0,1.05),1-Math.exp(-18*dt));
  }

  shiftUp() {
    if(!this.manual || this.gearSel>=this.powertrain.gears)return false;
    this.gearSel++;this.shiftFlash=this.powertrain.effects.shiftTime;return true;
  }
  shiftDown() {
    if(!this.manual || this.gearSel<=1)return false;
    this.gearSel--;this.shiftFlash=this.powertrain.effects.shiftTime;return true;
  }

  /** Body tilt the driver actually feels: the spring movement plus the slope the tyres stand on. */
  get viewPitch() { return this.pitch + this.gPitch + (this.setup.values.rideR-this.setup.values.rideF)/1000/this.phys.wb; }

  get viewLean() { return this.roll * 0.9 - this.gRoll; }

  syncMesh() {
    this.meshDirty = false;
    const m = this.mesh;
    const ud = m.userData;
    // The root only yaws. Its origin is the road surface, so the wheels hanging off it can each be
    // dropped to whatever height the tarmac actually has under them.
    m.position.set(this.pos.x, this.pos.y, this.pos.z);
    m.rotation.set(0, -this.yaw, 0);
    const wheels = ud.wheels;
    if (!wheels) return;

    // Tail lamps are bright red under braking and the white reversing segment comes on only when
    // the gearbox is actually driving backwards. Emissive materials keep this cheap on mobile and
    // let the cinematic desktop bloom pick up only the harder brake flare.
    const lamps = ud.lamps;
    if (lamps) {
      const brake = clamp(this.brake, 0, 1);
      lamps.tailEmitter.emissiveIntensity = 0.34 + brake * 1.35;
      lamps.tailLens.emissiveIntensity = 0.24 + brake * 0.58;
      lamps.reverseLens.emissiveIntensity = this.reverse ? 0.85 : 0.1;
    }

    if (ud.activeWing) ud.activeWing.rotation.x = THREE.MathUtils.degToRad(this.wingAngle);

    const wr = this.spec.body.wheelR;
    // Four probes, one per corner. The car rests on the plane its own tyres define, so cross-fall,
    // a crest and driving diagonally across a hill all reach the pose instead of being ignored.
    let slope = 0, camber = 0, zF = 0, zR = 0, xW = 0;
    for (const w of wheels) {
      const dx = w.userData.hx, dz = w.userData.hz;
      const q = this.track.project(
        this.pos.x - this.right.x * dx + this.forward.x * dz,
        this.pos.z - this.right.z * dx + this.forward.z * dz,
        this.surface.index,
        this.wheelSurface
      );
      w.position.y = q.y + wr - this.pos.y;
      slope += q.y * Math.sign(dz);
      camber += q.y * Math.sign(dx);
      if (dz > 0) zF = Math.max(zF, dz); else zR = Math.min(zR, dz);
      xW = Math.max(xW, Math.abs(dx));
    }
    // slope and camber are the sum of two corners, so halve them back to an axle average before
    // dividing by the distance between the axles or the wheels
    this.gPitch = clamp(-(slope / 2) / (zF - zR), -0.2, 0.2);
    this.gRoll = clamp((camber / 2) / (2 * xW), -0.2, 0.2);

    const shell = ud.shell;
    if (shell) {
      shell.rotation.order = 'YXZ';
      shell.rotation.x = this.viewPitch;
      shell.rotation.z = -this.viewLean;
      shell.position.y = this.shellLift = (ud.shellY || 0) - this.bodyDrop + ((this.setup.values.rideF+this.setup.values.rideR)/2-100)/1000;
    }
    for (const w of wheels) {
      const axle=w.userData.front?'F':'R',side=Math.sign(w.userData.hx);
      w.rotation.z = this.gRoll-side*this.setup.values['camber'+axle]*Math.PI/180;
      w.rotation.y=(w.userData.front?-this.steer:0)+side*this.setup.values['toe'+axle]*Math.PI/180;
    }
    if (ud.cockpit?.userData.steering) {
      ud.cockpit.userData.steering.rotation.z = this.steer * 4.6;
    }
    if (ud.driverHands) ud.driverHands.rotation.z = this.steer * 4.6;
  }

  animateWheels(dt) {
    const ud = this.mesh.userData;
    if (!ud.wheels) return;
    const spin = (this.forwardSpeed / Math.max(0.2, this.spec.body.wheelR)) * dt;
    // A disc is a lump of iron that keeps whatever energy the car had a moment ago: it comes up
    // inside a second of a hard stop and takes a long breath of air to let go of it again.
    const work = clamp((this.brake + this.driftState * 0.7) * clamp(this.speed / 24, 0, 1), 0, 1.4);
    this.discGlow = lerp(this.discGlow, work, 1 - Math.exp(-(work > this.discGlow ? 5 : 0.5) * dt));
    const glow = Math.min(1, this.discGlow) * 0.8;
    for (const w of ud.wheels) {
      w.userData.spin.rotation.x += spin;
      if (w.userData.discMat) w.userData.discMat.emissiveIntensity = glow;
    }
  }
}
