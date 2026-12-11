// Numeric oracle from the existing game; renderer calls are stubbed so this is
// a small deterministic simulation check, not a browser or full web test suite.
import fs from 'node:fs';
const noop=()=>{}, gradient={addColorStop:noop};
const ctx=new Proxy({createImageData:(w,h)=>({data:new Uint8ClampedArray(w*h*4)}),getImageData:(w,h)=>({data:new Uint8ClampedArray(w*h*4)}),createLinearGradient:()=>gradient,createRadialGradient:()=>gradient,measureText:()=>({width:20})},{get:(t,k)=>t[k]||noop});
globalThis.document={createElement:()=>({width:256,height:256,getContext:()=>ctx})};
globalThis.window={innerWidth:1280,innerHeight:720,devicePixelRatio:1};
Object.defineProperty(globalThis,'navigator',{value:{maxTouchPoints:0},configurable:true});
const THREE=await import('../../../../apex-grand-prix/vendor/three.module.js');
THREE.TextureLoader.prototype.load=function(){return new THREE.Texture();};
const {CAR_SPECS}=await import('../../../../apex-grand-prix/src/cars.js');
const {TrackData}=await import('../../../../apex-grand-prix/src/track.js');
const {Vehicle}=await import('../../../../apex-grand-prix/src/vehicle.js');
const {AIDriver}=await import('../../../../apex-grand-prix/src/ai.js');
const {factorySetup}=await import('../../../../apex-grand-prix/src/tuning.js');
function snapshot(v,tick){return {tick,x:v.pos.x,y:v.pos.y,z:v.pos.z,yaw:v.yaw,vx:v.vx,vz:v.vz,gear:v.gear,rpm:v.rpm,kapF:v.kapF,kapR:v.kapR,coolant:v.thermal.coolant,tyreTempF:v.tyreTemp[0],soc:v.electric?.soc??1,packC:v.electric?.packC??25,wing:v.wingAngle};}
function controls(tick){return {throttle:tick<240?1:tick<360?0:tick<480?.75:.4,brake:tick>=240&&tick<360?1:0,steer:tick>=360?.24:0,handbrake:tick>=420&&tick<435,reverse:false};}
const cases=[];
for(const spec of CAR_SPECS){
  const track=new TrackData({id:'drag-strip'});
  const car=new Vehicle({...spec,setup:factorySetup(spec)},track,{isPlayer:false});
  car.networkStock=true;
  const f=track.at(15);car.placeAt(f.x,f.z,Math.atan2(-f.tx,f.tz));
  const samples=[];
  for(let tick=0;tick<600;tick++){
    car.update(1/60,controls(tick));
    if((tick+1)%120===0)samples.push(snapshot(car,tick+1));
  }
  cases.push({car:spec.id,track:'drag-strip',startS:15,samples});
}
// Replay the same driver inputs in both tyre models; native rival tactics are tested separately.
const driverInputs = {};
for(const tier of ['easy','normal','hard','insane']){
  const spec=CAR_SPECS[0],track=new TrackData({id:'apex-park'});
  const car=new Vehicle({...spec,setup:factorySetup(spec)},track,{isPlayer:false});
  const f=track.at(50);car.placeAt(f.x,f.z,Math.atan2(-f.tx,f.tz));
  const stock=new Vehicle({...spec,setup:factorySetup(spec)},track,{isPlayer:false});
  stock.networkStock=true;
  stock.placeAt(f.x,f.z,Math.atan2(-f.tx,f.tz));
  const driver=new AIDriver(car,track,{tier,seed:2});
  driverInputs[tier] = [];
  const samples=[];
  for(let tick=0;tick<600;tick++){
    const input=driver.update(1/60,[car],{state:'racing',lightsOut:true,clock:(tick+1)/60});
    driverInputs[tier].push([input.throttle,input.brake,input.steer,Number(input.handbrake),Number(input.reverse)]);
    car.update(1/60,input);
    stock.update(1/60,input);
    if((tick+1)%120===0)samples.push(snapshot(stock,tick+1));
  }
  cases.push({car:spec.id,track:'apex-park',startS:50,tier,samples});
}
fs.writeFileSync(new URL('./reference.json',import.meta.url),JSON.stringify({mode:'legacy-network-stock',source:'games/apex-grand-prix/src/{vehicle,track,ai,engineering,electric-drive,active-aero}.js',cases},null,2)+'\n');
fs.writeFileSync(new URL('./driver-inputs.json',import.meta.url), JSON.stringify(driverInputs) + '\n');
console.log(`Generated ${cases.length} original-JS parity cases`);
