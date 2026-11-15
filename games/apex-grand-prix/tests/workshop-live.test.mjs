import test from 'node:test';import assert from 'node:assert/strict';
const noop=()=>{},gradient={addColorStop:noop},ctx=new Proxy({createImageData:(w,h)=>({data:new Uint8ClampedArray(w*h*4)}),createLinearGradient:()=>gradient,createRadialGradient:()=>gradient,measureText:()=>({width:20})},{get:(t,k)=>t[k]||noop});
globalThis.document={createElement:()=>({getContext:()=>ctx})};globalThis.window={innerWidth:1280,innerHeight:720,devicePixelRatio:1};Object.defineProperty(globalThis,'navigator',{value:{maxTouchPoints:0},configurable:true});
const {Workshop,parcSignature}=await import('../src/workshop.js'),{specById}=await import('../src/cars.js'),{factorySetup}=await import('../src/tuning.js');
const make=()=>{const w=Object.create(Workshop.prototype);w.spec=specById('aurora');w.draft=factorySetup(w.spec);w.undo=[];w.redo=[];w.menu={career:{upgrades:{aurora:{}},workshop:{},credits:999}};w.root={querySelector:()=>null,querySelectorAll:()=>[]};w.persist=()=>true;w.render=()=>assert.fail('A live adjustment must not rebuild the running rig');return w;};
test('live fan control persists the setup without rebuilding or resetting the rig',()=>{
 const w=make(),next=structuredClone(w.draft);next.values.fanDuty=90;assert.equal(w.applyBenchSetup(next),true);assert.equal(w.draft.values.fanDuty,90);assert.equal(w.undo.length,1);assert.equal(w.menu.career.credits,999);
});
test('live callback rejects physical changes, closed-park changes and failed storage atomically',()=>{
 const w=make(),before=structuredClone(w.draft),next=structuredClone(before);next.values.fanDuty=90;
 const physical=structuredClone(before);physical.values.springF=90;assert.equal(w.applyBenchSetup(physical),false);assert.deepEqual(w.draft,before);
 w.lock={car:'aurora',track:'apex-park',signature:parcSignature('aurora','apex-park',before)};assert.equal(w.applyBenchSetup(next),false);assert.deepEqual(w.draft,before);
 w.lock=null;w.persist=()=>false;assert.equal(w.applyBenchSetup(next),false);assert.deepEqual(w.draft,before);assert.equal(w.undo.length,0);
});
