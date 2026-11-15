// Transition-only feedback for actual loss of race performance. The race clock keeps pauses
// from consuming the cooldown; hysteresis and stable recovery prevent threshold chatter.
const channels=[
  {key:'powerFactor',bit:1,label:'мощность привода снижена'},
  {key:'brakeFactor',bit:2,label:'эффективность тормозов снижена'},
  {key:'damperFactor',bit:4,label:'подвеска хуже держит контакт'},
];
export class ThermalAlerts {
  constructor(){this.recoverySince=[null,null,null];this.reset();}
  reset(){
    this.car=null;this.lastClock=0;this.activeMask=0;this.announcedMask=0;this.nextNotice=0;
    this.recoverySince.fill(null);
  }
  update(car,raceClockSeconds,raceState){
    if(!car||car.networkStock||!car.thermal){this.reset();return null;}
    if(raceState==='countdown'||raceState==='grid'){this.reset();return null;}
    const clock=Number.isFinite(raceClockSeconds)?Math.max(0,raceClockSeconds):0;
    if(this.car!==car||clock<this.lastClock-.001){this.reset();this.car=car;}
    this.lastClock=clock;
    if(raceState!=='racing')return null;
    let mask=0;
    for(let i=0;i<channels.length;i++){
      const {key,bit}=channels[i],raw=car.thermal[key],factor=Number.isFinite(raw)?raw:1;
      if(factor<.98||((this.activeMask&bit)&&factor<.995))mask|=bit;
      if(factor>=.995){
        if(this.recoverySince[i]===null)this.recoverySince[i]=clock;
        if(clock-this.recoverySince[i]>=3)this.announcedMask&=~bit;
      }else this.recoverySince[i]=null;
    }
    this.activeMask=mask;
    if(!(mask&~this.announcedMask)||clock<this.nextNotice)return null;
    this.announcedMask|=mask;this.nextNotice=clock+8;
    return {text:`Перегрев: ${channels.filter(channel=>mask&channel.bit).map(channel=>channel.label).join('; ')}. Снизь темп и дай узлам остыть.`,kind:'warn',ms:4200};
  }
}
