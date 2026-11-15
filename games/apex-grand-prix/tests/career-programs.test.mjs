import test from 'node:test';
import assert from 'node:assert/strict';
const p = await import('../src/career-programs.js').catch(() => ({}));
function profile() {
  assert.equal(typeof p.createPrograms, 'function', 'persistent driving programs must exist');
  return {credits:900,xp:0,ownedCars:['aurora'],leagueProgress:{unlockedLeague:'rookie'},programs:p.createPrograms()};
}
const result = {carId:'aurora',trackId:'apex-park',mode:'circuit',position:2,participants:4,opponents:3,bestLapMs:80000};
const context = {competitive:true,clean:true,goalMet:true};
const sponsorAwards = (r) => r.awards.filter((a)=>a.kind==='sponsor');

test('sponsor choices preserve progress, pay once, and only completed deals can renew', () => {
  const state=profile();
  p.recordPrograms(state,result,context);p.recordPrograms(state,result,context);
  assert.equal(p.renewSponsor(state,'precision'),false);
  assert.equal(p.selectSponsor(state,'pace'),true);p.recordPrograms(state,result,context);
  assert.equal(p.selectSponsor(state,'precision'),true);
  const paid=p.recordPrograms(state,result,context);
  assert.equal(sponsorAwards(paid).length,1);assert.equal(sponsorAwards(paid)[0].credits,750);
  assert.equal(sponsorAwards(p.recordPrograms(state,result,context)).length,0);
  const restored=p.normalizePrograms(JSON.parse(JSON.stringify(state.programs)));
  state.programs=restored;p.selectSponsor(state,'explorer');p.selectSponsor(state,'precision');
  assert.equal(sponsorAwards(p.recordPrograms(state,result,context)).length,0);
  assert.equal(p.renewSponsor(state,'precision'),true);assert.equal(p.renewSponsor(state,'precision'),false);
  assert.equal(state.programs.sponsors.precision.cycle,1);assert.equal(state.programs.sponsors.precision.finishes,0);
  assert.equal(state.credits,900,'only the career transaction applies returned reward money');
});

test('solo practice and failed objectives do not mint competitive program progress', () => {
  const state=profile();
  for(let i=0;i<8;i++)p.recordPrograms(state,{...result,opponents:0,participants:1,position:1},{...context,competitive:false});
  assert.equal(state.programs.stats.finishes,0);assert.equal(state.programs.venues['apex-park'].finishes,0);
  assert.equal(state.programs.sponsors.precision.finishes,0);
  const failed=p.recordPrograms(state,result,{...context,goalMet:false});
  assert.equal(failed.awards.length,0);assert.equal(state.programs.stats.podiums,0);
  assert.equal(p.recordPrograms(state,{...result,falseStart:true},context).awards.length,0);
  assert.equal(state.programs.stats.finishes,0);
});

test('short drag duels cannot farm recurring circuit sponsors but count as an explorer venue',()=>{
  const state=profile(),drag={...result,mode:'drag',trackId:'drag-strip',participants:2,opponents:1};
  for(let n=0;n<20;n++)p.recordPrograms(state,drag,context);
  assert.equal(state.programs.sponsors.precision.finishes,0);
  p.selectSponsor(state,'pace');p.recordPrograms(state,drag,context);
  assert.equal(state.programs.sponsors.pace.finishes,0);
  p.selectSponsor(state,'explorer');p.recordPrograms(state,drag,context);
  assert.deepEqual(state.programs.sponsors.explorer.tracks,['drag-strip']);
});

test('venue tiers reward actual different cars and pay exactly once across reloads', () => {
  const state=profile();const awards=[];
  for(let i=0;i<6;i++)awards.push(...p.recordPrograms(state,{...result,carId:['aurora','veloce','nord'][i%3]},context).awards);
  const medals=awards.filter(a=>a.kind==='venue');
  assert.deepEqual(medals.map(a=>a.tier),['bronze','silver','gold']);
  state.programs=p.normalizePrograms(JSON.parse(JSON.stringify(state.programs)));
  assert.equal(p.recordPrograms(state,result,context).awards.filter(a=>a.kind==='venue').length,0);
  assert.equal(state.programs.venues['apex-park'].cars.length,3);
});

test('choosing a reachable savings target never buys or charges for a car', () => {
  const state=profile();
  assert.equal(p.setTargetCar(state,'nord'),true);
  assert.equal(p.setTargetCar(state,'aurora'),false);
  assert.equal(p.setTargetCar(state,'unknown'),false);
  assert.equal(state.programs.targetCarId,'nord');assert.equal(state.credits,900);assert.deepEqual(state.ownedCars,['aurora']);
});

test('a sponsor offer keeps its quoted reward when a race also promotes the player',()=>{
  const state=profile();
  const quote=p.sponsorProgress(state).credits;
  p.recordPrograms(state,result,context);p.recordPrograms(state,result,context);
  state.leagueProgress.unlockedLeague='bronze';
  assert.equal(p.sponsorProgress(state).credits,quote);
  assert.equal(sponsorAwards(p.recordPrograms(state,result,context))[0].credits,quote);
  p.renewSponsor(state,'precision');assert.ok(p.sponsorProgress(state).credits>quote);
});

test('a newly selected sponsor locks its offer before its first race promotes the player',()=>{
  const state=profile();p.selectSponsor(state,'pace');
  const quote=p.sponsorProgress(state,'pace').credits;
  state.leagueProgress.unlockedLeague='bronze';
  p.recordPrograms(state,result,context);
  assert.equal(p.sponsorProgress(state,'pace').credits,quote);
});

test('program normalization rejects non-finite counters and unknown IDs without resetting valid achievements', () => {
  profile();
  const raw={activeSponsor:'bad',targetCarId:'bad',claimedMilestones:['first-finish','fake','first-finish'],
    stats:{finishes:'Infinity',clean:-4,cars:['aurora','fake','aurora'],tracks:['apex-park','fake']},
    sponsors:{precision:{cycle:'Infinity',finishes:2,clean:2,finished:true,tracks:['fake']}},
    venues:{'apex-park':{finishes:2,clean:1,claimed:['bronze','fake'],records:{aurora:{bestLapMs:'Infinity'}}}}};
  const normalized=p.normalizePrograms(raw);
  assert.equal(normalized.stats.finishes,0);assert.equal(normalized.sponsors.precision.cycle,0);
  assert.deepEqual(normalized.stats.cars,['aurora']);assert.deepEqual(normalized.claimedMilestones,['first-finish']);
  assert.equal(normalized.sponsors.precision.finished,true);
  assert.deepEqual(normalized.venues['apex-park'].claimed,['bronze']);
  assert.equal(normalized.venues['apex-park'].records.aurora?.bestLapMs||0,0);
});
