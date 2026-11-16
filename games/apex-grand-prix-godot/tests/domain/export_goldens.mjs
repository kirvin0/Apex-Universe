// Lightweight source oracle: imports the browser's pure domain functions without building scenes.
import fs from 'node:fs/promises';
import {installCanvasDOM} from '../../../../tools/godot-assets/pipeline.mjs';
await installCanvasDOM();
const career = await import('../../../apex-grand-prix/src/career.js');
const tuning = await import('../../../apex-grand-prix/src/tuning.js');
const {CAR_SPECS} = await import('../../../apex-grand-prix/src/cars.js');
const leagues = await import('../../../apex-grand-prix/src/leagues.js');
const motorsport = await import('../../../apex-grand-prix/src/motorsport.js');
const programs = await import('../../../apex-grand-prix/src/career-programs.js');
const engineering = await import('../../../apex-grand-prix/src/engineering.js');
const {EngineeringBench,BENCH_MODES} = await import('../../../apex-grand-prix/src/engineering-bench.js');
const practice = await import('../../../apex-grand-prix/src/practice-engineering.js');
const clone = value => JSON.parse(JSON.stringify(value));
const fresh = () => { const profile=career.createCareer();career.ensureDailyContracts(profile);profile.daily.claimed=[...profile.daily.contractIds];return profile; };
const race = (extra={}) => ({carId:'aurora',mode:'circuit',trackId:'apex-park',position:1,participants:4,opponents:3,laps:2,difficulty:'easy',bestLapMs:65000,topSpeedKmh:185,offTrackSeconds:0,collisions:0,resets:0,driftSeconds:0,distanceKm:5,...extra});
const fixtures={version:1,date:new Date().toISOString(),quotes:[],races:[],tuning:[],daily:[],programs:[],migrations:[],advice:[]};
for(const input of [race(),race({mode:'drag',trackId:'drag-strip',participants:2,opponents:1,laps:1,difficulty:'insane',rewardScale:2.05,clean:true}),race({participants:1,opponents:0,laps:8,difficulty:'hard',position:1,clean:true}),race({participants:16,opponents:8,position:16,trackId:'port-aurora',laps:5,difficulty:'normal',rewardScale:1.9}),race({trackId:'sierra-alta',laps:3,difficulty:'hard',clean:true})])fixtures.quotes.push({input,expected:career.calculateRaceReward(input)});
let profile=fresh();
for(const input of [race({eventId:'club-sprint'}),race({eventId:'club-sprint'}),race({eventId:'drift-invitational',trackId:'sierra-alta',position:2,driftSeconds:0}),race({eventId:'drift-invitational',trackId:'sierra-alta',position:2,driftSeconds:20}),race({eventId:'drag-open-night',mode:'drag',trackId:'drag-strip',participants:2,opponents:1,laps:1,dragTimeMs:18000}),race({mode:'drag',trackId:'drag-strip',participants:2,opponents:1,dragTimeMs:17700,falseStart:true})]){
 const before=clone(profile),expected=career.recordCareerRace(profile,input);fixtures.races.push({input,before,expected,after:clone(profile)});
}
profile=fresh();profile.ownedCars=CAR_SPECS.map(car=>car.id);
for(const input of [race({carId:'aurora'}),race({carId:'veloce',trackId:'sierra-alta'}),race({carId:'nord',trackId:'port-aurora'}),race({carId:'aurora',participants:1,opponents:0,bestLapMs:64690}),race({carId:'aurora',bestLapMs:64670}),race({carId:'aurora',bestLapMs:64000})]){
 const before=clone(profile),expected=career.recordCareerRace(profile,input);fixtures.races.push({input,before,expected,after:clone(profile)});
}
for(const spec of CAR_SPECS){
 const setups=[tuning.factorySetup(spec)];const modified=tuning.preset(spec,setups[0],'acceleration');modified.installed={engine:3,tyres:3,brakes:3,aero:3};modified.components=Object.fromEntries(Object.keys(modified.components).map(key=>[key,spec.id==='volt'&&['induction','clutch'].includes(key)?0:2]));modified.values.coolingDuct=91;modified.values.fanDuty=43;setups.push(modified);
 for(const setup of setups){const tuned=career.tuneCarSpec(spec,setup.installed);fixtures.tuning.push({carId:spec.id,setup,forecast:tuning.forecast(tuned,setup),classification:leagues.vehicleClassification(tuned,setup),inspection:leagues.inspectLeagueEntry(tuned,setup,{...setup.installed,components:setup.components},career.CAREER_EVENTS[0])});}
}
for(const date of ['2026-11-16T12:00:00','2027-01-01T12:00:00','2024-02-29T12:00:00']){const profile=career.createCareer();career.ensureDailyContracts(profile,new Date(date));fixtures.daily.push({date:date.slice(0,10),expected:profile.daily});}
for(const id of programs.SPONSORS.map(s=>s.id))for(const cycle of [0,1,2,4,10]){const profile=fresh();profile.programs.activeSponsor=id;profile.programs.sponsors[id].cycle=cycle;profile.programs.sponsors[id].leagueId='gold';fixtures.programs.push({before:profile,id,expected:programs.sponsorProgress(profile,id)});}
for(const samples of [[],[{rpm:.5,throttle:.3,slip:0,brake:0,yaw:0}],Array.from({length:20},()=>({rpm:.999,throttle:1,slip:.4,brake:.6,yaw:.8}))]){const setup=tuning.factorySetup(CAR_SPECS[0]);setup.values.pressureF=24;fixtures.advice.push({record:{samples},setup,expected:tuning.engineer({samples},setup)});}
let saved=null;globalThis.localStorage={getItem:()=>JSON.stringify(saved),setItem:(_k,value)=>{saved=JSON.parse(value);}};
for(const version of [1,6,7,9,10]){saved=fresh();saved.version=version;saved.credits=4321;saved.xp=7654;saved.ownedCars=['aurora','nord'];saved.upgrades.aurora.engine=2;saved.workshop.aurora={active:tuning.factorySetup(CAR_SPECS[0]),saved:[]};const raw=clone(saved);fixtures.migrations.push({raw,expected:career.loadCareer()});}
await fs.writeFile(new URL('./goldens.json',import.meta.url),JSON.stringify(fixtures,null,2)+'\n');
console.log(`Generated ${fixtures.races.length} race, ${fixtures.tuning.length} tuning, ${fixtures.quotes.length} reward, ${fixtures.daily.length} daily, ${fixtures.programs.length} sponsor and ${fixtures.migrations.length} migration oracle cases.`);
const rigs={benches:[],replays:[],metrics:[]};
for(const id of ['aurora','volt']){
 const spec=CAR_SPECS.find(s=>s.id===id),setup=tuning.factorySetup(spec);
 for(const mode of BENCH_MODES){const bench=new EngineeringBench(spec,setup,{mode:mode.id,ambient:32});bench.step(mode.duration);rigs.benches.push({id,setup,mode:mode.id,ambient:32,frame:bench.frame(),peaks:bench.powerPeaks(),samples:[bench.samples[0],bench.samples[Math.floor(bench.samples.length/2)],bench.samples.at(-1)]});}
 const initial=engineering.createThermalState(spec),state=clone(initial),samples=[];
 for(let i=0;i<61;i++){const t=i/10,input={rpmFraction:.3+.6*i/60,throttle:.8,speedKmh:i*2,brake:i>45?.4:0,slip:.05,roadLoad:.2,ambient:25};if(i>0)engineering.stepThermal(state,spec,setup,input,.1);const sample={t,speed:input.speedKmh,...state};for(const[key,column]of Object.entries({rpmFraction:'thermalRpmFraction',throttle:'thermalThrottle',brake:'thermalBrake',slip:'thermalSlip',roadLoad:'thermalRoadLoad',speedKmh:'thermalSpeedKmh',ambient:'thermalAmbient'}))sample[column]=input[key];samples.push(sample);}
 const record={car:id,track:'apex-park',setup,initialThermal:initial,conditions:{ambient:25,mode:'circuit'},samples,time:6,focus:'engine'};
 rigs.replays.push({id,record,expected:practice.replayFactory(spec,record)});
 for(const focus of ['engine','gearing','suspension','chassis']){const sample={actualRpm:2500,powerFactor:.87,coolant:119,oil:130,gearbox:135,clutch:180,brakes:700,damperF:105,damperR:121,contactF:.89,contactR:.75,pressureF:29,pressureR:30,slip:.13,motor:132,inverter:91,gear:3};rigs.metrics.push({id,focus,sample,expected:practice.practiceMetrics(spec,sample,focus)});}
}
await fs.writeFile(new URL('./engineering-goldens.json',import.meta.url),JSON.stringify(rigs,null,2)+'\n');
console.log(`Generated ${rigs.benches.length} full-duration engineering rigs, ${rigs.replays.length} exact factory replays and ${rigs.metrics.length} focused sensor oracles.`);
