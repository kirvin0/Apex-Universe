import {rivalEntries,settleOpponents} from './opponents.js';
import {currentSeries,seasonTable,roundForecast} from './series.js';
import {factorySetup,hardware,preset} from './tuning.js';
import {trackModel,createRace,qualifying} from './race.js';
import {validCareerData,migrateCareerData,validSavedRace} from './career-save.js';
import {ensureManagement,limits,addHistory,invalidatePreparation,awardAchievement,driverProfile,lockEventId} from './management-state.js';
import {transact,changeMoney,financialForecast,upkeepCost,racePrize,sponsorSettlement,requestAdvance,repayExpenseDebt,settleAdvance} from './economy.js';
import {facilityOptions,startConstruction,developmentOptions,projectQuote,beginDevelopment,trainingQuote,trainDriver,progressProjects,serviceCost,serviceQuote,serviceCar,applyDevelopment} from './development.js';
import {teamGoals,calendarItems,resolveDecision,refreshDecisions} from './progression.js';
export {changeMoney,financialForecast,requestAdvance,repayExpenseDebt,driverProfile};
export {facilityOptions,startConstruction,developmentOptions,projectQuote,beginDevelopment,trainingQuote,trainDriver,serviceCost,serviceQuote,serviceCar};
export {teamGoals,calendarItems,resolveDecision};
export const KEY='apex-manager-career-v1';
export const staff=[
 {id:'d1',name:'Лина Соколова',role:'Пилот',skill:72,consistency:70,cost:1100,wage:190},
 {id:'d2',name:'Марк Ковач',role:'Пилот',skill:80,consistency:62,cost:2000,wage:300},
 {id:'e1',name:'Елена Орлова',role:'Инженер',skill:77,cost:900,wage:150},
 {id:'m1',name:'Тимур Волков',role:'Механик',skill:80,cost:1000,wage:180},
 {id:'s1',name:'Анна Вега',role:'Стратег',skill:75,cost:900,wage:150},
 {id:'young',name:'Никита Левин',role:'Пилот',skill:54,consistency:60,age:19,potential:94,cost:600,wage:85},
 {id:'coach',name:'Вера Ланская',role:'Тренер',skill:74,cost:800,wage:120},
 {id:'commerce',name:'Павел Данилов',role:'Коммерческий директор',skill:75,cost:1000,wage:160}
];
export function initial(universe,name,color,difficulty='standard'){
 const spec=universe.cars.find(x=>x.id==='aurora');
 return ensureManagement({version:2,team:{name:String(name??'').trim().slice(0,28)||'APEX Racing',color,difficulty,credits:difficulty==='rookie'?6500:difficulty==='expert'?4000:5000,reputation:0,series:'rookie',season:1,round:0,points:0,wins:0},
 garage:[{id:'car1',specId:'aurora',condition:100,setup:factorySetup(spec),saved:[],engine:0}],activeCar:'car1',
 personnel:[{id:'starter',name:'Алексей Миронов',role:'Пилот',skill:62,consistency:72,wage:100},{id:'eng',name:'Ирина Белова',role:'Инженер',skill:55,wage:80},{id:'mech',name:'Денис Орлов',role:'Механик',skill:55,wage:80}],
 driver:'starter',sponsor:null,facilities:{garage:1,workshop:1,simulator:1},research:{engine:0,reliability:0},project:null,construction:null,grid:null,practice:null,race:null,results:[],seasons:[],ledger:[],screen:'hq'});
}
const BACKUP=KEY+'-backup',CORRUPT=KEY+'-corrupt';
export const migrateSave=(raw,u)=>migrateCareerData(raw,u);
export function validSave(s,u){return validCareerData(s)&&(!u||s.garage.every(car=>u.cars.some(spec=>spec.id===car.specId)));}
export function save(state){
 const snapshot=migrateSave(state);
 if(!snapshot)return false;
 try{
  const previous=localStorage.getItem(KEY);
  let known=null;
  try{known=previous?migrateSave(JSON.parse(previous)):null;}catch{}
  if(previous&&!known){
   const corrupt=localStorage.getItem(CORRUPT);
   if(corrupt!=null&&corrupt!==previous)return false;
   localStorage.setItem(CORRUPT,previous);
   if(!restoreBackup())localStorage.setItem(BACKUP,JSON.stringify(snapshot));
  }else localStorage.setItem(BACKUP,known?JSON.stringify(known):JSON.stringify(snapshot));
  localStorage.setItem(KEY,JSON.stringify(snapshot));
  return true;
 }catch{
  try{
   const previous=localStorage.getItem(KEY);
   if(previous&&localStorage.getItem(CORRUPT)==null){localStorage.setItem(CORRUPT,previous);return false;}
  }catch{}
  return false;
 }
}
export function restoreBackup(u){try{return migrateSave(JSON.parse(localStorage.getItem(BACKUP)),u);}catch{return null;}}
export function backupInfo(){const backup=restoreBackup();return backup?{available:true,teamName:backup.team.name,season:backup.team.season,round:backup.team.round+1,version:backup.version}:{available:false};}
export function load(u){try{const state=migrateSave(JSON.parse(localStorage.getItem(KEY)),u);if(state)return state;}catch{}return restoreBackup(u);}
export const sponsors=[
 {id:'fuel',name:'APEX Fuel',kind:'podium',pay:450,bonus:350,goal:3,length:3,rep:0,penalty:0},
 {id:'steady',name:'Northline Logistics',kind:'guaranteed',pay:500,bonus:0,goal:6,length:4,rep:0,penalty:0},
 {id:'vector',name:'Vector Dynamics',kind:'podium',pay:350,bonus:650,goal:3,length:4,rep:12,penalty:0},
 {id:'victory',name:'Victory Energy',kind:'win',pay:150,bonus:1300,goal:1,length:3,rep:10,penalty:0},
 {id:'risk',name:'Apex Performance',kind:'risky',pay:550,bonus:900,goal:2,length:3,rep:18,penalty:400},
 {id:'apex',name:'APEX Factory',kind:'long-term',pay:700,bonus:350,goal:3,length:6,rep:28,penalty:0}
];
export function signSponsor(state,id){
 const sponsor=sponsors.find(entry=>entry.id===id);
 if(!sponsor||state.race||state.sponsor||state.team.reputation<sponsor.rep)return false;
 ensureManagement(state);
 state.sponsor={...sponsor,remaining:sponsor.length,met:0,missed:0};
 addHistory(state,'sponsor','Подписан спонсор',sponsor.name+' · '+sponsor.length+' этапа · '+sponsor.pay+' CR за этап · бонус '+sponsor.bonus+' CR · штраф '+sponsor.penalty+' CR.');
 return true;
}
export function hire(s,id,{wage,rounds=6}={}){
 const candidate=staff.find(person=>person.id===id);
 if(!candidate||s.race||s.personnel.length>=limits.personnel||s.personnel.some(person=>person.id===id)||![3,6,9].includes(rounds))return false;
 const salary=wage??candidate.wage;
 const minimum=Math.ceil(candidate.wage*(rounds===3?1.12:rounds===9?.96:1)-Math.min(20,s.team.reputation));
 if(!Number.isInteger(salary)||salary<minimum||salary>candidate.wage*2)return false;
 if(!changeMoney(s,-candidate.cost,'Контракт · '+candidate.name))return false;
 const employee={...candidate,wage:salary,consistency:candidate.consistency||70,remaining:rounds,stamina:100};
 if(employee.role==='Пилот')Object.assign(employee,driverProfile(employee),{adaptation:70});
 s.personnel.push(employee);
 addHistory(s,'contract','Новый контракт',employee.name+' · '+salary+' CR за этап · '+rounds+' этапов.');
 return true;
}
export function renew(state,id){
 const employee=state.personnel.find(person=>person.id===id);
 if(state.race||!employee||employee.remaining==null||employee.remaining>3)return false;
 if(!changeMoney(state,-employee.wage,'Продление · '+employee.name))return false;
 employee.remaining+=6;
 addHistory(state,'contract','Контракт продлён',employee.name+' · ещё 6 этапов · выплата '+employee.wage+' CR.');
 return true;
}
export function buy(s,spec){
 if(s.race||!spec||!Number.isSafeInteger(spec.price)||spec.price<=0||!spec.phys||!Number.isFinite(spec.phys.base)||spec.phys.base<=0||!Number.isFinite(spec.phys.mass)||spec.phys.mass<=0||s.garage.length>=s.facilities.garage+1)return false;
 const setup=factorySetup(spec);
 if(!transact(s,-spec.price,'Автомобиль · '+spec.name,{type:'car-purchase',recipient:'dealer'}))return false;
 let serial=1;while(s.garage.some(car=>car.id==='car'+serial))serial++;
 s.garage.push({id:'car'+serial,specId:spec.id,condition:100,setup,saved:[],engine:0,paidPrice:spec.price,partsInvestment:0});ensureManagement(s);
 addHistory(s,'garage','Куплен автомобиль',spec.name+' · '+spec.price+' CR.');return true;
}
function ensureDriver(s){
 if(s.personnel.some(person=>person.id===s.driver&&person.role==='Пилот'))return;
 s.driver=s.personnel.find(person=>person.role==='Пилот')?.id??null;
 if(!s.driver){const reserve={id:'reserve',name:'Дежурный пилот',role:'Пилот',skill:52,consistency:68,wage:90};s.personnel.push({...reserve,...driverProfile(reserve),stamina:100});s.driver='reserve';}
}
export function releaseEmployee(s,id){
 const person=s.personnel.find(entry=>entry.id===id);
 if(!person||s.race||s.projects?.some(project=>project.staffId===id||project.driverId===id))return false;
 ensureManagement(s);
 const severance=person.remaining!=null?person.wage:0;
 if(severance&&!transact(s,-severance,'Расторжение · '+person.name,{type:'severance',recipient:person.id,allowDebt:true}))return false;
 s.personnel=s.personnel.filter(entry=>entry.id!==id);ensureDriver(s);invalidatePreparation(s);
 addHistory(s,'contract','Контракт расторгнут',person.name+' · компенсация '+severance+' CR.');return true;
}
export function carSaleQuote(s,u,id){
 const car=s.garage.find(entry=>entry.id===id),spec=u.cars.find(entry=>entry.id===car?.specId),remaining=s.garage.filter(entry=>entry.id!==id),allowed=currentSeries(s).cars;
 const reason=s.race?'Продажа недоступна во время гонки':!car||!spec?'Автомобиль не найден':s.garage.length<2?'Нельзя продать последнюю машину':id===s.activeCar?'Сначала выберите другую активную машину':s.projects?.some(project=>project.carId===id)?'На машину разрабатывается деталь':!remaining.some(entry=>allowed.includes(entry.specId))?'Сохраните хотя бы одну машину по регламенту текущей серии. Для смены класса сначала выберите новую серию.':'';
 const value=car&&spec?Math.max(0,Math.floor((car.paidPrice??spec.price)*.55*(.3+.7*car.condition/100)+(car.partsInvestment??0)*.2*car.condition/100)):0;
 return {available:!reason,reason,value};
}
export function sellCar(s,u,id){
 const car=s.garage.find(entry=>entry.id===id),spec=u.cars.find(entry=>entry.id===car?.specId),quote=carSaleQuote(s,u,id);
 if(!quote.available)return false;
 if(quote.value&&!transact(s,quote.value,'Продажа · '+spec.name,{type:'car-sale',source:'used-car-market'}))return false;
 s.garage=s.garage.filter(entry=>entry.id!==id);addHistory(s,'garage','Продан автомобиль',spec.name+' · '+quote.value+' CR.');return true;
}
export function context(s,u){
 ensureManagement(s);
 const car=s.garage.find(x=>x.id===s.activeCar),base=u.cars.find(x=>x.id===car.specId),spec=applyDevelopment(s,base,car),original=s.personnel.find(x=>x.id===s.driver&&x.role==='Пилот');
 const fatigue=(100-(original?.stamina??100))/10;
 const paceModifier=(s.facilities.simulator-1)*2-fatigue-(100-(original?.adaptation??100))*.03;
 const driver=original?{...original,stats:{...original.stats},paceModifier,concentrationModifier:fatigue?-fatigue*.6:0,skill:Math.max(1,Math.min(99,original.skill+(s.facilities.simulator-1)*2-fatigue-(100-original.adaptation)*.03))}:null;
 const championship=currentSeries(s);
 const chosenTrack=u.tracks.findIndex(entry=>entry.id===s.exhibition?.track);
 const track=trackModel(u.tracks[(Math.max(0,chosenTrack)+s.team.round)%u.tracks.length]);
 const eligible=u.cars.filter(x=>championship.cars.includes(x.id));
 const opponents=rivalEntries(s,eligible,track);
 const seed=1000+s.team.season*17+s.team.round;
 return {car,spec,driver,track,championship,cars:[spec,...opponents.map(entry=>entry.spec)],opponents,setup:car.setup,condition:car.condition,
   reliability:Math.min(6,s.research.reliability+(spec.managementEffects.reliabilityWear+spec.managementEffects.coolingWear)/.12),laps:championship.laps,seed,forecast:roundForecast(seed),teamColor:s.team.color,strategy:s.strategy,qualifyingOptions:s.qualifyingOptions};
}
export function inspect(c){const a=[];if(!c.driver)a.push('Назначьте пилота в разделе «Команда».');if(!c.championship.cars.includes(c.spec.id))a.push('Модель автомобиля не допущена в '+c.championship.name+'.');const ratios=hardware(c.spec).ratios;
 for(let i=2;i<=ratios.length;i++)if(c.setup.values['gear'+i]>=c.setup.values['gear'+(i-1)]){a.push('Передаточные числа должны уменьшаться. Исправьте трансмиссию в разделе «Тюнинг».');break;}
 if(c.car.condition<30)a.push('Состояние автомобиля ниже 30%. Проведите обслуживание в гараже.');if(!c.championship.soft&&c.setup.compound==='soft')a.push('Регламент серии запрещает шины Soft.');return a;}
function preparationFingerprint(s){
 const car=s.garage.find(car=>car.id===s.activeCar);
 return JSON.stringify({activeCar:s.activeCar,car:{id:car?.id,specId:car?.specId,condition:car?.condition,engine:car?.engine,parts:car?.parts,setup:car?.setup},driver:s.personnel.find(person=>person.id===s.driver),research:s.research,factory:s.factory,facilities:s.facilities,series:s.team.series,season:s.team.season,round:s.team.round,qualifyingOptions:s.qualifyingOptions});
}
export function practice(s,u){
 if(s.race)return null;
 const c=context(s,u);if(inspect(c).length)return null;
 const engineerSkill=s.personnel.filter(p=>p.role==='Инженер').reduce((best,p)=>Math.max(best,p.skill),0);
 const feedback=c.driver.stats?.feedback??c.driver.skill;
 const count=Math.max(2,Math.min(7,2+Math.floor(Math.max(0,feedback-50)/15)+Math.floor(Math.max(0,engineerSkill-50)/25)+(s.facilities.simulator-1)));
 const candidates=[['current','Текущий сетап'],['track','Профиль трассы'],['balanced','Заводской баланс'],['acceleration','Разгон'],['speed','Скорость'],['grip','Сцепление'],['stable','Стабильность']].slice(0,count);
 const comparisons=candidates.map(([id,name])=>{
  const setup=id==='current'?structuredClone(c.setup):preset(c.spec,c.setup,id,c.track.id);
  const measurement=qualifying({...c,setup});
  return {id,name,time:measurement.find(p=>p.id==='player')?.time,setup};
 }).filter(entry=>Number.isFinite(entry.time));
 const current=comparisons.find(entry=>entry.id==='current'),best=[...comparisons].sort((a,b)=>a.time-b.time||a.id.localeCompare(b.id))[0];
 if(!current||!best)return null;
 const improved=best.time<current.time-.03;
 s.practice={time:current.time,track:c.track.name,comparisons:comparisons.map(({setup,...entry})=>entry),feedbackSkill:feedback,engineerSkill,recommendedPreset:improved?best.id:null,recommendedTime:best.time,recommendedSetup:improved?best.setup:null,fingerprint:preparationFingerprint(s),feedback:improved?'Сравнили '+comparisons.length+' конфигурации. «'+best.name+'» быстрее на '+(current.time-best.time).toFixed(2)+' с на измеренном круге.':'Сравнили '+comparisons.length+' конфигурации. Текущий сетап показал лучший или близкий результат.'};
 return s.practice;
}
export function applyPracticeRecommendation(s,u){
 const data=s.practice;
 if(s.race||!data?.recommendedSetup||data.fingerprint!==preparationFingerprint(s))return false;
 const c=context(s,u);if(data.recommendedSetup.carId!==c.spec.id)return false;
 c.car.setup=structuredClone(data.recommendedSetup);invalidatePreparation(s);return true;
}
export function qualify(s,u){const c=context(s,u);if(s.race||inspect(c).length)return null;s.grid=qualifying({...c,qualifyingOptions:s.qualifyingOptions});s.gridFingerprint=preparationFingerprint(s);return s.grid;}
export function startRace(s,u){const c=context(s,u);if(s.race||!s.grid||inspect(c).length)return false;if(s.gridFingerprint&&s.gridFingerprint!==preparationFingerprint(s)){invalidatePreparation(s);return false;}s.race=createRace({...c,grid:s.grid.map(x=>x.id),strategy:s.strategy,qualifyingOptions:s.qualifyingOptions});lockEventId(s.race,s.team.season+':'+c.championship.id+':'+(s.team.round+1));s.race.careerEvent={season:s.team.season,round:s.team.round,series:c.championship.id,carId:c.car.id,driverId:s.driver,strategy:structuredClone(s.strategy)};s.race.softAllowed=c.championship.soft;s.race.strategistSkill=s.personnel.filter(x=>x.role==='Стратег').reduce((a,x)=>Math.max(a,x.skill),0);s.race.mechanicSkill=s.personnel.filter(x=>x.role==='Механик').reduce((a,x)=>Math.max(a,x.skill),0);return true;}
export function finish(s){
 if(!s.race?.finished||!validSave(s))return false;
 try{
  const draft=structuredClone(s);
  if(!settleRace(draft)||!validSave(draft))return false;
  for(const key of Object.keys(s))if(!(key in draft))delete s[key];
  for(const field of ['personnel','garage','opponents']){
   if(!Array.isArray(s[field])||!Array.isArray(draft[field]))continue;
   const existing=new Map(s[field].map(entry=>[entry.id,entry]));
   draft[field]=draft[field].map(entry=>{const prior=existing.get(entry.id);if(!prior)return entry;Object.assign(prior,entry);return prior;});
  }
  for(const field of ['team','facilities','factory','research','finance','clock'])if(s[field]&&draft[field]){Object.assign(s[field],draft[field]);draft[field]=s[field];}
  Object.assign(s,draft);return true;
 }catch{return false;}
}
function settleRace(s){
 if(!s.race?.finished||!validSavedRace(s.race))return false;
 ensureManagement(s);
 const championship=currentSeries(s);
 if(s.race.careerEvent&&(s.race.careerEvent.season!==s.team.season||s.race.careerEvent.round!==s.team.round||s.race.careerEvent.series!==championship.id))return false;
 const eventId=s.race.eventId??s.team.season+':'+championship.id+':'+(s.team.round+1);
 if(s.settledEvents.includes(eventId)||s.results.some(result=>result.eventId===eventId))return false;
 if(eventId!==s.team.season+':'+championship.id+':'+(s.team.round+1))return false;
 const p=s.race.participants.find(x=>x.player),place=p.position,finished=p.finish!==null;
 const voluntary=p.voluntaryRetirement===true;
 const prize=voluntary?0:racePrize(championship,place,finished),points=finished?([25,18,15,12,10,8][place-1]??0):0;
 const sponsorship=sponsorSettlement(s,place,finished);if(voluntary)sponsorship.income=0;const sponsor=sponsorship.income;
 const wages=s.personnel.reduce((n,x)=>n+x.wage,0),upkeep=upkeepCost(s),entryFee=championship.entryFee??0;
 s.settledEvents.unshift(eventId);s.settledEvents=s.settledEvents.slice(0,limits.settled);
 s.clock.rounds++;
 transact(s,prize,'Призовые'+(finished?'':' · сход'),{id:eventId+':prize',type:'prize',source:championship.id,eventId});
 if(sponsor)transact(s,sponsor,'Спонсор · '+s.sponsor.name,{id:eventId+':sponsor',type:'sponsor',source:s.sponsor.id,eventId});
 const advanceRepayment=settleAdvance(s,eventId);
 const paid=Math.min(s.team.credits,wages);
 transact(s,-wages,'Зарплата команды',{id:eventId+':wages',type:'wages',recipient:'personnel',eventId,allowDebt:true});
 transact(s,-upkeep,'Содержание базы',{id:eventId+':upkeep',type:'upkeep',recipient:'base',eventId,allowDebt:true});
 if(s.baseEconomyRemaining)s.baseEconomyRemaining--;
 transact(s,-entryFee,'Заявочный взнос · '+championship.name,{id:eventId+':entry',type:'entry-fee',recipient:championship.id,eventId,allowDebt:true});
 if(sponsorship.penalty)transact(s,-sponsorship.penalty,'Штраф · обязательства спонсора',{id:eventId+':sponsor-penalty',type:'sponsor-penalty',recipient:s.sponsor.id,eventId,allowDebt:true});
 const activeCar=s.garage.find(x=>x.id===(s.race.careerEvent?.carId??s.activeCar)),driverId=s.race.careerEvent?.driverId??s.driver,driver=s.personnel.find(person=>person.id===driverId);
 activeCar.condition=p.condition;
 s.team.points+=points;s.team.reputation=Math.min(1000,s.team.reputation+(finished?Math.max(1,7-place):0));if(place===1&&finished)s.team.wins++;
 const result={eventId,step:s.clock.rounds,season:s.team.season,round:s.team.round+1,track:s.race.track.name,trackId:s.race.track.id,series:championship.id,carId:activeCar.id,specId:activeCar.specId,driverId,driverName:driver?.name??p.name,condition:p.condition,laps:p.history,pitCount:p.pitCount,place,finished,voluntaryRetirement:voluntary,prize,sponsor,wages:paid,wagesDue:wages,upkeep,entryFee,advanceRepayment,sponsorPenalty:sponsorship.penalty,points,best:p.best,strategy:s.race.careerEvent?.strategy??structuredClone(s.strategy),totalTime:p.finish,finances:{prize,sponsor,wagesDue:wages,wagesPaid:paid,upkeep,entryFee,advanceRepayment,sponsorPenalty:sponsorship.penalty,debt:s.finance.debt,balance:s.team.credits},standings:[...s.race.participants].sort((a,b)=>a.position-b.position).map(x=>({id:x.id,name:x.name,driverName:x.driverName??x.name,specId:x.spec?.id,position:x.position,time:x.finish,best:x.best,laps:x.history?.length??0,history:x.history,bestSectors:x.bestSectors??null,sectors:x.sectors??x.bestSectors??null}))};
 for(const key of ['telemetry','bestSectors','sectorHistory','losses','errors','overtakes','pitTime','retirementReason'])if(p[key]!==undefined)result[key]=structuredClone(p[key]);
 s.results.unshift(result);s.results=s.results.slice(0,limits.results);
 addHistory(s,'race',finished?'Этап завершён · P'+place:'Сход с дистанции',s.race.track.name+' · '+prize+' CR призовых · расходы '+(wages+upkeep+entryFee+sponsorship.penalty+advanceRepayment)+' CR.');
 if(finished)awardAchievement(s,'first-finish','Первый финиш','Команда завершила этап.');
 if(finished&&place<=3)awardAchievement(s,'first-podium','Первый подиум','Команда финишировала в тройке.');
 if(finished&&place===1){awardAchievement(s,'first-win','Первая победа','Команда выиграла этап.');if(championship.id==='gold')awardAchievement(s,'gold-win','Победа в Gold','Команда выиграла гонку лиги Gold.');if((activeCar.paidPrice??p.spec.price??0)<=11000)awardAchievement(s,'budget-win','Бюджетный победитель','Победа на автомобиле стоимостью до 11 000 CR.');}
 for(const employee of s.personnel){
   if(employee.remaining!=null)employee.remaining--;
   if(employee.role==='Пилот'){
    employee.stamina=employee.id===driverId?Math.max(45,(employee.stamina??100)-8):Math.min(100,(employee.stamina??100)+15);
    employee.xp=Math.min(100000,employee.xp+(employee.id===driverId?(finished?80:30):15));
    employee.adaptation=Math.min(100,employee.adaptation+10);
   }
 }
 s.personnel=s.personnel.filter(employee=>employee.remaining==null||employee.remaining>0);
 if(!s.personnel.some(employee=>employee.id===s.driver)){
   s.driver=s.personnel.find(employee=>employee.role==='Пилот')?.id??null;
   if(!s.driver){
     const reserve={id:'reserve',name:'Дежурный пилот',role:'Пилот',skill:52,consistency:68,wage:90};Object.assign(reserve,driverProfile(reserve),{stamina:100});s.personnel.push(reserve);
     s.driver='reserve';
   }
 }
 if(s.sponsor){s.sponsor.met=(s.sponsor.met??0)+Number(sponsorship.met);s.sponsor.missed=(s.sponsor.missed??0)+Number(!sponsorship.met);if(--s.sponsor.remaining<=0){addHistory(s,'sponsor','Контракт завершён',s.sponsor.name+' · выполнено целей: '+s.sponsor.met+'.');s.sponsor=null;}}
 if(s.construction&&--s.construction.remaining<=0){s.facilities[s.construction.id]=Math.min(limits.facility,s.facilities[s.construction.id]+1);s.construction=null;}
 progressProjects(s);
 s.team.round++;if(s.project){s.project.remaining--;if(s.project.remaining<=0){s.research[s.project.id]=Math.min(limits.research,s.research[s.project.id]+1);s.project=null;}}
 if(s.team.round>=championship.rounds){
   const standings=seasonTable(s);
   const position=standings.findIndex(entry=>entry.id==='player')+1;
   const award=Math.round(championship.reward*(500+s.team.points*7+(position===1&&s.team.points>0?550:0)));
   s.seasons??=[];
   s.seasons.unshift({number:s.team.season,series:championship.id,position,standings,award});
   s.seasons=s.seasons.slice(0,limits.seasons);
   transact(s,award,'Итог сезона · '+championship.name,{id:eventId+':season',type:'season-award',source:championship.id,eventId});
   if(position===1&&s.team.points>0)awardAchievement(s,'champion-'+championship.id,'Чемпион · '+championship.league,'Первое место в итоговой таблице '+championship.name+'.');
   for(const employee of s.personnel)if(employee.role==='Пилот')employee.age=Math.min(50,employee.age+1);
   s.team.season++;s.team.round=0;s.team.points=0;
 }
 settleOpponents(s,s.race.participants,championship.reward);
 s.race=null;invalidatePreparation(s);refreshDecisions(s);s.screen='results';return true;
}
