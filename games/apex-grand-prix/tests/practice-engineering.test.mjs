import assert from 'node:assert/strict';
import { test } from 'node:test';
import { factorySetup, hardware } from '../src/tuning.js';
import { createThermalState, stepThermal } from '../src/engineering.js';

const api=await import('../src/practice-engineering.js').catch(error=>{if(error.code==='ERR_MODULE_NOT_FOUND')return {};throw error;});
const ids=['aurora','veloce','nord','kerbside','tempest','pinnacle','cinder','volt','stratos','apex-gt'];
const spec=id=>({id,name:id,phys:{top:178/3.6,base:11.2,mass:1},body:{wheelR:.33}});
const input={thermalRpmFraction:.8,thermalThrottle:.9,thermalBrake:.3,thermalSlip:.12,thermalRoadLoad:.7,thermalSpeedKmh:110,thermalAmbient:32};
function record(id='aurora',duration=10,start=0){
  const car=spec(id),samples=[];
  for(let tick=Math.round(start*10);tick<=Math.round(duration*10);tick++)samples.push({t:tick/10,speed:tick,actualRpm:3000,gear:2,throttle:.9,brake:.3,slip:.12,tempF:80,tempR:85,coolant:60+tick/10,oil:70+tick/10,...input});
  return {car:id,track:'apex-park',setup:factorySetup(car),samples,time:duration,initialThermal:createThermalState(car),conditions:{ambient:32,compound:'sport',session:'practice'}};
}

test('capture preserves exact thermal inputs and actual hot tyre pressure for every construction',()=>{
  assert.equal(typeof api.captureEngineeringSample,'function');
  for(const id of ids){
    const carSpec=spec(id),model=hardware(carSpec),setup=factorySetup(carSpec);
    setup.values.pressureF=27;setup.values.pressureR=29;
    const captured=api.captureEngineeringSample({spec:carSpec,powertrain:model,setup,rpm:.5,revFrac:.9,tyreTemp:[105,85],contact:[.72,.91],steer:Math.PI/6,engineLoad:.6,thermalInput:{rpmFraction:.8,throttle:.9,brake:.3,slip:.12,roadLoad:.7,speedKmh:110,ambient:32}});
    for(const [key,value] of Object.entries(input))assert.equal(captured[key],value,key);
    assert.equal(captured.pressureF,28.4);
    assert.equal(captured.pressureR,29.7);
    assert.equal(captured.actualRpm,model.idle+(model.redline-model.idle)*.5);
    assert.equal(captured.contactF,.72);assert.equal(captured.contactR,.91);
    assert(Math.abs(captured.steering-30)<1e-10);
    assert.equal(captured.engineLoad,.6);
    assert(Object.values(captured).every(Number.isFinite));
    assert(!('oilPressure' in captured));assert(!('fuelPressure' in captured));
  }
});

test('missing or invalid sensors remain absent instead of plausible zero readings',()=>{
  assert.equal(typeof api.captureEngineeringSample,'function');
  assert.deepEqual(api.captureEngineeringSample({thermalInput:{rpmFraction:NaN},tyreTemp:[Infinity],contact:[null]}),{});
  const captured=api.captureEngineeringSample({revFrac:.5,powertrain:{idle:900,redline:7300}});
  assert.equal(captured.actualRpm,3650);
});

test('finite but overflowing sensor calculations remain unavailable',()=>{
  const sample=api.captureEngineeringSample({rpm:1e308,powertrain:{redline:1e308,idle:0},steer:1e308});
  assert(Object.values(sample).every(Number.isFinite));
  const metrics=api.practiceMetrics(spec('aurora'),{powerFactor:1e308},'engine');
  assert.equal(metrics.find(metric=>metric.key==='powerFactor').value,null);
});

test('capture reconstructs core gearbox shaft RPM during a real stationary free-rev',async()=>{
  const noop=()=>{},gradient={addColorStop:noop};
  const context=new Proxy({createImageData:(w,h)=>({data:new Uint8ClampedArray(w*h*4)}),getImageData:(w,h)=>({data:new Uint8ClampedArray(w*h*4)}),createLinearGradient:()=>gradient,createRadialGradient:()=>gradient,measureText:()=>({width:20})},{get:(target,key)=>target[key]||noop});
  globalThis.document={createElement:()=>({getContext:()=>context})};
  globalThis.window={innerWidth:1280,innerHeight:720,devicePixelRatio:1};
  Object.defineProperty(globalThis,'navigator',{value:{maxTouchPoints:0},configurable:true});
  const {Vehicle}=await import('../src/vehicle.js');
  const {drivetrain}=await import('../src/tuning.js');
  const {CAR_SPECS}=await import('../src/cars.js');
  const carSpec=CAR_SPECS.find(car=>car.id==='aurora'),setup=factorySetup(carSpec);
  const car={spec:carSpec,setup,powertrain:drivetrain(carSpec,setup),manual:true,gearSel:1,shiftFlash:0,rpm:0,throttle:1};
  Vehicle.prototype.stepGearbox.call(car,1/60,0,0);
  const captured=api.captureEngineeringSample(car);
  assert(Math.abs(captured.actualRpm-1234.344495320584)<1e-8);
  assert.equal(car.revFrac*car.powertrain.redline,900,'wheel-coupled RPM stays at idle while the shaft free-revs');
});

test('focus follows explicit subsystem or the changed component and actual settings',()=>{
  assert.equal(typeof api.practiceFocus,'function');
  const s=spec('aurora');
  for(const [section,want] of [['engine','engine'],['gearing','gearing'],['suspension','suspension'],['brakes','chassis'],['tyres','chassis'],['aero','chassis'],['diff','gearing']])assert.equal(api.practiceFocus(s,factorySetup(s),section),want);
  for(const [component,want] of [['cooling','engine'],['transmission','gearing'],['dampers','suspension'],['brakeCooling','chassis']]){
    const setup=factorySetup(s);setup.components[component]=1;assert.equal(api.practiceFocus(s,setup,'overview'),want);
  }
  for(const [key,want] of [['gear2','gearing'],['springR','suspension'],['pressureF','chassis']]){
    const setup=factorySetup(s);setup.values[key]+=.1;assert.equal(api.practiceFocus(s,setup),want);
  }
});

test('focused metrics show relevant ICE and EV sensors with readable percentages',()=>{
  assert.equal(typeof api.practiceMetrics,'function');
  const sample={coolant:119,oil:70,motor:131,inverter:83,gearbox:40,clutch:90,brakes:300,powerFactor:.82,contactF:.73,contactR:.94,damperF:60,damperR:64,pressureF:29.4,pressureR:30.1,slip:.12,actualRpm:4000,gear:3};
  for(const id of ids)for(const focus of ['engine','gearing','suspension','chassis']){
    const metrics=api.practiceMetrics(spec(id),sample,focus);assert(metrics.length>0&&metrics.length<=4);
    assert(metrics.every(metric=>['key','label','value','unit','state'].every(key=>Object.hasOwn(metric,key))));
    if(id==='volt')assert(!metrics.some(metric=>['coolant','oil','clutch'].includes(metric.key)));
  }
  const ev=api.practiceMetrics(spec('volt'),sample,'engine');
  assert.equal(ev.find(metric=>metric.key==='powerFactor').value,82);
  assert.equal(ev.find(metric=>metric.key==='motor').state,'hot');
  assert.equal(api.practiceMetrics(spec('aurora'),sample,'suspension').find(metric=>metric.key==='contactF').value,73);
  assert(api.practiceMetrics(spec('aurora'),{},'engine').every(metric=>metric.value===null&&metric.state==='unavailable'));
});

test('factory replay uses frozen start and recorded physical time with checked ICE and EV trace values',()=>{
  assert.equal(typeof api.replayFactory,'function');
  for(const [id,key,want] of [['aurora','coolant',34.057901459427896],['volt','motor',33.7807155874722]]){
    const run=record(id,1),before=structuredClone(run);run.setup.components.cooling=2;
    const replay=api.replayFactory(spec(id),run);
    assert.equal(replay.available,true);assert.match(replay.label,/расч[её]т/i);
    assert.equal(replay.samples[0][key],25);
    assert(Math.abs(replay.samples.at(-1)[key]-want)<1e-9);
    assert.deepEqual(replay.samples.map(sample=>sample.t),run.samples.map(sample=>sample.t));
    assert(!('speed' in replay.samples.at(-1)));assert(!('bestLap' in replay));
    assert.deepEqual(run.initialThermal,before.initialThermal);
  }
});

test('factory replay follows changing inputs rather than speed or normalized RPM proxies',()=>{
  assert.equal(typeof api.replayFactory,'function');
  const run=record('aurora',1),state=createThermalState(spec('aurora'));
  for(let i=1;i<run.samples.length;i++){
    const sample=run.samples[i];sample.thermalBrake=i%2;sample.thermalRoadLoad=i/10;sample.thermalThrottle=i/10;sample.speed=999;sample.rpm=0;
    stepThermal(state,spec('aurora'),factorySetup(spec('aurora')),{rpmFraction:.8,throttle:i/10,brake:i%2,slip:.12,roadLoad:i/10,speedKmh:110,ambient:32},.1);
  }
  const replay=api.replayFactory(spec('aurora'),run);
  for(const key of ['coolant','gearbox','brakes','damperF'])assert(Math.abs(replay.samples.at(-1)[key]-state[key])<1e-9,key);
});

test('legacy, sparse, missing, nonfinite or truncated load histories cannot fabricate a factory comparison',()=>{
  assert.equal(typeof api.replayFactory,'function');
  const legacy=record();delete legacy.initialThermal;
  const missing=record();delete missing.samples[4].thermalRoadLoad;
  const invalid=record();invalid.samples[4].thermalAmbient=Infinity;
  const tail=record('aurora',10,3);
  const gap=record();gap.samples.splice(20,15);
  const ending=record();ending.time=15;
  const duplicate=record();duplicate.samples[4].t=duplicate.samples[3].t;
  const badDuration=record();badDuration.time=2;
  for(const run of [legacy,missing,invalid,tail,gap,ending,duplicate,badDuration,{samples:[]}]){
    const replay=api.replayFactory(spec('aurora'),run);assert.equal(replay.available,false);assert.equal(replay.samples.length,0);assert(replay.reason.length>0);
  }
});

test('previous comparison requires matching context and uses common physical duration',()=>{
  assert.equal(typeof api.selectPracticePrevious,'function');assert.equal(typeof api.practiceComparisonWindow,'function');
  const run=record('aurora',12),prior=record('aurora',8),wrong=record('volt',10),hot=record();hot.initialThermal.oil=Infinity;
  const conditions=record();conditions.conditions.ambient=27;
  const tyres=record();tyres.setup.compound='road';
  assert.equal(api.selectPracticePrevious(run,[prior,wrong,hot,conditions]),prior);
  assert.equal(api.selectPracticePrevious(run,[tyres]),tyres,'tyre tuning is an intended comparison, not an external condition');
  const window=api.practiceComparisonWindow(run,prior);
  assert.equal(window.available,true);assert.equal(window.start,0);assert.equal(window.end,8);assert.equal(window.duration,8);
  assert(window.current.every(sample=>sample.t>=0&&sample.t<=8));assert(window.previous.every(sample=>sample.t<=8));
  assert.equal(api.practiceComparisonWindow({...run,conditions:'unknown'},{...prior,conditions:'unknown'}).available,false);
  for(const previous of [wrong,hot,conditions,record('aurora',2),{...prior,conditions:null}])assert.equal(api.practiceComparisonWindow(run,previous).available,false);
});

test('warm-start runs remain comparable with a caveat and each factory replay uses its recorded start',()=>{
  const cold=record('aurora',10),warm=record('aurora',8);
  warm.initialThermal=createThermalState(spec('aurora'),40);
  const comparison=api.practiceComparisonWindow(cold,warm);
  assert.equal(comparison.available,true);
  assert.match(comparison.warning,/Температуры в начале различались.*прогрев/);
  assert.equal(api.selectPracticePrevious(cold,[warm]),warm);
  const coldReplay=api.replayFactory(spec('aurora'),cold),warmReplay=api.replayFactory(spec('aurora'),warm);
  assert.equal(coldReplay.available,true);assert.equal(warmReplay.available,true);
  assert.equal(coldReplay.samples[0].coolant,25);assert.equal(warmReplay.samples[0].coolant,40);
  assert(warmReplay.samples.at(-1).oil>coldReplay.samples[80].oil);
  const almostCold=record('aurora',8);almostCold.initialThermal.oil+=.05;
  assert.equal(api.practiceComparisonWindow(cold,almostCold).warning,'');
});
