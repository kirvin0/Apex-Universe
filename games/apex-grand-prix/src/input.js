import { clamp } from './utils.js';

const KEYMAP = {
  KeyW: 'up', ArrowUp: 'up',
  KeyS: 'down', ArrowDown: 'down',
  KeyA: 'left', ArrowLeft: 'left',
  KeyD: 'right', ArrowRight: 'right',
  Space: 'hand',
  ShiftLeft: 'shiftUp',
  ShiftRight: 'shiftUp',
  ControlLeft: 'shiftDown',
  ControlRight: 'shiftDown',
  KeyC: 'camera',
  KeyR: 'reset',
  KeyP: 'pause',
  Escape: 'pause',
  Tab: 'standings',
  KeyM: 'mute',
  KeyH: 'horn',
  KeyL: 'auxLights',
  Enter: 'confirm',
};

export class InputManager {
  constructor() {
    this.keys = new Set();
    this.pressed = new Set();
    this.steer = 0;
    this.throttle = 0;
    this.brake = 0;
    this.handbrake = false;
    this.reverse = false;
    this.touch = { steer: 0, steerActive: false, throttle: 0, brake: 0, hand: false };
    this.touchSteerWasActive = false;
    this.touchPedalWasActive = false;
    this.gamepad = null;
    this.enabled = true;
    this.keyboardRace = true;
    this.wheel = 0;

    window.addEventListener('keydown', (e) => {
      if (!this.keyboardRace || e.defaultPrevented) return;
      const target = e.target;
      if (target.closest?.('input,select,textarea,[contenteditable],dialog')) return;
      if (target.closest?.('button,a') && ['Tab','Space','Enter'].includes(e.code)) return;
      const a = KEYMAP[e.code];
      if (!a) return;
      if (e.code === 'Tab' || e.code === 'Space' || e.code.startsWith('Arrow')) e.preventDefault();
      if (!this.keys.has(a)) this.pressed.add(a);
      this.keys.add(a);
    });
    window.addEventListener('keyup', (e) => {
      const a = KEYMAP[e.code];
      if (a) this.keys.delete(a);
    });
    window.addEventListener('blur', () => this.keys.clear());
    window.addEventListener('gamepadconnected', (e) => { this.gamepad = e.gamepad; });
  }

  setKeyboardContext(race) {
    if (race === this.keyboardRace) return;
    this.keyboardRace = race;
    this.keys.clear();
    this.pressed.clear();
  }

  isDown(action) {
    return this.keys.has(action);
  }

  consume(action) {
    const had = this.pressed.has(action);
    this.pressed.delete(action);
    return had;
  }

  clearActions() {
    this.pressed.clear();
  }

  sample(dt) {
    const k = this.keys;
    const t = this.touch;
    let gp = null;
    if (navigator.getGamepads) {
      const pads = navigator.getGamepads();
      gp = pads.find((p) => p && p.connected) || null;
    }

    const up = k.has('up') || t.throttle > 0.02;
    const down = k.has('down') || t.brake > 0.02;
    const left = k.has('left');
    const right = k.has('right');
    const hand = k.has('hand') || t.hand;

    // keys are either/or, a thumb is a position: whichever is talking, the two add up and clamp
    const keySteer = (right ? 1 : 0) - (left ? 1 : 0);
    let steerTarget = clamp(keySteer + (t.steer || 0), -1, 1);
    let analog = null;
    if (gp) {
      const ax = gp.axes[0] || 0;
      if (Math.abs(ax) > 0.12) analog = ax;
      steerTarget = clamp(steerTarget + (analog || 0), -1, 1);
      const rt = gp.buttons[7]?.value || gp.buttons[0]?.value || 0;
      const lt = gp.buttons[6]?.value || gp.buttons[1]?.value || 0;
      if (rt > 0.05 || lt > 0.05) {
        this._gpThrottle = rt;
        this._gpBrake = lt;
      }
      if (gp.buttons[0]?.pressed) this.pressed.add('confirm');
      if (gp.buttons[3]?.pressed) this.pressed.add('camera');
      if (gp.buttons[12]?.pressed) this.pressed.add('shiftUp');
      if (gp.buttons[13]?.pressed) this.pressed.add('shiftDown');
      if (gp.buttons[9]?.pressed) this.pressed.add('pause');
    }

    const throttleRaw = Math.max(up ? 1 : 0, t.throttle || 0, gp ? this._gpThrottle || 0 : 0);
    const brakeRaw = Math.max(down ? 1 : 0, t.brake || 0, gp ? this._gpBrake || 0 : 0);
    const touchSteerActive = !!t.steerActive;
    const touchPedalsActive = t.throttle > 0.02 || t.brake > 0.02;

    // A virtual steering pad already supplies an analog thumb position. Filtering it here adds
    // a second layer of lag on top of the car's handling. Keep the direct path for one frame
    // after release so the thumb recentres immediately, while keyboard steering stays smooth.
    if (touchSteerActive || this.touchSteerWasActive) {
      this.steer = steerTarget;
    } else {
      const rate = steerTarget === 0 ? 6.5 : Math.abs(steerTarget) > Math.abs(this.steer) ? 8.5 : 5;
      this.steer += clamp(steerTarget - this.steer, -1, 1) * Math.min(1, rate * dt);
      if (analog != null) this.steer = analog;
    }

    // Touch pedals are hold buttons: immediate response makes acceleration and braking
    // predictable on phones. Preserve the prior release frame as a direct zero as well.
    if (touchPedalsActive || this.touchPedalWasActive) {
      this.throttle = throttleRaw;
      this.brake = brakeRaw;
    } else {
      this.throttle += (throttleRaw - this.throttle) * Math.min(1, 14 * dt);
      this.brake += (brakeRaw - this.brake) * Math.min(1, 14 * dt);
    }
    this.touchSteerWasActive = touchSteerActive;
    this.touchPedalWasActive = touchPedalsActive;
    this.handbrake = hand || (gp ? !!gp.buttons[5]?.pressed : false);
    return this;
  }

  /** Player drive input, resolved against the car's current direction. */
  driveInput(forwardSpeed) {
    let throttle = this.enabled ? this.throttle : 0;
    let brake = this.enabled ? this.brake : 0;
    let reverse = false;
    if (brake > 0.15 && forwardSpeed < 1.0) {
      reverse = true;
      brake = 0;
    }
    if (!this.enabled) { throttle = 0; brake = 0; }
    return { throttle, brake, steer: this.enabled ? this.steer : 0, handbrake: this.handbrake && this.enabled, reverse };
  }

  setEnabled(on) {
    this.enabled = on;
    if (!on) {
      this.throttle = 0; this.brake = 0; this.steer = 0; this.handbrake = false;
      this.touchSteerWasActive = false;
      this.touchPedalWasActive = false;
    }
  }
}
