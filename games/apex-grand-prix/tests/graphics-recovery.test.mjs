import test from 'node:test';import assert from 'node:assert/strict';
import {watchGraphicsContext} from '../src/graphics-recovery.js';
import {readFile} from 'node:fs/promises';
import {runInNewContext} from 'node:vm';
const flush=()=>new Promise(resolve=>setImmediate(resolve));
test('a lost context pauses immediately and only becomes ready after resource restoration',async()=>{
 const canvas=new EventTarget(),calls=[];let finish;
 const watcher=watchGraphicsContext(canvas,{lost:()=>calls.push('pause'),restore:()=>new Promise(resolve=>{finish=resolve;}),ready:()=>calls.push('ready')});
 const event=new Event('webglcontextlost',{cancelable:true});canvas.dispatchEvent(event);assert.equal(event.defaultPrevented,true);assert.deepEqual(calls,['pause']);assert.equal(watcher.state.lost,true);
 canvas.dispatchEvent(new Event('webglcontextrestored'));await flush();assert.equal(watcher.state.restoring,true);assert.deepEqual(calls,['pause']);
 finish();await flush();assert.equal(watcher.state.restoring,false);assert.deepEqual(calls,['pause','ready']);watcher.dispose();
});
test('a second loss invalidates an in-flight restoration, and disposal removes listeners',async()=>{
 const canvas=new EventTarget();let finish,ready=0,lost=0;
 const watcher=watchGraphicsContext(canvas,{lost:()=>lost++,restore:()=>new Promise(resolve=>{finish=resolve;}),ready:()=>ready++});
 canvas.dispatchEvent(new Event('webglcontextlost',{cancelable:true}));canvas.dispatchEvent(new Event('webglcontextrestored'));await flush();canvas.dispatchEvent(new Event('webglcontextlost',{cancelable:true}));finish();await flush();
 assert.equal(ready,0);assert.equal(watcher.state.lost,true);assert.equal(lost,2);watcher.dispose();canvas.dispatchEvent(new Event('webglcontextlost'));assert.equal(lost,2);
});
test('failed recovery reports the error instead of silently resuming a frozen game',async()=>{
 const canvas=new EventTarget();let failed,ready=false;
 const watcher=watchGraphicsContext(canvas,{restore:async()=>{throw Error('restore failed');},failure:error=>{failed=error.message;},ready:()=>{ready=true;}});
 canvas.dispatchEvent(new Event('webglcontextlost',{cancelable:true}));canvas.dispatchEvent(new Event('webglcontextrestored'));await flush();assert.equal(failed,'restore failed');assert.equal(ready,false);watcher.dispose();
});

test('a lost context cancels blocked GPU work before a new restoration starts',async()=>{
 const {waitForGraphicsTask}=await import('../src/graphics-recovery.js');
 const canvas=new EventTarget(),calls=[];
 const watcher=watchGraphicsContext(canvas,{restore:async({signal})=>{
  calls.push('start');await waitForGraphicsTask(new Promise(()=>{}),signal);calls.push('stale mutation');
 },failure:()=>assert.fail('Cancellation is not a recovery failure')});
 const initial=watcher.signal;
 canvas.dispatchEvent(new Event('webglcontextlost',{cancelable:true}));assert.equal(initial.aborted,true);
 canvas.dispatchEvent(new Event('webglcontextrestored'));await flush();
 canvas.dispatchEvent(new Event('webglcontextlost',{cancelable:true}));await flush();
 assert.deepEqual(calls,['start']);assert.equal(watcher.state.lost,true);watcher.dispose();
});

test('bundled shader polling rejects a replaced context without reading stale programs',async()=>{
 const source=await readFile(new URL('../vendor/three.module.js',import.meta.url),'utf8');
 const body=source.slice(source.indexOf('this.compileAsync = function'),source.indexOf('// Clear',source.indexOf('this.compileAsync = function')));
 const compileFunction=body.slice(0,body.indexOf('\n\t\t};')+6);
 const material={},original={get:()=>({currentProgram:{isReady:()=>false}})};
 let properties=original;const tasks=[];
 const renderer={compile:()=>new Set([material]),_isContextLost:false,extensions:{get:()=>({})},setTimeout:fn=>tasks.push(fn)};
 Object.defineProperty(renderer,'properties',{get:()=>properties});runInNewContext(compileFunction,renderer);
 const promise=renderer.compileAsync({},{});properties={get:()=>({})};
 assert.doesNotThrow(()=>tasks.shift()());await assert.rejects(promise,/context/i);
});
test('race context loss preserves the session, blocks blind resume and keeps multiplayer running',async()=>{
 const noop=()=>{},gradient={addColorStop:noop},ctx=new Proxy({createImageData:(w,h)=>({data:new Uint8ClampedArray(w*h*4)}),createLinearGradient:()=>gradient,createRadialGradient:()=>gradient,measureText:()=>({width:20})},{get:(t,k)=>t[k]||noop});
 globalThis.document={createElement:()=>({getContext:()=>ctx})};globalThis.window={innerWidth:1280,innerHeight:720,devicePixelRatio:1};Object.defineProperty(globalThis,'navigator',{value:{maxTouchPoints:0},configurable:true});
 const {Race}=await import('../src/game.js');
 const make=()=>{const r=Object.create(Race.prototype);Object.assign(r,{state:'racing',canvas:{dataset:{}},input:{enabled:true,setEnabled(value){this.enabled=value;}},hooks:{onState:noop},raceClock:42,sessionStats:{distanceMeters:123}});return r;};
 const race=make();race.onGraphicsContextLost({losses:1});assert.equal(race.state,'paused');assert.equal(race.input.enabled,false);race.resume();assert.equal(race.state,'paused');assert.equal(race.raceClock,42);assert.equal(race.sessionStats.distanceMeters,123);
 race.finishGraphicsRecovery();assert.equal(race.state,'paused');race.resume();assert.equal(race.state,'racing');assert.equal(race.input.enabled,true);
 const online=make();let localMenu=0;online.net={role:'host',cmd:()=>assert.fail('Recovery must not pause the entire multiplayer field')};online.hooks.onLocalMenu=()=>localMenu++;online.onGraphicsContextLost({losses:1});assert.equal(online.state,'racing');assert.equal(localMenu,1);online.finishGraphicsRecovery();assert.equal(online.input.enabled,true);

 const countdown=make(),stop=Error('after countdown transition');Object.assign(countdown,{ready:true,state:'countdown',settings:{mode:'circuit'},net:{role:'host'},clock:0,visualElapsed:0,lightTimer:1,lights:5,goDelay:.5,audio:{countdownStep(){throw stop;}}});countdown.input.consume=()=>false;
 countdown.onGraphicsContextLost({losses:1});assert.throws(()=>countdown.update(1/60),error=>error===stop);assert.equal(countdown.state,'racing');assert.equal(countdown.input.enabled,false);

 const blocked=make();blocked.graphicsContextLost=true;blocked.ready=true;blocked.contextWatcher={signal:new AbortController().signal};blocked.raceHdrLoadPromise=undefined;
 const controller=new AbortController();blocked.contextWatcher.signal=controller.signal;
 blocked.renderer={getRenderTarget:()=>null,toneMapping:1,setRenderTarget:noop,compileAsync:()=>new Promise(()=>{}),render:()=>assert.fail('Lost graphics must not be rendered')};
 blocked.scene={traverse:noop};blocked.idleCamera=noop;
 const warmup=blocked.warmupRenderer();await flush();controller.abort();
 assert.equal(await Promise.race([warmup,new Promise((_,reject)=>setTimeout(()=>reject(Error('Warmup remained blocked')),100))]),false);
 assert.equal(blocked.warmingGraphics,false);
});
