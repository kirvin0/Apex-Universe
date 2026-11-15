/** Persistent driving goals. Money is applied by the enclosing career transaction only. */
export const PROGRAM_CARS = ['aurora','veloce','nord','kerbside','tempest','cinder','pinnacle','volt','stratos','apex-gt'];
export const PROGRAM_VENUES = [
  {id:'apex-park',name:'APEX Park',theme:'Автодром'},
  {id:'sierra-alta',name:'Sierra Alta',theme:'Горный маршрут'},
  {id:'port-aurora',name:'Port Aurora',theme:'Портовая трасса'},
  {id:'drag-strip',name:'Drag Strip',theme:'Четверть мили'},
];
const TRACK_IDS = PROGRAM_VENUES.map(v=>v.id);
const LEAGUES = ['rookie','bronze','silver','gold','apex-elite'];
export const SPONSORS = [
  {id:'precision',name:'Точная линия',description:'Чистое пилотирование в кольцевых гонках.',goals:{finishes:3,clean:2}},
  {id:'pace',name:'Гоночный темп',description:'Финиши и подиумы в кольцевых гонках.',goals:{finishes:3,podiums:2}},
  {id:'explorer',name:'Новые маршруты',description:'Меняй трассы и открывай разные дисциплины.',goals:{tracks:3}},
];
export const VENUE_MEDALS = [
  {id:'bronze',name:'Знакомство',goals:{finishes:2,clean:1},credits:350,xp:100},
  {id:'silver',name:'Темп трассы',goals:{podiums:3,cars:2},credits:700,xp:180},
  {id:'gold',name:'Мастер маршрута',goals:{clean:6,cars:3},credits:1600,xp:350},
];
export const CAREER_MILESTONES = [
  {id:'first-finish',name:'Первый флаг',stat:'finishes',target:1,credits:300,xp:100},
  {id:'first-podium',name:'Первый подиум',stat:'podiums',target:1,credits:300,xp:100},
  {id:'three-finishes',name:'Войти в ритм',stat:'finishes',target:3,credits:400,xp:120},
  {id:'five-finishes',name:'Пилот паддока',stat:'finishes',target:5,credits:650,xp:180},
  {id:'ten-finishes',name:'Дистанция пройдена',stat:'finishes',target:10,credits:1000,xp:250},
  {id:'five-clean',name:'Чистая работа',stat:'clean',target:5,credits:700,xp:200},
  {id:'three-venues',name:'За пределами домашней трассы',stat:'tracks',target:3,credits:600,xp:180},
  {id:'two-cars',name:'Новый характер',stat:'cars',target:2,credits:700,xp:180},
  {id:'three-cars',name:'Живой гараж',stat:'cars',target:3,credits:1000,xp:250},
  {id:'league-bronze',name:'Клубный пилот',league:'bronze',credits:800,xp:200},
  {id:'league-silver',name:'Серебряный стандарт',league:'silver',credits:1200,xp:300},
  {id:'league-gold',name:'Профессионал',league:'gold',credits:1800,xp:400},
  {id:'league-elite',name:'Среди лучших',league:'apex-elite',credits:2600,xp:600},
];
const integer=(value,max=1_000_000_000)=>Number.isFinite(Number(value))?Math.max(0,Math.min(max,Math.floor(Number(value)))):0;
const unique=(values,known)=>[...new Set((Array.isArray(values)?values:[]).filter(v=>known.includes(v)))];
const freshDeal=(cycle=0,leagueId='')=>({cycle,leagueId,finished:false,finishes:0,clean:0,podiums:0,tracks:[]});
const freshVenue=()=>({finishes:0,clean:0,podiums:0,cars:[],records:{},claimed:[]});

export function createPrograms() {
  return {revision:1,targetCarId:'veloce',activeSponsor:'precision',
    sponsors:Object.fromEntries(SPONSORS.map(s=>[s.id,freshDeal()])),
    venues:Object.fromEntries(TRACK_IDS.map(id=>[id,freshVenue()])),
    stats:{finishes:0,clean:0,podiums:0,cars:[],tracks:[]},claimedMilestones:[]};
}

export function normalizePrograms(raw) {
  const out=createPrograms();
  if(!raw||typeof raw!=='object')return out;
  if(raw.targetCarId===''||PROGRAM_CARS.includes(raw.targetCarId))out.targetCarId=raw.targetCarId;
  if(SPONSORS.some(s=>s.id===raw.activeSponsor))out.activeSponsor=raw.activeSponsor;
  const stats=raw.stats||{};
  for(const key of ['finishes','clean','podiums'])out.stats[key]=integer(stats[key]);
  out.stats.cars=unique(stats.cars,PROGRAM_CARS);out.stats.tracks=unique(stats.tracks,TRACK_IDS);
  out.claimedMilestones=unique(raw.claimedMilestones,CAREER_MILESTONES.map(m=>m.id));
  for(const sponsor of SPONSORS){
    const saved=raw.sponsors?.[sponsor.id]||{},deal=out.sponsors[sponsor.id];
    deal.cycle=integer(saved.cycle,10000);deal.finished=saved.finished===true;
    deal.leagueId=LEAGUES.includes(saved.leagueId)?saved.leagueId:'';
    for(const key of ['finishes','clean','podiums'])deal[key]=integer(saved[key]);
    deal.tracks=unique(saved.tracks,TRACK_IDS);
  }
  for(const id of TRACK_IDS){
    const saved=raw.venues?.[id]||{},venue=out.venues[id];
    for(const key of ['finishes','clean','podiums'])venue[key]=integer(saved[key]);
    venue.cars=unique(saved.cars,PROGRAM_CARS);venue.claimed=unique(saved.claimed,VENUE_MEDALS.map(m=>m.id));
    for(const carId of PROGRAM_CARS){
      const record=saved.records?.[carId];if(!record||typeof record!=='object')continue;
      venue.records[carId]=Object.fromEntries(['bestLapMs','bestDragMs','rewardedLapMs','rewardedDragMs'].map(k=>[k,integer(record[k],86_400_000)]));
    }
  }
  return out;
}

export function selectSponsor(profile,id) {
  if(!SPONSORS.some(s=>s.id===id))return false;
  profile.programs||=createPrograms();
  if(profile.programs.activeSponsor===id)return false;
  profile.programs.activeSponsor=id;
  profile.programs.sponsors[id].leagueId ||= profile.leagueProgress?.unlockedLeague||'rookie';
  return true;
}
export function renewSponsor(profile,id) {
  const state=profile.programs,deal=state?.sponsors?.[id];
  if(!SPONSORS.some(s=>s.id===id)||!deal?.finished)return false;
  state.sponsors[id]=freshDeal(Math.min(10000,deal.cycle+1),profile.leagueProgress?.unlockedLeague||'rookie');state.activeSponsor=id;return true;
}
export function setTargetCar(profile,id) {
  if(!PROGRAM_CARS.includes(id)||(profile.ownedCars||[]).includes(id))return false;
  profile.programs||=createPrograms();profile.programs.targetCarId=id;return true;
}

const count=(state,key)=>Array.isArray(state[key])?state[key].length:integer(state[key]);
const stepsFor=(state,goals)=>Object.entries(goals).map(([key,target])=>({key,current:count(state,key),target,done:count(state,key)>=target}));
export function sponsorProgress(profile,id=profile.programs?.activeSponsor||'precision') {
  const sponsor=SPONSORS.find(s=>s.id===id)||SPONSORS[0];
  const state=profile.programs?.sponsors?.[sponsor.id]||freshDeal();
  const tier=Math.min(state.cycle,2),goals={...sponsor.goals};
  if(goals.finishes)goals.finishes+=tier;
  if(goals.clean)goals.clean+=Math.floor(tier/2);
  if(goals.podiums)goals.podiums+=Math.floor(tier/2);
  if(goals.tracks&&tier>=2)goals.tracks=4;
  const leagueIndex=Math.max(0,LEAGUES.indexOf(state.leagueId||profile.leagueProgress?.unlockedLeague));
  const multiplier=(1+Math.min(state.cycle,4)*.2)*(1+leagueIndex*.15);
  return {...sponsor,state,steps:stepsFor(state,goals),credits:Math.round(750*multiplier),xp:Math.round(180*multiplier)};
}
export function venueProgress(profile,id) {
  const venue=PROGRAM_VENUES.find(v=>v.id===id)||PROGRAM_VENUES[0];
  const state=profile.programs?.venues?.[venue.id]||freshVenue();
  const next=VENUE_MEDALS.find(m=>!state.claimed.includes(m.id));
  return {...venue,state,next,steps:next?stepsFor(state,next.goals):[]};
}
export function milestoneProgress(profile,milestone) {
  const current=milestone.league?Math.max(0,LEAGUES.indexOf(profile.leagueProgress?.unlockedLeague)):count(profile.programs?.stats||{},milestone.stat);
  const target=milestone.league?LEAGUES.indexOf(milestone.league):milestone.target;
  return {current,target,done:current>=target};
}

export function recordPrograms(profile,result,context) {
  profile.programs||=createPrograms();
  const state=profile.programs,venue=state.venues[result.trackId],awards=[];
  if(!venue||!PROGRAM_CARS.includes(result.carId))return {credits:0,xp:0,awards};
  // Record provenance exists for practice too, but competitive awards do not.
  const record=venue.records[result.carId]||={bestLapMs:0,bestDragMs:0,rewardedLapMs:0,rewardedDragMs:0};
  const drag=result.mode==='drag',bestKey=drag?'bestDragMs':'bestLapMs',paidKey=drag?'rewardedDragMs':'rewardedLapMs';
  const time=integer(drag?result.dragTimeMs:result.bestLapMs,86_400_000);
  if(time>0&&!result.falseStart){
    if(!record[bestKey]||time<record[bestKey])record[bestKey]=time;
    if(!record[paidKey]&&context.recordBaseline>0)record[paidKey]=context.recordBaseline;
    if(context.recordBonus)record[paidKey]=time;
  }
  if(!context.competitive||context.goalMet===false||result.falseStart)return {credits:0,xp:0,awards};
  const podium=result.position<=Math.min(3,result.participants||result.opponents+1);
  for(const target of [state.stats,venue]){
    target.finishes++;if(context.clean)target.clean++;if(podium)target.podiums++;
    if(!target.cars.includes(result.carId))target.cars.push(result.carId);
  }
  if(!state.stats.tracks.includes(result.trackId))state.stats.tracks.push(result.trackId);
  const active=state.activeSponsor,deal=state.sponsors[active];
  if(deal&&!deal.finished&&(result.mode!=='drag'||active==='explorer')){
    deal.leagueId ||= profile.leagueProgress?.unlockedLeague||'rookie';
    deal.finishes++;if(context.clean)deal.clean++;if(podium)deal.podiums++;
    if(!deal.tracks.includes(result.trackId))deal.tracks.push(result.trackId);
    const progress=sponsorProgress(profile,active);
    if(progress.steps.every(s=>s.done)){
      deal.finished=true;awards.push({id:`sponsor:${active}:${deal.cycle}`,kind:'sponsor',title:progress.name,credits:progress.credits,xp:progress.xp});
    }
  }
  for(const medal of VENUE_MEDALS){
    if(venue.claimed.includes(medal.id))continue;
    if(!stepsFor(venue,medal.goals).every(s=>s.done))break;
    venue.claimed.push(medal.id);awards.push({id:`venue:${result.trackId}:${medal.id}`,kind:'venue',tier:medal.id,venueId:result.trackId,title:`${PROGRAM_VENUES.find(v=>v.id===result.trackId).name}: ${medal.name}`,credits:medal.credits,xp:medal.xp});
  }
  for(const milestone of CAREER_MILESTONES){
    if(state.claimedMilestones.includes(milestone.id)||!milestoneProgress(profile,milestone).done)continue;
    state.claimedMilestones.push(milestone.id);awards.push({id:milestone.id,kind:'milestone',title:milestone.name,credits:milestone.credits,xp:milestone.xp});
  }
  return {credits:awards.reduce((sum,a)=>sum+a.credits,0),xp:awards.reduce((sum,a)=>sum+a.xp,0),awards};
}
