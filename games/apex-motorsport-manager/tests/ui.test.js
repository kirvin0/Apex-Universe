
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {KEY} from '../src/core.js';
import {cloudSnapshot} from '../src/platform.js';

test('interface actions complete the first event and keep exhibition progress separate',async ()=>{
 const catalog=JSON.parse(readFileSync(new URL('../src/universe.json',import.meta.url)));
 const storage=new Map(),handlers={};
 const app={innerHTML:'',addEventListener:(name,fn)=>{handlers[name]=fn;}};
 const inputs={'#team-name':{value:'Nordwerk'},'#team-color':{value:'#ccdd88'},
  '#wage-d1':{value:'190'},'#term-d1':{value:'6'},
  '#event-track':{value:catalog.tracks[0].id},'#event-car':{value:'pinnacle'}};
 globalThis.fetch=async()=>({json:async()=>catalog});
 globalThis.document={querySelector:selector=>selector==='#app'?app:inputs[selector]??null,
  head:{append:()=>{}},body:{append:()=>{}},createElement:()=>({remove:()=>{}}),addEventListener:()=>{}};
 globalThis.requestAnimationFrame=()=>{};
 globalThis.localStorage={getItem:key=>storage.get(key),setItem:(key,value)=>storage.set(key,value)};
 await import('../src/app.js');
 const click=action=>{
   assert.ok(app.innerHTML.includes('data-action="'+action+'"'),action);
   handlers.click({target:{closest:()=>({dataset:{action}})}});
 };
 click('create');assert.match(app.innerHTML,/Nordwerk/);
 click('go:garage');assert.match(app.innerHTML,/Aurora S1/);
 click('go:staff');click('hire:d1');click('driver:d1');
 click('go:garage');click('go:tuning');click('preset:acceleration');click('save-setup');
 click('go:weekend');click('practice');click('session:qualifying');click('qualify');click('session:strategy');click('start');click('pit:hard');
 click('fast');
 let state=JSON.parse(storage.get(KEY));
 assert.equal(state.results.length,1);
 assert.equal(state.results[0].pitCount,1);
 assert.ok(state.results[0].prize>0);
 assert.match(app.innerHTML,/Результат/);
 click('go:events');click('event:test');
 assert.match(app.innerHTML,/Свободные тесты/);click('practice');assert.match(app.innerHTML,/измеренное время круга/);
 assert.equal(JSON.parse(storage.get(KEY)).garage[0].specId,'aurora');
 click('career');
 assert.equal(JSON.parse(storage.get(KEY)).results.length,1);
});

test('cloud payload retains active season and bounds archived telemetry',()=>{
 const results=Array.from({length:200},(_,index)=>({season:index<3?50:49,laps:[{lap:1,time:70}]}));
 const snapshot=cloudSnapshot({team:{season:50},results});
 assert.equal(snapshot.results.length,30);
 assert.ok(snapshot.results[0].laps);
 assert.equal(snapshot.results[6].laps,undefined);
 assert.ok(results[6].laps);
});
