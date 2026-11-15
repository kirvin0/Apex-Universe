import test from 'node:test';
import assert from 'node:assert/strict';
const noop = () => {};
const ctx = new Proxy({ createLinearGradient: () => ({ addColorStop: noop }), createRadialGradient: () => ({ addColorStop: noop }) }, { get: (t, k) => t[k] || noop });
globalThis.document = { createElement: () => ({ getContext: () => ctx }) };
globalThis.window = { innerWidth: 1280, innerHeight: 720, devicePixelRatio: 1 };
Object.defineProperty(globalThis, 'navigator', { value: { maxTouchPoints: 0 }, configurable: true });
const career = await import('../src/career.js');
const motion = await import('../src/progression.js').catch(() => ({}));
function requireModel() { assert.equal(typeof motion.captureProgress, 'function', 'progression snapshots must be implemented'); }
const result = { carId: 'aurora', trackId: 'apex-park', position: 1, participants: 8, opponents: 7, laps: 3, difficulty: 'normal', bestLapMs: 65000, offTrackSeconds: 0 };

test('snapshots are isolated from the real saved reward transaction', () => {
  requireModel();
  const profile = career.createCareer();
  const before = motion.captureProgress(profile);
  const reward = career.recordCareerRace(profile, result);
  const after = motion.captureProgress(profile);
  const model = motion.raceProgression(before, after, reward);
  assert.equal(before.xp, 0);
  assert.equal(model.xpGained, reward.xp);
  assert.equal(model.creditsGained, reward.credits);
  assert.deepEqual(motion.sampleProgression(model, 0).rank, career.xpIntoLevel(before.xp));
  assert.equal(motion.sampleProgression(model, 1).xp, profile.xp);
  assert.equal(motion.sampleProgression(model, 1).creditsGained, reward.credits);
  assert.equal(model.ratingGained, 0);
  assert.equal(model.ratingReason, 'free-race');
  profile.leagueProgress.ratingByLeague.rookie = 999;
  assert.equal(before.leagues.rookie.points, 0);
});

test('multiple level boundaries and maximum level retain exact XP', () => {
  requireModel();
  const profile = career.createCareer();
  profile.xp = career.xpForLevel(2) - 10;
  const before = motion.captureProgress(profile);
  profile.xp = career.xpForLevel(5) + 137;
  const model = motion.raceProgression(before, motion.captureProgress(profile), {});
  assert.equal(model.previousLevel, 1);
  assert.equal(model.level, 5);
  for (const t of [0, .1, .4, .8, 1]) {
    const frame = motion.sampleProgression(model, t);
    assert.equal(frame.rank.level, career.careerLevel(frame.xp));
    assert.ok(frame.rank.progress >= 0 && frame.rank.progress <= 1);
  }
  profile.xp = career.xpForLevel(99) + 100000;
  const max = motion.sampleProgression(motion.raceProgression(before, motion.captureProgress(profile), {}), 1);
  assert.equal(max.rank.level, 99);
  assert.equal(max.maxLevel, true);
  assert.equal(max.xp, profile.xp);
});

test('league snapshots use actual promotion and identical repeats do not invent rating', () => {
  requireModel();
  const profile = career.createCareer();
  // Three real distinct podiums reach the rating threshold and required control-event win.
  career.recordCareerRace(profile, { ...result, eventId: 'drift-invitational', driftSeconds: 20 });
  career.recordCareerRace(profile, { ...result, eventId: 'drag-open-night', mode: 'drag', opponents: 1, participants: 2, dragTimeMs: 11000 });
  const before = motion.captureProgress(profile);
  const reward = career.recordCareerRace(profile, { ...result, eventId: 'club-sprint' });
  const after = motion.captureProgress(profile);
  const model = motion.raceProgression(before, after, reward);
  assert.equal(model.league.id, 'rookie');
  assert.equal(model.ratingGained, reward.leagueFeedback.ratingAdded);
  assert.equal(model.promotion?.to, reward.leaguePromotion?.to);
  assert.equal(model.promotion?.to, 'bronze');
  const repeatBefore = motion.captureProgress(profile);
  const repeat = career.recordCareerRace(profile, { ...result, eventId: 'club-sprint' });
  const repeatModel = motion.raceProgression(repeatBefore, motion.captureProgress(profile), repeat);
  assert.equal(repeatModel.ratingGained, 0);
  assert.equal(repeatModel.promotion, null);
  assert.equal(repeatModel.league.id, 'rookie');
  assert.equal(repeatModel.currentLeague.id, after.leagueId);
});
