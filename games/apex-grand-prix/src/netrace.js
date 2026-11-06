import { speedAt } from './tuning.js';
/** Race protocol on top of the relay.

    The world is built from numbers that never wander: track.js, cars.js, vehicle.js and ai.js
    contain no Math.random at all, so every machine in the room assembles the identical track,
    the identical cars and the identical AI from the same settings. What has to cross the wire is
    so snapshots carry each car's pose and race book in compact values, thirty times a second.

    One machine is the authority (the host: it runs the physics and the race clock). A phone runs
    its own car locally so the steering feels wired to the thumb, and lets the host's snapshots
    pull it back into line whenever the two have drifted apart. */

import { clamp, wrapAngle, damp } from './utils.js';
import { specById } from './cars.js';

const STATES = ['idle', 'countdown', 'racing', 'paused', 'finished'];

/** Field order inside a snapshot's per-car array. Integers, scaled: a float in JSON costs a dot
 *  and eight characters, and none of these quantities need centimetre precision. */
const F = {
  ID: 0, X: 1, Z: 2, YAW: 3, VX: 4, VZ: 5, WHEEL: 6, STEER: 7, THR: 8, BRK: 9,
  GEAR: 10, RPM: 11, LAPS: 12, POS: 13, BEST: 14, LAST: 15, LAPSTART: 16, OFF: 17, DRIFT: 18, FLAGS: 19,
  DRAGDIST: 20, DRAGTIME: 21, TRAP: 22, FINISH: 23,
};
const WIDTH = 24;
/** Fields that are counts or flags, so lerping between two snapshots has to keep the newer one. */
const DISCRETE = new Set([F.ID, F.GEAR, F.LAPS, F.POS, F.FLAGS, F.DRAGTIME, F.TRAP, F.FINISH]);

const PARKED = Object.freeze({ throttle: 0, brake: 1, steer: 0, handbrake: false, reverse: false });

const PULSE = { reset: 1, shiftUp: 2, shiftDown: 4, horn: 8 };

/** Car ids inside a snapshot have to mean the same car on every machine. The host's own car is 1,
 *  an AI is 100 plus its index, and a phone is 1000 plus the relay's connection number, so the
 *  three bands cannot collide however many connections the server has handed out. */
const LOCAL_NID = 1;
const AI_NID = 100;
const seatNid = (connId) => 1000 + (connId % 900);

function encodeCar(car, id) {
  return [
    id,
    Math.round(car.pos.x * 100),
    Math.round(car.pos.z * 100),
    Math.round(car.yaw * 1000),
    Math.round(car.vx * 100),
    Math.round(car.vz * 100),
    Math.round(car.steer * 1000),
    Math.round(clamp(car.steerInput, -1, 1) * 1000),
    Math.round(clamp(car.throttle, 0, 1) * 1000),
    Math.round(clamp(car.brake, 0, 1) * 1000),
    car.gear | 0,
    Math.round(clamp(car.rpm, 0, 1) * 1000),
    car.lapsDone | 0,
    car.position | 0,
    Math.round((car.bestLap || 0) / 100),
    Math.round((car.lapTimes?.[car.lapTimes.length - 1] || 0) / 100),
    Math.round((car.lapStart || 0) * 10),
    Math.round(clamp(car.offTrack, 0, 1) * 100),
    Math.round(clamp(car.drifting, 0, 1) * 100),
    (car.started ? 1 : 0) | (car.finished ? 2 : 0) | (car.handbrake ? 4 : 0) | (car.overRev ? 8 : 0) | (car.falseStart ? 16 : 0),
    Math.round((car.dragDistanceM || 0) * 100),
    Math.round(car.dragTimeMs || 0),
    Math.round(car.dragTrapSpeedKmh || 0),
    Math.round(car.finishTime || 0),
  ];
}

/** Where the car is and how its body is loaded -- everything the mesh and the dust need. */
function applyPose(car, v) {
  car.pos.x = v[F.X] / 100;
  car.pos.z = v[F.Z] / 100;
  car.yaw = v[F.YAW] / 1000;
  car.vx = v[F.VX] / 100;
  car.vz = v[F.VZ] / 100;
  car.refreshFrames();
  const p = car.track.project(car.pos.x, car.pos.z, car.surface.index, car.surface);
  car.pos.y = p.y;
  car.meshDirty = true;
  car.steer = v[F.WHEEL] / 1000;
  car.steerInput = v[F.STEER] / 1000;
  car.throttle = v[F.THR] / 1000;
  car.brake = v[F.BRK] / 1000;
  car.gear = v[F.GEAR];
  car.rpm = v[F.RPM] / 1000;
  const motor = car.powertrain;
  car.drivenWheelSpeed = car.gear > 0 && car.gear <= motor?.gears
    ? Math.max(Math.abs(car.speed || 0), speedAt(motor, motor.idle + car.rpm * (motor.redline - motor.idle), car.gear))
    : Math.abs(car.speed || 0);
  car.offTrack = v[F.OFF] / 100;
  car.drifting = v[F.DRIFT] / 100;
  car.driftState = v[F.DRIFT] / 100;
  car.handbrake = !!(v[F.FLAGS] & 4);
  car.overRev = !!(v[F.FLAGS] & 8);
}

/** The race book: laps, position, times. The host owns these, so even a predicted car takes them. */
function applyBook(car, v, track, mode = 'circuit') {
  // Interpolation can still contain pre-finish frames. Only a new grid resets a completed result.
  if (car.finished && !(v[F.FLAGS] & 2)) return;
  car.lapsDone = v[F.LAPS];
  car.lap = v[F.LAPS] + 1;
  car.position = v[F.POS];
  car.bestLap = v[F.BEST] * 100;
  const lastMs = v[F.LAST] * 100;
  const newest = car.lapTimes?.[car.lapTimes.length - 1] || 0;
  if (lastMs && Math.abs(lastMs - newest) > 5) {
    car.lapTimes = car.lapTimes || [];
    car.lapTimes.push(lastMs);
  }
  car.lapStart = v[F.LAPSTART] / 10;
  car.started = !!(v[F.FLAGS] & 1);
  car.finished = !!(v[F.FLAGS] & 2);
  car.falseStart = !!(v[F.FLAGS] & 16);
  car.dragDistanceM = v[F.DRAGDIST] / 100;
  car.dragTimeMs = v[F.DRAGTIME] || 0;
  car.dragPenaltyMs = car.falseStart ? 1000 : 0;
  car.dragTrapSpeedKmh = v[F.TRAP] || 0;
  if (mode === 'drag') {
    car.finishTime = car.dragTimeMs;
    car.progress = car.dragDistanceM;
  } else {
    if (car.finished) car.finishTime = v[F.FINISH] || Math.round(car.lapStart * 1000);
    car.progress = car.lapsDone * track.length + car.surface.s - (car.started ? 0 : track.length);
  }
}

/** The last few snapshots of one car and the straight line between the pair that brackets a time.

    A phone draws at 60 Hz and hears from the host at 30 Hz, with a short jitter buffer, so the
    moment it wants to draw sits *before* the older of the two newest frames. Keeping only two would
    clamp every draw to that older pose and the field would visibly step once per snapshot -- hence
    the short history. */
class Feed {
  constructor(history = 400) {
    this.buf = [];
    this.history = history;
  }

  push(at, v) {
    const buf = this.buf;
    buf.push({ at, v });
    while (buf.length > 2 && at - buf[0].at > this.history) buf.shift();
    if (buf.length > 12) buf.shift();
  }

  /** The state the host had `lag` ms ago. A short bounded prediction bridges the time between
   *  snapshots; once the prediction window ends, a stalled connection holds its last pose. */
  sample(now, lag) {
    const buf = this.buf;
    if (!buf.length) return null;
    const t = now - lag;
    const newest = buf[buf.length - 1];
    if (t >= newest.at) {
      const ahead = Math.min(120, t - newest.at);
      if (ahead <= 0) return newest.v;
      const out = newest.v.slice();
      const seconds = ahead / 1000;
      // Position and velocity use the same centimetre scale in the wire format.
      out[F.X] += out[F.VX] * seconds;
      out[F.Z] += out[F.VZ] * seconds;
      if (buf.length > 1) {
        const previous = buf[buf.length - 2];
        const span = newest.at - previous.at;
        if (span > 1) {
          const yawDelta = wrapAngle((newest.v[F.YAW] - previous.v[F.YAW]) / 1000);
          const yawRate = clamp(yawDelta * 1000 / span, -3.5, 3.5);
          out[F.YAW] += yawRate * ahead;
        }
      }
      return out;
    }
    if (buf.length < 2) return newest.v;
    let i = buf.length - 2;
    while (i > 0 && buf[i].at > t) i--;
    if (buf[i].at > t) return buf[i].v;
    const a = buf[i];
    const b = buf[i + 1];
    const span = b.at - a.at;
    if (span < 1) return b.v;
    const k = clamp((t - a.at) / span, 0, 1);
    const out = new Array(WIDTH);
    for (let j = 0; j < WIDTH; j++) {
      out[j] = DISCRETE.has(j) ? b.v[j] : a.v[j] + (b.v[j] - a.v[j]) * k;
    }
    // yaw lives on a circle: lerping 359 deg to 1 deg would spin the car the long way round
    out[F.YAW] = a.v[F.YAW] + wrapAngle((b.v[F.YAW] - a.v[F.YAW]) / 1000) * 1000 * k;
    return out;
  }

  get age() {
    const last = this.buf[this.buf.length - 1];
    return last ? performance.now() - last.at : 1e9;
  }
}

/** Pull a locally driven car back onto the host's version of the same car.

    Both machines integrate the same physics with the same input, so they agree to within the
    collision shoves each one applied that the other did not see. That is why this is a spring and
    not a reset: a correction you can feel is a correction that fights the thumb. */
function reconcile(car, v, dt) {
  const hx = v[F.X] / 100;
  const hz = v[F.Z] / 100;
  const dx = hx - car.pos.x;
  const dz = hz - car.pos.z;
  const err = Math.hypot(dx, dz);
  if (err > 9) {
    // the two have lost each other completely -- a respawn, a reset, a phone that was paused
    car.placeAt(hx, hz, v[F.YAW] / 1000);
    car.vx = v[F.VX] / 100;
    car.vz = v[F.VZ] / 100;
    car.refreshFrames();
    return true;
  }
  if (err > 0.25) {
    const k = 1 - Math.exp(-2.6 * dt);
    car.pos.x += dx * k;
    car.pos.z += dz * k;
  }
  const dyaw = wrapAngle(v[F.YAW] / 1000 - car.yaw);
  if (Math.abs(dyaw) > 0.012) car.yaw += dyaw * (1 - Math.exp(-3.2 * dt));
  car.refreshFrames();
  car.vx = damp(car.vx, v[F.VX] / 100, 2.4, dt);
  car.vz = damp(car.vz, v[F.VZ] / 100, 2.4, dt);
  const p = car.track.project(car.pos.x, car.pos.z, car.surface.index, car.surface);
  car.pos.y = p.y;
  car.meshDirty = true;
  return false;
}

function formatMs(ms) {
  if (!ms) return '--:--.---';
  const m = Math.floor(ms / 60000);
  const s = Math.floor((ms % 60000) / 1000);
  const t = Math.floor(ms % 1000);
  return `${m}:${String(s).padStart(2, '0')}.${String(t).padStart(3, '0')}`;
}

// ---------------------------------------------------------------------- host

export class HostRace {
  constructor(race, link, opts = {}) {
    this.race = race;
    this.link = link;
    this.role = 'host';
    this.guest = false;
    this.hostPlays = opts.hostPlays !== false;
    this.rate = opts.rate || 30;
    this.seats = new Map();
    this.onSeats = opts.onSeats || (() => {});
    this._acc = 0;
    this.stats = { sent: 0, bytes: 0, hz: 0, kbps: 0, _t: performance.now(), _n: 0, _b: 0 };

    link.onMessage = (d, from) => this.receive(d, from);
    link.onPeer = (m) => {
      if (m.ev === 'leave') this.release(m.id);
      this.onSeats?.();
    };
    race.net = this;
  }

  get active() {
    return !!this.link?.online;
  }

  get seatsList() {
    return [...this.seats.values()];
  }

  /** «ПК играет» / «только сервер» is a switch the menu can throw at any time. */
  setHostPlays(on) {
    this.hostPlays = !!on;
    this.race.setField();
    this.publish();
  }

  /** A phone asked to be put on the grid. */
  claim(connId, meta = {}) {
    if (!connId) return null;
    if (this.seats.has(connId)) {
      this.publish();
      return this.seats.get(connId);
    }
    const capacity = this.race.settings.mode === 'drag' ? 1 : 8;
    if (this.seats.size >= capacity) {
      this.link.sendOne({ k: 'full', why: capacity === 1 ? 'drag-duel' : 'room-full' }, connId);
      return null;
    }
    const spec = specById(meta.car) || specById('veloce');
    const seat = {
      id: connId,
      nid: seatNid(connId),
      name: String(meta.name || 'игрок').slice(0, 14),
      car: spec.id,
      paint: clamp(meta.paint | 0, 0, 9),
      since: performance.now(),
    };
    this.seats.set(connId, seat);
    this.race.setField();
    this.race.hud?.toast(`${seat.name} в игре`, 'info', 2000);
    this.publish();
    this.event({ e: 'join', n: seat.name });
    return seat;
  }

  release(connId) {
    const seat = this.seats.get(connId);
    if (!seat) return;
    this.seats.delete(connId);
    this.event({ e: 'leave', n: seat.name });
    this.race.setField();
    this.publish();
    this.race.hud?.toast(`${seat.name} вышел`, 'info', 2000);
  }

  /** The field as one machine must build it: who is in it, on which car, and who is AI.
   *  `you` is the reader's own car id, so a phone can tell its cockpit from the ghosts. */
  rosterMessage(toConn) {
    return {
      k: 'ros',
      s: this.race.cars.map((car) => ({
        i: car.nid,
        k: car.remote ? 'r' : car.local ? 'l' : 'a',
        n: car.name,
        c: car.spec.id,
        p: car.paintIndex ?? 0,
      })),
      g: {
        lp: this.race.laps,
        cd: this.race.settings.difficulty,
        tr: this.race.settings.transmission,
        md: this.race.settings.mode || 'circuit',
        tk: this.race.track.id,
        dm: this.race.dragDistanceM || 402.336,
      },
      you: toConn == null ? null : seatNid(toConn),
    };
  }

  send(d, to) {
    if (to) this.link?.sendOne?.(d, to);
    else this.link?.send?.(d);
  }

  /** Every seat gets its own copy, because every seat needs to know which car is theirs. */
  publish() {
    for (const id of this.seats.keys()) this.send(this.rosterMessage(id), id);
  }

  event(d) {
    this.link?.send?.({ k: 'ev', ...d });
  }

  cmd(c, extra) {
    this.link?.send?.({ k: 'c', c, ...extra });
  }

  receive(d, from) {
    if (!d || typeof d !== 'object') return;
    if (d.k === 'hey') {
      const seat = this.claim(from, { name: d.n, car: d.c, paint: d.p });
      if (seat) this.send(this.rosterMessage(from), from);
      return;
    }
    if (d.k === 'ask') {
      this.send(this.rosterMessage(from), from);
      return;
    }
    const seat = this.seats.get(from);
    const car = seat ? this.race.carByNid(seat.nid) : null;
    if (!car) return;
    if (d.k === 'in') {
      car.remoteInput = {
        throttle: clamp((d.t || 0) / 1000, 0, 1),
        brake: clamp((d.b || 0) / 1000, 0, 1),
        steer: clamp((d.q || 0) / 1000, -1, 1),
        handbrake: !!d.h,
        reverse: !!d.r,
      };
      car.remoteAge = 0;
      car.remoteDragIntent = !!d.fs;
      // The client tags input sampled before its green light. Apply the penalty as soon as that
      // packet arrives, even if network delay carried it across the host's green transition.
      if (d.fs && this.race.settings.mode === 'drag' && !car.falseStart) {
        car.falseStart = true;
        car.dragPenaltyMs = 1000;
        this.race.hud?.toast(`${car.name}: фальстарт · штраф +1,000 с`, 'warn', 2400);
        if (this.race.state === 'countdown') {
          this.race.hud?.setLights(this.race.lights, 'drag', true);
          this.race.syncDragTree?.(this.race.lights, true);
        }
      }
      const pulses = d.p || 0;
      const fresh = pulses & ~(car.remotePulses || 0);
      if (fresh & PULSE.reset) this.race.respawnCar(car);
      if (fresh & PULSE.shiftUp) this.race.shiftCar(car, true);
      if (fresh & PULSE.shiftDown) this.race.shiftCar(car, false);
      if (fresh & PULSE.horn) this.race.audio?.horn?.();
      car.remotePulses = pulses;
      if (!car.remoteSeen) {
        car.remoteSeen = true;
        this.race.hud?.toast(`${car.name} поехал`, 'info', 1500);
      }
      return;
    }
    if (d.k === 'meta' && d.n) {
      const name = String(d.n).slice(0, 14);
      if (name !== car.name) {
        car.name = name;
        seat.name = name;
        this.publish();
      }
    }
  }

  /** A phone that stopped talking parks itself, or the car runs on its last input forever. */
  watchCar(car, dt) {
    if (!car.remote) return;
    car.remoteAge = (car.remoteAge || 0) + dt;
    if (car.remoteAge > 1.4 && !car.remoteParked) {
      car.remoteParked = true;
      car.remoteInput = { ...PARKED };
      this.race.hud?.toast(`${car.name}: нет ввода`, 'warn', 1500);
    } else if (car.remoteAge <= 1.4) {
      car.remoteParked = false;
    }
  }

  update(dt) {
    for (const car of this.race.cars) this.watchCar(car, dt);
    this._acc += dt;
    const step = 1 / this.rate;
    if (this._acc < step) return;
    this._acc = Math.min(this._acc - step, step);
    this.broadcast();
  }

  broadcast() {
    const link = this.link;
    const race = this.race;
    if (!link?.online || !race.cars.length || !this.seats.size) return;
    const msg = {
      k: 'snap',
      t: Math.round(race.clock * 100),
      st: STATES.indexOf(race.state),
      li: race.lights,
      rc: Math.round(race.raceClock * 1000),
      dg: Math.round((race.dragGoAt || 0) * 1000),
      lp: race.laps,
      q: race.cars.map((c) => encodeCar(c, c.nid)),
    };
    const text = JSON.stringify(msg);
    if (!link.sendText(text)) return;
    this.stats.sent++;
    this.stats.bytes += text.length;
    this.stats._n++;
    this.stats._b += text.length;
    const now = performance.now();
    if (now - this.stats._t >= 1000) {
      this.stats.hz = Math.round((this.stats._n * 1000) / (now - this.stats._t));
      this.stats.kbps = Math.round((this.stats._b * 8) / (now - this.stats._t));
      this.stats._t = now;
      this.stats._n = 0;
      this.stats._b = 0;
    }
  }

  stop() {
    this.link?.close?.();
    this.race.net = null;
  }
}

// -------------------------------------------------------------------- client

export class ClientRace {
  constructor(race, link, opts = {}) {
    this.race = race;
    this.link = link;
    this.role = 'client';
    this.guest = true;
    this.you = null;
    this.opts = opts;
    this.roster = null;
    this.feeds = new Map();
    this.lag = opts.lag ?? 100;
    this.autoLag = opts.lag == null;
    this.inputRate = opts.inputRate || 30;
    this._accIn = 0;
    this.lastSnap = 0;
    this.snaps = 0;
    this.snapHz = 0;
    this.kbps = 0;
    this._hzT = performance.now();
    this._hzN = 0;
    this._hzB = 0;
    this.hostDown = false;
    this.jitter = 0;
    this._lastGap = 50;
    race.hud?.setOnlineNotice?.('connecting');

    link.onMessage = (d) => this.receive(d);
    link.onWelcome = (m) => {
      this.you = m.id;
      this.sendHello();
    };
    link.onHostGone = () => {
      this.hostDown = true;
      race.hud?.setOnlineNotice?.('hostGone');
      race.hud?.toast('Хост закрыл комнату', 'warn', 2600);
    };
    race.net = this;
  }

  get active() {
    return !!this.link?.online && !!this.roster;
  }

  sendHello() {
    this.link?.sendOne({ k: 'hey', n: this.link.name, c: this.opts?.car, p: this.opts?.paint }, 'host');
  }

  configure(opts) {
    this.opts = { ...this.opts, ...opts };
    if ('lag' in opts) {
      // 'auto' hands the buffer back to the jitter estimate; a number pins it
      this.autoLag = opts.lag == null;
      if (opts.lag) this.lag = opts.lag;
    }
    if (opts.inputRate) this.inputRate = opts.inputRate;
    if (this.link?.online) this.sendHello();
  }

  receive(d) {
    if (!d || typeof d !== 'object') return;
    const race = this.race;
    if (d.k === 'ros') {
      this.roster = d;
      this.you = d.you ?? this.you;
      this.hostDown = false;
      const mode = d.g?.md === 'drag' ? 'drag' : 'circuit';
      const trackId = d.g?.tk || race.settings.trackId;
      if (mode !== race.settings.mode || trackId !== race.track.id || (d.g?.dm && d.g.dm !== race.dragDistanceM)
        || d.g?.cd !== race.settings.difficulty || d.g?.lp !== race.settings.laps || d.g?.tr !== race.settings.transmission
        || race.settings.careerEventId) {
        race.applySettings({
          mode,
          trackId,
          dragDistanceM: d.g?.dm,
          laps: d.g?.lp || race.laps,
          difficulty: d.g?.cd || race.settings.difficulty,
          transmission: d.g?.tr || race.settings.transmission,
          careerEventId: '',
          careerRewardScale: 1,
        });
      }
      race.buildFromRoster(d);
      race.hud?.show(true);
      if (race.state === 'idle') race.hud?.touch?.show(false);
      const notice = race.state === 'idle' ? 'waiting'
        : race.state === 'countdown' ? 'starting'
          : race.state === 'paused' ? 'paused' : '';
      race.hud?.setOnlineNotice?.(notice);
      return;
    }
    if (d.k === 'snap') {
      this.acceptSnapshot(d);
      return;
    }
    if (d.k === 'ev') {
      this.acceptEvent(d);
      return;
    }
    if (d.k === 'c') {
      this.acceptCommand(d);
      return;
    }
    if (d.k === 'full') race.hud?.toast(
      d.why === 'drag-duel' ? 'Драг-комната уже занята: дуэль рассчитана на двух пилотов.' : 'В комнате уже восемь пилотов',
      'warn', 2600
    );
  }

  acceptSnapshot(msg) {
    const race = this.race;
    const now = performance.now();
    const gap = this.lastSnap ? now - this.lastSnap : 50;
    // arrival spacing is the jitter a phone can actually feel, and the buffer has to swallow it
    this.jitter = damp(this.jitter, Math.abs(gap - this._lastGap), 0.25, 1);
    this._lastGap = gap;
    this.lastSnap = now;
    this.snaps++;
    this._hzN++;
    this._hzB += JSON.stringify(msg).length;
    if (now - this._hzT >= 1000) {
      this.snapHz = Math.round((this._hzN * 1000) / (now - this._hzT));
      this.kbps = Math.round((this._hzB * 8) / (now - this._hzT));
      this._hzT = now;
      this._hzN = 0;
      this._hzB = 0;
    }

    // Arrival time already includes the network path. Adding half the RTT again only makes the
    // remote field look older; size the buffer from snapshot jitter and bridge the remainder above.
    if (this.autoLag) this.lag = clamp(42 + this.jitter * 1.6, 42, 130);

    const want = STATES[clamp(msg.st | 0, 0, STATES.length - 1)] || 'idle';
    // Results use the latest authoritative book even while the rendered poses stay interpolated.
    for (const value of msg.q || []) {
      const car = race.carByNid(value[F.ID]);
      if (car) applyBook(car, value, race.track, race.settings.mode);
    }
    race.rankFromNet();
    race.raceClock = (msg.rc || 0) / 1000;
    if (msg.dg != null) race.dragGoAt = msg.dg / 1000;
    race.laps = msg.lp || race.laps;
    if (want !== race.state) this.followState(want, msg.li);
    if (want === 'countdown' && msg.li != null && msg.li !== this._lights) {
      this._lights = msg.li;
      race.lights = msg.li;
      race.hud?.setLights(msg.li, race.settings.mode, !!race.player?.falseStart);
      if (race.settings.mode === 'drag') race.syncDragTree?.(msg.li, race.cars.some((car) => car.falseStart));
      if (msg.li > 0 && msg.li < 5) race.audio?.countdownStep?.(msg.li);
    }

    for (const v of msg.q || []) {
      const car = race.carByNid(v[F.ID]);
      if (!car) continue;
      let feed = this.feeds.get(car.nid);
      if (!feed) this.feeds.set(car.nid, (feed = new Feed()));
      feed.push(now, v);
    }
    race.showLocalFinish?.();
  }

  /** Put every car where the host said it was, on the phone's own frame.

      Doing this only when a snapshot lands would move the field at 20 Hz while the screen draws at
      60, and a thumb can feel that as everybody else teleporting forward twice a second. */
  poseCars(dt) {
    const race = this.race;
    if (!this.roster) return;
    const now = performance.now();
    for (const [nid, feed] of this.feeds) {
      const car = race.carByNid(nid);
      if (!car) continue;
      const posed = feed.sample(now, this.lag);
      if (!posed) continue;
      if (car.local) {
        const jumped = reconcile(car, posed, dt);
        applyBook(car, posed, race.track, race.settings.mode);
        car.gear = posed[F.GEAR];
        if (jumped) car.lapTimes = [];
      } else {
        applyPose(car, posed);
        applyBook(car, posed, race.track, race.settings.mode);
      }
      if (car.local && car.finished) race.input.setEnabled(false);
    }
    race.rankFromNet();
    if (race.player) {
      race.lapClock = Math.max(0, (race.raceClock - (race.player.lapStart || 0)) * 1000);
      race.finished = race.cars.some((c) => c.local && c.finished);
    }
  }

  /** The client mirrors the host's race flow instead of running its own lights and clock. */
  followState(want, lights) {
    const race = this.race;
    const before = race.state;
    race.state = want;
    if (want === 'countdown') {
      race.lights = lights ?? 0;
      race.lightsOut = false;
      race.input.setEnabled(false);
      race.hud?.show(true);
      // Drag needs a visible tree: the guest reacts to the same amber sequence as the host.
      race.hud?.setOnlineNotice?.(race.settings.mode === 'drag' ? '' : 'starting');
    } else if (want === 'racing') {
      race.lightsOut = true;
      race.lights = 5;
      race.input.setEnabled(!race.player?.finished);
      race.hud?.show(true);
      race.hud?.setOnlineNotice?.('');
      if (race.settings.mode === 'drag') {
        race.hud?.setLights(4, 'drag');
        race.syncDragTree?.(4);
        setTimeout(() => {
          race.hud?.hideLights();
          race.syncDragTree?.(-1);
        }, 520);
      } else race.hud?.hideLights();
      if (before === 'countdown') race.hud?.centerMessage('ПОЕХАЛИ!', '', 900);
    } else if (want === 'paused') {
      race.input.setEnabled(false);
      race.hud?.setOnlineNotice?.('paused');
    } else if (want === 'finished') {
      race.input.setEnabled(false);
      race.hud?.setOnlineNotice?.('');
      if (before !== 'finished' && !race.localResultsShown) race.audio?.finishFanfare?.(race.player?.position || 1);
      if (race.player?.local && race.player.finished) race.localResultsShown = true;
    } else if (want === 'idle') {
      race.input.setEnabled(false);
      race.hud?.show(false);
      race.hud?.setOnlineNotice?.('');
      race.syncDragTree?.(-1);
    }
    if (before !== want) race.hooks?.onState?.(want);
  }

  acceptEvent(d) {
    const race = this.race;
    const hud = race.hud;
    const mine = d.i != null && d.i === race.player?.nid;
    if (d.e === 'lap' && mine) {
      hud?.toast(d.best ? `Лучший круг ${formatMs(d.t)}` : `Круг ${d.n}: ${formatMs(d.t)}`, d.best ? 'best' : 'info');
      if (d.left === 1) hud?.centerMessage('ПОСЛЕДНИЙ КРУГ', 'Атакуй!', 1600);
      else if (d.left === 2) hud?.centerMessage('Предпоследний круг', '', 1200);
      race.audio?.lapChime?.();
    } else if (d.e === 'join' || d.e === 'leave') {
      hud?.toast(`${d.n} ${d.e === 'join' ? 'в игре' : 'вышел'}`, 'info', 2000);
    } else if (d.e === 'toast') {
      hud?.toast(d.x, 'info', 2000);
    } else if (d.e === 'count') {
      race.audio?.countdownStep?.(d.n);
    } else if (d.e === 'last') {
      hud?.centerMessage('ПОСЛЕДНИЙ КРУГ', 'Атакуй!', 1600);
    }
  }

  acceptCommand(d) {
    const race = this.race;
    if (d.c === 'menu') {
      this.feeds.clear();
      race.state = 'idle';
      race.hud?.show(false);
      race.hooks?.onState?.('idle');
    } else if (d.c === 'grid') {
      this.feeds.clear();
      race.beginRaceSession?.();
      race.placeOnGrid();
      race.clearMarks?.();
    }
  }

  /** The thumb's own frame: glide the field, then send what the local input is doing. */
  update(dt) {
    const race = this.race;
    if (this.lastSnap && performance.now() - this.lastSnap > 1500 && !this.hostDown) {
      this.hostDown = true;
      race.hud?.toast('Хост молчит: ждём кадры', 'warn', 2200);
    }
    this.poseCars(dt);
    if (!this.roster) return;
    this._accIn += dt;
    const step = 1 / this.inputRate;
    if (this._accIn < step) return;
    this._accIn = Math.min(this._accIn - step, step);
    const input = race.input;
    const fwd = race.player?.forwardSpeed || 0;
    const drive = input.driveInput(fwd);
    let pulses = 0;
    for (const key of ['reset', 'shiftUp', 'shiftDown', 'horn']) {
      if (race.pulseTaken?.[key]) pulses |= PULSE[key];
    }
    this.link?.sendOne({
      k: 'in',
      q: Math.round(clamp(drive.steer, -1, 1) * 1000),
      t: Math.round(clamp(drive.throttle, 0, 1) * 1000),
      b: Math.round(clamp(drive.brake, 0, 1) * 1000),
      h: drive.handbrake ? 1 : 0,
      r: drive.reverse ? 1 : 0,
      p: pulses,
      fs: race.settings.mode === 'drag' && race.state === 'countdown' && input.throttle > 0.18 ? 1 : 0,
    }, 'host');
    this.inflight = drive;
  }

  stop() {
    this.link?.close?.();
    this.race.net = null;
  }
}

export { STATES, F, WIDTH, PULSE, Feed, applyPose, applyBook, encodeCar, formatMs };
export { LOCAL_NID, AI_NID, seatNid, PARKED };
