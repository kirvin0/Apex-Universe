import test from 'node:test';
import assert from 'node:assert/strict';
import {factorySetup} from '../src/tuning.js';
import {engineeringProfile} from '../src/engineering.js';
const {EngineeringLab}=await import('../src/engineering-lab.js');

const ice={id:'aurora',name:'Aurora',body:{wheelR:.33},phys:{top:178/3.6,base:11.2,mass:1}};
const ev={id:'volt',name:'Volt',body:{wheelR:.35},phys:{top:214/3.6,base:17.1,mass:1.18}};

// Keep real lab/bench behavior; the DOM and RAF are the unavailable browser boundary.
function harness(spec=ice,section='engine'){
  const nodes=new Map(),listeners={},pending=new Map(),states=[];let nextId=0;
  const node=()=>({textContent:'',innerHTML:'',dataset:{},style:{},attrs:{},setAttribute(key,value){this.attrs[key]=value;},replaceChildren(){},append(){},remove(){},classList:{toggle(){}}});
  const element={...node(),addEventListener(type,listener){listeners[type]=listener;},querySelector(selector){if(!nodes.has(selector))nodes.set(selector,node());return nodes.get(selector);},querySelectorAll(){return [];}};
  globalThis.document={hidden:false,createElement:()=>element,addEventListener(){},removeEventListener(){}};
  globalThis.requestAnimationFrame=callback=>{pending.set(++nextId,callback);return nextId;};
  globalThis.cancelAnimationFrame=id=>pending.delete(id);
  const lab=new EngineeringLab();Object.assign(lab,{spec,tuned:spec,setup:factorySetup(spec),profile:engineeringProfile(spec),section,mode:section==='suspension'?'suspension':section==='engine'?'pull':'gearing',ambient:25});
  lab.viewer={setState:state=>states.push(state),dispose(){},resetView(){}};
  lab.newBench();lab.renderControls();lab.draw();
  return {lab,nodes,pending,states,click(action){listeners.click({target:{closest:()=>({dataset:{lab:action}})}});},changeLive(key,value){listeners.change({target:{dataset:{liveValue:key},value:String(value)}});},tick(now){const [id,callback]=pending.entries().next().value;pending.delete(id);callback(now);}};
}
test('resuming a rig cannot compare against a factory snapshot from an earlier time',()=>{
  let scheduled=0,cancelled=0;globalThis.requestAnimationFrame=()=>++scheduled;globalThis.cancelAnimationFrame=id=>{cancelled=id;};
  const lab=Object.create(EngineeringLab.prototype);lab.bench={frame:()=>({finished:false})};lab.draw=()=>{};lab.stockFrame={elapsed:10};
  lab.start();assert.equal(lab.stockFrame,null);assert.equal(lab.running,true);
  lab.pause();assert.equal(lab.running,false);assert.equal(cancelled,1);assert.equal(lab.raf,null);
});

test('working cutaway starts with a run and pause keeps the full last telemetry frozen',()=>{
  const {lab,states,nodes,pending,tick,click}=harness(ice,'chassis');
  assert.equal(states.at(-1).working,false,'zero-time rig is assembled');
  click('run');tick(0);tick(100);
  const moving=states.at(-1);
  assert.equal(moving.working,true);assert.equal(moving.running,true);
  assert.equal(nodes.get('[data-lab="working"]').attrs['aria-pressed'],'true');
  assert.equal(moving.telemetry.elapsed,.1);
  for(const key of ['throttle','brake','slip','roadLoad','speedKmh','gear','rpm','suspensionPhase'])assert.equal(moving.telemetry[key],lab.bench.frame()[key],key);
  assert.equal(moving.telemetry.brakes,lab.bench.frame().thermal.brakes);
  click('run');assert.equal(pending.size,0);
  assert.equal(states.at(-1).working,true);assert.equal(states.at(-1).running,false);
  assert.deepEqual(states.at(-1).telemetry,moving.telemetry);
  click('working');assert.equal(states.at(-1).working,false);
  click('run');assert.equal(states.at(-1).working,false,'resume respects explicit cutaway choice');
  click('run');lab.dispose();assert.equal(pending.size,0);
});

test('reset and changed setup start a fresh assembled rig without stale operation state',()=>{
  const {lab,states,click,tick,pending}=harness();
  click('run');tick(0);tick(100);click('reset');
  assert.equal(pending.size,0);assert.equal(lab.bench.elapsed,0);assert.equal(states.at(-1).working,false);
  click('run');assert.equal(states.at(-1).working,true,'reset re-arms the first-run cutaway');
  lab.pause();lab.signature=JSON.stringify([ice.id,lab.setup]);
  const changed=structuredClone(lab.setup);changed.components.cooling=1;
  lab.mount({append(){}},{spec:ice,tuned:ice,setup:changed,section:'engine'});
  assert.equal(lab.bench.elapsed,0);assert.equal(states.at(-1).working,false);
  assert.equal(lab.bench.setup.components.cooling,1);
  lab.dispose();
});

test('completed cutaway remains visible with no animation frame left scheduled',()=>{
  const {lab,states,pending,click,tick}=harness();
  lab.bench.step(17.95);click('run');tick(0);tick(100);
  assert.equal(lab.bench.frame().finished,true);
  assert.equal(states.at(-1).working,true);assert.equal(states.at(-1).running,false);assert.equal(pending.size,0);
  lab.dispose();
});

test('section sensors and heat focus exclude irrelevant EV combustion parts',()=>{
  const {lab}=harness(ev);
  assert.deepEqual(lab.sensorKeys(),['motor','inverter','coolant']);assert.equal(lab.heatSensor(),'motor');
  lab.section='gearing';assert.deepEqual(lab.sensorKeys(),['gearbox']);assert.equal(lab.heatSensor(),'gearbox');
  const entries=lab.operationReadouts(lab.bench.step(1));
  assert(entries.some(entry=>entry.key==='gear'&&entry.value==='Фиксированная'));
  assert(!entries.some(entry=>['clutch','shift','cylinders'].includes(entry.key)));
  lab.section='suspension';assert.deepEqual(lab.sensorKeys(),['damperF','damperR']);assert.equal(lab.heatSensor(),'damperF');
  lab.section='chassis';assert.deepEqual(lab.sensorKeys(),['brakes']);assert.equal(lab.heatSensor(),'brakes');
  lab.dispose();
});

test('operation readouts describe actual programme load and do not invent boost pressure',()=>{
  const {lab}=harness();
  const engine=lab.operationReadouts(lab.bench.step(1));
  assert(engine.some(entry=>entry.key==='throttle'&&entry.value==='100'));
  assert(engine.some(entry=>entry.key==='fan'&&entry.value==='70'));
  assert(engine.some(entry=>entry.key==='turbo'&&entry.value==='Под нагрузкой'));
  lab.section='chassis';lab.mode='gearing';lab.newBench();
  const frame=lab.bench.step(21),chassis=lab.operationReadouts(frame);
  assert(chassis.some(entry=>entry.key==='brake'&&entry.value==='55'));
  assert(chassis.some(entry=>entry.key==='speed'&&Number(entry.value)>0));
  lab.dispose();
});

test('compact chassis controls operate its actual braking cycle and reset the same rig',()=>{
  const {lab,click,tick,states,nodes,pending}=harness(ice,'chassis');
  lab.bench.step(20.9);click('compact-run');
  assert.equal(lab.running,true);tick(0);tick(100);
  assert.equal(states.at(-1).section,'chassis');assert.equal(states.at(-1).telemetry.brake,.55);
  assert.equal(nodes.get('[data-lab=compact-run]').textContent,'Пауза');
  assert.match(nodes.get('#lab-compact-time').textContent,/21\.0 \/ 120/);
  click('compact-run');assert.equal(lab.running,false);assert.equal(pending.size,0);
  click('compact-reset');assert.equal(lab.bench.elapsed,0);assert.equal(states.at(-1).working,false);
  lab.dispose();
});

test('hidden and suspended rigs cancel work and repeated start never creates a second loop',()=>{
  const {lab,click,pending}=harness();
  click('run');lab.start();assert.equal(pending.size,1);
  document.hidden=true;lab.onVisibility();assert.equal(lab.running,false);assert.equal(pending.size,0);
  lab.start();assert.equal(pending.size,0,'hidden workshop cannot start a rig');
  document.hidden=false;lab.start();assert.equal(pending.size,1);
  lab.suspend();assert.equal(pending.size,0);assert.equal(lab.viewer,null);
  lab.dispose();
});

test('factory comparison pauses at the same programmed instant and clears on resume',()=>{
  const {lab,click,pending}=harness(ice,'gearing');
  lab.bench.step(12);click('run');click('compare');
  assert.equal(lab.running,false);assert.equal(pending.size,0);
  assert.equal(lab.stockFrame.elapsed,12);assert.equal(lab.stockFrame.gear,lab.bench.frame().gear);
  assert.equal(lab.stockFrame.thermal.time,lab.bench.frame().thermal.time);
  assert.equal(lab.working,true);
  click('run');assert.equal(lab.stockFrame,null);lab.dispose();
});

test('brakes open their detached mechanism and use brake heat rather than coolant',()=>{
  const {lab,states}=harness(ice,'brakes');
  assert.equal(states.at(-1).section,'brakes');assert.equal(lab.heatSensor(),'brakes');assert.deepEqual(lab.sensorKeys(),['brakes']);
  lab.dispose();
});

test('live rig changes persist through accepted workshop callback without restarting the run',()=>{
  const {lab,click,tick,changeLive,pending,nodes}=harness();let accepted;
  lab.onSetupChange=(setup,context)=>{accepted={setup,context};return true;};
  click('run');tick(0);tick(100);lab.stockFrame={old:true};lab.priorRun={old:true};
  const before=lab.bench.frame(),initialSamples=lab.bench.samples.length;
  changeLive('ecu',.8);
  assert.equal(lab.running,true);assert.equal(pending.size,1);assert.equal(lab.bench.elapsed,before.elapsed);
  assert.deepEqual(lab.bench.frame().thermal,before.thermal);assert(lab.bench.samples.length>initialSamples);
  assert.equal(accepted.setup.values.ecu,.8);assert.equal(accepted.context.source,'bench-live');
  assert.deepEqual(accepted.setup.components,lab.setup.components);
  assert.equal(lab.setup.values.ecu,.8);assert.equal(lab.stockFrame,null);assert.equal(lab.priorRun,null);
  assert.equal(nodes.get('[data-lab=compare]').disabled,true);
  assert.match(nodes.get('#lab-control-history').innerHTML,/0\.1/);
  click('run');changeLive('fanDuty',90);assert.equal(lab.running,false);assert.equal(lab.bench.elapsed,before.elapsed);
  assert.equal(lab.setup.values.fanDuty,90);lab.dispose();
});

test('rejected live settings leave the draft, controls and hot timeline unchanged',()=>{
  const {lab,changeLive,nodes}=harness();lab.bench.step(12);lab.onSetupChange=()=>false;
  const before=lab.bench.frame();changeLive('fanDuty',90);
  assert.deepEqual(lab.bench.frame(),before);assert.equal(lab.setup.values.fanDuty,70);
  assert.equal(nodes.get('[data-live-value="fanDuty"]').value,'70');
  assert.equal(lab.bench.controlChanges.length,0);lab.dispose();
});

test('whole-car switch selects rolling pull while aggregate keeps its ordinary programmes',()=>{
  const {lab,states,click}=harness();lab.section='dyno';
  assert.equal(lab.viewerSection(),'engine');click('vehicle');
  assert.equal(lab.mode,'vehicle');assert.equal(states.at(-1).section,'vehicle');
  assert(lab.bench.step(9).speedKmh>0);click('aggregate');
  assert.equal(lab.mode,'pull');assert.equal(states.at(-1).section,'engine');assert.equal(lab.bench.elapsed,0);
  lab.dispose();
});

test('completed power pulls show recorded peaks and a separate horsepower curve with RPM axes',()=>{
  const {lab,nodes}=harness();lab.bench.step(18);lab.draw();
  assert.equal(nodes.get('#lab-power-result').hidden,false);
  assert.match(nodes.get('#lab-power-result').innerHTML,/л\.с\./);assert.match(nodes.get('#lab-power-result').innerHTML,/кВт/);assert.match(nodes.get('#lab-power-result').innerHTML,/Н·м/);
  assert.equal(nodes.get('#lab-rpm-chart').hidden,false);
  const plot=nodes.get('#lab-rpm-chart svg').innerHTML;
  assert.match(plot,/об\/мин/);assert.match(plot,/л\.с\./);assert.match(plot,/8000/);
  assert(!/NaN|Infinity/.test(plot));
  lab.bench.reset();lab.draw();assert.equal(nodes.get('#lab-power-result').hidden,true);
  lab.dispose();
});

test('previous run comparison requires the same air temperature and states its actual duration',()=>{
  const {lab,nodes}=harness();const previous=lab.bench.step(18);
  lab.lastRuns.set('aurora:pull:25',previous);lab.newBench();assert.equal(lab.priorRun,previous);
  lab.bench.step(5);lab.draw();
  assert.match(nodes.get('#lab-comparison').innerHTML,/18\.0 с/);assert.match(nodes.get('#lab-comparison').innerHTML,/25 °C/);
  lab.ambient=15;lab.newBench();assert.equal(lab.priorRun,undefined);
  lab.priorRun=previous;lab.draw();assert.equal(nodes.get('#lab-comparison').hidden,true,'stale hot-weather frame is rejected even if assigned directly');
  lab.dispose();
});
