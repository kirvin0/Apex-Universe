import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as core from '../src/core.js';
import {runRace,setCommand} from '../src/race.js';
const u=JSON.parse(readFileSync(new URL('../src/universe.json',import.meta.url)));
const fresh=()=>core.initial(u,'Validation','#65766a');
function resultCareer(){const s=fresh();core.qualify(s,u);core.startRace(s,u);runRace(s.race,24000);core.finish(s);return s;}

test('imported history cannot provide unknown model IDs or markup in numeric archive fields',()=>{
 for(const mutate of [
  s=>s.results[0].specId='missing" onerror="alert(1)//',
  s=>s.results[0].standings[0].position='<img src=x onerror=alert(1)>',
  s=>s.history[0].step='<svg onload=alert(1)>',
  s=>s.seasons.push({number:'<img src=x>',series:'rookie',position:1,standings:[],award:0}),
  s=>s.team.color='#fff;position:fixed;inset:0'
 ]){const s=resultCareer();mutate(s);assert.equal(core.migrateSave(s,u),null);}
});

test('malformed optional archives and incomplete live setup cannot turn a valid save into a broken game',()=>{
 const s=fresh();s.achievements=[null];assert.equal(core.migrateSave(s,u),null);
 const h=fresh();h.history=[null];assert.equal(core.migrateSave(h,u),null);
 const live=fresh();core.qualify(live,u);core.startRace(live,u);runRace(live.race,20);
 delete live.race.participants[0].setup.values.rideF;
 assert.equal(core.migrateSave(live,u),null);
 const named=fresh();named.garage[0].saved=[{name:'broken',setup:{carId:'aurora',values:{finalDrive:5},compound:'sport'}}];
 assert.equal(core.migrateSave(named,u),null);
});

test('current live saves reject missing runtime state instead of loading a race that crashes or stalls',()=>{
 const live=fresh();core.qualify(live,u);core.startRace(live,u);runRace(live.race,20);
 const mutations=[
  ['null setup',s=>s.race.participants[0].setup=null],
  ['null telemetry',s=>s.race.participants[0].telemetry=null],
  ['missing accumulator',s=>delete s.race.accumulator],
  ...['timing','bestSectors','sectorTimes','sectorHistory'].map(key=>['null '+key,s=>s.race.participants[0][key]=null]),
  ...['nextCheckpoint','nextSector','sectorStart','lapStart','lastLap','pitTime','fuelEmptySeconds','errorUntil'].map(key=>['missing '+key,s=>delete s.race.participants[0][key]]),
  ...['errorCount','overtakes','maxSpeed'].map(key=>['missing telemetry '+key,s=>delete s.race.participants[0].telemetry[key]]),
  ['missing pit service time',s=>s.race.participants[0].pit={phase:'entry',remaining:1,refuel:30}],
  ['invalid pit phase',s=>s.race.participants[0].pit={phase:'unknown',remaining:1,service:5,refuel:30}],
 ];
 const accepted=[];
 for(const [label,mutate] of mutations){const s=structuredClone(live);mutate(s);if(core.migrateSave(s,u)!==null)accepted.push(label);}
 assert.deepEqual(accepted,[],'unusable runtime state must not replace a known-good career');
});

test('valid current race and pit snapshots retain deterministic continuation after import',()=>{
 const live=fresh();core.qualify(live,u);core.startRace(live,u);runRace(live.race,20);
 const snapshots=[structuredClone(live)];
 assert.ok(setCommand(live.race,'player','pit','hard'));
 for(const phase of ['entry','service','exit']){
  let remaining=12000;
  while(live.race.participants[0].pit?.phase!==phase&&remaining-->0&&!live.race.finished)runRace(live.race,1);
  assert.equal(live.race.participants[0].pit?.phase,phase);
  snapshots.push(structuredClone(live));
 }
 for(const snapshot of snapshots){
  const restored=core.migrateSave(JSON.parse(JSON.stringify(snapshot)),u);
  assert.ok(restored);
  runRace(snapshot.race,24000);runRace(restored.race,24000);
  assert.deepEqual(restored.race,snapshot.race);
  assert.ok(core.finish(restored));
 }
});

test('legacy runtime defaults and historical countdown pits remain resumable and saveable',()=>{
 const live=fresh();core.qualify(live,u);core.startRace(live,u);
 delete live.race.simulationVersion;delete live.race.accumulator;
 const player=live.race.participants[0];player.setup=null;player.telemetry=null;player.pit={remaining:2};
 for(const key of ['timing','bestSectors','sectorTimes','sectorHistory','pitTime','fuelEmptySeconds','errorUntil'])delete player[key];
 const restored=core.migrateSave(JSON.parse(JSON.stringify(live)),u);
 assert.ok(restored);
 runRace(restored.race,1);
 assert.equal(restored.race.simulationVersion,2);
 assert.ok(core.migrateSave(JSON.parse(JSON.stringify(restored)),u));
 runRace(restored.race,24000);
 assert.ok(core.finish(restored));
});

test('factory licenses are an immediate guaranteed purchase with a disclosed upkeep increase',()=>{
 const s=fresh();core.releaseEmployee(s,'eng');
 const quote=core.projectQuote(s,u,'factory:power',{approach:'bold'});
 assert.equal(quote.rounds,0);assert.equal(quote.risk,0);assert.equal(quote.staffId,null);assert.ok(quote.available);
 const before=core.financialForecast(s),power=core.context(s,u).spec.phys.base;
 assert.ok(core.beginDevelopment(s,u,'factory:power',{approach:'bold'}));
 assert.equal(s.factory.power,1);assert.equal(s.projects.length,0);
 assert.equal(core.financialForecast(s).upkeep,before.upkeep+quote.upkeep);
 assert.ok(core.context(s,u).spec.phys.base>power);
});

test('difficulty changes disclosed project risk while safe work remains safe',()=>{
 const states=['rookie','standard','expert'].map(mode=>core.initial(u,mode,'#65766a',mode));
 const risks=states.map(s=>core.projectQuote(s,u,'part:power',{approach:'balanced'}).risk);
 assert.ok(risks[0]<risks[1]&&risks[1]<risks[2]);
 assert.ok(states.every(s=>core.projectQuote(s,u,'part:power',{approach:'safe'}).risk===0));
});
