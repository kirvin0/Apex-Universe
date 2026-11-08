const noop=()=>{},gradient={addColorStop:noop};
const ctx=new Proxy({createImageData(w,h){return {data:new Uint8ClampedArray(w*h*4)}},getImageData(w,h){return {data:new Uint8ClampedArray(w*h*4)}},createLinearGradient:()=>gradient,createRadialGradient:()=>gradient,measureText:()=>({width:20})},{get:(t,k)=>k in t?t[k]:noop,set:(t,k,v)=>(t[k]=v,true)});
globalThis.document={createElement:()=>({width:256,height:256,getContext:()=>ctx})};globalThis.window={innerWidth:1280,innerHeight:720,devicePixelRatio:1};Object.defineProperty(globalThis,'navigator',{value:{maxTouchPoints:0},configurable:true});
const THREE=await import('../vendor/three.module.js');THREE.TextureLoader.prototype.load=function(){return new THREE.Texture();};
const {CAR_SPECS,buildCarModel}=await import('../src/cars.js'),{setArtQuality,updateCockpitDisplay}=await import('../src/carart.js');
const {TrackData}=await import('../src/track.js'),{Vehicle}=await import('../src/vehicle.js');

const assert=(await import('node:assert/strict')).default;
const {factorySetup,hardware,validateSetup,drivetrain,rpmAt,speedAt,wheelForce,forecast,preset,encodeSetup,decodeSetup,parameterSchema}=await import('../src/tuning.js');
const {inspect,REGULATIONS,eventRegulation,qualifyingGrid,Telemetry}=await import('../src/motorsport.js');
const {createCareer,loadCareer,saveCareer,CAREER_KEY,tuneCarSpec,upgradeCost,UPGRADE_PARTS,CAREER_VERSION,LEAGUES,CAREER_EVENTS,recordCareerRace,leaguePointsForPosition,leaguePromotionProgress}=await import('../src/career.js');
const {TECHNICAL_CLASSES,technicalClass,vehicleClassification,inspectLeagueEntry,eligibleRoster}=await import('../src/leagues.js');
const {DIFFICULTY}=await import('../src/ai.js');
const {Race}=await import('../src/game.js');
const {Menu}=await import('../src/menu.js');
const {parcSignature}=await import('../src/workshop.js');
const storage=new Map();globalThis.localStorage={getItem:k=>storage.get(k)||null,setItem:(k,v)=>storage.set(k,v)};
const allParts={engine:3,tyres:3,brakes:3,aero:3};
for(const spec of CAR_SPECS){
  const s=factorySetup(spec),m=drivetrain(spec,s),short=preset(spec,s,'acceleration'),ms=drivetrain(spec,short);
  assert.equal(validateSetup(spec,s,{}).errors.length,0,spec.id+' factory valid');
  assert.equal(m.ratios.length,hardware(spec).gears);
  assert(rpmAt(ms,10,1)>rpmAt(m,10,1));
  assert(speedAt(ms,m.redline,1)<speedAt(m,m.redline,1));
  assert(wheelForce(ms,2,1)>wheelForce(m,2,1));
  assert(Math.abs(speedAt(m,rpmAt(m,20,1),1)-20)<1e-8);
  assert(Math.abs(forecast(spec,s).topKmh-spec.phys.top*3.6)<6,spec.id+' calibrated top');
  if(spec.id==='volt'){assert.equal(m.gears,1);assert(!parameterSchema(spec).some(p=>p.key==='gear1'));}
  const invalid=structuredClone(s);invalid.values.finalDrive=Infinity;assert(validateSetup(spec,invalid,{}).errors.length);
  invalid.values.finalDrive=-99;assert(validateSetup(spec,invalid,{}).errors.length);
  invalid.values.finalDrive=m.final;invalid.installed.engine=3;assert(validateSetup(spec,invalid,{}).errors.length);
  const full=structuredClone(s);full.installed=allParts;
  assert.deepEqual(decodeSetup(encodeSetup('Setup','sierra-alta',full),spec,allParts).setup,full);
  assert.throws(()=>decodeSetup(encodeSetup('Setup','sierra-alta',full),spec,{}));
  const forged=structuredClone(s);forged.carId='wrong';assert(validateSetup(spec,forged,allParts).errors.length);
  const tuned=tuneCarSpec(spec,allParts);assert(forecast(tuned,full).powerKw>forecast(spec,s).powerKw*1.15);
  console.log('PASS drivetrain / ratios / force / limits / import: '+spec.id);
}
setArtQuality('high',false,false);
const modelMetrics=[];
for(const car of CAR_SPECS){
  const details=[];
  for(const detail of ['full','reduced']){
    const model=buildCarModel(car,1,{detail});let meshes=0,vertices=0,triangles=0;
    model.traverse(node=>{
      if(!node.isMesh||!node.geometry?.attributes?.position)return;
      meshes++;
      const position=node.geometry.attributes.position;vertices+=position.count;
      triangles+=node.geometry.index?node.geometry.index.count/3:position.count/3;
      for(const attribute of Object.values(node.geometry.attributes)){
        for(let i=0;i<attribute.array.length;i++)assert(Number.isFinite(attribute.array[i]),car.id+' '+detail+' geometry contains a non-finite vertex attribute');
      }
      for(const value of [...node.position.toArray(),node.rotation.x,node.rotation.y,node.rotation.z,...node.scale.toArray()])assert(Number.isFinite(value),car.id+' '+detail+' transform is finite');
    });
    assert(meshes>0&&vertices>0&&triangles>0,car.id+' '+detail+' model geometry exists');
    details.push({detail,meshes,vertices,triangles});
  }
  if(car.id==='pinnacle')assert(details[1].triangles<=details[0].triangles,'Pinnacle reduced LOD does not exceed full detail');
  modelMetrics.push({id:car.id,full:details[0],reduced:details[1]});
}
console.log('PASS all ten car models build full/reduced geometry with finite attributes; '+JSON.stringify(modelMetrics));
const spec=CAR_SPECS[0],base=factorySetup(spec),profile=createCareer();
profile.credits=12345;profile.xp=7654;profile.races=8;profile.wins=4;profile.podiums=5;profile.ownedCars=['aurora','nord'];profile.upgrades.aurora.engine=2;
profile.version=4;saveCareer(profile);const migrated=loadCareer();assert.equal(migrated.version,CAREER_VERSION);assert.equal(migrated.credits,900);assert.equal(migrated.xp,0);assert.equal(migrated.races,0);assert.equal(migrated.wins,0);assert.equal(migrated.podiums,0);assert.deepEqual(migrated.ownedCars,['aurora']);assert.equal(migrated.upgrades.aurora.engine,0);assert.equal(migrated.leagueProgress.unlockedLeague,'rookie');
migrated.workshop.aurora={active:base,saved:[{name:'Test',trackId:'sierra-alta',setup:base}]};assert(saveCareer(migrated));const restored=loadCareer();assert.deepEqual(restored.workshop.aurora.active,base);assert.equal(restored.workshop.aurora.saved[0].name,'Test');
const latestLegacy=createCareer();latestLegacy.credits=6400;latestLegacy.version=6;saveCareer(latestLegacy);const seasonReset=loadCareer();assert.equal(seasonReset.credits,900,'version 6 saves reset to the fresh-season balance');assert.equal(seasonReset.leagueProgress.unlockedLeague,'rookie');assert.deepEqual(seasonReset.ownedCars,['aurora']);
const oldLeagueSave=createCareer();oldLeagueSave.version=7;oldLeagueSave.credits=4321;oldLeagueSave.wins=40;oldLeagueSave.podiums=50;oldLeagueSave.eventStats['club-sprint']={starts:1,wins:1,bestPosition:1};oldLeagueSave.leagueProgress.ratingByLeague.rookie=27;oldLeagueSave.leagueProgress.championshipPointsByLeague.rookie=25;oldLeagueSave.leagueProgress.podiumsByLeague.rookie=1;oldLeagueSave.leagueProgress.bestEventPoints['club-sprint']=25;oldLeagueSave.leagueProgress.bestEventRatingPoints['club-sprint']=27;oldLeagueSave.leagueProgress.bestPositionByEvent['club-sprint']=1;saveCareer(oldLeagueSave);const rebalancedSave=loadCareer();assert.equal(rebalancedSave.version,CAREER_VERSION);assert.equal(rebalancedSave.credits,4321,'rebalancing keeps credits');assert.equal(rebalancedSave.wins,40,'rebalancing keeps career records');assert.equal(rebalancedSave.leagueProgress.bestEventPoints['club-sprint'],16);assert.equal(rebalancedSave.leagueProgress.bestEventRatingPoints['club-sprint'],17);assert.equal(rebalancedSave.leagueProgress.ratingByLeague.rookie,17);assert.equal(rebalancedSave.leagueProgress.unlockedLeague,'rookie','lifetime wins cannot bypass the new league requirements');
assert(inspect(spec,base,{},REGULATIONS.club).ok);const illegal=structuredClone(base);illegal.values.rideF=65;assert(!inspect(spec,illegal,{},REGULATIONS.club).ok);
illegal.values.rideF=100;illegal.installed.engine=3;assert(!inspect(tuneCarSpec(spec,illegal.installed),illegal,allParts,REGULATIONS.club).ok);
assert.deepEqual(qualifyingGrid([{nid:1,validBest:65000},{nid:2,validBest:62000},{nid:3,validBest:0}]).map(x=>x.nid),[2,1,3]);
assert.equal(qualifyingGrid([{nid:1,validBest:0},{nid:2,validBest:0}])[0].nid,1);
const tyre=structuredClone(base);tyre.values.pressureF=29;assert.equal(parcSignature('aurora','apex-park',base),parcSignature('aurora','apex-park',tyre));tyre.values.finalDrive*=1.1;assert.notEqual(parcSignature('aurora','apex-park',base),parcSignature('aurora','apex-park',tyre));
console.log('PASS pre-season career migration resets progression; current saves persist; named setups roundtrip; deterministic inspection; qualifying sort; parc ferme categories');

assert.deepEqual(LEAGUES.map(league=>league.id),['rookie','bronze','silver','gold','apex-elite']);
assert.equal(CAREER_EVENTS.length,15,'five leagues each have three championships');
for(const league of LEAGUES)assert.equal(CAREER_EVENTS.filter(event=>event.leagueId===league.id).length,3,league.id+' has three championships');
for(const event of CAREER_EVENTS)assert(event.unlockLevel>=1&&event.unlockLevel<=11,event.id+' has a gradual pilot-level gate');
assert.deepEqual(TECHNICAL_CLASSES.map(item=>item.id),['C','B','A','S','X']);
assert.equal(technicalClass(650),'C');assert.equal(technicalClass(651),'B');assert.equal(technicalClass(1000),'X');
for(const tier of Object.values(DIFFICULTY))for(const key of ['gripAssist','powerAssist','topSpeedAssist','brakeAssist','downAssist'])assert.equal(tier[key]??1,1,'AI has no hidden physical assist: '+key);
for(const event of CAREER_EVENTS){
  const roster=eligibleRoster(event);
  assert(roster.length>0,event.id+' has a legal AI roster');
  for(const car of roster){
    const setup=factorySetup(car),classification=vehicleClassification(car,setup);
    assert(event.allowedClasses.includes(classification.classId),event.id+' AI car matches the event class');
    if(event.monocupCar)assert.equal(car.id,event.monocupCar,event.id+' keeps its monomodel field');
  }
}
const club=CAREER_EVENTS.find(event=>event.id==='club-sprint'),aurora=CAR_SPECS.find(car=>car.id==='aurora'),auroraSetup=factorySetup(aurora);
assert(inspectLeagueEntry(aurora,auroraSetup,{},club).ok,'factory Aurora qualifies for the rookie club event');
assert.equal(eventRegulation(club),REGULATIONS.club,'championship regulation is explicit and stable');
const veloce=CAR_SPECS.find(car=>car.id==='veloce');
assert(!inspectLeagueEntry(veloce,factorySetup(veloce),{},club).ok,'a higher-class car is rejected from the rookie class');
const ladder=createCareer();
const raceResult=(eventId,position,participants,driftSeconds=0)=>recordCareerRace(ladder,{carId:'aurora',mode:'circuit',trackId:'apex-park',eventId,position,participants,laps:2,difficulty:'easy',opponents:participants-1,bestLapMs:0,offTrackSeconds:0,collisions:0,resets:0,driftSeconds,distanceKm:3});
const firstAward=raceResult('club-sprint',1,4);
assert.equal(firstAward.leagueAward.pointsAdded,16);assert.equal(firstAward.leagueAward.ratingAdded,17);assert.equal(leaguePointsForPosition(club,1,4,false).ratingPoints,16);assert.equal(leaguePointsForPosition(club,1,4,true).ratingPoints,17);
assert.equal(firstAward.leagueFeedback.reason,'first-result','the first official event is identified in the award explanation');
const repeatAward=raceResult('club-sprint',1,4);
assert.equal(repeatAward.leagueAward.pointsAdded,0,'replaying a result cannot farm championship points');
assert.equal(repeatAward.leagueAward.ratingAdded,0,'replaying a result cannot farm league rating');
assert.equal(repeatAward.leagueFeedback.reason,'best-not-improved','a repeat explains why it awarded zero');
assert.equal(repeatAward.leagueFeedback.previousBestRating,17);
const freeRace=recordCareerRace(createCareer(),{carId:'aurora',mode:'circuit',trackId:'apex-park',position:1,participants:4,laps:2,difficulty:'easy',opponents:3,bestLapMs:0,offTrackSeconds:0,collisions:0,resets:0,distanceKm:3});
assert.equal(freeRace.leagueAward,null,'free practice does not create a championship result');
assert.equal(freeRace.leagueFeedback.reason,'free-race','the result identifies a non-league race as ineligible for league rating');
const unmetDrift=raceResult('drift-invitational',2,4,0);
assert.equal(unmetDrift.leagueFeedback.reason,'goal-not-met');assert.equal(unmetDrift.leagueFeedback.requiredDriftSeconds,18);assert.equal(unmetDrift.leagueFeedback.actualDriftSeconds,0);
const improveProfile=createCareer();
const priorPlace=recordCareerRace(improveProfile,{carId:'aurora',mode:'circuit',trackId:'apex-park',eventId:'club-sprint',position:2,participants:4,laps:2,difficulty:'easy',opponents:3,bestLapMs:0,offTrackSeconds:0,collisions:0,resets:0,distanceKm:3});
const betterPlace=recordCareerRace(improveProfile,{carId:'aurora',mode:'circuit',trackId:'apex-park',eventId:'club-sprint',position:1,participants:4,laps:2,difficulty:'easy',opponents:3,bestLapMs:0,offTrackSeconds:0,collisions:0,resets:0,distanceKm:3});
assert.equal(priorPlace.leagueFeedback.reason,'first-result');assert.equal(betterPlace.leagueFeedback.reason,'improved-result');assert(betterPlace.leagueFeedback.ratingAdded>0,'a better place credits only the difference');
const rookieProgress=leaguePromotionProgress(ladder,'rookie');
assert.equal(rookieProgress.points,17);assert.equal(rookieProgress.remainingPoints,14);assert.equal(rookieProgress.remainingPodiums,1);assert.equal(rookieProgress.trialWon,true);
const nextAward=raceResult('drift-invitational',2,4,20);
assert.equal(nextAward.leaguePromotion,null,'one win plus one additional result cannot immediately promote');
assert.equal(ladder.leagueProgress.unlockedLeague,'rookie');
const finalRookieAward=raceResult('drag-open-night',1,2);
assert.equal(finalRookieAward.leaguePromotion?.to,'bronze','promotion requires results across the league events plus the control win');
assert.equal(ladder.leagueProgress.unlockedLeague,'bronze');
console.log('PASS five leagues, 15 staged championships, class-legal AI rosters, event inspection, no AI physics cheats and non-farmable championship scoring');
// Exercise the actual timing routine across gates: a fast invalid lap cannot win pole.
const t=new TrackData(),c={surface:{s:t.length-1,index:t.n-1},lastS:t.length-2,started:true,gateCount:t.gates-1,lapStart:0,lapTimes:[],lapsDone:0,offTrack:0,lapInvalid:true,local:true,nid:0};
const r={state:'racing',track:t,settings:{sessionKind:'qualifying'},cars:[c],raceClock:62,laps:2,hud:{toast(){}},onPlayerLap(){},onPlayerFinish(){},resortStandings(){},checkRaceOver(){},net:null};
c.surface.s=1;c.surface.index=0;Race.prototype.updateRaceTiming.call(r);assert.equal(c.validBest,undefined);assert.equal(c.lapsDone,1);
c.lastS=t.length-1;c.surface.s=1;c.gateCount=t.gates-1;r.raceClock=127;Race.prototype.updateRaceTiming.call(r);assert.equal(c.validBest,65000);assert(c.finished);assert.equal(c.finishTime,127000);
// placeOnGrid must apply the result, not just display a sorted table.
let placed=[];const cars=[{nid:1,placeAt:x=>placed.push([1,x]),surface:{s:0}},{nid:2,placeAt:x=>placed.push([2,x]),surface:{s:0}}];
const gridRace={cars,settings:{qualifyingGrid:[2,1]},track:{length:100},gridSlots:()=>[{x:10,z:0,yaw:0},{x:20,z:0,yaw:0}],resortStandings(){}};
Race.prototype.placeOnGrid.call(gridRace);assert.deepEqual(placed.sort((a,b)=>a[0]-b[0]),[[1,20],[2,10]]);
console.log('PASS actual lap timing invalidates off-track lap; valid lap goes to result; real starting slots use qualifying order');
// Actual bicycle physics on a straight with no walls or mesh sync costs in the integration loop.
const flat={length:100000,n:100000,halfWidth:10000,apron:10010,rx:[],rz:[],tx:[],tz:[],project(x,z,index,out={}){return Object.assign(out,{s:z,index:Math.max(0,Math.floor(z)),x:0,z,y:0,lateral:x,halfWidth:30});}};
const vehicle=(setup)=>{const v=new Vehicle({...spec,setup},flat,{isPlayer:false});v.placeAt(0,0,0);return v;};
function drive(setup,seconds=10,steer=0,brake=0){const v=vehicle(setup);for(let i=0;i<seconds*120;i++)v.update(1/120,{throttle:brake?0:1,brake,steer});return v;}
const a=drive(base),b=drive(preset(spec,base,'acceleration'));
console.log(JSON.stringify({stock:a.speedKmh,short:b.speedKmh,stockGear:a.gear,shortGear:b.gear}));assert(Number.isFinite(a.speed));assert(a.speed>15,'factory accelerates');assert(Math.abs(a.speedKmh-b.speedKmh)>.25,'ratio changes actual speed');assert.notEqual(a.gear,b.gear,'actual shift points differ');
const topStock=drive(base,40),topShort=drive(preset(spec,base,'acceleration'),40);assert(topStock.speedKmh>topShort.speedKmh+5,'short final drive trades real maximum speed for wheel torque');
const rear=CAR_SPECS.find(x=>x.id==='nord'),n=new Vehicle(rear,flat,{isPlayer:false});n.placeAt(0,0,0);for(let i=0;i<120;i++)n.update(1/120,{throttle:1,steer:0,brake:0});assert.equal(n.tyreContext.frontSplit,1);assert(n.kapF>n.kapR,'FWD is driven through front patch');
const soft=structuredClone(base);soft.values.springF=40;soft.values.springR=40;const hard=structuredClone(base);hard.values.springF=120;hard.values.springR=120;
const vs=drive(soft,4,.12),vh=drive(hard,4,.12);assert(Math.abs(vs.roll)>Math.abs(vh.roll),'springs affect actual body roll');assert.notEqual(vs.tyreContext.muF,vh.tyreContext.muF,'springs affect loaded grip');
const brakes=vehicle(base);brakes.vz=25;brakes.update(1/120,{throttle:0,brake:1,steer:0});assert.equal(brakes.tyreContext.brakeBias,.6);
const heat=drive(base,20,.12);assert(heat.tyreTemp[1]!==65);assert(heat.tyreWear[1]>0);
const tel=new Telemetry('aurora','apex-park',base);for(let i=0;i<300;i++)tel.update(1/60,a);assert(tel.samples.length>=45&&tel.samples.length<=51);assert(tel.samples[0].actualRpm>0);
console.log('PASS actual physics: final drive affects acceleration, Nord FWD, spring load/roll, braking split, real thermal/wear telemetry');
console.log(JSON.stringify({stock10s:a.speedKmh,short10s:b.speedKmh,rollSoft:vs.roll,rollHard:vh.roll,samples:tel.samples.length}));

const pinnacleSpec=CAR_SPECS.find(car=>car.id==='pinnacle'),pinnacle=new Vehicle({...pinnacleSpec,setup:factorySetup(pinnacleSpec)},flat,{isPlayer:false});
pinnacle.placeAt(0,0,0);for(let i=0;i<30*120;i++)pinnacle.update(1/120,{throttle:1,brake:0,steer:0});
for(const value of [pinnacle.speed,pinnacle.speedKmh,pinnacle.pos.x,pinnacle.pos.y,pinnacle.pos.z,pinnacle.yaw,pinnacle.roll])assert(Number.isFinite(value),'Pinnacle high-speed state remains finite');
assert(pinnacle.speedKmh<=pinnacleSpec.phys.top*3.6+2,'Pinnacle respects its configured top-speed limit');
console.log('PASS Pinnacle V12 30-second full-throttle high-speed physics simulation: '+pinnacle.speedKmh.toFixed(1)+' km/h');


const economy=createCareer(),fakeMenu={career:economy,s:{car:'aurora'},netRace:null,race:null,sfx(){},renderCareer(){},refreshGarage(){}};
const before=economy.credits,enginePart=UPGRADE_PARTS.find(part=>part.id==='engine'),enginePrice=upgradeCost(enginePart,0,'aurora');assert(Menu.prototype.buyUpgrade.call(fakeMenu,'aurora','engine'));assert.equal(economy.credits,before-enginePrice);assert.equal(economy.upgrades.aurora.engine,1);assert.equal(economy.workshop.aurora.active.installed.engine,0,'purchase does not silently install');
for(const part of UPGRADE_PARTS){
  const starterPrice=upgradeCost(part,0,'aurora'),trackPrice=upgradeCost(part,0,'apex-gt');
  assert(trackPrice>starterPrice,part.id+' specialist car parts scale above starter pricing');
  assert(upgradeCost(part,1,'apex-gt')>trackPrice,part.id+' later upgrade levels cost more');
}
const after=economy.credits;assert.equal(Menu.prototype.buyUpgrade.call(fakeMenu,'aurora','engine'),false,'insufficient credits');assert.equal(economy.credits,after,'no duplicate charge on rejected purchase');assert.equal(Menu.prototype.buyUpgrade.call(fakeMenu,'nord','engine'),false,'locked car cannot buy parts');
const invalidSetup=structuredClone(base);invalidSetup.values.gear2=invalidSetup.values.gear1;assert(validateSetup(spec,invalidSetup,{}).errors.length);
const engineLimited=structuredClone(base);engineLimited.values.ecu=.75;assert(forecast(spec,engineLimited).powerKw<forecast(spec,base).powerKw*.76);
const higher=structuredClone(base);higher.values.rideF=150;const low=vehicle(base),high=vehicle(higher);assert(high.axleLoad(false,6,0)>low.axleLoad(false,6,0),'ride height changes physical load transfer');
const open=structuredClone(base);open.values.powerLock=0;const closed=structuredClone(base);closed.values.powerLock=80;
const vo=vehicle(open),vc=vehicle(closed);for(const v of [vo,vc]){v.vz=20;v.lastLatAccel=1;v.update(1/120,{throttle:1,brake:0,steer:.2});}assert(vc.kapR>vo.kapR,'LSD transfers wheel torque under lateral load');
const rearBias=structuredClone(base);rearBias.values.brakeBias=50;const vb=vehicle(rearBias);vb.vz=25;vb.update(1/120,{throttle:0,brake:1,steer:0});assert.notEqual(vb.kapF,brakes.kapF,'actual front brake slip follows bias');
console.log('PASS economy purchase/install separation; rejected purchase has no charge; gearbox ordering; ECU power cap; ride/load, LSD and brake-bias physics');

const onlineTyres=vehicle(base);onlineTyres.networkStock=true;for(let i=0;i<120;i++)onlineTyres.update(1/60,{throttle:1,brake:0,steer:.1});assert.deepEqual(onlineTyres.tyreTemp,[65,65]);assert.deepEqual(onlineTyres.tyreWear,[0,0]);console.log('PASS network factory tyres do not introduce unsynchronised thermal/wear state');

const desktopRace=Object.create(Race.prototype);let resizeCalls=0;Object.assign(desktopRace,{
  mobile:false,state:'racing',settings:{adaptiveQuality:true,quality:'high'},renderWarmupUntil:0,
  adaptiveSlowSamples:0,adaptiveFastSamples:0,adaptiveLowFpsSamples:0,adaptiveStableSamples:0,
  adaptiveShadowsDisabled:false,qualityPixelRatio:1.25,renderPixelRatio:1.25,pausedSceneRendered:false,
  targetFrameRate:()=>60,visualQuality:()=> 'high',postFx:{resize(){resizeCalls++;}},
  renderer:{shadowMap:{enabled:true},setPixelRatio(){resizeCalls++;}},
});
for(let i=0;i<4;i++)desktopRace.adaptRenderResolution(22,10,38);
assert.equal(desktopRace.renderPixelRatio,1.25,'desktop render scale remains fixed during an overloaded race');
assert.equal(resizeCalls,0,'desktop does not resize the canvas or post-FX targets mid-race');
assert.equal(desktopRace.renderer.shadowMap.enabled,false,'desktop auto mode can still shed expensive shadows');
console.log('PASS desktop render scale stays stable during race load; adaptive shadows remain available');
