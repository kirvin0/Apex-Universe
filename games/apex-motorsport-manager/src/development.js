import {roundWord} from './format.js';
import {ensureManagement,disciplines,driverStats,driverStatNames,driverProfile,limits,clamp,nextId,addHistory,invalidatePreparation,awardAchievement} from './management-state.js';
import {transact} from './economy.js';

const names={power:'Силовой агрегат',transmission:'Трансмиссия',suspension:'Подвеска',aero:'Аэродинамика',brakes:'Тормозной пакет',cooling:'Охлаждение',weight:'Облегчение',reliability:'Ресурс компонентов'};
const effects={power:'+2,5% тяги на уровень детали; +0,8% по лицензии',transmission:'+1,2% КПД на уровень детали; +0,6% по лицензии',suspension:'+1,2% сцепления на уровень детали; +0,5% по лицензии',aero:'+10% эффективности прижима на уровень детали; +4% по лицензии',brakes:'+2,5% тормозного усилия на уровень детали; +1% по лицензии',cooling:'−7% теплового износа на уровень детали; −3% по лицензии',weight:'−1,2% массы на уровень детали; −0,5% по лицензии',reliability:'−7% износа на уровень детали; −4% по лицензии'};
const facilities=[
  {id:'garage',name:'Гараж',upkeep:70,effect:'Ещё одно место для автомобиля'},
  {id:'workshop',name:'Мастерская',upkeep:80,effect:'Доступ к следующим уровням деталей и лицензий; обслуживание дешевле на 60 CR'},
  {id:'simulator',name:'Симулятор',upkeep:60,effect:'+2 к эффективному навыку пилота за уровень и +0,3 к результату тренировки'},
];

export function facilityOptions(state){
  return facilities.map(facility=>{
    const level=state.facilities[facility.id],cost=level*1500;
    const reason=state.race?'Во время гонки строительство недоступно':level>=limits.facility?'Максимальный уровень':state.construction?'Строительство уже идёт':state.finance?.debt?'Сначала погасите задолженность':state.team.credits<cost?'Недостаточно средств':'';
    return {...facility,level,maxLevel:limits.facility,cost,rounds:2,available:!reason,reason};
  });
}

export function startConstruction(state,id){
  const quote=facilityOptions(state).find(entry=>entry.id===id);
  if(!quote?.available)return false;
  if(!transact(state,-quote.cost,'Строительство · '+quote.name,{type:'construction',recipient:'base-contractor'}))return false;
  state.construction={id,name:quote.name,remaining:quote.rounds,total:quote.rounds,cost:quote.cost};
  addHistory(state,'construction','Начато строительство',quote.name+' · '+quote.cost+' CR · '+quote.rounds+' '+roundWord(quote.rounds)+'.');
  return true;
}

function disciplineName(key,electric){
  return electric&&key==='power'?'Электромотор и инвертор':electric&&key==='transmission'?'Одноступенчатый редуктор':names[key];
}

export function developmentOptions(state,universe){
  const car=state.garage.find(entry=>entry.id===state.activeCar),electric=car?.specId==='volt';
  const catalog=[];
  for(const group of ['factory','part'])for(const key of disciplines){
    const level=group==='factory'?(state.factory?.[key]??0):(car?.parts?.[key]??0),maxLevel=group==='factory'?limits.factory:limits.parts;
    catalog.push({id:group+':'+key,group,key,name:(group==='factory'?'Командная лицензия · ':'Деталь · ')+disciplineName(key,electric),level,maxLevel,cost:Math.round((group==='factory'?800:550)*(level+1)),rounds:group==='factory'?0:1,effect:effects[key]+(group==='factory'?'. Действует на все нынешние и будущие машины команды.':'. Устанавливается только на выбранный автомобиль.'),carId:group==='part'?car?.id:null});
  }
  for(const key of ['engine','reliability'])catalog.push({id:'research:'+key,group:'research',key,name:key==='engine'?(electric?'Исследование · электрическая силовая установка':'Исследование · силовая установка'):'Исследование · надёжность',level:state.research[key],maxLevel:limits.research,cost:1200*(state.research[key]+1),rounds:2,effect:key==='engine'?'+2,5% тяги всех машин за уровень':'−12% износа всех машин за уровень',carId:null});
  return catalog.map(option=>{
    const busy=state.projects?.some(project=>project.targetId===option.id&&(option.group!=='part'||project.carId===car.id))||(option.group==='research'&&state.project?.id===option.key);
    const reason=state.race?'Разработка недоступна во время гонки':option.level>=option.maxLevel?'Максимальный уровень':busy?'Этот проект уже выполняется':option.group!=='research'&&option.level>=state.facilities.workshop?'Нужна мастерская уровня '+(option.level+1):state.finance?.debt?'Сначала погасите задолженность':state.team.credits<option.cost?'Недостаточно средств':'';
    return {...option,available:!reason,reason};
  });
}

export function projectQuote(state,universe,id,{approach='balanced',staffId}={}){
  const option=developmentOptions(state,universe).find(entry=>entry.id===id);
  if(!option)return null;
  if(option.group==='factory')return {...option,rounds:0,risk:0,upkeep:15,approach:'safe',staffId:null,staffName:null,effect:option.effect+' Приобретается сразу. Содержание +15 CR за этап.'};
  if(!['safe','balanced','bold'].includes(approach))return {...option,available:false,reason:'Неизвестный подход',risk:0,approach};
  const engineers=state.personnel.filter(person=>person.role==='Инженер').sort((a,b)=>b.skill-a.skill);
  const engineer=staffId?engineers.find(person=>person.id===staffId):engineers.find(person=>!state.projects?.some(project=>project.staffId===person.id));
  const skill=engineer?.skill??0;
  const cost=Math.round(option.cost*(approach==='safe'?1.15:approach==='bold'?.9:1)*(1-skill/1000));
  const rounds=Math.max(1,option.rounds+(approach==='safe'?1:approach==='bold'?-1:0)-(skill>=75&&option.group!=='part'?1:0));
  const difficultyRisk=state.team.difficulty==='expert'?.05:state.team.difficulty==='rookie'?-.03:0;
  const risk=approach==='safe'?0:Math.round(Math.max(.01,(approach==='bold'?.30:.10)-skill*.001+difficultyRisk)*100)/100;
  const reason=state.race?'Разработка недоступна во время гонки':option.level>=option.maxLevel?'Максимальный уровень':option.reason&&option.reason!=='Недостаточно средств'?option.reason:!engineer?'Нужен свободный инженер':state.projects?.some(project=>project.staffId===engineer.id)?'Инженер занят другим проектом':(state.projects?.length??0)>=limits.projects?'Все проектные места заняты':state.team.credits<cost?'Недостаточно средств':'';
  return {...option,cost,rounds,risk,approach,staffId:engineer?.id??null,staffName:engineer?.name??null,available:!reason,reason,effect:option.effect+' Риск неудачи '+Math.round(risk*100)+'%; при неудаче уровень не растёт, расходы не возвращаются.'};
}

export function beginDevelopment(state,universe,id,options={}){
  const quote=projectQuote(state,universe,id,options);
  if(!quote?.available)return false;
  if(!transact(state,-quote.cost,'Разработка · '+quote.name,{type:'development',recipient:'engineering'}))return false;
  if(quote.group==='factory'){
   state.factory[quote.key]=Math.min(limits.factory,state.factory[quote.key]+1);
   invalidatePreparation(state);addHistory(state,'factory','Приобретена командная лицензия',quote.name+' · '+quote.cost+' CR · содержание +15 CR за этап.');
   awardAchievement(state,'first-development','Первая разработка','Команда установила рабочее техническое улучшение.');return true;
  }
  const project={id:nextId(state,'project'),targetId:id,key:quote.key,name:quote.name,kind:quote.group,remaining:quote.rounds,total:quote.rounds,cost:quote.cost,staffId:quote.staffId,carId:quote.carId,approach:quote.approach,risk:quote.risk};
  state.projects.push(project);
  addHistory(state,'project','Начат проект',quote.name+' · '+quote.cost+' CR · '+quote.rounds+' '+roundWord(quote.rounds)+' · риск '+Math.round(quote.risk*100)+'%.');
  return true;
}

export function trainingQuote(state,id,focus){
  const driver=state.personnel.find(person=>person.id===id&&person.role==='Пилот');
  if(!driver||!driverStats.includes(focus))return {cost:0,rounds:0,gain:0,available:false,reason:'Выберите пилота и навык'};
  const profile=driverProfile(driver),coach=state.personnel.filter(person=>person.role==='Тренер').reduce((best,person)=>Math.max(best,person.skill),0);
  const cost=Math.round(300*(1-coach/700));
  const gain=Math.max(0,Math.round(Math.min(profile.potential-profile.stats[focus],2+coach/60+(state.facilities.simulator-1)*.3-Math.max(0,profile.age-25)*.035)*10)/10);
  const duration=coach>=70?1:2;
  const reason=state.race?'Тренировка недоступна во время гонки':state.projects?.some(project=>project.kind==='training'&&project.driverId===id)?'Пилот уже тренируется':gain<=0?'Достигнут потенциал навыка':state.finance?.debt?'Сначала погасите задолженность':state.team.credits<cost?'Недостаточно средств':'';
  return {cost,rounds:duration,gain,available:!reason,reason,coachSkill:coach};
}

export function trainDriver(state,id,focus){
  const quote=trainingQuote(state,id,focus);
  if(!quote.available)return false;
  const driver=state.personnel.find(person=>person.id===id);
  if(!transact(state,-quote.cost,'Тренировка · '+driver.name,{type:'training',recipient:'driver-development'}))return false;
  driver.focus=focus;
  state.projects.push({id:nextId(state,'training'),name:'Тренировка · '+driver.name,kind:'training',driverId:id,key:focus,remaining:quote.rounds,total:quote.rounds,cost:quote.cost,staffId:null,carId:null,approach:'safe',risk:0,gain:quote.gain});
  addHistory(state,'training','Назначена тренировка',driver.name+' · '+driverStatNames[focus]+' +'+quote.gain+' · '+quote.cost+' CR · '+quote.rounds+' '+roundWord(quote.rounds)+'.');
  return true;
}

function projectRoll(project){let hash=2166136261;for(const character of project.id+':'+project.targetId)hash=Math.imul(hash^character.charCodeAt(0),16777619);return (hash>>>0)%10000/10000;}
export function progressProjects(state){
  for(const project of state.projects){
    project.remaining--;
    if(project.remaining>0)continue;
    if(project.kind==='training'){
      const driver=state.personnel.find(person=>person.id===project.driverId);
      if(driver){
        driver.stats[project.key]=Math.min(driver.potential,99,Math.round((driver.stats[project.key]+project.gain)*10)/10);
        driver.skill=Math.round(driverStats.reduce((sum,key)=>sum+driver.stats[key],0)/driverStats.length*10)/10;
        driver.consistency=driver.stats.concentration;
        driver.xp=Math.min(100000,driver.xp+120);
      }
      addHistory(state,'training',driver?'Тренировка завершена':'Тренировка прекращена',driver?driver.name+' · '+driverStatNames[project.key]+' '+driver.stats[project.key]:'Пилот покинул команду.');
    }else if(projectRoll(project)<project.risk){
      addHistory(state,'project','Проект не прошёл проверку',project.name+' · уровень не изменился, расходы '+project.cost+' CR.');
    }else{
      const owner=project.kind==='factory'?state.factory:project.kind==='research'?state.research:state.garage.find(car=>car.id===project.carId)?.parts;
      if(owner){owner[project.key]=Math.min(3,(owner[project.key]??0)+1);if(project.kind==='part'){const car=state.garage.find(entry=>entry.id===project.carId);car.partsInvestment=(car.partsInvestment??0)+project.cost;}addHistory(state,'project','Разработка завершена',project.name+' · уровень '+owner[project.key]+'.');awardAchievement(state,'first-development','Первая разработка','Команда завершила разработку и получила реальное улучшение.');}
    }
  }
  state.projects=state.projects.filter(project=>project.remaining>0);
}

export function serviceCost(state){return Math.max(120,300-(state.facilities.workshop-1)*60);}
export function serviceQuote(state){
 const car=state.garage.find(entry=>entry.id===state.activeCar),cost=serviceCost(state),credit=!!car&&car.condition<30&&state.team.credits<cost;
 const reason=state.race?'Обслуживание недоступно во время гонки':!car?'Автомобиль не выбран':car.condition>=100?'Автомобиль уже обслужен':state.team.credits<cost&&!credit?'Недостаточно средств':'';
 return {cost,credit,available:!reason,reason};
}
export function serviceCar(state){
 const car=state.garage.find(entry=>entry.id===state.activeCar),quote=serviceQuote(state);
 if(!quote.available||!transact(state,-quote.cost,quote.credit?'Аварийное обслуживание · ремонт в кредит':'Обслуживание автомобиля',{type:quote.credit?'recovery-service':'service',recipient:'workshop',allowDebt:true}))return false;
 car.condition=100;invalidatePreparation(state);return true;
}

export function applyDevelopment(state,base,car){
  const factory=state.factory??{},parts=car.parts??{},level=(key,source)=>clamp(source[key]??0,0,3);
  const effect=(key,perFactory,perPart)=>level(key,factory)*perFactory+level(key,parts)*perPart;
  const transmissionEfficiency=1+effect('transmission',.006,.012),coolingWear=effect('cooling',.03,.07),reliabilityWear=effect('reliability',.04,.07);
  const phys={...base.phys,base:base.phys.base*(1+clamp(state.research.engine,0,3)*.025+clamp(car.engine??0,0,1)*.04+effect('power',.008,.025)),grip:base.phys.grip*(1+effect('suspension',.005,.012)),down:base.phys.down*(1+effect('aero',.04,.10)),brake:base.phys.brake*(1+effect('brakes',.01,.025)),mass:base.phys.mass*(1-effect('weight',.005,.012))};
  return {...base,stockPhys:base.phys,phys,managementEffects:{transmissionEfficiency,coolingWear,reliabilityWear}};
}
