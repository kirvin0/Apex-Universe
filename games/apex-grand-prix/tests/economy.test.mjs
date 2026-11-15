import test from 'node:test';
import assert from 'node:assert/strict';
const noop=()=>{},ctx=new Proxy({createLinearGradient:()=>({addColorStop:noop}),createRadialGradient:()=>({addColorStop:noop})},{get:(t,k)=>t[k]||noop});
globalThis.document={createElement:()=>({getContext:()=>ctx})};globalThis.window={innerWidth:1280,innerHeight:720,devicePixelRatio:1};
Object.defineProperty(globalThis,'navigator',{value:{maxTouchPoints:0},configurable:true});
const c=await import('../src/career.js');
const {factorySetup}=await import('../src/tuning.js');
const {specById}=await import('../src/cars.js');
let stored=null;globalThis.localStorage={getItem:()=>stored,setItem:(key,value)=>{stored=value;}};
const result={carId:'aurora',trackId:'apex-park',mode:'circuit',position:2,participants:4,opponents:3,laps:2,difficulty:'easy',offTrackSeconds:0,collisions:0,resets:0,bestLapMs:80000};

test('the first car and pilot curve have reachable entry gates',()=>{
  const car=c.CAR_CATALOG.find(x=>x.id==='veloce');
  assert.equal(car.price,4500);assert.equal(car.level,3);assert.equal(c.xpForLevel(3),760);
  assert.ok(c.CAREER_EVENTS.filter(x=>x.leagueId==='rookie').every(x=>x.unlockLevel===1));
});

test('real v8 saves migrate without losing balances, cars, parts, records or league access',()=>{
  const old=c.createCareer();old.version=8;delete old.programs;
  Object.assign(old,{credits:12345,xp:7654,races:20,wins:10,podiums:15,ownedCars:['aurora','nord']});
  old.upgrades.nord.tyres=2;old.mastery.aurora={xp:500,races:8,wins:4,bestLapMs:70000,claimedMilestones:[2]};
  const setup=factorySetup(specById('nord'));setup.values.brakeBias=61;
  old.workshop.nord={active:setup,saved:[{name:'Горный',trackId:'sierra-alta',setup,updatedAt:1000}]};
  old.dragRecords.aurora=12500;old.leagueProgress.unlockedLeague='silver';
  stored=JSON.stringify(old);const loaded=c.loadCareer();
  assert.equal(c.CAREER_VERSION,10);assert.equal(loaded.version,10);
  for(const key of ['credits','xp','races','wins','podiums'])assert.equal(loaded[key],old[key]);
  assert.deepEqual(loaded.ownedCars,old.ownedCars);assert.equal(loaded.upgrades.nord.tyres,2);
  assert.equal(loaded.workshop.nord.active.values.brakeBias,61);assert.equal(loaded.workshop.nord.saved[0].name,'Горный');
  assert.equal(loaded.mastery.aurora.bestLapMs,70000);assert.deepEqual(loaded.mastery.aurora.claimedMilestones,[2]);
  assert.equal(loaded.leagueProgress.unlockedLeague,'silver');assert.equal(loaded.dragRecords.aurora,12500);
  assert.deepEqual(loaded.programs.venues['apex-park'].records,{},'unknown old lap provenance must not be guessed');
  assert.equal(loaded.programs.venues['drag-strip'].records.aurora.bestDragMs,12500,'old drag records have known venue provenance');
  assert.equal(loaded.programs.venues['drag-strip'].records.aurora.rewardedDragMs,12500,'migration must not pay the same record again');
  c.recordCareerRace(loaded,{...result,mode:'drag',trackId:'drag-strip',dragTimeMs:15000});
  assert.equal(loaded.programs.venues['drag-strip'].records.aurora.bestDragMs,12500);
});

test('personal records belong to the actual venue and small gains accumulate toward a paid record',()=>{
  const profile=c.createCareer();
  c.recordCareerRace(profile,{...result,bestLapMs:70000});
  const mountain=c.recordCareerRace(profile,{...result,trackId:'sierra-alta',bestLapMs:110000});
  assert.equal(mountain.newPersonalBest,true,'a longer mountain lap is its own first record');
  c.recordCareerRace(profile,{...result,bestLapMs:69900});
  const gradual=c.recordCareerRace(profile,{...result,bestLapMs:69600});
  assert.equal(gradual.recordBonusCredits,100,'cumulative improvement is compared to the last paid baseline');
  const tiny=c.recordCareerRace(profile,{...result,bestLapMs:69599});
  assert.equal(tiny.newPersonalBest,true);assert.equal(tiny.recordBonusCredits,0);
});

test('solo finishes keep normal rewards but never count competitive wins, podiums or programs',()=>{
  const profile=c.createCareer();const reward=c.recordCareerRace(profile,{...result,position:1,participants:1,opponents:0});
  assert.ok(reward.credits>0);assert.equal(profile.races,1);assert.equal(profile.wins,0);assert.equal(profile.podiums,0);
  assert.equal(profile.programs.stats.finishes,0);
});

test('incomplete results cannot mint wins and extreme inputs never create infinite money',()=>{
  const profile=c.createCareer();const before=JSON.stringify(profile);
  assert.equal(c.recordCareerRace(profile,{carId:'aurora'}),null);assert.equal(JSON.stringify(profile),before);
  const quote=c.calculateRaceReward({...result,rewardScale:1e12});
  assert.ok(Number.isFinite(quote.credits)&&quote.credits<10000);
  const finite=c.calculateRaceReward({...result,rewardScale:Infinity});assert.ok(Number.isFinite(finite.xp));
  assert.ok(Number.isFinite(c.calculateRaceReward({...result,difficulty:'toString'}).credits));
  const unknownClean=c.recordCareerRace(c.createCareer(),{...result,offTrackSeconds:null,collisions:null,resets:null});
  assert.equal(unknownClean.clean,false,'unknown telemetry is not evidence of a clean race');
  stored=JSON.stringify({...c.createCareer(),credits:'Infinity',xp:'Infinity'});
  const loaded=c.loadCareer();assert.equal(loaded.credits,0);assert.equal(loaded.xp,0);
});

test('mode payout rates are comparable under explicit 205s circuit / 30s drag cycle assumptions',()=>{
  const circuit=c.calculateRaceReward({...result,position:1,rewardScale:.9,clean:true});
  const drag=c.calculateRaceReward({...result,mode:'drag',trackId:'drag-strip',position:1,opponents:1,rewardScale:1.08,clean:true});
  const ratio=(drag.xp/30)/(circuit.xp/205);
  assert.ok(ratio>=.35&&ratio<=1.4,`drag XP per modeled minute should not dominate: ${ratio}`);
});

test('a sixteen-driver field retains distinct late-position quotes and finish payouts',()=>{
  const common={...result,laps:3,participants:16,opponents:8,difficulty:'normal'};
  const ninth=c.calculateRaceReward({...common,position:9});
  const tenth=c.calculateRaceReward({...common,position:10});
  const last=c.calculateRaceReward({...common,position:16});
  assert.ok(ninth.credits>tenth.credits&&tenth.credits>last.credits);
  const paid=c.recordCareerRace(c.createCareer(),{...common,position:16,offTrackSeconds:30,bestLapMs:0});
  assert.equal(paid.raceCredits,last.credits);
});
