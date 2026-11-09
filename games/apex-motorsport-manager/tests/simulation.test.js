import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as simulation from '../src/race.js';
import {COMPOUNDS,factorySetup,parameterSchema,validateSetup,drivetrain} from '../src/tuning.js';
import {rivalEntries,settleOpponents} from '../src/opponents.js';

const universe=JSON.parse(readFileSync(new URL('../src/universe.json',import.meta.url)));
const track=simulation.trackModel(universe.tracks[0]);
const stats=value=>Object.fromEntries(['qualifying','pace','overtaking','defending','tyreManagement','wetWeather','feedback','concentration'].map(key=>[key,value]));
const pilot=(changes={})=>({name:'Test driver',skill:75,consistency:100,stats:{...stats(75),concentration:100},...changes});
function options(id='aurora',extra={}){
 const spec=structuredClone(universe.cars.find(car=>car.id===id));
 return {track,cars:[spec],driver:pilot(),setup:factorySetup(spec),seed:137,laps:3,forecast:'dry',...extra};
}
function finishRace(input){const race=input.participants?input:simulation.createRace(input);simulation.runRace(race,16000);assert.ok(race.finished,'session finishes within the test limit');return race;}
const player=race=>race.participants.find(car=>car.player);
const profile=race=>race.participants.map(car=>({id:car.id,distance:car.distance,finish:car.finish,wear:car.wear,fuel:car.fuel,history:car.history,telemetry:car.telemetry,position:car.position})).sort((a,b)=>a.id.localeCompare(b.id));

test('all five Manager compounds share validated data and finish finite races on all ten cars',()=>{
 assert.deepEqual(Object.keys(COMPOUNDS).sort(),['hard','road','soft','sport','wet']);
 for(const spec of universe.cars){
  for(const compound of Object.keys(COMPOUNDS)){
   const input=options(spec.id,{laps:2});input.setup.compound=compound;
   const checked=validateSetup(spec,input.setup);
   assert.deepEqual(checked.errors,[],spec.id+' '+compound+' is legal without a GP purchase');
   assert.equal(checked.setup.compound,compound);
   const race=finishRace(input),car=player(race);
   for(const field of ['finish','distance','speed','wear','fuel','condition'])assert.ok(Number.isFinite(car[field]),spec.id+' '+compound+' '+field);
  }
 }
});

test('qualified grid positions are authoritative before the first tick and line timing is fractional',()=>{
 const input=options('aurora');input.cars.push(input.cars[0]);input.grid=['r0','player'];
 const race=simulation.createRace(input);
 assert.equal(player(race).position,2);
 assert.equal(race.participants.find(car=>car.id==='r0').position,1);
 finishRace(race);
 assert.ok(race.participants.every(car=>car.finish!=null));
 assert.ok(race.participants.some(car=>Math.abs(car.finish/.25-Math.round(car.finish/.25))>1e-5),'crossing interpolation prevents quarter-second quantization');
});

test('fixed seeded simulation survives batches, JSON saves and reversed participant storage without order bias',()=>{
 const input=options('veloce',{driver:pilot({consistency:45,stats:{...stats(70),concentration:45}})});
 input.cars.push(universe.cars[0],universe.cars[2],universe.cars[5]);
 const a=simulation.createRace(input),b=structuredClone(a),c=structuredClone(a);
 c.participants.reverse();
 simulation.runRace(a,600);simulation.runRace(b,600);simulation.runRace(c,600);
 const resumed=JSON.parse(JSON.stringify(b));
 while(!a.finished)simulation.runRace(a,1);
 while(!resumed.finished)simulation.runRace(resumed,37);
 finishRace(c);
 assert.deepEqual(profile(a),profile(resumed));
 assert.deepEqual(profile(a),profile(c));
});

test('factory downforce changes fast-corner pace and extra wing pays actual straight-line drag',()=>{
 const input=options('apex-gt',{laps:2});
 const low=structuredClone(input),high=structuredClone(input);
 low.cars[0].phys.down=0;high.cars[0].phys.down=.0005;
 assert.ok(player(finishRace(high)).finish<player(finishRace(low)).finish,'factory aero creates lateral load');
 const base=factorySetup(input.cars[0]),less=structuredClone(base),more=structuredClone(base);
 less.values.wing=0;more.values.wing=20;
 assert.ok(drivetrain(input.cars[0],more).drag>drivetrain(input.cars[0],less).drag);
});

test('each exposed tuning setting changes actual distance, braking, consumption or tyre wear',()=>{
 const input=options('kerbside',{forecast:'rain',laps:2});
 for(const parameter of parameterSchema(input.cars[0])){
  const low=structuredClone(input),high=structuredClone(input);
  low.setup.values[parameter.key]=parameter.min;high.setup.values[parameter.key]=parameter.max;
  const a=player(finishRace(low)),b=player(finishRace(high));
  assert.ok(['finish','wear','fuel'].some(key=>Math.abs(a[key]-b[key])>1e-7),parameter.key+' must alter the simulated stint');
 }
 const active=options('veloce',{laps:2});active.cars[0].activeAero=true;active.setup=factorySetup(active.cars[0]);
 const fixed=structuredClone(active);fixed.setup.values.wingTravel=0;
 active.setup.values.wingTravel=100;
 assert.notEqual(player(finishRace(active)).finish,player(finishRace(fixed)).finish,'active wing authority affects actual aero forces');
});

test('driver pace, qualifying, tyre management, wet weather and concentration have distinct causal effects',()=>{
 const input=options('aurora',{laps:2}),low=structuredClone(input),high=structuredClone(input);
 low.driver.stats.pace=30;high.driver.stats.pace=95;
 assert.ok(player(finishRace(high)).finish<player(finishRace(low)).finish);
 const qualifyingLow=structuredClone(input),qualifyingHigh=structuredClone(input);
 qualifyingLow.driver.stats.qualifying=20;qualifyingHigh.driver.stats.qualifying=95;
 assert.ok(simulation.qualifying(qualifyingHigh)[0].time<simulation.qualifying(qualifyingLow)[0].time);
 const tyreLow=structuredClone(input),tyreHigh=structuredClone(input);
 tyreLow.driver.stats.tyreManagement=10;tyreHigh.driver.stats.tyreManagement=95;
 assert.ok(player(finishRace(tyreHigh)).wear<player(finishRace(tyreLow)).wear);
 const wetLow=structuredClone(input),wetHigh=structuredClone(input);
 wetLow.forecast=wetHigh.forecast='rain';wetLow.driver.stats.wetWeather=5;wetHigh.driver.stats.wetWeather=95;
 assert.ok(player(finishRace(wetHigh)).finish<player(finishRace(wetLow)).finish);
 const errorLow=options('tempest',{laps:8,seed:23}),errorHigh=structuredClone(errorLow);
 errorLow.driver.stats.concentration=0;errorHigh.driver.stats.concentration=100;
 assert.ok(player(finishRace(errorLow)).telemetry.errorCount>player(finishRace(errorHigh)).telemetry.errorCount);
 const modified=structuredClone(input);modified.driver.paceModifier=-12;
 assert.ok(player(finishRace(modified)).finish>player(finishRace(input)).finish,'core fatigue/preparation modifier is consumed');
});

test('wet tyres gain grip in rain while shared compound wear rates and driver modes affect stint length',()=>{
 const rain=options('nord',{laps:2,forecast:'rain'}),slick=structuredClone(rain);rain.setup.compound='wet';slick.setup.compound='soft';
 assert.ok(player(finishRace(rain)).finish<player(finishRace(slick)).finish);
 const soft=options('nord',{laps:2}),hard=structuredClone(soft);soft.setup.compound='soft';hard.setup.compound='hard';
 assert.ok(player(finishRace(soft)).wear>player(finishRace(hard)).wear);
 const push=options('aurora',{laps:2,strategy:{mode:'push',fuel:100,powerMode:'normal'}}),save=structuredClone(push);save.strategy.mode='save';
 const a=player(finishRace(push)),b=player(finishRace(save));
 assert.ok(a.finish<b.finish);assert.ok(a.wear>b.wear);assert.ok(a.fuel<b.fuel);
});

test('planned tyre stop, cancellation and power commands apply real strategy and mechanic service time',()=>{
 const input=options('aurora',{laps:4,strategy:{compound:'road',mode:'save',fuel:42,pitLap:2,pitCompound:'wet',powerMode:'eco'}});
 const race=simulation.createRace(input),car=player(race);
 assert.equal(car.tyre,'road');assert.equal(car.fuel,42);assert.equal(car.mode,'save');
 assert.equal(simulation.setCommand(race,'player','power','push'),true);
 finishRace(race);assert.equal(car.pitCount,1);assert.equal(car.tyre,'wet');assert.ok(car.pitTime>12);
 const cancelled=simulation.createRace(input);assert.equal(simulation.setCommand(cancelled,'player','cancel-pit'),true);
 finishRace(cancelled);assert.equal(player(cancelled).pitCount,0);
 const fast=simulation.createRace({...input,strategy:{...input.strategy,fuel:100,pitCompound:'hard'}}),slow=structuredClone(fast);
 fast.mechanicSkill=95;slow.mechanicSkill=20;finishRace(fast);finishRace(slow);
 assert.ok(player(fast).pitTime<player(slow).pitTime);assert.ok(player(fast).finish<player(slow).finish);
 const power=options('aurora',{laps:2,strategy:{fuel:100,powerMode:'push'}}),eco=structuredClone(power);eco.strategy.powerMode='save';
 const a=player(finishRace(power)),b=player(finishRace(eco));assert.ok(a.finish<b.finish);assert.ok(a.fuel<b.fuel);
});

test('transmission efficiency feeds real wheel force and fuel-out / retirement retain DNF semantics',()=>{
 const input=options('aurora',{laps:2}),efficient=structuredClone(input);efficient.cars[0].managementEffects={transmissionEfficiency:1.054};
 assert.ok(player(finishRace(efficient)).finish<player(finishRace(input)).finish);
 const empty=simulation.createRace(input);player(empty).fuel=0;finishRace(empty);
 assert.equal(player(empty).finish,null);assert.equal(player(empty).retired,true);
 const retired=simulation.createRace(input);assert.equal(simulation.setCommand(retired,'player','retire'),true);finishRace(retired);
 assert.equal(player(retired).finish,null);assert.equal(player(retired).speed,0);
});

test('sector timing, bounded checkpoints and classification are produced by actual line crossings',()=>{
 assert.equal(typeof simulation.raceClassification,'function');
 const input=options('veloce',{laps:3});input.cars.push(universe.cars[0],universe.cars[2]);
 const race=simulation.createRace(input);simulation.runRace(race,800);
 const rows=simulation.raceClassification(race);assert.deepEqual(rows.map(row=>row.position),[1,2,3]);
 assert.equal(rows[0].gap,0);assert.ok(rows.slice(1).every(row=>Number.isFinite(row.gap)&&row.gap>=0&&Number.isFinite(row.interval)&&row.interval>=0));
 finishRace(race);
 for(const car of race.participants){
  assert.equal(car.bestSectors.length,3);assert.ok(car.bestSectors.every(value=>value>0&&Number.isFinite(value)));
  for(const lap of car.history){const sectors=car.sectorHistory.filter(entry=>entry.lap===lap.lap);assert.equal(sectors.length,3);assert.ok(Math.abs(sectors.reduce((sum,entry)=>sum+entry.time,0)-lap.time)<1e-7);}
  assert.ok(car.timing.length<=100);assert.ok(car.telemetry.maxSpeed>0);
  assert.ok(Object.values(car.telemetry.losses).every(value=>Number.isFinite(value)&&value>=0));
 }
 const final=simulation.raceClassification(race);assert.equal(final[1].gap,final[1].finish-final[0].finish);
 const old=simulation.createRace(options());delete old.simulationVersion;
 for(const car of old.participants)for(const key of ['telemetry','bestSectors','sectorHistory','timing','stats'])delete car[key];
 assert.doesNotThrow(()=>simulation.runRace(old,2));assert.ok(player(old).telemetry);
});

test('rival organizations persist cars, fund spending and grow within limits without difficulty speed bonuses',()=>{
 const eligible=universe.cars.filter(car=>['aurora','veloce','nord','kerbside'].includes(car.id));
 const state={team:{season:1,round:0,difficulty:'standard',credits:0}};
 const first=rivalEntries(state,eligible,track),ids=first.map(entry=>entry.spec.id);
 assert.ok(state.opponents.every(rival=>typeof rival.specId==='string'&&rival.driver?.stats&&Number.isFinite(rival.credits)));
 state.team.season=2;assert.deepEqual(rivalEntries(state,eligible,track).map(entry=>entry.spec.id),ids,'season changes never rotate free cars');
 const easy=structuredClone(state),hard=structuredClone(state);easy.team.difficulty='rookie';hard.team.difficulty='expert';
 assert.deepEqual(rivalEntries(easy,eligible,track).map(({skill,stats,spec,mode})=>({skill,stats,spec,mode})),rivalEntries(hard,eligible,track).map(({skill,stats,spec,mode})=>({skill,stats,spec,mode})));
 const initialCredits=state.opponents.map(rival=>rival.credits);
 for(let round=0;round<18;round++){
  state.team.season=1+Math.floor(round/3);state.team.round=round%3;
  const entries=rivalEntries(state,eligible,track);
  settleOpponents(state,entries.map((entry,index)=>({...entry,position:index+1,finish:100+index,condition:85,wear:50,pitCount:0})),1);
 }
 const developed=rivalEntries(state,eligible,track);
 assert.ok(state.opponents.some(rival=>rival.history.some(item=>['car-purchase','development','training','engineering'].includes(item.type))));
 assert.ok(state.opponents.some((rival,index)=>rival.credits!==initialCredits[index]));
 for(const rival of state.opponents){
  assert.ok(rival.credits>=0);assert.equal(rival.totalIncome-rival.totalSpent,rival.credits,'all spending is funded');
  assert.ok(rival.engineering<=5);assert.ok(Object.values(rival.development).every(level=>level>=0&&level<=6));
  assert.ok(Object.values(rival.driver.stats).every(value=>value<=rival.driver.potential));
  assert.ok(rival.history.some(item=>item.type==='wages'));assert.ok(rival.history.some(item=>item.type==='upkeep'));
 }
 assert.ok(developed.some((entry,index)=>entry.spec.id!==ids[index]||entry.spec.phys.base!==first[index].spec.phys.base||entry.stats.pace!==first[index].stats.pace));
});

// This remains a modeled attribution, but each velocity reduction owns only its
// share of one elapsed step. Reductions must never claim the same seconds twice.
test('integrated loss categories never double count the elapsed moving time',()=>{
 const input=options('aurora',{laps:3,seed:13,strategy:{compound:'soft',mode:'push',fuel:40,powerMode:'push'},driver:pilot({stats:{...stats(45),concentration:0}})});
 input.cars.push(universe.cars[0]);
 const race=simulation.createRace(input),car=player(race);car.wear=85;
 finishRace(race);
 const attributed=Object.values(car.telemetry.losses).reduce((sum,value)=>sum+value,0);
 assert.ok(attributed<=race.clock+1e-7,'sequential caps share one elapsed-time budget');
 assert.ok(car.telemetry.losses.tyres>0);assert.ok(car.telemetry.losses.errors>0);assert.ok(car.telemetry.losses.fuel>0);
 assert.equal(car.telemetry.losses.pits,car.pitTime);
});

test('one tick shares its loss budget across tyre, traffic, error and low-fuel constraints',()=>{
 const input=options('aurora',{laps:3});input.cars.push(universe.cars[0]);
 const race=simulation.createRace(input),car=player(race),rival=race.participants.find(entry=>!entry.player);
 car.distance=500;car.speed=60;car.wear=100;car.fuel=1;car.errorUntil=100;
 rival.distance=509;rival.speed=0;
 simulation.stepRace(race);
 assert.ok(Object.values(car.telemetry.losses).reduce((sum,value)=>sum+value,0)<=.25+1e-9,'each lost fraction belongs to a single cause');
});

 test('funded rivals expand a saturated base and can sign a better driver with an actual fee and wage',()=>{
 const eligible=universe.cars.filter(car=>['aurora','veloce','nord','kerbside'].includes(car.id));
 const state={team:{season:2,round:2,difficulty:'standard'}};
 rivalEntries(state,eligible,track);
 const rival=state.opponents[0];rival.credits+=60000;rival.totalIncome+=60000;
 rival.rounds=5;for(const key of Object.keys(rival.development))rival.development[key]=3;
 const entry=rivalEntries(state,eligible,track)[0];
 settleOpponents(state,[{...entry,position:1,finish:100,condition:100}],1);
 assert.ok(rival.base.level>1,'paid base capacity can grow before a driver reaches potential');
 const priorDriver=rival.driver.name,priorWage=rival.driver.wage;
 for(let index=0;index<12;index++){
  const fresh=rivalEntries(state,eligible,track)[0];settleOpponents(state,[{...fresh,position:1,finish:100,condition:100}],1);
 }
 assert.notEqual(rival.driver.name,priorDriver,'an affordable stronger driver can join');
 assert.ok(rival.driver.wage>priorWage);
 assert.ok(rival.history.some(item=>item.type==='driver-signing'&&item.amount<0));
 assert.equal(rival.totalIncome-rival.totalSpent,rival.credits);
 });

test('qualifying intensity and fresh slick choice alter the flying lap through the same tyre and force model',()=>{
 const input=options('aurora',{laps:2});
 const safe=simulation.qualifying({...input,qualifyingOptions:{mode:'safe',compound:'sport'}})[0].time;
 const attack=simulation.qualifying({...input,qualifyingOptions:{mode:'attack',compound:'sport'}})[0].time;
 const soft=simulation.qualifying({...input,qualifyingOptions:{mode:'attack',compound:'soft'}})[0].time;
 assert.ok(attack<safe,'attempt intensity changes measured flying pace');
 assert.ok(soft<attack,'fresh soft slick retains a one-lap grip advantage');
});

test('overtaking and defending skills alter actual passes and time spent behind traffic',()=>{
 const total=(overtaking,defending)=>{
  let traffic=0,passes=0;
  for(let seed=1;seed<=20;seed++){
   const input=options('veloce',{seed,laps:2,grid:['r0','player'],driver:pilot({stats:{...stats(75),concentration:100,overtaking}})});
   const other=universe.cars[0];input.cars.push(other);
   input.opponents=[{id:'r0',name:'Defender',spec:other,setup:factorySetup(other),skill:75,consistency:100,stats:{...stats(75),concentration:100,defending}}];
   const car=player(finishRace(input));traffic+=car.telemetry.losses.traffic;passes+=car.telemetry.overtakes;
  }
  return {traffic,passes};
 };
 const low=total(0,75),high=total(100,75),weak=total(75,0),strong=total(75,100);
 assert.ok(high.traffic<low.traffic);assert.ok(high.passes>low.passes);
 assert.ok(strong.traffic>weak.traffic);assert.ok(strong.passes<weak.passes);
});

test('partial elapsed-time calls accumulate fixed ticks and an actual retired entrant remains behind finishers',()=>{
 const input=options('aurora',{laps:2});input.cars.push(universe.cars[1]);
 const a=simulation.createRace(input),b=structuredClone(a);
 simulation.stepRace(a,.10);assert.equal(a.tick,0);simulation.stepRace(a,.15);simulation.stepRace(b,.25);
 assert.deepEqual(a,b);
 assert.equal(simulation.setCommand(a,'player','retire'),true);finishRace(a);
 const rows=simulation.raceClassification(a);assert.equal(rows[0].status,'finished');assert.equal(rows[1].status,'retired');
 assert.equal(rows[1].finish,null);assert.equal(player(a).speed,0);
});

test('classification uses a shared actual timing checkpoint and labels older distance estimates',()=>{
 const input=options('aurora',{laps:4});input.cars.push(universe.cars[1]);
 const race=simulation.createRace(input),leader=player(race),follower=race.participants[1];race.clock=100;
 leader.distance=1200;leader.speed=40;leader.timing=[{distance:1000,time:96},{distance:1100,time:98}];
 follower.distance=1050;follower.speed=40;follower.timing=[{distance:1000,time:99}];
 const rows=simulation.raceClassification(race);assert.equal(rows[1].gap,3);assert.equal(rows[1].interval,3);assert.equal(rows[1].estimated,false);
 follower.timing=[];follower.distance=100;
 const approximate=simulation.raceClassification(race);assert.equal(approximate[1].estimated,true);assert.ok(Number.isFinite(approximate[1].gap));
});

test('paid weight reduction preserves engine torque and improves actual acceleration and stint time',()=>{
 const input=options('aurora',{laps:2}),lighter=structuredClone(input);
 lighter.cars[0].stockPhys=structuredClone(input.cars[0].phys);lighter.cars[0].phys.mass*=.90;
 const stockMotor=drivetrain(input.cars[0],input.setup),lightMotor=drivetrain(lighter.cars[0],lighter.setup);
 assert.equal(lightMotor.peakTorque,stockMotor.peakTorque,'removing chassis mass does not remove engine torque');
 assert.ok(player(finishRace(lighter)).finish<player(finishRace(input)).finish,'weight is a physical upgrade');
});

test('a recent pass cannot display a negative historical checkpoint gap as an exact zero',()=>{
 const input=options('aurora',{laps:4});input.cars.push(universe.cars[1]);
 const race=simulation.createRace(input),leader=player(race),follower=race.participants[1];race.clock=100;
 leader.distance=1050;leader.speed=50;leader.timing=[{distance:1000,time:99}];
 follower.distance=1040;follower.speed=30;follower.timing=[{distance:1000,time:98.9}];
 const rows=simulation.raceClassification(race);
 assert.ok(rows[1].gap>0);assert.equal(rows[1].estimated,true,'the order changed after the last timing loop');
});

test('pending pit compound changes preserve the planned lap and become the actually fitted tyre',()=>{
 const race=simulation.createRace(options('aurora',{strategy:{mode:'normal',compound:'sport',fuel:100,pitLap:1,pitCompound:'hard'}}));
 const car=player(race);assert.equal(car.plannedPitLap,1);
 assert.ok(simulation.setCommand(race,'player','pit-compound','wet'));assert.equal(car.targetTyre,'wet');assert.equal(car.plannedPitLap,1);
 assert.equal(simulation.setCommand(race,'player','pit-compound','invalid'),false);
 for(let step=0;step<2000&&!car.pit;step++)simulation.runRace(race,1);
 assert.ok(car.pit);assert.equal(simulation.setCommand(race,'player','pit-compound','sport'),false);
 for(let step=0;step<100&&car.pit;step++)simulation.runRace(race,1);
 assert.equal(car.tyre,'wet');assert.equal(car.pit,null);
});
