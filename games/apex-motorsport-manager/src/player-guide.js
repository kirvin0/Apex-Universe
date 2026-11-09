import {inspect} from './core.js';
import {COMPOUNDS,hardware} from './tuning.js';

// Read-only guidance. The caller supplies core.context(state, universe), controls
// visibility with settings.guidance, and navigates to route before action.
// Preparation fingerprints deliberately match core.startRace: named copies of
// a setup do not change admission, while a changed car, driver or round does.
function preparationFingerprint(state){
 const car=state.garage.find(entry=>entry.id===state.activeCar);
 return JSON.stringify({activeCar:state.activeCar,car:{id:car?.id,specId:car?.specId,condition:car?.condition,engine:car?.engine,parts:car?.parts,setup:car?.setup},driver:state.personnel.find(person=>person.id===state.driver),research:state.research,factory:state.factory,facilities:state.facilities,series:state.team.series,season:state.team.season,round:state.team.round,qualifyingOptions:state.qualifyingOptions});
}

export function weekendStage(state){
 const fingerprint=preparationFingerprint(state);
 if(state.grid?.length&&(!state.gridFingerprint||state.gridFingerprint===fingerprint))return 'strategy';
 if(state.practice&&(!state.practice.fingerprint||state.practice.fingerprint===fingerprint))return 'qualifying';
 return 'practice';
}

const step=(id,stage,route,action,title,detail)=>({id,stage,route,action,title,detail});
export function nextStep(state,context){
 if(state.race)return step('race','race','race','go:race','Вернуться в гонку','Следите за запасом хода и шинами; команды пилоту можно менять по ходу заезда.');
 if(!context.driver)return step('driver','admission','drivers','go:drivers','Назначьте пилота','Выберите пилота команды, чтобы выйти на трассу.');
 if(!context.championship.cars.includes(context.spec.id))return step('eligible-car','admission','garage','go:garage','Выберите допущенную машину','В гараже выберите автомобиль по регламенту '+context.championship.name+'.');
 if(context.car.condition<30)return step('service','admission','garage','go:garage','Подготовьте машину к выезду','Состояние ниже допуска 30%: откройте обслуживание в гараже.');
 const problems=inspect(context);
 if(problems.length)return step('setup','admission','tuning','go:tuning','Исправьте допуск сетапа',problems[0]);
 if(state.screen==='results'&&state.results.length){
  const takeaway=resultTakeaway(state.results[0]);
  return step('next-weekend','debrief','weekend','next','К следующему уик-энду',takeaway.title+' '+takeaway.recommendation);
 }
 const stage=weekendStage(state);
 if(stage==='strategy'){
  const position=state.grid.findIndex(entry=>entry.id==='player')+1;
  return step('start',stage,'weekend','start','На старт',position>0?'Позиция P'+position+' определена; проверьте шины и запас хода.':'Квалификация завершена; проверьте шины и запас хода.');
 }
 if(stage==='qualifying')return step('qualify',stage,'weekend','qualify','На квалификацию','Тренировочный круг уже измерен; теперь определите место на стартовой решётке.');
 return step('practice',stage,'weekend','practice','На тренировку','Измерьте первый круг и сравните сетапы без расходов на новые детали.');
}

// A conservative starting point, not an optimum or a locked race script.
// mode/powerMode/compound/fuel/pitLap/pitCompound are the six writable plan
// fields; reason is explanatory copy and should not be stored as race state.
export function recommendedStrategy(context){
 const laps=Math.max(1,Number(context.laps)||1),weather=context.forecast;
 const compound=weather==='rain'?'wet':laps>=6?'hard':'sport';
 const pitCompound=weather==='rain'||weather==='showers'?'wet':compound;
 const electric=hardware(context.spec).electric;
 const efficiency=Math.max(1,context.spec.managementEffects?.transmissionEfficiency??1);
 const consumption=13.5*(electric?.93:1)/efficiency;
 const management=context.driver?.stats?.tyreManagement??context.driver?.skill??65;
 const estimatedWear=COMPOUNDS[compound].wear*100*1.6*(1.18-management*.0038)*(weather==='rain'?.83:1)*(context.track?.length??0)*laps;
 const needsStop=laps>=6&&(consumption*laps+3>100||estimatedWear>65);
 const pitLap=needsStop?Math.floor(laps/2):null;
 let reason=weather==='rain'?'Wet для мокрой трассы.':weather==='showers'?'Старт сухой: '+(compound==='hard'?'Hard':'Sport')+'; переход на Wet решайте по фактической влажности.':compound==='hard'?'Hard сохраняют ресурс на длинной дистанции.':'Sport для короткой сухой дистанции.';
 reason+=' Старт со 100% '+(electric?'энергии.':'топлива.');
 if(needsStop)reason+=' Остановка после круга '+pitLap+' оставляет запас на второй отрезок; уточняйте план по ходу гонки.';
 else reason+=' Плановой остановки нет: следите за расходом и износом.';
 return {mode:'normal',powerMode:'balanced',compound,fuel:100,pitLap,pitCompound,reason};
}

const takeaway=(kind,title,detail,recommendation,route='weekend',extra={})=>({kind,title,detail,recommendation,route,action:'go:'+route,...extra});
export function resultTakeaway(result){
 if(!result)return takeaway('empty','Первый результат ещё впереди','После гонки здесь появится разбор измеренного темпа.','Начните с тренировочного круга.');
 const player=result.standings?.find(entry=>entry.id==='player')??result.standings?.find(entry=>entry.position===result.place);
 const finished=typeof result.finished==='boolean'?result.finished:Number.isFinite(player?.time);
 if(!finished){
  if(result.voluntaryRetirement)return takeaway('retired','Команда завершила заезд','Это добровольный сход, а не подтверждённая поломка.','Подготовьте следующий старт, когда будете готовы.');
  const reason=result.retirementReason;
  if(reason&&/топлив|батаре|энерги/i.test(reason))return takeaway('fuel','Сход: '+reason,'Запас хода прервал гонку.','Увеличьте стартовый запас или запланируйте дозаправку.');
  if(reason)return takeaway('retired','Сход: '+reason,'Причина зафиксирована во время заезда.','Проверьте подготовку машины перед следующим стартом.','garage');
  return takeaway('unknown-dnf','Заезд завершён сходом','В сохранённом результате нет подтверждённой причины.','Проверьте план и доступные данные перед следующим стартом.');
 }
 if(result.place===1)return takeaway('win','Победа — P1','Команда первой завершила дистанцию.','Сохраните удачный план и переходите к следующей трассе.');
 const losses=result.telemetry?.losses??result.losses??{};
 const pits=Number.isFinite(result.pitTime)?result.pitTime:Number(losses.pits)||0;
 const other=Math.max(0,...['fuel','tyres','errors','traffic'].map(key=>Number(losses[key])||0));
 if(pits>=20&&pits>=other)return takeaway('pits','В боксах '+pits.toFixed(1)+' с','Это измеренное время остановок, а не отставание от лидера.','Проверьте, нужна ли каждая остановка в следующем плане.','weekend',{seconds:pits});
 const dominant=['fuel','tyres','errors','traffic'].sort((a,b)=>(Number(losses[b])||0)-(Number(losses[a])||0))[0];
 const seconds=Number(losses[dominant])||0;
 if(seconds>=5){
  if(dominant==='fuel')return takeaway('fuel','Запас хода ограничивал темп','Оценка потерь: '+seconds.toFixed(1)+' с.','Увеличьте запас или пересмотрите остановку.','weekend',{seconds});
  if(dominant==='tyres')return takeaway('tyres','Шины ограничивали темп','Оценка потерь от износа: '+seconds.toFixed(1)+' с.','Для следующего плана сравните более долговечный состав.','weekend',{seconds});
  if(dominant==='errors')return takeaway('errors','Ошибки стоили времени','Оценка потерь: '+seconds.toFixed(1)+' с.','Проверьте концентрацию и форму назначенного пилота.','drivers',{seconds});
  return takeaway('traffic','Трафик сдерживал темп','Оценка потерь: '+seconds.toFixed(1)+' с.','Попробуйте улучшить стартовую позицию в квалификации.','weekend',{seconds});
 }
 const winner=result.standings?.find(entry=>entry.position===1&&Number.isFinite(entry.time));
 if(result.place>1&&Number.isFinite(player?.best)&&Number.isFinite(winner?.best)){
  const gap=player.best-winner.best;
  if(gap>=1)return takeaway('pace','В темпе круга есть запас','Лучший круг на '+gap.toFixed(1)+' с медленнее, чем у победителя.','Сравните сетапы на тренировке, прежде чем покупать детали.','tuning');
 }
 return takeaway('finish','Финиш — P'+result.place,'Дистанция завершена'+(Number.isFinite(result.points)?'; заработано '+result.points+' очков.':'.'),'Сравните тренировочный круг на следующей трассе.');
}

const tips={
 hq:'Штаб показывает ближайший старт: начните с основного действия над трассой.',
 weekend:'Здесь готовят старт: тренировка измеряет темп, квалификация определяет позицию, затем начинается гонка.',
 championship:'Чемпионат задаёт регламент и очки: сравните условия серий перед заявкой.',
 calendar:'Календарь показывает ближайшие этапы: проверьте трассу и сроки текущих работ.',
 results:'Результаты объясняют последний заезд: сравните круги и выберите одно улучшение к следующему старту.',
 garage:'В гараже выбирают и обслуживают машину: проверьте допуск и состояние активного автомобиля.',
 drivers:'Пилот влияет на темп и ошибки: назначьте гонщика и проверьте его форму.',
 staff:'Персонал помогает готовить машину: сравните роли и зарплаты перед подписанием контракта.',
 development:'Разработка улучшает конкретные детали: выберите цель после того, как увидите ограничение на трассе.',
 facilities:'База открывает возможности команды: проверьте требования и бюджет до начала строительства.',
 finance:'Финансы показывают доходы и обязательства: проверьте остаток после следующего этапа.',
 sponsors:'Спонсор даёт доход за условия контракта: сравните цель, выплаты и штраф перед подписанием.',
 analytics:'Аналитика сравнивает измеренные результаты: найдите, где команда теряет время.',
 history:'История хранит события команды: откройте её, чтобы проверить недавние изменения.',
 events:'Свободные заезды позволяют пробовать машины вне карьеры: выберите формат и трассу.',
 settings:'Настройки управляют игрой и сохранениями: подберите графику и экспортируйте копию карьеры.',
 tuning:'Сетап меняет поведение машины: измените один параметр и сравните тренировочный круг.'
};
export function routeTips(id){return Object.hasOwn(tips,id)?tips[id]:'';}
