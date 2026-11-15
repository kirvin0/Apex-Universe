import { fileURLToPath } from 'node:url';
import { resolve } from 'node:path';

// The real career imports vehicle data whose texture factory expects a canvas.
// No renderer or physics shortcuts are installed; this audit only models result transactions.
if(typeof document==='undefined'){
  const noop=()=>{},ctx=new Proxy({createLinearGradient:()=>({addColorStop:noop}),createRadialGradient:()=>({addColorStop:noop})},{get:(t,k)=>t[k]||noop});
  globalThis.document={createElement:()=>({getContext:()=>ctx})};
  globalThis.window={innerWidth:1280,innerHeight:720,devicePixelRatio:1};
  Object.defineProperty(globalThis,'navigator',{value:{maxTouchPoints:0},configurable:true});
}
const career=await import('../src/career.js');
const {renewSponsor}=await import('../src/career-programs.js');
const {CAR_SPECS,specById}=await import('../src/cars.js');
const {factorySetup}=await import('../src/tuning.js');
const {inspectLeagueEntry,vehicleClassification}=await import('../src/leagues.js');
const venues=['apex-park','sierra-alta','port-aurora'];
function fresh(){
  const profile=career.createCareer();career.ensureDailyContracts(profile);
  // Conservative comparison: no daily rewards or calendar resets are available in this run.
  profile.daily.claimed=[...profile.daily.contractIds];return profile;
}
function renew(profile){const id=profile.programs.activeSponsor;if(profile.programs.sponsors[id].finished)renewSponsor(profile,id);}
function resultFor(profile,event,index,position=1,clean=true){
  const allowed=event?profile.ownedCars.find(id=>legal(profile,id,event)):profile.ownedCars.at(-1);
  return {carId:allowed||'aurora',eventId:event?.id||'',mode:event?.mode||'circuit',trackId:event?.trackId||venues[index%3],
    laps:event?.laps||3,difficulty:event?.difficulty||'normal',opponents:event?.opponents??5,participants:(event?.opponents??5)+1,
    rewardScale:event?.rewardScale||1,position,bestLapMs:event?.mode==='drag'?0:90000,
    dragTimeMs:event?.mode==='drag'?14500:0,driftSeconds:event?.driftTargetSeconds||0,
    offTrackSeconds:0,collisions:clean?0:1,resets:0,falseStart:false};
}
function legal(profile,id,event){const spec=specById(id);return inspectLeagueEntry(spec,factorySetup(spec),profile.upgrades[id],event).ok;}
function gate(profile,event){
  return career.careerLevel(profile.xp)>=event.unlockLevel&&(!event.requiresWin||(profile.eventStats[event.requiresWin]?.wins||0)>0);
}

export function simulateBeginner({lastPlace=false,maxRaces=30}={}){
  const profile=fresh();let firstCarRace=null;const history=[];
  for(let i=1;i<=maxRaces;i++){
    renew(profile);
    const position=lastPlace?4:[3,4,2,3,4,2][(i-1)%6];
    const result={...resultFor(profile,null,i-1,position,i%2===1),laps:2,opponents:3,participants:4,difficulty:'easy',carId:'aurora'};
    const reward=career.recordCareerRace(profile,result);
    history.push({race:i,credits:profile.credits,xp:profile.xp,level:career.careerLevel(profile.xp),earned:reward.credits});
    if(career.carPurchaseStatus(profile,'veloce').canBuy){
      if(!career.purchaseCareerCar(profile,'veloce'))throw new Error('Eligible purchase was rejected');
      firstCarRace=i;break;
    }
  }
  return {firstCarRace,profile,history};
}

export function simulateCampaign({maxRaces=220}={}){
  const profile=fresh(),leagueReachedAt={rookie:0},history=[],purchases=[];
  let firstCarRace=null,allEventsRace=null,allCarsRace=null;
  for(let n=1;n<=maxRaces;n++){
    renew(profile);
    if(!profile.ownedCars.includes('veloce')&&career.carPurchaseStatus(profile,'veloce').canBuy){
      career.purchaseCareerCar(profile,'veloce');purchases.push({race:n-1,id:'veloce'});firstCarRace??=n-1;
    }
    const pending=career.CAREER_EVENTS.filter(e=>e.leagueId===profile.leagueProgress.unlockedLeague&&!(profile.eventStats[e.id]?.wins>0)&&gate(profile,e));
    let event=pending.find(e=>profile.ownedCars.some(id=>legal(profile,id,e)));
    if(!event){
      const candidates=pending.flatMap(e=>career.CAR_CATALOG.filter(c=>!profile.ownedCars.includes(c.id)&&legal(profile,c.id,e)).map(car=>({event:e,car}))).sort((a,b)=>a.car.price-b.car.price);
      const buy=candidates.find(c=>career.carPurchaseStatus(profile,c.car.id).canBuy);
      if(buy){career.purchaseCareerCar(profile,buy.car.id);purchases.push({race:n-1,id:buy.car.id});firstCarRace??=n-1;event=buy.event;}
    }
    const allWon=career.CAREER_EVENTS.every(e=>profile.eventStats[e.id]?.wins>0);
    if(allWon){
      allEventsRace??=n-1;
      for(const car of career.CAR_CATALOG){
        if(career.carPurchaseStatus(profile,car.id).canBuy){career.purchaseCareerCar(profile,car.id);purchases.push({race:n-1,id:car.id});}
      }
      if(profile.ownedCars.length===career.CAR_CATALOG.length){allCarsRace=n-1;break;}
    }
    const result=resultFor(profile,event,n-1);
    if(event&&!legal(profile,result.carId,event))throw new Error(`Illegal simulated entry: ${result.carId} / ${event.id}`);
    const reward=career.recordCareerRace(profile,result);
    const league=profile.leagueProgress.unlockedLeague;leagueReachedAt[league]??=n;
    history.push({race:n,eventId:event?.id||'free-race',carId:result.carId,league,credits:profile.credits,xp:profile.xp,level:career.careerLevel(profile.xp),earned:reward.credits});
  }
  return {profile,leagueReachedAt,firstCarRace,allEventsRace,allCarsRace,purchases,history};
}

export function simulateRecurringIncome(mode){
  const profile=fresh();
  let start;
  for(let n=0;n<150;n++){
    renew(profile);
    if(n===50)start={credits:profile.credits,xp:profile.xp};
    career.recordCareerRace(profile,{...resultFor(profile,null,0),mode,trackId:mode==='drag'?'drag-strip':'apex-park',
      laps:2,opponents:mode==='drag'?1:3,participants:mode==='drag'?2:4,difficulty:'easy',
      rewardScale:mode==='drag'?1.08:.9,dragTimeMs:12000,bestLapMs:80000});
  }
  return {credits:profile.credits-start.credits,xp:profile.xp-start.xp,races:100};
}

export function economyReport(){
  const podium=simulateBeginner(),finisher=simulateBeginner({lastPlace:true}),campaign=simulateCampaign();
  const circuit=career.calculateRaceReward({mode:'circuit',trackId:'apex-park',laps:2,opponents:3,position:1,difficulty:'easy',rewardScale:.9,clean:true});
  const drag=career.calculateRaceReward({mode:'drag',trackId:'drag-strip',opponents:1,position:1,difficulty:'easy',rewardScale:1.08,clean:true});
  const recurringCircuit=simulateRecurringIncome('circuit'),recurringDrag=simulateRecurringIncome('drag');
  return {assumptions:'Deterministic completed results; no daily rewards; modeled cycle times 205s circuit / 30s drag; recurring income measured on races 51-150; campaign wins are assumed, not simulated AI outcomes.',
    beginner:{firstCarRace:podium.firstCarRace,lastPlaceFirstCarRace:finisher.firstCarRace},
    campaign:{firstCarRace:campaign.firstCarRace,leagueReachedAt:campaign.leagueReachedAt,allEventsRace:campaign.allEventsRace,allCarsRace:campaign.allCarsRace,purchases:campaign.purchases},
    baseRewards:{circuit:{credits:circuit.credits,xp:circuit.xp},drag:{credits:drag.credits,xp:drag.xp},modeledDragXpRateRatio:Number(((drag.xp/30)/(circuit.xp/205)).toFixed(2))},
    recurringIncome:{circuit:recurringCircuit,drag:recurringDrag,modeledDragXpRateRatio:Number(((recurringDrag.xp/30)/(recurringCircuit.xp/205)).toFixed(2)),modeledDragCreditRateRatio:Number(((recurringDrag.credits/30)/(recurringCircuit.credits/205)).toFixed(2))},
    factoryClasses:CAR_SPECS.map(spec=>({id:spec.id,...vehicleClassification(spec,factorySetup(spec))}))};
}
if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url))console.log(JSON.stringify(economyReport(),null,2));
