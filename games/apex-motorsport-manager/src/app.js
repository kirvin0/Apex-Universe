import {series,currentSeries,seasonTable,enterSeries} from './series.js';
import {initial,load,save as saveCareer,validSave,staff,hire,buy,context,inspect,practice,qualify,startRace,finish,changeMoney,sponsors,signSponsor,renew} from './core.js';
import {runRace,setCommand,strategyAdvice} from './race.js';
import {factorySetup,hardware,forecast,preset,parameterSchema} from './tuning.js';
import {initSDK,gameplay,connectCloud,loadCloud,showIntermission} from './platform.js';
import {updateEngine, muteEngine} from './sound.js';
let graphics, graphicsPromise;
const loadGraphics=()=>graphicsPromise??=import('./broadcast.js').then(module=>graphics=module);
const dispose3d=()=>graphics?.dispose3d();
let garageView=false, garageAngle=.9, garageZoom=8, raceCamera='follow';
const app=document.querySelector('#app');
const u=await (await fetch('./src/universe.json')).json();
let careerSnapshot=null;
const save=value=>{if(!careerSnapshot)saveCareer(value);};
let state=load(),speed=1,last=0,acc=0,paused=!!state?.race,view='map',renderedTick=-1;
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const fmt=n=>Math.round(n).toLocaleString('ru-RU');
const lapWord=n=>n%10===1&&n%100!==11?'круг':n%10>=2&&n%10<=4&&(n%100<12||n%100>14)?'круга':'кругов';
const time=n=>n==null?'—':Math.floor(n/60)+':'+(n%60).toFixed(2).padStart(5,'0');
const btn=(label,action,extra='',disabled=false)=>'<button class="btn '+extra+'" data-action="'+action+'" '+(disabled?'disabled':'')+'>'+label+'</button>';
const row=(title,sub,action='')=>'<div class="row"><div class="meta"><strong>'+title+'</strong><small>'+sub+'</small></div>'+action+'</div>';
const notice=(msg,error=false)=>'<div class="notice '+(error?'error':'')+'">'+msg+'</div>';
const weatherLabel={dry:'Сухо',rain:'Дождь',showers:'Дождь по ходу сессии'};
const nav=[['championship','Чемпионат'],['events','Режимы'],['hq','Штаб'],['garage','Гараж'],['staff','Команда'],['weekend','Уик-энд'],['development','База'],['finance','Финансы'],['results','Результаты']];
function toast(message){let el=document.createElement('div');el.className='toast';el.role='status';el.textContent=message;document.body.append(el);setTimeout(()=>el.remove(),3500);}
let animatedScreen=null;
function go(screen){
 dispose3d();
 garageView=false;
 state.screen=screen;
 save(state);
 render();
 document.querySelector('.screen-title h1')?.focus({preventScroll:true});
 globalThis.scrollTo?.(0,0);
}
function startScreen(){app.innerHTML='<main class="welcome"><section class="card"><div class="welcome-brand"><img class="welcome-universe-logo" src="assets/brand/apex-universe-logo.png" alt="APEX Universe"><img class="welcome-product-logo" src="assets/brand/apex-motorsport-manager-logo.png" alt="APEX Motorsport Manager"></div><div class="eyebrow">ROOKIE CUP</div><h1>Новая команда</h1><p>Начни сезон на Aurora S1. Нанимай пилотов, готовь машину и выбирай стратегию во время гонки.</p><form class="form" id="team-form"><label class="field">Название команды<input id="team-name" maxlength="28" value="APEX Racing"></label><label class="field">Цвет команды<input id="team-color" type="color" value="#727a74"></label><label class="field">Сложность<select id="difficulty"><option value="rookie">Новичок</option><option value="standard" selected>Обычная</option><option value="expert">Профессионал</option></select></label><button type="submit" class="btn primary" data-action="create">Создать команду →</button></form><p class="muted">Карьера сохраняется в этом браузере.</p></section></main>';}
function layout(title,subtitle,body){
 const current = state.screen === 'tuning' ? 'garage' : state.screen;
 const groups = [
   ['Сезон', ['hq','weekend','championship','events','results']],
   ['Команда', ['garage','staff','development','finance']]
 ];
 const available = new Map(nav.filter(([id]) => !careerSnapshot || !['events','finance'].includes(id)));
 const sections = groups.map(([label, ids]) => [label, ids.filter(id => available.has(id))]);
 const links = state.race ? '' : sections.map(([label, ids]) =>
   '<div class="nav-group"><span>'+label+'</span>'+ids.map(id =>
     '<button data-action="go:'+id+'" '+(current===id?'class="active" aria-current="page"':'')+'>'+available.get(id)+'</button>'
   ).join('')+'</div>').join('');
 const mobileNav = state.race ? '' : '<label class="mobile-sections">Раздел<select id="section-picker">'+sections.map(([label,ids]) =>
   '<optgroup label="'+label+'">'+ids.map(id => '<option value="'+id+'" '+(current===id?'selected':'')+'>'+available.get(id)+'</option>').join('')+'</optgroup>'
 ).join('')+'</select></label>';
  app.innerHTML='<div class="shell" data-screen="'+esc(state.race?'race':state.screen)+'"><aside class="side"><div class="brand"><img class="brand-logo" src="assets/brand/apex-motorsport-manager-logo.png" alt="APEX Motorsport Manager"></div><nav class="nav" aria-label="Разделы команды">'+links+'</nav>'+mobileNav+'<div class="side-footer">СЕЗОН '+state.team.season+' / '+esc(currentSeries(state).name)+'</div></aside><main class="main"><header class="top"><div><div class="eyebrow">Команда</div><div class="top-title">'+esc(state.team.name)+'</div></div><div class="balance">'+fmt(state.team.credits)+' <small>CR</small></div></header><div class="screen-title"><h1 tabindex="-1">'+title+'</h1><p>'+subtitle+'</p></div>'+(careerSnapshot&&!state.race?'<div class="actions">'+btn('Вернуться в карьеру','career')+'</div>':'')+body+'</main></div>';
 const screenKey=state.race?'race':state.screen;
 if(screenKey!==animatedScreen) {
   if(screenKey==='results'){
     globalThis.scrollTo?.(0,0);
     document.querySelector('.screen-title h1')?.focus({preventScroll:true});
   }
   document.querySelector('.main')?.classList.add('screen-arrival');
   animatedScreen=screenKey;
 }

}
function circuitDiagram(track){
 const points = track.coords;
 const xs = points.map(point => point[0]);
 const ys = points.map(point => -point[1]);
 const left = Math.min(...xs)-24, top = Math.min(...ys)-24;
 const width = Math.max(...xs)-left+24, height = Math.max(...ys)-top+24;
 const line = points.map(([x,z]) => x+','+(-z)).join(' ');
 return '<svg class="circuit-diagram" role="img" aria-label="Схема трассы '+esc(track.name)+'" viewBox="'+[left,top,width,height].join(' ')+'"><polygon points="'+line+'" fill="none" stroke="currentColor" stroke-width="10" stroke-linejoin="round"/><circle cx="'+xs[0]+'" cy="'+ys[0]+'" r="15" fill="white"/></svg>';
}
function weekendProgress(){
 const stages=[['01','Тренировка',state.practice?'Данные собраны':'По желанию',!!state.practice],
 ['02','Квалификация',state.grid?'Решётка определена':'Определит позицию',!!state.grid],
 ['03','Гонка',state.grid?'Готовы к старту':'После квалификации',false]];
 return '<ol class="weekend-progress">'+stages.map(([n,label,sub,done])=>'<li class="'+(done?'complete':state.grid?n==='03'?'current':'':!state.practice&&n==='01'||state.practice&&n==='02'?'current':'')+'"><b>'+n+'</b><div><strong>'+label+'</strong><small>'+sub+'</small></div>'+(done?'<span aria-label="Завершено">✓</span>':'')+'</li>').join('')+'</ol>';
}
function dashboard(){
 const c=context(state,u),w=state.personnel.reduce((n,p)=>n+p.wage,0),problems=inspect(c);
 const next=problems.length?'Проверить допуск':state.grid?'Перейти к старту':state.practice?'Перейти к квалификации':'Подготовить уик-энд';
 layout('Гоночный штаб','Сезон '+state.team.season+' · '+esc(c.championship.name),
 '<section class="hq-weekend" style="--venue-image:url(assets/venues/'+esc(c.track.id)+'.webp)"><div class="hq-weekend-main"><div><span class="eyebrow">Следующий этап · '+String(state.team.round+1).padStart(2,'0')+' / '+c.championship.rounds+'</span><h2>'+esc(c.track.name)+'</h2><p>'+c.laps+' '+lapWord(c.laps)+' · '+esc(weatherLabel[c.forecast])+'</p>'+btn(next+' →','go:weekend','primary')+'</div>'+circuitDiagram(c.track)+'</div>'+weekendProgress()+'</section>'+
 '<div class="hq-team"><section class="hq-car card"><img src="assets/cars/'+esc(c.spec.id)+'.webp" alt=""><div><span class="eyebrow">Автомобиль команды</span><h2>'+esc(c.spec.name)+'</h2><p>Состояние '+Math.round(c.car.condition)+'% · '+esc(c.spec.klass)+'</p>'+btn('В гараж ↗','go:garage')+'</div></section>'+
 '<section class="card hq-driver"><span class="eyebrow">За рулём</span><h2>'+esc(c.driver?.name||'Пилот не назначен')+'</h2><p>'+(c.driver?'Навык '+c.driver.skill+' · Форма '+(c.driver.stamina??100)+'%':'Назначьте пилота перед стартом')+'</p>'+btn('Состав команды ↗','go:staff')+'</section>'+
 '<section class="card hq-season"><span class="eyebrow">Текущий сезон</span><div class="season-figures"><div><strong>'+state.team.points+'</strong><span>очков</span></div><div><strong>'+state.team.reputation+'</strong><span>репутация</span></div></div><p>Расходы на этап · '+fmt(w)+' CR</p>'+btn('Финансы ↗','go:finance')+'</section></div>');
}
function garage(){
 const previousCanvas=garageView?document.querySelector('#garage-canvas'):null;
 const c=context(state,u),car=c.car,avail=state.garage.map(g=>{let x=u.cars.find(s=>s.id===g.specId);return row(esc(x.name),g.id===state.activeCar?'Активная машина':'Состояние '+Math.round(g.condition)+'%',btn('Выбрать','car:'+g.id,'',g.id===state.activeCar)+(state.garage.length>1&&g.id!==state.activeCar?btn('Продать','sell:'+g.id):''));}).join('');
 const catalog=u.cars.map(model=>{
   const speed=Math.round(model.phys.top*3.6);
   const price=model.price===0 ? 'Стартовая машина' : fmt(model.price)+' CR';
   return '<article class="catalog-model"><img src="assets/cars/'+esc(model.id)+'.webp" alt="" loading="lazy"><div><small>'+esc(model.klass)+'</small><h3>'+esc(model.name)+'</h3><p>'+speed+' км/ч · '+price+'</p>'+
     btn('Купить','buy:'+model.id,'',model.price===0||state.team.credits<model.price)+'</div></article>';
 }).join('');
 const f=forecast(c.spec,car.setup),hw=hardware(c.spec);
 layout('Гараж','Выбирай автомобиль и готовь его к следующему этапу.',
 '<div class="grid two"><section class="card">'+(garageView?'<canvas class="track" id="garage-canvas" aria-label="Модель автомобиля"></canvas><div class="actions">'+btn('↶','rotate:left')+btn('↷','rotate:right')+btn('−','zoom:out')+btn('+','zoom:in')+btn('Закрыть просмотр','garage-view')+'</div>':'<img class="team-car-photo" src="assets/cars/'+esc(c.spec.id)+'.webp" alt="">'+btn('Осмотреть машину в 3D','garage-view'))+'<div class="eyebrow">'+esc(c.spec.klass)+'</div><h2>'+esc(c.spec.name)+'</h2><p>'+esc(c.spec.blurb)+'</p><div class="statrow"><div class="stat">'+hw.drive+' · '+hw.gears+' передач</div><div class="stat">'+f.mass+' кг</div><div class="stat">≈ '+Math.round(f.topKmh)+' км/ч</div><div class="stat">Состояние '+Math.round(car.condition)+'%</div></div><div class="actions">'+btn('Тюнинг →','go:tuning','primary')+btn('Двигатель +4% · 1 500 CR','upgrade','',!!car.engine||state.team.credits<1500)+btn('Обслужить · '+Math.max(120,300-(state.facilities.workshop-1)*60)+' CR','service','',car.condition>99||state.team.credits<Math.max(120,300-(state.facilities.workshop-1)*60))+'</div></section><section class="card"><h3>Автомобили команды</h3>'+avail+'<p class="muted">Мест в гараже: '+state.garage.length+' / '+(state.facilities.garage+1)+'</p></section></div><section class="section card"><h2>Каталог APEX</h2><p>Заводские машины из APEX Grand Prix. Допуск зависит от серии. Регламент доступен в разделе «Чемпионат».</p><div class="model-gallery">'+catalog+'</div></section>');
 if(garageView){
   if(previousCanvas)document.querySelector('#garage-canvas').replaceWith(previousCanvas);
   try{graphics.drawGarage(document.querySelector('#garage-canvas'),c.spec,state.team.color,garageAngle,garageZoom);}
   catch{dispose3d();garageView=false;toast('3D недоступно на этом устройстве');garage();}
 }
}
function tuning(){
 const c=context(state,u),v=c.setup.values,hw=hardware(c.spec),f=forecast(c.spec,c.setup);
 const controls=[['finalDrive','Главная пара',hw.finalDrive*.72,hw.finalDrive*1.35,.01],['brakeBias','Тормоза спереди, %',48,72,.5],['springF','Передние пружины',35,130,1],['springR','Задние пружины',35,130,1],['pressureF','Давление спереди',22,36,.1],['pressureR','Давление сзади',22,36,.1]];
 if(v.wing!=null)controls.push(['wing','Угол крыла',0,20,.5]);
 const fields=controls.map(([id,label,min,max,step])=>'<label class="field">'+label+' <strong>'+Number(v[id]).toFixed(id==='finalDrive'?2:1)+'</strong><input type="range" data-tune="'+id+'" min="'+min+'" max="'+max+'" step="'+step+'" value="'+v[id]+'"></label>').join('');
 const advanced=parameterSchema(c.spec).filter(field=>['ecu','shiftRpm','powerLock','camberF','camberR','toeF','toeR','brakeForce','aeroBalance'].includes(field.key))
   .map(field=>'<label class="field">'+esc(field.label)+' · '+esc(field.unit)+'<input type="number" data-tune="'+field.key+'" min="'+field.min+'" max="'+field.max+'" step="'+field.step+'" value="'+v[field.key]+'"></label>').join('');
 const gearTable=f.gears.map(g=>row('Передача '+g.gear,Math.round(g.shift)+' км/ч до переключения'+(g.drop?' · после '+Math.round(g.drop)+' об/мин':''))).join('');
 const gears=hw.electric?'':hw.ratios.map((x,i)=>'<label class="field">Передача '+(i+1)+'<input type="number" data-tune="gear'+(i+1)+'" min="'+(x*.7)+'" max="'+(x*1.35)+'" step="0.01" value="'+v['gear'+(i+1)]+'"></label>').join('');
 const snapshots=c.car.saved.map((entry,index)=>'<option value="'+index+'">'+esc(entry.name??'Предыдущий сетап')+(entry.track?' · '+esc(entry.track):'')+'</option>').join('');
 const savedSetupFields='<div class="form"><label class="field">Название сетапа<input id="setup-name" maxlength="40" placeholder="'+esc(c.track.name)+'"></label>'+
   (snapshots?'<label class="field">Сохранённые настройки<select id="saved-setup">'+snapshots+'</select></label>':'')+'</div>';
 layout('Тюнинг автомобиля',esc(c.spec.name)+' · '+esc(c.track.name),
 '<div class="actions tuning-back">'+btn('← В гараж','go:garage')+'</div>'+
 '<div class="grid two"><section class="card"><h3>Основные настройки</h3><div class="form">'+fields+'<label class="field">Состав шин<select id="compound"><option value="sport" '+(c.setup.compound==='sport'?'selected':'')+'>Sport</option><option value="hard" '+(c.setup.compound==='hard'?'selected':'')+'>Hard</option><option value="soft" '+(c.setup.compound==='soft'?'selected':'')+'>Soft</option><option value="wet" '+(c.setup.compound==='wet'?'selected':'')+'>Wet</option></select></label></div><div class="actions">'+btn('Совет инженера','engineer')+btn('Универсальная','preset:balanced')+btn('Для трассы','preset:track')+btn('Макс. скорость','preset:speed')+btn('Разгон','preset:acceleration')+'</div></section><section class="card"><span class="eyebrow">Расчёт инженера</span><div class="value">'+Math.round(f.topKmh)+' км/ч</div><p>Расчётная максимальная скорость. Мощность '+Math.round(f.powerKw)+' кВт · масса '+f.mass+' кг.</p><p>Передачи и главная пара изменяют тягу в зависимости от оборотов. Прогноз не заменяет тренировку.</p><h3>Передаточные числа</h3><div class="form">'+gears+'</div>'+gearTable+'<details><summary>Профессиональные настройки</summary><div class="form">'+advanced+'</div></details>'+savedSetupFields+'<div class="actions">'+btn('Сохранить сетап','save-setup')+(c.car.saved.length?btn('Загрузить сетап','load-setup'):'')+'</div></section></div>');
}
function team(){
 const list=state.personnel.map(person=>{
   const contract=person.remaining==null?'Бессрочный контракт':'Осталось этапов: '+person.remaining;
   const actions=(person.role==='Пилот'?btn('Назначить','driver:'+person.id,'',person.id===state.driver):'')
     +(person.remaining!=null&&person.remaining<=3?btn('Продлить','renew:'+person.id,'',state.team.credits<person.wage):'')
     +(person.id!==state.driver?btn('Уволить','fire:'+person.id):'');
   return row(esc(person.name)+(person.id===state.driver?' · пилот гонки':''),person.role+' · навык '+person.skill+' · '+person.wage+' CR / этап · '+contract+(person.role==='Пилот'?' · форма '+(person.stamina??100)+'%':''),'<div class="row-actions">'+actions+'</div>');
 }).join('');
 const market=staff.filter(candidate=>!state.personnel.some(person=>person.id===candidate.id)).map(candidate=>
   '<details class="contract"><summary><strong>'+esc(candidate.name)+'</strong><span>'+candidate.role+' · навык '+candidate.skill+'</span></summary><p>Подписание контракта · '+fmt(candidate.cost)+' CR</p>'+
   '<div class="contract-fields"><label class="field">Зарплата за этап<input id="wage-'+candidate.id+'" type="number" value="'+candidate.wage+'" min="1" max="'+candidate.wage*2+'"></label>'+
   '<label class="field">Срок<select id="term-'+candidate.id+'"><option value="3">3 этапа</option><option value="6" selected>6 этапов</option><option value="9">9 этапов</option></select></label></div>'+
   btn('Предложить контракт','hire:'+candidate.id,'',state.team.credits<candidate.cost)+'</details>').join('')||'<p>Все кандидаты в составе.</p>';
 layout('Команда','Пилот влияет на темп и ошибки, механик — на время пит-стопа.',
 '<div class="grid two"><section class="card"><h2>Наш состав</h2>'+list+'</section><section class="card"><h2>Рынок персонала</h2>'+market+'</section></div>');
}
function weekend(){
 const c=context(state,u),problems=inspect(c),testing=state.exhibition?.kind==='test';
 const report=problems.length?notice(problems.map(esc).join('<br>'),true):notice('Допуск подтверждён · '+esc(c.spec.name)+' · '+esc(c.championship.name));
 const player=state.grid?.findIndex(p=>p.id==='player');
 const grid=state.grid?'<details class="qualifying-grid"><summary>Вся стартовая решётка · '+state.grid.length+' пилотов</summary>'+state.grid.map((p,i)=>row(String(i+1).padStart(2,'0')+' · '+esc(p.name),time(p.time))).join('')+'</details>':'';
 const startBlocked=testing?'В свободных тестах доступна только тренировка.':problems.length?'Устраните замечания инспекции.':!state.grid?'Сначала проведите квалификацию.':'Выберите темп и пит-стопы уже на трассе.';
 layout('Гоночный уик-энд','Подготовьте машину и пилота к старту.',
 '<div class="weekend-banner" style="--venue-image:url(assets/venues/'+esc(c.track.id)+'.webp)"><div><span class="eyebrow">'+esc(c.championship.name)+' · Этап '+(state.team.round+1)+'</span><h2>'+esc(c.track.name)+'</h2><p>'+c.laps+' '+lapWord(c.laps)+' · '+esc(weatherLabel[c.forecast])+'</p></div>'+circuitDiagram(c.track)+'</div>'+report+
 '<div class="weekend-stages"><section class="card session-step '+(state.practice?'is-complete':'')+'"><div class="step-label"><span>01</span><b>'+(state.practice?'Завершено':'По желанию')+'</b></div><h2>Тренировка</h2>'+
 (state.practice?'<div class="session-result">'+time(state.practice.time)+'</div><p>'+esc(state.practice.feedback)+'</p>':'<p>Изучите темп машины. Инженер оценит сетап и подскажет, что улучшить.</p>')+
 btn(state.practice?'Повторить тренировку':'На тренировку','practice',!state.practice&&!state.grid?'primary':'',!!problems.length)+'</section>'+
 '<section class="card session-step '+(state.grid?'is-complete':'')+'"><div class="step-label"><span>02</span><b>'+(state.grid?'Завершено':'Обязательно')+'</b></div><h2>Квалификация</h2>'+
 (state.grid?'<div class="session-result">P'+(player>=0?player+1:'—')+'</div><p>Ваша позиция на стартовой решётке.</p>':'<p>Лучший круг определит стартовую позицию. Тренировку можно пропустить.</p>')+
 btn(state.grid?'Повторить квалификацию':'На квалификацию','qualify',state.practice&&!state.grid?'primary':'',!!problems.length||testing)+grid+'</section>'+
 '<section class="card session-step '+(state.grid&&!problems.length?'is-ready':'')+'"><div class="step-label"><span>03</span><b>'+(state.grid&&!problems.length&&!testing?'Можно начинать':'Ожидает подготовки')+'</b></div><h2>Гонка</h2><div class="session-result">'+c.laps+' <small>'+lapWord(c.laps)+'</small></div><p>'+startBlocked+'</p>'+
 btn('На старт →','start','primary',!state.grid||!!problems.length||testing)+'</section></div>');
}
function development(){
 const f=state.facilities;
 const facilities=[['garage','Гараж','Ещё одно место для автомобиля'],['workshop','Мастерская','Снижает стоимость обслуживания'],['simulator','Симулятор','Повышает подготовку пилота']];
 let html=facilities.map(([id,n,d])=>row(n+' · ур. '+f[id],d,btn('Улучшить · '+fmt(f[id]*1500)+' CR','facility:'+id,'',f[id]>=3||!!state.construction||state.team.credits<f[id]*1500))).join('');
 let research=['engine','reliability'].map(id=>row(id==='engine'?'Силовая установка':'Надёжность','Уровень '+state.research[id]+' · 2 этапа · '+(id==='engine'?'+2,5% тяги':'−12% износа машины'),btn('Исследовать · 1 200 CR','research:'+id,'',!!state.project||state.research[id]>=3||state.team.credits<1200))).join('');
 layout('Развитие базы','Инвестиции помогают команде готовиться к следующим этапам.','<div class="grid two"><section class="card"><h2>Сооружения</h2>'+html+(state.construction?'<p>Строительство завершится через '+state.construction.remaining+' этап(а).</p>':'')+'</section><section class="card"><h2>Исследования</h2>'+research+'<p>'+(state.project?'В работе: '+esc(state.project.id)+' · осталось этапов '+state.project.remaining:'Исследовательский отдел свободен.')+'</p></section></div>');
}
function finance(){
 let ledger=state.ledger.map(x=>'<div class="ledger-entry"><span>'+esc(x.label)+'</span><strong class="'+(x.amount>=0?'credit':'debit')+'">'+(x.amount>=0?'+':'')+fmt(x.amount)+' CR</strong></div>').join('')||'<p>Операций пока нет.</p>';
 const sponsor=state.sponsor?
   notice(esc(state.sponsor.name)+' · '+state.sponsor.pay+' CR за этап · '+state.sponsor.bonus+' CR за топ-'+(state.sponsor.goal??3)+(state.sponsor.remaining!=null?' · этапов осталось '+state.sponsor.remaining:'')):
   sponsors.map(entry=>row(esc(entry.name),entry.pay+' CR за этап · '+entry.bonus+' CR за топ-'+entry.goal+' · '+entry.length+' этапов · репутация '+entry.rep,btn(state.team.reputation<entry.rep?'Нужна репутация '+entry.rep:'Подписать','sponsor:'+entry.id,'',state.team.reputation<entry.rep))).join('');

 layout('Финансы и спонсоры','Планируй зарплаты и инвестиции между этапами.','<div class="grid two"><section class="card"><span class="eyebrow">Баланс команды</span><div class="value">'+fmt(state.team.credits)+' CR</div><p>Зарплаты за этап: '+fmt(state.personnel.reduce((n,p)=>n+p.wage,0))+' CR</p><h3>Спонсор</h3>'+sponsor+'</section><section class="card"><h2>История операций</h2>'+ledger+'</section></div><section class="section card"><h2>Облако Яндекс Игр</h2><p>Ручное сохранение или загрузка карьеры после авторизации.</p><div class="actions">'+btn('Сохранить в облако','cloud-save')+btn('Загрузить из облака','cloud-load')+'</div></section>');
}
function updateEventPreview() {
 const car=u.cars.find(model=>model.id===document.querySelector('#event-car')?.value);
 const track=u.tracks.find(venue=>venue.id===document.querySelector('#event-track')?.value);
 const preview=document.querySelector('#event-preview');
 if(!car || !track || !preview)return;
 preview.innerHTML='<img src="assets/cars/'+esc(car.id)+'.webp" alt=""><div><strong>'+esc(car.name)+'</strong><p>'+esc(track.name)+' · '+esc(track.description)+'</p></div>';
}
function events(){
 const tracks=u.tracks.map(track=>'<option value="'+track.id+'">'+esc(track.name)+'</option>').join('');
 const models=u.cars.map(car=>'<option value="'+car.id+'">'+esc(car.name)+'</option>').join('');
 layout('Режимы APEX','Выставочный этап, отдельный сезон и свободные тесты используют ту же симуляцию. Карьерный бюджет хранится отдельно.',
 '<section class="card form event-config"><div id="event-preview" class="event-preview"></div><label class="field">Автомобиль<select id="event-car">'+models+'</select></label><label class="field">Трасса<select id="event-track">'+tracks+'</select></label><div class="actions">'+btn('Быстрая гонка','event:quick','primary')+btn('Отдельный сезон','event:season')+btn('Свободные тесты','event:test')+'</div></section>');
 updateEventPreview();
}
function championship(){
 const current=currentSeries(state);
 const table=seasonTable(state).map((team,index)=>row((index+1)+'. '+esc(team.name),team.points+' очков · '+team.wins+' побед')).join('')||'<p>Очки появятся после первого финиша.</p>';
 const calendarStart=Math.max(0,u.tracks.findIndex(track=>track.id===state.exhibition?.track));
 const calendar=Array.from({length:current.rounds},(_,index)=>{
   const track=u.tracks[(calendarStart+index)%u.tracks.length];
   return '<div class="calendar-round" '+(index===state.team.round?'aria-current="step"':'')+'><b>'+String(index+1).padStart(2,'0')+'</b><div><strong>'+esc(track.name)+'</strong><small>'+(index<state.team.round?'Пройден':index===state.team.round?'Ближайший этап':'Предстоящий')+'</small></div></div>';
 }).join('');
 const choices=series.map(entry=>{
   const owned=state.garage.some(car=>entry.cars.includes(car.specId));
   const available=entry.id!==current.id&&owned&&!state.team.round&&!state.grid&&state.team.reputation>=entry.reputation;
   const models=u.cars.filter(car=>entry.cars.includes(car.id)).map(car=>car.name).join(', ');
   return row(esc(entry.name),esc(models)+' · Репутация '+entry.reputation+' · '+entry.rounds+' этапов',btn(entry.id===current.id?'Текущая серия':'Вступить','series:'+entry.id,'',!available));
 }).join('');
 const past=(state.seasons??[]).map(season=>row('Сезон '+season.number,season.position+' место · '+fmt(season.award)+' CR · Победитель '+esc(season.standings[0]?.name??'—'))).join('');
 layout('Чемпионат','Выбрать серию можно до квалификации первого этапа сезона.',
 '<div class="grid two"><section class="card"><h2>'+esc(current.name)+'</h2>'+table+'</section><section class="card"><h2>Календарь</h2>'+calendar+'</section></div><section class="section card"><h2>Серии APEX</h2>'+choices+'</section>'+(past?'<section class="section card"><h2>Архив сезонов</h2>'+past+'</section>':''));
}
function lapReport(result){
 if(!result.laps?.length)return '';
 const laps=result.laps, min=Math.min(...laps.map(lap=>lap.time)), max=Math.max(...laps.map(lap=>lap.time));
 const x=i=>54+i*248/Math.max(1,laps.length-1);
 const y=n=>max===min?51:18+(n-min)*66/(max-min);
 const points=laps.map((lap,i)=>x(i)+','+y(lap.time)).join(' ');
 const markers=laps.map((lap,i)=>'<circle cx="'+x(i)+'" cy="'+y(lap.time)+'" r="2.6"><title>Круг '+lap.lap+' · '+time(lap.time)+'</title></circle>').join('');
 const axis='<text x="2" y="'+(y(min)+3)+'">'+time(min)+'</text>'+(min===max?'':'<text x="2" y="'+(y(max)+3)+'">'+time(max)+'</text>')+'<text x="54" y="106">Круг '+laps[0].lap+'</text>'+(laps.length===1?'':'<text x="302" y="106" text-anchor="end">Круг '+laps.at(-1).lap+'</text>');
 return '<section class="section card"><h2>Время по кругам</h2><p>Лучший круг · '+time(min)+' · Пит-стопы: '+result.pitCount+'</p><svg class="lap-chart" viewBox="0 0 320 114" role="img" aria-label="Время по кругам, лучший результат '+time(min)+'"><path d="M54 12V90H302" fill="none"/>'+axis+'<polyline points="'+points+'" fill="none"/>'+markers+'</svg>'+
 laps.map(lap=>row('Круг '+lap.lap+' · '+time(lap.time),'Ресурс шин '+Math.round(100-lap.wear)+'% · Топливо '+Math.round(lap.fuel)+'%')).join('')+'</section>';
}
let selectedResult=0;
function results(){
 const index=Math.min(selectedResult,Math.max(0,state.results.length-1));
 const r=state.results[index];
 const archive=state.results.length>1 ? '<label class="field result-picker">Протокол этапа<select id="result-picker">'+state.results.map((entry,i)=>'<option value="'+i+'" '+(i===index?'selected':'')+'>Сезон '+entry.season+' · Этап '+entry.round+' · '+esc(entry.track)+' · P'+entry.place+'</option>').join('')+'</select></label>' : '';
 if(!r){
   layout('Результаты','История выступлений команды.','<div class="card"><p>Здесь появятся результаты первой гонки.</p>'+btn('Подготовить этап','go:weekend','primary')+'</div>');
   return;
 }
 const rows=r.standings.map(driver=>
   '<tr class="'+(driver.id==='player'?'team-finish':'')+'"><td>'+driver.position+'</td><th scope="row">'+esc(driver.name)+(driver.id==='player'?'<small>Ваш пилот</small>':'')+'</th><td>'+time(driver.best)+'</td><td>'+time(driver.time)+'</td></tr>'
 ).join('');
 const next=index===0?btn('К следующему этапу →','next','primary'):'';
 const summary='<section class="finish-summary"><div><p>Сезон '+r.season+' · Этап '+r.round+' · '+esc(r.track)+'</p><h2>'+r.place+' место</h2></div><dl><div><dt>Призовые</dt><dd>+'+fmt(r.prize)+' CR</dd></div><div><dt>Очки</dt><dd>+'+r.points+'</dd></div></dl><p>Спонсор +'+fmt(r.sponsor)+' CR · зарплаты −'+fmt(r.wages)+' CR</p>'+next+'</section>';
 const classification='<section class="section card"><h2>Финишный протокол</h2><table class="finish-order"><thead><tr><th>№</th><th>Пилот</th><th>Лучший круг</th><th>Финиш</th></tr></thead><tbody>'+rows+'</tbody></table></section>';
 layout('Результаты','История выступлений команды.',archive+summary+classification+lapReport(r));
}
function raceScreen(){
 const focusedAction=document.activeElement?.closest('[data-action]')?.dataset.action;
 const previousCanvas=document.querySelector('#race-map');
 const race=state.race,p=race.participants.find(x=>x.player);
 const ranking=[...race.participants].sort((a,b)=>a.position-b.position).map(x=>row(x.position+'. '+esc(x.name)+(x.player?' · ВЫ':x.driverName?' · '+esc(x.driverName):''),(x.pit?(({entry:'Въезд',service:'Обслуживание',exit:'Выезд'}[x.pit.phase]??'Пит-стоп')+' · '+Math.ceil(x.pit.remaining)+' с'):Math.round(x.speed*3.6)+' км/ч')+' · '+esc(x.tyre)+' '+Math.round(100-x.wear)+'%')).join('');
 layout('Гоночный центр','Управляй темпом и вызывай пилота в боксы. Симуляция продолжается с последней сохранённой точки.',
 ((race.strategistSkill??0)>=70?'<p class="strategy-note">'+esc(strategyAdvice(race,p))+'</p>':'')+
 '<div class="race-head"><div class="statrow"><div class="stat">ВЛАЖНОСТЬ <strong>'+Math.round((race.wetness??0)*100)+'%</strong></div><div class="stat">КРУГ <strong>'+Math.min(race.laps,Math.floor(Math.max(0,p.distance)/race.track.length)+1)+' / '+race.laps+'</strong></div><div class="stat">ПОЗИЦИЯ <strong>'+p.position+' / '+race.participants.length+'</strong></div><div class="stat">ТОПЛИВО <strong>'+Math.round(p.fuel)+'%</strong></div><div class="stat">ШИНЫ <strong>'+Math.round(100-p.wear)+'%</strong></div></div></div><div class="grid two"><section class="card"><canvas class="track" id="race-map"></canvas><div class="actions">'+btn(view==='map'?'3D обзор':'Тактическая карта','view')+(view==='3d'?btn('Камера · '+({follow:'Команда',leader:'Лидер',overhead:'Сверху'}[raceCamera]),'camera'):'')+btn(state.sound?'Звук вкл.':'Звук выкл.','sound')+btn(paused?'Продолжить':'Пауза','pause')+btn('×1','speed:1',speed===1?'primary':'')+btn('×4','speed:4',speed===4?'primary':'')+btn('До финиша','fast')+'</div><h3 class="section">Команды пилоту</h3><div class="actions">'+btn('Экономить','mode:save',p.mode==='save'?'primary':'',p.finish!==null)+btn('Обычный','mode:normal',p.mode==='normal'?'primary':'',p.finish!==null)+btn('Атаковать','mode:push',p.mode==='push'?'primary':'',p.finish!==null)+(p.pitRequested?btn('Отменить пит · '+p.targetTyre,'cancel-pit'):
 ['hard','sport','wet',...(race.softAllowed?['soft']:[])].map(tyre=>btn('Пит · '+tyre,'pit:'+tyre,'',!!p.pit||p.finish!==null||p.distance>=(race.laps-1)*race.track.length)).join(''))+'</div></section><section class="card"><h2>Позиции</h2><div class="rank">'+ranking+'</div><p>'+race.log.slice(0,3).map(esc).join('<br>')+'</p></section></div>');
 if(view==='3d' && graphics?.ownsCanvas(previousCanvas))document.querySelector('#race-map').replaceWith(previousCanvas);
 if(focusedAction){
   const control=app.querySelector('[data-action="'+CSS.escape(focusedAction)+'"]:not(:disabled)');
   control?.focus({preventScroll:true});
 }
 renderRaceView(race);
}
function renderRaceView(race){
 if(view==='3d'){
  try{graphics.draw3d(document.querySelector('#race-map'),race,raceCamera);return;}
  catch{dispose3d();view='map';toast('3D недоступно. Включена тактическая карта.');raceScreen();return;}
 }
 drawMap(race);
}
function drawMap(race){
 const canvas=document.querySelector('#race-map');if(!canvas)return;
 const dpr=Math.min(devicePixelRatio,2),w=canvas.clientWidth,h=canvas.clientHeight;const dw=Math.round(w*dpr),dh=Math.round(h*dpr);
 if(canvas.width!==dw||canvas.height!==dh){canvas.width=dw;canvas.height=dh;}
 const ctx=canvas.getContext('2d');ctx.setTransform(dpr,0,0,dpr,0,0);ctx.clearRect(0,0,w,h);
 const pts=race.track.coords,xs=pts.map(p=>p[0]),ys=pts.map(p=>p[1]),minx=Math.min(...xs),miny=Math.min(...ys),sx=(w-60)/(Math.max(...xs)-minx),sy=(h-50)/(Math.max(...ys)-miny),scale=Math.min(sx,sy);
 const offsetX=(w-(Math.max(...xs)-minx)*scale)/2,offsetY=(h-(Math.max(...ys)-miny)*scale)/2;
 const point=p=>[offsetX+(p[0]-minx)*scale,offsetY+(p[1]-miny)*scale];
 ctx.strokeStyle='#657a77';ctx.lineWidth=8;ctx.lineJoin='round';ctx.beginPath();pts.forEach((p,i)=>{const [x,y]=point(p);i?ctx.lineTo(x,y):ctx.moveTo(x,y)});ctx.closePath();ctx.stroke();
 ctx.strokeStyle='#c5d6ca';ctx.lineWidth=2;ctx.stroke();
 for(const car of race.participants){
  const d=((car.distance%race.track.length)+race.track.length)%race.track.length,idx=Math.max(0,race.track.segments.findLastIndex(s=>s.start<=d)),seg=race.track.segments[idx],a=pts[idx],b=pts[(idx+1)%pts.length],t=(d-seg.start)/seg.length,[x,y]=point([a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t]);
  ctx.beginPath();ctx.fillStyle=car.player?(race.teamColor??'#236951'):'#e0e5de';ctx.arc(x,y,car.player?8:6,0,Math.PI*2);ctx.fill();ctx.strokeStyle=car.player?'#10221a':'#58665f';ctx.lineWidth=car.player?3:1;ctx.stroke();ctx.fillStyle=car.player && /^#[0-9a-f]{6}$/i.test(race.teamColor) && (parseInt(race.teamColor.slice(1,3),16)*.299+parseInt(race.teamColor.slice(3,5),16)*.587+parseInt(race.teamColor.slice(5,7),16)*.114)<140?'#fff':'#09150f';ctx.font='bold 8px Arial';ctx.textAlign='center';ctx.fillText(String(car.position),x,y+3);
 }
}
function render(){if(!state){startScreen();return;}if(state.race){raceScreen();return;}({hq:dashboard,championship,events,garage,staff:team,tuning,weekend,development,finance,results}[state.screen]||dashboard)();}
function invalidate(){state.grid=null;state.practice=null;}
async function act(action){
 let [kind,arg]=action.split(':'),c=state?context(state,u):null;
 if(kind==='create'){state=initial(u,document.querySelector('#team-name').value,document.querySelector('#team-color').value,document.querySelector('#difficulty')?.value);save(state);render();return;}
 if(kind==='go'){go(arg);return;}
 if(kind==='next'){
   if(careerSnapshot&&(state.exhibition?.kind==='quick'||state.team.season>1)){state=careerSnapshot;careerSnapshot=null;go('hq');return;}
   go('hq');if(!careerSnapshot&&state.results.length%3===0)showIntermission();return;
 }
 if(kind==='garage-view'||kind==='view'){
   const enabled=kind==='garage-view'?!garageView:view==='map';
   if(enabled){try{await loadGraphics();}catch{toast('3D не загрузилось');return;}}
   if(kind==='garage-view')garageView=enabled;
   else view=enabled?'3d':'map';
   if(!enabled)dispose3d();
 }
 if(kind==='rotate')garageAngle+=arg==='left'?-.4:.4;
 if(kind==='zoom')garageZoom=Math.max(5,Math.min(12,garageZoom+(arg==='in'?-1:1)));
 if(kind==='camera')raceCamera={follow:'leader',leader:'overhead',overhead:'follow'}[raceCamera];
 if(kind==='sound'){state.sound=!state.sound;if(state.sound&&state.race&&!paused)updateEngine(state.race,true);else muteEngine();}

 if(kind==='career'&&careerSnapshot){state=careerSnapshot;careerSnapshot=null;go('hq');return;}
 if(kind==='event'&&!careerSnapshot){
   const model=u.cars.find(car=>car.id===document.querySelector('#event-car')?.value);
   const track=u.tracks.find(entry=>entry.id===document.querySelector('#event-track')?.value);
   if(!model||!track)return;
   careerSnapshot=state;
   state=initial(u,'APEX Test Team',careerSnapshot.team.color);
   state.team.series=series.find(entry=>entry.cars.includes(model.id)).id;
   state.team.credits=100000;
   state.garage[0]={id:'car1',specId:model.id,condition:100,setup:factorySetup(model),saved:[],engine:0};
   state.exhibition={kind:arg,track:track.id};
   if(arg==='test')practice(state,u);
   go('weekend');
   return;
 }
 if(kind==='series'){if(enterSeries(state,arg,u.cars))toast('Заявка на сезон принята');else toast('Проверьте репутацию, автомобиль и стадию сезона');}
 if(kind==='hire'){
  const wage=Number(document.querySelector('#wage-'+arg)?.value),rounds=Number(document.querySelector('#term-'+arg)?.value);
  if(!hire(state,arg,{wage,rounds})){toast('Предложение отклонено. Проверьте зарплату, срок и бюджет.');return;}
  toast('Контракт подписан');
 }
 if(kind==='renew')toast(renew(state,arg)?'Контракт продлён':'Продление недоступно');
 if(kind==='cloud-save'){try{await connectCloud(state);toast('Карьера сохранена в облаке');}catch(e){toast(e.message);}return;}
 if(kind==='cloud-load'){try{const data=await loadCloud();if(!validSave(data)||data.garage.some(x=>!u.cars.some(car=>car.id===x.specId)))throw Error('Совместимое сохранение не найдено');state=data;paused=!!state.race;save(state);render();toast('Карьера загружена из облака');}catch(e){toast(e.message);}return;}
 if(kind==='driver'){state.driver=arg;invalidate();}
 if(kind==='car'){state.activeCar=arg;invalidate();}
 if(kind==='fire'){const idx=state.personnel.findIndex(x=>x.id===arg);if(idx>=0&&arg!==state.driver){state.personnel.splice(idx,1);toast('Контракт завершён');}}
 if(kind==='sell'){const i=state.garage.findIndex(x=>x.id===arg);if(i>=0&&arg!==state.activeCar&&state.garage.length>1){const spec=u.cars.find(x=>x.id===state.garage[i].specId);changeMoney(state,Math.round(spec.price*.6),'Продажа · '+spec.name);state.garage.splice(i,1);}}
 if(kind==='upgrade'&&!c.car.engine&&changeMoney(state,-1500,'Двигатель · '+c.spec.name)){c.car.engine=1;invalidate();}
 if(kind==='engineer'){const skill=state.personnel.filter(x=>x.role==='Инженер').reduce((a,x)=>Math.max(a,x.skill),0);c.car.setup=preset(c.spec,c.setup,skill>=65?'track':'stable',c.track.id);invalidate();toast('Инженер подготовил сетап');}
 if(kind==='buy'){if(buy(state,u.cars.find(x=>x.id===arg)))toast('Автомобиль добавлен в гараж');else toast('Недостаточно средств или мест в гараже');}
 if(kind==='service'){let cost=Math.max(120,300-(state.facilities.workshop-1)*60);if(changeMoney(state,-cost,'Обслуживание')){c.car.condition=100;invalidate();}}
 if(kind==='preset'){c.car.setup=preset(c.spec,c.setup,arg,c.track.id);invalidate();}
 if(kind==='save-setup'){
   const name=document.querySelector('#setup-name')?.value.trim().slice(0,40)||c.track.name;
   c.car.saved=[{name,track:c.track.name,created:new Date().toISOString(),setup:structuredClone(c.setup)},...c.car.saved.filter(entry=>entry.name!==name)].slice(0,12);
   toast('Сетап сохранён');
 }
 if(kind==='load-setup'){
   const entry=c.car.saved[Number(document.querySelector('#saved-setup')?.value??0)];
   if(entry){c.car.setup=structuredClone(entry.setup??entry);invalidate();toast('Сетап применён');}
 }
 if(kind==='practice')practice(state,u);
 if(kind==='qualify')qualify(state,u);
 if(kind==='start'){if(startRace(state,u)){state.screen='race';paused=false;acc=0;renderedTick=-1;gameplay(true);if(state.sound)updateEngine(state.race,true);}}
 if(kind==='facility'){let cost=state.facilities[arg]*1500;if(!state.construction&&state.facilities[arg]<3&&changeMoney(state,-cost,'Развитие базы'))state.construction={id:arg,remaining:1};}
 if(kind==='research'&&!state.project&&changeMoney(state,-1200,'Исследование'))state.project={id:arg,remaining:2};
 if(kind==='sponsor'&&!signSponsor(state,arg))toast('Предложение недоступно');
 if(kind==='mode')setCommand(state.race,'player','mode',arg);
 if(kind==='pit'&&!setCommand(state.race,'player','pit',arg))toast('Пит-стоп недоступен');
 if(kind==='cancel-pit')setCommand(state.race,'player','cancel-pit');

 if(kind==='pause'){paused=!paused;gameplay(!paused);if(paused)muteEngine();else if(state.sound)updateEngine(state.race,true);}
 if(kind==='speed')speed=Number(arg);
 if(kind==='fast'){runRace(state.race,20000);}
 if(state.race?.finished){dispose3d();muteEngine();gameplay(false);finish(state);selectedResult=0;paused=false;}
 save(state);render();
}
app.addEventListener('submit',e=>{
 if(e.target.id==='team-form'){e.preventDefault();act('create');}
});
app.addEventListener('input',e=>{
 if(e.target.matches?.('input[type="range"][data-tune]')){
   const value=e.target.closest('label')?.querySelector('strong');
   if(value)value.textContent=Number(e.target.value).toFixed(e.target.dataset.tune==='finalDrive'?2:1);
 }
});
app.addEventListener('click',e=>{const b=e.target.closest('[data-action]');if(b&&!b.disabled){if(b.dataset.action==='create')e.preventDefault?.();act(b.dataset.action);}});
app.addEventListener('change',e=>{
 if(!state)return;
 if(e.target.id==='event-car'||e.target.id==='event-track'){updateEventPreview();return;}
 if(e.target.id==='result-picker'){selectedResult=Number(e.target.value);results();document.querySelector('#result-picker')?.focus({preventScroll:true});return;}
 if(e.target.id==='section-picker'){go(e.target.value);return;}
 if(e.target.dataset.tune){
  const c=context(state,u),id=e.target.dataset.tune,n=Number(e.target.value);
  const specDef=parameterSchema(c.spec).find(x=>x.key===id);
  if(specDef&&Number.isFinite(n)){c.setup.values[id]=Math.max(specDef.min,Math.min(specDef.max,n));invalidate();save(state);render();document.querySelector('[data-tune="'+id+'"]')?.focus({preventScroll:true});}
 }else if(e.target.id==='compound'){context(state,u).setup.compound=e.target.value;invalidate();save(state);render();document.querySelector('#compound')?.focus({preventScroll:true});}
});

document.addEventListener('visibilitychange',()=>{if(document.hidden&&state?.race){paused=true;muteEngine();gameplay(false);save(state);render();}});
let lastDrawAt=-Infinity,lastMapTick=-1;
function loop(now){
 const delta=Math.min(.25,(now-last)/1000||0);last=now;
 if(state?.race&&!paused&&!document.hidden){
  if(state.sound)updateEngine(state.race);
  acc+=delta*speed;let steps=0;while(acc>=.25&&steps<20&&!state.race.finished){runRace(state.race,1);acc-=.25;steps++;}
  if(state.race.finished){dispose3d();muteEngine();gameplay(false);finish(state);selectedResult=0;save(state);render();}
  else if(state.race.tick%16===0&&state.race.tick!==renderedTick){renderedTick=state.race.tick;save(state);raceScreen();}else if(view==='map' ? state.race.tick!==lastMapTick : now-lastDrawAt>=1000/30){
    renderRaceView(state.race);
    lastDrawAt=now;
    lastMapTick=state.race.tick;
  }
 }
 requestAnimationFrame(loop);
}
render();initSDK(()=>{paused=true;muteEngine();gameplay(false);if(state?.race){save(state);render();}},()=>{});requestAnimationFrame(loop);
