import {factorySetup,preset} from './tuning.js';

const templates=[
 {name:'Vector Dynamics',driver:'Ковач',skill:68,consistency:70,style:'attack',capital:12500,preferred:1,color:'#7d94aa',engineering:2,potential:88},
 {name:'Scuderia Bianca',driver:'Бьянки',skill:62,consistency:83,style:'balanced',capital:8500,preferred:0,color:'#a17370',engineering:2,potential:89},
 {name:'Shinkansen Racing',driver:'Сато',skill:72,consistency:66,style:'youth',capital:10000,preferred:0,color:'#7a9d93',engineering:1,potential:96},
 {name:'Orbite Sport',driver:'Обри',skill:59,consistency:80,style:'economy',capital:6500,preferred:0,color:'#b1a07b',engineering:3,potential:85},
 {name:'Nordwerk',driver:'Нордстрём',skill:66,consistency:77,style:'balanced',capital:11500,preferred:1,color:'#8d82a3',engineering:2,potential:90},
];
const clamp=(value,min,max)=>Math.max(min,Math.min(max,value));
const finite=(value,fallback)=>Number.isFinite(value)?value:fallback;
const stats=['qualifying','pace','overtaking','defending','tyreManagement','wetWeather','feedback','concentration'];
const disciplines=['power','chassis','brakes','aero','reliability'];
function record(rival,type,amount,detail){
 rival.history.push({round:rival.rounds,type,amount,balance:rival.credits,detail});rival.history=rival.history.slice(-120);
}
function income(rival,amount,type,detail){
 amount=Math.max(0,Math.round(amount));rival.credits+=amount;rival.totalIncome+=amount;record(rival,type,amount,detail);
}
function spend(rival,amount,type,detail){
 amount=Math.max(0,Math.round(amount));if(rival.credits<amount)return false;
 rival.credits-=amount;rival.totalSpent+=amount;record(rival,type,amount===0?0:-amount,detail);return true;
}
function payDue(rival,amount,type,detail){
 const paid=Math.min(rival.credits,amount);spend(rival,paid,type,detail);
 if(paid<amount){rival.debt+=amount-paid;record(rival,'arrears',0,type+' · '+(amount-paid)+' CR');}
}
function purchase(rival,spec,{required=false}={}){
 if(!spec||rival.specId===spec.id)return false;
 const price=Math.max(0,Math.round(spec.price));
 const sale=rival.stockSpec?Math.floor(rival.paidPrice*.38*(.35+.65*rival.condition/100)):0;
 const shortfall=Math.max(0,price-rival.credits-sale);
 // A regulation change can be financed with a recorded, capped vehicle loan.
 // The principal is later repaid from race income before discretionary spending.
 if(shortfall&&(!required||rival.debt+shortfall>price))return false;
 if(sale)income(rival,sale,'car-sale',rival.specId);
 if(shortfall){income(rival,shortfall,'vehicle-loan',spec.id);rival.debt+=shortfall;}
 if(!spend(rival,price,'car-purchase',spec.id))return false;
 rival.specId=spec.id;rival.stockSpec=structuredClone(spec);rival.paidPrice=price;rival.condition=100;
 rival.development=Object.fromEntries(disciplines.map(key=>[key,0]));return true;
}
function newRival(template,index,old,market){
 const skill=clamp(finite(old?.driver?.skill,template.skill),0,100),consistency=clamp(template.consistency,0,100);
 const potential=Math.max(template.potential,consistency);
 const profile=Object.fromEntries(stats.map(key=>[key,clamp(finite(old?.driver?.stats?.[key],key==='concentration'?consistency:
  key==='overtaking'?skill+(template.style==='attack'?9:template.style==='youth'?5:-3):
  key==='defending'?skill+(template.style==='balanced'?8:0):key==='tyreManagement'?skill+(template.style==='economy'?14:-2):
  key==='wetWeather'?skill+(index%2?3:-4):key==='feedback'?skill+template.engineering*3:skill),0,potential)]));
 const rival={version:2,id:'r'+index,name:template.name,color:template.color,style:template.style,reputation:12+index*3,
  credits:0,totalIncome:0,totalSpent:0,debt:Math.max(0,Math.round(finite(old?.debt,0))),condition:clamp(finite(old?.condition,100),0,100),rounds:0,
  driver:{name:template.driver,skill,consistency,stats:profile,potential,age:template.style==='youth'?21:28+index,xp:0,adaptation:100,wage:160+index*15},
  engineering:old?.engineer?2:template.engineering,base:{level:1},development:Object.fromEntries(disciplines.map(key=>[key,0])),
  specId:null,stockSpec:null,paidPrice:0,history:[],tactics:{mode:template.style==='attack'||template.style==='youth'?'push':template.style==='economy'?'save':'normal',powerMode:'normal'}};
 const cheapest=market[0],capital=old?Math.max(0,Math.round(finite(old.credits,1700))):template.capital+cheapest.price;
 income(rival,capital,'opening-capital','Стартовый капитал организации');
 const wanted=old?.specId?market.find(spec=>spec.id===old.specId):market[Math.min(template.preferred,market.length-1)];
 const affordable=wanted&&wanted.price<=rival.credits-1200?wanted:cheapest;
 purchase(rival,affordable,{required:true});
 return rival;
}
function ensureRivals(state,eligible){
 const division=state.team.series??'rookie';
 state.opponentLeagues??={};state.opponentSeries??=division;
 if(state.opponentSeries!==division){
  if(state.opponents?.length)state.opponentLeagues[state.opponentSeries]=state.opponents;
  state.opponents=state.opponentLeagues[division]??null;
  delete state.opponentLeagues[division];state.opponentSeries=division;
 }

 const market=[...eligible].sort((a,b)=>a.price-b.price||a.id.localeCompare(b.id));
 if(!market.length)return [];
 state.rivalMarket=structuredClone(market);
 state.opponents=templates.map((template,index)=>{
  const old=state.opponents?.[index];
  const rival=old?.version===2&&old.driver?.stats&&old.stockSpec?old:newRival(template,index,old,market);
  if(!market.some(spec=>spec.id===rival.specId))purchase(rival,market[0],{required:true});
  return rival;
 });
 return state.opponents;
}
function developedSpec(rival){
 const base=rival.stockSpec,stock=base.stockPhys??base.phys,levels=rival.development;
 return {...structuredClone(base),stockPhys:structuredClone(stock),phys:{...base.phys,
  base:base.phys.base*(1+levels.power*.015),grip:base.phys.grip*(1+levels.chassis*.012),brake:base.phys.brake*(1+levels.brakes*.016),
  down:base.phys.down*(1+levels.aero*.045),mass:base.phys.mass*(1-levels.chassis*.002)},
  managementEffects:{transmissionEfficiency:1+Math.min(6,levels.power)*.004,coolingWear:0,reliabilityWear:Math.min(.33,levels.reliability*.045)}};
}
export function rivalEntries(state,eligible,track){
 return ensureRivals(state,eligible).map(rival=>{
  const spec=developedSpec(rival),driver=rival.driver;
  const setup=preset(spec,factorySetup(spec),rival.engineering>=2?'track':'balanced',track.id);
  return {id:rival.id,name:rival.name,driverName:driver.name,color:rival.color,spec,setup,skill:driver.skill,consistency:driver.consistency,
   stats:structuredClone(driver.stats),adaptation:driver.adaptation,condition:rival.condition,reliability:rival.development.reliability*.45,
   mechanicSkill:Math.min(95,45+rival.engineering*8+rival.base.level*3),mode:rival.tactics.mode,powerMode:rival.tactics.powerMode};
 });
}
function train(rival){
 const profile=rival.driver,preferred=rival.style==='youth'?['pace','qualifying','concentration','overtaking']:rival.style==='economy'?['tyreManagement','concentration','wetWeather']:['pace','concentration','defending','qualifying'];
 const key=preferred[(Math.floor(rival.rounds/2)-1+preferred.length)%preferred.length];
 if(profile.stats[key]>=profile.potential)return false;
 const cost=380+Math.floor(profile.stats[key])*4;
 if(!spend(rival,cost,'training',key))return false;
 profile.stats[key]=Math.min(profile.potential,profile.stats[key]+(rival.style==='youth'?1.8:1.1));
 profile.skill=(profile.stats.pace+profile.stats.qualifying)/2;profile.consistency=profile.stats.concentration;profile.xp+=80;
 return true;
}
function develop(rival){
 const order=rival.style==='attack'?['power','aero','brakes','chassis','reliability']:rival.style==='economy'?['reliability','chassis','brakes','power','aero']:['chassis','brakes','aero','power','reliability'];
 const permitted=Math.min(6,rival.base.level+2);
 const key=[...order].sort((a,b)=>rival.development[a]-rival.development[b]||order.indexOf(a)-order.indexOf(b)).find(item=>rival.development[item]<permitted);
 if(!key)return false;
 const cost=950+rival.development[key]*750;
 if(!spend(rival,cost,'development',key))return false;
 rival.development[key]++;return true;
}
function signDriver(rival,reserve){
 const hires=rival.hires??0;if(hires>=2)return false;
 const index=Number(rival.id.slice(1)),template=templates[index];
 const pace=Math.min(97,template.skill+12+hires*6),potential=Math.min(99,Math.max(template.potential,pace+5));
 const candidate=Object.fromEntries(stats.map(key=>[key,clamp(key==='qualifying'?pace+2:key==='concentration'?template.consistency+3+hires*3:
  key==='tyreManagement'?pace+(rival.style==='economy'?10:-2):key==='defending'?pace+(rival.style==='balanced'?4:-2):
  key==='feedback'?pace+2:key==='wetWeather'?pace-3:pace,0,potential)]));
 const rating=profile=>profile.pace*.55+profile.qualifying*.25+profile.concentration*.20;
 if(rating(candidate)<rating(rival.driver.stats)+2)return false;
 const fee=3800+(pace-65)*125+hires*2000,wage=180+(pace-60)*7;
 if(rival.credits<fee+reserve+wage*2)return false;
 const names=[['Нина Арден','Виктор Ланге'],['Тео Морел','Карла Россини'],['Рэн Китано','Юки Хаяси'],['Луи Жиро','Аделина Ру'],['Эрик Фальк','Эмма Берг']];
 const name=names[index][hires];
 if(!spend(rival,fee,'driver-signing',name+' · '+wage+' CR за этап'))return false;
 rival.driver={name,skill:(candidate.pace+candidate.qualifying)/2,consistency:candidate.concentration,stats:candidate,potential,
  age:25+index,xp:0,adaptation:70,wage};rival.hires=hires+1;return true;
}
function invest(rival,market){
 if(rival.debt>0)return;
 const reserve=900+rival.driver.wage*2;
 if(rival.credits<reserve+600)return;
 const current=market.find(spec=>spec.id===rival.specId)??rival.stockSpec;
 const choices=market.filter(spec=>spec.price>current.price&&spec.price<=rival.credits-reserve&&spec.phys.top+spec.phys.grip*4>current.phys.top+current.phys.grip*4+1);
 if(rival.rounds%3===0&&choices.length&&purchase(rival,choices.at(-1)))return;
 const saturated=Object.values(rival.development).every(level=>level>=Math.min(6,rival.base.level+2));
 if(saturated&&rival.rounds%3===0&&rival.base.level<4&&rival.credits>reserve+2200+rival.base.level*1100){
  const cost=2200+rival.base.level*1100;if(spend(rival,cost,'base','Мастерская')){rival.base.level++;return;}
 }
 if(rival.rounds%6===0&&signDriver(rival,reserve))return;
 if(rival.rounds%2===0&&rival.credits>=reserve+850&&train(rival))return;
 if(rival.rounds%5===0&&rival.engineering<5&&rival.credits>reserve+1800+rival.engineering*750){
  const cost=1800+rival.engineering*750;
  if(spend(rival,cost,'engineering','Инженерный отдел')){rival.engineering++;return;}
 }
 if(rival.rounds%6===0&&rival.base.level<4&&rival.credits>reserve+2200+rival.base.level*1100){
  const cost=2200+rival.base.level*1100;if(spend(rival,cost,'base','Мастерская')){rival.base.level++;return;}
 }
 if(rival.credits>reserve+950)develop(rival);
}
export function settleOpponents(state,participants,reward){
 if(!state.opponents?.every(rival=>rival.version===2)){
  const available=state.rivalMarket??participants.filter(car=>!car.player).map(car=>car.spec);
  ensureRivals(state,available);
 }
 const multiplier=clamp(finite(reward,1),0,5);
 for(const car of [...participants].filter(entry=>!entry.player).sort((a,b)=>a.id.localeCompare(b.id))){
  const rival=state.opponents?.find(entry=>entry.id===car.id);if(!rival)continue;
  rival.rounds++;rival.driver.adaptation=Math.min(100,rival.driver.adaptation+10);if(rival.rounds%12===0)rival.driver.age=Math.min(50,rival.driver.age+1);rival.driver.xp=Math.min(100000,rival.driver.xp+(car.finish==null?20:60));
  const prize=car.finish==null?350:([2100,1550,1200,925,740,550][car.position-1]??350);
  income(rival,Math.round(prize*multiplier),'prize','Результат P'+car.position);
  income(rival,180+rival.reputation*4,'sponsor','Партнёры команды');
  const wages=rival.driver.wage+75+rival.engineering*35;
  const upkeep=95+rival.base.level*30+rival.engineering*25;
  payDue(rival,wages,'wages','Пилот, механик и инженер');payDue(rival,upkeep,'upkeep','Содержание базы');
  if(rival.debt>0){const repayment=Math.min(rival.debt,Math.floor(rival.credits*.30));if(spend(rival,repayment,'debt-repayment','Погашение обязательств'))rival.debt-=repayment;}
  rival.condition=clamp(finite(car.condition,rival.condition)-1,0,100);
  if(rival.condition<92){const repair=Math.ceil((100-rival.condition)*18+80);if(spend(rival,repair,'repair','Восстановление автомобиля'))rival.condition=100;}
  rival.reputation=clamp(rival.reputation+(car.finish!=null&&car.position<=3?1:0),0,100);
  rival.tactics.mode=rival.condition<75||rival.credits<600?'save':rival.style==='attack'||rival.style==='youth'?'push':rival.style==='economy'?'save':'normal';
  rival.tactics.powerMode=rival.condition<85?'save':rival.style==='attack'&&rival.credits>1800?'push':'normal';
  invest(rival,state.rivalMarket??[]);
 }
}
