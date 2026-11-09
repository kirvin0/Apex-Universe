// A light force model shared by race and qualifying. SI units: m, s, m/s, N.
// Setup changes act on contact, load transfer, drag, wheel torque or service life.
import {COMPOUNDS,drivetrain,factorySetup,wheelForce} from './tuning.js';
import {adaptiveWingAngle,wingDragFactor} from './active-aero.js';
export const clamp=(value,min,max)=>Math.max(min,Math.min(max,value));
const finite=(value,fallback)=>Number.isFinite(value)?value:fallback;
export const modeName=value=>({eco:'save',safe:'save',balanced:'normal',attack:'push'}[value]??(['save','normal','push'].includes(value)?value:'normal'));
export const MODES={save:{pace:.955,wear:.72,fuel:.84,errors:.65,load:.88},normal:{pace:1,wear:1,fuel:1,errors:1,load:1},push:{pace:1.032,wear:1.40,fuel:1.16,errors:1.75,load:1.19}};
export const POWER={save:{torque:.82,fuel:.79,wear:.87},normal:{torque:1,fuel:1,wear:1},push:{torque:1.075,fuel:1.15,wear:1.18}};
const motors=new WeakMap();
export function motorFor(car){
 if(!motors.has(car))motors.set(car,drivetrain(car.spec,car.setup??factorySetup(car.spec)));
 return motors.get(car);
}
export function driverStat(car,key){
 const legacy=key==='concentration'?car.consistency:car.skill;
 let result=finite(car.stats?.[key],finite(legacy,65));
 if(key==='pace'||key==='qualifying')result+=finite(car.paceModifier,car.adaptation==null?0:-(100-car.adaptation)*.03);
 if(key==='concentration')result+=finite(car.concentrationModifier,0);
 return clamp(result,0,100);
}
export function compoundGrip(compound,wetness){
 const tyre=COMPOUNDS[compound]??COMPOUNDS.sport;
 if(compound==='wet')return tyre.grip*(1+wetness*.24);
 const sensitivity=compound==='road'?.36:compound==='sport'?.48:.55;
 return tyre.grip*(1-wetness*sensitivity);
}
function contact(values,segment){
 const roughness=clamp(finite(segment.roughness,.18),.08,.65);
 const ride=(values.rideF+values.rideR)/2,spring=(values.springF+values.springR)/2,arb=(values.arbF+values.arbR)/2;
 const roll=Math.max(0,70-spring)*.0007+Math.max(0,spring-75)*roughness*.002;
 const bottoming=Math.max(0,96-ride)*roughness*.004;
 const dampers=(Math.abs(values.bumpF-4)+Math.abs(values.bumpR-4))*roughness*.008+
  (Math.abs(values.reboundF-6)+Math.abs(values.reboundR-6))*roughness*.006;
 const bars=Math.abs(arb-25)*roughness*.0018+Math.abs(values.arbF-values.arbR)*.0008;
 const balance=Math.abs(values.springF-values.springR)*.00065;
 const pressure=(Math.abs(values.pressureF-28)+Math.abs(values.pressureR-28))*.003;
 const camber=(Math.abs(values.camberF+2)+Math.abs(values.camberR+1.7))*.009;
 const geometry=(ride-100)*.0005-(values.toeR-.05)*.012+(values.toeF-.05)*.010;
 return {factor:clamp(1-roll-bottoming-dampers-bars-balance-pressure-camber-geometry,.65,1.06),roughness,
  braking:clamp(1-(Math.abs(values.camberF)+Math.abs(values.camberR))*.006,.9,1),
  wear:1+pressure*3+(Math.abs(values.toeF)+Math.abs(values.toeR))*.22+bottoming+bars+dampers};
}
function gripAt(car,race,segment,wear,angle,values){
 const c=contact(values,segment),speed=car.speed;
 const wing=car.spec.phys.down??0;
 const massRatio=(car.spec.stockPhys?.mass??car.spec.phys.mass)/car.spec.phys.mass;
 const rake=clamp(1+(values.rideR-values.rideF)*.0015,.92,1.10);
 const wingScale=values.wing==null?1:.55+angle*.045;
 const load=clamp(wing*speed*speed*wingScale*rake*massRatio,0,1.4);
 const desiredFront=motorFor(car).drive==='AWD'?46:motorFor(car).drive==='FWD'?47:43;
 const aeroBalance=1-Math.abs((values.aeroBalance??45)-desiredFront)*.0025*clamp(load*3,0,1);
 // A usable first stint followed by a wear cliff: a fresh slick keeps its one-lap advantage.
 const degradation=clamp(1-wear*.0010-Math.max(0,wear-35)*.002-Math.max(0,wear-70)*.007,.45,1);
 const wetDriver=1-race.wetness*(100-driverStat(car,'wetWeather'))*.0017;
 const condition=.55+.45*car.condition/100;
 const base=car.spec.phys.grip*2.3*compoundGrip(car.tyre,race.wetness)*c.factor*degradation*condition*wetDriver;
 return {lateral:clamp(base*(1+load)*aeroBalance,1.2,38),base,c,load};
}
export function physicsStep(car,race,segment,next,remaining,dt){
 const motor=motorFor(car),values=car.setup.values;
 const mode=MODES[modeName(car.mode)],power=POWER[modeName(car.powerMode)];
 const pace=driverStat(car,race.qualifying?'qualifying':'pace');
 const utilization=(.875+pace*.00115)*mode.pace;
 const angle=car.spec.activeAero?adaptiveWingAngle(values.wing??10,values.wingTravel??100,car.wingAngle??values.wing??10,
  car.speed,segment.angle,car.speed>35&&next.angle>segment.angle?.8:0,dt):(values.wing??10);
 car.wingAngle=angle;
 let chosen=1,force=0;
 for(let gear=1;gear<=motor.gears;gear++){
  // Shift points remain causal; a late shift can hit the real torque limiter.
  const rpm=Math.abs(car.speed)*60/(2*Math.PI*motor.radius)*motor.ratios[gear-1]*motor.final;
  if(gear<motor.gears&&rpm>motor.shiftRpm)continue;
  const candidate=wheelForce(motor,car.speed,gear);
  if(candidate>force){force=candidate;chosen=gear;}
 }
 car.gear=chosen;
 force*=power.torque;
 const mass=motor.mass+car.fuel*(motor.electric?0:.32);
 const drag=motor.drag*(wingDragFactor(angle)/wingDragFactor(values.wing??10));
 const slope=mass*9.81*finite(segment.grade,0);
 const calculate=wear=>{
  const grip=gripAt(car,race,segment,wear,angle,values);
  const coast=1-Math.abs(values.coastLock-20)*.0009;
  const powerTurn=1-Math.max(0,values.powerLock-35)*.0009;
  const limit=section=>Math.sqrt(grip.lateral*coast*powerTurn/Math.max(.0003,section.curvature))*utilization;
  const optimalBias=motor.drive==='FWD'?64:motor.drive==='AWD'?61:59;
  const balance=clamp(1-Math.abs(values.brakeBias-optimalBias)*.008,.7,1);
  const braking=Math.max(.8,Math.min(car.spec.phys.brake*((car.spec.stockPhys?.mass??car.spec.phys.mass)/car.spec.phys.mass)*values.brakeForce/100,grip.lateral)*balance*grip.c.braking);
  const approach=Math.sqrt(Math.max(0,limit(next)**2+2*braking*.78*Math.max(0,remaining-6)));
  const target=Math.min(95,limit(segment),approach);
  const lateralUse=clamp(car.speed**2*segment.curvature/Math.max(grip.lateral,1),0,.98);
  const axle=motor.drive==='AWD'?1-Math.abs((values.frontSplit??50)-44)*.003:motor.drive==='FWD'?.66:.72;
  const locking=.86+values.powerLock*.0025;
  const available=mass*grip.lateral*Math.sqrt(Math.max(.12,1-lateralUse*lateralUse*.88))*axle*locking;
  const slip=clamp(force/Math.max(available,1)-1,0,3);
  const tc=clamp(values.tc,0,1);
  const delivered=force<=available?force:available*(1-slip*.14*(1-tc))*(1-tc*.018);
  const acceleration=clamp((delivered-drag*car.speed**2-motor.rolling-slope)/mass,-4,car.spec.phys.base*1.35);
  const speed=car.speed>target?Math.max(target,car.speed-braking*.78*dt):Math.min(target,Math.max(0,car.speed+acceleration*dt));
  return {speed,slip,braking,target,grip};
 };
 const fresh=calculate(0),actual=car.wear===0?fresh:calculate(car.wear);
 const wetWear=car.tyre==='wet'?1.65-race.wetness:1;
 const management=1.18-driverStat(car,'tyreManagement')*.0038;
 // All compounds use the same wear units as the workshop: wear fraction per metre.
 const wearRate=COMPOUNDS[car.tyre].wear*100*1.6*mode.wear*power.wear*management*wetWear*
  actual.grip.c.wear*(1+actual.slip*.20*(1-values.tc));
 const fuelPerLap=13.5*mode.fuel*power.fuel*(motor.electric?.93:1)/Math.max(1,car.spec.managementEffects?.transmissionEfficiency??1);
 const reliability=clamp(car.player?race.reliability:car.reliability??0,0,6);
 const conditionPerLap=.72*mode.load*power.wear*(1-reliability*.12);
 return {speed:actual.speed,freshSpeed:fresh.speed,slip:actual.slip,braking:actual.braking,wearRate,fuelPerLap,conditionPerLap,
  errorRate:(100-driverStat(car,'concentration'))/100*.010*mode.errors*(1+race.wetness*.5+Math.max(0,car.wear-60)*.006)};
}
