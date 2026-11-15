import {confirmAction,notify} from './ui.js';
import {trackById} from './track.js';
import {specById,buildCarModel} from './cars.js';
import {tuneCarSpec,saveCareer,CAREER_EVENTS,LEAGUES} from './career.js';
import {clone,hardware,factorySetup,parameterSchema,validateSetup,preset,forecast,drivetrain,speedAt,engineer,encodeSetup,decodeSetup,SECTIONS,COMPOUNDS} from './tuning.js';
import {inspect,eventRegulation,qualifyingGrid,setupFingerprint} from './motorsport.js';
import {inspectLeagueEntry} from './leagues.js';
import {EngineeringLab} from './engineering-lab.js';
import {componentPurchaseStatus,purchaseComponent} from './engineering-market.js';
import {renderEngineeringOverview,renderComponentCatalog,renderChassisLinks,constructionLabel} from './engineering-ui.js';
import {COMPONENT_CATEGORIES,engineeringProfile} from './engineering.js';
import {practiceFocus,selectPracticePrevious} from './practice-engineering.js';
import {renderPracticeReport} from './practice-report.js';
import {loadPracticeHistory,savePracticeHistory} from './practice-history.js';
import {PracticeHud} from './practice-hud.js';
const MAIN_SECTIONS=[['overview','Обзор'],['engine','Двигатель'],['gearing','Трансмиссия'],['suspension','Подвеска'],['chassis','Ходовая часть'],['dyno','Стенд'],['inspection','Техдопуск'],['saved','Сохранённые настройки']];
const EXTRA_SECTIONS=[['quick','Быстрая настройка'],['diff','Дифференциал'],['tyres','Шины'],['brakes','Тормоза'],['aero','Аэродинамика'],['telemetry','Телеметрия заездов']];
const ALL_SECTIONS=[...MAIN_SECTIONS,...EXTRA_SECTIONS];
const ASSEMBLY_SECTIONS=['engine','gearing','suspension','chassis','dyno','diff','tyres','brakes','aero'];
const esc=x=>String(x).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const time=x=>x?`${Math.floor(x/60000)}:${(x/1000%60).toFixed(3).padStart(6,'0')}`:'Нет действительного круга';
const fixed=x=>Number(x.toFixed(3));
const PART_LABELS={engine:'Силовой блок',tyres:'Шинный пакет',brakes:'Тормоза',aero:'Аэропакет'};
const lockedKeys=k=>!['brakeBias','brakeForce','pressureF','pressureR','tc'].includes(k);
export function parcSignature(car,track,setup){const s=clone(setup);for(const k of Object.keys(s.values))if(!lockedKeys(k))delete s.values[k];return setupFingerprint(car,track,s);}
export function activeSetup(profile,spec) {return validateSetup(spec,profile.workshop?.[spec.id]?.active,profile.upgrades?.[spec.id]||{}).setup;}
export class Workshop {
  constructor(menu){
    this.menu=menu;this.section='overview';this.mode='simple';this.undo=[];this.redo=[];this.tests=loadPracticeHistory();this.grid=null;this.lock=null;
    this.root=document.createElement('section');this.root.id='screen-workshop';this.root.className='screen panel-screen hidden';document.body.append(this.root);menu.screens.workshop=this.root;
    this.hub=document.createElement('section');this.hub.id='screen-competition';this.hub.className='screen panel-screen hidden';document.body.append(this.hub);menu.screens.competition=this.hub;
    for(const el of [this.root,this.hub]){el.addEventListener('click',e=>{const b=e.target.closest('[data-ws]');if(b&&!b.disabled){e.preventDefault();this.action(b.dataset.ws,b);}});}
    this.root.addEventListener('input',e=>{const key=e.target.dataset.key;if(!key)return;const val=Number(e.target.value);this.root.querySelectorAll(`input[data-key="${key}"]`).forEach(el=>{if(el!==e.target)el.value=val;});if(e.target.value!=='')this.previewEdit(key,val);});
    this.root.addEventListener('change',e=>{const key=e.target.dataset.key;if(key){if(e.target.value===''){e.target.value=this.draft.values[key];return;}const s=clone(this.draft);s.values[key]=Number(e.target.value);this.commit(s);}else if(e.target.id==='ws-compound'){const s=clone(this.draft);s.compound=e.target.value;this.commit(s);}else if(e.target.dataset.part){const s=clone(this.draft);s.installed[e.target.dataset.part]=Number(e.target.value);this.commit(s);}else if(e.target.id==='ws-inspection-event'){this.inspectionEventId=e.target.value;this.render();}});
    this.sessionBanner=document.createElement('section');
    this.sessionBanner.id='engineering-session';
    this.sessionBanner.hidden=true;
    this.sessionBanner.setAttribute('aria-label','Инженерная сессия');
    this.practiceHud=new PracticeHud(this.sessionBanner,()=>menu.race?.endEngineeringSession());
    document.body.append(this.sessionBanner);
    this.root.addEventListener('change',event=>{if(event.target.id==='practice-record'){this.practiceRecordId=event.target.value;this.render();}});
    this.timer=setInterval(()=>this.syncSessionBanner(),250);
  }
  syncSessionBanner(){
    const {race,sessionKind,current}=this.menu;
    this.sessionBanner.hidden=!sessionKind || current!=='race';
    if(this.sessionBanner.hidden)return;
    const remaining=Math.max(0,Math.ceil((race.settings.sessionSeconds||180)-race.raceClock));
    const player=race.player;
    if(player)this.practiceHud.update({spec:specById(player.spec.id),record:race.telemetry,player,remaining,kind:sessionKind,
      detail:(player.lapInvalid?'Круг аннулирован · ':'')+'Круги: '+(player.lapsDone||0)+' / '+(race.settings.sessionAttempts||2)});
  }
  open(carId=this.menu.viewed.id,section='overview'){
    const m=this.menu;if(!m.career.ownedCars.includes(carId))return;
    this.spec=specById(carId);this.draft=activeSetup(m.career,this.spec);clearTimeout(this.editTimer);this.baseline=clone(this.draft);this.undo=[];this.redo=[];this.section=section;
    this.editKey=null;this.message='';this.comparison=null;this.motionKey=null;this.root.scrollTop=0;m.show('workshop');this.render();this.root.scrollTop=0;
    const heading=this.root.querySelector('h2');if(heading){heading.tabIndex=-1;heading.focus({preventScroll:true});}
  }
  trackId(){return CAREER_EVENTS.find(x=>x.id===this.menu.activeCareerEventId)?.trackId||this.menu.s.trackId;}
  rule(){return eventRegulation(CAREER_EVENTS.find(x=>x.id===this.menu.activeCareerEventId));}
  entry(){const c=this.menu.career;c.workshop??={};return c.workshop[this.spec.id]??={active:clone(this.draft),saved:[]};}
  tuned(){return tuneCarSpec(this.spec,this.draft.installed);}
  applyBenchSetup(next){
    const before=clone(this.draft),allowed=['ecu','fanDuty','coolingDuct'];
    const checked=validateSetup(this.spec,next,this.menu.career.upgrades[this.spec.id]);
    const unchangedHardware=JSON.stringify(checked.setup.components)===JSON.stringify(before.components)&&JSON.stringify(checked.setup.installed)===JSON.stringify(before.installed)&&checked.setup.compound===before.compound;
    const changed=Object.keys(checked.setup.values).filter(key=>checked.setup.values[key]!==before.values[key]);
    let reason=checked.errors.join('. ');
    if(!unchangedHardware||changed.some(key=>!allowed.includes(key)))reason='Останови испытание, чтобы заменить детали или изменить механику машины.';
    if(this.lock&&this.spec.id===this.lock.car&&parcSignature(this.spec.id,this.lock.track,checked.setup)!==this.lock.signature)reason='После квалификации эти настройки заблокированы. Сначала отмени квалификацию.';
    if(reason){this.message=reason;const status=this.root.querySelector('#ws-live-status');if(status)status.textContent=reason;return false;}
    if(!changed.length)return true;
    const stored=this.menu.career.workshop?.[this.spec.id],savedEntry=stored?clone(stored):null;
    this.draft=checked.setup;
    if(!this.persist()){
      this.draft=before;if(savedEntry)this.menu.career.workshop[this.spec.id]=savedEntry;else if(this.menu.career.workshop)delete this.menu.career.workshop[this.spec.id];
      const status=this.root.querySelector('#ws-live-status');if(status)status.textContent=this.message;return false;
    }
    this.undo.push(before);if(this.undo.length>60)this.undo.shift();this.redo=[];this.message='';
    const status=this.root.querySelector('#ws-live-status');if(status)status.textContent='Настройки применены. Испытание продолжается.';
    for(const input of this.root.querySelectorAll('input[data-key]'))if(allowed.includes(input.dataset.key))input.value=this.draft.values[input.dataset.key];
    const f=forecast(this.tuned(),this.draft),values=[`${(f.powerKw/.73549875).toFixed(0)} л.с. · ${f.powerKw.toFixed(1)} кВт`,`${Math.round(f.mass)} кг`,`${f.powerWeight.toFixed(0)} кВт/т`];
    this.root.querySelectorAll('.engineering-summary b').forEach((node,i)=>{node.textContent=values[i];});
    const undo=this.root.querySelector('[data-ws=undo]');if(undo)undo.disabled=false;
    return true;
  }
  commit(s){
    const checked=validateSetup(this.spec,s,this.menu.career.upgrades[this.spec.id]);
    if(checked.errors.length){this.message=checked.errors.join('. ');this.render();return;}
    if(this.lock&&this.spec.id===this.lock.car&&parcSignature(this.spec.id,this.lock.track,checked.setup)!==this.lock.signature){this.message='Закрытый парк: двигатель, трансмиссия, дифференциал, подвеска, состав и аэродинамика заблокированы. Можно отменить квалификацию.';this.render();return;}
    if(JSON.stringify(checked.setup)===JSON.stringify(this.draft)){this.editKey=null;this.render();return;}
    this.undo.push(clone(this.draft));if(this.undo.length>60)this.undo.shift();this.redo=[];this.draft=checked.setup;this.message='';this.persist();this.render();
  }
  previewEdit(key,val){
    const s=clone(this.draft);s.values[key]=val;
    const checked=validateSetup(this.spec,s,this.menu.career.upgrades[this.spec.id]);
    if(checked.errors.length){this.root.querySelector('#ws-live-status').textContent=checked.errors.join('. ');return;}
    if(this.lock&&this.spec.id===this.lock.car&&lockedKeys(key))return;
    if(this.editKey!==key){this.undo.push(clone(this.draft));if(this.undo.length>60)this.undo.shift();this.redo=[];this.editKey=key;}
    this.draft=checked.setup;
    this.root.querySelector('#ws-live-status').textContent='';
    clearTimeout(this.editTimer);this.editTimer=setTimeout(()=>{this.persist();const side=this.root.querySelector('.ws-side');if(side)side.outerHTML=this.side();const plot=this.root.querySelector('#ws-gear-plot');if(plot)plot.innerHTML=this.graph();const undo=this.root.querySelector('[data-ws="undo"]');if(undo)undo.disabled=false;},100);
  }
  side(){const f=forecast(this.tuned(),this.draft),bf=forecast(tuneCarSpec(this.spec,this.baseline.installed),this.baseline);return `<aside class="ws-side"><p class="screen-kicker">Расчётный прогноз</p><h3>${f.topKmh.toFixed(0)} <small>км/ч</small></h3><p>Исходный: ${bf.topKmh.toFixed(0)} км/ч</p><dl><dt>Мощность</dt><dd>${(f.powerKw/.73549875).toFixed(0)} л.с. · ${f.powerKw.toFixed(1)} кВт</dd><dt>Масса</dt><dd>${f.mass} кг</dd><dt>Мощность / масса</dt><dd>${f.powerWeight.toFixed(0)} кВт/т</dd></dl><p class="ws-muted">Расчёт на ровной прямой: момент, передачи, качение и аэродинамика. Не измерение круга или разгона.</p><hr><p class="screen-kicker">Гоночный инженер</p>${engineer(this.tests.filter(x=>x.car===this.spec.id&&x.track===this.trackId()).at(-1),this.draft).map(x=>`<p>${esc(x)}</p>`).join('')}</aside>`;}
  persist(){const entry=this.entry(),previous=entry.active;entry.active=clone(this.draft);if(saveCareer(this.menu.career))return true;entry.active=previous;this.message='Не удалось сохранить настройки. Проверь свободное место и разрешение на сохранение данных в браузере.';return false;}
  suspendLab(){this.lab?.suspend();}
  sectionNav(){
    const button=([id,name],index)=>`<button data-ws="tab" data-tab="${id}" aria-current="${id===this.section?'page':'false'}"><small>${String(index+1).padStart(2,'0')}</small>${name}</button>`;
    return MAIN_SECTIONS.map(button).join('')+`<details class="ws-extra-nav" ${EXTRA_SECTIONS.some(([id])=>id===this.section)?'open':''}><summary>Ещё настройки</summary>${EXTRA_SECTIONS.map(button).join('')}</details>`;
  }
  async componentAction(button){
    this.lab?.pause();
    if(this.lock&&this.lock.car===this.spec.id){this.message='Закрытый парк: замена агрегатов заблокирована до отмены квалификации.';this.render();return;}
    const category=button.dataset.category,tier=Number(button.dataset.tier),profile=this.menu.career,carId=this.spec.id;
    const quote=componentPurchaseStatus(profile,this.spec.id,category,tier);
    if(!quote)return;
    if(!quote.owned){
      if(!quote.canBuy)return;
      const accepted=await confirmAction({title:'Заказать '+quote.name+'?',message:`${this.spec.name} · ${quote.price.toLocaleString('ru-RU')} CR. После заказа останется ${(profile.credits-quote.price).toLocaleString('ru-RU')} CR. Деталь будет установлена; техдопуск проверяется отдельно.`,accept:'Заказать и установить'});
      if(!accepted)return;
    }
    // Confirmation is asynchronous: re-check closed park, funds and ownership at action time.
    if(this.spec.id!==carId||this.lock&&this.lock.car===this.spec.id)return;
    const before={credits:profile.credits,upgrades:clone(profile.upgrades[this.spec.id]),draft:clone(this.draft),entry:profile.workshop[this.spec.id]?clone(profile.workshop[this.spec.id]):null};
    const current=componentPurchaseStatus(profile,this.spec.id,category,tier);
    if(!current?.owned&&!purchaseComponent(profile,this.spec.id,category,tier))return;
    const next=clone(this.draft);next.components[category]=tier;
    const checked=validateSetup(this.spec,next,profile.upgrades[this.spec.id]);
    this.draft=checked.setup;
    if(checked.errors.length||!this.persist()){
      profile.credits=before.credits;profile.upgrades[this.spec.id]=before.upgrades;this.draft=before.draft;
      if(before.entry)profile.workshop[this.spec.id]=before.entry;else delete profile.workshop[this.spec.id];
      this.message=checked.errors.join('. ')||'Заказ не сохранён. Деньги и установка восстановлены; проверь хранилище браузера.';
      this.render();return;
    }
    this.undo.push(before.draft);this.redo=[];this.message=quote.owned?'Деталь установлена бесплатно.':'Деталь получена и установлена.';
    this.menu.syncSummaries();this.render();
  }
  field(parameter) {
    const {key, label, unit, min, max, step, help} = parameter;
    const value = this.draft.values[key];
    const baseline = this.baseline.values[key];
    const locked = this.lock && this.spec.id === this.lock.car && lockedKeys(key);
    const disabled = locked ? 'disabled' : '';
    return `<div class="ws-param">
      <div>
        <label for="ws-${key}">${esc(label)} <small>${esc(unit)}</small></label>
        <button data-ws="reset-param" data-key="${key}" aria-label="Сбросить ${esc(label)}" ${disabled}>↺</button>
      </div>
      <div class="ws-input">
        <input type="range" aria-label="${esc(label)} ползунок" data-key="${key}" min="${min}" max="${max}" step="${step}" value="${value}" ${disabled}>
        <input id="ws-${key}" type="number" data-key="${key}" min="${min}" max="${max}" step="${step}" value="${fixed(value)}" ${disabled}>
      </div>
      <div class="ws-field-foot">
        ${this.mode==='simple'?`<p class="ws-plain-help">${esc(help)}</p>`:`<details><summary>Как это работает</summary><p>${esc(help)}</p></details>`}
        ${this.mode === 'pro' && Number.isFinite(baseline) ? `<small>Исх. ${fixed(baseline)}</small>` : ''}
      </div>
    </div>`;
  }
  graph() {
    const forecastNow = forecast(this.tuned(), this.draft);
    const original = drivetrain(tuneCarSpec(this.spec, this.baseline.installed), this.baseline);
    const model = forecastNow.model;
    const originalSpeeds = original.ratios.map((_, i) => speedAt(original, original.redline, i + 1) * 3.6);
    const maxSpeed = Math.ceil(Math.max(320, ...originalSpeeds, ...forecastNow.gears.map(gear => gear.max)) / 50) * 50;
    const maxRpm = Math.max(original.redline, model.redline);
    const width = 600, height = 200, top = 10;
    const speedX = kmh => kmh / maxSpeed * width;
    const rpmY = rpm => height - rpm / maxRpm * (height - top);
    const colors = ['#b5283e', '#287c75', '#35699e', '#8154a1', '#99671d', '#bf566c', '#536a7d'];
    const gearLine = (box, index, baseline) => {
      const x = speedX(speedAt(box, box.redline, index + 1) * 3.6);
      return `<path d="M0 ${height}L${x} ${rpmY(box.redline)}" class="ws-gear-trace${baseline ? ' ws-trace-base' : ''}" stroke="${baseline ? '#879aa0' : colors[index]}"/>`;
    };
    const speedGrid = Array.from({length: 5}, (_, i) => {
      const speed = Math.round(maxSpeed * i / 4);
      const x = speedX(speed);
      return `<path class="ws-chart-grid" d="M${x} ${top}V${height}"/><text x="${x}" y="223" text-anchor="middle">${speed}</text>`;
    }).join('');
    const rpmGrid = Array.from({length: 4}, (_, i) => {
      const rpm = maxRpm * i / 3;
      const y = rpmY(rpm);
      return `<path class="ws-chart-grid" d="M0 ${y}H${width}"/><text x="-9" y="${y + 4}" text-anchor="end">${Math.round(rpm)}</text>`;
    }).join('');
    const shifts = model.electric ? '' : forecastNow.gears.slice(0, -1).map(gear => {
      const x = speedX(gear.shift), y = rpmY(model.shiftRpm);
      return `<path d="M${x} ${y}V${rpmY(gear.drop)}" class="ws-shift-trace"/>
        <circle cx="${x}" cy="${y}" r="3.4" fill="${colors[gear.gear - 1]}"/>
        <text class="ws-shift-label" x="${x + 5}" y="${y - 8}">${gear.gear}</text>`;
    }).join('');
    return `<figure class="ws-graph ws-gearing-chart">
      <figcaption><strong>Карта передач</strong><span><i></i> Текущий <i></i> Исходный</span></figcaption>
      <svg viewBox="-53 -15 688 256" role="img" aria-label="Скорость и обороты для каждой передачи">
        <rect x="0" y="${rpmY(model.redline * .9)}" width="${width}" height="${rpmY(model.redline * .52) - rpmY(model.redline * .9)}" class="ws-rpm-zone"/>
        ${speedGrid}${rpmGrid}
        <path d="M0 ${top}V${height}H${width}" class="ws-chart-axis"/>
        ${original.ratios.map((_, i) => gearLine(original, i, true)).join('')}
        ${model.ratios.map((_, i) => gearLine(model, i, false)).join('')}${shifts}
        <text x="-9" y="-4" text-anchor="end">об/мин</text><text x="600" y="240" text-anchor="end">км/ч</text>
      </svg>
      <small>Полоса отмечает 52–90% оборотов. График показывает скорость на передаче при заданных оборотах. Фактический максимум зависит от мощности.</small>
      </figure>
      <details class="ws-gear-table"><summary>Скорости и переключения по передачам</summary>
        <div class="ws-table-wrap"><table><thead><tr><th>Передача</th><th>Ограничитель</th><th>Переключение</th><th>После смены</th></tr></thead>
        <tbody>${forecastNow.gears.map(gear => `<tr><td>${gear.gear}</td><td>${gear.max.toFixed(1)} км/ч</td><td>${model.electric ? '—' : gear.shift.toFixed(1) + ' км/ч'}</td><td>${gear.drop ? Math.round(gear.drop) + ' об/мин' : '—'}</td></tr>`).join('')}</tbody></table></div>
      </details>`;
  }
  overview(){
    return renderEngineeringOverview(this.spec)+`<details class="ws-legacy-packages"><summary>Установка ранее приобретённых пакетов</summary><p>Существующие силовой, шинный, тормозной и аэропакеты остаются в гараже. Установка оплаченного уровня бесплатна.</p>${Object.entries(this.draft.installed).map(([id,n])=>`<label class="ws-select">${PART_LABELS[id]}<select data-part="${id}" ${this.lock&&this.lock.car===this.spec.id?'disabled':''}>${Array.from({length:(this.menu.career.upgrades[this.spec.id]?.[id]||0)+1},(_,i)=>`<option value="${i}" ${n===i?'selected':''}>${i?'Уровень '+i:'Заводской'}</option>`).join('')}</select></label>`).join('')}<button class="btn ghost" data-ws="garage">Пакеты в гараже →</button></details>`;
  }
  quick(){return `<h3>Выбери точку отсчёта</h3><div class="ws-presets">${[['balanced','Сбалансированная','Заводские регулировки. Установленные детали сохраняются.'],['speed','Максимальная скорость','Длиннее передачи, меньше крыла. Слабее тяга и прижим.'],['acceleration','Быстрый разгон','Короче главная передача: сильнее разгон, но раньше нужно переключаться.'],['grip','Сцепление','Развал и прижим для поворотов. Больше сопротивление.'],['stable','Стабильность','Баланс тормозов вперёд, спокойнее задняя ось.'],['drift','Дрифт','Меньше помощи при пробуксовке, сильнее блокировка и жёстче задняя подвеска.'],['track','Под трассу','Порт: прямые. Sierra: повороты. APEX: стабильность.']].map(([id,name,hint])=>`<button data-ws="preset" data-preset="${id}"><b>${name}</b><small>${hint}</small></button>`).join('')}</div><p class="ws-muted">Все пресеты изменяют те же параметры, что и профессиональный редактор. Мокрая трасса пока не моделируется.</p>`;}
  telemetry(){
    const records=this.tests.filter(record=>record.car===this.spec.id&&record.track===this.trackId());
    const current=records.find(record=>record.id===this.practiceRecordId)||records.at(-1);
    if(!current)return '<h3>Испытания на трассе</h3><p>Настрой машину и собери телеметрию в практике. Датчики подберутся под проверяемый агрегат; после заезда появятся графики. Практика бесплатна и не меняет карьерный счёт.</p><button class="btn primary" data-ws="test">Выехать на практику</button>';
    const index=records.indexOf(current),previous=selectPracticePrevious(current,records.slice(0,index));
    const archive=records.length>1?`<label>Заезд<select id="practice-record">${records.map((record,i)=>`<option value="${esc(record.id)}" ${record===current?'selected':''}>${i+1}. ${record.kind==='qualifying'?'Квалификация':'Практика'} · ${record.savedAt?new Date(record.savedAt).toLocaleString('ru-RU',{day:'2-digit',month:'2-digit',hour:'2-digit',minute:'2-digit'}):'Сохранённый заезд'}</option>`).join('')}</select></label>`:'';
    return `<div class="practice-archive">${archive}<button class="btn primary" data-ws="test">Новый тестовый заезд</button></div>${this.historyNotice?`<p class="practice-archive-notice" role="status">${esc(this.historyNotice)}</p>`:''}${renderPracticeReport(this.spec,{...current,trackName:trackById(current.track).name},previous)}`;
  }
  inspection(){
    const event=CAREER_EVENTS.find(x=>x.id===(this.inspectionEventId||this.menu.activeCareerEventId))||CAREER_EVENTS.find(x=>x.leagueId===(this.menu.career.leagueProgress?.unlockedLeague||'rookie'))||CAREER_EVENTS[0];
    const league=LEAGUES.find(x=>x.id===event.leagueId),res=inspectLeagueEntry(this.tuned(),this.draft,this.menu.career.upgrades[this.spec.id],event);
    return `<div class="engineering-inspection-heading"><span class="screen-kicker">АККРЕДИТАЦИЯ АВТОМОБИЛЯ</span><h3>Технический допуск</h3><p>Проверка установленной конфигурации по реальному регламенту этапа.</p></div><label class="ws-select">Этап для проверки<select id="ws-inspection-event">${CAREER_EVENTS.map(item=>`<option value="${item.id}" ${event.id===item.id?'selected':''}>${LEAGUES.find(x=>x.id===item.leagueId)?.name} · ${esc(item.title)}</option>`).join('')}</select></label><div class="engineering-passport ${res.ok?'passed':'failed'}"><div><span>${esc(league.name)} / ${esc(event.title)}</span><h4>${res.ok?'Конфигурация допущена':'Требуются изменения'}</h4></div><strong>${res.classId} / ${res.rating} PR</strong></div><div class="ws-checks">${res.checks.map(check=>`<article><b>${check.ok?'✓':'!'} ${esc(check.name)}</b><p>${esc(check.detail)}</p>${!check.ok?`<button class="btn ghost" data-ws="tab" data-tab="${check.section}">Исправить →</button>`:''}</article>`).join('')}</div><p class="ws-muted">Это техническая проверка. Доступ к лиге и этапу открывается в карьере. Перед стартом игра повторно проверит установленную конфигурацию; в закрытом парке замена агрегатов запрещена.</p><button class="btn ghost" data-ws="career">Выбрать чемпионат →</button>`;
  }
  saved(){
    const entries=this.entry().saved;
    const cards=entries.map((entry,i)=>{
      const date=entry.updatedAt ? ' · '+new Date(entry.updatedAt).toLocaleDateString('ru-RU') : '';
      return `<article class="ws-saved"><div><b>${esc(entry.name)}</b><small>${esc(this.spec.name)} · ${esc(trackById(entry.trackId).name+date)}</small></div><div>
        <button data-ws="load" data-index="${i}">Применить / копировать на текущую трассу</button><button data-ws="compare" data-index="${i}">Сравнить</button>
        <button data-ws="rename" data-index="${i}">Переименовать</button><button data-ws="duplicate" data-index="${i}">Дублировать</button><button data-ws="delete" data-index="${i}">Удалить</button>
      </div></article>`;
    }).join('');
    const compared=this.comparison;
    const table=compared ? `<section class="ws-comparison"><h3>Сравнение с «${esc(compared.name)}»</h3>
      ${compared.rows.length?`<div class="ws-table-wrap"><table><thead><tr><th>Параметр</th><th>Сохранённый</th><th>Текущий</th></tr></thead><tbody>${compared.rows.map(row=>'<tr>'+row.map(cell=>'<td>'+esc(cell)+'</td>').join('')+'</tr>').join('')}</tbody></table></div>`:'<p>Регулировки совпадают.</p>'}
      </section>` : '';
    return `<h3>Сохранённые настройки</h3><p>Текущие регулировки применяются автоматически. Именованные версии удобно хранить для разных трасс.</p>
      <label class="ws-select">Название<input id="ws-name" maxlength="60" placeholder="${esc(this.spec.name)} — ${esc(this.trackId())}"></label>
      <div class="ws-actions"><button class="btn primary" data-ws="save">Сохранить новый</button><button class="btn ghost" data-ws="factory">Заводские регулировки</button></div>
      ${cards||'<p class="apex-empty">Сохранённых наборов настроек пока нет.</p>'}${table}
      <details class="ws-transfer"><summary>Перенос настроек</summary><p>Код настроек для этой машины. При загрузке проверим совместимость и доступные детали.</p><textarea id="ws-json" aria-label="Код настроек" spellcheck="false" maxlength="30000" placeholder="Код настроек"></textarea>
      <div class="ws-actions"><button class="btn ghost" data-ws="export">Экспортировать в поле</button><button class="btn ghost" data-ws="import">Импортировать из поля</button></div></details>`;
  }
  async editSaved(id,b){
    const saved=this.entry().saved;
    const index=Number(b.dataset.index);
    const entry=saved[index];
    if (!entry) return;
    if (id==='load') {
      this.comparison=null;
      this.commit(clone(entry.setup));
      return;
    }
    if (id==='compare') {
      const source=entry.setup;
      const rows=parameterSchema(this.spec).filter(p=>source.values[p.key]!==this.draft.values[p.key])
        .map(p=>[p.label,fixed(source.values[p.key])+' '+p.unit,fixed(this.draft.values[p.key])+' '+p.unit]);
      if(source.compound!==this.draft.compound)rows.push(['Состав шин',COMPOUNDS[source.compound].name,COMPOUNDS[this.draft.compound].name]);
      for (const key of Object.keys(source.installed)) {
        if (source.installed[key]!==this.draft.installed[key]) rows.push([PART_LABELS[key],source.installed[key],this.draft.installed[key]]);
      }
      for(const category of COMPONENT_CATEGORIES){
        const before=source.components?.[category.id]||0,after=this.draft.components?.[category.id]||0;
        if(before!==after)rows.push([category.name,`Уровень ${before}`,`Уровень ${after}`]);
      }
      this.comparison={name:entry.name,rows};
      this.render();
      return;
    }
    if (id==='delete') {
      if (!await confirmAction({title:'Удалить настройки «'+entry.name+'»?',message:'Текущие регулировки и установленные детали останутся в работе.',accept:'Удалить набор',danger:true})) return;
      saved.splice(index,1);
    }
    if (id==='rename') {
      const name=this.root.querySelector('#ws-name')?.value.trim();
      if (!name) {
        notify('Введите новое имя в поле «Название».');
        this.root.querySelector('#ws-name')?.focus();
        return;
      }
      entry.name=name;
      entry.updatedAt=Date.now();
    }
    if (id==='duplicate') {
      if (saved.length>=30) {notify('Можно хранить до 30 наборов настроек.', 'error');return;}
      saved.push({...clone(entry),name:entry.name.slice(0,51)+' · копия',updatedAt:Date.now()});
    }
    this.comparison=null;
    this.persist();this.render();
    notify(id==='delete'?'Сетап удалён':id==='rename'?'Сетап переименован':'Копия сохранена','success');
  }
  render(){
    const focused=document.activeElement;
    const keepFocus=focused&&this.root.contains(focused);
    const scroll=this.root.scrollTop;
    const sectionScroll = this.root.querySelector('.ws-layout > nav')?.scrollLeft ?? 0;
    const title=ALL_SECTIONS.find(x=>x[0]===this.section)?.[1]||'Обзор',f=forecast(this.tuned(),this.draft),bf=forecast(tuneCarSpec(this.spec,this.baseline.installed),this.baseline),schema=parameterSchema(this.spec);
    let content='';
    if(this.section==='overview')content=this.overview();else if(this.section==='quick')content=this.quick();else if(this.section==='saved')content=this.saved();else if(this.section==='inspection')content=this.inspection();else if(this.section==='telemetry')content=this.telemetry();else if(this.section==='dyno')content='';else if(this.section==='chassis')content=renderChassisLinks();else {
      let fields=schema.filter(x=>x.section===this.section);
      if(this.mode==='simple') {const simple={engine:['ecu','pedalMap','tc','coolingDuct','fanDuty'],gearing:['finalDrive','shiftRpm'],diff:['powerLock','coastLock','frontSplit'],suspension:['springF','springR','arbF','arbR'],tyres:['pressureF','pressureR'],brakes:['brakeBias','brakeForce','regen'],aero:['wing','wingTravel','aeroBalance']};fields=fields.filter(x=>simple[this.section]?.includes(x.key));}
      content=`${this.section==='gearing'?`<div id="ws-gear-plot">${this.graph()}</div>`:''}${this.section==='tyres'?`<label class="ws-select">Состав шин<select id="ws-compound" ${this.lock?'disabled':''}>${Object.entries(COMPOUNDS).map(([id,c])=>`<option value="${id}" ${this.draft.compound===id?'selected':''} ${['soft','hard'].includes(id)&&!this.draft.installed.tyres?'disabled':''}>${c.name} · рабочая зона ${c.optimum-c.window}–${c.optimum+c.window} °C</option>`).join('')}</select></label><p>Мягкий состав даёт больше пикового сцепления, быстрее изнашивается и чувствительнее к температуре. Температура и износ считаются в физике обеих осей.</p>`:''}${this.section==='suspension'?`<p>Регулировки меняют нагрузку на две оси, контакт на неровностях и отклик кузова. Пружины и стабилизаторы доступны сразу; в профессиональном режиме — демпфирование, геометрия и клиренс.</p>`:''}<div class="ws-fields">${fields.map(p=>this.field(p)).join('')}</div>${!fields.length?'<p>На этой машине регулируемых элементов этого типа нет.</p>':''}${this.mode==='simple'?'<p class="ws-muted">Все значения общие с профессиональным режимом. Переключись на него для точных регулировок.</p>':''}`;
    }
    const hasAssembly=ASSEMBLY_SECTIONS.includes(this.section);
    const locked=!!this.lock&&this.lock.car===this.spec.id;
    if(hasAssembly){
      const catalogSection=['engine','gearing','suspension'].includes(this.section)?this.section:'chassis';
      content=`<div id="engineering-mount"></div>${this.section!=='dyno'?`<div class="engineering-rig-route"><span>Осмотр агрегата · ${esc(constructionLabel(this.spec))}</span><button class="btn ghost" data-ws="tab" data-tab="dyno">Испытать под нагрузкой →</button></div><section class="engineering-adjustments"><h3>Бесплатные регулировки</h3>${content}</section>${renderComponentCatalog(this.menu.career,this.spec,this.draft,catalogSection,locked)}`:''}`;
    } else this.suspendLab();
    this.root.dataset.engineeringSection=this.section;
    this.root.innerHTML=`<header class="screen-head"><div><p class="screen-kicker">Инженерная мастерская</p><h2>${esc(this.spec.name)}</h2><p class="screen-desc">${esc(trackById(this.trackId()).name)} · настройки применяются в следующем одиночном заезде</p></div><button class="btn ghost" data-ws="back">${this.menu.activeCareerEventId?'← К уик-энду':'← Гараж'}</button></header><div class="ws-toolbar"><div><button data-ws="mode" data-mode="simple" aria-pressed="${this.mode==='simple'}">Обычный</button><button data-ws="mode" data-mode="pro" aria-pressed="${this.mode==='pro'}">Профессиональный</button></div><div><button data-ws="undo" ${this.undo.length?'':'disabled'}>↶ Отмена</button><button data-ws="redo" ${this.redo.length?'':'disabled'}>↷ Повтор</button><button data-ws="test">Практика ↗</button></div></div>${this.lock?'<div class="ws-notice">Закрытый парк. Можно менять распределение тормозного усилия, его силу, давление шин и помощь при пробуксовке. <button data-ws="unlock">Отменить квалификацию и снять блокировку</button></div>':''}${this.message?`<p role="status" class="ws-notice">${esc(this.message)}</p>`:''}<p id="ws-live-status" role="status" class="ws-live-status"></p><div class="engineering-summary"><span>Мощность <b>${(f.powerKw/.73549875).toFixed(0)} л.с. · ${f.powerKw.toFixed(1)} кВт</b></span><span>Масса <b>${Math.round(f.mass)} кг</b></span><span>Удельная мощность <b>${f.powerWeight.toFixed(0)} кВт/т</b></span></div><div class="ws-layout"><nav aria-label="Разделы тюнинга">${this.sectionNav()}</nav><main class="ws-content"><p class="screen-kicker">${title}</p>${content}</main>${this.side()}</div><footer class="ws-footer"><small>Настройки сохраняются автоматически · ${esc(trackById(this.trackId()).name)}</small><button class="btn primary" data-ws="tab" data-tab="saved">Сохранённые настройки</button></footer>`;
    if(hasAssembly){this.lab??=new EngineeringLab();this.lab.mount(this.root.querySelector('#engineering-mount'),{spec:this.spec,tuned:this.tuned(),setup:this.draft,section:this.section,onSetupChange:next=>this.applyBenchSetup(next),modelFactory:()=>buildCarModel(this.tuned(),1,{detail:'reduced'})});}
    const motionKey=this.spec.id+':'+this.section;
    if(this.motionKey!==motionKey){this.menu.motion?.enter(this.root,'workshop');this.motionKey=motionKey;}
    this.root.scrollTop=scroll;
    const sectionRail = this.root.querySelector('.ws-layout > nav');
    if (sectionRail && sectionRail.scrollWidth > sectionRail.clientWidth) {
      sectionRail.scrollLeft = sectionScroll;
      const activeElement = sectionRail.querySelector('[aria-current=page]');
      const activeTab = activeElement?.getBoundingClientRect();
      const railBounds = sectionRail.getBoundingClientRect();
      if (activeTab && activeTab.left < railBounds.left) sectionRail.scrollLeft += activeTab.left - railBounds.left;
      if (activeTab && activeTab.right > railBounds.right) sectionRail.scrollLeft += activeTab.right - railBounds.right;
    }
    if(keepFocus){
      const replacement=focused.id ? document.getElementById(focused.id)
        : [...this.root.querySelectorAll('button,input')].find(el=>el.tagName===focused.tagName &&
          Object.keys(focused.dataset).length && Object.entries(focused.dataset).every(([key,value])=>el.dataset[key]===value));
      replacement?.focus({preventScroll:true});
    }
  }
  async action(id,b){
    if(this.menu.current==='workshop'&&this.draft)this.persist();
    if(id==='back'){if(this.menu.activeCareerEventId)this.competition();else {this.menu.show('garage');this.menu.refreshGarage();}}
    if(id==='garage'){this.menu.show('garage');this.menu.refreshGarage();}
    if(id==='tab'){this.editKey=null;this.message='';this.persist();this.section=b.dataset.tab;this.root.scrollTop=0;this.render();}
    if(id==='component')await this.componentAction(b);
    if(id==='career')this.menu.show('career');
    if(id==='mode'){this.mode=b.dataset.mode;this.render();}
    if(id==='preset')this.commit(preset(this.spec,this.draft,b.dataset.preset,this.trackId()));
    if(id==='reset-param'){const s=clone(this.draft);s.values[b.dataset.key]=factorySetup(this.spec).values[b.dataset.key];this.commit(s);}
    if(id==='factory'){
      if(!await confirmAction({title:'Вернуть заводские регулировки?',message:'Сохранённые наборы настроек и установленные детали останутся.',accept:'Сбросить регулировки'}))return;
      const s=factorySetup(this.spec);s.installed=clone(this.draft.installed);s.components=clone(this.draft.components);this.commit(s);
    }
    if(id==='undo'||id==='redo'){
      const from=id==='undo'?this.undo:this.redo,to=id==='undo'?this.redo:this.undo;
      if(from.length){
        const checked=validateSetup(this.spec,from.at(-1),this.menu.career.upgrades[this.spec.id]);
        if(checked.errors.length||this.lock&&this.lock.car===this.spec.id&&parcSignature(this.spec.id,this.lock.track,checked.setup)!==this.lock.signature){
          this.message=checked.errors.join('. ')||'Закрытый парк: история не может менять заблокированные агрегаты.';this.render();return;
        }
        const previous=clone(this.draft);this.draft=checked.setup;
        if(!this.persist()){this.draft=previous;this.render();return;}
        from.pop();to.push(previous);this.render();
      }
    }
    if(id==='save'){
      if(this.entry().saved.length>=30){notify('Можно хранить до 30 наборов настроек.','error');return;}
      this.entry().saved.push({name:this.root.querySelector('#ws-name').value.trim()||this.spec.name+' — '+this.trackId(),
        trackId:this.trackId(),setup:clone(this.draft),updatedAt:Date.now()});
      this.persist();this.render();notify('Сетап сохранён','success');
    }
    if(['load','compare','delete','rename','duplicate'].includes(id))await this.editSaved(id,b);
    if(id==='export')this.root.querySelector('#ws-json').value=encodeSetup(this.root.querySelector('#ws-name').value||this.spec.name,this.trackId(),this.draft);
    if(id==='import'){try{const x=decodeSetup(this.root.querySelector('#ws-json').value,this.spec,this.menu.career.upgrades[this.spec.id]);this.commit(x.setup);}catch(e){this.message=e.message;this.render();}}
    if(id==='test')this.startSession('practice',!!this.menu.activeCareerEventId);
    if(id==='competition-practice')this.startSession('practice',true);
    if(id==='competition-quali')this.startSession('qualifying',true);
    if(id==='competition-tune')this.open(this.menu.s.car,'inspection');
    if(id==='competition-race')this.menu.startRace({workshopApproved:true});
    if(id==='competition-back')this.menu.show('career');
    if(id==='unlock'){this.lock=null;this.grid=null;this.message='Квалификация отменена. Для стартовой решётки пройди её заново.';this.render();}
  }
  competition(){
    const m=this.menu,event=CAREER_EVENTS.find(x=>x.id===m.activeCareerEventId),spec=specById(m.s.car),setup=activeSetup(m.career,spec),rule=eventRegulation(event),res=event?inspectLeagueEntry(tuneCarSpec(spec,setup.installed),setup,m.career.upgrades[spec.id],event):inspect(tuneCarSpec(spec,setup.installed),setup,m.career.upgrades[spec.id],rule);
    if(this.grid&&this.grid.fingerprint!==setupFingerprint(spec.id,event?.trackId,setup)&&(!this.lock||this.lock.signature!==parcSignature(spec.id,event?.trackId,setup)))this.grid=null;
    if(this.lock&&(this.lock.car!==spec.id||this.lock.track!==event?.trackId||this.lock.eventId!==event?.id)){this.lock=null;this.grid=null;}
    const qualified=!!this.grid&&this.grid.eventId===event?.id;
    this.hub.innerHTML=`<header class="screen-head"><div><p class="screen-kicker">Гоночный уик-энд</p><h2>${esc(event?.title||'Гоночный уик-энд')}</h2><p class="screen-desc">Практика → инспекция → квалификация → гонка · ${esc(spec.name)} · ${esc(trackById(event?.trackId||m.s.trackId).name)}</p></div><button class="btn ghost" data-ws="competition-back">← Карьера</button></header><div class="competition-grid"><article><span>01 / ПРАКТИКА</span><h3>Изучи трассу</h3><p>Без наград и влияния на карьерную статистику. Настрой машину и собери измерения.</p><button class="btn ghost" data-ws="competition-practice">Выехать на практику</button></article><article><span>02 / ИНСПЕКЦИЯ</span><h3 class="${res.ok?'pass':'fail'}">${res.ok?'Допущен':'Не допущен'}</h3><p>${rule.name}</p>${res.checks.filter(x=>!x.ok).map(x=>`<p class="fail">${esc(x.name)}: ${esc(x.detail)}</p>`).join('')}<button class="btn ghost" data-ws="competition-tune">Осмотр и настройки</button></article><article><span>03 / КВАЛИФИКАЦИЯ</span><h3>${rule.attempts} быстрых круга · ${rule.qualiSeconds/60} мин</h3><p>Лучший действительный круг определяет место. Срезка или сброс машины аннулируют текущую попытку. ИИ едет свои круги на трассе.</p><p>${rule.parc?'Закрытый парк включается на старте квалификации. Заблокированы детали, двигатель, передачи, дифференциал, подвеска, состав и аэродинамика. Можно менять помощь при пробуксовке, давление шин и тормоза.':'Закрытого парка нет. Если изменить настройки, результат квалификации отменится.'}</p><button class="btn primary" data-ws="competition-quali" ${res.ok?'':'disabled'}>Начать квалификацию</button></article><article><span>04 / ГОНКА</span><h3>${qualified?'Стартовая решётка готова':rule.parc?'Нужна квалификация':'Без квалификации — последний ряд'}</h3><button class="btn primary" data-ws="competition-race" ${res.ok&&(!rule.parc||qualified)?'':'disabled'}>На старт</button></article></div>${qualified?`<div class="ws-table-wrap"><table><thead><tr><th>Место</th><th>Пилот</th><th>Машина</th><th>Чистый круг</th><th>Отрыв</th></tr></thead><tbody>${this.grid.rows.map(r=>`<tr><td>${r.position}</td><td>${esc(r.name)}</td><td>${esc(r.car)}</td><td>${time(r.best)}</td><td>${r.gap===null?'—':'+'+(r.gap/1000).toFixed(3)}</td></tr>`).join('')}</tbody></table></div>`:''}`;
    const report=this.sessionReport;
    if(report && report.event===event?.id && report.car===spec.id && report.track===this.trackId()){
      const panel=document.createElement('section');
      panel.className='session-report';
      const heading=document.createElement('h3');
      heading.textContent=report.kind==='qualifying'?'Результат квалификации':'Результат практики';
      const detail=document.createElement('p');
      detail.textContent=(report.best?'Лучший круг '+time(report.best):'Нет действительного круга')+' · Завершено кругов: '+report.laps;
      panel.append(heading,detail);
      this.hub.querySelector('.screen-head').after(panel);
    }
    m.show('competition');
  }
  async startSession(kind,official=false){
    const m=this.menu;if(m.netRace){this.message='Заверши текущий заезд перед тестом';this.render();return;}
    if(!official){if(!m.pickCar(this.spec.id))return;m.activeCareerEventId='';}
    const spec=specById(m.s.car),setup=activeSetup(m.career,spec),event=CAREER_EVENTS.find(x=>x.id===m.activeCareerEventId),rule=eventRegulation(event);
    if(kind==='qualifying'){
      if(!inspect(tuneCarSpec(spec,setup.installed),setup,m.career.upgrades[spec.id],rule).ok){this.competition();return;}
      this.grid=null;if(rule.parc)this.lock={car:spec.id,track:event.trackId,eventId:event.id,signature:parcSignature(spec.id,event.trackId,setup)};
    }
    await m.startRace({workshopApproved:true,sessionKind:kind,engineeringFocus:practiceFocus(spec,setup,this.section)});
  }
  completeSession(){const m=this.menu,r=m.race,kind=m.sessionKind;if(!kind)return false;
    this.sessionReport={event:m.activeCareerEventId,car:m.s.car,track:r.track.id,kind,best:r.player?.validBest||0,laps:r.player?.lapsDone||0};
    const telemetry=r.telemetry;if(telemetry&&telemetry.samples.length){
      telemetry.bestLap=r.player.validBest||0;telemetry.laps=clone(r.player.lapTimes);telemetry.kind=kind;telemetry.savedAt=Date.now();telemetry.id=`${telemetry.savedAt.toString(36)}-${this.tests.length}`;
      this.tests.push(telemetry);if(this.tests.length>8)this.tests.shift();this.practiceRecordId=telemetry.id;
      const saved=savePracticeHistory(this.tests);this.historyNotice=saved.ok?'':saved.reason;
    }
    if(kind==='qualifying'){const setup=activeSetup(m.career,specById(m.s.car));this.grid={eventId:m.activeCareerEventId,fingerprint:setupFingerprint(m.s.car,r.track.id,setup),rows:qualifyingGrid(r.cars)};}
    m.sessionKind='';this.sessionBanner.hidden=true;r.toMenu();
    if(m.activeCareerEventId)this.competition();else {this.open(m.s.car,'telemetry');}
    return true;
  }
}
