import {drivetrain, rpmAt, wheelForce} from './tuning.js';
export const clamp=(n,min,max)=>Math.max(min,Math.min(max,n));
export function trackModel(raw) {
  const p=raw.points, segments=[], coords=[];let total=0;
  for(let i=0;i<p.length;i++){
    const a=p[i],b=p[(i+1)%p.length],c=p[(i+2)%p.length];
    const length=Math.hypot(b[0]-a[0],b[2]-a[2]);
    const u=Math.atan2(b[2]-a[2],b[0]-a[0]),v=Math.atan2(c[2]-b[2],c[0]-b[0]);
    const angle=Math.abs(Math.atan2(Math.sin(v-u),Math.cos(v-u)));
    segments.push({start:total,length,curvature:angle/Math.max(30,length),angle});
    coords.push([a[0],a[2]]);total+=length;
  }
  return {id:raw.id,name:raw.name,segments,coords,length:total};
}
function random(race){race.seed=(Math.imul(race.seed,1664525)+1013904223)>>>0;return race.seed/4294967296;}
const motors=new WeakMap();
const tyres={soft:{grip:1.07,wear:1.35},sport:{grip:1,wear:1},hard:{grip:.96,wear:.67},wet:{grip:.88,wear:1.4}};
export function createRace({track,cars,driver,setup,condition=100,reliability=0,laps=4,grid,seed=1234,forecast='dry',opponents,teamColor='#d6f183'}){
  const competitors=[{id:'player',name:driver.name,skill:driver.skill,consistency:driver.consistency,spec:cars[0],setup,player:true},
    ...(opponents??cars.slice(1).map((spec,i)=>({id:'r'+i,name:['Ковач','Бьянки','Сато','Обри','Нордстрём','Дюваль'][i%6],skill:58+i*3,consistency:65+i*2,spec,setup:null,player:false})))];
  return {version:1,track,laps,seed,reliability,forecast,wetness:forecast==='rain'?.82:0,teamColor,clock:0,tick:0,finished:false,log:[],participants:competitors.map((entry,i)=>{
    const rank=grid?.indexOf(entry.id)??i;
    return {...entry,rank:rank<0?i:rank,distance:-Math.max(0,rank)*9,speed:0,gear:1,tyre:entry.player?(setup?.compound||'sport'):(forecast==='rain'?'wet':'sport'),wear:0,fuel:Math.min(100,25+15*laps),condition:entry.player?condition:entry.condition??100,pit:null,pitCount:0,finish:null,best:null,lapStart:0,lastLap:0,mode:entry.mode??'normal',targetTyre:'hard',history:[],position:i+1};
  })};
}
function beginPit(race,car,tyre){
  const crew=car.player?race.mechanicSkill||55:65;
  car.targetTyre=tyre;
  car.pitRequested=false;
  car.pit={phase:'entry',remaining:6,service:3.2+(100-crew)*.08};
  car.speed=Math.min(car.speed,22);
  race.log.unshift(car.name+' заезжает на пит-лейн');
}
function advancePit(race,car,dt){
  const pit=car.pit;
  pit.remaining-=dt;
  if(pit.remaining>0)return;
  if(pit.phase==='entry'){pit.phase='service';pit.remaining=pit.service;car.speed=0;return;}
  if(pit.phase==='service'){
    car.tyre=car.targetTyre;car.wear=0;
    car.fuel=clamp(car.fuel+55,0,100);car.condition=clamp(car.condition+5,0,100);
    pit.phase='exit';pit.remaining=6;car.speed=14;
    return;
  }
  // Saved sessions from the previous build can contain a single countdown.
  if(!pit.phase){
    car.tyre=car.targetTyre;car.wear=0;
    car.fuel=clamp(car.fuel+55,0,100);car.condition=clamp(car.condition+5,0,100);
  }
  car.pit=null;car.pitCount++;
  race.log.unshift(car.name+' выезжает с пит-лейна');
}
export function strategyAdvice(race,car){
  const distance=Math.max(0,race.laps*race.track.length-car.distance)/race.track.length;
  const pace=car.mode==='push'?16:car.mode==='save'?11.5:13.5;
  if(car.finish!=null||car.pit||car.pitRequested)return '';
  if(car.fuel<distance*pace+3)return 'Топлива может не хватить. Запланируйте дозаправку или экономьте.';
  if(race.wetness>.35&&car.tyre!=='wet')return 'Мокрая трасса: Wet дают преимущество по сцеплению.';
  if(car.wear>56&&distance>=1.5)return 'Шины теряют сцепление. Оцените время пит-стопа.';
  return 'Шин и топлива достаточно для текущего плана.';
}
export function setCommand(race,id,command,value){
  const car=race.participants.find(p=>p.id===id&&p.player);
  if(!car||race.finished)return false;
  if(command==='mode'&&['save','normal','push'].includes(value)&&car.finish==null){car.mode=value;return true;}
  if (command==='pit' && !car.pit && !car.pitRequested && car.finish==null &&
      car.distance < (race.laps-1)*race.track.length && Object.hasOwn(tyres,value) &&
      (value!=='soft' || race.softAllowed!==false)) {
    car.pitRequested=true;
    car.targetTyre=value;
    return true;
  }
  if(command==='cancel-pit'&&car.pitRequested&&!car.pit){car.pitRequested=false;return true;}
  return false;
}
export function stepRace(race,dt=.25){
  if(race.finished)return;
  const track=race.track;race.clock+=dt;race.tick++;
  const previousWetness=race.wetness??0;
  race.wetness=race.forecast==='rain'?.82:race.forecast==='showers'?clamp((race.clock-105)/65,0,.73):0;
  if(previousWetness<.3&&race.wetness>=.3)race.log.unshift('Дождь усиливается. Рассмотрите переход на Wet.');
  const traffic=[...race.participants].filter(p=>p.finish===null&&!p.pit).sort((a,b)=>b.distance-a.distance);
  for(const car of race.participants){
    if(car.finish!==null)continue;
    if(car.pit){advancePit(race,car,dt);continue;}
    const lapDistance=((car.distance%track.length)+track.length)%track.length;
    const si=track.segments.findLastIndex(s=>s.start<=lapDistance);
    const segment=track.segments[Math.max(0,si)],next=track.segments[(Math.max(0,si)+1)%track.segments.length];
    const spec=car.spec;
    if(!motors.has(car))motors.set(car,drivetrain(spec,car.setup||undefined));
    const m=motors.get(car);
    const values=car.setup?.values;
    const suspension=values?clamp(1-(Math.abs(values.springF-70)+Math.abs(values.springR-70))*.0008-(Math.abs(values.pressureF-28)+Math.abs(values.pressureR-28))*.002,.88,1):1;
    const wetGrip=car.tyre==='wet'?1+race.wetness*.04:1-race.wetness*.48;
    const grip=clamp(wetGrip*spec.phys.grip*2.3*tyres[car.tyre].grip*suspension*(1-car.wear*.0035)*(car.condition/100),3,22);
    const camber=1+(values?clamp(-(values.camberF+values.camberR+3)*.009,-.04,.026):0);
    const aero=clamp((car.speed/60)**2,0,2.5)*((values?.wing??0)/20)*.12;
    const aeroBalance=1-Math.abs((values?.aeroBalance??45)-45)*.002;
    const speedLimit=seg=>Math.sqrt(grip*camber*aeroBalance*(1+aero)/Math.max(.0003,seg.curvature))*(.91+car.skill/1000);
    const remaining=segment.start+segment.length-lapDistance,corner=speedLimit(next);
    const braking=spec.phys.brake*wetGrip*((values?.brakeForce??100)/100)*(1-Math.abs((values?.brakeBias??60)-60)*.004);
    const approach=Math.sqrt(Math.max(0,corner*corner+2*braking*.70*Math.max(0,remaining-8)));
    let target=Math.min(90,speedLimit(segment),approach)*(car.mode==='push'?1.035:car.mode==='save'?.965:1);
    const yellow=race.yellow?.section===si&&race.yellow.until>race.clock;
    if(yellow)target=Math.min(target,30);
    const ahead=traffic.filter(other=>other!==car&&other.distance>car.distance&&other.distance-car.distance<16).at(-1);
    if(ahead){
      const gap=ahead.distance-car.distance;
      if(!yellow&&segment.angle<.55&&car.speed>ahead.speed+1&&race.tick%8===0&&random(race)<(.12+car.skill/500+(car.mode==='push'?.10:0)))car.passingUntil=race.clock+3;
      if(yellow||(car.passingUntil||0)<race.clock)target=Math.min(target,ahead.speed+Math.max(0,gap-7)*.6);
    }
    let chosen=1,force=0;
    for(let g=1;g<=m.gears;g++){
      if(g<m.gears && rpmAt(m,car.speed,g)>m.shiftRpm)continue;
      const f=wheelForce(m,car.speed,g);
      if(f>force){force=f;chosen=g;}
    }
    car.gear=chosen;
    const traction=wetGrip*(m.drive==='AWD'?1.12:1)*(1+(segment.angle>.25?((values?.powerLock??35)-35)*.002:0));
    const load=m.mass+car.fuel*(m.electric?0:.32);
    const accel=clamp((force-m.drag*car.speed**2-m.rolling)/load,-3,spec.phys.base*traction)*(.92+car.skill/1100);
    car.speed=clamp(car.speed+(car.speed>target?-braking*.75:accel)*dt,0,90);
    if(car.fuel<=0)car.speed=Math.min(car.speed,12);
    const before=car.distance;car.distance+=car.speed*dt;
    car.wear=clamp(car.wear+car.speed*dt/track.length*9*tyres[car.tyre].wear*(car.mode==='push'?1.35:car.mode==='save'?.75:1),0,100);
    car.fuel=clamp(car.fuel-car.speed*dt/track.length*(car.mode==='push'?16.0:car.mode==='save'?11.5:13.5),0,100);
    car.condition=clamp(car.condition-car.speed*dt/track.length*.20*(car.player?1-race.reliability*.12:1),0,100);
    if(race.tick%40===0&&segment.angle>.15&&random(race)<(100-car.consistency)/6000*(car.mode==='push'?2:1)){
      car.speed*=.7;
      if(!race.qualifying&&!yellow){
        race.yellow={section:si,until:race.clock+6};
        race.log.unshift('Жёлтый флаг · '+car.name+' ошибается в повороте');
      }
    }
    const oldLap=Math.floor(Math.max(0,before)/track.length),newLap=Math.floor(Math.max(0,car.distance)/track.length);
    if(newLap>oldLap){
      const time=race.clock-car.lapStart;car.lapStart=race.clock;
      car.lastLap=time;if(!race.qualifying||newLap>1)car.best=car.best?Math.min(car.best,time):time;car.history.push({lap:newLap,time,wear:car.wear,fuel:car.fuel,tyre:car.tyre});
      if(car.pitRequested&&newLap<race.laps)beginPit(race,car,car.targetTyre);
      else if(!race.qualifying&&!car.player&&newLap<race.laps&&(
        car.wear>62 || car.fuel<(race.laps-newLap)*13.5 ||
        (race.wetness>.40&&car.tyre!=='wet'&&newLap<race.laps-1)
      ))beginPit(race,car,race.wetness>.35?'wet':'hard');
      if(car.distance>=race.laps*track.length){car.finish=race.clock;car.distance=race.laps*track.length;}
    }
  }
  const ordered=[...race.participants].sort((a,b)=>a.finish!==null&&b.finish!==null?a.finish-b.finish:a.finish!==null?-1:b.finish!==null?1:b.distance-a.distance);
  ordered.forEach((p,i)=>{
    if(p.player&&race.tick>1&&i+1!==p.position)race.log.unshift(p.name+' · позиция '+(i+1));
    p.position=i+1;
  });race.log=race.log.slice(0,12);
  race.finished=race.participants.every(p=>p.finish!==null)||race.clock>race.laps*420;
}
export function runRace(race,steps){for(let i=0;i<steps&&!race.finished;i++)stepRace(race);return race;}
export function qualifying(options){const race=createRace({...options,laps:2});race.qualifying=true;for(const p of race.participants)p.mode='push';runRace(race,9000);return [...race.participants].sort((a,b)=>(a.best??Infinity)-(b.best??Infinity)).map(p=>({id:p.id,name:p.name,time:p.best}));}
