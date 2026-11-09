import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as career from '../src/core.js';
import {runRace} from '../src/race.js';
import * as championships from '../src/series.js';
import {factorySetup} from '../src/tuning.js';

const universe=JSON.parse(readFileSync(new URL('../src/universe.json',import.meta.url)));
const fresh=()=>career.initial(universe,'Foundation','#445566');
function completed(state=fresh()){
  assert.ok(career.qualify(state,universe));
  assert.ok(career.startRace(state,universe));
  runRace(state.race,20000);
  assert.ok(state.race.finished);
  return state;
}

test('non-finite balances and duplicate identities cannot be loaded as a career',()=>{
  for(const credits of [NaN,Infinity,-Infinity]){
    const state=fresh();
    state.team.credits=credits;
    assert.equal(career.validSave(state),false);
  }
  const state=fresh();
  state.garage.push(structuredClone(state.garage[0]));
  assert.equal(career.validSave(state),false);
});

test('a DNF shown in first position earns neither a win nor the sponsor goal bonus',()=>{
  const state=fresh();
  assert.ok(career.signSponsor(state,'fuel'));
  completed(state);
  const player=state.race.participants.find(entry=>entry.player);
  player.finish=null;
  player.position=1;
  assert.ok(career.finish(state));
  assert.equal(state.team.wins,0);
  assert.equal(state.results[0].points,0);
  assert.equal(state.results[0].sponsor,450);
});

test('restoring the same completed event cannot settle its rewards twice',()=>{
  const state=completed();
  const replay=structuredClone(state.race);
  assert.ok(career.finish(state));
  const settled=structuredClone(state);
  state.race=replay;
  assert.equal(career.finish(state),false);
  state.race=null;
  assert.deepEqual(state,settled);
});

test('invalid transactions cannot alter money or write a financial entry',()=>{
  for(const amount of [NaN,Infinity,-Infinity,'200',1.5]){
    const state=fresh();
    assert.equal(career.changeMoney(state,amount,'Invalid'),false);
    assert.equal(state.team.credits,5000);
    assert.deepEqual(state.ledger,[]);
  }
  const state=fresh();
  assert.equal(career.changeMoney(state,-5001,'Overspend'),false);
  assert.equal(state.team.credits,5000);
});

test('a car purchase rejects corrupt prices and assigns distinct inventory identities',()=>{
  const state=fresh();
  const model=universe.cars.find(entry=>entry.id==='veloce');
  for(const price of [-100,NaN,Infinity,'200']){
    assert.equal(career.buy(state,{...model,price}),false);
    assert.equal(state.team.credits,5000);
  }
  state.team.credits=100000;
  state.facilities.garage=3;
  assert.ok(career.buy(state,model));
  assert.ok(career.buy(state,model));
  assert.equal(new Set(state.garage.map(entry=>entry.id)).size,state.garage.length);
});

test('a saved live race with unusable track or participant state is rejected',()=>{
  const state=fresh();
  career.qualify(state,universe);
  career.startRace(state,universe);
  state.race.track.segments=[];
  assert.equal(career.validSave(state),false);
  const other=fresh();
  career.qualify(other,universe);
  career.startRace(other,universe);
  other.race.participants[0].spec.phys.base=null;
  assert.equal(career.validSave(other),false);
});

test('version one migration preserves live racing state and rejects critical corruption',()=>{
  assert.equal(typeof career.migrateSave,'function');
  const legacy=fresh();
  legacy.version=1;
  for(const key of ['clock','finance','projects','factory','strategy','qualifyingOptions','history','achievements','decisions','resolvedDecisions','settledEvents','nextId'])delete legacy[key];
  career.qualify(legacy,universe);
  career.startRace(legacy,universe);
  runRace(legacy.race,100);
  const snapshot=structuredClone(legacy);
  const migrated=career.migrateSave(legacy,universe);
  assert.equal(migrated.version,2);
  assert.deepEqual(migrated.race,snapshot.race);
  assert.equal(migrated.team.credits,5000);
  assert.equal(migrated.driver,'starter');
  assert.equal(migrated.finance.debt,0);
  assert.deepEqual(legacy,snapshot);
  legacy.garage[0].specId='missing-car';
  assert.equal(career.migrateSave(legacy,universe),null);
});

test('saving retains a known-good backup and recovery never destroys corrupt primary data',()=>{
  const data=new Map();
  globalThis.localStorage={setItem:(key,value)=>data.set(key,value),getItem:key=>data.get(key)??null};
  const state=fresh();
  assert.equal(career.save(state),true);
  assert.ok([...data.keys()].some(key=>key!==career.KEY));
  const corrupt='{broken';
  data.set(career.KEY,corrupt);
  const recovered=career.load(universe);
  assert.equal(recovered.team.name,'Foundation');
  assert.equal(data.get(career.KEY),corrupt);
  const broken=structuredClone(state);
  broken.team.credits=NaN;
  assert.equal(career.save(broken),false);
  assert.equal(data.get(career.KEY),corrupt);
});

test('unpaid wages remain debt and every full expense is visible in the typed ledger',()=>{
  const state=completed();
  state.team.credits=0;
  state.personnel.forEach(person=>person.wage=10000);
  assert.ok(career.finish(state));
  const result=state.results[0];
  assert.equal(result.wagesDue,30000);
  assert.ok(result.wages<result.wagesDue);
  assert.ok(state.finance.debt>=result.wagesDue-result.wages);
  const wageEntry=state.ledger.find(entry=>entry.type==='wages');
  assert.equal(wageEntry.amount,-30000);
  assert.ok(wageEntry.id&&wageEntry.eventId&&Number.isInteger(wageEntry.step));
  assert.ok(state.ledger.every(entry=>Number.isFinite(entry.balance)&&entry.type&&entry.source&&entry.recipient));
});

test('cash recovery is one advance per season with three explicit repayments',()=>{
  assert.equal(typeof career.requestAdvance,'function');
  const state=fresh();
  state.team.credits=500;
  assert.ok(career.requestAdvance(state));
  assert.equal(state.team.credits,2300);
  assert.equal(state.finance.advance.principal,1800);
  assert.equal(state.finance.advance.interest,150);
  assert.equal(career.requestAdvance(state),false);
  for(let index=0;index<3;index++){
    completed(state);
    assert.ok(career.finish(state));
    assert.equal(state.results[0].advanceRepayment,650);
  }
  assert.equal(state.finance.advance,null);
  assert.equal(state.ledger.filter(entry=>entry.type==='advance-repayment').length,3);
  assert.equal(state.finance.debt,0);
});

test('forecast matches actual middle-position settlement and never returns non-finite values',()=>{
  assert.equal(typeof career.financialForecast,'function');
  const state=fresh();
  assert.ok(career.signSponsor(state,'fuel'));
  const forecast=career.financialForecast(state);
  assert.equal(forecast.guaranteedSponsor,450);
  assert.equal(forecast.advanceDebt,0);
  assert.equal(forecast.advanceRepayment,0);
  completed(state);
  const player=state.race.participants.find(entry=>entry.player);
  player.position=4;
  player.finish=state.race.clock;
  assert.ok(career.finish(state));
  assert.equal(forecast.projected,state.team.credits-state.finance.debt);
  assert.equal(forecast.wages,260);
  assert.ok(forecast.upkeep>0&&forecast.entryFee>0);
  assert.ok(Object.values(forecast).every(Number.isFinite));
});

test('five leagues require sporting, base and car progress while legacy Elite careers stay admitted',()=>{
  assert.equal(typeof championships.leagueStatus,'function');
  const state=fresh();
  state.team.reputation=100;
  state.garage[0].specId='apex-gt';
  assert.equal(championships.leagueStatus(state,universe.cars).length,5);
  assert.equal(championships.enterSeries(state,'gold',universe.cars),false);
  state.clock.rounds=15;
  state.facilities.workshop=3;
  state.facilities.simulator=3;
  assert.ok(championships.enterSeries(state,'gold',universe.cars));
  assert.equal(championships.currentSeries(state).league,'Gold');
  const legacy=fresh();
  legacy.version=1;
  legacy.team.series='elite';
  legacy.team.reputation=36;
  legacy.garage[0].specId='apex-gt';
  legacy.garage[0].setup=factorySetup(universe.cars.find(car=>car.id==='apex-gt'));
  const migrated=career.migrateSave(legacy,universe);
  assert.equal(championships.currentSeries(migrated).id,'elite');
  assert.deepEqual(career.inspect(career.context(migrated,universe)),[]);
});

test('facility construction consumes one shared round clock and grants bounded real capacity',()=>{
  assert.equal(typeof career.facilityOptions,'function');
  const state=fresh();
  const option=career.facilityOptions(state).find(entry=>entry.id==='garage');
  assert.ok(option.available&&option.cost>0&&option.rounds>0);
  assert.ok(career.startConstruction(state,'garage'));
  assert.equal(state.team.credits,5000-option.cost);
  assert.equal(career.startConstruction(state,'workshop'),false);
  for(let round=0;round<option.rounds;round++){completed(state);career.finish(state);}
  assert.equal(state.facilities.garage,2);
  assert.equal(state.clock.rounds,option.rounds);
  state.facilities.garage=3;
  assert.equal(career.startConstruction(state,'garage'),false);
});

test('development quotes disclose approaches and complete actual car-local upgrades',()=>{
  assert.equal(typeof career.projectQuote,'function');
  const state=fresh();
  const original=career.context(state,universe).spec.phys.base;
  const safe=career.projectQuote(state,universe,'part:power',{approach:'safe'});
  const bold=career.projectQuote(state,universe,'part:power',{approach:'bold'});
  assert.ok(safe.available&&safe.cost>0&&safe.rounds>bold.rounds&&safe.risk<bold.risk);
  assert.equal(career.beginDevelopment(state,universe,'part:power',{approach:'unknown'}),false);
  assert.ok(career.beginDevelopment(state,universe,'part:power',{approach:'safe'}));
  assert.equal(career.beginDevelopment(state,universe,'part:power'),false);
  for(let round=0;round<safe.rounds;round++){completed(state);career.finish(state);}
  assert.equal(state.garage[0].parts.power,1);
  assert.ok(career.context(state,universe).spec.phys.base>original);
  assert.equal(state.projects.length,0);
  state.garage[0].parts.power=3;
  assert.equal(career.beginDevelopment(state,universe,'part:power'),false);
  state.activeCar='car2';
  const car=structuredClone(state.garage[0]);car.id='car2';car.parts.power=0;
  state.garage.push(car);
  assert.equal(career.context(state,universe).spec.phys.base,original);
});

test('all upgrade disciplines produce bounded physical effects and electric labels remain truthful',()=>{
  assert.equal(typeof career.developmentOptions,'function');
  const state=fresh();
  const original=career.context(state,universe);
  state.factory=Object.fromEntries(Object.keys(state.factory).map(key=>[key,3]));
  state.garage[0].parts=Object.fromEntries(Object.keys(state.factory).map(key=>[key,3]));
  state.research={engine:3,reliability:3};
  const upgraded=career.context(state,universe);
  assert.ok(upgraded.spec.phys.base>original.spec.phys.base&&upgraded.spec.phys.base<=original.spec.phys.base*1.3);
  assert.ok(upgraded.spec.phys.grip>original.spec.phys.grip);
  assert.ok(upgraded.spec.phys.brake>original.spec.phys.brake);
  assert.ok(upgraded.spec.phys.mass<original.spec.phys.mass);
  assert.ok(upgraded.spec.managementEffects.transmissionEfficiency>1);
  assert.ok(upgraded.reliability>0&&upgraded.reliability<7);
  state.garage[0].specId='volt';
  const names=career.developmentOptions(state,universe).map(entry=>entry.name).join(' ');
  assert.match(names,/электр|инвертор|редуктор/i);
  assert.doesNotMatch(names,/турбин|выхлоп|зажиган/i);
});

test('driver training has an explicit price, consumes rounds and cannot exceed potential',()=>{
  assert.equal(typeof career.trainingQuote,'function');
  const state=fresh(),driver=state.personnel[0];
  const profile=career.driverProfile(driver);
  assert.equal(Object.keys(profile.stats).length,8);
  driver.potential=profile.stats.pace+1;
  const quote=career.trainingQuote(state,driver.id,'pace');
  assert.ok(quote.available&&quote.cost>0&&quote.gain<=1);
  assert.ok(career.trainDriver(state,driver.id,'pace'));
  assert.equal(career.trainDriver(state,driver.id,'pace'),false);
  for(let round=0;round<quote.rounds;round++){completed(state);career.finish(state);}
  assert.ok(driver.stats.pace<=driver.potential);
  assert.ok(driver.xp>0&&driver.age<=50);
  assert.equal(career.trainingQuote(state,driver.id,'pace').available,false);
  const coached=fresh();coached.team.credits=10000;
  assert.ok(career.hire(coached,'coach'));
  assert.ok(career.trainingQuote(coached,'starter','wetWeather').rounds<career.trainingQuote(fresh(),'starter','wetWeather').rounds);
});

test('terminating a fixed contract charges full severance and replaces an assigned driver',()=>{
  assert.equal(typeof career.releaseEmployee,'function');
  const state=fresh();
  assert.ok(career.hire(state,'d1'));
  state.driver='d1';state.team.credits=0;
  assert.ok(career.releaseEmployee(state,'d1'));
  assert.equal(state.finance.debt,190);
  assert.equal(state.driver,'starter');
  assert.equal(career.releaseEmployee(state,'missing'),false);
  assert.ok(career.releaseEmployee(state,'starter'));
  assert.ok(state.personnel.some(person=>person.id===state.driver&&person.role==='Пилот'));
});

test('selling inventory uses actual paid value and protects active and final vehicles',()=>{
  assert.equal(typeof career.sellCar,'function');
  const state=fresh();state.team.credits=100000;
  assert.equal(career.sellCar(state,universe,'car1'),false);
  const model=universe.cars.find(entry=>entry.id==='veloce');
  assert.ok(career.buy(state,model));
  const bought=state.garage.at(-1);bought.condition=50;
  const balance=state.team.credits;
  assert.ok(career.sellCar(state,universe,bought.id));
  assert.ok(state.team.credits>balance&&state.team.credits-balance<model.price);
  assert.equal(career.sellCar(state,universe,bought.id),false);
  const cost=career.serviceCost(state);
  state.garage[0].condition=60;
  assert.ok(career.serviceCar(state));
  assert.equal(state.garage[0].condition,100);
  assert.ok(cost>0);
});

test('risky sponsor failures charge disclosed penalties and expire on the shared clock',()=>{
  const state=fresh();state.team.reputation=30;
  const offer=career.sponsors.find(entry=>entry.penalty>0);
  assert.ok(offer);
  assert.ok(career.signSponsor(state,offer.id));
  completed(state);
  const player=state.race.participants.find(entry=>entry.player);player.finish=null;player.position=1;
  assert.ok(career.finish(state));
  assert.equal(state.results[0].sponsorPenalty,offer.penalty);
  assert.equal(state.sponsor.remaining,offer.length-1);
  assert.equal(state.ledger.find(entry=>entry.type==='sponsor-penalty').amount,-offer.penalty);
});

test('calendar and board goals derive from real work and decisions resolve only once',()=>{
  assert.equal(typeof career.calendarItems,'function');
  const state=fresh();
  const goal=career.teamGoals(state,universe).find(entry=>entry.id==='first-finish');
  assert.equal(goal.done,false);
  assert.ok(career.calendarItems(state,universe).some(entry=>entry.type==='race'));
  completed(state);career.finish(state);
  assert.equal(career.teamGoals(state,universe).find(entry=>entry.id==='first-finish').done,true);
  assert.ok(state.achievements.some(entry=>entry.id==='first-finish'));
  assert.ok(state.decisions.length);
  const decision=state.decisions[0],choice=decision.options[0];
  assert.ok(career.resolveDecision(state,decision.id,choice.id));
  const snapshot=structuredClone(state);
  assert.equal(career.resolveDecision(state,decision.id,choice.id),false);
  assert.deepEqual(state,snapshot);
});

test('changing preparation inputs invalidates a stale grid instead of starting with old data',()=>{
  const state=fresh();career.qualify(state,universe);
  state.garage[0].setup.values.finalDrive*=1.01;
  assert.equal(career.startRace(state,universe),false);
  assert.equal(state.grid,null);
  career.qualify(state,universe);
  assert.ok(career.startRace(state,universe));
});

test('a real single-speed electric setup can be persisted and resumed',()=>{
  const state=fresh(),model=universe.cars.find(entry=>entry.id==='volt');
  state.garage[0].specId=model.id;
  state.garage[0].setup=factorySetup(model);
  state.team.series='touring';
  assert.ok(career.validSave(state,universe));
  assert.ok(career.qualify(state,universe));
  assert.ok(career.startRace(state,universe));
  runRace(state.race,100);
  const restored=career.migrateSave(state,universe);
  assert.ok(restored);
  assert.deepEqual(runRace(restored.race,20000),runRace(state.race,20000));
});

test('new and restored event identities cannot be changed in memory',()=>{
  const state=fresh();career.qualify(state,universe);career.startRace(state,universe);
  assert.throws(()=>{state.race.eventId='2:rookie:1';},TypeError);
  const restored=career.migrateSave(state,universe);
  assert.throws(()=>{restored.race.eventId='2:rookie:1';},TypeError);
});

test('typed ledger identities and project targets are checked before accepting a v2 save',()=>{
  const state=fresh();career.changeMoney(state,100,'One');
  const duplicate=structuredClone(state);duplicate.ledger.push(structuredClone(duplicate.ledger[0]));
  assert.equal(career.validSave(duplicate),false);
  const invalid=structuredClone(state);invalid.ledger[0].amount='100';
  assert.equal(career.validSave(invalid),false);
  assert.ok(career.beginDevelopment(state,universe,'part:power',{approach:'safe'}));
  state.projects[0].key='unknown-effect';
  assert.equal(career.validSave(state),false);
});

test('project completion accounts for fitted-parts value without reselling the full project cost',()=>{
  const state=fresh();state.team.credits=100000;
  const model=universe.cars.find(entry=>entry.id==='veloce');
  career.buy(state,model);state.activeCar=state.garage.at(-1).id;
  const quote=career.projectQuote(state,universe,'part:power',{approach:'safe'});
  assert.ok(career.beginDevelopment(state,universe,'part:power',{approach:'safe'}));
  for(let index=0;index<quote.rounds;index++){completed(state);career.finish(state);}
  assert.equal(state.garage.at(-1).partsInvestment,quote.cost);
  const car=state.garage.at(-1);state.activeCar='car1';const balance=state.team.credits;
  assert.ok(career.sellCar(state,universe,car.id));
  assert.ok(state.team.credits-balance<(model.price+quote.cost)*.6);
});

test('repaying expense debt through income preserves every owed credit',()=>{
  const state=fresh();state.finance.debt=450;state.team.credits=0;
  assert.ok(career.changeMoney(state,200,'Income one'));
  assert.equal(state.finance.debt,250);assert.equal(state.team.credits,0);
  assert.ok(career.changeMoney(state,400,'Income two'));
  assert.equal(state.finance.debt,0);assert.equal(state.team.credits,150);
});
