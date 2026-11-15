import assert from 'node:assert/strict';
import { test } from 'node:test';
import { factorySetup, validateSetup, drivetrain, forecast, parameterSchema } from '../src/tuning.js';
import { inspect, REGULATIONS, setupFingerprint } from '../src/motorsport.js';

const noop=()=>{},gradient={addColorStop:noop};
const context=new Proxy({createImageData:(w,h)=>({data:new Uint8ClampedArray(w*h*4)}),getImageData:(w,h)=>({data:new Uint8ClampedArray(w*h*4)}),createLinearGradient:()=>gradient,createRadialGradient:()=>gradient,measureText:()=>({width:20})},{get:(target,key)=>target[key]||noop});
globalThis.document={createElement:()=>({getContext:()=>context})};
globalThis.window={innerWidth:1280,innerHeight:720,devicePixelRatio:1};
Object.defineProperty(globalThis,'navigator',{value:{maxTouchPoints:0},configurable:true});
const THREE=await import('../vendor/three.module.js');
THREE.TextureLoader.prototype.load=function(){return new THREE.Texture();};
const { CAR_SPECS }=await import('../src/cars.js');
const { performanceRating }=await import('../src/leagues.js');
const { Vehicle }=await import('../src/vehicle.js');

const engineering = await import('../src/engineering.js').catch(error => {
  if (error.code === 'ERR_MODULE_NOT_FOUND') return {};
  throw error;
});
const spec = CAR_SPECS.find(car => car.id === 'aurora');

test('old setups acquire neutral components and cooling controls without import errors', () => {
  const old = factorySetup(spec);
  delete old.components;
  delete old.values.coolingDuct;
  delete old.values.fanDuty;
  const checked = validateSetup(spec, old, {});
  assert.deepEqual(checked.errors, []);
  assert.equal(checked.setup.version, 1);
  assert.equal(checked.setup.values.coolingDuct, 65);
  assert.equal(checked.setup.values.fanDuty, 70);
  assert.deepEqual(checked.setup.components, { induction:0, internals:0, cooling:0, transmission:0, clutch:0, dampers:0, brakeCooling:0 });
});

test('component installation cannot exceed ownership or EV compatibility', () => {
  assert.equal(typeof engineering.normalizeComponents, 'function');
  const raw = { induction:2, clutch:1, cooling:1, unknown:2 };
  const checked = engineering.normalizeComponents(spec, raw, { induction:1, clutch:1 });
  assert.equal(checked.components.induction, 1);
  assert.equal(checked.components.cooling, 0);
  assert.equal(checked.components.clutch, 1);
  assert(checked.errors.length >= 3);
  const ev = engineering.normalizeComponents('volt', { induction:2, clutch:2 }, { induction:2, clutch:2 });
  assert.equal(ev.components.induction, 0);
  assert.equal(ev.components.clutch, 0);
  assert.equal(engineering.componentOptions('volt', 'clutch').length, 1);
  assert.equal(engineering.componentOptions(spec, 'constructor').length, 1,'inherited property is not a component category');
  assert(engineering.normalizeComponents(spec,JSON.parse('{"constructor":2}'),{}).errors.length,'unknown own keys are rejected');
  assert.equal(engineering.engineeringProfile('constructor').id,'aurora','unknown car metadata safely falls back');
});

test('ten construction profiles remain unique and component prices match each vehicle', () => {
  assert.equal(typeof engineering.engineeringProfile, 'function');
  const signatures = new Set();
  for (const car of CAR_SPECS) {
    const profile = engineering.engineeringProfile(car);
    assert(Object.isFrozen(profile.engine));
    signatures.add(JSON.stringify([profile.engine,profile.transmission,profile.suspension]));
    const options = engineering.componentOptions(car, 'cooling');
    assert.equal(options.length, 3);
    assert.equal(options[0].price, 0);
    assert(options[2].price > options[1].price && options[1].price > 0);
  }
  assert.equal(signatures.size, 10);
  assert(engineering.componentOptions('apex-gt','cooling')[1].price > engineering.componentOptions('aurora','cooling')[1].price);
});

test('owned power and transmission parts change actual wheel torque, forecast and technical limits', () => {
  const base = factorySetup(spec), tuned = structuredClone(base);
  tuned.components = { ...base.components, induction:2, internals:2, transmission:2 };
  const owned = { components:{ induction:2, internals:2, transmission:2 } };
  assert.deepEqual(validateSetup(spec,tuned,owned).errors, []);
  assert(validateSetup(spec,tuned,{}).errors.length > 0);
  assert(drivetrain(spec,tuned).peakTorque > drivetrain(spec,base).peakTorque * 1.08);
  assert(forecast(spec,tuned).powerKw > forecast(spec,base).powerKw * 1.08);
  assert(performanceRating(spec,tuned) > performanceRating(spec,base));
  const roughRoad = structuredClone(base);roughRoad.components.dampers=2;
  assert(performanceRating(spec,roughRoad) > performanceRating(spec,base),'technical rating includes real rough-road support');
  assert(!inspect(spec,tuned,owned,REGULATIONS.club).checks.find(check=>check.name==='Компоненты').ok);
  assert(inspect(spec,tuned,owned,REGULATIONS.free).checks.find(check=>check.name==='Компоненты').ok);
  assert.notEqual(setupFingerprint(spec.id,'apex-park',base),setupFingerprint(spec.id,'apex-park',tuned));
});

test('factory effects are neutral and cooling controls trade airflow against drag/accessory power', () => {
  assert.equal(typeof engineering.componentEffects, 'function');
  const base = factorySetup(spec), effects = engineering.componentEffects(spec, base);
  for(const key of ['power','efficiency','mass','drag']) assert.equal(effects[key],1,key);
  const cooling = structuredClone(base);
  cooling.values.coolingDuct=100; cooling.values.fanDuty=100;
  const cooled=engineering.componentEffects(spec,cooling);
  assert(cooled.cooling > effects.cooling);
  assert(cooled.drag > effects.drag);
  assert(cooled.efficiency < effects.efficiency);
  assert.deepEqual(parameterSchema(spec).filter(p=>['coolingDuct','fanDuty'].includes(p.key)).map(p=>[p.min,p.max]),[[25,100],[30,100]]);
});

test('shared loaded thermal model heats, derates and cools ICE and EV without frame-rate drift', () => {
  assert.equal(typeof engineering.stepThermal, 'function');
  const load={rpmFraction:.95,throttle:1,speedKmh:160,brake:1,slip:.7,roadLoad:2,ambient:32};
  for(const id of ['aurora','volt']) {
    const car=CAR_SPECS.find(car=>car.id===id), setup=factorySetup(car);
    setup.values.coolingDuct=25; setup.values.fanDuty=30;
    const hot=engineering.createThermalState(car,32), fine=engineering.createThermalState(car,32);
    for(let i=0;i<600;i++)engineering.stepThermal(hot,car,setup,load,1);
    for(let i=0;i<600*60;i++)engineering.stepThermal(fine,car,setup,load,1/60);
    assert.equal(engineering.thermalStatus(car,hot).level,'hot');
    assert(hot.powerFactor < .98 && hot.brakeFactor < .99 && hot.damperFactor < .99);
    for(const key of Object.keys(hot)) {
      assert(Number.isFinite(hot[key]),id+' '+key+' finite');
      assert(Math.abs(hot[key]-fine[key]) < .2,id+' '+key+' frame-rate drift');
    }
    const cooled=engineering.createThermalState(car,32), upgraded=structuredClone(setup);
    upgraded.components={...setup.components,cooling:2,brakeCooling:2,dampers:2};
    upgraded.values.coolingDuct=100;upgraded.values.fanDuty=100;
    for(let i=0;i<600;i++)engineering.stepThermal(cooled,car,upgraded,load,1);
    assert(cooled.coolant < hot.coolant && cooled.brakes < hot.brakes && cooled.damperF < hot.damperF);
    const before=hot.coolant;
    for(let i=0;i<300;i++)engineering.stepThermal(hot,car,setup,{ambient:25,speedKmh:100},1);
    assert(hot.coolant < before);
    const snapshot=structuredClone(hot);
    engineering.stepThermal(hot,car,setup,load,NaN);
    assert.deepEqual(hot,snapshot);
  }
});

test('overheat protection reduces heat generation with the delivered power instead of running away',()=>{
  assert.equal(typeof engineering.stepThermal,'function');
  const state=engineering.createThermalState(spec,35),setup=factorySetup(spec);
  for(let i=0;i<1200;i++)engineering.stepThermal(state,spec,setup,{rpmFraction:1,throttle:1,speedKmh:0,ambient:35},1);
  assert(state.coolant>118&&state.coolant<180,'limp mode reaches a bounded hot equilibrium');
  assert(state.powerFactor>.4&&state.powerFactor<.9,'protection retains limited power');
});

test('non-finite inputs and a corrupt reservoir cannot poison shared sensors',()=>{
  assert.equal(typeof engineering.stepThermal,'function');
  const state=engineering.createThermalState('volt',Infinity);
  Object.assign(state,{motor:NaN,inverter:Infinity,time:Infinity});
  engineering.stepThermal(state,'volt',{}, {ambient:NaN,rpmFraction:Infinity,throttle:NaN,speedKmh:Infinity,brake:NaN,slip:Infinity,roadLoad:NaN},.1);
  for(const [key,value] of Object.entries(state))assert(Number.isFinite(value),key+' stays finite');
});

const flat={length:100000,n:100000,halfWidth:10000,apron:10010,rx:[],rz:[],tx:[],tz:[],project(x,z,index,out={}){return Object.assign(out,{s:z,index:Math.max(0,Math.floor(z)),x:0,z,y:0,lateral:x,halfWidth:30});}};
function vehicle(setup=factorySetup(spec)){
  const car=new Vehicle({...spec,setup},flat,{isPlayer:false});
  car.placeAt(0,0,0);car.vz=25;car.gearSel=3;return car;
}
test('real race solver applies power and brake fade while online factory prediction stays neutral',()=>{
  const cold=vehicle(),hot=vehicle(),online=vehicle();
  assert(hot.thermal,'vehicle exposes the shared sensor state');
  for(const car of [hot,online])Object.assign(car.thermal,{coolant:210,oil:230,gearbox:220,clutch:300,brakes:950,damperF:210,damperR:210});
  online.networkStock=true;
  const controls={throttle:1,brake:0,steer:0};
  for(const car of [cold,hot,online])car.update(1/120,controls);
  assert(hot.tyreContext.drive<cold.tyreContext.drive*.8,'thermal derating reaches the contact solver');
  assert.equal(online.tyreContext.drive,cold.tyreContext.drive,'online bypasses unsynchronised engine temperatures');
  for(const car of [cold,hot,online])car.update(1/120,{throttle:0,brake:1,steer:0});
  assert(hot.tyreContext.brake<cold.tyreContext.brake*.8,'hot brakes produce less actual braking demand');
  assert.equal(online.thermal.time,0,'online prediction never evolves workshop thermal state');
});
test('purchased dampers improve rough-road contact and hot damper oil loses that support',()=>{
  const base=factorySetup(spec),parts=structuredClone(base);parts.components.dampers=2;
  const stock=vehicle(base),upgraded=vehicle(parts),hot=vehicle(parts);
  assert(hot.thermal,'vehicle exposes thermal damper state');
  hot.thermal.damperF=250;hot.thermal.damperR=250;
  for(const car of [stock,upgraded,hot]){car.lastRoadY=-.0005;car.update(1/120,{throttle:0,brake:0,steer:0});}
  assert(upgraded.contact[0]>stock.contact[0],'paid dampers retain more front contact over a crest');
  assert(hot.contact[0]<upgraded.contact[0],'hot damper loses contact support');
});
