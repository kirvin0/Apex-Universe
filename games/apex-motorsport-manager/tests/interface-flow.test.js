import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

test('management navigation exposes complete career screens and settings retain identity',async()=>{
 const catalog=JSON.parse(readFileSync(new URL('../src/universe.json',import.meta.url)));
 const handlers={},storage=new Map();
 const app={innerHTML:'',addEventListener:(name,fn)=>handlers[name]=fn};
 const inputs={'#team-name':{value:'Team Meridian'},'#team-color':{value:'#526c85'},'#difficulty':{value:'standard'}};
 globalThis.fetch=async()=>({json:async()=>catalog});
 globalThis.document={querySelector:s=>s==='#app'?app:inputs[s]??null,head:{append(){}},body:{append(){}},createElement:()=>({remove(){}}),addEventListener(){}};
 globalThis.localStorage={getItem:k=>storage.get(k),setItem:(k,v)=>storage.set(k,v)};
 globalThis.requestAnimationFrame=()=>{};
 await import('../src/app.js');
 const click=action=>{assert.ok(app.innerHTML.includes('data-action="'+action+'"'),action);handlers.click({target:{closest:()=>({dataset:{action}})}});};
 click('create');
 for(const [route,title] of [['drivers','Пилоты'],['sponsors','Спонсоры'],['facilities','Техническая база'],['calendar','Календарь'],['history','История команды'],['analytics','Аналитика'],['settings','Настройки']]){
  click('go:'+route);assert.match(app.innerHTML,new RegExp(title));assert.match(app.innerHTML,/Team Meridian/);
 }
 click('go:weekend');
 handlers.input({target:{type:'number',id:'plan-fuel',value:'75',dataset:{}}});
 assert.equal(JSON.parse(storage.get('apex-manager-career-v1')).strategy.fuel,75,'fuel plan commits before blur');
 assert.match(app.innerHTML,/План гонки/);assert.match(app.innerHTML,/Квалификация/);
 click('go:garage');click('garage-tab:compare');assert.match(app.innerHTML,/Сравнить с/);assert.match(app.innerHTML,/Veloce|Nord/);
 click('garage-tab:fleet');click('go:tuning');
 handlers.input({target:{type:'number',value:'6.1',id:'',dataset:{tune:'finalDrive',control:'number'},matches:()=>false,closest:()=>null}});
 assert.equal(JSON.parse(storage.get('apex-manager-career-v1')).garage[0].setup.values.finalDrive,6.1,'numeric tuning commits before blur');
});
