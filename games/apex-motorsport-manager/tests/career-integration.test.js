import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as core from '../src/core.js';
import {qualifying,runRace,setCommand} from '../src/race.js';
import {enterSeries} from '../src/series.js';
import {cloudSnapshot} from '../src/platform.js';
const u=JSON.parse(readFileSync(new URL('../src/universe.json',import.meta.url)));
const fresh=()=>core.initial(u,'Integration','#64796b');
const complete=s=>{assert.ok(core.qualify(s,u));assert.ok(core.startRace(s,u));runRace(s.race,20000);assert.ok(core.finish(s));};

test('driver form affects actual qualifying without rewriting permanent ratings',()=>{
 const s=fresh(),raw=structuredClone(s.personnel[0].stats),rested=core.context(s,u);
 s.personnel[0].stamina=45;
 const tired=core.context(s,u);
 assert.ok(Number.isFinite(tired.driver.paceModifier),'effective pace modifier is explicit');
 assert.ok(tired.driver.paceModifier<rested.driver.paceModifier);
 assert.ok(tired.driver.concentrationModifier<rested.driver.concentrationModifier);
 assert.deepEqual(s.personnel[0].stats,raw);
 assert.ok(qualifying(tired).find(p=>p.id==='player').time>qualifying(rested).find(p=>p.id==='player').time);
});

test('saving a named copy does not invalidate an unchanged qualified car',()=>{
 const s=fresh();core.qualify(s,u);
 s.garage[0].saved.push({name:'Club',track:'APEX Park',setup:structuredClone(s.garage[0].setup)});
 assert.ok(core.startRace(s,u),'metadata is not a setup modification');
});

test('feedback and engineering expose measured setup comparisons and an applicable recommendation',()=>{
 assert.equal(typeof core.applyPracticeRecommendation,'function');
 const low=fresh(),high=fresh();
 for(const s of [low,high]){s.garage[0].setup.values.brakeBias=72;s.garage[0].setup.values.pressureF=22;s.garage[0].setup.values.pressureR=22;}
 low.personnel[0].stats.feedback=20;high.personnel[0].stats.feedback=99;
 const a=core.practice(low,u),b=core.practice(high,u);
 assert.ok(a.comparisons.length>=2&&b.comparisons.length>a.comparisons.length);
 assert.ok(b.comparisons.every(x=>Number.isFinite(x.time)&&x.name));
 assert.ok(b.recommendedTime<b.time);
 const old=structuredClone(high.garage[0].setup);core.qualify(high,u);
 assert.ok(core.applyPracticeRecommendation(high,u));
 assert.notDeepEqual(high.garage[0].setup,old);assert.equal(high.grid,null);
});

test('earned league membership survives choosing a real lower-class club championship',()=>{
 const s=fresh();s.team.series='elite';s.team.league='elite';s.team.highestLeague='elite';s.team.reputation=60;s.clock.rounds=20;
 assert.ok(enterSeries(s,'rookie',u.cars));
 assert.equal(s.team.highestLeague,'elite');assert.equal(s.team.league,'elite');assert.equal(s.team.series,'rookie');
 assert.ok(core.teamGoals(s,u).some(g=>!g.done&&g.id.startsWith('season-title-')));
 const restored=core.migrateSave(s,u);assert.equal(restored.team.highestLeague,'elite');
});

test('a stale completed race already represented by receipts restores to results without paying again',()=>{
 const s=fresh();core.qualify(s,u);core.startRace(s,u);runRace(s.race,20000);
 const race=structuredClone(s.race);core.finish(s);const balance=s.team.credits;
 s.race=race;
 const restored=core.migrateSave(s,u);
 assert.ok(restored);assert.equal(restored.race,null);assert.equal(restored.screen,'results');
 assert.equal(restored.team.credits,balance);assert.equal(restored.results.length,1);
});

test('invalid obligations make settlement fail without partial rewards or progression',()=>{
 const s=fresh();core.qualify(s,u);core.startRace(s,u);runRace(s.race,20000);s.personnel[0].wage=NaN;
 const before=structuredClone(s);
 assert.equal(core.finish(s),false);assert.deepEqual(s,before);
});

test('voluntary retirement cannot farm participation fees or sponsor guarantees',()=>{
 const s=fresh();assert.ok(core.signSponsor(s,'steady'));core.qualify(s,u);core.startRace(s,u);
 assert.ok(setCommand(s.race,'player','retire'));runRace(s.race,20000);
 assert.ok(core.finish(s));assert.equal(s.results[0].prize,0);assert.equal(s.results[0].sponsor,0);assert.equal(s.team.wins,0);
 assert.ok(s.team.credits<5000);
});

test('no championship title is granted to a team that never finished a race',()=>{
 const s=fresh();for(let round=0;round<3;round++){
  core.qualify(s,u);core.startRace(s,u);
  for(const p of s.race.participants){p.retired=true;p.speed=0;p.finish=null;p.distance=0;}
  s.race.finished=true;assert.ok(core.finish(s));
 }
 assert.equal(s.team.points,0);assert.ok(!s.achievements.some(a=>a.id.startsWith('champion-')));
});

test('late career cloud snapshot retains authoritative progress and mid-race determinism below transport limit',()=>{
 const s=fresh();for(let i=0;i<36;i++){
  if(!s.sponsor)core.signSponsor(s,'steady');
  if(s.garage[0].condition<78)core.serviceCar(s);
  complete(s);
 }
 core.qualify(s,u);core.startRace(s,u);runRace(s.race,350);
 const before=JSON.stringify(s);let snapshot;
 assert.doesNotThrow(()=>{snapshot=cloudSnapshot(s);});
 assert.ok(new TextEncoder().encode(JSON.stringify({manager:snapshot})).length<195000);
 assert.ok(core.validSave(snapshot,u));assert.equal(snapshot.team.credits,s.team.credits);
 assert.equal(snapshot.team.points,s.team.points);assert.equal(snapshot.clock.rounds,s.clock.rounds);
 assert.equal(snapshot.projects.length,s.projects.length);assert.deepEqual(snapshot.achievements,s.achievements);
 assert.equal(JSON.stringify(s),before,'cloud compaction cannot alter the local career');
 assert.deepEqual(runRace(snapshot.race,20000),runRace(structuredClone(s.race),20000));
 assert.ok(core.finish(snapshot));
});
