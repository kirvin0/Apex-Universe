import {parameterSchema} from './tuning.js';
import {ensureManagement,disciplines,driverStats,limits,lockEventId} from './management-state.js';
const roles=new Set(['Пилот','Инженер','Механик','Стратег','Тренер','Коммерческий директор']);
const models=new Set(['aurora','veloce','nord','kerbside','cinder','volt','tempest','stratos','apex-gt','pinnacle']);
const compounds=new Set(['road','sport','hard','soft','wet']);
const record=value=>value!==null&&typeof value==='object'&&!Array.isArray(value);
const number=(value,min=-Number.MAX_SAFE_INTEGER,max=Number.MAX_SAFE_INTEGER)=>typeof value==='number'&&Number.isFinite(value)&&value>=min&&value<=max;
const integer=(value,min=0,max=Number.MAX_SAFE_INTEGER)=>Number.isSafeInteger(value)&&value>=min&&value<=max;
const text=(value,max=200)=>typeof value==='string'&&value.length>0&&value.length<=max;
const unique=entries=>entries.every(entry=>record(entry)&&text(entry.id))&&new Set(entries.map(entry=>entry.id)).size===entries.length;

function finiteData(value,seen=new Set(),depth=0){
  if(depth>30)return false;
  if(typeof value==='number')return Number.isFinite(value);
  if(value===null||['string','boolean','undefined'].includes(typeof value))return true;
  if(typeof value!=='object'||seen.has(value))return false;
  seen.add(value);
  const entries=Object.entries(value);
  const valid=entries.length<=10000&&entries.every(([key,entry])=>!['__proto__','prototype','constructor'].includes(key)&&finiteData(entry,seen,depth+1));
  seen.delete(value);
  return valid;
}

function setupValid(setup,spec){
 if(!record(setup)||setup.version!==1||!models.has(setup.carId)||!compounds.has(setup.compound)||!record(setup.values)||spec&&setup.carId!==spec.id)return false;
 const model=spec??{id:setup.carId,phys:{top:60,mass:1}};
 return parameterSchema(model).every(field=>number(setup.values[field.key]))&&Object.values(setup.values).every(value=>number(value))&&number(setup.values.finalDrive,.01,30);
}
function specValid(spec){
 return record(spec)&&models.has(spec.id)&&record(spec.phys)&&['top','base','grip','brake','mass'].every(key=>number(spec.phys[key],.001,10000))&&number(spec.phys.down??0,0,10)&&
  (spec.stockPhys==null||record(spec.stockPhys)&&['top','base','grip','brake','mass'].every(key=>number(spec.stockPhys[key],.001,10000)));
}
const lapValid=entry=>record(entry)&&integer(entry.lap,1,200)&&number(entry.time,0)&&(entry.wear==null||number(entry.wear,0,100))&&(entry.fuel==null||number(entry.fuel,0,100))&&(entry.tyre==null||compounds.has(entry.tyre));
const standingValid=entry=>record(entry)&&text(entry.name)&&integer(entry.position,1,50)&&(entry.id==null||text(entry.id))&&(entry.time==null||number(entry.time,0))&&(entry.best==null||number(entry.best,0))&&(entry.specId==null||models.has(entry.specId))&&
 (entry.points==null||integer(entry.points))&&(entry.wins==null||integer(entry.wins))&&(entry.history==null||Array.isArray(entry.history)&&entry.history.length<=200&&entry.history.every(lapValid));
const seasonStandingValid=entry=>record(entry)&&text(entry.id)&&text(entry.name)&&integer(entry.points)&&integer(entry.wins);
function rivalValid(rival){
 if(!record(rival))return false;
 if(rival.version!==2)return integer(rival.credits)&&number(rival.condition,0,100)&&(rival.coach==null||typeof rival.coach==='boolean')&&(rival.engineer==null||typeof rival.engineer==='boolean');
 return text(rival.id)&&text(rival.name)&&integer(rival.credits)&&integer(rival.debt)&&integer(rival.totalIncome)&&integer(rival.totalSpent)&&integer(rival.rounds)&&models.has(rival.specId)&&specValid(rival.stockSpec)&&rival.stockSpec.id===rival.specId&&number(rival.condition,0,100)&&
 integer(rival.engineering,1,6)&&record(rival.base)&&integer(rival.base.level,1,4)&&record(rival.development)&&['power','chassis','brakes','aero','reliability'].every(key=>integer(rival.development[key],0,6))&&
 record(rival.driver)&&text(rival.driver.name)&&number(rival.driver.skill,0,100)&&number(rival.driver.consistency,0,100)&&integer(rival.driver.wage,0,100000)&&record(rival.driver.stats)&&driverStats.every(key=>number(rival.driver.stats[key],0,100))&&
 Array.isArray(rival.history)&&rival.history.length<=120&&rival.history.every(entry=>record(entry)&&integer(entry.round)&&typeof entry.type==='string'&&typeof entry.detail==='string'&&Number.isSafeInteger(entry.amount)&&integer(entry.balance));
}

const sectorsValid=values=>Array.isArray(values)&&values.length===3&&values.every(value=>value===null||number(value,0));
function currentParticipantValid(entry,race){
 // Version 2 skips normalizeRace, so every field read or incremented by a tick
 // must already exist. Legacy snapshots still use the normalizer's defaults.
 if(!specValid(entry.spec)||!setupValid(entry.setup,entry.spec)||!record(entry.stats)||
   !driverStats.every(key=>entry.stats[key]===undefined||number(entry.stats[key],0,100))||
   !integer(entry.rank,0,race.participants.length-1)||!['save','normal','push'].includes(entry.mode)||!['save','normal','push'].includes(entry.powerMode)||
   !['retired','pitRequested','sectorPartial'].every(key=>typeof entry[key]==='boolean')||!compounds.has(entry.targetTyre)||
   !(entry.plannedPitLap===null||integer(entry.plannedPitLap,1,race.laps-1))||
   !['lastLap','lapStart','pitTime','sectorStart','fuelEmptySeconds','errorUntil'].every(key=>number(entry[key],0))||
   !integer(entry.nextCheckpoint)||!integer(entry.nextSector,1,race.laps*3+1)||
   !Array.isArray(entry.timing)||entry.timing.length>200||!entry.timing.every(point=>record(point)&&number(point.distance,0)&&number(point.time,0))||
   !sectorsValid(entry.bestSectors)||!sectorsValid(entry.sectorTimes)||!Array.isArray(entry.sectorHistory)||entry.sectorHistory.length>600||
   !entry.sectorHistory.every(sector=>record(sector)&&integer(sector.lap,1,race.laps)&&integer(sector.sector,1,3)&&number(sector.time,0))||
   !record(entry.telemetry)||!record(entry.telemetry.losses)||!['traffic','tyres','errors','pits','fuel'].every(key=>number(entry.telemetry.losses[key],0))||
   !integer(entry.telemetry.errorCount)||!integer(entry.telemetry.overtakes)||!number(entry.telemetry.maxSpeed,0))return false;
 if(entry.pit!==null){
  const pit=entry.pit;
  if(!record(pit)||!number(pit.remaining,0))return false;
  // Historical one-countdown stops and absent refuel amounts remain supported
  // by advancePit even after a legacy race has been normalized to version 2.
  if(pit.phase!=null&&(!['entry','service','exit'].includes(pit.phase)||!number(pit.service,0)))return false;
  if(pit.refuel!=null&&!number(pit.refuel,0,100))return false;
 }
 return true;
}


export function validSavedRace(race){
  if(!record(race)||!record(race.track)||!text(race.track.id)||!text(race.track.name)||!number(race.track.length,1,1000000)||
    !Array.isArray(race.track.segments)||race.track.segments.length<2||race.track.segments.length>10000||
    !race.track.segments.every(segment=>record(segment)&&number(segment.start,0)&&number(segment.length,.001)&&number(segment.curvature,0)&&number(segment.angle,0))||
    !Array.isArray(race.track.coords)||race.track.coords.length<2||!race.track.coords.every(point=>Array.isArray(point)&&point.length===2&&point.every(value=>number(value)))||
    !integer(race.laps,1,100)||!integer(race.seed,0,4294967295)||!number(race.clock,0)||!integer(race.tick)||typeof race.finished!=='boolean'||
    !Array.isArray(race.log)||race.log.length>100||!Array.isArray(race.participants)||race.participants.length<2||race.participants.length>50||!unique(race.participants))return false;
  if(race.participants.filter(entry=>entry.player===true&&entry.id==='player').length!==1)return false;
  if(race.simulationVersion===2&&(!number(race.accumulator,0,60)||!number(race.reliability,0,6)||!number(race.wetness,0,1)||
    typeof race.softAllowed!=='boolean'||!['dry','rain','showers'].includes(race.forecast)||race.track.coords.length!==race.track.segments.length||
    (race.yellow!=null&&(!record(race.yellow)||!integer(race.yellow.section,0,race.track.segments.length-1)||!number(race.yellow.until,0)))||
    !race.participants.every(entry=>currentParticipantValid(entry,race))))return false;
  return race.participants.every(entry=>text(entry.name)&&specValid(entry.spec)&&(entry.setup==null||setupValid(entry.setup,entry.spec))&&
    number(entry.skill,0,100)&&number(entry.consistency,0,100)&&number(entry.distance)&&number(entry.speed,0,1000)&&integer(entry.gear,1,20)&&
    compounds.has(entry.tyre)&&number(entry.wear,0,100)&&number(entry.fuel,0,100)&&number(entry.condition,0,100)&&integer(entry.position,1,race.participants.length)&&
    (entry.finish===null||number(entry.finish,0))&&(entry.best===null||number(entry.best,0))&&integer(entry.pitCount)&&Array.isArray(entry.history)&&entry.history.length<=200&&entry.history.every(lapValid)&&
    (entry.pit===null||record(entry.pit)&&number(entry.pit.remaining))&&
    (entry.timing==null||Array.isArray(entry.timing)&&entry.timing.length<=200&&entry.timing.every(point=>record(point)&&number(point.distance)&&number(point.time,0)))&&
    (entry.bestSectors==null||Array.isArray(entry.bestSectors)&&entry.bestSectors.length===3&&entry.bestSectors.every(value=>value===null||number(value,0)))&&
    (entry.telemetry==null||record(entry.telemetry)&&record(entry.telemetry.losses)&&['traffic','tyres','errors','pits','fuel'].every(key=>number(entry.telemetry.losses[key],0))));
}

export function validCareerData(state){
  try{
    if(!record(state)||![1,2].includes(state.version)||!finiteData(state)||!record(state.team))return false;
    const team=state.team;
    if(!text(team.name,28)||!/^#[0-9a-f]{3}(?:[0-9a-f]{3})?$/i.test(team.color??'')||!integer(team.credits)||!integer(team.reputation)||!integer(team.season,1)||!integer(team.round,0,100)||!integer(team.points)||!integer(team.wins))return false;
    if(team.series!=null&&!['rookie','touring','gt','gold','elite'].includes(team.series))return false;
    if(!Array.isArray(state.garage)||!state.garage.length||state.garage.length>20||!unique(state.garage)||!state.garage.some(entry=>entry.id===state.activeCar))return false;
    if(!state.garage.every(entry=>models.has(entry.specId)&&number(entry.condition,0,100)&&integer(entry.engine??0,0,10)&&setupValid(entry.setup)&&entry.setup.carId===entry.specId&&Array.isArray(entry.saved)&&entry.saved.length<=100&&entry.saved.every(saved=>record(saved)&&setupValid(saved.setup??saved)&&(saved.setup??saved).carId===entry.specId)))return false;
    if(!Array.isArray(state.personnel)||!state.personnel.length||state.personnel.length>100||!unique(state.personnel)||!state.personnel.every(entry=>text(entry.name)&&roles.has(entry.role)&&number(entry.skill,0,100)&&integer(entry.wage,0,100000)&&
      (entry.role!=='Пилот'||number(entry.consistency,0,100))&&(entry.remaining==null||integer(entry.remaining,1,100))&&(entry.stamina==null||number(entry.stamina,0,100))))return false;
    if(state.driver!==null&&!state.personnel.some(entry=>entry.id===state.driver&&entry.role==='Пилот'))return false;
    if(!record(state.facilities)||!['garage','workshop','simulator'].every(key=>integer(state.facilities[key],1,10))||!record(state.research)||!['engine','reliability'].every(key=>integer(state.research[key],0,10)))return false;
    if(!Array.isArray(state.results)||state.results.length>10000||!Array.isArray(state.ledger)||state.ledger.length>1000)return false;
    if(!state.ledger.every(entry=>record(entry)&&typeof entry.label==='string'&&typeof entry.amount==='number'&&integer(Math.abs(entry.amount))))return false;
    if(!state.results.every(entry=>record(entry)&&integer(entry.season,1)&&integer(entry.round,1,100)&&integer(entry.place,1,50)&&(entry.specId==null||models.has(entry.specId))&&Array.isArray(entry.standings)&&entry.standings.length<=50&&entry.standings.every(standingValid)&&(entry.laps==null||Array.isArray(entry.laps)&&entry.laps.length<=200&&entry.laps.every(lapValid))))return false;
    if(state.grid!==null&&(!Array.isArray(state.grid)||!state.grid.length||state.grid.length>50||!unique(state.grid)||!state.grid.every(entry=>text(entry.name)&&(entry.time===null||number(entry.time,0)))))return false;
    if(state.race!==null&&!validSavedRace(state.race))return false;
    if(state.project!=null&&(!record(state.project)||!['engine','reliability'].includes(state.project.id)||!integer(state.project.remaining,1,20)))return false;
    if(state.construction!=null&&(!record(state.construction)||!['garage','workshop','simulator'].includes(state.construction.id)||!integer(state.construction.remaining,1,20)))return false;
    if(state.sponsor!=null&&(!record(state.sponsor)||!text(state.sponsor.id)||!text(state.sponsor.name)||!integer(state.sponsor.pay)||!integer(state.sponsor.bonus)||!integer(state.sponsor.goal,1,50)||!integer(state.sponsor.remaining,1,100)))return false;
    if(state.seasons!=null&&(!Array.isArray(state.seasons)||state.seasons.length>100||!state.seasons.every(entry=>record(entry)&&integer(entry.number,1)&&integer(entry.position,1,50)&&Array.isArray(entry.standings)&&entry.standings.length<=50&&entry.standings.every(seasonStandingValid)&&integer(entry.award))))return false;
    if(state.version===2){
      if(!unique(state.ledger)||!state.ledger.every(entry=>text(entry.type)&&text(entry.source)&&text(entry.recipient)&&integer(entry.step)&&integer(entry.balance)&&integer(entry.debt??0)))return false;
      if(!record(state.clock)||!integer(state.clock.rounds)||!record(state.finance)||!integer(state.finance.debt)||!Array.isArray(state.finance.advanceSeasons)||state.finance.advanceSeasons.some(season=>!integer(season,1)))return false;
      const advance=state.finance.advance;
      if(advance!==null&&(!record(advance)||!integer(advance.principal,1)||!integer(advance.interest)||!integer(advance.remaining,1,1950)||!integer(advance.installments,1,3)))return false;
      if(!record(state.factory)||!disciplines.every(key=>integer(state.factory[key],0,limits.factory))||!state.garage.every(car=>record(car.parts)&&disciplines.every(key=>integer(car.parts[key],0,limits.parts))))return false;
      if(!Array.isArray(state.projects)||state.projects.length>limits.projects||!unique(state.projects)||!state.projects.every(project=>text(project.name)&&['factory','part','research','training'].includes(project.kind)&&integer(project.remaining,1,20)&&integer(project.total,1,20)&&integer(project.cost)&&number(project.risk,0,1)&&
        (project.kind==='training'?driverStats.includes(project.key)&&text(project.driverId)&&number(project.gain,0,99):project.kind==='research'?['engine','reliability'].includes(project.key):disciplines.includes(project.key))))return false;
      if(!Array.isArray(state.history)||state.history.length>limits.history||!Array.isArray(state.achievements)||state.achievements.length>limits.achievements||!Array.isArray(state.decisions)||state.decisions.length>limits.decisions||!Array.isArray(state.resolvedDecisions)||!Array.isArray(state.settledEvents)||state.settledEvents.length>limits.settled||!integer(state.nextId,1))return false;
      if(!state.history.every(entry=>record(entry)&&integer(entry.step)&&text(entry.type)&&text(entry.title)&&typeof entry.detail==='string')||
        !state.achievements.every(entry=>record(entry)&&text(entry.id)&&text(entry.title)&&typeof entry.detail==='string'&&integer(entry.season,1)&&integer(entry.round,1,100))||
        !state.decisions.every(entry=>record(entry)&&text(entry.id)&&text(entry.title)&&typeof entry.detail==='string'&&Array.isArray(entry.options)&&entry.options.length<=10&&unique(entry.options)&&entry.options.every(option=>text(option.label)&&typeof option.effect==='string')))return false;
      if(state.opponents!=null&&(!Array.isArray(state.opponents)||state.opponents.length>10||!state.opponents.every(rivalValid)))return false;
      if(state.opponentLeagues!=null&&(!record(state.opponentLeagues)||Object.entries(state.opponentLeagues).some(([id,roster])=>!['rookie','touring','gt','gold','elite'].includes(id)||!Array.isArray(roster)||roster.length>10||!roster.every(rivalValid))))return false;
      if(!state.personnel.filter(person=>person.role==='Пилот').every(person=>record(person.stats)&&driverStats.every(key=>number(person.stats[key],1,99))&&integer(person.age,16,50)&&integer(person.xp,0,100000)&&number(person.potential,1,99)&&number(person.adaptation,0,100)))return false;
      if(!record(state.strategy)||!['save','normal','push'].includes(state.strategy.mode)||!compounds.has(state.strategy.compound)||!number(state.strategy.fuel,0,100)||(state.strategy.pitLap!==null&&!integer(state.strategy.pitLap,1,100))||!compounds.has(state.strategy.pitCompound)||!['eco','balanced','attack'].includes(state.strategy.powerMode))return false;
      if(!record(state.qualifyingOptions)||!['safe','balanced','attack'].includes(state.qualifyingOptions.mode)||!compounds.has(state.qualifyingOptions.compound))return false;
      if(state.settledEvents.some(id=>!text(id))||new Set(state.settledEvents).size!==state.settledEvents.length||state.resolvedDecisions.length>30)return false;
    }
    return true;
  }catch{return false;}
}

export function migrateCareerData(raw,universe){
  if(!validCareerData(raw))return null;
  if(universe&&(!Array.isArray(universe.cars)||raw.garage.some(car=>!universe.cars.some(spec=>spec.id===car.specId))))return null;
  try{
    const state=structuredClone(raw);
    const legacy=state.version===1;
    ensureManagement(state);
    if(legacy){
      const count=state.results.length;
      state.clock.rounds=Math.max(state.team.round,count);
      state.ledger=state.ledger.slice(0,limits.ledger).map((entry,index)=>({id:'legacy-'+index,amount:entry.amount,type:entry.amount>=0?'income':'expense',source:entry.amount>=0?'legacy':'team',recipient:entry.amount>=0?'team':'legacy',label:entry.label,eventId:null,step:0,balance:state.team.credits,debt:0,...entry}));
      state.settledEvents=state.results.map(result=>result.season+':'+(result.series??'rookie')+':'+result.round).slice(0,limits.settled);
    }
    state.results=state.results.filter((entry,index)=>index<limits.results||entry.season===state.team.season).slice(0,limits.results+10);
    state.seasons=state.seasons?.slice(0,limits.seasons)??[];
    if(state.race){
      const id=state.race.eventId??state.team.season+':'+state.team.series+':'+(state.team.round+1);
      if(state.race.finished&&(state.settledEvents.includes(id)||state.results.some(result=>result.eventId===id))){state.race=null;state.grid=null;state.gridFingerprint=null;state.screen='results';}
      else if(id!==state.team.season+':'+state.team.series+':'+(state.team.round+1))return null;
      else lockEventId(state.race,id);
    }
    return validCareerData(state)?state:null;
  }catch{return null;}
}
