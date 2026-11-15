import test from 'node:test';
import assert from 'node:assert/strict';
const {EngineeringLab}=await import('../src/engineering-lab.js');
test('resuming a rig cannot compare against a factory snapshot from an earlier time',()=>{
  let scheduled=0,cancelled=0;globalThis.requestAnimationFrame=()=>++scheduled;globalThis.cancelAnimationFrame=id=>{cancelled=id;};
  const lab=Object.create(EngineeringLab.prototype);lab.bench={frame:()=>({finished:false})};lab.draw=()=>{};lab.stockFrame={elapsed:10};
  lab.start();assert.equal(lab.stockFrame,null);assert.equal(lab.running,true);
  lab.pause();assert.equal(lab.running,false);assert.equal(cancelled,1);assert.equal(lab.raf,null);
});
