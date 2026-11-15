import { LEAGUES, careerLevel, leaguePromotionProgress, xpIntoLevel } from './career.js';

const nonnegative = (value) => Math.max(0, Math.floor(Number(value) || 0));
export function captureProgress(profile) {
  return {
    xp: nonnegative(profile.xp), credits: nonnegative(profile.credits),
    leagueId: profile.leagueProgress?.unlockedLeague || 'rookie',
    leagues: Object.fromEntries(LEAGUES.map((league) => {
      const progress = leaguePromotionProgress(profile, league.id);
      return [league.id, { id: league.id, name: league.name, points: progress.points,
        goal: league.promotionPoints, podiums: progress.podiums, podiumGoal: league.promotionPodiums,
        trialWon: progress.trialWon }];
    })),
  };
}

export function raceProgression(before, after, reward) {
  const leagueId = reward.leagueFeedback?.leagueId || before.leagueId;
  const leagueBefore = before.leagues[leagueId];
  const league = after.leagues[leagueId];
  return {
    before, after, previousLevel: careerLevel(before.xp), level: careerLevel(after.xp),
    xpGained: Math.max(0, after.xp - before.xp), creditsGained: Math.max(0, after.credits - before.credits),
    league, currentLeague: after.leagues[after.leagueId],
    ratingBefore: leagueBefore.points, ratingAfter: league.points,
    ratingGained: Math.max(0, league.points - leagueBefore.points),
    ratingReason: reward.leagueFeedback?.reason || 'free-race',
    promotion: reward.leaguePromotion || null,
  };
}

export function sampleProgression(model, fraction) {
  const t = Math.min(1, Math.max(0, Number(fraction) || 0));
  const xpGained = Math.round(model.xpGained * t);
  const xp = model.before.xp + xpGained;
  return { xp, xpGained, creditsGained: Math.round(model.creditsGained * t),
    ratingGained: Math.round(model.ratingGained * t),
    rating: model.ratingBefore + Math.round(model.ratingGained * t),
    rank: xpIntoLevel(xp), maxLevel: careerLevel(xp) === 99 };
}
