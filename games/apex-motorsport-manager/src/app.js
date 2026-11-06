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
const time=n=>n==null?'—':Math.floor(n/60)+':'+(n%60).toFixed(2).padStart(5,'0');
const btn=(label,action,extra='',disabled=false)=>'<button class="btn '+extra+'" data-action="'+action+'" '+(disabled?'disabled':'')+'>'+label+'</button>';
const row=(title,sub,action='')=>'<div class="row"><div class="meta"><strong>'+title+'</strong><small>'+sub+'</small></div>'+action+'</div>';
const notice=(msg,error=false)=>'<div class="notice '+(error?'error':'')+'">'+msg+'</div>';
const weatherLabel={dry:'Сухо',rain:'Дождь',showers:'Дождь по ходу сессии'};
const nav=[['championship','Чемпионат'],['events','Режимы'],['hq','Штаб'],['garage','Гараж'],['staff','Команда'],['weekend','Уик-энд'],['development','База'],['finance','Финансы'],['results','Результаты']];
function toast(message){let el=document.createElement('div');el.className='toast';el.textContent=message;document.body.append(el);setTimeout(()=>el.remove(),3500);}
function go(screen){dispose3d();garageView=false;state.screen=screen;save(state);render();}
function startScreen(){app.innerHTML='<main class="welcome"><section class="card"><div class="welcome-brand"><img class="welcome-universe-logo" src="assets/brand/apex-universe-logo.png" alt="APEX Universe"><img class="welcome-product-logo" src="assets/brand/apex-motorsport-manager-logo.png" alt="APEX Motorsport Manager"></div><div class="eyebrow">СТРАТЕГИЯ / ГОНОЧНАЯ СЕРИЯ</div><h1>Управляй командой.<br>Создавай победы.</h1><p>Гонщики, машины и решения, которые меняют ход гонки. Начни с Aurora S1 и проведи команду через первый сезон Rookie Cup.</p><div class="form"><label class="field">НАЗВАНИЕ КОМАНДЫ<input id="team-name" maxlength="28" value="APEX Racing"></label><label class="field">ЦВЕТ КОМАНДЫ<input id="team-color" type="color" value="#84936f"></label><label class="field">СЛОЖНОСТЬ<select id="difficulty"><option value="rookie">Новичок</option><option value="standard" selected>Обычная</option><option value="expert">Профессионал</option></select></label>'+btn('Создать команду →','create','primary')+'</div><p class="muted">Карьера сохраняется в этом браузере.</p></section></main>';}
function layout(title,subtitle,body){
 const links=(state.race?[]:careerSnapshot?nav.filter(([id])=>id!=='events'&&id!=='finance'):nav).map(([id,n])=>'<button data-action="go:'+id+'" class="'+(state.screen===id?'active':'')+'">'+n+'</button>').join('');
  app.innerHTML='<div class="shell"><aside class="side"><div class="brand"><img class="brand-logo" src="assets/brand/apex-motorsport-manager-logo.png" alt="APEX Motorsport Manager"></div><nav class="nav">'+links+'</nav><div class="side-footer">СЕЗОН '+state.team.season+' / '+esc(currentSeries(state).name)+'<br><span>ЧАСТЬ APEX UNIVERSE</span></div></aside><main class="main"><header class="top"><div><div class="eyebrow">Команда / штаб</div><div class="top-title">'+esc(state.team.name)+'</div></div><div class="balance">'+fmt(state.team.credits)+' <small>CR</small></div></header><div class="screen-title"><div class="eyebrow">APEX MOTORSPORT MANAGER</div><h1>'+title+'</h1><p>'+subtitle+'</p></div>'+(careerSnapshot&&!state.race?'<div class="actions">'+btn('Вернуться в карьеру','career')+'</div>':'')+body+'</main></div>';
}
function dashboard(){
 const c=context(state,u),w=state.personnel.reduce((n,p)=>n+p.wage,0);
 layout('Пора на трассу','Твои решения определяют темп команды и её будущее.',
 '<section class="hero"><div><div class="eyebrow">Следующее событие / '+esc(c.championship.name)+'</div><h2>'+esc(c.track.name)+'</h2><p>Этап '+(state.team.round+1)+' из '+c.championship.rounds+' · '+c.laps+' кр. · '+weatherLabel[c.forecast]+'</p><div class="actions">'+btn('Подготовить этап →','go:weekend','primary')+btn('Открыть гараж','go:garage')+'</div></div><div><span class="pill">СЕЗОН '+state.team.season+'</span><p>Автомобиль<br><strong>'+esc(c.spec.name)+'</strong></p><p>Пилот<br><strong>'+esc(c.driver?.name||'Не назначен')+'</strong></p></div></section>'+
 '<div class="grid"><article class="card"><span class="eyebrow">Чемпионат</span><div class="value">'+state.team.points+'</div><p>очков в текущем сезоне</p></article><article class="card"><span class="eyebrow">Репутация</span><div class="value">'+state.team.reputation+'</div><p>Спортивные результаты привлекают внимание.</p></article><article class="card"><span class="eyebrow">Расходы на этап</span><div class="value">'+fmt(w)+' CR</div><p>Зарплаты после гонки</p></article></div>'+
 '<section class="section"><h2>Рекомендация директора</h2>'+notice(state.grid?'Квалификация завершена. Выбери стратегию и запусти гонку.':state.practice?'Тренировка проведена. Проверь рекомендации инженера и отправляй пилота на квалификацию.':'Начни с гаража и команды, затем проведи тренировку перед квалификацией.')+'</section>');
}
function garage(){
 const previousCanvas=garageView?document.querySelector('#garage-canvas'):null;
 const c=context(state,u),car=c.car,avail=state.garage.map(g=>{let x=u.cars.find(s=>s.id===g.specId);return row(esc(x.name),g.id===state.activeCar?'Активная машина':'Состояние '+Math.round(g.condition)+'%',btn('Выбрать','car:'+g.id,'',g.id===state.activeCar)+(state.garage.length>1&&g.id!==state.activeCar?btn('Продать','sell:'+g.id):''));}).join('');
 const catalog=u.cars.map(x=>row(esc(x.name),esc(x.klass)+' · '+fmt(x.price)+' CR · '+Math.round(x.phys.top*3.6)+' км/ч',btn('Купить','buy:'+x.id,'',x.price===0||state.team.credits<x.price))).join('');
 const f=forecast(c.spec,car.setup),hw=hardware(c.spec);
 layout('Гараж','Выбирай автомобиль и готовь его к следующему этапу.',
 '<div class="grid two"><section class="card">'+(garageView?'<canvas class="track" id="garage-canvas" aria-label="Модель автомобиля"></canvas><div class="actions">'+btn('↶','rotate:left')+btn('↷','rotate:right')+btn('−','zoom:out')+btn('+','zoom:in')+btn('Закрыть просмотр','garage-view')+'</div>':btn('Осмотреть машину в 3D','garage-view'))+'<div class="eyebrow">'+esc(c.spec.klass)+'</div><h2>'+esc(c.spec.name)+'</h2><p>'+esc(c.spec.blurb)+'</p><div class="statrow"><div class="stat">'+hw.drive+' · '+hw.gears+' передач</div><div class="stat">'+f.mass+' кг</div><div class="stat">≈ '+Math.round(f.topKmh)+' км/ч</div><div class="stat">Состояние '+Math.round(car.condition)+'%</div></div><div class="actions">'+btn('Тюнинг →','go:tuning','primary')+btn('Двигатель +4% · 1 500 CR','upgrade','',!!car.engine||state.team.credits<1500)+btn('Обслужить · '+Math.max(120,300-(state.facilities.workshop-1)*60)+' CR','service','',car.condition>99||state.team.credits<Math.max(120,300-(state.facilities.workshop-1)*60))+'</div></section><section class="card"><h3>Автомобили команды</h3>'+avail+'<p class="muted">Мест в гараже: '+state.garage.length+' / '+(state.facilities.garage+1)+'</p></section></div><section class="section card"><h2>Каталог APEX</h2><p>Заводские машины из APEX Grand Prix. Допуск зависит от серии. Регламент доступен в разделе «Чемпионат».</p>'+catalog+'</section>');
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
 layout('Инженерный центр','Единый сетап влияет на тягу на колёсах, сопротивление и поведение на трассе.',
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
   '<article class="contract"><h3>'+esc(candidate.name)+'</h3><p>'+candidate.role+' · навык '+candidate.skill+' · подписание '+candidate.cost+' CR</p>'+
   '<div class="contract-fields"><label class="field">Зарплата за этап<input id="wage-'+candidate.id+'" type="number" value="'+candidate.wage+'" min="1" max="'+candidate.wage*2+'"></label>'+
   '<label class="field">Срок<select id="term-'+candidate.id+'"><option value="3">3 этапа</option><option value="6" selected>6 этапов</option><option value="9">9 этапов</option></select></label></div>'+
   btn('Предложить контракт','hire:'+candidate.id,'',state.team.credits<candidate.cost)+'</article>').join('')||'<p>Все кандидаты в составе.</p>';
 layout('Команда','Пилот влияет на темп и ошибки, механик — на время пит-стопа.',
 '<div class="grid two"><section class="card"><h2>Наш состав</h2>'+list+'</section><section class="card"><h2>Рынок персонала</h2>'+market+'</section></div>');
}
function weekend(){
 const c=context(state,u),problems=inspect(c);
 let report=problems.length?notice(problems.map(esc).join('<br>'),true):notice('Техническая инспекция пройдена. '+esc(c.spec.name)+' допущена в '+esc(c.championship.name)+'.');
 let pr=state.practice?'<p><strong>Лучший круг '+time(state.practice.time)+'</strong><br>'+esc(state.practice.feedback)+'</p>':'<p>Тест использует ту же модель трассы и автомобиля, что и гонка.</p>';
 let grid=state.grid?state.grid.map((p,i)=>row((i+1)+'. '+esc(p.name),time(p.time))).join(''):'<p>Лучшие круги определят стартовую решётку.</p>';
 layout('Гоночный уик-энд',esc(c.track.name)+' · '+c.laps+' кр. · '+esc(c.championship.name)+' · '+weatherLabel[c.forecast],report+
 '<div class="grid two"><section class="card"><span class="eyebrow">01 / ПРАКТИКА</span><h2>Собери данные</h2>'+pr+btn('Провести тренировку','practice','',!!problems.length)+'</section><section class="card"><span class="eyebrow">02 / КВАЛИФИКАЦИЯ</span><h2>Стартовая решётка</h2>'+grid+'<div class="actions">'+btn('Провести квалификацию','qualify','',!!problems.length||state.exhibition?.kind==='test')+btn('На старт →','start','primary',!state.grid||!!problems.length||state.exhibition?.kind==='test')+'</div></section></div>');
}
function development(){
 const f=state.facilities;
 const facilities=[['garage','Гараж','Ещё одно место для автомобиля'],['workshop','Мастерская','Снижает стоимость обслуживания'],['simulator','Симулятор','Повышает подготовку пилота']];
 let html=facilities.map(([id,n,d])=>row(n+' · ур. '+f[id],d,btn('Улучшить · '+fmt(f[id]*1500),'facility:'+id,'',f[id]>=3||!!state.construction||state.team.credits<f[id]*1500))).join('');
 let research=['engine','reliability'].map(id=>row(id==='engine'?'Силовая установка':'Надёжность','Уровень '+state.research[id]+' · 2 этапа · '+(id==='engine'?'+2,5% тяги':'−12% износа машины'),btn('Исследовать · 1 200','research:'+id,'',!!state.project||state.research[id]>=3||state.team.credits<1200))).join('');
 layout('Развитие базы','Инвестиции помогают команде готовиться к следующим этапам.','<div class="grid two"><section class="card"><h2>Сооружения</h2>'+html+(state.construction?'<p>Строительство завершится через '+state.construction.remaining+' этап(а).</p>':'')+'</section><section class="card"><h2>Исследования</h2>'+research+'<p>'+(state.project?'В работе: '+esc(state.project.id)+' · осталось этапов '+state.project.remaining:'Исследовательский отдел свободен.')+'</p></section></div>');
}
function finance(){
 let ledger=state.ledger.map(x=>row(esc(x.label),(x.amount>=0?'+':'')+fmt(x.amount)+' CR')).join('')||'<p>Операций пока нет.</p>';
 const sponsor=state.sponsor?
   notice(esc(state.sponsor.name)+' · '+state.sponsor.pay+' CR за этап · '+state.sponsor.bonus+' CR за топ-'+(state.sponsor.goal??3)+(state.sponsor.remaining!=null?' · этапов осталось '+state.sponsor.remaining:'')):
   sponsors.map(entry=>row(esc(entry.name),entry.pay+' CR за этап · '+entry.bonus+' CR за топ-'+entry.goal+' · '+entry.length+' этапов · репутация '+entry.rep,btn('Подписать','sponsor:'+entry.id,'',state.team.reputation<entry.rep))).join('');

 layout('Финансы и спонсоры','Планируй зарплаты и инвестиции между этапами.','<div class="grid two"><section class="card"><span class="eyebrow">Баланс команды</span><div class="value">'+fmt(state.team.credits)+' CR</div><p>Зарплаты за этап: '+fmt(state.personnel.reduce((n,p)=>n+p.wage,0))+' CR</p><h3>Спонсор</h3>'+sponsor+'</section><section class="card"><h2>История операций</h2>'+ledger+'</section></div><section class="section card"><h2>Облако Яндекс Игр</h2><p>Ручное сохранение или загрузка карьеры после авторизации.</p><div class="actions">'+btn('Сохранить в облако','cloud-save')+btn('Загрузить из облака','cloud-load')+'</div></section>');
}
function events(){
 const tracks=u.tracks.map(track=>'<option value="'+track.id+'">'+esc(track.name)+'</option>').join('');
 const models=u.cars.map(car=>'<option value="'+car.id+'">'+esc(car.name)+'</option>').join('');
 layout('Режимы APEX','Выставочный этап, отдельный сезон и свободные тесты используют ту же симуляцию. Карьерный бюджет хранится отдельно.',
 '<section class="card form"><label class="field">Автомобиль<select id="event-car">'+models+'</select></label><label class="field">Трасса<select id="event-track">'+tracks+'</select></label><div class="actions">'+btn('Быстрая гонка','event:quick','primary')+btn('Отдельный сезон','event:season')+btn('Свободные тесты','event:test')+'</div></section>');
}
function championship(){
 const current=currentSeries(state);
 const table=seasonTable(state).map((team,index)=>row((index+1)+'. '+esc(team.name),team.points+' очков · '+team.wins+' побед')).join('')||'<p>Очки появятся после первого финиша.</p>';
 const calendarStart=Math.max(0,u.tracks.findIndex(track=>track.id===state.exhibition?.track));
 const calendar=Array.from({length:current.rounds},(_,index)=>row('Этап '+(index+1)+' · '+esc(u.tracks[(calendarStart+index)%u.tracks.length].name),index<state.team.round?'Пройден':index===state.team.round?'Ближайший':'Предстоящий')).join('');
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
 const points=laps.map((lap,index)=>(18+index*284/Math.max(1,laps.length-1))+','+(90-70*(lap.time-min)/Math.max(.01,max-min))).join(' ');
 return '<section class="section card"><h2>Телеметрия кругов</h2><p>Время круга · от '+time(min)+' до '+time(max)+' · пит-стопов '+result.pitCount+'</p><svg class="lap-chart" viewBox="0 0 320 110" role="img" aria-label="График времени по кругам"><path d="M18 16V93H304" fill="none" stroke="#536e67"/><polyline points="'+points+'" fill="none" stroke="#d3ee87" stroke-width="2.5"/></svg>'+
 laps.map(lap=>row('Круг '+lap.lap+' · '+time(lap.time),'Ресурс шин '+Math.round(100-lap.wear)+'% · Топливо '+Math.round(lap.fuel)+'%')).join('')+'</section>';
}
function results(){
 const r=state.results[0];let content=r?'<div class="hero"><div><div class="eyebrow">Результат · '+esc(r.track)+'</div><h1>'+r.place+' место</h1><p>Призовые <strong>+'+fmt(r.prize)+' CR</strong> · очки <strong>+'+r.points+'</strong></p><p>Спонсор +'+r.sponsor+' CR · зарплаты −'+r.wages+' CR</p>'+btn('К следующему этапу →','next','primary')+'</div></div><section class="section card"><h2>Финишный протокол</h2>'+r.standings.map(x=>row(x.position+'. '+esc(x.name),'Лучший круг '+time(x.best)+' · финиш '+time(x.time))).join('')+'</section>':'<div class="card"><p>Здесь появятся результаты первой гонки.</p>'+btn('Подготовить этап','go:weekend','primary')+'</div>';
 layout('Результаты','История выступлений команды.',content+(r?lapReport(r):''));
}
function raceScreen(){
 const previousCanvas=document.querySelector('#race-map');
 const race=state.race,p=race.participants.find(x=>x.player);
 const ranking=[...race.participants].sort((a,b)=>a.position-b.position).map(x=>row(x.position+'. '+esc(x.name)+(x.player?' · ВЫ':x.driverName?' · '+esc(x.driverName):''),(x.pit?(({entry:'Въезд',service:'Обслуживание',exit:'Выезд'}[x.pit.phase]??'Пит-стоп')+' · '+Math.ceil(x.pit.remaining)+' с'):Math.round(x.speed*3.6)+' км/ч')+' · '+esc(x.tyre)+' '+Math.round(100-x.wear)+'%')).join('');
 layout('Гоночный центр','Управляй темпом и вызывай пилота в боксы. Симуляция продолжается с последней сохранённой точки.',
 ((race.strategistSkill??0)>=70?'<p class="strategy-note">'+esc(strategyAdvice(race,p))+'</p>':'')+
 '<div class="race-head"><div class="statrow"><div class="stat">ВЛАЖНОСТЬ <strong>'+Math.round((race.wetness??0)*100)+'%</strong></div><div class="stat">КРУГ <strong>'+Math.min(race.laps,Math.floor(Math.max(0,p.distance)/race.track.length)+1)+' / '+race.laps+'</strong></div><div class="stat">ПОЗИЦИЯ <strong>'+p.position+' / '+race.participants.length+'</strong></div><div class="stat">ТОПЛИВО <strong>'+Math.round(p.fuel)+'%</strong></div><div class="stat">ШИНЫ <strong>'+Math.round(100-p.wear)+'%</strong></div></div></div><div class="grid two"><section class="card"><canvas class="track" id="race-map"></canvas><div class="actions">'+btn(view==='map'?'3D обзор':'Тактическая карта','view')+(view==='3d'?btn('Камера · '+({follow:'Команда',leader:'Лидер',overhead:'Сверху'}[raceCamera]),'camera'):'')+btn(state.sound?'Звук вкл.':'Звук выкл.','sound')+btn(paused?'Продолжить':'Пауза','pause')+btn('×1','speed:1',speed===1?'primary':'')+btn('×4','speed:4',speed===4?'primary':'')+btn('До финиша','fast')+'</div><h3 class="section">Команды пилоту</h3><div class="actions">'+btn('Экономить','mode:save',p.mode==='save'?'primary':'',p.finish!==null)+btn('Обычный','mode:normal',p.mode==='normal'?'primary':'',p.finish!==null)+btn('Атаковать','mode:push',p.mode==='push'?'primary':'',p.finish!==null)+(p.pitRequested?btn('Отменить пит · '+p.targetTyre,'cancel-pit'):
 ['hard','sport','wet',...(race.softAllowed?['soft']:[])].map(tyre=>btn('Пит · '+tyre,'pit:'+tyre,'',!!p.pit||p.finish!==null||p.distance>=(race.laps-1)*race.track.length)).join(''))+'</div></section><section class="card"><h2>Позиции</h2><div class="rank">'+ranking+'</div><p>'+race.log.slice(0,3).map(esc).join('<br>')+'</p></section></div>');
 if(previousCanvas&&view==='3d')document.querySelector('#race-map').replaceWith(previousCanvas);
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
 const point=p=>[30+(p[0]-minx)*scale,25+(p[1]-miny)*scale];
 ctx.strokeStyle='#657a77';ctx.lineWidth=8;ctx.lineJoin='round';ctx.beginPath();pts.forEach((p,i)=>{const [x,y]=point(p);i?ctx.lineTo(x,y):ctx.moveTo(x,y)});ctx.closePath();ctx.stroke();
 ctx.strokeStyle='#c5d6ca';ctx.lineWidth=2;ctx.stroke();
 for(const car of race.participants){
  const d=((car.distance%race.track.length)+race.track.length)%race.track.length,idx=Math.max(0,race.track.segments.findLastIndex(s=>s.start<=d)),seg=race.track.segments[idx],a=pts[idx],b=pts[(idx+1)%pts.length],t=(d-seg.start)/seg.length,[x,y]=point([a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t]);
  ctx.beginPath();ctx.fillStyle=car.player?(race.teamColor??'#d6f183'):'#49b4b1';ctx.arc(x,y,car.player?7:5,0,Math.PI*2);ctx.fill();ctx.fillStyle='#061311';ctx.font='bold 8px Arial';ctx.textAlign='center';ctx.fillText(String(car.position),x,y+3);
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
  toast(hire(state,arg,{wage,rounds})?'Контракт подписан':'Предложение отклонено. Проверьте зарплату, срок и бюджет.');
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
 if(state.race?.finished){dispose3d();muteEngine();gameplay(false);finish(state);paused=false;}
 save(state);render();
}
app.addEventListener('click',e=>{const b=e.target.closest('[data-action]');if(b&&!b.disabled)act(b.dataset.action);});
app.addEventListener('change',e=>{
 if(!state)return;
 if(e.target.dataset.tune){
  const c=context(state,u),id=e.target.dataset.tune,n=Number(e.target.value);
  const specDef=parameterSchema(c.spec).find(x=>x.key===id);
  if(specDef&&Number.isFinite(n)){c.setup.values[id]=Math.max(specDef.min,Math.min(specDef.max,n));invalidate();save(state);render();}
 }else if(e.target.id==='compound'){context(state,u).setup.compound=e.target.value;invalidate();save(state);render();}
});

document.addEventListener('visibilitychange',()=>{if(document.hidden&&state?.race){paused=true;muteEngine();gameplay(false);save(state);render();}});
function loop(now){
 const delta=Math.min(.25,(now-last)/1000||0);last=now;
 if(state?.race&&!paused&&!document.hidden){
  if(state.sound)updateEngine(state.race);
  acc+=delta*speed;let steps=0;while(acc>=.25&&steps<20&&!state.race.finished){runRace(state.race,1);acc-=.25;steps++;}
  if(state.race.finished){dispose3d();muteEngine();gameplay(false);finish(state);save(state);render();}
  else if(state.race.tick%16===0&&state.race.tick!==renderedTick){renderedTick=state.race.tick;save(state);raceScreen();}else renderRaceView(state.race);
 }
 requestAnimationFrame(loop);
}
render();initSDK(()=>{paused=true;muteEngine();gameplay(false);if(state?.race){save(state);render();}},()=>{});requestAnimationFrame(loop);
