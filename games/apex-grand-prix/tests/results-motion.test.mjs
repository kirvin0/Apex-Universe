import test from 'node:test';
import assert from 'node:assert/strict';
const noop = () => {};
const ctx = new Proxy({createLinearGradient:()=>({addColorStop:noop}),createRadialGradient:()=>({addColorStop:noop})},{get:(t,k)=>t[k]||noop});
const elements = new Map();
function element() { return { textContent:'',innerHTML:'',dataset:{},style:{},classList:{toggle:noop},querySelectorAll:()=>[] }; }
globalThis.document = { createElement:()=>({getContext:()=>ctx}), getElementById:(id)=>elements.get(id), querySelector:()=>null, querySelectorAll:()=>[] };
globalThis.window = {innerWidth:1280,innerHeight:720,devicePixelRatio:1};
globalThis.localStorage = {setItem:noop,getItem:()=>null};
Object.defineProperty(globalThis,'navigator',{value:{maxTouchPoints:0},configurable:true});
const {Menu} = await import('../src/menu.js');
const {createCareer} = await import('../src/career.js');
const {FrameTween} = await import('../src/ui-motion.js');
test('duplicate finish refresh preserves the active recap and pays the race only once', () => {
  for (const id of ['results-body','results-title','screen-results','result-position','result-context','results-summary','results-career']) elements.set(id,element());
  const box=elements.get('results-career'); let builds=0,html='';
  Object.defineProperty(box,'innerHTML',{get:()=>html,set:(v)=>{html=v;builds++;}});
  const requests=new Map();let sequence=0;
  const tween=new FrameTween({requestFrame:(fn)=>{requests.set(++sequence,fn);return sequence;},cancelFrame:(id)=>requests.delete(id)});
  const menu={career:createCareer(),current:'race',sessionKind:'',rewardedCareerSessionId:-1,recapAnimatedSessionId:-1,
    motion:{tween,finish:()=>tween.finish(),reduced:false,reveal:noop},syncSummaries:noop,
    playResultProgress:Menu.prototype.playResultProgress,
    race:{raceSessionId:42,settings:{mode:'circuit',difficulty:'normal'},track:{id:'apex-park',name:'APEX Park'},laps:2,
      player:{local:true,finished:true,position:1,spec:{id:'aurora',name:'Aurora S1'},finishTime:130000,bestLap:64000},
      cars:[{},{},{},{}],sessionStats:{},standingRows:()=>[]}};
  Menu.prototype.fillResults.call(menu);
  const credits=menu.career.credits,xp=menu.career.xp;
  menu.current='results';menu.playResultProgress();
  assert.ok(requests.size>0);
  Menu.prototype.fillResults.call(menu);
  menu.playResultProgress(); // show('results') follows the late onState('finished') callback.
  assert.equal(menu.career.races,1);assert.equal(menu.career.credits,credits);assert.equal(menu.career.xp,xp);
  assert.equal(builds,1,'a late shared race finish must not rebuild the active recap');
  assert.ok(requests.size>0,'the existing counter sequence must continue');
  menu.motion.finish();assert.equal(requests.size,0);
});
