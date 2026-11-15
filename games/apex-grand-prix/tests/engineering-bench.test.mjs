import test from 'node:test';
import assert from 'node:assert/strict';
import { factorySetup, drivetrain, torqueAt } from '../src/tuning.js';

const ice = { id:'aurora', body:{wheelR:.33}, phys:{top:178/3.6,base:11.2,mass:1} };
const ev = { id:'volt', body:{wheelR:.35}, phys:{top:214/3.6,base:17.1,mass:1.18} };
const module = () => import('../src/engineering-bench.js');

test('bench shaft output uses the installed shared drivetrain for ICE and EV', async () => {
  const { benchSample } = await module();
  for (const spec of [ice,ev]) {
    const setup=factorySetup(spec), model=drivetrain(spec,setup);
    const sample=benchSample(spec,setup,'pull',9);
    assert(sample.rpm>model.idle && sample.rpm<model.redline);
    assert(sample.gear>=1 && sample.gear<=model.gears);
    assert.equal(sample.torqueNm,torqueAt(model,sample.rpm)*sample.input.throttle);
    assert.equal(sample.powerKw,sample.torqueNm*sample.rpm*Math.PI/30000);
    const limited=structuredClone(setup);limited.values.ecu=.75;
    assert(benchSample(spec,limited,'pull',9).powerKw<sample.powerKw*.8);
    const tuned={...spec,phys:{...spec.phys,base:spec.phys.base*1.2},stockPhys:spec.phys};
    assert(benchSample(tuned,setup,'pull',9).powerKw>sample.powerKw*1.15,'preinstalled legacy upgrades remain in output');
  }
});

test('all scenarios exercise their subsystem, including a single-speed EV', async () => {
  const { BENCH_MODES, benchSample } = await module();
  assert.equal(BENCH_MODES.length,4);
  const setup=factorySetup(ice),gears=new Set(),bumps=[];
  for(let t=0;t<30;t+=.1){gears.add(benchSample(ice,setup,'gearing',t).gear);bumps.push(benchSample(ice,setup,'suspension',t).input.roadLoad);}
  assert(gears.size>=4,'repeated shift cycles reach several actual ratios');
  assert(Math.max(...bumps)-Math.min(...bumps)>.5,'damper rig applies varying road loads');
  assert.equal(benchSample(ev,factorySetup(ev),'gearing',12).gear,1);
  assert.equal(benchSample(ice,setup,'endurance',100).input.speedKmh,0,'no-airflow load is explicit');
});

test('fixed-step traces agree across rendering rates and history does not mutate old frames', async () => {
  const { EngineeringBench } = await module();
  const a=new EngineeringBench(ice,factorySetup(ice),{mode:'endurance'}), b=new EngineeringBench(ice,factorySetup(ice),{mode:'endurance'});
  const first=a.frame();
  for(let i=0;i<60*60;i++)a.step(1/60);
  for(let i=0;i<60*24;i++)b.step(1/24);
  assert(Math.abs(a.frame().elapsed-60)<1e-8);
  for(const key of ['coolant','oil','gearbox','powerFactor'])assert(Math.abs(a.frame().thermal[key]-b.frame().thermal[key])<1e-8,key+' timestep agreement');
  assert.equal(first.elapsed,0);assert.equal(first.thermal.time,0);
  assert(a.samples.length>=60 && a.samples.length<=360);
});

test('loaded endurance exposes hot aggregates and upgraded cooling improves output', async () => {
  const { EngineeringBench }=await module();
  const {thermalStatus}=await import('../src/engineering.js');
  for(const spec of [ice,ev]){
    const setup=factorySetup(spec),cooled=structuredClone(setup);
    cooled.components={...cooled.components,cooling:2};
    const stock=new EngineeringBench(spec,setup,{mode:'endurance',ambient:35}),upgrade=new EngineeringBench(spec,cooled,{mode:'endurance',ambient:35});
    const hot=stock.step(180),cool=upgrade.step(180),sensor=spec.id==='volt'?'motor':'coolant';
    assert.equal(thermalStatus(spec,hot.thermal).level,'hot',spec.id+' loaded stationary rig is hot');
    assert(cool.thermal[sensor]<hot.thermal[sensor]-5,spec.id+' cooling changes temperature meaningfully');
    assert(hot.thermal.powerFactor<1,spec.id+' heat limits shaft power');
    assert(cool.powerKw>hot.powerKw,spec.id+' better cooling retains power');
  }
});

test('damper load heats both axles and performance fade responds to installed dampers', async () => {
  const { EngineeringBench }=await module();
  const setup=factorySetup(ice),upgraded=structuredClone(setup);upgraded.components={...upgraded.components,dampers:2};
  const a=new EngineeringBench(ice,setup,{mode:'suspension',ambient:35}),b=new EngineeringBench(ice,upgraded,{mode:'suspension',ambient:35});
  const stock=a.step(150),improved=b.step(150);
  assert(stock.thermal.damperF>70 && stock.thermal.damperR>70);
  assert(stock.thermal.damperFactor<1);
  assert(improved.thermal.damperF<stock.thermal.damperF);
  assert(improved.thermal.damperFactor>stock.thermal.damperFactor);
});

test('stop, reset and finite-delta handling preserve final values and bound history', async () => {
  const { EngineeringBench }=await module();
  const bench=new EngineeringBench(ice,factorySetup(ice),{mode:'endurance',ambient:100});
  const initial=bench.frame();assert.equal(initial.input.ambient,40);
  for(const dt of [NaN,Infinity,-1,0])assert.deepEqual(bench.step(dt),initial);
  const final=bench.step(10000);assert.equal(final.elapsed,final.duration);assert.equal(final.finished,true);
  assert.deepEqual(bench.step(30),final);
  assert(bench.samples.length<=360);
  assert.equal(bench.samples.at(-1).t,final.duration);
  for(const sample of bench.samples)for(const value of Object.values(sample))if(typeof value==='number')assert(Number.isFinite(value));
  assert.deepEqual(bench.reset(),initial);assert.equal(bench.samples.length,1);
  assert.equal(new EngineeringBench(ev,factorySetup(ev),{ambient:-10}).frame().input.ambient,15);
});

test('fractional rendering frames finish exactly at the prescribed scenario duration', async () => {
  const { EngineeringBench }=await module();
  const bench=new EngineeringBench(ice,factorySetup(ice),{mode:'endurance'});
  for(let i=0;i<4320;i++)bench.step(1/24);
  assert.equal(bench.frame().finished,true);
  assert.equal(bench.frame().elapsed,180);
});

test('gearbox torque interruptions honor installed shared shift duration in seconds', async () => {
  const {benchSample}=await module();
  const setup=factorySetup(ice),fast=structuredClone(setup);fast.components={...fast.components,transmission:2};
  assert.equal(benchSample(ice,setup,'gearing',3.49).input.throttle,.12);
  assert.equal(benchSample(ice,fast,'gearing',3.49).input.throttle,1);
});
