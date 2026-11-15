import assert from 'node:assert/strict';
import test from 'node:test';
import { TRACKS, TrackData } from '../src/track.js';

test('all track centreline samples, including the closing edge, keep an even spacing', () => {
  for (const definition of TRACKS) {
    const track = new TrackData(definition);
    assert.ok(track.n > 500, `${track.id}: missing centreline samples`);
    assert.ok(track.gateStep > 0, `${track.id}: invalid checkpoint spacing`);
    for (let i = 0; i < track.n; i++) {
      const next = (i + 1) % track.n;
      const distance = Math.hypot(
        track.px[next] - track.px[i],
        track.py[next] - track.py[i],
        track.pz[next] - track.pz[i],
      );
      assert.ok(Number.isFinite(distance), `${track.id}: non-finite sample ${i}`);
      assert.ok(distance > track.ds * 0.85 && distance < track.ds * 1.15,
        `${track.id}: ${distance.toFixed(3)} m gap at sample ${i}`);
    }
  }
});
