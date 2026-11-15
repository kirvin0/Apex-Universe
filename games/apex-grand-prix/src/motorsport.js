import { forecast, validateSetup } from './tuning.js';
import { COMPONENT_CATEGORIES } from './engineering.js';
import { captureEngineeringSample } from './practice-engineering.js';
export const REGULATIONS = {
  free:{id:'free',name:'Свободный заезд',classes:['club','gt'],maxPower:1000,minMass:800,maxPW:1000,maxUpgrade:3,tyres:['road','sport','soft','hard'],minRide:65,wing:true,qualiSeconds:180,attempts:2,parc:false},
  club:{id:'club',name:'Club Sport · заводской класс',classes:['club'],maxPower:330,minMass:1100,maxPW:280,maxUpgrade:0,tyres:['road','sport'],minRide:90,wing:true,qualiSeconds:180,attempts:2,parc:false},
  sport:{id:'sport',name:'Sport Cup · подготовленные машины',classes:['club','gt'],maxPower:500,minMass:1000,maxPW:450,maxUpgrade:2,tyres:['road','sport','hard'],minRide:80,wing:true,qualiSeconds:240,attempts:3,parc:false},
  pro:{id:'pro',name:'APEX Pro · закрытый парк',classes:['club','gt'],maxPower:800,minMass:950,maxPW:750,maxUpgrade:3,tyres:['sport','soft','hard'],minRide:70,wing:true,qualiSeconds:300,attempts:3,parc:true},
};
export function eventRegulation(event) {

  if (event?.regulationId && REGULATIONS[event.regulationId]) return REGULATIONS[event.regulationId];
  if(!event||event.mode==='drag'||event.driftTargetSeconds)return REGULATIONS.free;
  return REGULATIONS[event.level>=3?'pro':event.level>=2?'sport':'club'];
}
export function inspect(spec,setup,purchased,rule=REGULATIONS.free) {
  const checked=validateSetup(spec,setup,purchased),f=forecast(spec,checked.setup),h=f.model;
  const powerControl=h.electric?'лимит мощности привода':'лимит мощности двигателя';
  const checks=[];const add=(name,ok,detail,section)=>checks.push({name,ok,detail,section});
  add('Совместимость настроек',!checked.errors.length,checked.errors.join('; ')||'Настройки и установленные детали подходят этой машине','saved');
  add('Класс',rule.classes.includes(h.classId),`${h.classId.toUpperCase()} · допуск: ${rule.classes.join(' / ').toUpperCase()}`,'overview');
  add('Мощность',f.powerKw<=rule.maxPower,`${f.powerKw.toFixed(1)} / ${rule.maxPower} кВт. При превышении убери силовой пакет или снизь ${powerControl}.`,'engine');
  add('Масса',f.mass>=rule.minMass,`${f.mass.toFixed(1)} кг · минимум ${rule.minMass} кг. При несоответствии выбери другой класс соревнования.`,'overview');
  add('Мощность / масса',f.powerWeight<=rule.maxPW,`${f.powerWeight.toFixed(1)} / ${rule.maxPW} кВт/т. Снизь ${powerControl} или установи менее мощный пакет.`,'engine');
  add('Установленные пакеты',Object.values(checked.setup.installed).every(x=>x<=rule.maxUpgrade),`Разрешён уровень пакетов 0–${rule.maxUpgrade}. Купленные детали можно снять бесплатно.`,'overview');
  const componentLimit=Math.min(2,rule.maxUpgrade);
  const blocked=COMPONENT_CATEGORIES.filter(category=>checked.setup.components[category.id]>componentLimit);
  add('Компоненты',blocked.length===0,`Разрешён уровень компонентов 0–${componentLimit}. ${blocked.length?blocked.map(category=>category.name).join(', ')+': установи разрешённый уровень.':'Установленные детали соответствуют регламенту.'}`,blocked[0]?.section||'overview');
  add('Шины',rule.tyres.includes(checked.setup.compound),`Допуск: ${rule.tyres.join(', ')}. Выбери разрешённый состав.`,'tyres');
  add('Клиренс',Math.min(checked.setup.values.rideF,checked.setup.values.rideR)>=rule.minRide,`Минимум ${rule.minRide} мм на обеих осях. Подними подвеску.`,'suspension');
  add('Аэродинамика',rule.wing||!checked.setup.installed.aero,'Штатные элементы разрешены; регулировки ограничены конструкцией машины.','aero');
  return {ok:checks.every(x=>x.ok),checks,forecast:f,rule};
}
export function qualifyingGrid(cars) {
  return cars.map((c,i)=>({nid:c.nid,name:c.name,car:c.spec?.name||c.car||'',best:c.validBest||0,index:i,local:c.local,attempts:c.lapsDone||0}))
    .sort((a,b)=>(a.best||Infinity)-(b.best||Infinity)||a.index-b.index)
    .map((r,i,a)=>({...r,position:i+1,gap:r.best&&a[0].best?r.best-a[0].best:null}));
}
export function setupFingerprint(car,track,setup) {return JSON.stringify([car,track,setup]);}
export class Telemetry {
  constructor(car,track,setup,{initialThermal,conditions,focus='engine'}={}){
    this.car=car;this.track=track;this.setup=JSON.parse(JSON.stringify(setup));this.samples=[];this.time=0;this.next=0;this.top=0;this.accelerationMs=0;this.launch=null;this.bestLap=0;this.laps=[];
    this.focus=focus;this.initialThermal=initialThermal?JSON.parse(JSON.stringify(initialThermal)):null;this.conditions=conditions?JSON.parse(JSON.stringify(conditions)):null;
  }
  beginRecording(car){
    if(this.time>0||this.samples.length)return;
    this.initialThermal=car?.thermal?JSON.parse(JSON.stringify(car.thermal)):null;
  }
  update(dt,car){
    this.time+=dt;this.top=Math.max(this.top,car.speedKmh);
    if(car.speedKmh<.5&&car.throttle<.2)this.launch=null;
    if(this.launch===null&&car.throttle>.9&&car.speedKmh<3)this.launch=this.time;
    if(this.launch!==null&&!this.accelerationMs&&car.speedKmh>=100)this.accelerationMs=(this.time-this.launch)*1000;
    if(this.time<this.next)return;this.next=this.time+.1;
    if(this.samples.length>=1800)this.samples.shift();
    this.samples.push({t:this.time,speed:car.speedKmh,rpm:car.revFrac,actualRpm:car.revFrac*car.powertrain.redline,gear:car.gear,throttle:car.throttle,brake:car.brake,g:car.aLong/9.81,lat:car.lastLatAccel,slip:Math.max(Math.abs(car.kapF),Math.abs(car.kapR)),yaw:car.omega,tempF:car.tyreTemp[0],tempR:car.tyreTemp[1],wearF:car.tyreWear[0],wearR:car.tyreWear[1],...car.thermal,...captureEngineeringSample(car)});
  }
}
