import {drivetrain,rpmAt} from './tuning.js';

const profiles={
 aurora:[4,.85],veloce:[6,.9],nord:[4,.78],kerbside:[4,1.15],tempest:[8,.95],
 pinnacle:[12,1.1],cinder:[8,.72],volt:[0,0],stratos:[6,1.2],'apex-gt':[6,1.28]
};
let audio, engine, exhaust, gain, powertrain, spec;
export function updateEngine(race, unlock=false) {
  const Audio=globalThis.AudioContext??globalThis.webkitAudioContext;
  if(!Audio||!race||(!audio&&!unlock))return;
  if(!audio){
    audio=new Audio();
    gain=audio.createGain();
    gain.gain.value=0;
    gain.connect(audio.destination);
    engine=audio.createOscillator();
    exhaust=audio.createOscillator();
    engine.type='triangle';
    exhaust.type='sine';
    engine.connect(gain);
    exhaust.connect(gain);
    engine.start();
    exhaust.start();
  }
  if(unlock)audio.resume().catch(()=>{});
  const car=race.participants.find(p=>p.player);
  if(!car)return;
  if(spec!==car.spec){spec=car.spec;powertrain=drivetrain(spec,car.setup??undefined);}
  const rpm=Math.max(powertrain.idle,rpmAt(powertrain,car.speed,car.gear));
  const time=audio.currentTime;
  const [cylinders,tone]=profiles[car.spec.id]??[4,1];
  const pulse=cylinders?rpm*cylinders/120:30+rpm/16;
  engine.frequency.setTargetAtTime(Math.min(960,pulse*(tone||1)),time,.05);
  exhaust.frequency.setTargetAtTime(Math.max(22,pulse*(cylinders?.48:.25)),time,.07);
  const drive=car.mode==='push'?1.2:car.mode==='save'?.8:1;
  gain.gain.setTargetAtTime(car.finish!=null?0:car.pit?.004:(.012+Math.min(.013,car.speed*.00025))*drive,time,.08);
}
export function muteEngine(){
  if(gain)gain.gain.setTargetAtTime(0,audio.currentTime,.04);
}
