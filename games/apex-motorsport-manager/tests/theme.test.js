import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';
import {THEME_STORAGE_KEY,resolveTheme,createThemeController} from '../src/theme.js';

function environment({saved=null,dark=false,storageFailure=false}={}){
 const values=new Map(saved===null?[]:[[THEME_STORAGE_KEY,saved]]),listeners=new Map(),mediaListeners=new Set();
 const root={dataset:{},style:{}},meta={content:'',setAttribute(name,value){this[name]=value;}};
 const media={matches:dark,addEventListener(type,fn){mediaListeners.add(fn);},removeEventListener(type,fn){mediaListeners.delete(fn);}};
 const env={document:{documentElement:root,querySelector:()=>meta},localStorage:{getItem:key=>values.get(key)??null,setItem:(key,value)=>{if(storageFailure)throw Error('Storage denied');values.set(key,value);}},matchMedia:()=>media,addEventListener:(name,fn)=>listeners.set(name,fn),removeEventListener:name=>listeners.delete(name)};
 return {env,values,root,meta,changeOS(value){media.matches=value;for(const listener of mediaListeners)listener({matches:value});},storageEvent(value){listeners.get('storage')?.({key:THEME_STORAGE_KEY,newValue:value});},listenerCount:()=>mediaListeners.size};
}

test('theme resolution respects manual choice and system dark and light modes',()=>{
 for(const [choice,dark,expected] of [['system',true,'dark'],['system',false,'light'],['dark',false,'dark'],['dark',true,'dark'],['light',true,'light'],['light',false,'light'],['invalid',true,'dark'],[null,false,'light']])assert.equal(resolveTheme(choice,dark),expected);
});

test('theme persists separately from career and reload restores explicit preference',()=>{
 const host=environment({dark:true});host.values.set('apex-career',JSON.stringify({team:'Existing career'}));
 const theme=createThemeController(host.env);theme.applyTheme();
 assert.equal(host.root.dataset.theme,'dark');
 assert.equal(theme.setThemePreference('light'),'light');
 assert.equal(host.values.get(THEME_STORAGE_KEY),'light');
 assert.equal(host.values.get('apex-career'),'{"team":"Existing career"}');
 assert.equal(host.root.dataset.themePreference,'light');
 assert.equal(host.root.style.colorScheme,'light');
 const reloaded=createThemeController(host.env);
 assert.equal(reloaded.getThemePreference(),'light');assert.equal(reloaded.applyTheme(),'light');
 theme.dispose();reloaded.dispose();
});

test('OS changes update system mode and leave manually selected light and dark intact',()=>{
 const host=environment(),theme=createThemeController(host.env);theme.applyTheme();
 host.changeOS(true);assert.equal(host.root.dataset.theme,'dark');
 theme.setThemePreference('light');host.changeOS(false);host.changeOS(true);assert.equal(host.root.dataset.theme,'light');
 theme.setThemePreference('dark');host.changeOS(false);assert.equal(host.root.dataset.theme,'dark');
 theme.setThemePreference('system');assert.equal(host.root.dataset.theme,'light');
 host.changeOS(true);assert.equal(host.root.dataset.theme,'dark');
 theme.dispose();assert.equal(host.listenerCount(),0);
});

test('blocked persistence retains an in-memory theme and still follows subsequent system choice',()=>{
 const host=environment({storageFailure:true}),theme=createThemeController(host.env);
 assert.doesNotThrow(()=>theme.setThemePreference('dark'));
 assert.equal(theme.getThemePreference(),'dark');assert.equal(theme.applyTheme(),'dark');
 theme.setThemePreference('system');host.changeOS(true);assert.equal(host.root.dataset.theme,'dark');theme.dispose();
});

test('unavailable storage, document and OS APIs do not prevent theme operation',()=>{
 const env={};Object.defineProperty(env,'localStorage',{get(){throw Error('Privacy mode');}});
 const theme=createThemeController(env);
 assert.equal(theme.getThemePreference(),'system');assert.equal(theme.applyTheme(),'light');
 assert.doesNotThrow(()=>theme.setThemePreference('dark'));assert.equal(theme.applyTheme(),'dark');theme.dispose();
});

test('invalid saved values recover to system and invalid setters cannot overwrite a valid choice',()=>{
 const host=environment({saved:'unexpected',dark:true}),theme=createThemeController(host.env);
 assert.equal(theme.getThemePreference(),'system');assert.equal(theme.applyTheme(),'dark');
 theme.setThemePreference('light');assert.throws(()=>theme.setThemePreference('invalid'),TypeError);
 assert.equal(theme.getThemePreference(),'light');assert.equal(host.values.get(THEME_STORAGE_KEY),'light');theme.dispose();
});

test('cross-tab changes and removal refresh the theme without touching career state',()=>{
 const host=environment({dark:false}),theme=createThemeController(host.env);
 host.storageEvent('dark');assert.equal(theme.getThemePreference(),'dark');assert.equal(host.root.dataset.theme,'dark');
 host.storageEvent(null);assert.equal(theme.getThemePreference(),'system');assert.equal(host.root.dataset.theme,'light');theme.dispose();
});

test('button labels describe the selected preference clearly',()=>{
 const host=environment(),theme=createThemeController(host.env);
 assert.equal(theme.themeButtonLabel(),'Тема: системная');theme.setThemePreference('light');assert.equal(theme.themeButtonLabel(),'Тема: светлая');theme.setThemePreference('dark');assert.equal(theme.themeButtonLabel(),'Тема: тёмная');theme.dispose();
});

test('before-paint bootstrap resolves the same theme as the module, including blocked storage',()=>{
 const html=readFileSync(new URL('../index.html',import.meta.url),'utf8');
 const bootstrap=html.match(/<script id="theme-bootstrap">([\s\S]*?)<\/script>/)?.[1];assert.ok(bootstrap);
 assert.ok(html.indexOf('id="theme-bootstrap"')<html.indexOf('race-weekend.css'));
 assert.ok(html.indexOf('theme.css')>html.indexOf('race-weekend.css'));
 for(const saved of [null,'system','light','dark','unexpected'])for(const dark of [true,false])for(const blocked of [true,false]){
  const host=environment({saved,dark});if(blocked)Object.defineProperty(host.env,'localStorage',{get(){throw Error('Privacy mode');}});
  vm.runInNewContext(bootstrap,host.env);
  assert.equal(host.root.dataset.theme,resolveTheme(blocked?'system':saved,dark));
  assert.equal(host.root.style.colorScheme,host.root.dataset.theme);
 }
});

test('light and dark theme text meets normal-size WCAG AA contrast on its paired surfaces',()=>{
 const css=readFileSync(new URL('../theme.css',import.meta.url),'utf8');
 const palettes=[...css.matchAll(/:root(?:\[data-theme="dark"\])?\{([^}]+)\}/g)].map(match=>Object.fromEntries([...match[1].matchAll(/--([a-z-]+):(#[a-f\d]{6})(?:;|\s)/g)].map(([,name,value])=>[name,value])));
 const luminance=hex=>[1,3,5].map(index=>parseInt(hex.slice(index,index+2),16)/255).reduce((sum,value,index)=>sum+[.2126,.7152,.0722][index]*(value<=.04045?value/12.92:((value+.055)/1.055)**2.4),0);
 assert.equal(palettes.length,2);
 for(const palette of palettes)for(const [fg,bg] of [['ink','paper'],['secondary','sheet'],['secondary','surface-raised'],['on-action','action'],['positive','accent-soft'],['negative','negative-soft'],['warning','warning-soft'],['blue','blue-soft'],['hero-secondary','hero']]){
  const [low,high]=[luminance(palette[fg]),luminance(palette[bg])].sort((a,b)=>a-b),ratio=(high+.05)/(low+.05);
  assert.ok(ratio>=4.5,`${fg} on ${bg}: ${ratio.toFixed(2)}:1`);
 }
});
