import test from 'node:test';
import assert from 'node:assert/strict';
import {loadPracticeHistory,savePracticeHistory} from '../src/practice-history.js';

const record=(car='aurora')=>({car,track:'apex-park',setup:{carId:car,values:{ecu:100}},conditions:{ambient:25},initialThermal:{coolant:25},focus:'engine',samples:[{t:.016,speed:0,coolant:25,thermalThrottle:0},{t:.116,speed:12.345678,coolant:25.123456,thermalThrottle:1}],bestLap:0,time:.116});
const memory=()=>({value:null,getItem(){return this.value;},setItem(key,value){this.value=value;}});
test('practice history preserves multiple cars, input samples and setup snapshots across reload',()=>{
  const storage=memory(),runs=[record(),record('volt')];
  const saved=savePracticeHistory(runs,storage);assert.equal(saved.ok,true);
  const restored=loadPracticeHistory(storage);assert.equal(restored.length,2);
  assert.equal(restored[1].car,'volt');assert.equal(restored[0].samples[1].thermalThrottle,1);
  assert.ok(Math.abs(restored[0].samples[1].coolant-25.123456)<.0001);
  assert.equal(restored[0].samples[0].t,.016);
  restored[0].setup.values.ecu=70;assert.equal(runs[0].setup.values.ecu,100);
});
test('malformed or future history and failed storage never crash or affect a career',()=>{
  const storage=memory();for(const value of ['{',JSON.stringify({version:99,records:[]}),JSON.stringify({version:1,records:[{}]})]){storage.value=value;assert.deepEqual(loadPracticeHistory(storage),[]);}
  const full={getItem(){throw Error('blocked');},setItem(){throw Error('quota');}};
  assert.deepEqual(loadPracticeHistory(full),[]);assert.equal(savePracticeHistory([record()],full).ok,false);
});
test('history bounds old records without chopping the start of a retained trace',()=>{
  const storage=memory(),runs=Array.from({length:14},(_,i)=>({...record(),id:String(i)}));
  const result=savePracticeHistory(runs,storage);assert.equal(result.ok,true);
  const saved=loadPracticeHistory(storage);assert.equal(saved.length,8);assert.equal(saved[0].id,'6');assert.equal(saved.at(-1).id,'13');
  assert.equal(saved[0].samples[0].t,.016);
});
test('a browser that blocks the localStorage getter leaves practice usable',()=>{
  const descriptor=Object.getOwnPropertyDescriptor(globalThis,'localStorage');
  Object.defineProperty(globalThis,'localStorage',{configurable:true,get(){throw Error('SecurityError');}});
  try{assert.deepEqual(loadPracticeHistory(),[]);assert.equal(savePracticeHistory([record()]).ok,false);}
  finally{if(descriptor)Object.defineProperty(globalThis,'localStorage',descriptor);else delete globalThis.localStorage;}
});
test('malformed archive ids, dates and focus cannot poison opening a saved report',()=>{
  const storage=memory();savePracticeHistory([record()],storage);
  const good=JSON.parse(storage.value);
  for(const key of ['id','savedAt','focus']){
    const poisoned=structuredClone(good);poisoned.records[0][key]={toString:null,valueOf:null};
    storage.value=JSON.stringify(poisoned);assert.deepEqual(loadPracticeHistory(storage),[],key);
  }
});
