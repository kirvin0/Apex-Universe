import {rivalEntries,settleOpponents} from './opponents.js';
import {currentSeries,seasonTable,roundForecast} from './series.js';
import {factorySetup,hardware} from './tuning.js';
import {trackModel,createRace,qualifying} from './race.js';
export const KEY='apex-manager-career-v1';
export const staff=[
 {id:'d1',name:'Лина Соколова',role:'Пилот',skill:72,consistency:70,cost:1100,wage:190},
 {id:'d2',name:'Марк Ковач',role:'Пилот',skill:80,consistency:62,cost:2000,wage:300},
 {id:'e1',name:'Елена Орлова',role:'Инженер',skill:77,cost:900,wage:150},
 {id:'m1',name:'Тимур Волков',role:'Механик',skill:80,cost:1000,wage:180},
 {id:'s1',name:'Анна Вега',role:'Стратег',skill:75,cost:900,wage:150}
];
export function initial(universe,name,color,difficulty='standard'){
 const spec=universe.cars.find(x=>x.id==='aurora');
 return {version:1,team:{name:name.trim().slice(0,28)||'APEX Racing',color,difficulty,credits:difficulty==='rookie'?6500:difficulty==='expert'?4000:5000,reputation:0,series:'rookie',season:1,round:0,points:0,wins:0},
 garage:[{id:'car1',specId:'aurora',condition:100,setup:factorySetup(spec),saved:[],engine:0}],activeCar:'car1',
 personnel:[{id:'starter',name:'Алексей Миронов',role:'Пилот',skill:62,consistency:72,wage:100},{id:'eng',name:'Ирина Белова',role:'Инженер',skill:55,wage:80},{id:'mech',name:'Денис Орлов',role:'Механик',skill:55,wage:80}],
 driver:'starter',sponsor:null,facilities:{garage:1,workshop:1,simulator:1},research:{engine:0,reliability:0},project:null,grid:null,practice:null,race:null,results:[],ledger:[],screen:'hq'};
}
export function save(s){localStorage.setItem(KEY,JSON.stringify(s));}
export function validSave(s){return !!(s?.version===1&&s.team&&typeof s.team.credits==='number'&&Array.isArray(s.garage)&&s.garage.length&&s.garage.some(x=>x.id===s.activeCar)&&Array.isArray(s.personnel)&&s.facilities&&s.research&&Array.isArray(s.ledger)&&Array.isArray(s.results));}
export function load(){try{const s=JSON.parse(localStorage.getItem(KEY));return validSave(s)?s:null;}catch{return null;}}
export function changeMoney(s,amount,label){if(s.team.credits+amount<0)return false;s.team.credits+=amount;s.ledger.unshift({label,amount});s.ledger=s.ledger.slice(0,35);return true;}
export const sponsors=[
 {id:'fuel',name:'APEX Fuel',pay:450,bonus:350,goal:3,length:3,rep:0},
 {id:'vector',name:'Vector Dynamics',pay:700,bonus:950,goal:2,length:4,rep:12},
 {id:'apex',name:'APEX Factory',pay:1150,bonus:2100,goal:1,length:5,rep:28}
];
export function signSponsor(state,id){
 const sponsor=sponsors.find(entry=>entry.id===id);
 if(!sponsor||state.sponsor||state.team.reputation<sponsor.rep)return false;
 state.sponsor={...sponsor,remaining:sponsor.length};
 return true;
}
export function hire(s,id,{wage,rounds=6}={}){
 const candidate=staff.find(person=>person.id===id);
 if(!candidate||s.personnel.some(person=>person.id===id)||![3,6,9].includes(rounds))return false;
 const salary=wage??candidate.wage;
 const minimum=Math.ceil(candidate.wage*(rounds===3?1.12:rounds===9?.96:1)-Math.min(20,s.team.reputation));
 if(!Number.isInteger(salary)||salary<minimum||salary>candidate.wage*2)return false;
 if(!changeMoney(s,-candidate.cost,'Контракт · '+candidate.name))return false;
 s.personnel.push({...candidate,wage:salary,consistency:candidate.consistency||70,remaining:rounds,stamina:100});
 return true;
}
export function renew(state,id){
 const employee=state.personnel.find(person=>person.id===id);
 if(!employee||employee.remaining==null||employee.remaining>3)return false;
 if(!changeMoney(state,-employee.wage,'Продление · '+employee.name))return false;
 employee.remaining+=6;
 return true;
}
export function buy(s,spec){if(!spec||s.garage.length>=s.facilities.garage+1||!changeMoney(s,-spec.price,'Автомобиль · '+spec.name))return false;s.garage.push({id:'car'+Date.now(),specId:spec.id,condition:100,setup:factorySetup(spec),saved:[],engine:0});return true;}
export function context(s,u){
 const car=s.garage.find(x=>x.id===s.activeCar),base=u.cars.find(x=>x.id===car.specId),spec={...base,stockPhys:base.phys,phys:{...base.phys,base:base.phys.base*(1+s.research.engine*.025+(car.engine||0)*.04)}},original=s.personnel.find(x=>x.id===s.driver&&x.role==='Пилот');
 const fatigue=(100-(original?.stamina??100))/10;
 const driver=original?{...original,skill:Math.min(95,original.skill+(s.facilities.simulator-1)*2-fatigue)}:null;
 const championship=currentSeries(s);
 const chosenTrack=u.tracks.findIndex(entry=>entry.id===s.exhibition?.track);
 const track=trackModel(u.tracks[(Math.max(0,chosenTrack)+s.team.round)%u.tracks.length]);
 const eligible=u.cars.filter(x=>championship.cars.includes(x.id));
 const opponents=rivalEntries(s,eligible,track);
 const seed=1000+s.team.season*17+s.team.round;
 return {car,spec,driver,track,championship,cars:[spec,...opponents.map(entry=>entry.spec)],opponents,setup:car.setup,condition:car.condition,
   reliability:s.research.reliability,laps:championship.laps,seed,forecast:roundForecast(seed),teamColor:s.team.color};
}
export function inspect(c){const a=[];if(!c.driver)a.push('Назначьте пилота в разделе «Команда».');if(!c.championship.cars.includes(c.spec.id))a.push('Модель автомобиля не допущена в '+c.championship.name+'.');const ratios=hardware(c.spec).ratios;
 for(let i=2;i<=ratios.length;i++)if(c.setup.values['gear'+i]>=c.setup.values['gear'+(i-1)]){a.push('Передаточные числа должны уменьшаться. Исправьте трансмиссию в разделе «Тюнинг».');break;}
 if(c.car.condition<30)a.push('Состояние автомобиля ниже 30%. Проведите обслуживание в гараже.');if(!c.championship.soft&&c.setup.compound==='soft')a.push('Регламент серии запрещает шины Soft.');return a;}
export function practice(s,u){const c=context(s,u);if(inspect(c).length)return null;const q=qualifying(c),p=q.find(x=>x.id==='player');s.practice={time:p.time,track:c.track.name,feedback:c.setup.values.finalDrive<hardware(c.spec).finalDrive*.9?'Передачи длинные для медленных выходов. Попробуйте увеличить главную пару.':'Пилот отмечает сбалансированную трансмиссию. Проверьте ресурс шин.'};return s.practice;}
export function qualify(s,u){const c=context(s,u);if(inspect(c).length)return null;s.grid=qualifying(c);return s.grid;}
export function startRace(s,u){const c=context(s,u);if(s.race||!s.grid||inspect(c).length)return false;s.race=createRace({...c,grid:s.grid.map(x=>x.id)});s.race.softAllowed=c.championship.soft;s.race.strategistSkill=s.personnel.filter(x=>x.role==='Стратег').reduce((a,x)=>Math.max(a,x.skill),0);s.race.mechanicSkill=s.personnel.filter(x=>x.role==='Механик').reduce((a,x)=>Math.max(a,x.skill),0);return true;}
export function finish(s){
 if(!s.race?.finished)return false;
 const championship=currentSeries(s);
 const p=s.race.participants.find(x=>x.player),place=p.position;
 const prize=Math.round(([2600,1900,1500,1100,850,650][place-1]||500)*championship.reward);
 const points=p.finish==null?0:[25,18,15,12,10,8][place-1]||0;
 const sponsor=s.sponsor?s.sponsor.pay+(place<=(s.sponsor.goal??3)?s.sponsor.bonus:0):0;
 changeMoney(s,prize,'Призовые');if(sponsor)changeMoney(s,sponsor,'Спонсор');
 const wages=s.personnel.reduce((n,x)=>n+x.wage,0),paid=Math.min(s.team.credits,wages);
 changeMoney(s,-paid,'Зарплата команды');s.garage.find(x=>x.id===s.activeCar).condition=p.condition;
 s.team.points+=points;s.team.reputation+=Math.max(1,7-place);if(place===1)s.team.wins++;
 s.results.unshift({season:s.team.season,round:s.team.round+1,track:s.race.track.name,series:championship.id,laps:p.history,pitCount:p.pitCount,place,prize,sponsor,wages:paid,points,best:p.best,standings:[...s.race.participants].sort((a,b)=>a.position-b.position).map(x=>({id:x.id,name:x.name,position:x.position,time:x.finish,best:x.best}))});
 for(const employee of s.personnel){
   if(employee.remaining!=null)employee.remaining--;
   if(employee.role==='Пилот')employee.stamina=employee.id===s.driver?Math.max(65,(employee.stamina??100)-8):Math.min(100,(employee.stamina??100)+15);
 }
 s.personnel=s.personnel.filter(employee=>employee.remaining==null||employee.remaining>0);
 if(!s.personnel.some(employee=>employee.id===s.driver)){
   s.driver=s.personnel.find(employee=>employee.role==='Пилот')?.id??null;
   if(!s.driver){
     s.personnel.push({id:'reserve',name:'Дежурный пилот',role:'Пилот',skill:52,consistency:68,wage:90});
     s.driver='reserve';
   }
 }
 if(s.sponsor?.remaining!=null&&--s.sponsor.remaining===0)s.sponsor=null;
 if(s.construction&&--s.construction.remaining===0){s.facilities[s.construction.id]++;s.construction=null;}
 s.team.round++;if(s.project){s.project.remaining--;if(s.project.remaining<=0){s.research[s.project.id]++;s.project=null;}}
 if(s.team.round>=championship.rounds){
   const standings=seasonTable(s);
   const position=standings.findIndex(entry=>entry.id==='player')+1;
   const award=Math.round(championship.reward*(2200+s.team.points*22+(position===1?3000:0)));
   s.seasons??=[];
   s.seasons.unshift({number:s.team.season,series:championship.id,position,standings,award});
   changeMoney(s,award,'Итог сезона · '+championship.name);
   s.team.season++;s.team.round=0;s.team.points=0;
 }
 settleOpponents(s,s.race.participants,championship.reward);
 s.race=null;s.grid=null;s.practice=null;s.screen='results';return true;
}
