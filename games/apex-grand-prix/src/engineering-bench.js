// Programmed workshop rigs using the game's shaft torque and shared thermal model.
// Outputs are simulated game-model values, not laboratory measurements of a real car.
import { drivetrain, factorySetup, speedAt, torqueAt } from './tuning.js';
import { createThermalState, stepThermal } from './engineering.js';

export const BENCH_MODES = Object.freeze([
  {id:'pull',name:'Проверка мощности',description:'18 с: обороты плавно растут при полном газе. Стенд рассчитывает мощность двигателя.',duration:18,section:'engine'},
  {id:'endurance',name:'Проверка охлаждения',description:'180 с: полный газ на месте, без встречного воздуха. Вентилятор работает по вашим настройкам.',duration:180,section:'engine'},
  {id:'gearing',name:'Разгон и торможение',description:'120 с: разгоны и торможения с переключением доступных передач.',duration:120,section:'gearing'},
  {id:'suspension',name:'Проверка на неровностях',description:'150 с: стенд качает обе оси. Видно, как нагреваются амортизаторы и снижается их отдача.',duration:150,section:'suspension'},
  {id:'vehicle',name:'Машина на роликах',description:'18 с: машина разгоняется на роликах с установленными передаточными числами. Мощность рассчитывает игра.',duration:18,section:'vehicle'},
].map(Object.freeze));

export const BENCH_LIVE_VALUES=Object.freeze({ecu:Object.freeze({min:.75,max:1,step:.01,label:'Лимит мощности двигателя',unit:'%'}),fanDuty:Object.freeze({min:30,max:100,step:1,label:'Мощность вентиляторов',unit:'%'}),coolingDuct:Object.freeze({min:25,max:100,step:1,label:'Открытие воздуховодов',unit:'%'})});

const clamp = (value,min,max) => Math.max(min,Math.min(max,value));
const scenario = mode => BENCH_MODES.find(item=>item.id===mode)||BENCH_MODES[0];
const TICK = 1/60, MAX_SAMPLES = 360;

function sampleModel(model,mode,seconds,ambient=25,powerFactor=1) {
  const definition=scenario(mode),t=clamp(Number.isFinite(seconds)?seconds:0,0,definition.duration);
  let gear=Math.min(3,model.gears),fraction=.2+.78*t/definition.duration;
  let throttle=1,brake=0,slip=0,roadLoad=.05,speedKmh=0,suspensionPhase=0,shifting=false;
  if(definition.id==='endurance') {
    fraction=.88+.035*Math.sin(t*Math.PI/12);
  } else if(definition.id==='gearing') {
    // A prescribed driver cycle; gearing and post-shift rpm use the installed ratios.
    const segment=3.4,count=Math.max(1,model.gears*2),slot=Math.floor(t/segment)%count,phase=(t%segment)/segment;
    const descending=slot>=model.gears;
    gear=descending?count-slot:slot+1;
    const previous=Math.max(1,gear-1);
    const start=gear===1?.28:Math.min(.82,.94*model.ratios[gear-1]/model.ratios[previous-1]);
    fraction=descending?.85-.35*phase:start+(.94-start)*phase;
    const shiftDuration=model.effects?.shiftTime??.12;
    shifting=model.gears>1 && phase*segment<shiftDuration;
    throttle=descending?.12:shifting?.12:1;
    brake=descending?.55:0;
    slip=shifting?.7:0;
    speedKmh=speedAt(model,model.redline*fraction,gear)*3.6;
  } else if(definition.id==='suspension') {
    suspensionPhase=t*Math.PI*2*1.6;
    const bump=.5+.5*Math.sin(suspensionPhase);
    roadLoad=.35+1.65*bump*bump;
    fraction=.42;throttle=.3;speedKmh=45;
  }
  const rpm=Math.max(model.idle,model.redline*fraction);
  if(definition.id==='vehicle')speedKmh=speedAt(model,rpm,gear)*3.6;
  const torqueNm=torqueAt(model,rpm)*throttle*powerFactor;
  const powerKw=torqueNm*rpm*Math.PI/30000,wheelPowerKw=powerKw*model.efficiency;
  const input={rpmFraction:rpm/model.redline,throttle,speedKmh,brake,slip,roadLoad,ambient};
  return {input,...input,rpm,gear,shifting,
    powerKw,powerHp:powerKw/.73549875,wheelPowerKw,wheelPowerHp:wheelPowerKw/.73549875,torqueNm,suspensionPhase};
}

/** Pure single-point scenario preview. A running rig caches its drivetrain instead. */
export function benchSample(spec,setup,mode,seconds) {
  return sampleModel(drivetrain(spec,setup),mode,seconds);
}

export class EngineeringBench {
  constructor(spec,setup,{mode='pull',ambient=25}={}) {
    // Freeze a run's configuration; workshop edits take effect in a newly created rig.
    this.spec={...spec,phys:{...spec.phys},...(spec.stockPhys?{stockPhys:{...spec.stockPhys}}:{})};
    this.setup=JSON.parse(JSON.stringify(setup||factorySetup(spec)));
    this.model=drivetrain(this.spec,this.setup);
    this.mode=scenario(mode).id;
    this.duration=scenario(this.mode).duration;
    this.ambient=clamp(Number.isFinite(ambient)?ambient:25,15,40);
    this.reset();
  }

  reset() {
    this.elapsed=0;this.ticks=0;
    this.controlChanges=[];
    this.thermal=createThermalState(this.spec,this.ambient);
    this.samples=[];
    this.recordSample(0);
    return this.frame();
  }

  frame() {
    return {elapsed:this.elapsed,duration:this.duration,finished:this.elapsed>=this.duration,
      liveAdjusted:this.controlChanges.length>0,
      thermal:{...this.thermal},...sampleModel(this.model,this.mode,this.elapsed,this.ambient,this.thermal.powerFactor)};
  }

  powerPeaks(){
    const peaks={powerKw:0,wheelPowerKw:0,torqueNm:0};
    for(const sample of this.samples)for(const key of Object.keys(peaks))if(Number.isFinite(sample[key]))peaks[key]=Math.max(peaks[key],sample[key]);
    return {...peaks,powerHp:peaks.powerKw/.73549875,wheelPowerHp:peaks.wheelPowerKw/.73549875};
  }

  setLiveValues(values,{acceptSetup}={}) {
    if(!values||typeof values!=='object'||Array.isArray(values))return false;
    const changes={};
    for(const [key,value] of Object.entries(values)){
      const rule=BENCH_LIVE_VALUES[key];
      if(!Object.hasOwn(BENCH_LIVE_VALUES,key)||!Number.isFinite(value)||value<rule.min||value>rule.max)return false;
      if(this.setup.values[key]!==value)changes[key]=value;
    }
    if(!Object.keys(changes).length)return true;
    const next=JSON.parse(JSON.stringify(this.setup));next.values={...next.values,...changes};
    try{if(acceptSetup&&acceptSetup(JSON.parse(JSON.stringify(next)))===false)return false;}catch{return false;}
    this.setup=next;this.model=drivetrain(this.spec,this.setup);
    this.controlChanges.push({t:this.elapsed,values:changes});
    if(this.controlChanges.length>100)this.controlChanges.shift();
    this.recordSample(this.elapsed);this.samples.at(-1).controlChange=true;
    return true;
  }

  recordSample(t) {
    const sample=sampleModel(this.model,this.mode,t,this.ambient,this.thermal.powerFactor);
    this.samples.push({t,...this.thermal,rpm:sample.rpm,gear:sample.gear,powerKw:sample.powerKw,powerHp:sample.powerHp,wheelPowerKw:sample.wheelPowerKw,wheelPowerHp:sample.wheelPowerHp,torqueNm:sample.torqueNm,
      suspensionPhase:sample.suspensionPhase,shifting:sample.shifting,...sample.input});
    if(this.samples.length>MAX_SAMPLES)this.samples.shift();
  }

  step(dt) {
    if(!Number.isFinite(dt)||dt<=0||this.elapsed>=this.duration)return this.frame();
    this.elapsed=Math.min(this.duration,this.elapsed+dt);
    if(this.duration-this.elapsed<1e-8)this.elapsed=this.duration;
    // Keep fractional render time rather than changing thermal integration at each frame.
    // Every rendering rate visits exactly the same scenario inputs and 1/60 s thermal steps.
    const target=Math.floor((this.elapsed+1e-8)/TICK);
    while(this.ticks<target) {
      const sample=sampleModel(this.model,this.mode,(this.ticks+.5)*TICK,this.ambient);
      stepThermal(this.thermal,this.spec,this.setup,sample.input,TICK);
      this.ticks++;
      if(this.ticks%60===0)this.recordSample(this.ticks*TICK);
    }
    return this.frame();
  }
}
