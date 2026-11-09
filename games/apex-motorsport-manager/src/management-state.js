export const disciplines=['power','transmission','suspension','aero','brakes','cooling','weight','reliability'];
export const driverStats=['qualifying','pace','overtaking','defending','tyreManagement','wetWeather','feedback','concentration'];
export const driverStatNames={qualifying:'Квалификация',pace:'Гоночный темп',overtaking:'Обгоны',defending:'Защита позиции',tyreManagement:'Работа с шинами',wetWeather:'Дождь',feedback:'Обратная связь',concentration:'Концентрация'};
export const limits={history:100,results:120,seasons:50,ledger:160,settled:160,achievements:30,decisions:3,projects:8,personnel:16,parts:3,factory:3,research:3,facility:3};
export const clamp=(value,min,max)=>Math.max(min,Math.min(max,value));
const levels=()=>Object.fromEntries(disciplines.map(key=>[key,0]));

export function driverProfile(person){
  const skill=clamp(Number.isFinite(person?.skill)?person.skill:52,0,100);
  const consistency=clamp(Number.isFinite(person?.consistency)?person.consistency:70,0,100);
  const stats=Object.fromEntries(driverStats.map((key,index)=>[key,clamp(Number.isFinite(person?.stats?.[key])?person.stats[key]:key==='concentration'?consistency:key==='wetWeather'?skill-4:key==='feedback'?skill+3:skill+(index%3-1)*2,1,99)]));
  return {stats,age:clamp(Math.floor(person?.age??(person?.id==='young'?19:28)),16,50),xp:clamp(Math.floor(person?.xp??0),0,100000),potential:clamp(person?.potential??(person?.id==='young'?94:Math.max(78,skill+12)),skill,99),adaptation:clamp(person?.adaptation??100,0,100),focus:driverStats.includes(person?.focus)?person.focus:'pace'};
}

export function ensureManagement(state){
  state.version=2;
  state.clock??={rounds:state.results?.length??0};
  state.finance??={debt:0,advance:null,advanceSeasons:[]};
  state.finance.debt??=0;
  state.finance.advance??=null;
  state.finance.advanceSeasons??=[];
  state.projects??=[];
  state.factory={...levels(),...state.factory};
  state.strategy={mode:'normal',compound:state.garage.find(car=>car.id===state.activeCar)?.setup?.compound??'sport',fuel:100,pitLap:null,pitCompound:'hard',powerMode:'balanced',...state.strategy};
  state.qualifyingOptions={mode:'balanced',compound:state.strategy.compound,...state.qualifyingOptions};
  state.history??=[];
  state.achievements??=[];
  state.decisions??=[];
  state.resolvedDecisions??=[];
  state.settledEvents??=[];
  state.nextId??=1;
  state.team.series??='rookie';
  state.opponentSeries??=state.team.series;
  state.opponentLeagues??={};
  const leagues=['rookie','touring','gt','gold','elite'];
  state.team.highestLeague=leagues.includes(state.team.highestLeague)?state.team.highestLeague:state.team.series;
  if(leagues.indexOf(state.team.series)>leagues.indexOf(state.team.highestLeague))state.team.highestLeague=state.team.series;
  state.team.league=state.team.highestLeague;
  for(const car of state.garage){car.parts={...levels(),...car.parts};}
  for(const person of state.personnel){
    if(person.role==='Пилот')Object.assign(person,driverProfile(person),{stamina:person.stamina??100});
  }
  return state;
}

export function nextId(state,prefix){
  ensureManagement(state);
  return prefix+'-'+state.nextId++;
}

export function addHistory(state,type,title,detail){
  state.history.unshift({step:state.clock.rounds,type,title,detail});
  state.history=state.history.slice(0,limits.history);
}

export function invalidatePreparation(state){
  state.grid=null;
  state.practice=null;
  state.gridFingerprint=null;
}

export function awardAchievement(state,id,title,detail){
  if(state.achievements.some(entry=>entry.id===id))return;
  state.achievements.push({id,title,detail,season:state.team.season,round:state.team.round+1});
  state.achievements=state.achievements.slice(-limits.achievements);
  addHistory(state,'achievement',title,detail);
}

export function lockEventId(race,eventId){
  Object.defineProperty(race,'eventId',{value:eventId,enumerable:true,writable:false,configurable:false});
}
