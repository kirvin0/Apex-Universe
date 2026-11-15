/** A finite presentation-only tween. Settling never changes saved game state. */
export class FrameTween {
  constructor({ requestFrame = (fn) => requestAnimationFrame(fn), cancelFrame = (id) => cancelAnimationFrame(id) } = {}) {
    this.requestFrame = requestFrame;
    this.cancelFrame = cancelFrame;
    this.frame = null;
    this.update = null;
  }
  get running() { return this.update !== null; }
  play(update, { duration = 1800, delay = 160, immediate = false } = {}) {
    this.finish();
    if (immediate) { update(1); return; }
    this.update = update;
    update(0);
    let start;
    const tick = (now) => {
      if (!this.update) return;
      start ??= now;
      const t = Math.min(1, Math.max(0, (now - start - delay) / Math.max(1, duration)));
      // Ease out, while still landing exactly at the committed totals.
      this.update(1 - (1 - t) ** 3);
      if (t < 1) this.frame = this.requestFrame(tick);
      else { this.frame = null; this.update = null; }
    };
    this.frame = this.requestFrame(tick);
  }
  finish() {
    if (this.frame !== null) this.cancelFrame(this.frame);
    this.frame = null;
    const update = this.update;
    this.update = null;
    update?.(1);
  }
}

export class MenuMotion {
  constructor() {
    this.tween = new FrameTween();
    this.animations = new Set();
    this.preference = globalThis.matchMedia?.('(prefers-reduced-motion: reduce)');
    this.preference?.addEventListener('change', () => { if (this.reduced) this.finish(); });
    document.addEventListener?.('visibilitychange', () => { if (document.hidden) this.finish(); });
  }
  get reduced() { return !!this.preference?.matches || !!document.hidden; }
  finish() {
    this.tween.finish();
    for (const animation of this.animations) animation.cancel();
    this.animations.clear();
  }
  reveal(element, index = 0, emphasis = false) {
    if (this.reduced || !element?.animate) return;
    const animation = element.animate(
      [{ opacity: 0, transform: `translateY(${emphasis ? 16 : 10}px)` }, { opacity: 1, transform: 'translateY(0)' }],
      { duration: emphasis ? 540 : 360, delay: emphasis ? 1120 + Math.min(index, 3) * 140 : Math.min(index, 7) * 45, easing: 'cubic-bezier(.2,.75,.2,1)', fill: 'backwards' });
    this.animations.add(animation);
    animation.finished.then(() => this.animations.delete(animation), () => this.animations.delete(animation));
  }
  enter(screen, name) {
    this.finish();
    if (!screen || ['race', 'loading'].includes(name)) return;
    const elements = screen.querySelectorAll('.screen-head,.home-title,.home-launch,.mode-tile,.track-card,.career-league-card,.career-overview,.career-event,.career-contract,.career-next-goal,.sponsor-card,.venue-program,.apex-tabs,#garage-preview-stage,.car-card,#car-stats,#car-career-note,.apex-settings>.setting,.ws-toolbar,.engineering-summary,.engineering-module,.engineering-lab,.engineering-passport,.ws-side,.keys-card,.result-hero-copy,.result-position,.recap-progress,.recap-stat,.results-table-wrap');
    [...elements].slice(0, 18).forEach((element, index) => this.reveal(element, index));
  }
}
