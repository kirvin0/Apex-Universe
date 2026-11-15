import test from 'node:test';
import assert from 'node:assert/strict';
const noop=()=>{},gradient={addColorStop:noop};
const ctx=new Proxy({createImageData(w,h){return {data:new Uint8ClampedArray(w*h*4)};},createLinearGradient:()=>gradient,createRadialGradient:()=>gradient,measureText:()=>({width:20})},{get:(t,k)=>k in t?t[k]:noop});
globalThis.document={createElement:()=>({width:256,height:256,getContext:()=>ctx})};globalThis.window={innerWidth:1280,innerHeight:720,devicePixelRatio:1};
Object.defineProperty(globalThis,'navigator',{value:{maxTouchPoints:0},configurable:true});
const {Telemetry}=await import('../src/motorsport.js'),{specById}=await import('../src/cars.js');
const {factorySetup,drivetrain}=await import('../src/tuning.js'),{createThermalState}=await import('../src/engineering.js');

test('a road session captures the actual rig inputs and immutable start conditions',()=>{
  const spec=specById('aurora'),setup=factorySetup(spec),thermal=createThermalState(spec);
  const car={powertrain:drivetrain(spec,setup),setup,thermal,speedKmh:42,revFrac:.6,rpm:.5,gear:2,throttle:.7,brake:.2,aLong:1,lastLatAccel:.3,kapF:.02,kapR:.01,omega:.1,tyreTemp:[80,70],tyreWear:[0,0],contact:[.9,.95],thermalInput:{rpmFraction:.6,throttle:.7,brake:.2,slip:.02,roadLoad:1.2,speedKmh:42,ambient:25}};
  const conditions={ambient:25,mode:'circuit'},telemetry=new Telemetry(spec.id,'apex-park',setup,{initialThermal:thermal,conditions,focus:'suspension'});
  thermal.coolant=99;conditions.ambient=35;telemetry.update(.016,car);
  assert.equal(telemetry.initialThermal.coolant,25);assert.equal(telemetry.conditions.ambient,25);assert.equal(telemetry.focus,'suspension');
  assert.equal(telemetry.samples[0].thermalRoadLoad,1.2);assert.equal(telemetry.samples[0].contactF,.9);
  assert.equal(telemetry.samples[0].pressureF,setup.values.pressureF+(80-65)*.035);
});
test('recording freezes temperatures after countdown and cannot be rebased mid-run',()=>{
  const spec=specById('aurora'),thermal=createThermalState(spec),telemetry=new Telemetry(spec.id,'apex-park',factorySetup(spec),{initialThermal:thermal});
  thermal.coolant=25.08;telemetry.beginRecording({thermal});assert.equal(telemetry.initialThermal.coolant,25.08);
  telemetry.time=1;thermal.coolant=45;telemetry.beginRecording({thermal});assert.equal(telemetry.initialThermal.coolant,25.08);
});
