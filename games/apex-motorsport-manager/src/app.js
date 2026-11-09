import {nextStep,weekendStage,recommendedStrategy,resultTakeaway,routeTips} from './player-guide.js';
import {getThemePreference,setThemePreference,applyTheme,themeButtonLabel} from './theme.js';
import {series,currentSeries,seasonTable,enterSeries,leagueStatus} from './series.js';
import {initial,load,save as saveCareer,validSave,migrateSave,staff,hire,buy,context,inspect,practice,qualify,applyPracticeRecommendation,startRace,finish,sponsors,signSponsor,renew,financialForecast,releaseEmployee,sellCar,carSaleQuote,serviceCost,serviceQuote,serviceCar,facilityOptions,startConstruction,developmentOptions,projectQuote,beginDevelopment,driverProfile,trainingQuote,trainDriver,requestAdvance,repayExpenseDebt,teamGoals,calendarItems,resolveDecision,restoreBackup,backupInfo} from './core.js';
import {runRace,setCommand,strategyAdvice,raceClassification,trackModel} from './race.js';
import {factorySetup,hardware,forecast,preset,parameterSchema,COMPOUNDS} from './tuning.js';
import {initSDK,gameplay,connectCloud,loadCloud,showIntermission} from './platform.js';
import {updateEngine,muteEngine} from './sound.js';
import {esc,fmt,time,signed,lapWord,roundWord,yearWord,weatherLabel,compoundLabel,statLabels,icon,btn,badge,row,empty,meter,metric,initials,circuitDiagram,circuitSectors,circuitFacts,lineChart} from './ui-kit.js';

const app=document.querySelector('#app');
let sessionStage=null,lastBalance=null,lastTeam='',lastEvents='';
const themeControl=()=>'<button class="btn text theme-toggle" data-action="theme-cycle" aria-label="'+esc(themeButtonLabel())+'" title="Переключить: система, светлая, тёмная">'+icon('sun',16)+'<span>Тема</span></button>';
const diagnostics=globalThis.location?new URLSearchParams(location.search).has('diagnostics'):false;
let diagnosticFrames=0,diagnosticStart=0,diagnosticRate=0;
const u=await (await fetch('./src/universe.json')).json();
let state=load(u),careerSnapshot=null,saveIssue='',speed=1,last=0,acc=0,paused=!!state?.race,view='map',raceCamera='follow',renderedTick=-1,lastCommandKey='';
let graphics,graphicsPromise,garageView=false,garageAngle=.9,garageZoom=5.2,navOpen=false,modal=null,animatedScreen='',selectedResult=0,compareCar='nord',garageTab='fleet',staffTab='all',tuneMode='quick',tuneSection='gearing',developmentTab='part',projectSelection='',pitCompound=state?.race?.participants.find(p=>p.player)?.targetTyre??state?.strategy?.pitCompound??'hard',visualPrevious=new Map();
const loadGraphics=()=>graphicsPromise??=import('./broadcast.js').then(module=>graphics=module);
const dispose3d=()=>graphics?.dispose3d();
const save=value=>{if(!careerSnapshot){const ok=saveCareer(value);saveIssue=ok===false?'Не удалось записать карьеру. Экспортируйте копию в настройках.':'';}};
const navGroups=[
 ['Гоночный сезон',[['hq','Штаб'],['weekend','Уик-энд'],['championship','Чемпионат'],['calendar','Календарь'],['results','Результаты']]],
 ['Команда',[['garage','Гараж'],['drivers','Пилоты'],['staff','Персонал'],['development','Разработка'],['facilities','Техническая база']]],
 ['Управление',[['finance','Финансы'],['sponsors','Спонсоры'],['analytics','Аналитика'],['history','История команды'],['events','Свободные заезды'],['settings','Настройки']]]
];
const notice=(message,error=false)=>'<div class="notice '+(error?'error':'')+'" role="'+(error?'alert':'status')+'">'+icon(error?'info':'check',18)+'<div>'+message+'</div></div>';
const journalParty=id=>({team:state.team.name,external:'Внешний доход',supplier:'Поставщик',base:'База команды',personnel:'Персонал','finance-partner':'Финансовый партнёр',engineering:'Инженерный отдел','driver-development':'Подготовка пилотов',workshop:'Мастерская',dealer:'Автосалон','used-car-market':'Вторичный рынок','base-contractor':'Строительство',creditors:'Кредиторы',legacy:'Прошлая карьера'}[id]??state.personnel.find(p=>p.id===id)?.name??sponsors.find(p=>p.id===id)?.name??series.find(s=>s.id===id)?.name??'Команда');
const panelHead=(eyebrow,title,action='')=>'<div class="panel-head"><div>'+(eyebrow?'<span class="eyebrow">'+eyebrow+'</span>':'')+'<h2>'+title+'</h2></div>'+action+'</div>';
const actions=(...items)=>'<div class="actions">'+items.join('')+'</div>';
const compoundChoices=(selected,soft=true)=>['road','sport','hard',...(soft?['soft']:[]),'wet'].map(id=>'<option value="'+id+'" '+(id===selected?'selected':'')+'>'+compoundLabel[id]+'</option>').join('');
function toast(message,error=false){
 const el=document.createElement('div');el.className='toast '+(error?'error':'');el.role='status';el.textContent=message;document.body.append(el);setTimeout(()=>el.remove(),4200);
}
function applyPreferences(){
 applyTheme();
 if(!state)return;
 const root=document.documentElement;
 if(root){root.dataset.motion=state.settings?.reducedMotion?'reduced':'system';root.dataset.density=state.settings?.density??'comfortable';}
}
function go(screen){
 if(screen==='weekend')sessionStage=null;
 dispose3d();garageView=false;navOpen=false;modal=null;state.screen=screen;save(state);render();
 document.querySelector('.screen-title h1')?.focus({preventScroll:true});globalThis.scrollTo?.(0,0);
}
function modalView(){
 if(!modal)return '';
 return '<div class="modal-backdrop"><section class="modal" role="dialog" aria-modal="true" aria-labelledby="dialog-title"><span class="eyebrow">'+esc(modal.eyebrow??'Подтверждение')+'</span><h2 id="dialog-title">'+esc(modal.title)+'</h2><p>'+esc(modal.detail)+'</p>'+actions(btn(esc(modal.cancelLabel??'Отмена'),'modal:cancel'),btn(esc(modal.label??'Подтвердить'),'modal:confirm',modal.danger?'danger':'primary'))+'</section></div>';
}
function confirmAction(title,detail,action,label='Подтвердить',danger=false){
 modal={title,detail,action,label,danger,returnFocus:document.activeElement?.closest?.('[data-action]')?.dataset.action};if(state?.race){paused=true;muteEngine();gameplay(false);}render();document.querySelector('[data-action="modal:cancel"]')?.focus();
}
function startScreen(isNew=false){
 applyPreferences();const resume=isNew&&state;
 app.innerHTML='<main class="welcome clarity-welcome"><div class="welcome-world"><img src="assets/starting-grid.jpg" alt="Стартовая решётка APEX"><div class="welcome-world-caption"><span class="eyebrow">APEX UNIVERSE</span><p>Твоя команда.<br>Твоя гонка.</p></div></div><section class="welcome-panel"><div class="welcome-top"><img class="welcome-product-logo" src="assets/brand/apex-motorsport-manager-logo.png" alt="APEX Motorsport Manager">'+themeControl()+'</div><span class="eyebrow">ОТ ПЕРВОГО СТАРТА К ТИТУЛУ</span><h1>Начнём<br>с одной гонки.</h1><p>Машина и пилот уже есть. Ты принимаешь решения — команда выходит на старт.</p><ol class="welcome-steps"><li>Пробный круг</li><li>Квалификация</li><li>Управляй гонкой</li></ol><form id="team-form" class="form"><label class="field">Как назовём команду?<input id="team-name" maxlength="28" value="APEX Racing" required autocomplete="off"></label><details class="career-options"><summary>Цвет и сложность</summary><div class="form two-fields"><label class="field">Цвет команды<input id="team-color" type="color" value="#65766a"></label><label class="field">Сложность<select id="difficulty"><option value="rookie">Начинающий · 6 500 CR</option><option value="standard" selected>Стандарт · 5 000 CR</option><option value="expert">Профессионал · 4 000 CR</option></select></label></div><p id="difficulty-description" class="field-help">5 000 CR · обычный бюджет и расходы.</p></details><button type="submit" class="btn primary wide" data-action="create">Создать команду '+icon('arrow')+'</button></form><div class="welcome-footer">'+(resume?btn('Вернуться к команде','resume'):'<span>'+icon('check',15)+' Прогресс сохраняется автоматически</span>')+'</div></section></main>'+modalView();
}
function syncDrawerAccessibility(){
 const side=document.querySelector('.side'),closed=!!globalThis.matchMedia?.('(max-width:780px), (max-height:540px) and (max-width:1050px)').matches&&!navOpen;
 side?.toggleAttribute?.('inert',closed);side?.setAttribute?.('aria-hidden',String(closed));
 for(const button of document.querySelectorAll?.('[data-action="menu"]')??[])button.setAttribute('aria-expanded',String(navOpen));
}
function layout(title,subtitle,body,headingActions=''){
 applyPreferences();
 const current=state.screen==='tuning'?'garage':state.screen,league=currentSeries(state);
 const primary=['hq','weekend','garage','drivers','development','finance'];
 const navItems=navGroups.flatMap(([,items])=>items).filter(([id])=>!careerSnapshot||!['finance','sponsors','events'].includes(id));
 const navButton=([id,name])=>'<button data-action="go:'+id+'" '+(current===id?'class="active" aria-current="page"':'')+'>'+icon(id,18)+'<span>'+name+'</span></button>';
 const links='<div class="nav-group primary-nav"><span>Твоя команда</span>'+navItems.filter(([id])=>primary.includes(id)).map(navButton).join('')+'</div><details class="nav-more" '+(!primary.includes(current)?'open':'')+'><summary>Все разделы</summary><div class="nav-group">'+navItems.filter(([id])=>!primary.includes(id)).map(navButton).join('')+'</div></details>';

 const mobile=navGroups.map(([label,items])=>'<optgroup label="'+label+'">'+items.map(([id,name])=>'<option value="'+id+'" '+(current===id?'selected':'')+'>'+name+'</option>').join('')+'</optgroup>').join('');
 const race=!!state.race;
 app.innerHTML='<div class="shell '+(navOpen?'nav-open ':'')+(race?'race-shell':'')+'" data-guidance="'+(state.settings?.guidance===false?'free':'guided')+'" data-screen="'+esc(race?'race':state.screen)+'" data-exhibition="'+esc(state.exhibition?.kind??'')+'" style="--team-color:'+esc(state.team.color)+'"><aside class="side"><div class="brand"><img class="brand-logo" src="assets/brand/apex-motorsport-manager-logo.png" alt="APEX Motorsport Manager">'+btn(icon('close'),'menu','icon-button mobile-close')+'</div>'+(race?'<div class="race-rail"><span class="eyebrow">Сезон '+String(state.team.season).padStart(2,'0')+'</span><strong>'+esc(league.name)+'</strong><p>Этап '+(state.team.round+1)+' / '+league.rounds+'</p><div class="rail-track">'+circuitDiagram(state.race.track,false)+'</div>'+btn(icon('settings',17)+' Параметры','race-settings')+'</div>':'<nav class="nav" aria-label="Разделы команды">'+links+'</nav>')+'<div class="side-footer"><span class="team-mark">'+esc(initials(state.team.name))+'</span><div><strong>'+esc(state.team.name)+'</strong><small>'+esc(series.find(s=>s.id===state.team.highestLeague)?.league??league.league??league.name)+'</small></div></div></aside><div class="workspace"><header class="top"><div class="top-context">'+btn(icon('menu'),'menu','icon-button mobile-menu')+'<span class="season-tag">СЕЗОН '+String(state.team.season).padStart(2,'0')+'</span><span class="context-divider"></span><span>'+esc(league.name)+'</span>'+(careerSnapshot?badge('Тестовый режим'):'')+'</div><div class="top-account">'+themeControl()+btn('Как играть','help','text help-button')+'<span class="team-name">'+esc(state.team.name)+'</span><strong>'+fmt(state.team.credits)+'<small> CR</small></strong></div></header><main class="main"><div class="screen-title"><div><span class="eyebrow">'+(race?'ПРЯМОЙ ЭФИР / ЭТАП '+String(state.team.round+1).padStart(2,'0'):navGroups.find(([,items])=>items.some(([id])=>id===current))?.[0]??'APEX MOTORSPORT')+'</span><h1 tabindex="-1">'+title+'</h1><p>'+subtitle+'</p></div>'+headingActions+'</div>'+(saveIssue?notice(esc(saveIssue),true):'')+(careerSnapshot&&!race?'<div class="exhibition-notice">'+badge('Вне карьеры')+'<span>Бюджет и прогресс основной команды сохраняются отдельно.</span>'+btn('Вернуться в карьеру','career')+'</div>':'')+body+'</main><label class="mobile-sections">Раздел<select id="section-picker" aria-label="Раздел">'+mobile+'</select></label>'+(race?'':'<nav class="mobile-dock" aria-label="Быстрый переход">'+[['hq','Штаб'],['weekend','Уик-энд'],['garage','Гараж']].map(([id,name])=>'<button data-action="go:'+id+'" '+(id===current?'aria-current="page"':'')+'>'+icon(id,21)+'<span>'+name+'</span></button>').join('')+'<button data-action="menu">'+icon('menu',21)+'<span>Все разделы</span></button></nav>')+'</div></div>'+modalView();
 syncDrawerAccessibility();
 if(lastTeam===state.team.name&&Number.isFinite(lastBalance)&&lastBalance!==state.team.credits&&!careerSnapshot){const el=document.querySelector('.top-account>strong');el?.classList.add('balance-changed');if(el)el.title='Изменение баланса: '+signed(state.team.credits-lastBalance)+' CR';}
 lastTeam=state.team.name;lastBalance=state.team.credits;
 if(animatedScreen!==(race?'race':state.screen)+(state.screen==='weekend'?sessionStage??weekendStage(state):'')){document.querySelector('.main')?.classList.add('screen-arrival');animatedScreen=(race?'race':state.screen)+(state.screen==='weekend'?sessionStage??weekendStage(state):'');}
}
function readiness(c){
 const problems=inspect(c),forecast=financialForecast(state);
 const checks=[
  [!!c.driver,'Пилот назначен',c.driver?.name??'Откройте состав команды','go:drivers'],
  [c.championship.cars.includes(c.spec.id)&&c.car.condition>=30,'Машина готова',esc(c.spec.name)+' · состояние '+Math.round(c.car.condition)+'%','go:garage'],
  [!!state.practice,'Данные с трассы',state.practice?'Лучший круг '+time(state.practice.time):'Тренировка уточнит подготовку','go:weekend'],
  [!!state.grid,'Квалификация',state.grid?'Позиция P'+(state.grid.findIndex(p=>p.id==='player')+1):'Определит стартовую позицию','go:weekend']
 ];
 return {checks,problems,forecast};
}
function dashboard(){
 const c=context(state,u),r=readiness(c),step=nextStep(state,c),first=state.clock.rounds===0&&state.settings?.guidance!==false;
 const project=(state.projects??[])[0]??state.construction;
 layout('Гоночный штаб',first?'Всё готово для первого знакомства с трассой.':'Следующий старт — следующий шанс.',
 '<div class="clarity-hq-lead"><section class="venue-hero"><img class="venue-photo" src="assets/venues/'+esc(c.track.id)+'.webp" alt="'+esc(c.track.name)+'"><div class="venue-shade"></div><div class="venue-hero-top">'+badge('ЭТАП '+(state.team.round+1)+' / '+c.championship.rounds)+'<span class="weather">'+esc(weatherLabel[c.forecast])+'</span></div><div class="venue-hero-copy"><span class="eyebrow">'+esc(c.championship.name)+'</span><h2>'+esc(c.track.name)+'</h2><p>'+c.laps+' '+lapWord(c.laps)+' · '+esc(c.spec.name)+'</p></div></section><section class="next-move"><span class="eyebrow">'+(first?'ТВОЯ ПЕРВАЯ ГОНКА':'СЛЕДУЮЩИЙ ШАГ')+'</span><h2>'+esc(step.title)+'</h2><p>'+esc(step.detail)+'</p>'+btn((r.problems.length?'Исправить подготовку':step.stage==='strategy'?'К старту':step.stage==='qualifying'?'К квалификации':'Подготовить гонку')+' '+icon('arrow'),'go:'+step.route,'primary wide')+'<div class="journey-dots" aria-label="Подготовка гонки"><span class="'+(state.practice?'done':'current')+'">01 <b>Тренировка</b></span><span class="'+(state.grid?'done':state.practice?'current':'')+'">02 <b>Квалификация</b></span><span>03 <b>Гонка</b></span></div>'+(first?'<small>Покупки и найм для первого старта не нужны.</small>':'')+'</section></div>'+
 (r.forecast.debt||r.forecast.projected<0?notice('Бюджет требует внимания. '+btn('Проверить расходы','go:finance','text'),true):'')+
 '<div class="team-glance"><button data-action="go:garage"><img src="assets/cars/'+esc(c.spec.id)+'.webp" alt=""><div><small>Твоя машина</small><strong>'+esc(c.spec.name)+'</strong><span>'+Math.round(c.car.condition)+'% состояния</span></div>'+icon('arrow',18)+'</button><button data-action="go:drivers"><span class="avatar">'+esc(initials(c.driver?.name))+'</span><div><small>За рулём</small><strong>'+esc(c.driver?.name??'Назначить пилота')+'</strong><span>'+Math.round(c.driver?.stamina??100)+'% формы</span></div>'+icon('arrow',18)+'</button><button data-action="go:development">'+icon('development',28)+'<div><small>Развитие команды</small><strong>'+esc(project?.name??'Найти преимущество')+'</strong><span>'+(project?project.remaining+' '+roundWord(project.remaining)+' до завершения':'Детали, технологии и база')+'</span></div>'+icon('arrow',18)+'</button></div>'+
 '<details class="team-overview"><summary>Сезон и задачи команды</summary><div class="metrics-row">'+metric('Очки',state.team.points)+metric('Победы',state.team.wins)+metric('Репутация',state.team.reputation)+'</div>'+teamGoals(state,u).filter(g=>!g.done).slice(0,3).map(g=>row(esc(g.title),'',btn('Открыть',g.action??'go:championship','text'))).join('')+btn('Календарь и контракты','go:calendar','text')+'</details>'+
 (state.decisions?.length?'<section class="section"><h2>Решение между гонками</h2>'+state.decisions.slice(0,1).map(d=>'<article class="decision"><h3>'+esc(d.title)+'</h3><div class="decision-options">'+d.options.map(o=>'<button data-action="decision:'+esc(d.id)+':'+esc(o.id)+'"><strong>'+esc(o.label)+'</strong><small>'+esc(o.effect)+'</small></button>').join('')+'</div></article>').join('')+'</section>':'')
 );
}
function garage(){
 const previousCanvas=garageView?document.querySelector('#garage-canvas'):null;
 const c=context(state,u),car=c.car,hw=hardware(c.spec),f=forecast(c.spec,c.setup),service=serviceQuote(state);
 const activeStatus=c.championship.cars.includes(c.spec.id)?badge('ДОПУЩЕН','positive'):badge('ВНЕ РЕГЛАМЕНТА','warning');
 const fleet=state.garage.map(g=>{const spec=u.cars.find(x=>x.id===g.specId);return '<button class="fleet-car '+(g.id===state.activeCar?'selected':'')+'" data-action="car:'+esc(g.id)+'"><img src="assets/cars/'+g.specId+'.webp" alt=""><div><small>'+esc(spec.klass)+'</small><strong>'+esc(spec.name)+'</strong><span>'+Math.round(g.condition)+'% состояние</span></div>'+(g.id===state.activeCar?icon('check',18):icon('arrow',18))+'</button>';}).join('');
 const catalog=u.cars.map(model=>{const allowed=c.championship.cars.includes(model.id),owned=state.garage.some(g=>g.specId===model.id);return '<article class="catalog-model"><button class="catalog-image" data-action="compare:'+model.id+'" aria-label="Сравнить '+esc(model.name)+'"><img src="assets/cars/'+model.id+'.webp" alt="'+esc(model.name)+'" loading="lazy"></button><div class="catalog-copy"><span class="eyebrow">'+esc(model.klass)+'</span><h3>'+esc(model.name)+'</h3><p>'+Math.round(model.phys.top*3.6)+' км/ч · '+(hardware(model).electric?'Электропривод':hardware(model).drive)+'</p><div class="catalog-price"><strong>'+fmt(model.price)+' <small>CR</small></strong>'+badge(owned?'В гараже':allowed?'Допущен':'Другой регламент',owned||allowed?'positive':'')+'</div>'+actions(btn('Купить','buy:'+model.id,'primary',model.price===0||state.team.credits<model.price||state.garage.length>=state.facilities.garage+1),btn('Сравнить','compare:'+model.id))+'</div></article>';}).join('');
 const comparison=u.cars.find(x=>x.id===compareCar)??u.cars[1],cf=forecast(comparison,factorySetup(comparison));
 const compareRows=[['Мощность',Math.round(f.powerKw),Math.round(cf.powerKw),'кВт'],['Масса',f.mass,cf.mass,'кг'],['Скорость, расчёт',Math.round(f.topKmh),Math.round(cf.topKmh),'км/ч'],['Привод',hw.drive,hardware(comparison).drive,''],['Допуск',c.championship.cars.includes(c.spec.id)?'Да':'Нет',c.championship.cars.includes(comparison.id)?'Да':'Нет','']];
 layout('Гараж','Правильная машина. Подготовленная к правильной трассе.', '<div class="tabs" role="group" aria-label="Гараж">'+[['fleet','Наши машины'],['catalog','Каталог APEX'],['compare','Сравнение']].map(([id,label])=>btn(label,'garage-tab:'+id,garageTab===id?'active':'')).join('')+'</div>'+
 (garageTab==='catalog'?'<div class="model-gallery">'+catalog+'</div>':garageTab==='compare'?'<section class="comparison"><div class="comparison-cars"><div><img src="assets/cars/'+c.spec.id+'.webp" alt=""><span class="eyebrow">АКТИВНАЯ МАШИНА</span><h2>'+esc(c.spec.name)+'</h2></div><span class="versus">/</span><div><img src="assets/cars/'+comparison.id+'.webp" alt=""><label class="field">Сравнить с<select id="compare-car">'+u.cars.filter(x=>x.id!==c.spec.id).map(x=>'<option value="'+x.id+'" '+(x.id===comparison.id?'selected':'')+'>'+esc(x.name)+'</option>').join('')+'</select></label></div></div><div class="comparison-stats">'+compareRows.map(([n,a,b,unit])=>'<div><strong>'+a+' <small>'+unit+'</small></strong><span>'+n+'</span><strong>'+b+' <small>'+unit+'</small></strong></div>').join('')+'</div>'+actions(btn('Купить '+esc(comparison.name)+' · '+fmt(comparison.price)+' CR','buy:'+comparison.id,'primary',comparison.price===0||state.team.credits<comparison.price),btn('Каталог','garage-tab:catalog'))+'</section>':
 '<div class="garage-layout"><section class="garage-showroom"><div class="showroom-top"><span class="eyebrow">ПИТ-БОКС / '+String(state.garage.findIndex(g=>g.id===car.id)+1).padStart(2,'0')+'</span>'+activeStatus+'</div>'+(garageView?'<canvas class="showroom-canvas" id="garage-canvas" aria-label="Трёхмерная модель '+esc(c.spec.name)+'"></canvas><div class="viewer-tools">'+btn('↶','rotate:left','icon-button')+btn('↷','rotate:right','icon-button')+btn('−','zoom:out','icon-button')+btn('+','zoom:in','icon-button')+btn('Фото','garage-view','text')+'</div>':'<img class="showroom-photo" src="assets/cars/'+c.spec.id+'.webp" alt="'+esc(c.spec.name)+'">'+btn('Осмотреть в 3D '+icon('arrow',16),'garage-view','showroom-view'))+'<div class="showroom-caption"><span class="eyebrow">'+esc(c.spec.klass)+'</span><h2>'+esc(c.spec.name)+'</h2><p>'+esc(c.spec.blurb)+'</p></div></section><aside class="car-dossier"><span class="eyebrow">ТЕХНИЧЕСКИЙ ПАСПОРТ</span><div class="dossier-specs">'+metric('Скорость, расчёт',Math.round(f.topKmh)+'<small>км/ч</small>')+metric('Мощность',Math.round(f.powerKw)+'<small>кВт</small>')+'</div>'+meter(car.condition,'Состояние машины','%')+'<dl class="spec-list"><div><dt>Привод</dt><dd>'+hw.drive+'</dd></div><div><dt>Масса</dt><dd>'+f.mass+' кг</dd></div><div><dt>Трансмиссия</dt><dd>'+(hw.electric?'Одноступенчатый редуктор':hw.gears+' передач')+'</dd></div><div><dt>Пилот</dt><dd>'+esc(c.driver?.name??'Не назначен')+'</dd></div></dl>'+actions(btn('Подготовить сетап '+icon('arrow',16),'go:tuning','primary wide'),btn((service.credit?'Ремонт в кредит · ':'Обслужить · ')+fmt(service.cost)+' CR','service','wide',!service.available)+(service.credit?'<p class="field-help">Аварийный ремонт вернёт допуск. Неоплаченная сумма станет задолженностью.</p>':service.reason&&car.condition<100?'<p class="field-help">'+esc(service.reason)+'</p>':''),btn('Компоненты и разработка','go:development','text wide'))+'</aside></div><section class="section">'+panelHead('ПАРК КОМАНДЫ','Наши автомобили',badge(state.garage.length+' / '+(state.facilities.garage+1)+' МЕСТ'))+'<div class="fleet">'+fleet+'</div>'+(state.garage.length>1?'<div class="fleet-actions">'+state.garage.filter(g=>g.id!==state.activeCar).map(g=>btn('Продать '+esc(u.cars.find(s=>s.id===g.specId).name),'sell:'+g.id,'text')).join('')+'</div>':'')+'</section>'),
 btn('Каталог '+icon('arrow',16),'garage-tab:catalog'));
 if(garageView&&garageTab==='fleet'){
  if(previousCanvas)document.querySelector('#garage-canvas')?.replaceWith(previousCanvas);
  try{graphics.drawGarage(document.querySelector('#garage-canvas'),c.spec,state.team.color,garageAngle,garageZoom);}catch{dispose3d();garageView=false;toast('3D недоступно на этом устройстве. Показано фото.',true);garage();}
 }
}


function driverCard(person,market=false){
 const profile=driverProfile(person),stats=profile.stats,active=person.id===state.driver;
 return '<article class="driver-card '+(active?'selected':'')+'"><div class="driver-card-head"><span class="driver-number">'+String((person.id==='starter'?7:person.id==='d1'?16:person.id==='d2'?24:44)).padStart(2,'0')+'</span>'+badge(active?'ОСНОВНОЙ':market?'НА РЫНКЕ':profile.age<24?'МОЛОДОЙ ПИЛОТ':'РЕЗЕРВ',active?'positive':'')+'</div><div class="driver-identity"><span class="avatar">'+esc(initials(person.name))+'</span><div><h2>'+esc(person.name)+'</h2><p>'+profile.age+' '+yearWord(profile.age)+' · потенциал '+profile.potential+'</p></div></div><div class="driver-summary">'+metric('Темп',Math.round(stats.pace))+metric('Стабильность',Math.round(stats.concentration))+metric('Квалификация',Math.round(stats.qualifying))+'</div><details class="driver-skills session-details"><summary>Все 8 навыков</summary><div class="driver-stats">'+Object.entries(statLabels).map(([id,label])=>meter(stats[id],label)).join('')+'</div></details><div class="contract-summary"><span>'+fmt(person.wage)+' CR / этап</span><strong>'+(market?fmt(person.cost)+' CR при подписании':person.remaining==null?'Бессрочно':person.remaining+' '+roundWord(person.remaining))+'</strong></div>'+(market?btn('Обсудить контракт','candidate:'+person.id,'wide'):(actions(btn(active?'Назначен на гонку':'Назначить','driver:'+person.id,active?'':'primary',active),btn('Подготовка','training-select:'+person.id))+(person.remaining!=null&&person.remaining<=3?btn('Продлить · '+fmt(person.wage)+' CR','renew:'+person.id,'text'):'') ))+'</article>';
}
let trainingDriver='',trainingFocus='pace';
function drivers(){
 const owned=state.personnel.filter(p=>p.role==='Пилот'),market=staff.filter(p=>p.role==='Пилот'&&!owned.some(x=>x.id===p.id));
 const person=owned.find(p=>p.id===trainingDriver)??owned.find(p=>p.id===state.driver)??owned[0];
 const quote=person?trainingQuote(state,person.id,trainingFocus):null;
 const existing=(state.projects??[]).find(p=>p.kind==='training');
 layout('Пилоты','Назначь пилота на гонку. Для роста выбери один навык.',
 '<div class="driver-roster">'+owned.map(p=>driverCard(p)).join('')+'</div><section class="section training-panel"><div><span class="eyebrow">ПОДГОТОВКА ПИЛОТА</span><h2>Раскрыть потенциал.</h2><p>Выбери навык и сравни ожидаемый рост со стоимостью. Работа завершится через указанное число этапов.</p>'+(existing?notice('В работе: '+esc(existing.name)+' · '+existing.remaining+' '+roundWord(existing.remaining)):'')+'</div>'+(person?'<div class="training-controls form"><label class="field">Пилот<select id="training-driver">'+owned.map(p=>'<option value="'+p.id+'" '+(p.id===person.id?'selected':'')+'>'+esc(p.name)+'</option>').join('')+'</select></label><label class="field">Направление<select id="training-focus">'+Object.entries(statLabels).map(([id,label])=>'<option value="'+id+'" '+(id===trainingFocus?'selected':'')+'>'+label+'</option>').join('')+'</select></label><p class="field-help">'+esc(quote?.reason||(quote?.gain?('Ожидаемый рост +'+quote.gain+' · '+quote.rounds+' '+roundWord(quote.rounds)):'Рост ограничен потенциалом пилота.'))+'</p>'+btn('Начать тренировку · '+fmt(quote?.cost??0)+' CR','train:'+person.id,'primary',!quote?.available)+'</div>':'')+'</section><section class="section">'+panelHead('ТРАНСФЕРЫ','Пилоты на рынке',btn('Все контракты ↗','go:staff','text'))+'<div class="driver-roster market-roster">'+market.map(p=>driverCard(p,true)).join('')+'</div></section>');
}
const roleText={'Пилот':'Темп, ошибки, работа с шинами и борьба на трассе.','Инженер':'Сроки и качество разработок, подготовка сетапа.','Механик':'Обслуживание машины и время работы на пит-стопе.','Стратег':'План гонки и рекомендации по шинам и погоде.','Тренер':'Эффективность подготовки и развития пилотов.','Коммерческий директор':'Условия спонсорства и коммерческие доходы.','Коммерсант':'Условия спонсорства и коммерческие доходы.'};
function candidateForm(person){
 return '<details class="contract candidate-'+person.id+'" '+(staffTab===person.id?'open':'')+'><summary><span class="avatar small">'+esc(initials(person.name))+'</span><span><strong>'+esc(person.name)+'</strong><small>'+esc(person.role)+' · навык '+person.skill+'</small></span><span class="contract-cost">'+fmt(person.cost)+' CR</span></summary><div class="contract-body"><p>'+esc(roleText[person.role]??'Специалист команды.')+'</p><div class="contract-fields"><label class="field">Зарплата за этап<input id="wage-'+person.id+'" type="number" min="1" max="'+person.wage*2+'" step="1" value="'+person.wage+'"></label><label class="field">Срок договора<select id="term-'+person.id+'"><option value="3">3 этапа</option><option value="6" selected>6 этапов</option><option value="9">9 этапов</option></select></label></div><p class="field-help">Короткий контракт дороже по зарплате. При досрочном расторжении — компенсация одного этапа.</p>'+btn('Предложить контракт · '+fmt(person.cost)+' CR','hire:'+person.id,'primary',state.team.credits<person.cost)+'</div></details>';
}
function team(){
 const roles=['all',...new Set(staff.map(p=>p.role))],activeRole=roles.includes(staffTab)?staffTab:'all';
 const own=state.personnel.filter(p=>activeRole==='all'||p.role===activeRole);
 const candidates=staff.filter(p=>!state.personnel.some(x=>x.id===p.id)&&(activeRole==='all'||p.role===activeRole));
 const wages=state.personnel.reduce((n,p)=>n+p.wage,0);
 layout('Персонал и контракты','Каждый специалист приносит пользу. Каждый контракт — обязательство.',
 '<div class="staff-overview"><div><span class="eyebrow">СОСТАВ КОМАНДЫ</span><strong>'+state.personnel.length+' <small>специалистов</small></strong></div><div><span class="eyebrow">ЗАРПЛАТЫ / ЭТАП</span><strong>'+fmt(wages)+' <small>CR</small></strong></div><p>Сравните вклад сотрудника с расходами на весь срок контракта.</p></div><div class="tabs compact" aria-label="Роли">'+roles.map(role=>btn(role==='all'?'Все роли':esc(role),'staff-tab:'+role,role===activeRole?'active':'')).join('')+'</div><div class="staff-layout"><section class="staff-list">'+panelHead('ДЕЙСТВУЮЩИЕ ДОГОВОРЫ','Наш состав')+own.map(p=>'<article class="employee-row"><span class="avatar">'+esc(initials(p.name))+'</span><div class="employee-details"><span class="eyebrow">'+esc(p.role)+(p.id===state.driver?' / ОСНОВНОЙ ПИЛОТ':'')+'</span><h3>'+esc(p.name)+'</h3><p>'+esc(roleText[p.role]??'Работает в команде.')+'</p><div class="employee-contract"><span>Навык <b>'+p.skill+'</b></span><span><b>'+fmt(p.wage)+' CR</b> / этап</span><span>'+(p.remaining==null?'Бессрочно':'Осталось <b>'+p.remaining+'</b> '+roundWord(p.remaining))+'</span></div><div class="row-actions">'+(p.role==='Пилот'?btn(p.id===state.driver?'Назначен':'Назначить','driver:'+p.id,'text',p.id===state.driver):'')+(p.remaining!=null&&p.remaining<=3?btn('Продлить · '+fmt(p.wage)+' CR','renew:'+p.id,'text'):'')+btn('Завершить контракт','fire:'+p.id,'text negative')+'</div></div></article>').join('')+'</section><aside class="staff-market">'+panelHead('ДОСТУПНЫЕ СПЕЦИАЛИСТЫ','Рынок персонала')+(candidates.length?candidates.map(candidateForm).join(''):empty('Состав укомплектован','Кандидатов с выбранной ролью сейчас нет.'))+'</aside></div>');
 if(!roles.includes(staffTab))document.querySelector('.candidate-'+staffTab)?.setAttribute('open','');
}
let projectApproach='balanced',projectStaff='';
function projectProgress(project){
 return '<article class="project-progress"><div><span class="eyebrow">'+esc(project.kind==='training'?'ПОДГОТОВКА ПИЛОТА':project.kind==='research'?'ИССЛЕДОВАНИЕ':'ИНЖЕНЕРНЫЙ ПРОЕКТ')+'</span><h3>'+esc(project.name??project.id)+'</h3><p>'+esc(({safe:'Надёжный подход',balanced:'Сбалансированный подход',bold:'Форсированный подход'}[project.approach]??''))+'</p></div><div class="project-count"><strong>'+project.remaining+'</strong><span>'+roundWord(project.remaining)+' до завершения</span></div><div class="progress-track"><i style="width:'+Math.max(0,Math.min(100,(1-project.remaining/(project.total??project.remaining))*100))+'%"></i></div></article>';
}
function development(){
 const c=context(state,u),options=developmentOptions(state,u).filter(o=>o.group===developmentTab);
 const selected=options.find(o=>o.id===projectSelection)??options[0];if(selected)projectSelection=selected.id;
 const engineers=state.personnel.filter(p=>p.role==='Инженер');
 const quote=selected?projectQuote(state,u,selected.id,{approach:projectApproach,staffId:projectStaff||engineers[0]?.id}):null;
 const groupNames={factory:'Заводские пакеты',part:'Свои детали',research:'Технологии'};
 layout('Разработка','Выбери улучшение, затем проверь эффект, стоимость и срок.',
 '<div class="development-context"><img src="assets/cars/'+c.spec.id+'.webp" alt=""><div><span class="eyebrow">МАШИНА В РАБОТЕ</span><strong>'+esc(c.spec.name)+'</strong><small>'+esc(hardware(c.spec).electric?'Электрическая силовая установка':'Двигатель внутреннего сгорания')+'</small></div>'+btn('Сменить машину ↗','go:garage','text')+'</div>'+
 ((state.projects??[]).length?'<div class="active-projects">'+state.projects.map(projectProgress).join('')+'</div>':'')+
 '<div class="tabs" aria-label="Направления разработки">'+Object.entries(groupNames).map(([id,label])=>btn(label,'development-tab:'+id,developmentTab===id?'active':'')).join('')+'</div><div class="engineering-layout"><section class="engineering-options"><div class="engineering-intro"><h2>'+groupNames[developmentTab]+'</h2><p>'+({factory:'Готовые решения — лицензия команды для текущих и будущих машин. Устанавливаются сразу.',part:'Деталь разрабатывается для выбранной машины. Инженер, бюджет и подход определяют срок и риск.',research:'Знания открывают технические возможности команды. Прогресс ограничен тремя уровнями.'}[developmentTab])+'</p></div>'+options.map(o=>'<button class="engineering-option '+(o.id===selected?.id?'selected':'')+'" data-action="project-select:'+o.id+'"><span class="part-icon">'+icon(o.id.includes('aero')?'weekend':o.id.includes('power')||o.id.includes('engine')?'events':'development',23)+'</span><div><strong>'+esc(o.name)+'</strong><span>Уровень '+o.level+' / '+o.maxLevel+(o.reason?' · '+esc(o.reason):'')+'</span></div><b>'+fmt(o.cost)+'<small>CR</small></b></button>').join('')+'</section><aside class="project-brief">'+(selected&&quote?'<span class="eyebrow">ЗАЯВКА НА ПРОЕКТ</span><h2 tabindex="-1">'+esc(selected.name)+'</h2><p>'+esc(quote.effect??selected.effect)+'</p>'+(developmentTab!=='factory'?'<div class="form"><label class="field">Подход<select id="project-approach"><option value="safe" '+(projectApproach==='safe'?'selected':'')+'>Надёжный</option><option value="balanced" '+(projectApproach==='balanced'?'selected':'')+'>Сбалансированный</option><option value="bold" '+(projectApproach==='bold'?'selected':'')+'>Форсированный</option></select></label><label class="field">Ведущий инженер<select id="project-staff">'+engineers.map(p=>'<option value="'+p.id+'" '+(projectStaff===p.id?'selected':'')+'>'+esc(p.name)+' · '+p.skill+'</option>').join('')+'</select></label></div>':'')+'<dl class="project-quote"><div><dt>Бюджет</dt><dd>'+fmt(quote.cost)+' CR</dd></div><div><dt>Завершение</dt><dd>'+(quote.rounds?quote.rounds+' '+roundWord(quote.rounds):'Сразу')+'</dd></div><div><dt>Риск неудачи</dt><dd>'+Math.round((quote.risk??0)*100)+'%</dd></div></dl>'+(quote.reason?'<p class="field-help">'+esc(quote.reason)+'</p>':'')+btn(developmentTab==='factory'?'Купить пакет':'Запустить проект','develop:'+selected.id,'primary wide',!quote.available):empty('Направления завершены','Все доступные технологии этого раздела освоены.'))+'</aside></div>',btn('Техническая база ↗','go:facilities','text'));
}
function facilities(){
 const options=facilityOptions(state),upkeep=financialForecast(state).upkeep;
 layout('Техническая база','Возможности команды начинаются здесь. Содержание базы входит в бюджет каждого этапа.',
 '<div class="base-overview compact-overview"><span class="eyebrow">ИНФРАСТРУКТУРА / APEX</span><h2>Текущая база</h2><div>'+metric('Содержание / этап',fmt(upkeep)+' <small>CR</small>')+metric('Объектов',options.length)+'</div></div>'+
 (state.construction?notice('Строительство: '+esc(options.find(o=>o.id===state.construction.id)?.name??state.construction.id)+' · ещё '+state.construction.remaining+' этапа'):'')+
 '<div class="facility-list">'+options.map((o,index)=>'<article class="facility"><div class="facility-index">'+String(index+1).padStart(2,'0')+'</div><div class="facility-description"><span class="eyebrow">УРОВЕНЬ '+o.level+' / '+o.maxLevel+'</span><h2>'+esc(o.name)+'</h2><p>'+esc(o.effect)+'</p><div class="level-blocks">'+Array.from({length:o.maxLevel},(_,i)=>'<span class="'+(i<o.level?'built':'')+'"></span>').join('')+'</div></div><div class="facility-investment"><span>Содержание '+fmt(o.upkeep*o.level)+' CR / этап · +'+fmt(o.upkeep)+' после улучшения</span><strong>'+fmt(o.cost)+' <small>CR</small></strong><small>'+o.rounds+' '+roundWord(o.rounds)+' · '+esc(o.reason??'')+'</small>'+btn(o.level>=o.maxLevel?'Максимальный уровень':'Улучшить','facility:'+o.id,'',!o.available)+'</div></article>').join('')+'</div>');
}
let ledgerFilter='all';
function finance(){
 const f=financialForecast(state),ledger=state.ledger.filter(x=>ledgerFilter==='all'||(ledgerFilter==='income'?x.amount>0:x.amount<0));
 const timeline=new Map();for(const e of [...state.ledger].reverse())if(Number.isFinite(e.balance))timeline.set(e.step??0,{label:'Этап '+(e.step??0),value:e.balance});
 const chart=[...timeline.values()].slice(-12);
 const recent=state.ledger.filter(e=>(e.step??0)>=Math.max(0,(state.clock?.rounds??0)-3));
 const income=recent.filter(e=>e.amount>0).reduce((n,e)=>n+e.amount,0),expense=-recent.filter(e=>e.amount<0).reduce((n,e)=>n+e.amount,0);
 layout('Финансы','Проверь, сколько останется после следующего этапа.',
 '<div class="finance-lead"><section class="balance-panel"><span class="eyebrow">СРЕДСТВА КОМАНДЫ</span><div class="big-balance">'+fmt(f.balance)+'<small>CR</small></div><div class="cash-details"><span>Задолженность по расходам <b class="'+(f.debt?'negative':'')+'">'+fmt(f.debt)+' CR</b></span><span>Гарантированный спонсор <b>+'+fmt(f.guaranteedSponsor??0)+' CR</b></span><span>Остаток аванса к возврату <b>'+fmt(f.advanceDebt)+' CR</b></span></div><div class="finance-chart">'+lineChart(chart,{label:'Баланс команды по игровым этапам',money:true})+'</div></section><aside class="budget-forecast"><span class="eyebrow">ПЛАН СЛЕДУЮЩЕГО ЭТАПА</span><h2>Держим дистанцию.</h2><dl class="forecast-list"><div><dt>Зарплаты</dt><dd>−'+fmt(f.wages)+' CR</dd></div><div><dt>Содержание базы</dt><dd>−'+fmt(f.upkeep)+' CR</dd></div><div><dt>Участие</dt><dd>−'+fmt(f.entryFee)+' CR</dd></div><div><dt>Спонсор, гарантированно</dt><dd>+'+fmt(f.guaranteedSponsor??0)+' CR</dd></div><div><dt>Призовые за 4-е место</dt><dd>+'+fmt(f.middlePrize)+' CR</dd></div>'+(f.advanceRepayment?'<div><dt>Возврат аванса</dt><dd>−'+fmt(f.advanceRepayment)+' CR</dd></div>':'')+(f.debt?'<div><dt>Погашение задолженности</dt><dd>−'+fmt(f.debt)+' CR</dd></div>':'')+'<div class="forecast-total"><dt>Остаток, 4-е место</dt><dd class="'+(f.projected<0?'negative':'')+'">'+fmt(f.projected)+' CR</dd></div></dl><p class="field-help">При техническом сходе: '+fmt(f.worstCase)+' CR · при победе: '+fmt(f.bestCase)+' CR. Бонусы и призовые зависят от результата. Итоговая награда сезона учитывается отдельно.</p>'+btn('Условия спонсора ↗','go:sponsors','text')+'</aside></div>'+
 '<div class="finance-summary">'+metric('Доходы за 3 этапа',signed(income)+'<small>CR</small>')+metric('Расходы за 3 этапа','−'+fmt(expense)+'<small>CR</small>')+metric('Чистый поток',signed(income-expense)+'<small>CR</small>')+'</div>'+
 ((f.debt>0||f.balance<1000)?'<section class="recovery-panel"><div><span class="eyebrow">ФИНАНСОВОЕ ВОССТАНОВЛЕНИЕ</span><h2>Вернуться в борьбу.</h2><p>Сократите фонд зарплат, продайте резервную машину или выберите доступную серию на следующий сезон. Аванс даёт 1 800 CR; возврат — по 650 CR из трёх следующих выплат. Один аванс за сезон. Задолженность по расходам погашается из доходов; можно перечислить доступные средства сразу.</p></div>'+actions(btn('Погасить '+fmt(Math.min(f.balance,f.debt))+' CR','repay-debt','',f.debt<=0||f.balance<=0),btn('Запросить аванс','advance','primary',f.balance>=1000||!!state.finance?.advance||state.finance?.advanceSeasons?.includes(state.team.season)),btn('Контракты','go:staff'),btn('Автомобили','go:garage'))+'</section>':'')+
 '<section class="section ledger-section">'+panelHead('ФИНАНСОВЫЙ ЖУРНАЛ','Все операции','<div class="tabs compact">'+[['all','Все'],['income','Доходы'],['expense','Расходы']].map(([id,label])=>btn(label,'ledger:'+id,ledgerFilter===id?'active':'')).join('')+'</div>')+(ledger.length?'<div class="ledger">'+ledger.slice(0,80).map(e=>'<article class="ledger-entry"><span class="ledger-icon">'+icon(e.amount>=0?'finance':'development',18)+'</span><div><strong>'+esc(e.label)+'</strong><small>Этап '+(e.step??0)+(e.source?' · '+esc(journalParty(e.source)):'')+(e.recipient?' → '+esc(journalParty(e.recipient)):'')+'</small></div><b class="'+(e.amount>0?'positive':'')+'">'+signed(e.amount)+' <small>CR</small></b>'+(Number.isFinite(e.balance)?'<span class="ledger-balance">'+fmt(e.balance)+' CR</span>':'')+'</article>').join('')+'</div>':empty('Начинаем с чистого листа','В журнале появятся покупки, призовые, зарплаты и прочие операции.'))+'</section>');
}
function sponsorsScreen(){
 const active=state.sponsor;
 layout('Спонсоры','Сравни гарантированный доход, цель и штраф. У команды один действующий договор.',
 (active?'<section class="sponsor-active"><span class="sponsor-monogram">'+esc(initials(active.name))+'</span><div><span class="eyebrow">ДЕЙСТВУЮЩИЙ ПАРТНЁР</span><h2>'+esc(active.name)+'</h2><p>Осталось '+active.remaining+' '+roundWord(active.remaining)+' · гарантированно '+fmt(active.pay)+' CR / этап</p><p>Бонус '+fmt(active.bonus)+' CR за топ-'+(active.goal??3)+(active.penalty?' · штраф за невыполнение '+fmt(active.penalty)+' CR':' · без штрафов')+'</p></div><div>'+metric('Гарантия / этап',fmt(active.pay)+'<small>CR</small>')+metric('Бонус',fmt(active.bonus)+'<small>CR</small>')+'</div></section>':'')+
 '<div class="sponsor-offers">'+sponsors.map((s,index)=>'<article class="sponsor-offer"><div class="sponsor-offer-head"><span class="sponsor-monogram">'+esc(initials(s.name))+'</span>'+badge(s.penalty?'НА РЕЗУЛЬТАТ':s.goal===1?'ЗА ПОБЕДУ':s.kind==='podium'?'ПОДИУМ':s.length>=5?'ДОЛГИЙ СРОК':'ГАРАНТИЯ')+'</div><h2>'+esc(s.name)+'</h2>'+(s.description?'<p>'+esc(s.description)+'</p>':'')+'<dl><div><dt>За каждый этап</dt><dd>'+fmt(s.pay)+' CR</dd></div><div><dt>Бонус за топ-'+s.goal+'</dt><dd>'+fmt(s.bonus)+' CR</dd></div><div><dt>Длительность</dt><dd>'+s.length+' '+roundWord(s.length)+'</dd></div><div><dt>Штраф за невыполнение</dt><dd>'+fmt(s.penalty??0)+' CR</dd></div><div><dt>Репутация</dt><dd>'+s.rep+'</dd></div></dl>'+btn(active?'Есть действующий договор':state.team.reputation<s.rep?'Нужна репутация '+s.rep:'Обсудить договор','sponsor-review:'+s.id,active?'':'primary',!!active||state.team.reputation<s.rep)+'</article>').join('')+'</div>');
}


function tuningField(p,v){
 const precision=String(p.step).split('.')[1]?.length??0,value=Number(Number(v[p.key]).toFixed(precision)),min=Number((Math.ceil(p.min/p.step)*p.step).toFixed(precision)),max=Number((Math.floor(p.max/p.step)*p.step).toFixed(precision));
 return '<label class="tuning-field"><span><strong>'+esc(p.label)+'</strong><small>'+esc(p.unit)+'</small></span><div class="tuning-value"><input type="range" data-tune="'+p.key+'" data-control="range" min="'+min+'" max="'+max+'" step="'+p.step+'" value="'+value+'" aria-label="'+esc(p.label)+'"><input type="number" data-tune="'+p.key+'" data-control="number" min="'+min+'" max="'+max+'" step="'+p.step+'" value="'+value+'" aria-label="'+esc(p.label)+', точное значение"></div></label>';
}
function tuning(){
 const c=context(state,u),hw=hardware(c.spec),f=forecast(c.spec,c.setup),v=c.setup.values,schema=parameterSchema(c.spec);
 const sections=[['engine',hw.electric?'Электропривод':'Силовая установка'],['gearing','Трансмиссия'],['diff','Дифференциал'],['suspension','Подвеска'],['tyres','Шины'],['brakes','Тормоза'],...(hw.wing?[['aero','Аэродинамика']]:[])];
 const presets=[['balanced','Заводской баланс','Исходные значения автомобиля.'],['track','Под эту трассу','Профиль под '+c.track.name+'.'],['speed','Скорость','Длиннее передачи, меньше угол крыла.'],['acceleration','Разгон','Короткая главная пара.'],['grip','Сцепление','Развал, прижим и контроль тяги.'],['stable','Стабильность','Спокойнее поведение на входе и выходе.']];
 const fields=tuneMode==='pro'?sections.map(([id,label])=>'<section class="tuning-group"><h3>'+label+'</h3>'+schema.filter(p=>p.section===id).map(p=>tuningField(p,v)).join('')+'</section>').join(''):schema.filter(p=>p.section===tuneSection).map(p=>tuningField(p,v)).join('');
 layout('Сетап автомобиля',esc(c.spec.name)+' / '+esc(c.track.name),
 '<div class="tuning-layout"><section class="tuning-workspace"><div class="tabs" aria-label="Режим настройки">'+[['quick','Быстрый'],['standard','Стандартный'],['pro','Профессиональный']].map(([id,label])=>btn(label,'tune-mode:'+id,tuneMode===id?'active':'')).join('')+'</div>'+
 (tuneMode==='quick'?'<div class="preset-grid">'+presets.map(([id,label,detail])=>'<button data-action="preset:'+id+'" class="preset-option"><span>'+icon(id==='track'?'weekend':id==='speed'?'events':'development',24)+'</span><strong>'+label+'</strong><small>'+esc(detail)+'</small><b>Применить ↗</b></button>').join('')+'</div>':(tuneMode==='standard'?'<div class="tuning-section-tabs">'+sections.map(([id,label])=>btn(label,'tune-section:'+id,id===tuneSection?'active':'')).join('')+'</div>':'')+'<div class="tuning-fields">'+fields+'</div>')+
 '<div class="tyre-choice"><span>'+icon('tyre',24)+'</span><label class="field">Шины для подготовки<select id="compound">'+compoundChoices(c.setup.compound,c.championship.soft)+'</select></label><p>Состав меняет сцепление и ресурс. Для гонки можно выбрать отдельный план.</p></div></section><aside class="setup-summary"><img src="assets/cars/'+c.spec.id+'.webp" alt=""><span class="eyebrow">РАСЧЁТ ИНЖЕНЕРА</span><h2>'+esc(c.spec.name)+'</h2><div class="setup-metrics">'+metric('Макс. скорость, расчёт',Math.round(f.topKmh)+'<small>км/ч</small>')+metric('Мощность',Math.round(f.powerKw)+'<small>кВт</small>')+metric('Масса',f.mass+'<small>кг</small>')+'</div><p class="field-help">Это расчёт по текущей конфигурации. Проверяйте поведение и время круга на тренировке.</p>'+btn('Совет инженера','engineer','wide')+'<details class="gear-detail"><summary>'+(hw.electric?'Одноступенчатый редуктор':'Передаточные числа')+'</summary>'+f.gears.map(g=>row((hw.electric?'Редуктор':'Передача '+g.gear),Math.round(g.shift)+' км/ч'+(g.drop?' · после переключения '+Math.round(g.drop)+' об/мин':''))).join('')+'</details><div class="setup-save form"><label class="field">Название сетапа<input id="setup-name" maxlength="40" placeholder="'+esc(c.track.name)+'"></label>'+btn('Сохранить сетап','save-setup','primary wide')+(c.car.saved?.length?'<label class="field">Сохранённые настройки<select id="saved-setup">'+c.car.saved.map((s,i)=>'<option value="'+i+'">'+esc(s.name??'Сетап')+(s.track?' · '+esc(s.track):'')+'</option>').join('')+'</select></label>'+btn('Загрузить сетап','load-setup','wide'):'')+'</div></aside></div>',actions(btn('Проверить на трассе '+icon('arrow',16),'go:weekend','primary'),btn(icon('back',16)+' В гараж','go:garage','text')));
}
function sessionTimeline(){
 return '<ol class="session-timeline">'+[['01','Тренировка',!!state.practice],['02','Квалификация',!!state.grid],['03','Гонка',false]].map(([n,title,done])=>'<li class="'+(done?'complete':'')+'"><b>'+(done?icon('check',16):n)+'</b><span>'+title+'</span></li>').join('')+'</ol>';
}
function practiceComparisons(){
 const rows=Array.isArray(state.practice?.comparisons)?state.practice.comparisons.filter(p=>p&&typeof p.name==='string'&&Number.isFinite(p.time)):[];
 return rows.length?'<details class="practice-comparisons"><summary>Сравнить измеренные конфигурации</summary>'+rows.map(p=>row(esc(p.name),'', '<strong>'+time(p.time)+'</strong>')).join('')+'</details>':'';
}
function planGlance(c,plan,grid){return metric('Старт',grid?'P'+(grid.findIndex(p=>p.id==='player')+1):'Нет квалификации')+metric('Шины',compoundLabel[plan.compound])+metric(hardware(c.spec).electric?'Энергия':'Топливо',Math.round(plan.fuel)+'%')+metric('Пит-стоп',plan.pitLap?'Круг '+plan.pitLap:'По ситуации');}
function refreshPlanGlance(){const panel=document.querySelector('.plan-glance');if(panel)panel.innerHTML=planGlance(context(state,u),state.strategy,weekendStage(state)==='strategy'?state.grid:null);}
function weekend(){
 const c=context(state,u),problems=inspect(c),testing=state.exhibition?.kind==='test',plan=state.strategy,q=state.qualifyingOptions;
 const stage=testing?'practice':sessionStage??weekendStage(state),grid=weekendStage(state)==='strategy'?state.grid:null,place=grid?.findIndex(p=>p.id==='player')+1;
 const tabs=testing?'':'<nav class="weekend-steps" aria-label="Этапы подготовки">'+[['practice','01','Тренировка'],['qualifying','02','Квалификация'],['strategy','03','План гонки']].map(([id,n,label])=>'<button data-action="session:'+id+'" '+(stage===id?'aria-current="step"':'')+'><span>'+n+'</span><strong>'+label+'</strong>'+((id==='practice'&&state.practice||id==='qualifying'&&grid)?icon('check',16):'')+'</button>').join('')+'</nav>';
 const venue='<section class="weekend-compact"><img src="assets/venues/'+esc(c.track.id)+'.webp" alt="'+esc(c.track.name)+'"><div><span class="eyebrow">'+esc(c.championship.name)+' · ЭТАП '+(state.team.round+1)+'</span><h2>'+esc(c.track.name)+'</h2><p>'+c.laps+' '+lapWord(c.laps)+' · '+esc(weatherLabel[c.forecast])+' · '+esc(c.spec.name)+'</p></div><details><summary>О трассе</summary>'+circuitDiagram(c.track)+'<p>'+(c.track.length/1000).toFixed(2)+' км · '+esc(c.driver?.name??'Пилот не назначен')+'</p></details></section>';
 let body='';
 if(stage==='practice'){
  body='<section class="session-focus"><div class="session-index">01</div><div><span class="eyebrow">'+(state.practice?'РЕЗУЛЬТАТ ВЫЕЗДА':'ПОЗНАКОМЬСЯ С ТРАССОЙ')+'</span><h2>'+(state.practice?'Первый ориентир получен.':'Сначала — один пробный круг.')+'</h2><p>'+(state.practice?'Это время для сравнения настроек. Квалификация определит место на старте.':'Посмотри время машины на этой трассе. Расходов на детали не будет.')+'</p>'+(state.practice?'<div class="practice-highlight"><strong>'+time(state.practice.time)+'</strong><span>измеренное время круга</span></div><details class="session-details"><summary>Что выяснил инженер</summary><p>'+esc(state.practice.feedback)+'</p>'+(state.practice.recommendedSetup?btn('Применить измеренный сетап','apply-practice'):'')+practiceComparisons()+'</details>':'')+'<div class="actions">'+btn(state.practice?'Повторить выезд':'На тренировку','practice',state.practice?'':'primary',!!problems.length)+(state.practice&&!testing?btn('К квалификации '+icon('arrow',16),'session:qualifying','primary'):'')+(!state.practice&&!testing?btn('Сразу к квалификации','session:qualifying','text'):'')+'</div>'+btn('Настроить машину','go:tuning','text')+'</div></section>';
 }else if(stage==='qualifying'){
  body='<section class="session-focus"><div class="session-index">02</div><div><span class="eyebrow">МЕСТО НА СТАРТЕ</span><h2>'+(grid?'Ты стартуешь с P'+place+'.':'Теперь — быстрый круг.')+'</h2><p>'+(grid?'Позиция определена. Осталось выбрать план на дистанцию.':'Квалификация расставит команды на решётке. Покупать новую машину не нужно.')+'</p>'+(grid?'<div class="qualifying-reveal"><strong>P'+place+'</strong><span>'+time(grid.find(p=>p.id==='player')?.time)+'</span></div><details class="session-details"><summary>Вся стартовая решётка</summary><table class="timing-table"><thead><tr><th>Поз.</th><th>Пилот</th><th>Время</th></tr></thead><tbody>'+grid.map((p,i)=>'<tr class="'+(p.id==='player'?'our-row':'')+'"><td>'+(i+1)+'</td><th>'+esc(p.name)+'</th><td>'+time(p.time)+'</td></tr>').join('')+'</tbody></table></details>':'')+'<details id="qualifying-settings" class="session-details"><summary>Настройки квалификации</summary><div class="two-fields form"><label class="field">Интенсивность<select id="quali-mode">'+[['balanced','Баланс'],['safe','Без лишнего риска'],['attack','Атаковать']].map(([id,label])=>'<option value="'+id+'" '+(q.mode===id?'selected':'')+'>'+label+'</option>').join('')+'</select></label><label class="field">Состав шин<select id="quali-compound">'+compoundChoices(q.compound,c.championship.soft)+'</select></label></div></details><div class="actions">'+btn(grid?'Повторить квалификацию':'На квалификацию','qualify',grid?'':'primary',!!problems.length)+(grid?btn('Выбрать план '+icon('arrow',16),'session:strategy','primary'):'')+'</div></div></section>';
 }else{
  const advice=recommendedStrategy(c);
  body='<section class="strategy-focus"><div><span class="eyebrow">03 · ПОСЛЕДНЯЯ ПРОВЕРКА</span><h2>Твой план на гонку.</h2><div class="plan-glance">'+planGlance(c,plan,grid)+'</div><div class="mode-options">'+[['save','Беречь'],['normal','Баланс'],['push','Атаковать']].map(([id,label])=>'<button data-action="plan-mode:'+id+'" class="'+(plan.mode===id?'selected':'')+'" aria-pressed="'+(plan.mode===id)+'"><strong>'+label+'</strong></button>').join('')+'</div><details class="session-details"><summary>Шины, запас и остановка</summary><div class="form two-fields"><label class="field">Стартовые шины<select id="plan-compound">'+compoundChoices(plan.compound,c.championship.soft)+'</select></label><label class="field">Запас '+(hardware(c.spec).electric?'энергии':'топлива')+', %<input id="plan-fuel" type="number" min="40" max="100" step="5" value="'+plan.fuel+'"></label><label class="field">Плановый пит-стоп<select id="plan-pit"><option value="0">По ситуации</option>'+Array.from({length:c.laps-1},(_,i)=>'<option value="'+(i+1)+'" '+(plan.pitLap===i+1?'selected':'')+'>После круга '+(i+1)+'</option>').join('')+'</select></label><label class="field">Шины на пит-стопе<select id="plan-pit-compound">'+compoundChoices(plan.pitCompound,c.championship.soft)+'</select></label></div></details><details class="session-details"><summary>Помочь с базовым планом</summary><p>'+esc(advice.reason)+'</p>'+btn('Применить базовый план','plan-default')+'</details></div><aside class="start-ticket"><span class="eyebrow">'+esc(c.track.name)+'</span><h3>'+esc(c.spec.name)+'</h3><p>'+esc(c.driver?.name??'Назначьте пилота')+'</p>'+(!grid?notice('Сначала определи стартовую позицию. '+btn('К квалификации','session:qualifying','text')):'<p>Во время гонки можно менять темп и вызывать пилота в боксы.</p>')+btn('На старт '+icon('arrow',16),'start','primary wide',!grid||!!problems.length)+'</aside></section>';
 }
 layout(testing?'Свободные тесты':'Гоночный уик-энд',testing?'Пробуй настройки и сравнивай измеренное время.':'Три шага. Одна цель — хороший заезд.',venue+(problems.length?notice(problems.map(esc).join('<br>'),true):'')+tabs+body);
}
function rivalOverview(){
 const rivals=state.opponents??[];
 return '<section class="rival-overview">'+panelHead('ГОНОЧНЫЕ ОРГАНИЗАЦИИ','Команды-соперники')+'<p>В каждой серии команды ведут отдельную гоночную программу. Они оплачивают машины, персонал, ремонт и разработки из собственного бюджета. Стиль определяет, куда она вкладывает средства.</p><div class="rival-teams">'+rivals.map(r=>{
 const model=u.cars.find(c=>c.id===r.specId),strengths=Object.entries(r.driver?.stats??{}).sort((a,b)=>b[1]-a[1]).slice(0,2).map(([key,value])=>statLabels[key]+' '+Math.round(value)).join(' · ');
 return '<article class="rival-team" style="--rival-color:'+esc(r.color)+'"><img src="assets/cars/'+esc(r.specId)+'.webp" alt="'+esc(model?.name??r.specId)+'"><div><span class="eyebrow">'+esc(({attack:'Атакующая',balanced:'Стабильная',youth:'Молодёжная',economy:'Экономная'}[r.style])??r.style)+'</span><h3>'+esc(r.name)+'</h3><p>'+esc(r.driver?.name??'Пилот')+' · '+esc(model?.name??r.specId)+'</p><small>'+esc(strengths)+'</small></div><div class="rival-figures">'+metric('Бюджет',fmt(r.credits)+'<small>CR</small>')+metric('Инженерия',esc(r.engineering)+'<small>ур.</small>')+metric('Долг',fmt(r.debt)+'<small>CR</small>')+'</div><details><summary>Развитие и решения команды</summary><p>База '+esc(r.base?.level??1)+' / 4 · зарплата пилота '+fmt(r.driver?.wage)+' CR / этап</p>'+[...(r.history??[])].reverse().slice(0,6).map(e=>row(esc(e.detail), 'Этап '+e.round+' · '+esc(e.type),'<strong>'+signed(e.amount)+' CR</strong>')).join('')+'</details></article>';
 }).join('')+'</div></section>';
}
let championshipTab='table';
function championship(){
 const c=context(state,u),current=currentSeries(state),table=seasonTable(state),statuses=leagueStatus(state,u.cars),highest=series.find(s=>s.id===state.team.highestLeague)??current;
 const tabs='<div class="tabs" aria-label="Чемпионат">'+[['table','Текущий сезон'],['leagues','Лиги и допуск'],['rivals','Команды-соперники']].map(([id,label])=>btn(label,'champ-tab:'+id,championshipTab===id?'active':'')).join('')+'</div>';
 let body;
 if(championshipTab==='rivals')body=rivalOverview();
 else if(championshipTab==='leagues')body='<section>'+panelHead('ПУТЬ К ВЕРШИНЕ','Пять лиг APEX')+'<p class="league-intro">Достигнутая лига команды: <strong>'+esc(highest.league)+'</strong>. Можно вернуться в клубную серию на доступных автомобилях — достигнутый статус сохранится. Серию выбирают до квалификации первого этапа сезона.</p><div class="league-path">'+statuses.map((s,i)=>{
 const spec=series.find(x=>x.id===s.id);
 return '<article class="league-entry '+(s.current?'current':'')+'"><div class="league-emblem"><span>'+String(i+1).padStart(2,'0')+'</span>'+icon('championship',26)+'</div><div><span class="eyebrow">'+esc(s.league)+'</span><h3>'+esc(s.name)+'</h3><p>'+spec.rounds+' '+roundWord(spec.rounds)+' · '+fmt(spec.entryFee)+' CR за участие</p><div class="league-requirements">'+s.requirements.map(r=>'<span class="'+(r.met?'met':'')+'">'+icon(r.met?'check':'info',13)+esc(r.label)+'</span>').join('')+'</div><details class="league-cars"><summary>Допущенные автомобили</summary><p>'+u.cars.filter(c=>spec.cars.includes(c.id)).map(c=>esc(c.name)).join(', ')+'</p></details></div>'+btn(s.current?'Текущая серия':'Подать заявку','series:'+s.id,s.available?'primary':'',!s.available||s.current)+'</article>';
 }).join('')+'</div></section>';
 else body='<section class="championship-banner"><div><span class="eyebrow">СЕЗОН '+String(state.team.season).padStart(2,'0')+' / ЛИГА КОМАНДЫ '+esc(highest.league)+'</span><h2>'+esc(current.name)+'</h2><p>'+current.rounds+' '+roundWord(current.rounds)+' · '+current.laps+' '+lapWord(current.laps)+' в гонке · '+esc(current.soft?'Слики разрешены':'Без шин Soft')+'</p>'+btn('Следующий этап '+icon('arrow',16),'go:weekend','primary light')+'</div><div class="championship-score"><strong>'+state.team.points+'</strong><span>очков команды</span></div></section><section class="section standings-section">'+panelHead('ТЕКУЩИЙ СЕЗОН','Положение команд',btn('Полный календарь ↗','go:calendar','text'))+(table.length?'<table class="standings-table"><thead><tr><th>№</th><th>Команда</th><th>Победы</th><th>Очки</th></tr></thead><tbody>'+table.map((t,i)=>'<tr class="'+(t.id==='player'?'our-row':'')+'"><td>'+String(i+1).padStart(2,'0')+'</td><th scope="row">'+esc(t.name)+(t.id==='player'?'<small>Наша команда</small>':'')+'</th><td>'+t.wins+'</td><td>'+t.points+'</td></tr>').join('')+'</tbody></table>':empty('Всё решится на трассе','Таблица начнёт заполняться после первого этапа сезона.'))+'</section>';
 layout('Чемпионат','Турнирное положение, путь по лигам и реальные соперники.',tabs+body);
}


function calendar(){
 const entries=calendarItems(state,u),current=currentSeries(state);
 const typeNames={expense:'Финансы',finance:'Финансы',race:'Гонка',wages:'Финансы',salary:'Финансы',sponsor:'Спонсор',contract:'Контракт',project:'Разработка',construction:'База',training:'Пилоты'};
 layout('Календарь','Гонки, контракты и разработки живут в одном ритме — по игровым этапам.',
 '<div class="calendar-heading"><div><span class="eyebrow">СЕЗОН '+state.team.season+'</span><h2>'+esc(current.name)+'</h2><p>Завершено '+state.team.round+' из '+current.rounds+' этапов</p></div>'+btn('К ближайшей гонке '+icon('arrow',16),'go:weekend','primary')+'</div><div class="calendar-timeline">'+entries.map((e,i)=>'<article class="calendar-item '+(e.step===(state.clock?.rounds??0)+1?'next':'')+'"><div class="calendar-step"><strong>'+String(e.round??e.step).padStart(2,'0')+'</strong><span>'+(e.season?'Сезон '+e.season:'Этап')+'</span></div><div class="calendar-event"><span class="eyebrow">'+esc(typeNames[e.type]??e.type)+'</span><h3>'+esc(e.title)+'</h3><p>'+esc(e.detail)+'</p></div>'+(e.type==='race'?btn('Подготовка ↗','go:weekend','text'):'')+'</article>').join('')+'</div>');
}


function resultPicker(){
 return state.results.length>1?'<label class="field result-picker">Протокол этапа<select id="result-picker">'+state.results.map((r,i)=>'<option value="'+i+'" '+(i===selectedResult?'selected':'')+'>Сезон '+r.season+' · Этап '+r.round+' · '+esc(r.track)+' · '+(r.standings?.find(p=>p.id==='player')?.time==null?'Сход':'P'+r.place)+'</option>').join('')+'</select></label>':'';
}
function lapReport(result){
 const laps=result.laps??[];if(!laps.length)return '<p class="muted">В архиве этого этапа нет покруговых данных.</p>';
 const best=Math.min(...laps.map(l=>l.time));
 return '<section class="lap-report">'+panelHead('ТЕМП НА ДИСТАНЦИИ','Время по кругам',badge('ЛУЧШИЙ '+time(best)))+lineChart(laps.map(l=>({label:'Круг '+l.lap,value:Number(l.time.toFixed(2))})),{label:'Время круга в секундах'})+'<div class="lap-list">'+laps.map(l=>'<div class="'+(l.time===best?'best-lap':'')+'"><b>'+String(l.lap).padStart(2,'0')+'</b><strong>'+time(l.time)+'</strong><span class="tyre-tag tyre-'+esc(l.tyre??'sport')+'">'+esc(compoundLabel[l.tyre]??l.tyre??'Sport')+'</span><span>'+Math.round(100-l.wear)+'% шин</span><span>'+Math.round(l.fuel)+'% запаса</span></div>').join('')+'</div></section>';
}
function sectorReport(result){
 const own=result.bestSectors??result.telemetry?.bestSectors,leader=result.standings?.[0],other=leader?.bestSectors??leader?.sectors;
 if(!Array.isArray(own)||own.filter(Number.isFinite).length!==3)return '<section class="analysis-empty"><h3>Секторный анализ</h3><p>Для этого архивного этапа секторные данные не записаны. Они появятся после нового заезда.</p></section>';
 return '<section class="sector-report">'+panelHead('ГДЕ МЫ ТЕРЯЕМ И ВЫИГРЫВАЕМ','Лучшие секторы')+'<div class="sector-comparison">'+own.map((t,i)=>'<div><span class="sector-'+i+'-dot">Сектор '+(i+1)+'</span><strong>'+t.toFixed(2)+'<small>с</small></strong>'+(Number.isFinite(other?.[i])?'<small>К лидеру: '+(t-other[i]>=0?'+':'')+(t-other[i]).toFixed(2)+' с</small>':'<small>Личный лучший сектор</small>')+'</div>').join('')+'</div><p class="field-help">Лучшие секторы могут быть показаны на разных кругах.</p></section>';
}
function lossesReport(result){
 const telemetry=result.telemetry??{},losses=result.losses??telemetry.losses;
 const labels={traffic:'Трафик',tyres:'Изношенные шины',errors:'Ошибки пилота',pits:'Пит-стопы',fuel:'Нехватка топлива / энергии'};
 if(!losses||!Object.values(losses).some(n=>Number.isFinite(n)&&n>0))return '';
 const max=Math.max(1,...Object.values(losses).filter(Number.isFinite));
 return '<section class="losses-report">'+panelHead('ОЦЕНКА ПОТЕРЬ ПО ХОДУ ГОНКИ','Что ограничивало темп')+'<div class="loss-bars">'+Object.entries(labels).map(([key,label])=>Number.isFinite(losses[key])&&losses[key]>0?'<div><span>'+label+'</span><div><i style="width:'+Math.min(100,losses[key]/max*100)+'%"></i></div><strong>'+losses[key].toFixed(1)+' с</strong></div>':'').join('')+'</div><p class="field-help">Оценка по ограничениям темпа во время заезда. Для сравнения настроек используйте одинаковую машину, трассу и условия.</p></section>';
}
function results(){
 selectedResult=Math.max(0,Math.min(selectedResult,state.results.length-1));const r=state.results[selectedResult];
 if(!r){layout('Результаты','Каждый финиш — данные для следующего решения.',empty('Первый старт ещё впереди','Проведите уик-энд. Здесь появятся протокол, выплаты и разбор темпа.',btn('Подготовить этап '+icon('arrow',16),'go:weekend','primary')));return;}
 const ours=r.standings.find(p=>p.id==='player')??r.standings.find(p=>p.position===r.place),dnf=ours?.time==null,winner=r.standings.find(p=>p.time!=null);
 const finance=r.finances??{},takeaway=resultTakeaway(r);
 const wages=r.wagesDue??r.wages;const net=r.prize+r.sponsor-wages-(finance.upkeep??r.upkeep??0)-(finance.entryFee??r.entryFee??0)-(finance.sponsorPenalty??r.sponsorPenalty??0)-(finance.advanceRepayment??r.advanceRepayment??0);
 const classification='<section class="classification">'+panelHead('ОФИЦИАЛЬНЫЕ РЕЗУЛЬТАТЫ','Финишный протокол')+'<table class="timing-table finish-order"><thead><tr><th>№</th><th>Пилот / команда</th><th>Лучший круг</th><th>Финиш / отставание</th></tr></thead><tbody>'+r.standings.map(p=>'<tr class="'+(p.id==='player'?'our-row':'')+'"><td>'+String(p.position).padStart(2,'0')+'</td><th scope="row">'+esc(p.name)+(p.id==='player'?'<small>Наша команда</small>':p.driverName?'<small>'+esc(p.driverName)+'</small>':'')+'</th><td>'+time(p.best)+'</td><td>'+(p.time==null?'СХОД':p===winner?time(p.time):'+'+(p.time-winner.time).toFixed(2)+' с')+'</td></tr>').join('')+'</tbody></table></section>';
 layout('Результаты','Сезон '+r.season+' / этап '+r.round+' / '+esc(r.track),
 resultPicker()+'<section class="finish-summary"><div class="finish-place"><span class="eyebrow">'+(dnf?'ГОНКА ЗАВЕРШЕНА':'ФИНИШ / '+esc(r.track))+'</span><h2>'+(dnf?'Сход':'P'+String(r.place).padStart(2,'0'))+'</h2><p>'+esc(r.driverName??ours?.name??'Пилот команды')+'</p></div><div class="finish-metrics">'+metric('Очки','+'+r.points)+metric('Призовые','+'+fmt(r.prize)+'<small>CR</small>')+metric('Пит-стопы',r.pitCount??0)+'</div><div class="finish-next"><p>'+(dnf?'Проанализируйте причину и подготовьте машину к следующей попытке.':r.place===1?'Победа — результат работы всей команды.':r.place<=3?'Подиум. Есть на что опереться перед следующим стартом.':'Разберите темп и найдите преимущество к следующему этапу.')+'</p>'+(selectedResult===0?btn('К следующему этапу '+icon('arrow',16),'next','primary light'):btn('Штаб команды','go:hq','light'))+'</div></section><section class="race-takeaway">'+icon(r.place<=3&&!dnf?'championship':'analytics',32)+'<div><span class="eyebrow">ОДНО РЕШЕНИЕ К СЛЕДУЮЩЕМУ СТАРТУ</span><h2>'+esc(takeaway.title)+'</h2><p>'+esc(takeaway.detail)+' '+esc(takeaway.recommendation)+'</p></div>'+(takeaway.route!=='weekend'?btn(({tuning:'Сравнить сетапы',drivers:'Проверить пилота',garage:'Проверить машину'}[takeaway.route]??'Открыть раздел')+' '+icon('arrow',16),'go:'+takeaway.route):'')+'</section><div class="result-body">'+classification+'<aside class="result-finances">'+panelHead('БЮДЖЕТ ЭТАПА','Финансовый итог')+'<dl>'+[['Призовые',r.prize],['Спонсор',r.sponsor],['Зарплаты, начислено',-wages],['Содержание базы',-(finance.upkeep??r.upkeep??0)],['Участие',-(finance.entryFee??r.entryFee??0)],['Штраф спонсора',-(finance.sponsorPenalty??r.sponsorPenalty??0)],['Возврат аванса',-(finance.advanceRepayment??r.advanceRepayment??0)]].filter(([,v])=>v).map(([n,v])=>'<div><dt>'+n+'</dt><dd>'+signed(v)+' CR</dd></div>').join('')+'<div class="forecast-total"><dt>Чистый поток</dt><dd>'+signed(net)+' CR</dd></div></dl>'+btn('Журнал операций ↗','go:finance','text')+'</aside></div><details class="result-details session-details"><summary>Подробный разбор кругов, секторов и потерь</summary><div class="result-analysis">'+lapReport(r)+sectorReport(r)+'</div>'+lossesReport(r)+'</details>');
}
function analytics(){
 const r=state.results[Math.min(selectedResult,state.results.length-1)];
 const finishes=state.results.filter(r=>r.standings?.some(p=>p.id==='player'&&p.time!=null)),avg=finishes.length?finishes.reduce((n,r)=>n+r.place,0)/finishes.length:0;
 const carGroups=new Map();for(const result of state.results){const id=result.specId??'archive',g=carGroups.get(id)??{races:0,wins:0,prizes:0,points:0};g.races++;g.wins+=Number(result.place===1&&result.points>0);g.prizes+=result.prize;g.points+=result.points;carGroups.set(id,g);}
 layout('Аналитика','Сравнения по сохранённому архиву: до 120 последних гонок.',
 '<div class="analytics-summary">'+metric('Гонок',state.results.length)+metric('Финишей',finishes.length)+metric('Среднее место',avg?avg.toFixed(1):'—')+metric('Побед',state.results.filter(result=>result.place===1&&result.points>0).length)+'</div>'+
 (r?resultPicker()+'<div class="analytics-focus"><div><span class="eyebrow">ВЫБРАННЫЙ ЭТАП</span><h2>'+esc(r.track)+'</h2><p>Сезон '+r.season+' · Этап '+r.round+' · '+esc(r.driverName??'Пилот команды')+'</p></div>'+btn('Открыть протокол ↗','go:results','text')+'</div><details class="result-details session-details"><summary>Подробный разбор кругов, секторов и потерь</summary><div class="result-analysis">'+lapReport(r)+sectorReport(r)+'</div>'+lossesReport(r)+'</details>':empty('Пока нет данных','Результаты, время по кругам и секторные сравнения появятся после первой гонки.',btn('На уик-энд','go:weekend','primary')))+
 (carGroups.size?'<section class="section">'+panelHead('ЭФФЕКТИВНОСТЬ АВТОМОБИЛЕЙ','Вклад в результат')+'<div class="car-performance">'+[...carGroups].map(([id,g])=>'<article>'+(id!=='archive'?'<img src="assets/cars/'+esc(id)+'.webp" alt="">':'')+'<h3>'+esc(u.cars.find(c=>c.id===id)?.name??'Архив без модели')+'</h3><p>'+g.races+' гонок · '+g.wins+' побед · '+g.points+' очков</p><strong>'+fmt(g.prizes)+' CR призовых</strong></article>').join('')+'</div></section>':''));
}
function history(){
 const titles=(state.seasons??[]).filter(s=>s.position===1).length,podiums=state.results.filter(r=>r.place<=3&&r.points>0).length,achievements=state.achievements??[],peak=series.find(s=>s.id===state.team.highestLeague)??currentSeries(state);
 layout('История команды','Результаты, которые остаются с командой.',
 '<section class="team-history-hero"><div class="team-crest">'+esc(initials(state.team.name))+'</div><div><span class="eyebrow">APEX MOTORSPORT / ОСНОВАНА В СЕЗОНЕ 01</span><h2>'+esc(state.team.name)+'</h2><p>'+esc(peak.league??peak.name)+' · репутация '+state.team.reputation+'</p></div><div class="history-titles">'+icon('championship',38)+'<strong>'+titles+'</strong><span>титулов в архиве</span></div></section><div class="history-metrics">'+metric('Победы',state.team.wins)+metric('Подиумы в архиве',podiums)+metric('Завершено сезонов',Math.max(0,state.team.season-1))+metric('Гоночных этапов',state.clock?.rounds??state.results.length)+'</div>'+
 '<section class="section">'+panelHead('ВЕХИ КАРЬЕРЫ','Достижения')+(achievements.length?'<div class="achievement-list">'+achievements.map(a=>'<article>'+icon('championship',23)+'<div><span class="eyebrow">СЕЗОН '+a.season+' / ЭТАП '+a.round+'</span><h3>'+esc(a.title)+'</h3><p>'+esc(a.detail)+'</p></div></article>').join('')+'</div>':empty('Первое достижение впереди','Подиумы, победы, титулы и развитие команды сохраняются здесь.'))+'</section>'+
 ((state.seasons??[]).length?'<section class="section">'+panelHead('АРХИВ ЧЕМПИОНАТОВ','Сезон за сезоном')+'<div class="season-archive">'+state.seasons.map(s=>'<article><strong>'+esc(String(s.number).padStart(2,'0'))+'</strong><div><span class="eyebrow">'+esc(series.find(x=>x.id===s.series)?.name??s.series)+'</span><h3>'+s.position+' место</h3><p>Победитель: '+esc(s.standings?.[0]?.name??'—')+'</p></div><b>'+fmt(s.award)+' CR</b></article>').join('')+'</div></section>':'')+
 '<section class="section">'+panelHead('ХРОНИКА','Решения и события')+((state.history??[]).length?'<div class="history-timeline">'+state.history.map(e=>'<article><span class="history-step">'+esc(String(e.step).padStart(2,'0'))+'</span><div><h3>'+esc(e.title)+'</h3><p>'+esc(e.detail)+'</p></div></article>').join('')+'</div>':'<p class="muted">История началась. Важные события будут записаны по игровым этапам.</p>')+'</section>');
}
function updateEventPreview(){
 const car=u.cars.find(x=>x.id===document.querySelector('#event-car')?.value),track=u.tracks.find(x=>x.id===document.querySelector('#event-track')?.value),preview=document.querySelector('#event-preview');if(!car||!track||!preview)return;
 const facts=circuitFacts(trackModel(track));
 preview.innerHTML='<img src="assets/cars/'+car.id+'.webp" alt="'+esc(car.name)+'"><div><span class="eyebrow">'+esc(car.klass)+'</span><h2>'+esc(car.name)+'</h2><p>'+esc(track.name)+' · '+esc(facts.type)+' · '+(facts.length/1000).toFixed(2)+' км'+'</p></div>';
}
function events(){
 layout('Свободные заезды','Пробуй машины, трассы и стратегии, сохраняя карьеру команды.',
 '<section class="event-config"><div id="event-preview" class="event-preview"></div><div class="event-fields"><div class="form two-fields"><label class="field">Автомобиль<select id="event-car">'+u.cars.map(c=>'<option value="'+c.id+'">'+esc(c.name)+'</option>').join('')+'</select></label><label class="field">Трасса<select id="event-track">'+u.tracks.map(t=>'<option value="'+t.id+'">'+esc(t.name)+'</option>').join('')+'</select></label></div><div class="event-modes">'+[['quick','Быстрая гонка','Один уик-энд: квалификация и гонка.'],['season','Отдельный сезон','Проверь стратегию на серии этапов.'],['test','Свободные тесты','Тренировки и сравнение сетапов.']].map(([id,title,detail])=>'<button data-action="event:'+id+'">'+icon(id==='test'?'development':'weekend',25)+'<strong>'+title+'</strong><span>'+detail+'</span><b>Начать '+icon('arrow',16)+'</b></button>').join('')+'</div></div></section>');
 updateEventPreview();
}
function settings(){
 const backup=backupInfo(),prefs=state.settings??{},difficulty={rookie:'Начинающий',standard:'Стандартный',expert:'Профессиональный'}[state.team.difficulty]??'Стандартный';
 layout('Настройки','Команда, отображение и сохранения.',
 '<div class="settings-layout"><section class="settings-section">'+panelHead('ПРОФИЛЬ','Идентичность команды')+'<div class="identity-preview"><span class="team-crest">'+esc(initials(state.team.name))+'</span><div><strong>'+esc(state.team.name)+'</strong><small>Цвет используется в гонке и на эмблеме</small></div></div><div class="form two-fields"><label class="field">Название<input id="identity-name" maxlength="28" value="'+esc(state.team.name)+'"></label><label class="field">Цвет команды<input id="identity-color" type="color" value="'+esc(state.team.color)+'"></label></div>'+btn('Сохранить профиль','identity','primary')+'<p class="field-help">Сложность карьеры: '+difficulty+'. Стартовые условия выбираются при создании команды.</p></section><section class="settings-section">'+panelHead('КОМФОРТ','Изображение и звук')+'<div class="form"><label class="field">Тема оформления<select id="theme-preference">'+[['system','Как на устройстве'],['light','Светлая'],['dark','Тёмная']].map(([id,label])=>'<option value="'+id+'" '+(getThemePreference()===id?'selected':'')+'>'+label+'</option>').join('')+'</select></label><label class="field">Подсказки<select id="guidance-mode"><option value="guided" '+(prefs.guidance!==false?'selected':'')+'>Показывать следующий шаг</option><option value="free" '+(prefs.guidance===false?'selected':'')+'>Свободное управление</option></select></label><label class="field">Графика<select id="graphics-quality"><option value="auto" '+(prefs.graphics!=='low'?'selected':'')+'>Стандартная · 3D по запросу</option><option value="low" '+(prefs.graphics==='low'?'selected':'')+'>Экономичная · тактическая карта</option></select></label><label class="field">Анимации<select id="reduced-motion"><option value="system" '+(!prefs.reducedMotion?'selected':'')+'>По настройкам устройства</option><option value="reduce" '+(prefs.reducedMotion?'selected':'')+'>Сократить движение</option></select></label><label class="field">Звук двигателя<select id="sound-setting"><option value="off" '+(!state.sound?'selected':'')+'>Выключен</option><option value="on" '+(state.sound?'selected':'')+'>Включён</option></select></label></div><p class="field-help">Экономичный режим ограничивает плотность изображения и частоту отрисовки. Логика гонки и её результат не меняются.</p></section><section class="settings-section">'+panelHead('КАРЬЕРА НА ЭТОМ УСТРОЙСТВЕ','Сохранения',badge('АВТОСОХРАНЕНИЕ','positive'))+'<p>Карьера сохраняется в текущем браузере после действий и во время гонки. Экспортируйте файл для собственной резервной копии.</p><div class="save-backup-info">'+icon('history',20)+'<span>'+(backup.available?'Есть резервная копия'+(backup.teamName?' · '+esc(backup.teamName):'')+(backup.season?' · сезон '+backup.season:''):'Резервная копия появится после следующего сохранения.')+'</span></div>'+actions(btn('Экспортировать карьеру','export-save'),btn('Импортировать файл','import-save'),btn('Восстановить копию','restore-review','',!backup.available))+'<input id="save-file" type="file" accept=".json,application/json" hidden></section><section class="settings-section">'+panelHead('ЯНДЕКС ИГРЫ','Облачная копия')+'<p>Доступна после авторизации в Яндекс Играх. Локальная карьера сохраняется в этом браузере.</p><details class="session-details"><summary>Что входит в облачную копию</summary><p>Деньги, техника, контракты, проекты и текущая гонка сохраняются. Подробный архив старых гонок сокращается для ограничения размера копии.</p></details>'+actions(btn('Сохранить в облако','cloud-save'),btn('Загрузить из облака','cloud-load'))+'</section><section class="settings-section new-career-section">'+panelHead('НОВЫЙ ВЫЗОВ','Начать другую карьеру')+'<p>Можно создать новую команду. Сначала экспортируйте текущую карьеру, чтобы вернуться к ней позже.</p>'+btn('Создать новую команду','new-career','text negative')+'</section></div>');
}


function raceRows(race){
 const list=raceClassification(race);
 return '<table class="live-timing"><thead><tr><th>Поз.</th><th>Команда / пилот</th><th>Интервал</th><th>Шины</th></tr></thead><tbody>'+list.map(p=>'<tr class="'+(p.id==='player'?'our-row':'')+'"><td><span class="position-chip" style="--entrant-color:'+esc(p.color??'#708477')+'">'+String(p.position).padStart(2,'0')+'</span></td><th scope="row"><strong>'+esc(p.id==='player'?state.team.name:p.name)+'</strong><small>'+esc(p.driverName??'')+'</small><span class="entrant-status">'+esc(({running:'На трассе',pit:'Пит-стоп',finished:'Финиш',retired:'Сход'}[p.status])??p.status??'')+'</span></th><td>'+(p.status==='retired'||p.status==='DNF'||p.status==='Сход'?'СХОД':p.lapDeficit>0?'+'+p.lapDeficit+' кр.':p.position===1?'ЛИДЕР':Number.isFinite(p.gap)?(p.estimated?'~':'')+'+'+Math.max(0,p.gap).toFixed(1):'—')+'<small>'+(Number.isFinite(p.lastLap)&&p.lastLap>0?time(p.lastLap):'—')+'</small></td><td><span class="tyre-tag tyre-'+esc(p.tyre)+'">'+esc(compoundLabel[p.tyre]??p.tyre)+'</span><small>'+Math.round(100-p.wear)+'%</small></td></tr>').join('')+'</tbody></table>';
}
function raceMetrics(race,p){
 const lap=Math.min(race.laps,Math.floor(Math.max(0,p.distance)/race.track.length)+1),electric=hardware(p.spec).electric;
 return metric('Позиция','P'+String(p.position).padStart(2,'0'),'/ '+race.participants.length)+metric('Круг',String(lap).padStart(2,'0'),'/ '+race.laps)+metric('Последний круг',(p.lastLap>0?time(p.lastLap):'—'))+metric(electric?'Энергия':'Топливо',Math.round(p.fuel)+'<small>%</small>')+metric('Шины',Math.round(100-p.wear)+'<small>%</small>')+metric('Влажность',Math.round((race.wetness??0)*100)+'<small>%</small>');
}
function raceEvents(race){
 return race.log.slice(0,6).map((text,i)=>'<div class="race-event '+(i===0?'latest':'')+'"><span>'+String(i+1).padStart(2,'0')+'</span><p>'+esc(text)+'</p></div>').join('')||'<p class="muted">Старт гонки. События появятся по ходу дистанции.</p>';
}
function raceCommands(race,p){
 const pending=p.pit||p.pitRequested||p.plannedPitLap!=null,chosen=pending?p.targetTyre:pitCompound;
 const pitHelp=p.pit?({entry:'Пилот следует по пит-лейну. Механики готовы к обслуживанию.',service:'Механики меняют шины и пополняют запас. Отсчёт показывает оставшееся время работы.',exit:'Обслуживание завершено. Пилот возвращается на гоночную трассу.'}[p.pit.phase]??'Идёт обслуживание автомобиля.'):pending?'Остановка подтверждена. Состав шин можно изменить до въезда в боксы.':'Пилот заедет после завершения круга. Замена шин и пополнение запаса займут время.';
 const pitLabel=p.pit?({entry:'Въезд в боксы',service:'Работа механиков',exit:'Выезд из боксов'}[p.pit.phase]??'Пит-стоп'):p.pitRequested?'Вызов принят':p.plannedPitLap?'Остановка по плану':'Пит-стоп';
 return '<div id="race-commands" class="race-command-layout"><section class="race-command-panel">'+panelHead('КОМАНДА ПИЛОТУ','Темп на этом отрезке')+'<div class="mode-options">'+[['save','Беречь','Ниже темп, меньше расход и износ'],['normal','Баланс','Устойчивый темп на дистанции'],['push','Атаковать','Быстрее, выше износ и риск']].map(([mode,title,sub])=>'<button data-action="mode:'+mode+'" class="'+(p.mode===mode?'selected':'')+'" aria-pressed="'+(p.mode===mode)+'" '+(p.finish!==null||p.retired?'disabled':'')+'><strong>'+title+'</strong><small>'+sub+'</small></button>').join('')+'</div><div class="power-command"><span>'+esc(hardware(p.spec).electric?'Электропривод':'Силовая установка')+'</span><div class="segmented">'+[['save','Экономия'],['normal','Норма'],['push','Отдача']].map(([mode,label])=>btn(label,'power:'+mode,p.powerMode===mode||(!p.powerMode&&mode==='normal')?'active':'',p.finish!==null||p.retired)).join('')+'</div></div></section><section class="pit-command-panel">'+panelHead('БОКСЫ КОМАНДЫ',pitLabel,p.pit?badge(Math.ceil(p.pit.remaining)+' С'):p.pitRequested?badge('ПОДТВЕРЖДЕНО','positive'):'')+'<div class="pit-controls"><label class="field">Следующий состав<select id="pit-compound" '+(p.pit?'disabled':'')+'>'+compoundChoices(chosen,race.softAllowed)+'</select></label>'+btn(p.pit?'Пит-стоп выполняется':(p.pitRequested||p.plannedPitLap!=null)?'Отменить вызов':'В боксы · '+compoundLabel[chosen],(p.pitRequested||p.plannedPitLap!=null)?'cancel-pit':'pit:'+chosen,'primary',!!p.pit||p.finish!==null||p.retired||p.distance>=(race.laps-1)*race.track.length)+'</div><p class="field-help">'+esc(pitHelp)+'</p>'+(p.plannedPitLap?'<small>Плановая остановка после круга '+p.plannedPitLap+'</small>':'')+'</section></div>';
}
function raceScreen(){
 const race=state.race,p=race.participants.find(p=>p.player),previous=document.querySelector('#race-map'),focused=document.activeElement?.closest?.('[data-action]')?.dataset.action;
 const advice=(race.strategistSkill??0)>=70?strategyAdvice(race,p):'Следите за ресурсом шин, погодой и запасом '+(hardware(p.spec).electric?'энергии.':'топлива.');

 layout('Гоночный центр',esc(race.track.name)+' / '+esc(currentSeries(state).name),
 '<div class="broadcast-toolbar"><div id="race-live-status" class="live-status"><span class="'+(paused?'paused':'live-dot')+'"></span><strong>'+(paused?'ПАУЗА':'В ЭФИРЕ')+'</strong><span id="race-clock">'+time(race.clock)+'</span>'+(race.yellow?.until>race.clock?badge('ЖЁЛТЫЙ ФЛАГ','warning'):'')+'</div><div class="broadcast-speed">'+btn(paused?icon('arrow',16)+' Продолжить':'Ⅱ Пауза','pause')+'<div class="speed-options" aria-label="Скорость симуляции">'+[1,2,4,8].map(n=>btn('×'+n,'speed:'+n,n===speed?'active':'')).join('')+'</div>'+btn('До финиша','fast','text')+'</div></div><div id="race-metrics" class="race-metrics">'+raceMetrics(race,p)+'</div>'+
 '<div class="race-control-layout"><section class="race-viewer"><div class="viewer-heading"><span class="eyebrow">'+(view==='3d'?'ТРАНСЛЯЦИЯ':'ТАКТИЧЕСКАЯ КАРТА')+'</span><div>'+btn(view==='map'?'3D обзор':'Карта','view','text',state.settings?.graphics==='low')+(view==='3d'?btn('Камера · '+({follow:'Команда',leader:'Лидер',overhead:'Сверху'}[raceCamera]),'camera','text'):'')+btn(state.sound?'Звук вкл.':'Звук выкл.','sound','text')+'</div></div><div class="race-canvas-wrap">'+(diagnostics?'<output id="viewer-diagnostics" class="viewer-diagnostics" aria-label="Производительность просмотра"></output>':'')+'<canvas id="race-map" class="race-canvas" aria-label="Положения машин на трассе '+esc(race.track.name)+'"></canvas><div class="map-caption"><span>СТАРТ / ФИНИШ</span><span class="map-scale">S1 · S2 · S3</span></div></div><div class="race-advice">'+icon('staff',18)+'<p id="race-advice">'+esc(advice)+'</p></div></section><aside class="race-timing-board"><div class="timing-board-heading"><span class="eyebrow">LIVE TIMING</span><h2>На трассе</h2></div><div id="race-timing">'+raceRows(race)+'</div><p class="timing-footnote">Интервал к лидеру · ~ приблизительный до контрольной отметки</p></aside></div>'+
 raceCommands(race,p)+'<section class="race-events-panel">'+panelHead('ГОНКА В ДЕТАЛЯХ','Лента событий')+'<div id="race-events">'+raceEvents(race)+'</div></section>',
 btn('Завершить участие','retire-review','text'));
 const desired=view==='3d'?'3d':'map';
 if(previous?.dataset?.viewerContext===desired&&(desired==='map'||graphics?.ownsCanvas(previous)))document.querySelector('#race-map')?.replaceWith(previous);
 lastCommandKey=commandKey(race,p);lastEvents=raceEvents(race);
 if(focused)app.querySelector?.('[data-action="'+CSS.escape(focused)+'"]:not(:disabled)')?.focus({preventScroll:true});
 renderRaceView(race,1);
}
function commandKey(race,p){return [p.pit?.phase,Math.ceil(p.pit?.remaining??0),p.pitRequested,p.plannedPitLap,p.finish,p.retired,p.distance>=(race.laps-1)*race.track.length,p.mode,p.powerMode,p.targetTyre].join('|');}
function liveStatus(race){return '<span class="'+(paused?'paused':'live-dot')+'"></span><strong>'+(paused?'ПАУЗА':'В ЭФИРЕ')+'</strong><span id="race-clock">'+time(race.clock)+'</span>'+(race.yellow?.until>race.clock?badge('ЖЁЛТЫЙ ФЛАГ','warning'):'');}
function refreshRaceHUD(){
 const race=state.race;if(!race)return;const p=race.participants.find(p=>p.player);
 for(const [selector,html] of [['#race-metrics',raceMetrics(race,p)],['#race-timing',raceRows(race)]]){
  const el=document.querySelector(selector);if(el)el.innerHTML=html;
 }
 const events=raceEvents(race);if(events!==lastEvents){const el=document.querySelector('#race-events');if(el)el.innerHTML=events;lastEvents=events;}
 const advice=document.querySelector('#race-advice');if(advice&&(race.strategistSkill??0)>=70)advice.textContent=strategyAdvice(race,p);
 const status=document.querySelector('#race-live-status');if(status)status.innerHTML=liveStatus(race);
 const nextKey=commandKey(race,p);if(nextKey!==lastCommandKey){
  const commands=document.querySelector('#race-commands'),focus=document.activeElement;
  const action=focus?.dataset?.action,id=focus?.id;
  if(commands)commands.outerHTML=raceCommands(race,p);lastCommandKey=nextKey;
  if(action)document.querySelector('[data-action="'+CSS.escape(action)+'"]:not(:disabled)')?.focus({preventScroll:true});
  else if(id==='pit-compound')document.querySelector('#pit-compound:not(:disabled)')?.focus({preventScroll:true});
 }
}
function renderRaceView(race,alpha=1){
 if(view==='3d'){
  try{const canvas=document.querySelector('#race-map');canvas.dataset.viewerContext='3d';graphics.draw3d(canvas,race,raceCamera,{alpha,previous:visualPrevious});updateDiagnostics();return;}catch{dispose3d();view='map';toast('3D недоступно. Открыта тактическая карта.',true);raceScreen();return;}
 }
 drawMap(race,alpha);updateDiagnostics();
}
function updateDiagnostics(){
 if(!diagnostics)return;const now=performance.now();diagnosticFrames++;if(!diagnosticStart)diagnosticStart=now;
 if(now-diagnosticStart>=1000){diagnosticRate=Math.round(diagnosticFrames*1000/(now-diagnosticStart));diagnosticFrames=0;diagnosticStart=now;}
 const output=document.querySelector('#viewer-diagnostics'),stats=view==='3d'?graphics?.get3dStats():null;
 if(output)output.textContent=(view==='3d'?'3D':'Карта')+' · '+(paused?'пауза':diagnosticRate+' кадров/с')+(stats?' · '+stats.drawCalls+' вызовов · '+fmt(stats.triangles)+' треугольников':'');
}

function drawMap(race,alpha=1){
 const canvas=document.querySelector('#race-map');if(!canvas)return;
 const w=canvas.clientWidth,h=canvas.clientHeight;if(!w||!h)return;
 const low=state.settings?.graphics==='low',dpr=Math.min(globalThis.devicePixelRatio??1,low?1:1.65),dw=Math.round(w*dpr),dh=Math.round(h*dpr);
 if(canvas.width!==dw||canvas.height!==dh){canvas.width=dw;canvas.height=dh;}
 const ctx=canvas.getContext('2d');if(!ctx)return;canvas.dataset.viewerContext='map';ctx.setTransform(dpr,0,0,dpr,0,0);ctx.clearRect(0,0,w,h);
 const pts=race.track.coords,xs=pts.map(p=>p[0]),ys=pts.map(p=>p[1]),minX=Math.min(...xs),minY=Math.min(...ys),maxX=Math.max(...xs),maxY=Math.max(...ys),scale=Math.min((w-110)/(maxX-minX),(h-100)/(maxY-minY));
 const ox=(w-(maxX-minX)*scale)/2,oy=(h-(maxY-minY)*scale)/2,point=p=>[ox+(p[0]-minX)*scale,oy+(p[1]-minY)*scale];
 const coastal=race.track.id==='port-aurora',alpine=race.track.id==='sierra-alta',dark=document.documentElement?.dataset?.theme==='dark';
 ctx.fillStyle=dark?'#252e29':coastal?'#dce5e3':alpine?'#e4e5dd':'#e0e6dc';ctx.fillRect(0,0,w,h);
 if(coastal){ctx.fillStyle=dark?'#293a3c':'#c5d8dc';ctx.fillRect(w*.6,0,w*.4,h);ctx.strokeStyle=dark?'#35494b':'#b3cbd1';ctx.lineWidth=1;for(let x=w*.64;x<w;x+=35){ctx.beginPath();ctx.moveTo(x,0);ctx.lineTo(x,h);ctx.stroke();}}
 if(alpine){ctx.strokeStyle=dark?'#354136':'#d3d5c8';ctx.lineWidth=1;for(let i=0;i<7;i++){ctx.beginPath();ctx.ellipse(w*.4,h*.52,w*(.22+i*.055),h*(.17+i*.055),-.3,0,Math.PI*2);ctx.stroke();}}
 const path=()=>{ctx.beginPath();pts.forEach((p,i)=>{const [x,y]=point(p);i?ctx.lineTo(x,y):ctx.moveTo(x,y);});ctx.closePath();};
 ctx.lineJoin='round';ctx.lineCap='round';path();ctx.strokeStyle=dark?'#4d5d50':'#b5c1ae';ctx.lineWidth=29;ctx.stroke();path();ctx.fillStyle=dark?'#2b382e':coastal?'#d7dfd9':alpine?'#dbdfd0':'#d3dfcc';ctx.fill();
 if(!low){for(let i=0;i<35;i++){const x=24+(i*137)%(Math.max(1,w-48)),y=20+(i*79)%(Math.max(1,h-40));ctx.fillStyle=dark?'#3a493c':alpine?'#c3ccba':'#c8d5c1';ctx.beginPath();ctx.arc(x,y,3+(i%3)*1.8,0,Math.PI*2);ctx.fill();}}
 path();ctx.strokeStyle='#73806f';ctx.lineWidth=21;ctx.stroke();path();ctx.strokeStyle='#f3f2e9';ctx.lineWidth=18;ctx.stroke();path();ctx.strokeStyle='#505957';ctx.lineWidth=13;ctx.stroke();
 const sectorColors=['#bd9683','#86a493','#8b9faf'];
 for(const segment of circuitSectors(race.track)){const a=point(segment.a),b=point(segment.b);ctx.strokeStyle=sectorColors[segment.sector];ctx.lineWidth=2.3;ctx.beginPath();ctx.moveTo(...a);ctx.lineTo(...b);ctx.stroke();}
 const [sx,sy]=point(pts[0]),[nx,ny]=point(pts[1]),dx=nx-sx,dy=ny-sy,len=Math.hypot(dx,dy)||1;
 ctx.save();ctx.translate(sx,sy);ctx.rotate(Math.atan2(dy,dx));for(let a=0;a<2;a++)for(let b=0;b<5;b++){ctx.fillStyle=(a+b)%2?'#fff':'#282f2b';ctx.fillRect(a*3-3,b*3-7.5,3,3);}ctx.restore();
 ctx.fillStyle=dark?'#b0bcae':'#69766c';ctx.font='600 10px "Segoe UI",Arial';ctx.textAlign='center';ctx.fillText('S / F',sx,sy+30);
 const carPoint=car=>{
  const distance=state.settings?.reducedMotion?car.distance:visualPrevious.has(car.id)?visualPrevious.get(car.id)+(car.distance-visualPrevious.get(car.id))*alpha:car.distance;
  const d=((distance%race.track.length)+race.track.length)%race.track.length,si=Math.max(0,race.track.segments.findLastIndex(s=>s.start<=d)),seg=race.track.segments[si],a=pts[si],b=pts[(si+1)%pts.length],t=Math.max(0,Math.min(1,(d-seg.start)/seg.length));
  const [x,y]=point([a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t]);return [x,y];
 };
 const colors=['#65776a','#6589a2','#b7836e','#a49a64','#9a7f9e','#608c88'];
 for(const car of [...race.participants].sort((a,b)=>Number(a.player)-Number(b.player))){
  let [x,y]=carPoint(car);if(car.pit)y+=16;if(car.retired){ctx.globalAlpha=.4;}
  const color=car.player?state.team.color:car.color??colors[(car.position-1)%colors.length],r=car.player?11:9;
  if(car.player){ctx.beginPath();ctx.arc(x,y,r+4,0,Math.PI*2);ctx.fillStyle='#ffffffba';ctx.fill();}
  ctx.beginPath();ctx.arc(x,y,r,0,Math.PI*2);ctx.fillStyle=color;ctx.fill();ctx.strokeStyle='#ffffff';ctx.lineWidth=2;ctx.stroke();const colourNumber=parseInt(color.replace('#','').replace(/^(.)(.)(.)$/,'$1$1$2$2$3$3'),16),luma=((colourNumber>>16)*.2126+((colourNumber>>8)&255)*.7152+(colourNumber&255)*.0722);ctx.fillStyle=luma>160?'#202522':'#fff';ctx.font='700 10px "Segoe UI",Arial';ctx.textAlign='center';ctx.fillText(String(car.position),x,y+3.5);ctx.globalAlpha=1;
 }
}


function render(){
 if(!state){startScreen();return;}
 if(state.race){raceScreen();return;}
 const screens={hq:dashboard,garage,drivers,staff:team,tuning,weekend,development,facilities,finance,sponsors:sponsorsScreen,championship,calendar,results,analytics,history,events,settings};(Object.hasOwn(screens,state.screen)?screens[state.screen]:dashboard)();
}
function invalidate(){state.grid=null;state.practice=null;state.gridFingerprint=null;}
function settleFinished(){
 if(!state.race?.finished)return false;
 dispose3d();muteEngine();gameplay(false);
 if(!finish(state)){paused=true;toast('Результат не начислен: проверьте сохранение в настройках.',true);render();return false;}
 selectedResult=0;paused=false;save(state);render();globalThis.scrollTo?.(0,0);document.querySelector('.screen-title h1')?.focus({preventScroll:true});return true;
}
function downloadCareer(){
 const blob=new Blob([JSON.stringify(state,null,2)],{type:'application/json'}),url=URL.createObjectURL(blob),link=document.createElement('a');
 link.href=url;link.download='apex-career-season-'+state.team.season+'.json';link.click();setTimeout(()=>URL.revokeObjectURL(url),1000);
}
async function act(action){
 const [kind,...parts]=action.split(':'),arg=parts.join(':');
 if(kind==='create'){
  state=initial(u,document.querySelector('#team-name').value,document.querySelector('#team-color').value,document.querySelector('#difficulty')?.value);careerSnapshot=null;save(state);render();return;
 }
 if(kind==='theme-cycle'){const choices=['system','light','dark'];setThemePreference(choices[(choices.indexOf(getThemePreference())+1)%3]);const control=document.querySelector('.theme-toggle');if(control)control.outerHTML=themeControl();const select=document.querySelector('#theme-preference');if(select)select.value=getThemePreference();return;}
 if(kind==='resume'){render();return;}
 if(!state)return;
 if(kind==='modal'){
  const decision=modal;modal=null;
  if(arg==='cancel'){render();if(decision?.returnFocus)document.querySelector('[data-action="'+CSS.escape(decision.returnFocus)+'"]')?.focus({preventScroll:true});return;}
  if(decision?.data){state=decision.data;paused=!!state.race;view='map';save(state);render();toast('Карьера загружена');return;}
  if(decision?.action){await act(decision.action);return;}render();return;
 }
 if(kind==='session'){if(['practice','qualifying','strategy'].includes(arg)){sessionStage=arg;render();document.querySelector('h1')?.focus({preventScroll:true});globalThis.scrollTo?.(0,0);}return;}
 if(kind==='help'){const c=context(state,u),step=nextStep(state,c);confirmAction('Что делать дальше',routeTips(state.race?'race':state.screen)+' '+step.detail,'go:'+step.route,'К следующему шагу');modal.cancelLabel='Закрыть';modal.eyebrow='ПОДСКАЗКА';render();document.querySelector('[data-action="modal:cancel"]')?.focus();return;}
 if(kind==='plan-default'){const plan=recommendedStrategy(context(state,u));for(const key of ['mode','powerMode','compound','fuel','pitLap','pitCompound'])state.strategy[key]=plan[key];save(state);render();toast('Базовый план применён');return;}
 if(kind==='menu'){navOpen=!navOpen;render();document.querySelector(navOpen?'.side .mobile-close':'.mobile-menu')?.focus();return;}
 if(kind==='go'){go(arg);return;}
 if(kind==='next'){
  if(careerSnapshot&&(state.exhibition?.kind==='quick'||state.team.season>1)){state=careerSnapshot;careerSnapshot=null;go('hq');return;}
  const step=state.clock.rounds;
  if(!careerSnapshot&&step>0&&step%3===0&&state.lastAdStep!==step){state.lastAdStep=step;save(state);showIntermission();}
  go('hq');return;
 }
 if(kind==='career'&&careerSnapshot){dispose3d();state=careerSnapshot;careerSnapshot=null;paused=!!state.race;go('hq');return;}
 if(kind==='champ-tab'){championshipTab=arg;render();return;}
 if(kind==='garage-tab'){garageTab=arg;dispose3d();garageView=false;render();return;}
 if(kind==='compare'){compareCar=arg;garageTab='compare';render();return;}
 if(kind==='staff-tab'){staffTab=arg;render();return;}
 if(kind==='candidate'){staffTab=arg;go('staff');return;}
 if(kind==='training-select'){trainingDriver=arg;go('drivers');return;}
 if(kind==='tune-mode'){tuneMode=arg;render();return;}
 if(kind==='tune-section'){tuneSection=arg;render();return;}
 if(kind==='development-tab'){developmentTab=arg;projectSelection='';render();return;}
 if(kind==='project-select'){projectSelection=arg;render();const brief=document.querySelector('.project-brief');if(brief&&brief.getBoundingClientRect().top>globalThis.innerHeight*.85){brief.scrollIntoView({behavior:state.settings?.reducedMotion||globalThis.matchMedia?.('(prefers-reduced-motion: reduce)')?.matches?'instant':'smooth',block:'start'});brief.querySelector('h2')?.focus({preventScroll:true});}return;}
 if(kind==='ledger'){ledgerFilter=arg;render();return;}
 if(kind==='garage-view'||kind==='view'){
  const enabled=kind==='garage-view'?!garageView:view==='map';
  if(enabled){if(state.settings?.graphics==='low'){toast('3D отключено в экономичном режиме. Изменить можно в настройках.');return;}try{await loadGraphics();}catch{toast('3D не удалось загрузить. Доступна тактическая карта.',true);return;}}
  if(kind==='garage-view')garageView=enabled;else view=enabled?'3d':'map';
  if(!enabled)dispose3d();render();return;
 }
 if(kind==='rotate'){garageAngle+=arg==='left'?-.4:.4;render();return;}
 if(kind==='zoom'){garageZoom=Math.max(3.8,Math.min(10,garageZoom+(arg==='in'?-1:1)));render();return;}
 if(kind==='camera'){raceCamera={follow:'leader',leader:'overhead',overhead:'follow'}[raceCamera];render();return;}
 if(kind==='sound'){state.sound=!state.sound;if(state.sound&&state.race&&!paused)updateEngine(state.race,true);else muteEngine();save(state);render();return;}
 if(kind==='race-settings'){confirmAction('Параметры трансляции','Экономичный режим использует тактическую карту и снижает нагрузку на устройство. Результаты гонки не меняются.','quality-toggle',state.settings?.graphics==='low'?'Стандартная графика':'Включить экономичный режим');return;}
 if(kind==='quality-toggle'){state.settings??={};state.settings.graphics=state.settings.graphics==='low'?'auto':'low';view='map';dispose3d();save(state);render();return;}
 if(kind==='retire-review'){confirmAction('Завершить участие в гонке?','Пилот сойдёт с дистанции. При добровольном сходе призовые и выплата спонсора не начисляются. Расходы этапа сохраняются.','retire-confirm','Сойти с дистанции',true);return;}
 if(kind==='retire-confirm'){
  if(!setCommand(state.race,'player','retire')){toast('Завершить участие сейчас не удалось.',true);render();return;}
  runRace(state.race,24000);settleFinished();return;
 }
 if(kind==='event'&&!careerSnapshot){
  const model=u.cars.find(c=>c.id===document.querySelector('#event-car')?.value),track=u.tracks.find(t=>t.id===document.querySelector('#event-track')?.value);if(!model||!track)return;
  careerSnapshot=state;state=initial(u,'APEX Test Team',careerSnapshot.team.color);state.team.series=series.find(s=>s.cars.includes(model.id)).id;state.team.credits=100000;
  state.garage[0]={id:'car1',specId:model.id,condition:100,setup:factorySetup(model),saved:[],engine:0};state.activeCar='car1';state.exhibition={kind:arg,track:track.id};
  if(arg==='test')practice(state,u);go('weekend');return;
 }
 if(kind==='export-save'){downloadCareer();toast('Файл карьеры подготовлен');return;}
 if(kind==='import-save'){document.querySelector('#save-file')?.click();return;}
 if(kind==='restore-review'){
  const data=restoreBackup(u);if(!data){toast('Совместимая резервная копия не найдена.',true);return;}
  confirmAction('Восстановить резервную копию?',data.team.name+' · сезон '+data.team.season+' · этап '+(data.team.round+1)+'. Текущая карьера будет сохранена как предыдущая копия.','restore-backup','Восстановить');modal.data=data;return;
 }
 if(kind==='cloud-save'){try{await connectCloud(state);toast('Карьера сохранена в облаке');}catch(error){toast(error.message,true);}return;}
 if(kind==='cloud-load'){
  try{const data=migrateSave(await loadCloud(),u);if(!data)throw Error('Совместимое сохранение в облаке не найдено.');confirmAction('Загрузить облачную карьеру?',data.team.name+' · сезон '+data.team.season+'. Локальная карьера будет заменена с сохранением предыдущей копии.','apply-cloud','Загрузить');modal.data=data;}catch(error){toast(error.message,true);}return;
 }
 if(kind==='identity'){
  const name=document.querySelector('#identity-name')?.value.trim().slice(0,28),color=document.querySelector('#identity-color')?.value;
  if(!name||!/^#[0-9a-f]{6}$/i.test(color??'')){toast('Введите название команды и выберите цвет.',true);return;}
  state.team.name=name;state.team.color=color;save(state);render();toast('Профиль команды сохранён');return;
 }
 if(kind==='new-career'){confirmAction('Создать новую команду?','Текущая карьера останется в браузере до создания новой команды. Экспортируйте файл, чтобы сохранить отдельную копию.','new-career-confirm','К созданию команды');return;}
 if(kind==='new-career-confirm'){startScreen(true);return;}
 const c=context(state,u);
 if(kind==='series'){toast(enterSeries(state,arg,u.cars)?'Заявка на сезон принята':'Проверьте условия допуска и стадию сезона.');}
 if(kind==='hire'){
  const wage=Number(document.querySelector('#wage-'+arg)?.value),rounds=Number(document.querySelector('#term-'+arg)?.value);
  if(!hire(state,arg,{wage,rounds})){toast('Предложение отклонено: проверьте зарплату, срок, бюджет и лимит состава.',true);return;}toast('Контракт подписан');
 }
 if(kind==='renew')toast(renew(state,arg)?'Контракт продлён на 6 этапов':'Продление сейчас недоступно.');
 if(kind==='driver'){
  if(arg===state.driver)return;if(!state.personnel.some(p=>p.id===arg&&p.role==='Пилот'))return;state.driver=arg;invalidate();toast('Пилот назначен на следующий этап');
 }
 if(kind==='car'){
  if(arg===state.activeCar)return;if(!state.garage.some(g=>g.id===arg))return;state.activeCar=arg;invalidate();toast('Автомобиль выбран');
 }
 if(kind==='fire'){
  const person=state.personnel.find(p=>p.id===arg);if(!person)return;
  confirmAction('Завершить контракт?',person.name+'. Компенсация '+fmt(person.remaining!=null?person.wage:0)+' CR. Неоплаченная сумма останется обязательством команды.','fire-confirm:'+arg,'Завершить контракт',true);return;
 }
 if(kind==='fire-confirm')toast(releaseEmployee(state,arg)?'Контракт завершён':'Сотрудник занят в действующем проекте.');
 if(kind==='sell'){
  const car=state.garage.find(g=>g.id===arg),spec=u.cars.find(s=>s.id===car?.specId);if(!car||!spec)return;
  const quote=carSaleQuote(state,u,arg);if(!quote.available){toast(quote.reason,true);return;}const value=quote.value;
  confirmAction('Продать '+spec.name+'?', 'Выручка '+fmt(value)+' CR. Сетапы и собственные детали этой машины будут переданы вместе с ней.','sell-confirm:'+arg,'Продать за '+fmt(value)+' CR');return;
 }
 if(kind==='sell-confirm')toast(sellCar(state,u,arg)?'Автомобиль продан':'Продажа недоступна: проверьте активную машину и проекты.');
 if(kind==='buy')toast(buy(state,u.cars.find(s=>s.id===arg))?'Автомобиль добавлен в гараж':'Не хватает средств или мест в гараже.');
 if(kind==='service'){const quote=serviceQuote(state);toast(serviceCar(state)?(quote.credit?'Автомобиль обслужен. Расход записан в задолженность команды.':'Автомобиль обслужен'):quote.reason??'Обслуживание сейчас недоступно.');}
 if(kind==='engineer'){
  const skill=state.personnel.filter(p=>p.role==='Инженер').reduce((best,p)=>Math.max(best,p.skill),0);
  c.car.setup=preset(c.spec,c.setup,skill>=65?'track':'stable',c.track.id);invalidate();toast('Инженер подготовил сетап под трассу');
 }
 if(kind==='preset'){c.car.setup=preset(c.spec,c.setup,arg,c.track.id);invalidate();toast('Сетап применён');}
 if(kind==='save-setup'){
  const name=document.querySelector('#setup-name')?.value.trim().slice(0,40)||c.track.name;
  c.car.saved=[{name,track:c.track.name,trackId:c.track.id,setup:structuredClone(c.setup)},...(c.car.saved??[]).filter(s=>s.name!==name)].slice(0,12);toast('Сетап сохранён');
 }
 if(kind==='load-setup'){
  const entry=c.car.saved?.[Number(document.querySelector('#saved-setup')?.value??0)];if(entry){c.car.setup=structuredClone(entry.setup??entry);invalidate();toast('Сетап применён');}
 }
 if(kind==='apply-practice'){toast(applyPracticeRecommendation(state,u)?'Рекомендованный сетап применён. Проведите новую тренировку для сравнения.':'Рекомендация устарела — повторите тренировку.');}
 if(kind==='practice'){sessionStage='practice';if(!practice(state,u))toast('Сначала устраните замечания подготовки.',true);}
 if(kind==='qualify'){sessionStage='qualifying';if(!qualify(state,u))toast('Квалификация сейчас недоступна.',true);}
 if(kind==='plan-mode'){state.strategy??={};state.strategy.mode=arg;}
 if(kind==='start'){
  if(startRace(state,u)){state.screen='race';paused=false;acc=0;renderedTick=-1;visualPrevious.clear();view='map';gameplay(true);if(state.sound)updateEngine(state.race,true);}else toast('Проверьте допуск и проведите квалификацию после изменения машины.',true);
 }
 if(kind==='facility')toast(startConstruction(state,arg)?'Строительство началось':'Проверьте бюджет, требования и текущее строительство.');
 if(kind==='develop')toast(beginDevelopment(state,u,arg,{approach:projectApproach,staffId:projectStaff||state.personnel.find(p=>p.role==='Инженер')?.id})?'Заявка принята':'Проверьте условия проекта и бюджет.');
 if(kind==='train')toast(trainDriver(state,arg,trainingFocus)?'Подготовка пилота началась':'Проверьте условия тренировки и бюджет.');
 if(kind==='sponsor-review'){
  const s=sponsors.find(s=>s.id===arg);if(!s)return;
  confirmAction('Договор с '+s.name,fmt(s.pay)+' CR за этап, бонус '+fmt(s.bonus)+' CR за топ-'+s.goal+', срок '+s.length+' '+roundWord(s.length)+'. Штраф за невыполнение: '+fmt(s.penalty??0)+' CR за этап. При добровольном сходе нет базовой выплаты.','sponsor:'+arg,'Подписать договор');return;
 }
 if(kind==='sponsor')toast(signSponsor(state,arg)?'Спонсорский контракт подписан':'Предложение недоступно.');
 if(kind==='advance')toast(requestAdvance(state)?'Получен аванс 1 800 CR. Возврат: 3 × 650 CR.':'Аванс доступен при остатке менее 1 000 CR, без действующего аванса и один раз за сезон.');
 if(kind==='repay-debt')toast(repayExpenseDebt(state)?'Задолженность по расходам погашена в пределах доступных средств.':'Нет доступной суммы для погашения.');
 if(kind==='decision')toast(resolveDecision(state,parts[0],parts[1])?'Решение принято':'Решение сейчас недоступно.');
 if(kind==='mode'&&!setCommand(state.race,'player','mode',arg))toast('Команда сейчас недоступна.');
 if(kind==='power'&&!setCommand(state.race,'player','power',arg))toast('Режим сейчас недоступен.');
 if(kind==='pit'&&!setCommand(state.race,'player','pit',arg))toast('Пит-стоп сейчас недоступен.');
 if(kind==='cancel-pit')setCommand(state.race,'player','cancel-pit');
 if(kind==='pause'){paused=!paused;diagnosticFrames=0;diagnosticStart=0;gameplay(!paused);if(paused)muteEngine();else if(state.sound)updateEngine(state.race,true);}
 if(kind==='speed'){if([1,2,4,8].includes(Number(arg)))speed=Number(arg);}
 if(kind==='fast')runRace(state.race,24000);
 if(state.race?.finished){settleFinished();return;}
 save(state);render();
}
app.addEventListener('submit',event=>{if(event.target.id==='team-form'){event.preventDefault();act('create').catch(error=>toast(error.message,true));}});
app.addEventListener('click',event=>{
 const button=event.target.closest('[data-action]');if(!button||button.disabled)return;
 if(button.dataset.action==='create')event.preventDefault?.();
 act(button.dataset.action).catch(error=>{toast('Действие не выполнено: '+error.message,true);});
});
function updateTuningInput(target,normalize=false){
 if(!state||!target.dataset?.tune||target.value==='')return;
 const c=context(state,u),key=target.dataset.tune,p=parameterSchema(c.spec).find(p=>p.key===key),value=Number(target.value);
 if(!p||!Number.isFinite(value))return;
 const next=Math.max(p.min,Math.min(p.max,value));
 const precision=String(p.step).split('.')[1]?.length??0;
 for(const input of target.closest('.tuning-field')?.querySelectorAll('[data-tune]')??[])if(input!==target||normalize)input.value=Number(next.toFixed(precision));
 if(c.car.setup.values[key]===next)return;
 c.car.setup.values[key]=next;invalidate();save(state);
 const f=forecast(c.spec,c.car.setup),metrics=document.querySelector('.setup-metrics');
 if(metrics)metrics.innerHTML=metric('Макс. скорость, расчёт',Math.round(f.topKmh)+'<small>км/ч</small>')+metric('Мощность',Math.round(f.powerKw)+'<small>кВт</small>')+metric('Масса',f.mass+'<small>кг</small>');
 const gears=document.querySelector('.gear-detail');if(gears)gears.innerHTML='<summary>'+(hardware(c.spec).electric?'Одноступенчатый редуктор':'Передаточные числа')+'</summary>'+f.gears.map(g=>row(hardware(c.spec).electric?'Редуктор':'Передача '+g.gear,Math.round(g.shift)+' км/ч'+(g.drop?' · после '+Math.round(g.drop)+' об/мин':''))).join('');
}
app.addEventListener('input',event=>{
 if(event.target.id==='plan-fuel'&&state){const value=Number(event.target.value);if(event.target.value!==''&&Number.isFinite(value)){state.strategy.fuel=Math.max(40,Math.min(100,value));save(state);refreshPlanGlance();}return;}
 if(event.target.dataset?.tune){updateTuningInput(event.target);return;}
 if(event.target.matches?.('input[type="range"][data-tune]')){
  const number=event.target.closest('.tuning-field')?.querySelector('input[type="number"]');if(number)number.value=event.target.value;
 }
});
app.addEventListener('change',async event=>{
 const target=event.target;if(target.id==='theme-preference'){setThemePreference(target.value);const control=document.querySelector('.theme-toggle');if(control)control.outerHTML=themeControl();return;}
 if(target.id==='guidance-mode'&&state){state.settings??={};state.settings.guidance=target.value!=='free';save(state);render();return;}
 if(!state&&target.id!=='difficulty')return;
 if(target.id==='difficulty'){
  const text={rookie:'Начинающий: 6 500 CR на старте и больший запас на освоение. Физика соперников остаётся общей.',standard:'Стандарт: 5 000 CR · обычный бюджет и расходы.',expert:'Профессионал: 4 000 CR, меньше права на дорогую ошибку и выше риск неудачи проектов. Общая физика гонок.'}[target.value];
  const el=document.querySelector('#difficulty-description');if(el)el.textContent=text;return;
 }
 if(target.id==='event-car'||target.id==='event-track'){updateEventPreview();return;}
 if(target.id==='result-picker'){selectedResult=Number(target.value);render();document.querySelector('#result-picker')?.focus({preventScroll:true});return;}
 if(target.id==='section-picker'){go(target.value);return;}
 if(target.id==='compare-car'){compareCar=target.value;render();return;}
 if(target.id==='training-driver'){trainingDriver=target.value;render();return;}
 if(target.id==='training-focus'){trainingFocus=target.value;render();return;}
 if(target.id==='project-approach'){projectApproach=target.value;render();return;}
 if(target.id==='project-staff'){projectStaff=target.value;render();return;}
 if(target.id==='pit-compound'){pitCompound=target.value;const p=state.race?.participants.find(p=>p.player);if(p&&(p.pitRequested||p.plannedPitLap!=null))setCommand(state.race,'player','pit-compound',target.value);save(state);render();return;}
 if(target.id==='save-file'){
  const file=target.files?.[0];if(!file)return;
  try{if(file.size>5000000)throw Error('Файл больше 5 МБ.');const data=migrateSave(JSON.parse(await file.text()),u);if(!data)throw Error('Файл не содержит совместимую карьеру APEX.');confirmAction('Импортировать карьеру?',data.team.name+' · сезон '+data.team.season+' · этап '+(data.team.round+1)+'. Текущая карьера останется предыдущей копией.','apply-import','Импортировать');modal.data=data;}catch(error){toast(error.message,true);}return;
 }
 if(['graphics-quality','reduced-motion','sound-setting'].includes(target.id)){
  state.settings??={};
  if(target.id==='graphics-quality'){state.settings.graphics=target.value;if(target.value==='low'){view='map';dispose3d();}}
  if(target.id==='reduced-motion')state.settings.reducedMotion=target.value==='reduce';
  if(target.id==='sound-setting'){state.sound=target.value==='on';if(!state.sound)muteEngine();}
  save(state);render();return;
 }
 if(target.id==='quali-mode'||target.id==='quali-compound'){
  state.qualifyingOptions??={mode:'balanced',compound:'sport'};
  if(target.id==='quali-mode')state.qualifyingOptions.mode=target.value;else state.qualifyingOptions.compound=target.value;
  state.grid=null;state.gridFingerprint=null;state.practice=null;save(state);render();const options=document.querySelector('#qualifying-settings');if(options)options.open=true;document.querySelector('#'+target.id)?.focus({preventScroll:true});return;
 }
 if(target.id.startsWith('plan-')){
  state.strategy??={mode:'normal',compound:'sport',fuel:100,pitLap:null,pitCompound:'hard',powerMode:'balanced'};
  if(target.id==='plan-compound')state.strategy.compound=target.value;
  if(target.id==='plan-fuel')state.strategy.fuel=Math.max(40,Math.min(100,Number(target.value)||100));
  if(target.id==='plan-pit')state.strategy.pitLap=Number(target.value)||null;
  if(target.id==='plan-pit-compound')state.strategy.pitCompound=target.value;
  save(state);refreshPlanGlance();return;
 }
 if(target.dataset.tune){updateTuningInput(target,true);return;}
 if(target.id==='compound'){context(state,u).setup.compound=target.value;invalidate();save(state);render();document.querySelector('#compound')?.focus({preventScroll:true});}
});
globalThis.addEventListener?.('resize',syncDrawerAccessibility);
document.addEventListener('visibilitychange',()=>{if(document.hidden&&state?.race){paused=true;muteEngine();gameplay(false);save(state);render();}});
let lastDrawAt=-Infinity,lastSavedAt=-Infinity;
function loop(now){
 const delta=Math.min(.25,Math.max(0,(now-last)/1000||0));last=now;
 if(state?.race&&!paused&&!document.hidden){
  if(state.sound)updateEngine(state.race);
  acc+=delta*speed;let steps=0;while(acc>=.25&&steps<20&&!state.race.finished){for(const car of state.race.participants)visualPrevious.set(car.id,car.distance);runRace(state.race,1);acc-=.25;steps++;}
  if(state.race.finished)settleFinished();
  else{
   if(state.race.tick>=renderedTick+4){renderedTick=state.race.tick;refreshRaceHUD();}
   if(now-lastSavedAt>=4000){save(state);lastSavedAt=now;}
   const frameInterval=1000/(state.settings?.graphics==='low'?15:60);
   if(now-lastDrawAt>=frameInterval){renderRaceView(state.race,Math.min(1,acc/.25));lastDrawAt=Number.isFinite(lastDrawAt)?lastDrawAt+Math.floor((now-lastDrawAt)/frameInterval)*frameInterval:now;}
  }
 }
 requestAnimationFrame(loop);
}
document.addEventListener('keydown',event=>{
 if(event.key==='Escape'&&(modal||navOpen)){event.preventDefault();if(modal)act('modal:cancel');else{navOpen=false;render();document.querySelector('.mobile-menu')?.focus();}return;}
 if(event.key!=='Tab'||(!modal&&!navOpen))return;
 const container=document.querySelector(modal?'.modal':'.side');
 const controls=[...(container?.querySelectorAll('button:not(:disabled),input,select,summary,[tabindex="0"]')??[])].filter(el=>el.getClientRects().length);
 if(!controls.length)return;
 const first=controls[0],last=controls.at(-1);
 if(event.shiftKey&&document.activeElement===first){event.preventDefault();last.focus();}
 else if(!event.shiftKey&&document.activeElement===last){event.preventDefault();first.focus();}
});
render();initSDK(()=>{paused=true;muteEngine();gameplay(false);if(state?.race){save(state);render();}},()=>{});requestAnimationFrame(loop);
