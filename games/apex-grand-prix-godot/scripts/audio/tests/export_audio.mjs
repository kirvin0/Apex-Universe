import fs from 'node:fs';
const {engineProfile,ENGINE_RECORDINGS}=await import('../../../../apex-grand-prix/src/audio-profiles.js');
const {audioSettings,mixLevel,AUDIO_BUSES,AUDIO_QUALITY,engineState}=await import('../../../../apex-grand-prix/src/audio-state.js');
const catalog=JSON.parse(fs.readFileSync(new URL('../../../data/catalog.json',import.meta.url)));
function wave(profile,exhaust){
  const real=new Float64Array(121),imag=new Float64Array(121);
  if(profile.electric)imag.set(exhaust?[0,1,.33,0,.18,.06]:[0,.8,.1,.48,.11,.15]);
  else{
    const count=profile.pulses.length,width=exhaust?.36+profile.sub*.28:.24+profile.grit*.28;
    for(let h=1;h<121;h++){
      const order=h/count,envelope=(1-Math.exp(-order*1.3))/(1+(order*width)**2);
      for(let i=0;i<count;i++){
        const delay=exhaust?(i%2)*profile.lope*.085:0,phase=2*Math.PI*order*(i+delay)+Math.atan(order*width),weight=profile.pulses[i]*envelope/count;
        real[h]+=weight*Math.cos(phase);imag[h]+=weight*Math.sin(phase);
      }
    }
  }
  const samples=new Float32Array(2048);let peak=0;
  for(let i=0;i<samples.length;i++){
    const phase=2*Math.PI*i/samples.length;let value=0;
    for(let h=1;h<121;h++)value+=real[h]*Math.cos(h*phase)+imag[h]*Math.sin(h*phase);
    samples[i]=value;peak=Math.max(peak,Math.abs(value));
  }
  for(let i=0;i<samples.length;i++)samples[i]/=peak||1;
  return Buffer.from(samples.buffer).toString('base64');
}
function clip(path,engine){
  const bytes=fs.readFileSync(new URL('../../../'+path,import.meta.url));let at=12,channels=1,rate=32000,bits=16,pcm;
  while(at+8<=bytes.length){const kind=bytes.toString('ascii',at,at+4),size=bytes.readUInt32LE(at+4);if(kind==='fmt '){channels=bytes.readUInt16LE(at+10);rate=bytes.readUInt32LE(at+12);bits=bytes.readUInt16LE(at+22);}if(kind==='data')pcm=bytes.subarray(at+8,at+8+size);at+=8+size+(size%2);}
  if(bits!==16||channels!==1)throw Error('Expected original mono PCM16 recording: '+path);
  const samples=new Float32Array(pcm.length/2);
  for(let i=0;i<samples.length;i++)samples[i]=pcm.readInt16LE(i*2)/32768;
  const fade=engine?Math.min(Math.floor(rate*.025),Math.floor(samples.length/4)):0;
  for(let i=0;i<fade;i++){const u=i/Math.max(1,fade-1);samples[samples.length-fade+i]=samples[samples.length-fade+i]*(1-u)+samples[i]*u;}
  if(engine){let energy=0,peak=0;for(const value of samples){energy+=value*value;peak=Math.max(peak,Math.abs(value));}const gain=Math.min(2.1,.13/Math.max(.001,Math.sqrt(energy/samples.length)),.88/Math.max(.001,peak));for(let i=0;i<samples.length;i++)samples[i]*=gain;}
  return {sample_rate:rate,frames:samples.length,loop_start:engine?fade:Math.floor(rate*.075),pcm:Buffer.from(samples.buffer).toString('base64')};
}
// The native Veloce model has a twin-turbo V6 and DCT.
const nativeProfiles={
  veloce: {layout:'twin-turbo-v6',gearbox:'dct',pulses:[1,.84,.97,.89,1,.82],lope:.47,pipeHz:620,pipeSweep:1320},
};
const profiles={},waves={},clips={},fixtures=[];
for(const spec of catalog.cars){
  const profile={...engineProfile(spec),...nativeProfiles[spec.id]};profiles[spec.id]=profile;waves[spec.id]={exhaust:wave(profile,true),intake:wave(profile,false)};
  const recording=ENGINE_RECORDINGS[spec.id];
  if(recording?.texture)clips[recording.texture]=clip(recording.texture,true);
  for(const key of ['power','coast']){
    for(const anchor of recording?.[key]??[])clips[anchor.file]=clip(anchor.file,true);
  }
  for(const rev of [0,.5,1]){
    const car={spec,powertrain:spec.powertrain,rpm:rev,throttle:.7,powerCut:1,drivenWheelSpeed:32,speed:30,shiftFlash:0};
    if(spec.id==='volt')car.electric={effort:.65,regenKw:0};
    fixtures.push({car:spec.id,rev,state:engineState(car,profile,{})});
  }
}
for(const name of ['scrub','slide'])clips['assets/audio/tyres/'+name+'.wav']=clip('assets/audio/tyres/'+name+'.wav',false);
const presets={};for(const name of ['standard','competitive','cinema']){presets[name]={};for(const key of Object.keys(AUDIO_BUSES))presets[name][key]=mixLevel(audioSettings({audioPreset:name}),key);}
const result={version:1,source_commit:catalog.source_commit,profiles,waves,clips,recordings:ENGINE_RECORDINGS,buses:AUDIO_BUSES,quality:AUDIO_QUALITY,presets,fixtures};
fs.writeFileSync(new URL('../../../data/audio.json',import.meta.url),JSON.stringify(result)+'\n');
console.log(`Exported ${Object.keys(profiles).length} original engine profiles, ${Object.keys(clips).length} original PCM clips, ${fixtures.length} control fixtures`);
