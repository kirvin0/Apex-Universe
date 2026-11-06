/** Thumb controls.

    A phone has no keyboard, and the two things that make a screen racer unusable are a steering
    input that jumps the moment the thumb lands and a button that stays held because its pointerup
    went somewhere else. Both are designed out here:

      * steering is an analog thumb position -- the arc reads the thumb's offset from the middle
        of its own pad, the wheel reads how far the thumb swung around it -- and the vehicle's
        handling turns it into motion without a second input filter;
      * every finger owns a pointerId and captures it, so the release arrives even when the thumb
        has slid a metre off the button, and a window-wide blur, tab-hide or orientation change
        dumps every held control at once.

    Two steering styles, picked in the menu: "arc" for a thumb that likes to sit still and slide,
    "wheel" for a thumb that likes to turn something. */

const ARC_DEAD = 0.14;      // fraction of the pad radius that counts as "centre"
const WHEEL_LOCK = Math.PI * 0.55;  // thumb sweep, at the rim, that equals full lock
const AUX = [
  { key: 'camera', label: 'ВИД', hint: 'сменить камеру' },
  { key: 'reset', label: 'СБРОС', hint: 'вернуться на трассу' },
  { key: 'standings', label: 'ТАБЛИЦА', hint: 'протокол гонки' },
  { key: 'pause', label: 'ПАУЗА', hint: 'пауза' },
  { key: 'fullscreen', label: 'ЭКРАН', hint: 'полноэкранный режим' },
];

export function isTouchLayout() {
  const coarse = window.matchMedia?.('(pointer: coarse)').matches;
  const touchy = (navigator.maxTouchPoints || 0) > 0 && window.innerWidth < 1200;
  return coarse || touchy;
}

function el(tag, cls, text) {
  const n = document.createElement(tag);
  if (cls) n.className = cls;
  if (text != null) n.textContent = text;
  return n;
}

export class TouchControls {
  constructor(box, input, opts = {}) {
    this.box = box;
    this.input = input;
    this.style = opts.style === 'wheel' ? 'wheel' : 'arc';
    this.onAction = opts.onAction || (() => {});
    // The pad writes straight into the object the InputManager samples each frame, so a thumb on
    // the screen and a hand on the keyboard go through exactly one door.
    this.state = input.touch || (input.touch = { steer: 0, steerActive: false, throttle: 0, brake: 0, hand: false });
    this.fingers = new Map();
    this.wheelAccum = 0;
    if (!this.box) return;
    this.build();
    this.setStyle(this.style);
    this.bindLeakGuards();
  }

  build() {
    this.box.classList.add('tc-root');
    this.box.innerHTML = '';

    // ---- steering
    this.steerBox = el('div', 'tc-steer');
    this.arc = el('div', 'tc-arc');
    this.arc.appendChild(el('i', 'tc-arc-fill'));
    this.knob = el('i', 'tc-knob');
    this.arc.appendChild(this.knob);
    this.wheel = el('div', 'tc-wheel');
    const rim = el('div', 'tc-wheel-rim');
    rim.append(el('i', 'spoke a'), el('i', 'spoke b'), el('i', 'spoke c'), el('i', 'hub'));
    this.wheel.appendChild(rim);
    this.wheelHint = el('div', 'tc-wheel-hint', '← →');
    this.wheel.append(this.wheelHint);
    this.steerBox.append(this.arc, this.wheel, el('div', 'tc-tag', 'руль'));
    this.box.appendChild(this.steerBox);

    // ---- pedals
    this.pedalBox = el('div', 'tc-pedals');
    this.gas = el('button', 'tc-pedal tc-gas');
    this.gas.type = 'button';
    this.gas.setAttribute('aria-label', 'Удерживайте, чтобы ускориться');
    this.gas.append(el('b', null, 'ГАЗ'), el('i', 'tc-fill'));
    this.brake = el('button', 'tc-pedal tc-brake');
    this.brake.type = 'button';
    this.brake.setAttribute('aria-label', 'Удерживайте, чтобы тормозить');
    this.brake.append(el('b', null, 'ТОРМОЗ'), el('i', 'tc-fill'));
    this.hand = el('button', 'tc-hand', 'ручник');
    this.hand.type = 'button';
    this.hand.setAttribute('aria-label', 'Удерживайте ручник');
    this.pedalBox.append(this.brake, this.gas, this.hand);
    this.box.appendChild(this.pedalBox);

    // ---- auxiliary, out of the way at the top edge between the HUD blocks
    this.aux = el('div', 'tc-aux');
    this.auxToggle = el('button', 'tc-aux-toggle', '⋯');
    this.auxToggle.type = 'button';
    this.auxToggle.setAttribute('aria-label', 'Дополнительные действия');
    this.auxToggle.setAttribute('aria-expanded', 'false');
    this.auxToggle.setAttribute('aria-controls', 'touch-action-buttons');
    this.auxToggle.dataset.aux = 'more';
    this.aux.appendChild(this.auxToggle);
    this.auxActions = el('div', 'tc-aux-actions');
    this.auxActions.id = 'touch-action-buttons';
    for (const a of AUX) {
      const b = el('button', 'tc-aux-btn', a.label);
      b.type = 'button';
      b.title = a.hint;
      b.setAttribute('aria-label', a.hint);
      if (a.key === 'fullscreen') b.setAttribute('aria-pressed', 'false');
      b.dataset.aux = a.key;
      this.auxActions.appendChild(b);
    }
    this.aux.appendChild(this.auxActions);
    this.box.appendChild(this.aux);
    this.syncFullscreen = () => {
      const active = !!(document.fullscreenElement || document.webkitFullscreenElement);
      const button = this.auxActions?.querySelector('[data-aux="fullscreen"]');
      button?.setAttribute('aria-pressed', String(active));
      button?.classList.toggle('active', active);
    };
    document.addEventListener('fullscreenchange', this.syncFullscreen);
    document.addEventListener('webkitfullscreenchange', this.syncFullscreen);

    this.bind(this.steerBox, 'steer');
    this.box.addEventListener('selectstart', (e) => e.preventDefault());
    this.box.addEventListener('contextmenu', (e) => e.preventDefault());
    for (const [node, key] of [[this.gas, 'throttle'], [this.brake, 'brake'], [this.hand, 'hand']]) {
      this.bind(node, key);
      node.addEventListener('contextmenu', (e) => e.preventDefault());
    }
    this.aux.addEventListener('pointerdown', (e) => {
      const b = e.target.closest('[data-aux]');
      if (!b) return;
      e.preventDefault();
      this.activateAux(b.dataset.aux);
    });
    this.aux.addEventListener('keydown', (e) => {
      if (e.key !== 'Enter' && e.key !== ' ') return;
      const b = e.target.closest('[data-aux]');
      if (!b) return;
      e.preventDefault();
      this.activateAux(b.dataset.aux);
    });
  }

  activateAux(key) {
    if (key === 'more') {
      const open = !this.aux.classList.contains('open');
      this.aux.classList.toggle('open', open);
      this.auxToggle?.setAttribute('aria-expanded', String(open));
      return;
    }
    this.aux.classList.remove('open');
    this.auxToggle?.setAttribute('aria-expanded', 'false');
    this.onAction(key);
  }

  /** One press, one finger, and the finger keeps its button even when it leaves it. */
  bind(node, key) {
    node.style.touchAction = 'none';
    node.addEventListener('pointerdown', (e) => {
      if (e.pointerType === 'mouse') return;   // a desktop click belongs to the keyboard
      e.preventDefault();
      try {
        node.setPointerCapture(e.pointerId);
      } catch {
        /* capture is a nicety; the release guards below do not depend on it */
      }
      // `angle` starts empty on purpose: the rim position a thumb happens to land on is the centre
      // of the turn, not a steering command. Seeding it to 0 would snap the wheel ~80% over the
      // instant a finger touches the top of the rim.
      const rec = { id: e.pointerId, node, key, x: e.clientX, y: e.clientY, angle: null };
      this.fingers.set(e.pointerId, rec);
      node.classList.add('down');
      if (key === 'steer') {
        this.state.steerActive = true;
        this.pressSteer(rec);
      }
      else this.setHold(key, true);
    });
    node.addEventListener('pointermove', (e) => {
      const rec = this.fingers.get(e.pointerId);
      if (!rec) return;
      e.preventDefault();
      rec.x = e.clientX;
      rec.y = e.clientY;
      if (rec.key === 'steer') this.pressSteer(rec);
    });
    const lift = (e) => {
      if (!this.fingers.has(e.pointerId)) return;
      e.preventDefault?.();
      const rec = this.fingers.get(e.pointerId);
      this.fingers.delete(e.pointerId);
      rec.node.classList.remove('down');
      this.recalc();
    };
    node.addEventListener('pointerup', lift);
    node.addEventListener('pointercancel', lift);
    node.addEventListener('lostpointercapture', lift);
  }

  anyFinger(key) {
    for (const f of this.fingers.values()) if (f.key === key) return true;
    return false;
  }

  setHold(key, on) {
    this.state[key] = key === 'hand' ? on : on ? 1 : 0;
    const node = key === 'throttle' ? this.gas : key === 'brake' ? this.brake : key === 'hand' ? this.hand : null;
    if (node) node.classList.toggle('held', on);
    if (node?.classList.contains('tc-pedal')) {
      node.querySelector('.tc-fill')?.style.setProperty('--p', on ? '1' : '0');
    }
  }

  pressSteer(rec) {
    const rect = this.steerBox.getBoundingClientRect();
    const cx = rect.left + rect.width / 2;
    const cy = rect.top + rect.height / 2;
    const R = Math.max(24, rect.width / 2);
    const dx = rec.x - cx;
    const dy = rec.y - cy;
    if (this.style === 'arc') {
      const dead = R * ARC_DEAD;
      const span = Math.max(8, R - dead);
      this.state.steer = Math.max(-1, Math.min(1, (Math.abs(dx) - dead) / span)) * Math.sign(dx);
    } else {
      // Turning a wheel: how far the thumb swung, weighted by how far out it swung. A thumb that
      // lands on the hub barely moves the car; one on the rim moves it fully -- which is also what
      // stops a jittery press near the centre from reading as a fast sawing steer.
      const a = Math.atan2(dy, dx);
      const r = Math.min(1, Math.hypot(dx, dy) / R);
      if (rec.angle == null) rec.angle = a;
      let delta = a - rec.angle;
      while (delta > Math.PI) delta -= Math.PI * 2;
      while (delta < -Math.PI) delta += Math.PI * 2;
      rec.angle = a;
      this.wheelAccum += delta * r;
      this.wheelAccum = Math.max(-WHEEL_LOCK, Math.min(WHEEL_LOCK, this.wheelAccum));
      this.state.steer = this.wheelAccum / WHEEL_LOCK;
    }
    this.paintSteer();
  }

  paintSteer() {
    const s = this.state.steer;
    if (this.knob) this.knob.style.setProperty('--sx', `${(50 + s * 38).toFixed(1)}%`);
    if (this.arc) this.arc.style.setProperty('--st', s.toFixed(3));
    if (this.wheel) this.wheel.style.setProperty('--turn', `${(s * 150).toFixed(1)}deg`);
  }

  setStyle(next) {
    this.style = next === 'wheel' ? 'wheel' : 'arc';
    this.wheelAccum = 0;
    // Embedded or stale page markup can omit the touch root. Settings must not turn that into a
    // fatal `null.dataset` error while the rest of the 3D game is usable.
    if (this.box) this.box.dataset.steer = this.style;
    this.steerBox?.classList.toggle('wheel', this.style === 'wheel');
    this.steerBox?.classList.toggle('arc', this.style === 'arc');
  }

  show(on) {
    this.box?.classList.toggle('on', !!on);
    if (!on) this.releaseAll();
  }

  /** Held buttons must never outlive the screen that held them. */
  releaseAll() {
    for (const f of this.fingers.values()) f.node.classList.remove('down');
    this.fingers.clear();
    this.state.steer = 0;
    this.state.steerActive = false;
    this.state.throttle = 0;
    this.state.brake = 0;
    this.state.hand = false;
    this.wheelAccum = 0;
    for (const n of [this.gas, this.brake, this.hand]) n?.classList.remove('held');
    for (const n of [this.gas, this.brake]) n?.querySelector('.tc-fill')?.style.setProperty('--p', '0');
    this.paintSteer();
  }

  bindLeakGuards() {
    const dump = () => this.releaseAll();
    window.addEventListener('blur', dump);
    document.addEventListener('visibilitychange', () => {
      if (document.hidden) dump();
    });
    window.addEventListener('orientationchange', () => setTimeout(dump, 120));
    // A finger can also leave through the browser's own gesture (swipe-back, control centre), which
    // fires no pointerup on us at all.
    const tidy = (e) => {
      if (!this.fingers.has(e.pointerId)) return;
      const rec = this.fingers.get(e.pointerId);
      this.fingers.delete(e.pointerId);
      rec.node.classList.remove('down');
      this.recalc();
    };
    window.addEventListener('pointerup', tidy);
    window.addEventListener('pointercancel', tidy);
  }

  /** Anything nobody is touching any more goes to rest. */
  recalc() {
    for (const key of ['throttle', 'brake']) if (!this.anyFinger(key)) this.setHold(key, false);
    if (!this.anyFinger('hand')) this.setHold('hand', false);
    if (!this.anyFinger('steer')) {
      this.state.steer = 0;
      this.state.steerActive = false;
      this.wheelAccum = 0;
    }
    this.paintSteer();
  }
}
