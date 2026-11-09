import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {KEY,validSave} from '../src/core.js';
import {THEME_STORAGE_KEY} from '../src/theme.js';

test('theme drafts, measured practice advice and project motion preferences survive interface actions',async t=>{
 const universe=JSON.parse(readFileSync(new URL('../src/universe.json',import.meta.url)));
 const storage=new Map(),handlers={},notices=[];
 let markup='',renderWrites=0,systemReducedMotion=false,quoteFocuses=0;
 const projectScrolls=[];
 const app={get innerHTML(){return markup;},set innerHTML(value){markup=value;renderWrites++;},addEventListener:(name,handler)=>handlers[name]=handler};
 const themeButton={outerHTML:''},planGlance={innerHTML:''};
 const projectBrief={getBoundingClientRect:()=>({top:1000}),scrollIntoView:options=>projectScrolls.push(options),querySelector:selector=>selector==='h2'?{focus:()=>quoteFocuses++}:null};
 const inputs={'#team-name':{value:'Draft Meridian'},'#team-color':{value:'#526c85'},'#difficulty':{value:'expert'}};
 globalThis.fetch=async()=>({json:async()=>universe});
 globalThis.document={
  documentElement:{dataset:{},style:{}},
  querySelector:selector=>selector==='#app'?app:selector==='.theme-toggle'?themeButton:selector==='.plan-glance'?planGlance:selector==='.project-brief'?projectBrief:inputs[selector]??null,
  head:{append(){}},body:{append:element=>notices.push(element)},
  createElement:()=>({remove(){}}),addEventListener(){}
 };
 globalThis.localStorage={getItem:key=>storage.get(key)??null,setItem:(key,value)=>storage.set(key,value)};
 globalThis.matchMedia=query=>({matches:query==='(prefers-reduced-motion: reduce)'&&systemReducedMotion,addEventListener(){}});
 globalThis.innerHeight=600;
 globalThis.requestAnimationFrame=()=>{};
 await import('../src/app.js');
 const click=action=>{
  assert.ok(app.innerHTML.includes('data-action="'+action+'"'),action+' must be reachable');
  handlers.click({target:{closest:()=>({dataset:{action}})}});
 };
 const career=()=>JSON.parse(storage.get(KEY));

 const firstWelcome=app.innerHTML,firstWelcomeWrites=renderWrites;
 click('theme-cycle');
 assert.equal(renderWrites,firstWelcomeWrites,'changing theme must leave the live form nodes intact');
 assert.equal(app.innerHTML,firstWelcome,'changing theme must not reconstruct the creation form');
 assert.equal(inputs['#team-name'].value,'Draft Meridian');
 assert.equal(inputs['#difficulty'].value,'expert');
 assert.ok(storage.has(THEME_STORAGE_KEY),'theme choice is persisted before a career exists');
 assert.equal(storage.has(KEY),false,'appearance alone must not create a career');

 click('create');
 assert.equal(career().team.name,'Draft Meridian');
 assert.equal(career().team.credits,4000,'creation retains the selected difficulty');
 click('go:garage');click('go:tuning');click('preset:acceleration');
 click('go:weekend');click('practice');
 const measured=career(),recommendation=measured.practice.recommendedSetup;
 assert.ok(recommendation,'the real acceleration fixture produces a faster measured setup');
 assert.ok(measured.practice.recommendedTime<measured.practice.time);
 assert.match(app.innerHTML,/data-action="apply-practice"/,'measured recommendation exposes its apply action');
 click('session:qualifying');click('qualify');
 assert.ok(career().grid?.length,'the old qualifying flow still earns a real grid');
 click('session:strategy');
 const strategyMarkup=app.innerHTML,strategyWrites=renderWrites,earnedGrid=career().grid;
 for(const [id,value] of [['plan-compound','hard'],['plan-fuel','75'],['plan-pit','2'],['plan-pit-compound','wet']]){
  await handlers.change({target:{id,value,dataset:{}}});
  assert.equal(renderWrites,strategyWrites,'editing '+id+' must preserve open plan details and focus');
  assert.equal(app.innerHTML,strategyMarkup);
 }
 assert.deepEqual(career().strategy,{...measured.strategy,compound:'hard',fuel:75,pitLap:2,pitCompound:'wet'});
 assert.deepEqual(career().grid,earnedGrid,'strategy controls must preserve the earned grid');
 click('session:practice');click('apply-practice');
 const applied=career();
 assert.deepEqual(applied.garage[0].setup,recommendation,'apply uses the measured setup, not a generic preset');
 assert.equal(applied.practice,null,'a fresh run is required after changing preparation');
 assert.equal(applied.grid,null,'the previous grid cannot survive a different setup');
 assert.equal(applied.team.credits,measured.team.credits,'applying measured advice spends no credits');
 assert.equal(validSave(applied,universe),true);

 for(const [label,osReduced,manualReduced,behavior] of [
  ['normal motion scrolls smoothly to a project quote below the viewport',false,false,'smooth'],
  ['system reduced motion scrolls instantly to a project quote below the viewport',true,false,'instant'],
  ['manual reduced motion scrolls instantly to a project quote below the viewport',false,true,'instant']
 ])await t.test(label,async()=>{
  systemReducedMotion=osReduced;
  click('go:settings');
  await handlers.change({target:{id:'reduced-motion',value:manualReduced?'reduce':'system',dataset:{}}});
  assert.equal(career().settings.reducedMotion,manualReduced,'the saved comfort setting matches the selected scenario');
  click('go:development');
  const projectAction=app.innerHTML.match(/data-action="(project-select:[^"]+)"/)?.[1];
  assert.ok(projectAction,'a real available development option must be rendered');
  const priorScrolls=projectScrolls.length,priorFocuses=quoteFocuses,before=career();
  click(projectAction);
  assert.equal(projectScrolls.length,priorScrolls+1,'selecting the rendered option reveals its quote');
  assert.deepEqual(projectScrolls.at(-1),{behavior,block:'start'});
  assert.equal(quoteFocuses,priorFocuses+1,'focus moves to the quote heading after scrolling');
  assert.deepEqual(career(),before,'revealing a quote must not change or purchase career state');
 });

 click('go:settings');click('new-career');click('modal:confirm');
 assert.match(app.innerHTML,/id="team-form"/);
 assert.match(app.innerHTML,/data-action="resume"/,'the previous career remains available');
 inputs['#team-name'].value='Second Team';inputs['#difficulty'].value='rookie';
 const secondWelcome=app.innerHTML,secondWelcomeWrites=renderWrites,previousCareer=storage.get(KEY);
 click('theme-cycle');
 assert.equal(renderWrites,secondWelcomeWrites,'a theme change must leave the live new-career form nodes intact');
 assert.equal(app.innerHTML,secondWelcome,'theme changes must keep the new-career screen open');
 assert.equal(inputs['#team-name'].value,'Second Team');
 assert.equal(inputs['#difficulty'].value,'rookie');
 assert.equal(storage.get(KEY),previousCareer,'theme changes must preserve the previous career');
 click('create');
 assert.equal(career().team.name,'Second Team');
 assert.equal(career().team.credits,6500);
 assert.equal(notices.some(element=>element.className?.includes('error')),false,'all UI actions complete without an error toast');
});
