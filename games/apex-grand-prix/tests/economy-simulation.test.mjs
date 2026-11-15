import test from 'node:test';
import assert from 'node:assert/strict';
const {simulateBeginner,simulateCampaign,simulateRecurringIncome}=await import('../tools/audit-career-economy.mjs');
test('repeatable sponsor payouts do not make short drag duels the dominant income path',()=>{
  const circuit=simulateRecurringIncome('circuit'),drag=simulateRecurringIncome('drag');
  assert.ok((drag.xp/30)/(circuit.xp/205)<1.2,JSON.stringify({circuit,drag}));
  assert.ok((drag.credits/30)/(circuit.credits/205)<1.2,JSON.stringify({circuit,drag}));
});
test('a varied podium path can buy its first car within six races without daily rewards',()=>{
  const result=simulateBeginner();assert.ok(result.firstCarRace>=3&&result.firstCarRace<=6,JSON.stringify(result.history));
  assert.ok(result.profile.ownedCars.includes('veloce'));assert.ok(result.profile.credits>=0);
});
test('ordinary last-place finishes can still reach a first car without daily rewards',()=>{
  const result=simulateBeginner({lastPlace:true});assert.ok(result.firstCarRace&&result.firstCarRace<=10,JSON.stringify(result.history));
});
test('a campaign buys legal cars, reaches all leagues and can finish the full garage',()=>{
  const result=simulateCampaign();
  assert.deepEqual(Object.keys(result.leagueReachedAt),['rookie','bronze','silver','gold','apex-elite'],JSON.stringify(result.history.slice(-8)));
  assert.ok(result.allEventsRace&&result.allEventsRace<=100,JSON.stringify(result.history.slice(-8)));
  assert.ok(result.allCarsRace&&result.allCarsRace<=160,`Full garage race: ${result.allCarsRace}`);
  assert.equal(result.profile.ownedCars.length,10);assert.ok(result.profile.credits>=0);
});
