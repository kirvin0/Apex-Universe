import test from 'node:test';
import assert from 'node:assert/strict';
const { FrameTween, MenuMotion } = await import('../src/ui-motion.js').catch(() => ({}));
function scheduler() {
  let id = 0;
  const queue = new Map();
  return { requestFrame: (f) => { queue.set(++id, f); return id; }, cancelFrame: (i) => queue.delete(i),
    tick: (time) => { const callbacks = [...queue.values()]; queue.clear(); callbacks.forEach((f) => f(time)); },
    pending: () => queue.size };
}
test('a completed tween lands exactly at one and stops requesting frames', () => {
  assert.equal(typeof FrameTween, 'function');
  const clock = scheduler(); const frames = [];
  const tween = new FrameTween(clock);
  tween.play((v) => frames.push(v), { duration: 100, delay: 0 });
  clock.tick(0); clock.tick(50); clock.tick(100);
  assert.equal(frames[0], 0); assert.equal(frames.at(-1), 1);
  assert.ok(frames.some((v) => v > 0 && v < 1)); assert.equal(clock.pending(), 0);
});
test('leaving or replacing a tween settles exact values and cancels old frames', () => {
  assert.equal(typeof FrameTween, 'function');
  const clock = scheduler(); const old = [], next = [];
  const tween = new FrameTween(clock);
  tween.play((v) => old.push(v)); clock.tick(0); clock.tick(100);
  tween.play((v) => next.push(v));
  assert.equal(old.at(-1), 1);
  tween.finish(); const count = next.length; clock.tick(10000);
  assert.equal(next.at(-1), 1); assert.equal(next.length, count); assert.equal(clock.pending(), 0);
});
test('reduced motion shows final values without scheduling animation', () => {
  assert.equal(typeof FrameTween, 'function');
  const clock = scheduler(); const frames = [];
  const tween = new FrameTween(clock);
  tween.play((v) => frames.push(v), { immediate: true });
  assert.deepEqual(frames, [1]); assert.equal(clock.pending(), 0);
});

test('hiding the page or switching reduced motion settles a running recap', () => {
  const previousDocument = globalThis.document, previousMatchMedia = globalThis.matchMedia;
  const listeners = new Map();
  const preference = { matches: false, addEventListener: (name, fn) => listeners.set('preference', fn) };
  globalThis.document = { hidden: false, addEventListener: (name, fn) => listeners.set(name, fn) };
  globalThis.matchMedia = () => preference;
  try {
    const clock = scheduler(), frames = [];
    const motion = new MenuMotion(); motion.tween = new FrameTween(clock);
    motion.tween.play((v) => frames.push(v)); clock.tick(0); clock.tick(400);
    preference.matches = true; listeners.get('preference')();
    assert.equal(frames.at(-1), 1); assert.equal(clock.pending(), 0);
    preference.matches = false;
    motion.tween.play((v) => frames.push(v)); clock.tick(1000);
    document.hidden = true; listeners.get('visibilitychange')();
    assert.equal(frames.at(-1), 1); assert.equal(clock.pending(), 0);
  } finally { globalThis.document = previousDocument; globalThis.matchMedia = previousMatchMedia; }
});
