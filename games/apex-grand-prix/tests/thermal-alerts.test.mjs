import assert from 'node:assert/strict';
import {test} from 'node:test';
import {Hud} from '../src/hud.js';

const {ThermalAlerts}=await import('../src/thermal-alerts.js').catch(error=>{
  if(error.code==='ERR_MODULE_NOT_FOUND')return {};
  throw error;
});
const car=()=>({thermal:{powerFactor:1,brakeFactor:1,damperFactor:1},lapTimes:[],speedKmh:100,position:1,gear:3});

test('material thermal loss warns once and ignores threshold chatter and unchanged hot frames',()=>{
  assert.equal(typeof ThermalAlerts,'function');
  const monitor=new ThermalAlerts(),player=car();
  assert.equal(monitor.update(player,0,'racing'),null);
  player.thermal.powerFactor=.97;
  const notice=monitor.update(player,1,'racing');
  assert.equal(notice.kind,'warn');assert.match(notice.text,/мощност/);
  for(let tick=0;tick<600;tick++){
    player.thermal.powerFactor=tick%2?.981:.97;
    assert.equal(monitor.update(player,1+tick/60,'racing'),null);
  }
  assert.equal(monitor.update(player,120,'racing'),null);
});

test('a newly overheating subsystem is queued behind the notice cooldown and uses current hazards',()=>{
  assert.equal(typeof ThermalAlerts,'function');
  const monitor=new ThermalAlerts(),player=car();player.thermal.powerFactor=.9;
  assert(monitor.update(player,0,'racing'));
  player.thermal.brakeFactor=.95;player.thermal.damperFactor=.9;
  assert.equal(monitor.update(player,2,'racing'),null);
  const notice=monitor.update(player,8,'racing');
  assert.equal(notice.kind,'warn');assert.match(notice.text,/тормоз/);assert.match(notice.text,/подвеск/);
  assert.equal(monitor.update(player,18,'racing'),null);
});

test('stable recovery rearms a warning while a brief temperature dip cannot cause spam',()=>{
  assert.equal(typeof ThermalAlerts,'function');
  const monitor=new ThermalAlerts(),player=car();player.thermal.brakeFactor=.9;
  assert(monitor.update(player,0,'racing'));
  player.thermal.brakeFactor=1;assert.equal(monitor.update(player,9,'racing'),null);
  player.thermal.brakeFactor=.9;assert.equal(monitor.update(player,10,'racing'),null);
  player.thermal.brakeFactor=1;
  monitor.update(player,11,'racing');monitor.update(player,14.1,'racing');
  player.thermal.brakeFactor=.9;
  assert(monitor.update(player,15,'racing'),'a distinct overheat after stable recovery warns again');
});

test('new sessions and player changes clear the latch, paused HUD and online stock stay quiet',()=>{
  assert.equal(typeof ThermalAlerts,'function');
  const monitor=new ThermalAlerts(),player=car();player.thermal.powerFactor=.8;
  assert.equal(monitor.update(player,0,'countdown'),null);
  assert(monitor.update(player,1,'racing'));
  assert.equal(monitor.update(player,1,'paused'),null);
  assert.equal(monitor.update(player,2,'racing'),null);
  assert(monitor.update(player,.5,'racing'),'clock rewind starts a fresh session');
  assert.equal(monitor.update(player,0,'countdown'),null);
  assert(monitor.update(player,.1,'racing'));
  const replacement=car();replacement.thermal.powerFactor=.8;
  assert(monitor.update(replacement,.2,'racing'));
  replacement.networkStock=true;
  for(let tick=0;tick<20;tick++)assert.equal(monitor.update(replacement,tick,'racing'),null);
});

test('Hud.update routes the player warning through the existing warn toast without new panels',()=>{
  const hud=Object.create(Hud.prototype),player=car(),notices=[];
  Object.assign(hud,{el:{},thermalAlerts:new ThermalAlerts(),drawMap(){},drawRpm(){},toast(...args){notices.push(args);}});
  player.thermal.powerFactor=.9;
  hud.update({car:player,raceClock:1000,raceState:'racing'});
  assert.equal(notices.length,1);
  assert.equal(notices[0][1],'warn','important-notices mode keeps thermal warnings visible');
  hud.update({car:player,raceClock:2000,raceState:'racing'});
  assert.equal(notices.length,1);
  hud.show(false);
  hud.update({car:player,raceClock:3000,raceState:'racing'});
  assert.equal(notices.length,2,'leaving the HUD clears its session latch');
});

test('the actual millisecond HUD clock preserves eight-second cooldown and three-second recovery',()=>{
  const hud=Object.create(Hud.prototype),player=car(),notices=[];
  Object.assign(hud,{el:{},thermalAlerts:new ThermalAlerts(),drawMap(){},drawRpm(){},toast(...args){notices.push(args);}});
  const update=milliseconds=>hud.update({car:player,raceClock:milliseconds,raceState:'racing'});
  player.thermal.powerFactor=.9;
  update(1000);assert.equal(notices.length,1);
  player.thermal.brakeFactor=.9;
  update(2000);assert.equal(notices.length,1,'a new hazard one second later waits for cooldown');
  update(8999);assert.equal(notices.length,1);
  update(9000);assert.equal(notices.length,2,'cooldown expires at eight seconds, not eight milliseconds');
  player.thermal.brakeFactor=1;
  update(10000);update(10010);
  player.thermal.brakeFactor=.9;
  update(10020);assert.equal(notices.length,2,'ten milliseconds of recovery cannot rearm a warning');
  player.thermal.brakeFactor=1;
  update(11000);update(13999);update(14000);
  player.thermal.brakeFactor=.9;
  update(17000);assert.equal(notices.length,3,'three seconds of stable recovery rearms after cooldown');
});
