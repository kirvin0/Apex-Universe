import fs from 'node:fs/promises';
import {execFileSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';

const noop=()=>{},gradient={addColorStop:noop};
const context=new Proxy({createImageData:(w,h)=>({data:new Uint8ClampedArray(w*h*4)}),createLinearGradient:()=>gradient,createRadialGradient:()=>gradient,measureText:()=>({width:20})},{get:(target,key)=>target[key]||noop});
globalThis.document={createElement:()=>({getContext:()=>context})};
globalThis.window={innerWidth:1920,innerHeight:1080,devicePixelRatio:1};
Object.defineProperty(globalThis,'navigator',{value:{maxTouchPoints:0},configurable:true});
const THREE=await import('../../games/apex-grand-prix/vendor/three.module.js');
THREE.TextureLoader.prototype.load=()=>new THREE.Texture();
const [{CAR_SPECS},{TRACKS,TrackData},career,tuning,engineering,programs,motorsport,leagues,{getCockpitLayout}]=await Promise.all([
 import('../../games/apex-grand-prix/src/cars.js'),import('../../games/apex-grand-prix/src/track.js'),
 import('../../games/apex-grand-prix/src/career.js'),import('../../games/apex-grand-prix/src/tuning.js'),
 import('../../games/apex-grand-prix/src/engineering.js'),import('../../games/apex-grand-prix/src/career-programs.js'),
 import('../../games/apex-grand-prix/src/motorsport.js'),import('../../games/apex-grand-prix/src/leagues.js'),
 import('../../games/apex-grand-prix/src/cockpit-layout.js')]);
const constants=module=>Object.fromEntries(Object.entries(module).filter(([,value])=>typeof value!=='function'));
const nativeLeagueNames={rookie:'Лига новичков',bronze:'Бронзовая лига',silver:'Серебряная лига',gold:'Золотая лига','apex-elite':'Бриллиантовая лига'};
const nativeCareer=constants(career);
nativeCareer.LEAGUES=nativeCareer.LEAGUES.map(league=>({...league,name:nativeLeagueNames[league.id]??league.name}));
// Localize display names from the archived web catalog while keeping save IDs intact.
const replacer=(_,value)=>typeof value==='string'?value.replace(/\b(?:APEX|Apex)\b/g,'MOTERRAIN'):ArrayBuffer.isView(value)?Array.from(value,n=>Number.isFinite(n)?n:1e9):typeof value==='number'&&!Number.isFinite(value)?1e9:value;
const catalog={version:1,source_commit:execFileSync('git',['rev-parse','HEAD'],{encoding:'utf8'}).trim(),cars:CAR_SPECS.map(spec=>{
 const setup=tuning.factorySetup(spec);
 return {...spec,setup,schema:tuning.parameterSchema(spec),hardware:tuning.hardware(spec),powertrain:tuning.drivetrain(spec,setup),forecast:tuning.forecast(spec,setup),thermal:engineering.createThermalState(spec),engineering:engineering.engineeringProfile(spec),cockpit:getCockpitLayout(spec),components:Object.fromEntries(engineering.COMPONENT_CATEGORIES.map(c=>[c.id,engineering.componentOptions(spec,c.id)])),upgradeCosts:Object.fromEntries(career.UPGRADE_PARTS.map(part=>[part.id,[0,1,2].map(level=>career.upgradeCost(part,level,spec.id))]))};
}),tracks:TRACKS.map(info=>({...info,...new TrackData(info)})),career:nativeCareer,programs:constants(programs),regulations:motorsport.REGULATIONS,technical_classes:leagues.TECHNICAL_CLASSES,component_categories:engineering.COMPONENT_CATEGORIES,compounds:tuning.COMPOUNDS,default_profile:career.createCareer()};
const target=new URL('../../games/apex-grand-prix-godot/data/catalog.json',import.meta.url);
await fs.mkdir(new URL('.',target),{recursive:true});
await fs.writeFile(target,JSON.stringify(catalog,replacer));
console.log(`Exported ${catalog.cars.length} cars, ${catalog.tracks.length} tracks, ${catalog.career.CAREER_EVENTS.length} events to ${fileURLToPath(target)}`);
const rewardInputs=[];
for(const mode of ['circuit','drag'])for(const position of [1,4,8])for(const clean of [false,true])rewardInputs.push({mode,position,participants:8,opponents:7,laps:3,trackId:'apex-park',difficulty:'normal',clean});
rewardInputs.push({mode:'circuit',position:1,participants:1,opponents:0,laps:2,trackId:'sierra-alta',difficulty:'hard',clean:true});
const initial=career.createCareer();career.ensureDailyContracts(initial);
const sequence=[];
for(const [index,position] of [1,1,2,1].entries()){
 const input={mode:'circuit',carId:'aurora',trackId:'apex-park',eventId:'club-sprint',position,participants:4,opponents:3,laps:2,difficulty:'easy',offTrackSeconds:0,collisions:0,resets:0,bestLapMs:65000-index*100,distanceKm:5.312,topSpeedKmh:160,totalTimeMs:140000};
 career.recordEventStart(initial,'club-sprint');
 const reward=career.recordCareerRace(initial,input);
 sequence.push({input,reward,profile:structuredClone(initial)});
}
const fixtures={rewards:rewardInputs.map(input=>({input,expected:career.calculateRaceReward(input)})),sequence,tuning:catalog.cars.map(car=>({id:car.id,factory:car.forecast,preset:tuning.preset(car,car.setup,'grip','apex-park')}))};
await fs.writeFile(new URL('../../games/apex-grand-prix-godot/data/source-fixtures.json',import.meta.url),JSON.stringify(fixtures,replacer));
