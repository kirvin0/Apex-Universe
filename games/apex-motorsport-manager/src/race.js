import {COMPOUNDS,factorySetup} from './tuning.js';
import {clamp,modeName,MODES,POWER,motorFor,driverStat,physicsStep} from './sim-physics.js';
export {clamp};
export const SIMULATION_VERSION=2;
export const FIXED_STEP=.25;
const CHECKPOINTS_PER_LAP=24,CHECKPOINT_LIMIT=100;
const colors=['#7d94aa','#a17370','#7a9d93','#b1a07b','#8d82a3','#8c9b74'];
const finite=(value,fallback)=>Number.isFinite(value)?value:fallback;
const legalTyre=(value,softAllowed=true)=>Object.hasOwn(COMPOUNDS,value)&&(value!=='soft'||softAllowed)?value:'sport';
const active=car=>car.finish==null&&!car.retired;
const random=race=>{race.seed=(Math.imul(race.seed,1664525)+1013904223)>>>0;return race.seed/4294967296;};

export function trackModel(raw){
 const points=raw.points,segments=[],coords=[];let total=0;
 for(let index=0;index<points.length;index++){
  const a=points[index],b=points[(index+1)%points.length],c=points[(index+2)%points.length];
  const length=Math.max(.001,Math.hypot(b[0]-a[0],b[2]-a[2]));
  const u=Math.atan2(b[2]-a[2],b[0]-a[0]),v=Math.atan2(c[2]-b[2],c[0]-b[0]);
  const angle=Math.abs(Math.atan2(Math.sin(v-u),Math.cos(v-u))),grade=(finite(b[1],0)-finite(a[1],0))/length;
  segments.push({start:total,length,curvature:angle/Math.max(30,length),angle,grade,roughness:clamp(.18+Math.abs(grade)*2+angle*.04,.12,.55)});
  coords.push([a[0],a[2]]);total+=length;
 }
 return {id:raw.id,name:raw.name,segments,coords,length:total};
}
function defaultTelemetry(){return {losses:{traffic:0,tyres:0,errors:0,pits:0,fuel:0},errorCount:0,overtakes:0,maxSpeed:0,lossMethod:'integrated speed constraints; pit seconds are elapsed stationary time'};}
// Normalize old v1 live snapshots once. Everything needed to resume is serializable.
function normalizeRace(race){
 if(race.simulationVersion===SIMULATION_VERSION)return;
 race.simulationVersion=SIMULATION_VERSION;race.version??=1;race.accumulator=finite(race.accumulator,0);
 race.clock=finite(race.clock,0);race.tick=Math.max(0,Math.floor(finite(race.tick,0)));race.seed=(finite(race.seed,1234)>>>0);
 race.reliability=clamp(finite(race.reliability,0),0,6);race.wetness=clamp(finite(race.wetness,race.forecast==='rain'?.82:0),0,1);
 race.log??=[];race.softAllowed??=true;
 const interval=race.track.length/CHECKPOINTS_PER_LAP;
 for(const [index,car] of race.participants.entries()){
  const phys=car.spec.phys;
  for(const [key,fallback] of Object.entries({mass:1,base:11,grip:6,brake:12,top:55,down:0}))phys[key]=Math.max(key==='down'?0:.001,finite(phys[key],fallback));
  const stock=factorySetup(car.spec);car.setup={...stock,...car.setup,values:{...stock.values,...car.setup?.values}};
  for(const key of Object.keys(stock.values))car.setup.values[key]=finite(car.setup.values[key],stock.values[key]);
  car.skill=clamp(finite(car.skill,65),0,100);car.consistency=clamp(finite(car.consistency,70),0,100);
  car.stats={...car.stats};car.mode=modeName(car.mode);car.powerMode=modeName(car.powerMode);
  for(const key of Object.keys(car))if(car[key]===undefined)delete car[key];
  car.distance=finite(car.distance,-index*9);car.speed=clamp(finite(car.speed,0),0,95);car.gear=Math.max(1,Math.floor(finite(car.gear,1)));
  car.tyre=legalTyre(car.tyre??car.setup.compound,car.player?race.softAllowed:true);car.wear=clamp(finite(car.wear,0),0,100);
  car.fuel=clamp(finite(car.fuel,100),0,100);car.condition=clamp(finite(car.condition,100),0,100);
  car.finish??=null;car.best??=null;car.lastLap=finite(car.lastLap,0);car.lapStart=finite(car.lapStart,0);
  car.history??=[];car.pit??=null;car.pitCount=Math.max(0,Math.floor(finite(car.pitCount,0)));car.pitTime=finite(car.pitTime,0);
  car.retired=Boolean(car.retired);car.pitRequested=Boolean(car.pitRequested);car.targetTyre=legalTyre(car.targetTyre??'hard',car.player?race.softAllowed:true);
  car.plannedPitLap=Number.isInteger(car.plannedPitLap)&&car.plannedPitLap>0&&car.plannedPitLap<race.laps?car.plannedPitLap:null;
  car.color??=car.player?race.teamColor:colors[index%colors.length];car.driverName??=car.name;
  const telemetry=defaultTelemetry();car.telemetry={...telemetry,...car.telemetry,losses:{...telemetry.losses,...car.telemetry?.losses}};
  car.bestSectors??=[null,null,null];car.sectorHistory??=[];car.sectorTimes??=[null,null,null];
  car.sectorStart=finite(car.sectorStart,car.distance>0?race.clock:0);
  car.nextSector=Math.max(1,Math.floor(Math.max(0,car.distance)/(race.track.length/3))+1);
  car.sectorPartial=car.distance>0&&!car.sectorHistory.length;
  car.nextCheckpoint=car.distance<0?0:Math.floor(car.distance/interval)+1;
  car.timing??=car.distance===0?[{distance:0,time:race.clock}]:[];
  car.fuelEmptySeconds=finite(car.fuelEmptySeconds,0);car.errorUntil=finite(car.errorUntil,0);
 }
 updatePositions(race,false);
}
export function createRace({track,cars,driver,setup,condition=100,reliability=0,laps=4,grid,seed=1234,forecast='dry',opponents,teamColor='#d6f183',strategy,championship}){
 const competitors=[{id:'player',name:driver?.name??'Пилот',driverName:driver?.name??'Пилот',skill:driver?.skill??62,consistency:driver?.consistency??72,
  stats:driver?.stats,paceModifier:driver?.paceModifier,concentrationModifier:driver?.concentrationModifier,adaptation:driver?.adaptation,spec:cars[0],setup,player:true,color:teamColor},
  ...(opponents??cars.slice(1).map((spec,index)=>({id:'r'+index,name:['Ковач','Бьянки','Сато','Обри','Нордстрём','Дюваль'][index%6],skill:58+index*3,consistency:65+index*2,spec,player:false})))];
 const softAllowed=championship?.soft!==false;
 const race={version:1,track,laps:clamp(Math.floor(laps),1,100),seed:seed>>>0,reliability,forecast,wetness:forecast==='rain'?.82:0,teamColor,
  softAllowed,clock:0,tick:0,finished:false,log:[],participants:competitors.map((entry,index)=>{
   const requested=grid?.indexOf(entry.id),rank=requested!=null&&requested>=0?requested:index;
   const plan=entry.player?strategy:entry.strategy;
   return {...entry,spec:structuredClone(entry.spec),setup:structuredClone(entry.setup??factorySetup(entry.spec)),rank,distance:rank===0?0:-rank*9,speed:0,gear:1,
    tyre:legalTyre(plan?.compound??(entry.player?setup?.compound:forecast==='rain'?'wet':'sport'),entry.player?softAllowed:true),wear:0,
    fuel:clamp(finite(plan?.fuel,Math.min(100,25+15*laps)),40,100),condition:entry.player?condition:entry.condition??100,
    pit:null,pitCount:0,pitTime:0,finish:null,best:null,lapStart:0,lastLap:0,mode:modeName(plan?.mode??entry.mode),powerMode:modeName(plan?.powerMode??entry.powerMode),
    targetTyre:legalTyre(plan?.pitCompound??'hard',entry.player?softAllowed:true),plannedPitLap:plan?.pitLap??null,history:[],position:rank+1};
  })};
 normalizeRace(race);return race;
}
function retire(race,car,reason){
 if(!active(car))return false;
 car.retired=true;car.retirementReason=reason;car.speed=0;car.pit=null;car.pitRequested=false;car.plannedPitLap=null;
 race.log.unshift(car.name+' · сход: '+reason);return true;
}
function beginPit(race,car){
 const crew=clamp(finite(car.player?race.mechanicSkill:car.mechanicSkill,55),0,100);
 const refuel=Math.min(55,100-car.fuel),electric=motorFor(car).electric;
 car.pitRequested=false;car.plannedPitLap=null;
 car.pit={phase:'entry',remaining:6,service:3.2+(100-crew)*.08+refuel*(electric?.10:.035),refuel};
 car.speed=Math.min(car.speed,22);race.log.unshift(car.name+' заезжает на пит-лейн');
}
function advancePit(race,car,dt){
 let remaining=dt;
 while(car.pit&&remaining>1e-10){
  const pit=car.pit,spent=Math.min(remaining,Math.max(0,pit.remaining));
  remaining-=spent;pit.remaining-=spent;car.pitTime+=spent;car.telemetry.losses.pits+=spent;
  if(pit.remaining>1e-10)break;
  if(pit.phase==='entry'){pit.phase='service';pit.remaining=pit.service;car.speed=0;}
  else if(pit.phase==='service'){
   car.tyre=car.targetTyre;car.wear=0;car.fuel=clamp(car.fuel+finite(pit.refuel,55),0,100);car.fuelEmptySeconds=0;car.condition=clamp(car.condition+3,0,100);
   pit.phase='exit';pit.remaining=6;car.speed=14;
  }else{
   // Original v1 saves had a single, phase-less service countdown.
   if(!pit.phase){car.tyre=car.targetTyre;car.wear=0;car.fuel=clamp(car.fuel+55,0,100);car.fuelEmptySeconds=0;}
   car.pit=null;car.pitCount++;race.log.unshift(car.name+' выезжает с пит-лейна');
  }
 }
 return remaining;
}
export function strategyAdvice(race,car){
 const laps=Math.max(0,race.laps*race.track.length-car.distance)/race.track.length;
 const consumption=13.5*MODES[modeName(car.mode)].fuel*POWER[modeName(car.powerMode)].fuel;
 if(!active(car)||car.pit||car.pitRequested)return '';
 const electric=car.spec.id==='volt';
 if(car.fuel<laps*consumption+3)return electric?'Энергии может не хватить. Запланируйте остановку или экономьте.':'Топлива может не хватить. Запланируйте дозаправку или экономьте.';
 if(race.wetness>.35&&car.tyre!=='wet')return 'Мокрая трасса: Wet дают преимущество по сцеплению.';
 if(car.wear>56&&laps>=1.5)return 'Шины теряют сцепление. Оцените время пит-стопа.';
 return 'Шин и запаса хода достаточно для текущего плана.';
}
export function setCommand(race,id,command,value){
 normalizeRace(race);
 const car=race.participants.find(entry=>entry.id===id&&entry.player);
 if(!car||race.finished||!active(car))return false;
 if(command==='mode'&&['save','normal','push'].includes(value)){car.mode=value;return true;}
 if(command==='power'&&['save','normal','push','eco','balanced','attack'].includes(value)){car.powerMode=modeName(value);return true;}
 if(command==='pit'&&!car.pit&&!car.pitRequested&&car.distance<(race.laps-1)*race.track.length&&Object.hasOwn(COMPOUNDS,value)&&(value!=='soft'||race.softAllowed!==false)){
  car.pitRequested=true;car.plannedPitLap=null;car.targetTyre=value;return true;
 }
 if(command==='pit-compound'&&!car.pit&&(car.pitRequested||car.plannedPitLap!=null)&&Object.hasOwn(COMPOUNDS,value)&&(value!=='soft'||race.softAllowed!==false)){car.targetTyre=value;return true;}
 if(command==='cancel-pit'&&!car.pit&&(car.pitRequested||car.plannedPitLap!=null)){car.pitRequested=false;car.plannedPitLap=null;return true;}
 if(command==='retire'){car.voluntaryRetirement=true;retire(race,car,'решение команды');updatePositions(race);race.finished=race.participants.every(entry=>!active(entry));return true;}
 return false;
}
function ordering(a,b){
 if(a.finish!=null&&b.finish!=null)return a.finish-b.finish||a.id.localeCompare(b.id);
 if(a.finish!=null)return -1;if(b.finish!=null)return 1;
 if(a.retired!==b.retired)return a.retired?1:-1;
 return b.distance-a.distance||a.rank-b.rank||a.id.localeCompare(b.id);
}
function updatePositions(race,log=true){
 const ordered=[...race.participants].sort(ordering);
 for(const [index,car] of ordered.entries()){
  if(log&&car.player&&race.tick>1&&car.position!==index+1)race.log.unshift(car.name+' · позиция '+(index+1));
  car.position=index+1;
 }
}
function crossings(race,car,before,after,start,dt){
 const length=race.track.length,travel=after-before,spacing=length/CHECKPOINTS_PER_LAP;
 if(travel<=0)return;
 while(car.nextCheckpoint*spacing<=after+1e-8){
  const distance=car.nextCheckpoint*spacing;
  if(distance>=before-1e-8){car.timing.push({distance,time:start+clamp((distance-before)/travel,0,1)*dt});}
  car.nextCheckpoint++;
 }
 if(car.timing.length>CHECKPOINT_LIMIT)car.timing=car.timing.slice(-CHECKPOINT_LIMIT);
 while(car.nextSector*length/3<=after+1e-8){
  const marker=car.nextSector*length/3;
  const crossed=start+clamp((marker-before)/travel,0,1)*dt;
  const sector=(car.nextSector-1)%3,lap=Math.ceil(car.nextSector/3),time=Math.max(0,crossed-car.sectorStart);
  car.sectorTimes[sector]=time;
  if(!car.sectorPartial){
   car.sectorHistory.push({lap,sector:sector+1,time});
   if(!race.qualifying||lap>1)car.bestSectors[sector]=car.bestSectors[sector]==null?time:Math.min(car.bestSectors[sector],time);
  }
  car.sectorStart=crossed;car.nextSector++;
  if(sector===2){
   const lapTime=crossed-car.lapStart;car.lapStart=crossed;car.lastLap=lapTime;
   if(!race.qualifying||lap>1)car.best=car.best==null?lapTime:Math.min(car.best,lapTime);
   car.history.push({lap,time:lapTime,wear:car.wear,fuel:car.fuel,tyre:car.tyre});
   car.sectorPartial=false;
   if(lap>=race.laps){car.finish=crossed;car.distance=length*race.laps;car.speed=0;}
  }
 }
 car.sectorHistory=car.sectorHistory.slice(-600);car.history=car.history.slice(-200);
}
function tick(race){
 const start=race.clock,dt=FIXED_STEP;race.clock+=dt;race.tick++;
 const previousWetness=race.wetness;
 race.wetness=race.forecast==='rain'?.82:race.forecast==='showers'?clamp((race.clock-105)/65,0,.73):0;
 if(previousWetness<.3&&race.wetness>=.3)race.log.unshift('Дождь усиливается. Рассмотрите переход на Wet.');
 const track=race.track;
 // Primitive copies, read only throughout this tick. Mutation order cannot change traffic.
 const traffic=race.participants.filter(car=>active(car)&&!car.pit).map(car=>({id:car.id,distance:car.distance,speed:car.speed,defending:driverStat(car,'defending')})).sort((a,b)=>b.distance-a.distance||a.id.localeCompare(b.id));
 const yellow=race.yellow&&race.yellow.until>start?{...race.yellow}:null;
 let nextYellow=null;
 for(const car of [...race.participants].sort((a,b)=>a.id.localeCompare(b.id))){
  if(!active(car))continue;
  if(car.condition<=1){retire(race,car,'техническое состояние');continue;}
  let available=dt;
  if(car.pit)available=advancePit(race,car,dt);
  if(available<=1e-10)continue;
  const moveStart=race.clock-available,before=car.distance;
  const lapDistance=((before%track.length)+track.length)%track.length;
  const sectionIndex=Math.max(0,track.segments.findLastIndex(segment=>segment.start<=lapDistance));
  const segment=track.segments[sectionIndex],next=track.segments[(sectionIndex+1)%track.segments.length];
  const remaining=segment.start+segment.length-lapDistance;
  const mechanics=physicsStep(car,race,segment,next,remaining,available);
  let speed=mechanics.speed;
  const reference=Math.max(mechanics.freshSpeed,speed,1e-6),loss={tyres:0,traffic:0,errors:0,fuel:0};
  const addLoss=(key,before,after)=>{loss[key]+=available*clamp((before-after)/reference,0,1);};
  addLoss('tyres',mechanics.freshSpeed,speed);
  const isYellow=yellow?.section===sectionIndex;
  if(isYellow)speed=Math.min(speed,30);
  const ahead=!race.qualifying&&traffic.findLast(other=>other.id!==car.id&&other.distance>before&&other.distance-before<24);
  let blocked=false;
  if(ahead){
   const gap=ahead.distance-before;
   if(!isYellow&&segment.angle<.55&&car.speed>ahead.speed+.25&&race.tick%8===0){
    const chance=clamp(.18+(driverStat(car,'overtaking')-ahead.defending)*.004+(car.mode==='push'?.09:0),.04,.68);
    if(random(race)<chance)car.passingUntil=race.clock+3;
   }
   blocked=isYellow||(car.passingUntil??0)<race.clock;
   if(blocked){
    const cap=Math.max(0,ahead.speed+Math.max(0,gap-7)*.65);
    const follow=Math.min(speed,cap,(Math.max(0,gap-4)+ahead.speed*available)/available);
    addLoss('traffic',speed,follow);speed=follow;
   }
  }
  if(segment.angle>.15&&random(race)<mechanics.errorRate*available&&car.errorUntil<=moveStart){
   car.errorUntil=race.clock+1.4+random(race)*2.2;car.telemetry.errorCount++;
   if(!race.qualifying&&!isYellow){nextYellow??={section:sectionIndex,until:race.clock+6};race.log.unshift('Жёлтый флаг · '+car.name+' ошибается в повороте');}
  }
  if(car.errorUntil>moveStart){const constrained=speed*.60;addLoss('errors',speed,constrained);speed=constrained;}
  if(car.fuel<=0){const constrained=Math.min(speed,8);addLoss('fuel',speed,constrained);speed=constrained;car.fuelEmptySeconds+=available;}
  else if(car.fuel<2){const constrained=speed*(.60+.2*car.fuel);addLoss('fuel',speed,constrained);speed=constrained;}
  car.speed=clamp(finite(speed,0),0,95);
  const lap=Math.floor(Math.max(0,before)/track.length),line=(lap+1)*track.length;
  const automatic=!race.qualifying&&!car.player&&lap+1<race.laps&&(car.wear>62||car.fuel<(race.laps-lap-1)*13.5*MODES[modeName(car.mode)].fuel*POWER[modeName(car.powerMode)].fuel+3||(race.wetness>.4&&car.tyre!=='wet'&&lap+1<race.laps-1));
  const stopAtLine=lap+1<race.laps&&(car.pitRequested||car.plannedPitLap===lap+1||automatic);
  const desired=before+car.speed*available;
  const after=Math.min(desired,race.laps*track.length,stopAtLine?line:Infinity);
  const moved=Math.max(0,after-before),fraction=car.speed>0?clamp(moved/(car.speed*available),0,1):1;
  for(const key of Object.keys(loss))car.telemetry.losses[key]+=loss[key]*fraction;
  car.distance=after;car.wear=clamp(car.wear+moved*mechanics.wearRate,0,100);
  car.fuel=clamp(car.fuel-moved/track.length*mechanics.fuelPerLap,0,100);
  car.condition=clamp(car.condition-moved/track.length*mechanics.conditionPerLap,0,100);
  car.telemetry.maxSpeed=Math.max(car.telemetry.maxSpeed,car.speed);
  crossings(race,car,before,after,moveStart,available*fraction);
  if(active(car)&&stopAtLine&&after>=line-1e-8){
   if(automatic&&!car.pitRequested&&car.plannedPitLap!==lap+1)car.targetTyre=race.wetness>.35?'wet':'hard';
   beginPit(race,car);advancePit(race,car,available*(1-fraction));
  }
  if(active(car)&&car.fuelEmptySeconds>=18&&!car.pit)retire(race,car,car.spec.id==='volt'?'разряжена батарея':'закончилось топливо');
 }
 if(nextYellow)race.yellow=nextYellow;
 // Count a pass only when actual distance order changes between two moving cars.
 for(const car of race.participants){
  if(car.retired)continue;
  const previous=traffic.find(entry=>entry.id===car.id);
  if(!previous)continue;
  for(const other of race.participants){
   const was=traffic.find(entry=>entry.id===other.id);
   if(!was||other.pit||other.retired||was.distance<=previous.distance||car.distance<=other.distance)continue;
   if(car.finish==null&&other.finish!=null)continue;
   car.telemetry.overtakes++;
  }
 }
 updatePositions(race);race.log=race.log.slice(0,12);
 if(race.clock>race.laps*420){for(const car of race.participants)retire(race,car,'лимит времени');}
 race.finished=race.participants.every(car=>!active(car));
}
export function stepRace(race,dt=FIXED_STEP){
 if(race.finished)return;
 normalizeRace(race);
 if(!Number.isFinite(dt)||dt<=0)return;
 race.accumulator+=Math.min(dt,60);
 while(race.accumulator>=FIXED_STEP-1e-10&&!race.finished){race.accumulator=Math.max(0,race.accumulator-FIXED_STEP);tick(race);}
}
export function runRace(race,steps){for(let index=0;index<steps&&!race.finished;index++)stepRace(race);return race;}
export function qualifying(options){
 const race=createRace({...options,laps:2,strategy:undefined});race.qualifying=true;
 const preparation=options.qualifyingOptions??{};
 for(const car of race.participants){
  car.mode=car.player?modeName(preparation.mode??'push'):'push';car.powerMode=car.mode;car.fuel=55;car.plannedPitLap=null;
  if(car.player)car.tyre=legalTyre(preparation.compound??car.tyre,race.softAllowed);
 }
 runRace(race,12000);
 return [...race.participants].sort((a,b)=>(a.best??Number.MAX_VALUE)-(b.best??Number.MAX_VALUE)||a.id.localeCompare(b.id)).map(car=>({id:car.id,name:car.name,time:car.best??car.lastLap??race.clock,status:car.finish==null?'retired':'finished'}));
}
function timedGap(ahead,car,race){
 if(ahead.finish!=null&&car.finish!=null)return {seconds:Math.max(0,car.finish-ahead.finish),estimated:false};
 const latest=car.timing?.at(-1),matching=latest&&ahead.timing?.find(entry=>Math.abs(entry.distance-latest.distance)<1e-5);
 const spacing=race.track.length/CHECKPOINTS_PER_LAP;
 if(matching&&latest.time>=matching.time&&race.clock-latest.time<Math.max(4,spacing/Math.max(car.speed,8)*2)&&!car.pit){
  return {seconds:Math.max(0,latest.time-matching.time),estimated:false};
 }
 // Interpolate the leader's recorded time at the trailing car's current distance.
 const upper=ahead.timing?.findIndex(entry=>entry.distance>=car.distance);
 if(upper>0){
  const a=ahead.timing[upper-1],b=ahead.timing[upper],fraction=clamp((car.distance-a.distance)/(b.distance-a.distance),0,1);
  return {seconds:Math.max(0,race.clock-(a.time+(b.time-a.time)*fraction)),estimated:true};
 }
 return {seconds:Math.max(0,ahead.distance-car.distance)/Math.max(12,(ahead.speed+car.speed)/2),estimated:true};
}
export function raceClassification(race){
 normalizeRace(race);
 const ordered=[...race.participants].sort(ordering),leader=ordered[0];let previousGap=0,previousEstimated=false;
 return ordered.map((car,index)=>{
  const timing=index===0?{seconds:0,estimated:false}:timedGap(leader,car,race);
  const gap=Math.max(previousGap,timing.seconds),estimated=timing.estimated||gap!==timing.seconds;
  const interval=index===0?0:gap-previousGap;
  const row={id:car.id,position:index+1,name:car.name,driverName:car.driverName,color:car.color,specId:car.spec.id,
   lap:Math.min(race.laps,Math.floor(Math.max(0,car.distance)/race.track.length)+1),best:car.best,lastLap:car.lastLap,tyre:car.tyre,wear:car.wear,fuel:car.fuel,
   status:car.retired?'retired':car.finish!=null?'finished':car.pit?'pit':'running',speed:car.speed,gap,interval,estimated:estimated||previousEstimated,
   lapDeficit:Math.max(0,Math.floor((leader.distance-car.distance+1e-7)/race.track.length)),sectorTimes:[...car.sectorTimes],finish:car.finish};
  previousGap=gap;previousEstimated=estimated;return row;
 });
}
