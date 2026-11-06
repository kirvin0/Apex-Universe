import {drivetrain} from './tuning.js';
import { clamp, wrapAngle, lerp, maxSteerAngle, tangentToYaw } from './utils.js';

/* Skill is more than a speed multiplier: tiers set corner pace, braking, precision, mistakes,
   reaction, aggression and AI-only grip assistance. Seeded style profiles
   then give each opponent a repeatable preference for looking ahead, attacking, defending and braking. */
export const DIFFICULTY = {
  easy: {
    corner: 0.56, brakeUse: 0.56, throttleUse: 0.78, nerve: 0.34, precision: 0.32, blunder: 0.62,
    reaction: 0.46, aggression: 0.28, drift: 0.08, gripAssist: 1,
    powerAssist: 1, topSpeedAssist: 1, brakeAssist: 1,
    paceCommitment: 0.92, lookAhead: 0.9,
  },
  normal: {
    corner: 0.69, brakeUse: 0.73, throttleUse: 0.9, nerve: 0.62, precision: 0.65, blunder: 0.28,
    reaction: 0.3, aggression: 0.54, drift: 0.22, gripAssist: 1.03,
    powerAssist: 1, topSpeedAssist: 1, brakeAssist: 1,
    paceCommitment: 1, lookAhead: 1,
  },
  hard: {
    corner: 0.88, brakeUse: 0.95, throttleUse: 0.99, nerve: 0.95, precision: 0.96, blunder: 0.035,
    reaction: 0.08, aggression: 0.86, drift: 0.44, gripAssist: 1.35,
    powerAssist: 1.035, topSpeedAssist: 1.015, brakeAssist: 1.04, downAssist: 1.15,
    paceCommitment: 1, lookAhead: 1.16,
  },
  insane: {
    // The elite field receives a full race setup as well as cleaner decisions. Match the strongest
    // player career package (engine, brakes, aero) so a maxed car does not erase the top difficulty;
    // the AI still has to drive the same track and can lose time in traffic or through mistakes.
    corner: 0.985, brakeUse: 1, throttleUse: 1, nerve: 1, precision: 0.999, blunder: 0.004,
    reaction: 0.025, aggression: 0.99, drift: 0.62, gripAssist: 1.8,
    powerAssist: 1.16, topSpeedAssist: 1.04, brakeAssist: 1.16, downAssist: 1.52,
    // `corner` already places the elite inside 98.5% of the tyre envelope. A second 12% speed
    // multiplier pushed the car beyond the physics limit and made it run wide in repeatable bends.
    // Keep only a small commitment margin; speed, reactions and traffic decisions still separate
    // this class from Hard without asking the tyres for impossible grip.
    paceCommitment: 1.02, lookAhead: 1.32,
  },
};

// Similar lap times do not mean identical opponents. A stable pair of hands, an early attacker,
// a late-braking rival and a defensive driver read the same corner and traffic in different ways.
const STYLES = [
  { look: 1.08, attack: 0.88, defend: 1.12, brake: 1.08, drift: 0.14 },
  { look: 0.92, attack: 1.14, defend: 0.82, brake: 0.94, drift: 0.88 },
  { look: 1.0, attack: 1.02, defend: 0.94, brake: 1.0, drift: 0.38 },
  { look: 0.96, attack: 0.96, defend: 1.18, brake: 1.04, drift: 0.58 },
];

// A class is rolled, not drawn: two drivers in the same tier are the same kind of quick and not the
// same driver, and Math.random() would restyle them every time the field was rebuilt.
function seeded(seed) {
  let x = ((seed | 0) * 2654435761) >>> 0;
  return () => {
    x = (x * 1664525 + 1013904223) >>> 0;
    return x / 4294967296;
  };
}

export class AIDriver {
  constructor(vehicle, track, opts = {}) {
    const {
      tier = 'normal', seed = 1, jitter = 0, skill, pace, aggression,
    } = opts;
    const d = DIFFICULTY[tier] || DIFFICULTY.normal;
    const rnd = seeded(seed * 7919 + 11);
    this.rnd = rnd;
    this.v = vehicle;
    this.track = track;
    this.tier = tier;
    this.gripAssist = d.gripAssist ?? 1;
    // Keep race setup gains local to this AI car. Difficulty must never alter the shared car spec,
    // garage tuning, or the human player's handling.
    const setup = {
      grip: this.gripAssist,
      base: d.powerAssist ?? 1,
      top: d.topSpeedAssist ?? 1,
      brake: d.brakeAssist ?? 1,
      down: d.downAssist ?? 1,
    };
    if (Object.values(setup).some((factor) => factor !== 1)) {
      const p = vehicle.phys;
      vehicle.phys = {
        ...p,
        grip: p.grip * setup.grip,
        base: p.base * setup.base,
        top: p.top * setup.top,
        brake: p.brake * setup.brake,
        down: p.down * setup.down,
      };
    }
    this.style = STYLES[((seed % STYLES.length) + STYLES.length) % STYLES.length];
    if(vehicle.setup)vehicle.powertrain=drivetrain({...vehicle.spec,phys:vehicle.phys},vehicle.setup);
    this.corner = d.corner * (1 - jitter * 0.6) + (rnd() - 0.5) * 0.02;
    this.brakeUse = d.brakeUse;
    this.throttleUse = d.throttleUse;
    // Pace commitment is how much of the calculated corner-speed envelope this driver will use.
    // The small seeded variation gives the field different strengths without changing its tier.
    this.paceCommitment = d.paceCommitment * (0.99 + rnd() * 0.02);
    this.lookAhead = d.lookAhead;
    this.nerve = clamp(d.nerve - jitter + (rnd() - 0.5) * 0.12, 0.12, 1);
    this.precision = clamp(d.precision - jitter + (rnd() - 0.5) * 0.14, 0.08, 1);
    this.blunderRate = d.blunder * (0.55 + rnd() * 0.9);
    this.reactionTime = d.reaction * (0.75 + rnd() * 0.6);
    this.aggression = aggression ?? clamp(d.aggression + (rnd() - 0.5) * 0.3, 0, 1);
    this.driftSkill = clamp(d.drift + (this.style.drift - 0.5) * 0.24
      + (vehicle.phys.offroad - 0.5) * 0.12, 0, 1);
    // `pace` remains the reference-driver override. It now means tyre-budget use, capped at a
    // physically controllable value, rather than a multiplier that can send every car off track.
    if (pace !== undefined) this.corner = pace;
    this.skill = skill ?? this.precision;
    this.pace = this.corner;

    // A driver has a side of the road they like and a way through a corner they prefer. Both are
    // worth a few tenths of a second a lap, which is exactly how much they should be worth.
    this.lineBias = (rnd() - 0.5) * 0.8 * (1 - this.precision);
    this.apexShift = (rnd() - 0.5) * 0.5 * (1 - this.precision);
    this.errorBias = (rnd() - 0.5) * 0.05 * (1.5 - this.precision);

    this.noisePhase = seed * 2.399;
    this.noiseAmp = (1 - this.precision) * 1.5;
    this.drift = 0;
    this.driftTarget = 0;
    this.driftTimer = 0;
    this.driftHold = 0;
    this.driftCooldown = 1.2 + rnd() * 1.4;
    this.driftCornerUsed = false;
    this.blunderLeft = 0;
    this.blunderNext = 4 + rnd() * 10;
    this.blunderKind = 0;
    this.widePull = 0;
    this.wideSide = 1;
    this.lane = 0;
    this.laneTarget = 0;
    this.passSide = 0;
    this.passHold = 0;
    this.passTarget = null;
    this.reactionLeft = 0;
    this.stuckTime = 0;
    this.reverseTime = 0;
    this.targetSpeed = 0;
    this.steerSm = 0;
    this.speedProfile = new Float64Array(track.n);
    this.buildSpeedProfile();
  }

  /** A per-car pace envelope from its own grip, downforce, brakes and power. */
  buildSpeedProfile() {
    const p = this.v.phys;
    const t = this.track;
    const n = t.n;
    const ds = t.ds || 1;
    const gripUse = clamp(this.corner * (this.strictLimits ? (this.v.powertrain?.electric ? 0.60 : 0.69) : 1), 0.38, 0.985);
    const lateralBudget = p.grip * 2.3 * gripUse;
    const cap = p.top * 0.995;

    for (let i = 0; i < n; i++) {
      const curvature = Math.max(Math.abs(t.lineCurv[i]), 1e-6);
      // Downforce increases normal load with speed. Solve v² = a(1 + down*v²)/curvature
      // directly, then cap it at this car's own gearing and power limit.
      const denominator = curvature - lateralBudget * p.down;
      const cornerSpeed = denominator > 1e-6 ? Math.sqrt(lateralBudget / denominator) : cap;
      this.speedProfile[i] = clamp(cornerSpeed, 9, cap);
    }

    const brakeSkill = clamp(this.brakeUse * this.style.brake, 0.4, 0.995);
    for (let pass = 0; pass < 3; pass++) {
      // Brake back from each corner with the car's actual brake and aero-assisted tyre limit.
      for (let step = 0; step < n; step++) {
        const i = (n - 1 - step + n) % n;
        const next = (i + 1) % n;
        const nextSpeed = this.speedProfile[next];
        const tyreBrake = p.grip * 2.3 * 0.62 * (1 + p.down * nextSpeed * nextSpeed);
        const decel = Math.min(p.brake, tyreBrake) * brakeSkill;
        this.speedProfile[i] = Math.min(
          this.speedProfile[i],
          Math.sqrt(nextSpeed * nextSpeed + 2 * decel * ds)
        );
      }

      // Forward propagation prevents asking a low-power car to reach a corner speed it cannot
      // build on the preceding straight; the engine's own top-speed fade is part of the estimate.
      for (let step = 0; step < n; step++) {
        const i = (step + 1) % n;
        const prev = (i - 1 + n) % n;
        const prevSpeed = this.speedProfile[prev];
        const accel = p.base * Math.max(0, 1 - (prevSpeed / p.top) ** 2) * this.throttleUse;
        this.speedProfile[i] = Math.min(
          this.speedProfile[i],
          Math.sqrt(prevSpeed * prevSpeed + 2 * accel * ds)
        );
      }
    }
  }

  /** signed lateral position of the racing line at sample index */
  lineOffsetAt(i) {
    return this.track.lineOffset[i]*(this.strictLimits ? 0.55 : 1);
  }

  // A slow random walk redrawn every couple of seconds, because a driver has a bad corner and a good
  // straight -- a constant error is a misalignment, and it costs the same every lap.
  wander(dt) {
    this.driftTimer -= dt;
    if (this.driftTimer <= 0) {
      this.driftTimer = 1.5 + this.rnd() * 2.5;
      const spread = (1 - this.precision) * 0.8;
      this.driftTarget = (this.rnd() - 0.5) * 2 * spread;
    }
    this.drift = lerp(this.drift, this.driftTarget, 1 - Math.exp(-1.1 * dt));
  }

  // The mistake model, which is the part a player feels as "that driver is human". A corner arrives
  // either slightly committed -- a late brake and a fast entry that runs wide, the classic way to
  // lose a place -- or slightly soft, coasting in and giving the exit away. Both are invisible in the
  // average lap and obvious in the replay, which is the right ratio.
  //
  // A mistake is scheduled at a corner rather than at a random moment. An error on a straight is only
  // a slightly slower straight and nobody can see it; a misjudged brake point puts the car on the
  // grass in front of the grandstand, which is the thing a player remembers.
  mood(dt, atCorner, wideSide) {
    this.blunderLeft = Math.max(0, this.blunderLeft - dt);
    // the excursion is wound in over the entry and let go slowly on the exit, because a car that is
    // wide at the apex does not find the line again by lifting off -- it takes a hundred metres. The
    // side is latched when the mistake starts: the road changes direction inside an S, and a driver
    // who is running wide at the first bend does not suddenly find themselves wide at the second.
    const pullTo = this.blunderLeft > 0 && this.blunderKind === 1 ? 1 : 0;
    if (pullTo) this.wideSide = wideSide;
    this.widePull = lerp(this.widePull, pullTo, 1 - Math.exp(-(pullTo ? 2.4 : 1.0) * dt));
    this.blunderNext -= dt;
    if (this.blunderNext <= 0) {
      this.blunderNext = 8 + this.rnd() * 14;
      if (atCorner && this.blunderRate > 0 && this.rnd() < this.blunderRate * 0.4) {
        this.blunderLeft = 0.6 + this.rnd() * 1.1;
        this.blunderKind = this.rnd() < 0.6 ? 1 : 2;
      }
    }
    return this.blunderLeft > 0 ? this.blunderKind : 0;
  }

  /** Everything within reach of the car, split into the traffic ahead and the car alongside. */
  readTraffic(rivals) {
    const v = this.v;
    const myW = v.spec.body.W * 0.5;
    const myL = v.spec.body.L * 0.5;
    let ahead = null;
    let aheadD = Infinity;
    let aheadSide = 0;
    let gap = Infinity;
    let blocker = null;
    let blockerD = Infinity;
    let blockerGap = Infinity;
    let alongside = null;
    let nearSide = 0;
    let behind = null;
    let behindD = Infinity;
    let behindGap = Infinity;
    let behindSide = 0;
    const nearby = [];
    for (const o of rivals) {
      if (o === v) continue;
      const dx = o.pos.x - v.pos.x;
      const dz = o.pos.z - v.pos.z;
      const d = Math.hypot(dx, dz);
      if (d > 90) continue;
      const along = dx * v.forward.x + dz * v.forward.z;
      const side = dx * v.right.x + dz * v.right.z;
      const reach = myL + o.spec.body.L * 0.5;
      if (d < 55 && Math.abs(side) < this.track.halfWidth * 1.5 && Math.abs(along) < 48) {
        nearby.push({ car: o, along, side });
      }
      // Notice a rival before they are directly in the nose's path. The old narrow corridor only
      // saw a car once it was too late to set up a clean pass, then forgot it as soon as we moved
      // alongside. The larger window is for planning; the narrower `blocker` below is the braking test.
      if (along > 0.5 && Math.abs(side) < myW + o.spec.body.W * 0.5 + 4.2 && d < aheadD) {
        ahead = o;
        aheadD = d;
        aheadSide = side;
        gap = along - reach;
      }
      const laneReach = myW + o.spec.body.W * 0.5 + 1.35;
      if (along > 0.5 && Math.abs(side) < laneReach && d < blockerD) {
        blocker = o;
        blockerD = d;
        blockerGap = along - reach;
      }
      // a car beside the cockpit is the one that decides whether a door can be opened
      if (Math.abs(along) < reach * 1.25 && Math.abs(side) < myW + o.spec.body.W * 0.5 + 0.4
        && (!alongside || Math.abs(side) < Math.abs(nearSide))) {
        alongside = o;
        nearSide = side;
      }
      // and one behind with its nose alongside is the one that decides whether a defence is worth it
      if (along < -0.5 && Math.abs(side) < myW + o.spec.body.W * 0.5 + 4.2 && d < behindD) {
        behind = o;
        behindD = d;
        behindGap = -along - reach;
        behindSide = side;
      }
    }
    return { ahead, gap, aheadSide, blocker, blockerGap, alongside, nearSide, behind, behindGap, behindSide, nearby };
  }

  /** Which side of the car ahead to pass on, held for long enough to be a decision rather than a
   *  twitch, and abandoned as soon as the road in front is clear. */
  passPlan(dt, tr, speed) {
    if (this.passHold > 0) this.passHold -= dt;
    let held = this.passTarget && tr.nearby.find((x) => x.car === this.passTarget);
    if (held) {
      const clearLength = (this.v.spec.body.L + this.passTarget.spec.body.L) * 0.5 + 2.2;
      if (held.along < -clearLength) {
        this.passTarget = null;
        this.passSide = 0;
        this.passHold = 0;
        held = null;
      }
    }
    if (this.passTarget && !held) {
      this.passTarget = null;
      this.passSide = 0;
    }

    const target = held?.car || tr.ahead;
    if (!target || speed < 10) {
      if (held && this.passSide) {
        // Keep the lane until the rear bumper is clear; an immediate return to the racing line is
        // what used to make an otherwise successful pass end in a side swipe.
        this.laneTarget = this.passSide * (2.3 + this.aggression * 0.9);
        return;
      }
      this.passTarget = null;
      this.passSide = 0;
      this.laneTarget = 0;
      return;
    }

    const record = tr.nearby.find((x) => x.car === target);
    const along = record?.along ?? tr.gap;
    const gap = along - (this.v.spec.body.L + target.spec.body.L) * 0.5;
    const passStart = 26 + this.aggression * 9 * this.style.attack;
    if (!this.passTarget && gap < passStart && speed > 18) this.passTarget = target;
    if (this.passTarget) {
      const passRecord = tr.nearby.find((x) => x.car === this.passTarget);
      if (!passRecord) {
        this.passTarget = null;
        this.passSide = 0;
      } else {
        const base = this.lineOffsetAt(this.passTarget.surface.index);
        const width = 2.5 + this.aggression * 0.9;
        const edge = this.track.halfWidth - this.v.spec.body.W * 0.5 - 0.7;
        const clearance = (side) => {
          const lane = clamp(base + side * width, -edge, edge);
          let free = edge - Math.abs(lane);
          for (const other of tr.nearby) {
            if (other.car === this.passTarget || other.along < -5 || other.along > 26) continue;
            const need = this.v.spec.body.W * 0.5 + other.car.spec.body.W * 0.5 + 0.65;
            free = Math.min(free, Math.abs(other.car.surface.lateral - lane) - need);
          }
          return free;
        };
        const left = clearance(-1);
        const right = clearance(1);
        const preferred = Math.abs(passRecord.side) > 0.8 ? -Math.sign(passRecord.side) : 0;
        const score = (side, free) => free + (side === preferred ? 0.45 : 0);
        const best = score(-1, left) >= score(1, right) ? -1 : 1;
        const bestFree = best < 0 ? left : right;
        // Wait for a lane to open instead of turning a blocked pass into a contact. If a rival
        // closes the chosen lane mid-move, switch only when the other side is clearly safer.
        if (!this.passSide || clearance(this.passSide) < -0.15) {
          this.passSide = bestFree > 0.2 ? best : 0;
          this.passHold = 0.45;
        }
        if (this.passSide && this.passHold <= 0 && gap > passStart + 12) {
          this.passTarget = null;
          this.passSide = 0;
        }
        const lane = clamp(base + this.passSide * width, -edge, edge) - base;
        this.laneTarget = lane;
        if (tr.alongside && Math.sign(tr.nearSide) === Math.sign(this.passSide)) {
          this.laneTarget *= lerp(0.3, 0.75, this.aggression);
        }
        return;
      }
    }
    this.laneTarget = 0;
  }

  update(dt, rivals, raceState) {
    const v = this.v;
    const t = this.track;
    const p = v.phys;
    const speed = v.speed;
    const i = v.surface.index;
    const maxSteer = maxSteerAngle(p, speed);

    if (raceState.state !== 'racing') {
      this.driftHold = 0;
      if (raceState.state === 'countdown') {
        this.reactionLeft = raceState.lightsOut
          ? Math.max(0, this.reactionLeft - dt)
          : this.reactionTime * (0.8 + this.rnd() * 0.5) + 0.05;
        if (raceState.lightsOut && this.reactionLeft <= 0) {
          return { throttle: 1, brake: 0, steer: 0, handbrake: false, reverse: false };
        }
      }
      return { throttle: 0, brake: raceState.lightsOut ? 0 : 1, steer: 0, handbrake: false, reverse: false };
    }

    if (this.reactionLeft > 0) {
      this.reactionLeft = Math.max(0, this.reactionLeft - dt);
      return { throttle: 0, brake: 0, steer: 0, handbrake: false, reverse: false };
    }

    this.driftHold = Math.max(0, this.driftHold - dt);
    this.driftCooldown = Math.max(0, this.driftCooldown - dt);

    // --- spun or nosed into a wall: recover. A better driver works out sooner that they are facing
    // the wrong way, which is worth more than it sounds at a hairpin.
    const trackYaw = tangentToYaw(t.tx[i], t.tz[i]);
    const misalign = wrapAngle(trackYaw - v.yaw);
    this.stuckTime = speed < 2.2 ? this.stuckTime + dt : 0;
    const giveUpAfter = lerp(2.6, 1.1, this.precision);
    if ((Math.abs(misalign) > 1.5 || this.stuckTime > giveUpAfter) && this.reverseTime <= 0) {
      this.reverseTime = Math.abs(misalign) > 1.5 ? 0.9 : 0.5;
      this.stuckTime = 0;
    }
    if (this.reverseTime > 0) {
      this.reverseTime -= dt;
      const aim = tangentToYaw(t.tx[i], t.tz[i]);
      const a = wrapAngle(aim - v.yaw);
      return {
        throttle: 0,
        brake: 0,
        steer: clamp(a * 1.4, -1, 1) * (this.reverseTime > 0.25 ? -1 : 1),
        handbrake: false,
        reverse: this.reverseTime > 0.25,
        brakeReverse: true,
      };
    }

    this.wander(dt);
    // Is a corner coming? Read the bend the car is actually aiming to follow, over the ground it
    // will cover in the next second or so: that is where a misjudged brake point costs a place.
    let bend = 0;
    for (let k = 0; k <= 6; k++) bend = Math.max(bend, Math.abs(t.lineCurv[(i + k * 4) % t.n]));
    if (bend < 0.0062 && this.driftHold <= 0) this.driftCornerUsed = false;
    const mood = this.strictLimits ? 0 : this.mood(dt, bend > 0.0055, -Math.sign(this.lineOffsetAt(i)) || 1);
    const tr = this.readTraffic(rivals);
    this.passPlan(dt, tr, speed);
    this.lane = lerp(this.lane, this.laneTarget, 1 - Math.exp(-lerp(1.4, 2.8, this.aggression) * dt));

    // --- giving way. A driver who is about to be lapped, or who is being caught by someone plainly
    // quicker and has neither the aggression to race for it nor the pace to keep them there, steps off
    // the racing line into the corner instead of defending it for four laps. From the cockpit this is
    // what makes a field feel graded: the backmarkers clear the apex and let the quick car by, rather
    // than sitting on the line and pretending not to see anyone in their mirrors.
    const lineSign = Math.sign(this.lineOffsetAt(i));
    const hunted = tr.behind && tr.behindGap < 15 && tr.behind.speed > speed + 2.5;
    const lapped = tr.behind && (tr.behind.progress - v.progress) > 0.3 * t.length;
    if (hunted && lineSign && (lapped || this.aggression < 0.45)) {
      this.lane = lerp(this.lane, -lineSign * 2.8, 1 - Math.exp(-1.8 * dt));
    } else if (hunted && !tr.alongside && this.aggression > 0.55) {
      // A confident driver protects position before the attacker reaches the door. They do not
      // swerve once side by side, which leaves both cars room to race through the corner.
      const cover = Math.sign(tr.behindSide) || lineSign;
      this.lane = lerp(this.lane, cover * 0.7 * this.style.defend, 1 - Math.exp(-1.2 * dt));
    }

    // --- look ahead along the racing line. The length of the look is the apex: a long look winds in
    // early and gives the exit away, a short one late-brakes and cuts. That is a driver's habit, so
    // it is allowed to vary by driver and by class rather than being one number for the field.
    const look = clamp(5.5 + speed * 0.62, 6.5, 26) * this.style.look
      * this.lookAhead * (1 + this.apexShift * 0.5);
    const j = t.idx((i * t.ds + look) % t.length);

    // The limit curve already carries braking and acceleration propagation. A short preview is still
    // useful for a novice, but applying its minimum to every driver counts the same corner twice:
    // once in the backward brake pass and again here, making even the top tier lift well before its
    // braking point. Let precision decide how much of that extra caution the driver keeps.
    const lead = t.idx((i * t.ds + clamp(3 + speed * 0.3, 3, 15)) % t.length);
    const cautious = Math.min(this.speedProfile[i], this.speedProfile[lead]);
    const raw = (this.strictLimits?Math.min(cautious,this.speedProfile[t.idx((i*t.ds+Math.max(15,speed*.7))%t.length)]):lerp(cautious, this.speedProfile[i], this.precision)) * this.paceCommitment;

    // --- traffic decides the ceiling before the corner does: nobody arrives at the back of another
    // car at full pace. Slipstream is the reward for sitting close, and is what turns a queue into a
    // race -- the car behind gets a run and goes for it.
    let ceiling = Infinity;
    let lift = 0;
    let draft = 0;
    if (tr.blocker) {
      const closing = speed - tr.blocker.speed;
      if (tr.blockerGap > 4) draft = clamp((22 - tr.blockerGap) / 18, 0, 1);
      // A car's worth of room, not half of one: the body it is following is four and a half metres
      // long, and a nose that arrives inside that is a contact, not a tow. This is the number that
      // decides whether a queue looks like racing or like a fender-bender.
      ceiling = tr.blocker.speed + clamp((tr.blockerGap - 7) * 1.1, 0, 16);
      if (tr.blockerGap < 9.5 && closing > 2.5) lift = clamp((closing - 2.5) / 7 + (9.5 - tr.blockerGap) / 8, 0, 1);
      if (tr.blockerGap < 5 && closing > 4) lift = 1;
      if (tr.alongside && tr.blockerGap < 12 && closing > 4) lift = Math.max(lift, 0.45 * (1 - this.aggression * 0.6));
    }

    const noise = Math.sin(raceState.clock * 0.6 + this.noisePhase) * this.noiseAmp * 0.35;
    // Scrubbing the apron costs grip, so back out of the throttle instead of holding full pace
    // into the barrier. Sitting a couple of metres off the intended line while still on tarmac is
    // just corner-cutting -- a pursuit line does that by design -- and must not be charged for.
    const wide = v.offTrack * 6;
    // A car with less stability control between it and a spin cannot aim at a corner's full worth
    // mid-corner, where the brakes are off and all that is left under it is the car's own share.
    const assist = clamp(((1 - p.drift) * 2.2) / 0.5, 0, 1);
    const nerveFactor = mood === 1 ? 1 + 0.15 * (1 - this.precision) : mood === 2 ? 0.9 : 1;
    const cornerLine = clamp(
      raw * nerveFactor * lerp(0.9, 1, assist) * (1 + this.errorBias)
        * clamp(1 - wide * 0.12, 0.6, 1) * (1 + draft * 0.035),
      6,
      p.top * 1.02
    );
    const plan = Math.min(cornerLine, ceiling);
    this.targetSpeed = plan;

    // A driver who has over-committed to an entry does not shrink the corner: the front stops fitting
    // inside it and the car leaves the road on the outside. How far outside is exactly what separates
    // one class from another -- a top driver puts a wheel over the white line and is back, an easy one
    // is two metres deep in the grass and pays for it down the whole straight. So the point they aim at
    // during the mistake is put past the edge of the tarmac, and only the worst drivers get there.
    const outSide = this.wideSide || 1;
    const aimLine = this.lineOffsetAt(j) + this.lineBias + this.drift + this.lane + noise;
    const runWideTo = outSide * (t.halfWidth + 0.5 + (1 - this.precision) * 4.5);
    const wantOffset = clamp(
      this.widePull > 0.01 ? lerp(aimLine, runWideTo, this.widePull) : aimLine,
      -t.halfWidth - 2.6, t.halfWidth + 2.6);

    const ax = t.px[j] + t.rx[j] * wantOffset;
    const az = t.pz[j] + t.rz[j] * wantOffset;
    const dx = ax - v.pos.x;
    const dz = az - v.pos.z;
    const d = Math.hypot(dx, dz) || 1;
    const alpha = Math.atan2(
      dx * v.right.x + dz * v.right.z,
      Math.max(0.4, dx * v.forward.x + dz * v.forward.z)
    );
    // Aim the line the car is really travelling along at the point, not the nose. While the rear is
    // away the nose points well inside the corner, and steering where the nose points is the exact
    // mistake that turns a slide into a spin; the slip angle added to the wheel request is the
    // counter-steer.
    const beta = speed > 5 && v.forwardSpeed > 2 ? clamp(wrapAngle(v.yaw - tangentToYaw(v.vx, v.vz)), -0.6, 0.6) : 0;
    const omega = (2 * speed * Math.sin(alpha + beta)) / d;
    // beta here is heading-minus-travel, so the wheel has to be wound the other way by the same
    // amount the nose is off the line it is really following: this term is the counter-steer.
    // The geometry alone is what a rigid car on frictionless wheels would need. A loaded patch slips
    // a few degrees before it bites, so the wheel also has to be wound on in proportion to the
    // cornering load; without that the car settles into a steady understeer metres wide of the line
    // it is aiming at, and pays for it with a slower target speed the whole lap.
    const steerAngle = Math.atan((omega * p.wb) / Math.max(2.5, speed)) - beta * 0.85
      + clamp(0.0055 * omega * speed, -0.12, 0.12);
    const steerWant = clamp(steerAngle / (maxSteer || 1), -1, 1);
    // Hands are not servos. The wheel is wound on at a rate, and a careful driver's is a slower and
    // sloppier rate than a sharp one's -- which is also how a late apex gets missed.
    this.steerSm = lerp(this.steerSm, steerWant, 1 - Math.exp(-lerp(8, 20, this.precision) * dt));
    const steer = this.steerSm;

    // --- speed control. Braking authority is the single most physical difference between a good
    // driver and a nervous one: the tyre circle is there for both, but only one of them spends all
    // of it, and the difference shows up as forty metres of entry rather than as a number.
    const err = plan - speed;
    const authority = clamp(
      lerp(0.55, 1, this.nerve) * this.brakeUse * this.style.brake * (mood === 1 ? 0.8 : 1),
      this.strictLimits ? 0.9 : 0,
      1
    );
    let throttle = 0;
    let brake = 0;
    if (err > 0.5) throttle = clamp(err / 4.5, 0.12, 1);
    else if (err < -0.5) brake = clamp(-err / 5.5, 0.15, 1) * authority;
    else throttle = 0.35;
    // A low-tier driver's pedal is deliberately conservative once the car is moving, but cutting
    // the first few metres of throttle can leave the gearbox below its torque threshold forever.
    // Give every car a clean launch, then blend into the tier's normal pedal ceiling.
    const launchBlend = clamp((speed - 7) / 10, 0, 1);
    const pedalCeiling = lerp(1, this.throttleUse, launchBlend);
    throttle = clamp(throttle * pedalCeiling * (1 - lift), 0, 1);
    if (lift > 0.85 && speed > 12) { throttle = 0; brake = Math.max(brake, 0.25); }

    // Braking and cornering are spent out of one circle, and asking for both at once means the tyres
    // choose how to divide it -- and under braking the weight is on the nose, so the choice always
    // falls on the light rear, which lets go sideways rather than pushing wide. A driver brakes
    // hardest with the wheel straight and lets the pressure off as it winds on. That trail is what
    // separates a car that settles into a corner from one that arrives sideways, and how much trail
    // a driver will use is precisely what `nerve` means.
    brake *= clamp(1 - lerp(1.25, 0.55, this.nerve) * Math.abs(steer), 0.25, 1);

    // --- the car's attitude, and what a driver does about it. Braking moves the weight onto the nose
    // and takes it off the tail, and a tail with nothing on it stops answering the wheel and comes
    // round. The answer is not a correction but a release -- off the brake, which puts the weight
    // back where it can steer, and off the throttle, which stops driving the tail round -- and it is
    // applied in proportion from the first few degrees rather than switched on once the car has
    // already gone. A switch is the difference between a car that settles and one that snakes.
    const unease = clamp((Math.abs(v.slip) - 0.12) / 0.38, 0, 1);
    const save = lerp(0.55, 1, this.precision);
    brake *= 1 - unease * save;
    throttle *= 1 - 0.65 * unease * save;

    // A clean racing line at 100 km/h is not enough to produce a visible slide. Keep a short,
    // deliberate rear rotation in medium-speed corners, and let the better tiers hold it long
    // enough for the tyre model to build slip. The old 28 m/s ceiling excluded almost every corner
    // at Hard/Insane pace, so those drivers never drifted despite having a high drift-skill value.
    // More forgiving rally cars get a little more speed and entry-brake room; every other car can
    // still rotate the rear when the corner and traffic leave enough space.
    // A handbrake slide is an advanced manoeuvre, not a difficulty-tier animation. Novice and
    // normal drivers were applying it with roughly 0.2 skill; on low-grip hypercars the short lock
    // became a long spin that could leave them stranded off-track. Let those tiers make ordinary
    // line errors, while Hard/Insane drivers earn the right to initiate a controlled slide.
    const driftCapable = !this.strictLimits && this.driftSkill >= 0.35;
    const driftSpeedLimit = p.offroad >= 0.8 ? 42 : 38;
    const driftPlanLimit = p.offroad >= 0.8 ? 47 : 42;
    const driftOpportunity = driftCapable && bend > 0.0072 && speed > 14 && speed < driftSpeedLimit
      && plan < driftPlanLimit && Math.abs(steer) > 0.20 && brake < 0.32
      && Math.abs(v.slip) < 0.28 && v.offTrack < 0.08
      && !tr.alongside && (!tr.blocker || tr.blockerGap > 12);
    if (driftOpportunity && !this.driftCornerUsed && this.driftCooldown <= 0 && this.driftHold <= 0) {
      this.driftCornerUsed = true;
      if (this.rnd() < this.driftSkill) {
        // A race-line correction should rotate the rear without holding the handbrake until the
        // car has scrubbed away the whole exit. Earlier tests showed a brief command persisting as
        // several seconds of visible slip and carrying Hard drivers over the road edge.
        const duration = 0.22 + this.driftSkill * (p.offroad >= 0.8 ? 0.36 : 0.25);
        this.driftHold = duration * (0.9 + this.rnd() * 0.2);
        this.driftCooldown = 3.2 + this.rnd() * 1.2;
      }
    }
    const handbrake = this.driftHold > 0;
    if (handbrake) {
      brake = 0;
      throttle = Math.max(throttle, 0.52 + this.driftSkill * 0.18);
    }

    return { throttle, brake, steer, handbrake, reverse: false };
  }
}
