import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as core from '../src/core.js';
import {runRace,setCommand} from '../src/race.js';
import {factorySetup} from '../src/tuning.js';
import {nextStep,weekendStage,recommendedStrategy,resultTakeaway,routeTips} from '../src/player-guide.js';

const universe=JSON.parse(readFileSync(new URL('../src/universe.json',import.meta.url)));
const fresh=()=>core.initial(universe,'First Lap','#64796b');
const context=state=>core.context(state,universe);
const complete=state=>{
 assert.ok(core.qualify(state,universe));assert.ok(core.startRace(state,universe));
 runRace(state.race,20000);assert.ok(state.race.finished);assert.ok(core.finish(state));
 return state.results[0];
};

test('the next useful action follows actual practice, qualification and live race state',()=>{
 const state=fresh();
 assert.equal(nextStep(state,context(state)).action,'practice');
 assert.equal(weekendStage(state),'practice');
 assert.ok(core.practice(state,universe));
 assert.equal(nextStep(state,context(state)).action,'qualify');
 assert.equal(weekendStage(state),'qualifying');
 assert.ok(core.qualify(state,universe));
 assert.equal(nextStep(state,context(state)).action,'start');
 assert.equal(weekendStage(state),'strategy');
 assert.ok(core.startRace(state,universe));
 assert.equal(nextStep(state,context(state)).route,'race');
});

test('a missing driver is directed to assignment rather than an impossible session',()=>{
 const state=fresh();state.driver=null;
 const next=nextStep(state,context(state));
 assert.equal(next.route,'drivers');assert.equal(next.action,'go:drivers');
 assert.equal(core.practice(state,universe),null);
});

test('admission blocks a damaged or wrong-class car before recommending a race',()=>{
 const state=fresh();core.qualify(state,universe);state.garage[0].condition=29;
 assert.equal(nextStep(state,context(state)).route,'garage');
 assert.equal(core.startRace(state,universe),false);
 state.garage[0].condition=100;state.team.series='gt';
 assert.equal(nextStep(state,context(state)).route,'garage');
 assert.equal(core.qualify(state,universe),null);
});

test('forbidden Soft and broken ratios lead to tuning, while a healthy car needs no spending',()=>{
 const state=fresh();state.garage[0].setup.compound='soft';
 assert.equal(nextStep(state,context(state)).route,'tuning');
 state.garage[0].setup.compound='sport';state.garage[0].setup.values.gear2=state.garage[0].setup.values.gear1;
 assert.equal(nextStep(state,context(state)).route,'tuning');
 const healthy=fresh();healthy.garage[0].condition=31;
 assert.equal(nextStep(healthy,context(healthy)).action,'practice');
});

test('changed preparation cannot advertise a stale grid as ready to start',()=>{
 const state=fresh();core.practice(state,universe);core.qualify(state,universe);
 state.garage[0].setup.values.finalDrive+=.1;
 assert.equal(weekendStage(state),'practice');
 assert.equal(nextStep(state,context(state)).action,'practice');
 assert.equal(core.startRace(state,universe),false);
});

test('saving an unchanged setup copy preserves a valid grid and the old start flow',()=>{
 const state=fresh();core.qualify(state,universe);
 state.garage[0].saved.push({name:'My setup',setup:structuredClone(state.garage[0].setup)});
 assert.equal(weekendStage(state),'strategy');
 assert.equal(nextStep(state,context(state)).action,'start');
 assert.ok(core.startRace(state,universe));
});

test('legacy grids without fingerprints remain usable like the existing start flow',()=>{
 const state=fresh();core.qualify(state,universe);delete state.gridFingerprint;
 assert.equal(weekendStage(state),'strategy');assert.ok(core.startRace(state,universe));
});

test('after settlement the next weekend is available without a forced upgrade or purchase',()=>{
 const state=fresh();const result=complete(state);
 assert.equal(state.screen,'results');
 assert.equal(nextStep(state,context(state)).action,'next');
 state.screen='hq';
 assert.equal(nextStep(state,context(state)).action,'practice');
 assert.equal(weekendStage(state),'practice');
 assert.ok(resultTakeaway(result).route);
});

test('a voluntary retirement has an honest debrief and still permits another weekend',()=>{
 const state=fresh();core.qualify(state,universe);core.startRace(state,universe);
 setCommand(state.race,'player','retire');runRace(state.race,20000);assert.ok(core.finish(state));
 assert.equal(resultTakeaway(state.results[0]).kind,'retired');
 assert.equal(resultTakeaway(state.results[0]).route,'weekend');
 assert.equal(nextStep(state,context(state)).action,'next');
 state.screen='weekend';assert.equal(nextStep(state,context(state)).action,'practice');
});

test('a short dry recommendation is legal and finishes the real race without an unnecessary stop',()=>{
 const state=fresh(),c=context(state),plan=recommendedStrategy(c);
 assert.equal(plan.compound,'sport');assert.equal(plan.pitLap,null);
 assert.notEqual(plan.compound,'soft');assert.ok(plan.fuel>=65&&plan.fuel<=100);
 state.strategy=plan;core.qualify(state,universe);assert.ok(core.startRace(state,universe));runRace(state.race,20000);
 const player=state.race.participants.find(p=>p.player);
 assert.notEqual(player.finish,null);assert.equal(player.pitCount,0);assert.ok(player.fuel>0);
});

test('long plans use durable tyres and reserve a refuelling stop only when distance requires it',()=>{
 const c=context(fresh());
 const six=recommendedStrategy({...c,laps:6,forecast:'dry'});
 assert.equal(six.compound,'hard');assert.equal(six.pitLap,null);
 const eight=recommendedStrategy({...c,laps:8,forecast:'dry'});
 assert.equal(eight.compound,'hard');assert.ok(eight.pitLap>0&&eight.pitLap<8);
 const state=fresh();state.team.series='elite';
 const spec=universe.cars.find(car=>car.id==='tempest');
 state.garage[0].specId=spec.id;state.garage[0].setup=factorySetup(spec);
 state.strategy=recommendedStrategy(context(state));core.qualify(state,universe);assert.ok(core.startRace(state,universe));runRace(state.race,26000);
 const player=state.race.participants.find(p=>p.player);
 assert.notEqual(player.finish,null);assert.ok(player.pitCount>=1);assert.ok(player.fuel>0);
});

for(const scenario of ['short dry','short rain','long dry'])test('recommended '+scenario+' plan survives career saves and real race settlement',()=>{
 const state=fresh();
 if(scenario==='short rain')state.team.season=5;
 if(scenario==='long dry'){
  state.team.series='elite';
  const spec=universe.cars.find(car=>car.id==='tempest');
  state.garage[0].specId=spec.id;state.garage[0].setup=factorySetup(spec);
 }
 const c=context(state);
 assert.equal(c.forecast,scenario==='short rain'?'rain':'dry');
 assert.equal(core.validSave(state,universe),true,'the underlying career fixture is valid');
 const {mode,powerMode,compound,fuel,pitLap,pitCompound}=recommendedStrategy(c);
 state.strategy={mode,powerMode,compound,fuel,pitLap,pitCompound};
 assert.equal(core.validSave(state,universe),true,'recommended strategy must use career-save values');
 const restored=core.migrateSave(state,universe);
 assert.ok(restored,'applying the recommendation must not break restoration');
 assert.deepEqual(restored.strategy,state.strategy,'restoration preserves the chosen plan');
 assert.ok(core.qualify(restored,universe));assert.ok(core.startRace(restored,universe));
 assert.equal(core.validSave(restored,universe),true,'the recommended plan also remains valid during the live race');
 assert.ok(core.migrateSave(restored,universe),'live save can be resumed');
 runRace(restored.race,26000);assert.equal(restored.race.finished,true);
 assert.notEqual(restored.race.participants.find(car=>car.player).finish,null,'the legal strategy can complete the actual distance');
 assert.ok(core.finish(restored),'career rewards and progression must settle');
 assert.equal(restored.results.length,1);assert.equal(restored.results[0].finished,true);
 assert.equal(core.validSave(restored,universe),true);
 assert.ok(core.migrateSave(restored,universe),'settled career remains restorable');
});
test('weather changes the plan without claiming a known optimal shower stop',()=>{
 const c=context(fresh()),rain=recommendedStrategy({...c,forecast:'rain'}),showers=recommendedStrategy({...c,forecast:'showers'});
 assert.equal(rain.compound,'wet');assert.equal(rain.pitCompound,'wet');
 assert.equal(showers.compound,'sport');assert.equal(showers.pitLap,null);assert.equal(showers.pitCompound,'wet');
 assert.ok(showers.reason.length>20);
});

test('a valid archived finish without the optional finished flag is not reported as a DNF',()=>{
 const state=fresh(),result=complete(state);
 assert.equal(result.finished,true);
 assert.ok(Number.isFinite(result.standings.find(entry=>entry.id==='player').time));
 delete result.finished;
 assert.equal(core.validSave(state,universe),true,'legacy archive without finished remains valid');
 const restored=core.migrateSave(state,universe);
 assert.ok(restored,'legacy archive is accepted by the actual save migration');
 assert.ok(!['unknown-dnf','retired'].includes(resultTakeaway(restored.results[0]).kind),'finite player finish time is completion evidence');
});

test('archived finish detection falls back to result position only when player identity is missing',()=>{
 assert.equal(resultTakeaway({place:1,standings:[{position:1,time:125}]}).kind,'win');
 assert.equal(resultTakeaway({place:1,standings:[{id:'other',position:1,time:125},{id:'player',position:2,time:null}]}).kind,'unknown-dnf','an identified player DNF cannot inherit another entrant finish');
 assert.equal(resultTakeaway({place:1,standings:[{id:'player',position:1,time:Infinity}]}).kind,'unknown-dnf');
});

test('explicit completion status remains authoritative and absent evidence stays unknown',()=>{
 assert.equal(resultTakeaway({finished:false,place:1,standings:[{id:'player',position:1,time:125}]}).kind,'unknown-dnf');
 assert.equal(resultTakeaway({finished:true,place:1,standings:[{id:'player',position:1,time:null}]}).kind,'win');
 assert.equal(resultTakeaway({place:1}).kind,'unknown-dnf');
});
test('debrief distinguishes proven fuel retirement, unknown DNF and measured pit time',()=>{
 const state=fresh();core.qualify(state,universe);core.startRace(state,universe);
 const player=state.race.participants.find(p=>p.player);player.fuel=0;runRace(state.race,20000);
 assert.equal(player.retirementReason,'закончилось топливо');assert.ok(core.finish(state));
 assert.equal(state.results[0].retirementReason,player.retirementReason,'settled result preserves the proven cause');
 const fuel=resultTakeaway(state.results[0]);
 assert.equal(fuel.kind,'fuel');assert.equal(fuel.route,'weekend');
 const unknown=resultTakeaway({finished:false,condition:80,telemetry:{losses:{fuel:7}}});
 assert.equal(unknown.kind,'unknown-dnf');
 const pits=resultTakeaway({finished:true,place:4,pitCount:2,pitTime:44,telemetry:{losses:{pits:44,errors:2,tyres:3}}});
 assert.equal(pits.kind,'pits');assert.equal(pits.route,'weekend');assert.equal(pits.seconds,44);
});

test('a win is recognized before incidental losses, while tyre and driver losses suggest different work',()=>{
 assert.equal(resultTakeaway({finished:true,place:1,pitTime:30,pitCount:1}).kind,'win');
 assert.equal(resultTakeaway({finished:true,place:5,telemetry:{losses:{tyres:36,errors:3}}}).route,'weekend');
 assert.equal(resultTakeaway({finished:true,place:5,telemetry:{losses:{tyres:2,errors:35}}}).route,'drivers');
});

test('a measured lap-pace gap from a completed real race suggests comparing setups without changing the result',()=>{
 const state=fresh(),result=complete(state),before=structuredClone(result);
 const advice=resultTakeaway(result);
 assert.equal(advice.kind,'pace');assert.equal(advice.route,'tuning');assert.equal(advice.action,'go:tuning');
 assert.deepEqual(result,before);
});

test('pace compares the identified player with the actual winner, not the fastest rival lap',()=>{
 const advice=resultTakeaway({finished:true,place:6,standings:[
  {id:'r0',position:1,time:620,best:94},
  {id:'r1',position:2,time:621,best:90},
  {id:'player',position:6,time:645,best:96.5}
 ]});
 assert.equal(advice.kind,'pace');assert.equal(advice.route,'tuning');
 assert.equal(advice.detail,'Лучший круг на 2.5 с медленнее, чем у победителя.');
 const legacy=resultTakeaway({place:6,standings:[{position:1,time:620,best:94},{position:6,time:645,best:96.5}]});
 assert.equal(legacy.kind,'pace');assert.equal(legacy.route,'tuning');
});

test('wins and dominant measured losses retain precedence over an available lap-pace gap',()=>{
 const standings=[{id:'r0',position:1,time:620,best:94},{id:'player',position:6,time:645,best:96.5}];
 assert.equal(resultTakeaway({finished:true,place:1,standings}).kind,'win');
 for(const [loss,value,kind] of [['pits',40,'pits'],['fuel',8,'fuel'],['tyres',8,'tyres'],['errors',8,'errors'],['traffic',8,'traffic']]){
  assert.equal(resultTakeaway({finished:true,place:6,standings,telemetry:{losses:{[loss]:value}}}).kind,kind);
 }
});

test('missing or non-finite lap evidence and a faster or nearly equal player lap retain the plain finish fallback',()=>{
 for(const [ownBest,winnerBest] of [[undefined,94],[96.5,undefined],[Infinity,94],[96.5,Infinity],[NaN,94],[93,94],[94.9,94]]){
  const result={finished:true,place:6,standings:[{id:'r0',position:1,time:620,best:winnerBest},{id:'player',position:6,time:645,best:ownBest}]};
  const before=structuredClone(result);
  assert.equal(resultTakeaway(result).kind,'finish');assert.deepEqual(result,before);
 }
 assert.equal(resultTakeaway({finished:true,place:6}).kind,'finish');
});
test('reading guidance, route help and a recommendation never mutates a real career or context',()=>{
 const state=fresh();core.practice(state,universe);const c=context(state),before=structuredClone(state),contextBefore=structuredClone(c);
 nextStep(state,c);weekendStage(state);recommendedStrategy(c);resultTakeaway({finished:true,place:3});
 for(const route of ['hq','weekend','championship','calendar','results','garage','drivers','staff','development','facilities','finance','sponsors','analytics','history','events','settings'])assert.ok(routeTips(route));
 assert.equal(routeTips('missing'),'');assert.deepEqual(state,before);assert.deepEqual(c,contextBefore);
});
