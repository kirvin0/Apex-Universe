import {roundWord,lapWord} from './format.js';
import {series,currentSeries,leagueStatus} from './series.js';
import {financialForecast,transact} from './economy.js';
import {ensureManagement,addHistory,limits,invalidatePreparation} from './management-state.js';

export function teamGoals(state,universe){
  const forecast=financialForecast(state),finish=state.achievements?.some(entry=>entry.id==='first-finish')||state.results.some(result=>result.finished??result.standings?.some(entry=>entry.id==='player'&&entry.time!=null));
  const development=state.achievements?.some(entry=>entry.id==='first-development')||Object.values(state.factory??{}).some(level=>level>0)||Object.values(state.research).some(level=>level>0)||state.garage.some(car=>Object.values(car.parts??{}).some(level=>level>0));
  const bronze=leagueStatus(state,universe.cars).find(entry=>entry.id==='touring');
  const promoted=['touring','gt','gold','elite'].includes(state.team.highestLeague??state.team.series),champion=state.seasons?.some(season=>season.position===1)??false;
  const reserve=2*(forecast.wages+forecast.upkeep+forecast.entryFee);
  const goals=[
    {id:'first-finish',title:'Первый финиш',detail:'Завершите дистанцию этапа. Сход не засчитывается.',progress:Number(finish),target:1,action:'go:weekend',done:!!finish},
    {id:'first-development',title:'Работающая разработка',detail:'Завершите исследование, командную лицензию или установку детали.',progress:Number(development),target:1,action:'go:development',done:!!development},
    {id:'reserve',title:'Резерв на два этапа',detail:'Держите чистый денежный резерв на зарплаты, базу и взносы за два этапа.',progress:Math.max(0,forecast.balance-forecast.debt),target:reserve,action:'go:finance',done:forecast.balance-forecast.debt>=reserve},
    {id:'bronze',title:'Допуск в Bronze',detail:'Выполните требования по результатам, репутации, базе и автомобилю.',progress:promoted?bronze.requirements.length:bronze.requirements.filter(requirement=>requirement.met).length,target:bronze.requirements.length,action:'go:championship',done:promoted||bronze.available},
    {id:'champion',title:'Чемпионат команды',detail:'Займите первое место в итоговой таблице сезона.',progress:Number(champion),target:1,action:'go:championship',done:champion},
  ];
  const highest=state.team.highestLeague??state.team.series,index=series.findIndex(s=>s.id===highest),next=leagueStatus(state,universe.cars)[index+1];
  if(next)goals.push({id:'league-'+next.id,title:'Следующая лига · '+next.league,detail:next.requirements.filter(r=>!r.met).map(r=>r.label).join(' · ')||'Допуск открыт. Подайте заявку до квалификации первого этапа.',progress:next.requirements.filter(r=>r.met).length,target:next.requirements.length,action:'go:championship',done:false});
  else goals.push({id:'season-title-'+state.team.season,title:'Титул в сезоне '+state.team.season,detail:'Боритесь за чемпионство в '+currentSeries(state).name+'. Клубные серии сохраняют достигнутую лигу APEX Elite.',progress:state.team.round,target:currentSeries(state).rounds,action:'go:championship',done:false});
  return goals;
}

export function calendarItems(state,universe){
  const championship=currentSeries(state),step=state.clock?.rounds??state.results.length,items=[];
  const start=Math.max(0,universe.tracks.findIndex(track=>track.id===state.exhibition?.track));
  const when=offset=>{const index=state.team.round+offset-1;return {step:step+offset,season:state.team.season+Math.floor(index/championship.rounds),round:index%championship.rounds+1};};
  const forecast=financialForecast(state);
  for(let offset=1;offset<=championship.rounds-state.team.round;offset++){
    const date=when(offset),track=universe.tracks[(start+date.round-1)%universe.tracks.length];
    items.push({...date,type:'race',title:track.name,detail:championship.name+' · '+championship.laps+' '+lapWord(championship.laps)});
    items.push({...date,type:'expense',title:'Обязательства этапа',detail:'Зарплаты '+forecast.wages+' CR · база '+forecast.upkeep+' CR · взнос '+forecast.entryFee+' CR. Контракты и уровни базы на дату просмотра.'});
  }
  for(const employee of state.personnel)if(employee.remaining!=null)items.push({...when(employee.remaining),type:'contract',title:'Контракт · '+employee.name,detail:'Последний оплачиваемый этап контракта. Продление доступно за 3 этапа до конца.'});
  if(state.sponsor)items.push({...when(state.sponsor.remaining),type:'sponsor',title:'Спонсор · '+state.sponsor.name,detail:'Последний этап контракта; обязательства и выплаты действуют до его завершения.'});
  for(const project of state.projects??[])items.push({...when(project.remaining),type:project.kind==='training'?'training':'project',title:project.name,detail:'Окончание через '+project.remaining+' '+roundWord(project.remaining)+' · риск '+Math.round(project.risk*100)+'%.'});
  if(state.project)items.push({...when(state.project.remaining),type:'project',title:'Исследование · '+state.project.id,detail:'Завершение действующего проекта.'});
  if(state.construction)items.push({...when(state.construction.remaining),type:'construction',title:state.construction.name??'Строительство · '+state.construction.id,detail:'Ввод в эксплуатацию после расчётов этапа.'});
  if(state.finance?.advance)for(let offset=1;offset<=state.finance.advance.installments;offset++)items.push({...when(offset),type:'finance',title:'Возврат аванса',detail:Math.min(650,state.finance.advance.remaining-(offset-1)*650)+' CR, включая проценты.'});
  return items.sort((a,b)=>a.step-b.step||a.type.localeCompare(b.type));
}

export function refreshDecisions(state){
  ensureManagement(state);
  const offered=id=>state.decisions.some(decision=>decision.id===id)||state.resolvedDecisions.includes(id);
  if(state.clock.rounds>=1&&!offered('debrief-first'))state.decisions.push({id:'debrief-first',title:'Разбор первого уик-энда',detail:'Команда предлагает провести дополнительную сессию восстановления. Решение действует один раз.',options:[{id:'recover',label:'Восстановить пилотов · 180 CR',effect:'+20 к форме всех пилотов, стоимость 180 CR.'},{id:'save',label:'Обычная подготовка',effect:'Без дополнительных расходов и восстановления.'}]});
  if(state.finance.debt>0&&!offered('debt-recovery'))state.decisions.push({id:'debt-recovery',title:'Кассовый разрыв',detail:'Можно сократить расходы базы на следующем этапе, остановив дополнительную подготовку.',options:[{id:'economize',label:'Экономия базы на один этап',effect:'Следующий расход базы −120 CR; форма пилота гонки −8. Один раз за карьеру.'},{id:'keep',label:'Сохранить подготовку',effect:'Обычные расходы базы и форма пилота.'}]});
  if(state.results[0]?.finished&&state.results[0]?.place<=3&&!offered('podium-publicity'))state.decisions.push({id:'podium-publicity',title:'Интервью после подиума',detail:'Местное издание приглашает пилота. Дополнительная нагрузка уменьшит форму.',options:[{id:'attend',label:'Участвовать в интервью',effect:'+2 репутации, −10 формы действующего пилота.'},{id:'rest',label:'Отдых перед этапом',effect:'+8 формы действующего пилота, без прибавки репутации.'}]});
  state.decisions=state.decisions.slice(0,limits.decisions);
}

export function resolveDecision(state,id,choiceId){
  const decision=state.decisions?.find(entry=>entry.id===id),choice=decision?.options.find(entry=>entry.id===choiceId);
  if(state.race||!choice||state.resolvedDecisions.includes(id))return false;
  const driver=state.personnel.find(person=>person.id===state.driver);
  if(id==='debrief-first'&&choiceId==='recover'){
    if(!transact(state,-180,'Восстановление после уик-энда',{type:'recovery',recipient:'medical-team'}))return false;
    for(const person of state.personnel)if(person.role==='Пилот')person.stamina=Math.min(100,person.stamina+20);
  }else if(id==='debt-recovery'&&choiceId==='economize'){
    state.baseEconomyRemaining=1;if(driver)driver.stamina=Math.max(40,driver.stamina-8);
  }else if(id==='podium-publicity'){
    if(choiceId==='attend'){state.team.reputation=Math.min(1000,state.team.reputation+2);if(driver)driver.stamina=Math.max(40,driver.stamina-10);}
    else if(driver)driver.stamina=Math.min(100,driver.stamina+8);
  }
  state.resolvedDecisions.push(id);
  state.resolvedDecisions=state.resolvedDecisions.slice(-30);
  state.decisions=state.decisions.filter(entry=>entry.id!==id);
  invalidatePreparation(state);
  addHistory(state,'decision',decision.title,choice.label+' · '+choice.effect);
  return true;
}
