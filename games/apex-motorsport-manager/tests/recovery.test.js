import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import * as core from '../src/core.js';
import {enterSeries,series} from '../src/series.js';
import {runRace} from '../src/race.js';
import {cloudSnapshot} from '../src/platform.js';
const u=JSON.parse(readFileSync(new URL('../src/universe.json',import.meta.url)));
const fresh=()=>core.initial(u,'Recovery','#65766a');
const race=s=>{assert.ok(core.qualify(s,u));assert.ok(core.startRace(s,u));runRace(s.race,24000);assert.ok(core.finish(s));};
const lowConditionCareer=()=>{
 const s=fresh();s.team.credits=0;s.garage[0].condition=30.1;race(s);
 assert.ok(s.garage[0].condition<30&&s.finance.debt>0);return s;
};

test('an advance can repay exact overdue expenses and make a damaged final car raceable',()=>{
 const s=lowConditionCareer(),debt=s.finance.debt;assert.ok(core.requestAdvance(s));
 assert.equal(typeof core.repayExpenseDebt,'function');assert.ok(core.repayExpenseDebt(s));
 assert.equal(s.finance.debt,0);assert.equal(s.team.credits,1800-debt);
 assert.ok(core.serviceCar(s));assert.ok(core.qualify(s,u));
 assert.ok(s.ledger.some(e=>e.type==='debt-repayment'&&e.amount===-debt&&e.debt===0));
});

test('essential repair credit avoids a debt softlock even after the seasonal advance was exhausted',()=>{
 const s=lowConditionCareer();s.finance.advanceSeasons.push(s.team.season);
 assert.equal(core.requestAdvance(s),false);
 const debt=s.finance.debt,cost=core.serviceCost(s);
 assert.ok(core.serviceCar(s));assert.equal(s.team.credits,0);assert.equal(s.finance.debt,debt+cost);assert.equal(s.garage[0].condition,100);
 assert.ok(core.signSponsor(s,'steady'));assert.ok(core.releaseEmployee(s,'eng'));assert.ok(core.releaseEmployee(s,'mech'));
 for(let i=0;i<3&&s.finance.debt;i++)race(s);
 assert.equal(s.finance.debt,0);assert.ok(s.team.credits>=0);assert.ok(core.validSave(s,u));
});

test('debt repayment refuses invalid or unaffordable amounts without changing the journal',()=>{
 assert.equal(typeof core.repayExpenseDebt,'function');
 const s=fresh();s.finance.debt=100;
 const before=JSON.stringify(s);
 for(const amount of [NaN,Infinity,-1,0,5001])assert.equal(core.repayExpenseDebt(s,amount),false);
 assert.equal(JSON.stringify(s),before);
});

test('selling the last class-eligible car is blocked even after selecting an ineligible active model',()=>{
 const s=fresh();s.team.credits=30000;assert.ok(core.buy(s,u.cars.find(c=>c.id==='tempest')));
 s.activeCar=s.garage.find(c=>c.specId==='tempest').id;
 assert.equal(core.sellCar(s,u,'car1'),false);
 assert.equal(s.garage.length,2);
 s.activeCar='car1';assert.ok(core.sellCar(s,u,s.garage.find(c=>c.specId==='tempest').id));
});

function lateFixture(){
 const s=fresh();s.team.credits=50000;s.team.reputation=100;s.clock.rounds=20;s.facilities.garage=3;s.facilities.workshop=3;s.facilities.simulator=3;
 assert.ok(core.buy(s,u.cars.find(c=>c.id==='tempest')));assert.ok(core.buy(s,u.cars.find(c=>c.id==='veloce')));return s;
}
test('previewing league changes preserves funded divisions and never enters class-illegal rivals',()=>{
 const s=lateFixture();core.context(s,u);const rookie=structuredClone(s.opponents);
 assert.ok(enterSeries(s,'elite',u.cars));let c=core.context(s,u);assert.ok(c.opponents.every(r=>c.championship.cars.includes(r.spec.id)));const elite=structuredClone(s.opponents);
 for(let i=0;i<4;i++){
  assert.ok(enterSeries(s,'rookie',u.cars));c=core.context(s,u);assert.deepEqual(s.opponents,rookie);
  assert.ok(enterSeries(s,'elite',u.cars));c=core.context(s,u);assert.deepEqual(s.opponents,elite);
  assert.ok(c.opponents.every(r=>c.championship.cars.includes(r.spec.id)));
 }
});

test('cloud round-trip preserves every visited division budget, driver and owned vehicle',()=>{
 const s=lateFixture();core.context(s,u);
 for(const entry of series.slice(1)){assert.ok(enterSeries(s,entry.id,u.cars));core.context(s,u);}
 const before=structuredClone(s.opponentLeagues);
 assert.ok(before&&Object.keys(before).length===4);
 const copy=cloudSnapshot(s);assert.ok(core.validSave(copy,u));
 for(const [id,roster] of Object.entries(before))for(const r of roster){
  const saved=copy.opponentLeagues[id].find(e=>e.id===r.id);
  assert.equal(saved.credits,r.credits);assert.equal(saved.debt,r.debt);assert.equal(saved.specId,r.specId);assert.deepEqual(saved.driver,r.driver);
 }
});


test('funded rival base growth remains serializable and cannot block race settlement',()=>{
 const s=fresh();core.context(s,u);const rival=s.opponents[0];
 rival.base.level=3;rival.development=Object.fromEntries(Object.keys(rival.development).map(key=>[key,5]));rival.rounds=2;
 const delta=8000-rival.credits;rival.credits+=delta;rival.totalIncome+=delta;
 assert.ok(core.validSave(s,u));race(s);
 assert.equal(s.opponents[0].base.level,4);assert.ok(core.validSave(s,u));
 assert.ok(core.migrateSave(JSON.parse(JSON.stringify(s)),u));
});
