// Programmed workshop rigs using the game's shaft torque and shared thermal model.
// Outputs are simulated game-model values, not laboratory measurements of a real car.
import { drivetrain, factorySetup, speedAt, torqueAt } from './tuning.js';
import { createThermalState, stepThermal } from './engineering.js';

export const BENCH_MODES = Object.freeze([
  {id:'pull',name:'Развёртка мощности',description:'18 с: плавный проход по оборотам под полной нагрузкой. Мощность на валу модели.',duration:18,section:'engine'},
  {id:'endurance',name:'Тепловая выдержка',description:'180 с: полный газ без встречного обдува. Вентилятор и охлаждение работают по сетапу.',duration:180,section:'engine'},
  {id:'gearing',name:'Цикл переключений',description:'120 с: повторные разгоны и торможения с переключением всех доступных передач.',duration:120,section:'gearing'},
  {id:'suspension',name:'Стенд неровностей',description:'150 с: периодические неровности под обеими осями, нагрев и ослабление демпфирования.',duration:150,section:'suspension'},
].map(Object.freeze));

const clamp = (value,min,max) => Math.max(min,Math.min(max,value));
const scenario = mode => BENCH_MODES.find(item=>item.id===mode)||BENCH_MODES[0];
const TICK = 1/60, MAX_SAMPLES = 360;

function sampleModel(model,mode,seconds,ambient=25,powerFactor=1) {
  const definition=scenario(mode),t=clamp(Number.isFinite(seconds)?seconds:0,0,definition.duration);
  let gear=Math.min(3,model.gears),fraction=.2+.78*t/definition.duration;
  let throttle=1,brake=0,slip=0,roadLoad=.05,speedKmh=0,suspensionPhase=0;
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
    const shifting=model.gears>1 && phase*segment<shiftDuration;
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
  const torqueNm=torqueAt(model,rpm)*throttle*powerFactor;
  return {input:{rpmFraction:rpm/model.redline,throttle,speedKmh,brake,slip,roadLoad,ambient},rpm,gear,
    powerKw:torqueNm*rpm*Math.PI/30000,torqueNm,suspensionPhase};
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
    this.thermal=createThermalState(this.spec,this.ambient);
    this.samples=[];
    this.recordSample(0);
    return this.frame();
  }

  frame() {
    return {elapsed:this.elapsed,duration:this.duration,finished:this.elapsed>=this.duration,
      thermal:{...this.thermal},...sampleModel(this.model,this.mode,this.elapsed,this.ambient,this.thermal.powerFactor)};
  }

  recordSample(t) {
    const sample=sampleModel(this.model,this.mode,t,this.ambient,this.thermal.powerFactor);
    this.samples.push({t,...this.thermal,rpm:sample.rpm,gear:sample.gear,powerKw:sample.powerKw,torqueNm:sample.torqueNm,
      suspensionPhase:sample.suspensionPhase,throttle:sample.input.throttle,roadLoad:sample.input.roadLoad});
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
