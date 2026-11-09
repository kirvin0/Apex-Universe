import {confirmAction,notify} from './ui.js';
import {trackById} from './track.js';
import {specById} from './cars.js';
import {tuneCarSpec,saveCareer,CAREER_EVENTS} from './career.js';
import {clone,hardware,factorySetup,parameterSchema,validateSetup,preset,forecast,drivetrain,speedAt,engineer,encodeSetup,decodeSetup,SECTIONS,COMPOUNDS} from './tuning.js';
import {inspect,eventRegulation,qualifyingGrid,setupFingerprint} from './motorsport.js';
import {inspectLeagueEntry} from './leagues.js';
const esc=x=>String(x).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const time=x=>x?`${Math.floor(x/60000)}:${(x/1000%60).toFixed(3).padStart(6,'0')}`:'Нет действительного круга';
const fixed=x=>Number(x.toFixed(3));
const PART_LABELS={engine:'Силовой блок',tyres:'Шинный пакет',brakes:'Тормоза',aero:'Аэропакет'};
const lockedKeys=k=>!['brakeBias','brakeForce','pressureF','pressureR','tc'].includes(k);
export function parcSignature(car,track,setup){const s=clone(setup);for(const k of Object.keys(s.values))if(!lockedKeys(k))delete s.values[k];return setupFingerprint(car,track,s);}
export function activeSetup(profile,spec) {return validateSetup(spec,profile.workshop?.[spec.id]?.active,profile.upgrades?.[spec.id]||{}).setup;}
export class Workshop {
  constructor(menu){
    this.menu=menu;this.section='overview';this.mode='simple';this.undo=[];this.redo=[];this.tests=[];this.grid=null;this.lock=null;
    this.root=document.createElement('section');this.root.id='screen-workshop';this.root.className='screen panel-screen hidden';document.body.append(this.root);menu.screens.workshop=this.root;
    this.hub=document.createElement('section');this.hub.id='screen-competition';this.hub.className='screen panel-screen hidden';document.body.append(this.hub);menu.screens.competition=this.hub;
    for(const el of [this.root,this.hub]){el.addEventListener('click',e=>{const b=e.target.closest('[data-ws]');if(b&&!b.disabled){e.preventDefault();this.action(b.dataset.ws,b);}});}
    this.root.addEventListener('input',e=>{const key=e.target.dataset.key;if(!key)return;const val=Number(e.target.value);this.root.querySelectorAll(`input[data-key="${key}"]`).forEach(el=>{if(el!==e.target)el.value=val;});if(e.target.value!=='')this.previewEdit(key,val);});
    this.root.addEventListener('change',e=>{const key=e.target.dataset.key;if(key){if(e.target.value===''){e.target.value=this.draft.values[key];return;}const s=clone(this.draft);s.values[key]=Number(e.target.value);this.commit(s);}else if(e.target.id==='ws-compound'){const s=clone(this.draft);s.compound=e.target.value;this.commit(s);}else if(e.target.dataset.part){const s=clone(this.draft);s.installed[e.target.dataset.part]=Number(e.target.value);this.commit(s);}else if(e.target.id==='ws-rule'){this.ruleId=e.target.value;this.render();}});
    this.sessionBanner=document.createElement('section');
    this.sessionBanner.id='engineering-session';
    this.sessionBanner.hidden=true;
    this.sessionBanner.setAttribute('aria-label','Инженерная сессия');
    this.sessionBanner.innerHTML='<div><strong class="session-name"></strong><span class="session-time"></span></div><p class="session-detail"></p><small class="session-telemetry"></small><button type="button">Завершить сессию</button>';
    document.body.append(this.sessionBanner);
    this.sessionBanner.querySelector('button').onclick=()=>menu.race?.endEngineeringSession();
    this.timer=setInterval(()=>this.syncSessionBanner(),250);
  }
  syncSessionBanner(){
    const {race,sessionKind,current}=this.menu;
    this.sessionBanner.hidden=!sessionKind || current!=='race';
    if(this.sessionBanner.hidden)return;
    const remaining=Math.max(0,Math.ceil((race.settings.sessionSeconds||180)-race.raceClock));
    const player=race.player;
    const sample=race.telemetry?.samples.at(-1);
    const text={
      '.session-telemetry':sample?Math.round(sample.actualRpm)+' об/мин · '+sample.g.toFixed(2)+' g':'',
      '.session-name':sessionKind==='qualifying'?'Квалификация':'Практика',
      '.session-time':Math.floor(remaining/60)+':'+String(remaining%60).padStart(2,'0'),
      '.session-detail':(player?.lapInvalid?'Круг аннулирован · ':'')+'Круги: '+(player?.lapsDone||0)+' / '+(race.settings.sessionAttempts||2)
    };
    for(const [selector,value] of Object.entries(text)){
      const el=this.sessionBanner.querySelector(selector);
      if(el.textContent!==value)el.textContent=value;
    }
  }
  open(carId=this.menu.viewed.id,section='overview'){
    const m=this.menu;if(!m.career.ownedCars.includes(carId))return;
    this.spec=specById(carId);this.draft=activeSetup(m.career,this.spec);clearTimeout(this.editTimer);this.baseline=clone(this.draft);this.undo=[];this.redo=[];this.section=section;
    this.editKey=null;this.message='';this.comparison=null;m.show('workshop');this.render();
  }
  trackId(){return CAREER_EVENTS.find(x=>x.id===this.menu.activeCareerEventId)?.trackId||this.menu.s.trackId;}
  rule(){return eventRegulation(CAREER_EVENTS.find(x=>x.id===this.menu.activeCareerEventId));}
  entry(){const c=this.menu.career;c.workshop??={};return c.workshop[this.spec.id]??={active:clone(this.draft),saved:[]};}
  tuned(){return tuneCarSpec(this.spec,this.draft.installed);}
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
  side(){const f=forecast(this.tuned(),this.draft),bf=forecast(tuneCarSpec(this.spec,this.baseline.installed),this.baseline);return `<aside class="ws-side"><p class="screen-kicker">Расчётный прогноз</p><h3>${f.topKmh.toFixed(0)} <small>км/ч</small></h3><p>Исходный: ${bf.topKmh.toFixed(0)} км/ч</p><dl><dt>Мощность</dt><dd>${f.powerKw.toFixed(1)} кВт</dd><dt>Масса</dt><dd>${f.mass} кг</dd><dt>Мощность / масса</dt><dd>${f.powerWeight.toFixed(0)} кВт/т</dd></dl><p class="ws-muted">Расчёт на ровной прямой: момент, передачи, качение и аэродинамика. Не измерение круга или разгона.</p><hr><p class="screen-kicker">Гоночный инженер</p>${engineer(this.tests.filter(x=>x.car===this.spec.id&&x.track===this.trackId()).at(-1),this.draft).map(x=>`<p>${esc(x)}</p>`).join('')}</aside>`;}
  persist(){this.entry().active=clone(this.draft);if(!saveCareer(this.menu.career))this.message='Не удалось записать сетап: хранилище браузера заполнено. Экспортируй его перед закрытием.';}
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
        <details><summary>Что меняется</summary><p>${esc(help)}</p></details>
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
  overview(){const h=hardware(this.spec);return `<h3>Твой автомобиль. Твой характер.</h3><p>Передачи, шины и баланс работают через физику двух осей. Начни с пресета, затем проверь результат в практике.</p><div class="ws-cards"><article><small>Архитектура</small><b>${h.drive} · ${h.electric?'1 редуктор':h.gears+' передач'}</b></article><article><small>Двигатель</small><b>${h.electric?'Электрический':h.turbo?'Турбонаддув':'Атмосферный'}</b></article></div><button class="btn primary" data-ws="tab" data-tab="quick">Подобрать характер →</button><h3>Установка купленных деталей</h3><button class="btn ghost" data-ws="garage">Гараж и покупка деталей →</button><p>Покупки остаются в гараже. Здесь можно бесплатно поставить купленный уровень или вернуть заводской. Изменение установки не списывает CR.</p>${Object.entries(this.draft.installed).map(([id,n])=>`<label class="ws-select">${{engine:'Силовой блок',tyres:'Шинный пакет',brakes:'Тормоза',aero:'Аэропакет'}[id]}<select data-part="${id}" ${this.lock?'disabled':''}>${Array.from({length:(this.menu.career.upgrades[this.spec.id]?.[id]||0)+1},(_,i)=>`<option value="${i}" ${n===i?'selected':''}>${i?'Уровень '+i:'Заводской'}</option>`).join('')}</select></label>`).join('')}<p class="ws-muted">Покупка новых уровней: гараж → улучшения. Охлаждение, снижение массы и дополнительные детали не выдумываются: доступны существующие четыре пакета.</p>`;}
  quick(){return `<h3>Выбери точку отсчёта</h3><div class="ws-presets">${[['balanced','Сбалансированная','Заводские регулировки. Установленные детали сохраняются.'],['speed','Максимальная скорость','Длиннее передачи, меньше крыла. Слабее тяга и прижим.'],['acceleration','Быстрый разгон','Короткая главная пара. Сильнее тяга, раньше ограничитель.'],['grip','Сцепление','Развал и прижим для поворотов. Больше сопротивление.'],['stable','Стабильность','Баланс тормозов вперёд, спокойнее задняя ось.'],['drift','Дрифт','Меньше TC, больше блокировка и жёсткость сзади.'],['track','Под трассу','Порт: прямые. Sierra: повороты. APEX: стабильность.']].map(([id,name,hint])=>`<button data-ws="preset" data-preset="${id}"><b>${name}</b><small>${hint}</small></button>`).join('')}</div><p class="ws-muted">Все пресеты изменяют те же параметры, что и профессиональный редактор. Мокрая трасса пока не моделируется.</p>`;}
  telemetry(){const same=this.tests.filter(x=>x.car===this.spec.id&&x.track===this.trackId()),last=same.at(-1),prev=same.at(-2);return `<h3>Измерения, не прогноз</h3><p>Практика не выдаёт CR и не записывает карьерную победу. Телеметрия снимается из физики с частотой 10 Гц, до 1800 точек.</p><button class="btn primary" data-ws="test">Тестовый заезд</button>${last?`<div class="ws-table-wrap"><table><thead><tr><th>Измерение</th><th>До</th><th>После</th></tr></thead><tbody>${[['Максимум',x=>x.top.toFixed(1)+' км/ч'],['0–100',x=>x.accelerationMs?(x.accelerationMs/1000).toFixed(2)+' с':'Не измерен'],['Чистый круг',x=>time(x.bestLap)],['Отсчёты',x=>x.samples.length]].map(([n,fn])=>`<tr><td>${n}</td><td>${prev?fn(prev):'—'}</td><td>${fn(last)}</td></tr>`).join('')}</tbody></table></div><p>Сравниваются только тесты этой машины на этой трассе. Вождение и условия старта могут отличаться.</p><figure class="ws-graph"><figcaption>Скорость за тест</figcaption><svg viewBox="0 0 600 160" role="img" aria-label="Измеренная скорость"><polyline fill="none" stroke="#cae66b" stroke-width="2" points="${last.samples.map((x,i)=>`${i/Math.max(1,last.samples.length-1)*600},${150-x.speed/350*140}`).join(' ')}"/></svg></figure><div class="ws-table-wrap"><table><thead><tr><th>с</th><th>км/ч</th><th>об/мин</th><th>Передача</th><th>Газ / тормоз</th><th>g прод. / бок.</th><th>Slip</th><th>°C П / З</th><th>Износ П / З</th></tr></thead><tbody>${last.samples.slice(-10).map(x=>`<tr><td>${x.t.toFixed(1)}</td><td>${x.speed.toFixed(1)}</td><td>${Math.round(x.actualRpm)}</td><td>${x.gear}</td><td>${x.throttle.toFixed(1)} / ${x.brake.toFixed(1)}</td><td>${x.g.toFixed(2)} / ${x.lat.toFixed(2)}</td><td>${x.slip.toFixed(2)}</td><td>${x.tempF.toFixed(1)} / ${x.tempR.toFixed(1)}</td><td>${(x.wearF*100).toFixed(2)} / ${(x.wearR*100).toFixed(2)}%</td></tr>`).join('')}</tbody></table></div>`:'<p>Реальных тестов ещё нет. Прогнозы справа не заменяют замеры.</p>'}`;}
  inspection(){const r=this.rule(),res=inspect(this.tuned(),this.draft,this.menu.career.upgrades[this.spec.id],r);return `<p class="screen-kicker">Гоночный уик-энд</p><h3>Техническая инспекция</h3><p>${r.name}</p><b class="ws-verdict ${res.ok?'pass':'fail'}">${res.ok?'Допущен':'Не допущен'}</b><div class="ws-checks">${res.checks.map(c=>`<article><b>${c.ok?'✓':'!'} ${c.name}</b><p>${esc(c.detail)}</p>${!c.ok?`<button data-ws="tab" data-tab="${c.section}">Исправить →</button>`:''}</article>`).join('')}</div>`;}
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
    return `<h3>Библиотека сетапов</h3><p>Текущие регулировки применяются автоматически. Именованные версии удобно хранить для разных трасс.</p>
      <label class="ws-select">Название<input id="ws-name" maxlength="60" placeholder="${esc(this.spec.name)} — ${esc(this.trackId())}"></label>
      <div class="ws-actions"><button class="btn primary" data-ws="save">Сохранить новый</button><button class="btn ghost" data-ws="factory">Заводские регулировки</button></div>
      ${cards||'<p class="apex-empty">Именованных сетапов пока нет.</p>'}${table}
      <details class="ws-transfer"><summary>Импорт и экспорт сетапа</summary><p>JSON для этой машины. Проверяются версия, диапазоны и купленные детали.</p><textarea id="ws-json" aria-label="JSON сетапа" spellcheck="false" maxlength="30000" placeholder="JSON сетапа"></textarea>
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
      this.comparison={name:entry.name,rows};
      this.render();
      return;
    }
    if (id==='delete') {
      if (!await confirmAction({title:'Удалить сетап «'+entry.name+'»?',message:'Текущие регулировки и установленные детали останутся в работе.',accept:'Удалить сетап',danger:true})) return;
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
      if (saved.length>=30) {notify('В библиотеке уже 30 сетапов.', 'error');return;}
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
    const title=SECTIONS.find(x=>x[0]===this.section)?.[1]||'Обзор',f=forecast(this.tuned(),this.draft),bf=forecast(tuneCarSpec(this.spec,this.baseline.installed),this.baseline),schema=parameterSchema(this.spec);
    let content='';
    if(this.section==='overview')content=this.overview();else if(this.section==='quick')content=this.quick();else if(this.section==='saved')content=this.saved();else if(this.section==='inspection')content=this.inspection();else if(this.section==='telemetry')content=this.telemetry();else {
      let fields=schema.filter(x=>x.section===this.section);
      if(this.mode==='simple') {const simple={engine:['ecu','pedalMap','tc'],gearing:['finalDrive','shiftRpm'],diff:['powerLock','coastLock','frontSplit'],suspension:['springF','springR','arbF','arbR'],tyres:['pressureF','pressureR'],brakes:['brakeBias','brakeForce','regen'],aero:['wing','wingTravel','aeroBalance']};fields=fields.filter(x=>simple[this.section]?.includes(x.key));}
      content=`${this.section==='gearing'?`<div id="ws-gear-plot">${this.graph()}</div>`:''}${this.section==='tyres'?`<label class="ws-select">Состав шин<select id="ws-compound" ${this.lock?'disabled':''}>${Object.entries(COMPOUNDS).map(([id,c])=>`<option value="${id}" ${this.draft.compound===id?'selected':''} ${['soft','hard'].includes(id)&&!this.draft.installed.tyres?'disabled':''}>${c.name} · рабочая зона ${c.optimum-c.window}–${c.optimum+c.window} °C</option>`).join('')}</select></label><p>Мягкий состав даёт больше пикового сцепления, быстрее изнашивается и чувствительнее к температуре. Температура и износ считаются в физике обеих осей.</p>`:''}${this.section==='suspension'?`<svg class="ws-suspension" viewBox="0 0 400 90" aria-label="Схема подвески"><path d="M40 65L80 ${60-this.draft.values.rideR/5}H290L350 65Z" fill="#40535b"/><circle cx="100" cy="65" r="19" fill="#111a20" stroke="#cae66b"/><circle cx="295" cy="65" r="19" fill="#111a20" stroke="#cae66b"/><text x="60" y="20">З ${this.draft.values.rideR} мм</text><text x="255" y="20">П ${this.draft.values.rideF} мм</text></svg><p>Модель двух осей: перенос нагрузки, чувствительность шин и контакт на неровностях. Кастер, отдельные рычаги и преднатяг дифференциала не имитируются.</p>`:''}<div class="ws-fields">${fields.map(p=>this.field(p)).join('')}</div>${!fields.length?'<p>На этой машине регулируемых элементов этого типа нет.</p>':''}${this.mode==='simple'?'<p class="ws-muted">Все значения общие с профессиональным режимом. Переключись на него для точных регулировок.</p>':''}`;
    }
    this.root.innerHTML=`<header class="screen-head"><div><p class="screen-kicker">Инженерная мастерская</p><h2>${esc(this.spec.name)}</h2><p class="screen-desc">${esc(trackById(this.trackId()).name)} · настройки применяются в следующем одиночном заезде</p></div><button class="btn ghost" data-ws="back">${this.menu.activeCareerEventId?'← К уик-энду':'← Гараж'}</button></header><div class="ws-toolbar"><div><button data-ws="mode" data-mode="simple" aria-pressed="${this.mode==='simple'}">Обычный</button><button data-ws="mode" data-mode="pro" aria-pressed="${this.mode==='pro'}">Профессиональный</button></div><div><button data-ws="undo" ${this.undo.length?'':'disabled'}>↶ Отмена</button><button data-ws="redo" ${this.redo.length?'':'disabled'}>↷ Повтор</button><button data-ws="test">Практика ↗</button></div></div>${this.lock?'<div class="ws-notice">Закрытый парк. Разрешены тормозной баланс, усилие, давление и TC. <button data-ws="unlock">Отменить квалификацию и снять блокировку</button></div>':''}${this.message?`<p role="status" class="ws-notice">${esc(this.message)}</p>`:''}<p id="ws-live-status" role="status" class="ws-live-status"></p><div class="ws-layout"><nav aria-label="Разделы тюнинга">${SECTIONS.map(([id,n],i)=>`<button data-ws="tab" data-tab="${id}" aria-current="${id===this.section?'page':'false'}"><small>${String(i+1).padStart(2,'0')}</small>${n}</button>`).join('')}</nav><main class="ws-content"><p class="screen-kicker">${title}</p>${content}</main>${this.side()}</div><footer class="ws-footer"><small>Текущий сетап сохраняется автоматически · ${esc(trackById(this.trackId()).name)}</small><button class="btn primary" data-ws="tab" data-tab="saved">Библиотека сетапов</button></footer>`;
    this.root.scrollTop=scroll;
    const sectionRail = this.root.querySelector('.ws-layout > nav');
    if (sectionRail && sectionRail.scrollWidth > sectionRail.clientWidth) {
      sectionRail.scrollLeft = sectionScroll;
      const activeTab = sectionRail.querySelector('[aria-current=page]').getBoundingClientRect();
      const railBounds = sectionRail.getBoundingClientRect();
      if (activeTab.left < railBounds.left) sectionRail.scrollLeft += activeTab.left - railBounds.left;
      if (activeTab.right > railBounds.right) sectionRail.scrollLeft += activeTab.right - railBounds.right;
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
    if(id==='tab'){this.editKey=null;this.persist();this.section=b.dataset.tab;this.root.scrollTop=0;this.render();}
    if(id==='mode'){this.mode=b.dataset.mode;this.render();}
    if(id==='preset')this.commit(preset(this.spec,this.draft,b.dataset.preset,this.trackId()));
    if(id==='reset-param'){const s=clone(this.draft);s.values[b.dataset.key]=factorySetup(this.spec).values[b.dataset.key];this.commit(s);}
    if(id==='factory'){
      if(!await confirmAction({title:'Вернуть заводские регулировки?',message:'Именованные сетапы и установленные пакеты сохранятся.',accept:'Сбросить регулировки'}))return;
      const s=factorySetup(this.spec);s.installed=clone(this.draft.installed);this.commit(s);
    }
    if(id==='undo'||id==='redo'){const from=id==='undo'?this.undo:this.redo,to=id==='undo'?this.redo:this.undo;if(from.length){to.push(clone(this.draft));this.draft=from.pop();this.persist();this.render();}}
    if(id==='save'){
      if(this.entry().saved.length>=30){notify('В библиотеке уже 30 сетапов.','error');return;}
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
    this.hub.innerHTML=`<header class="screen-head"><div><p class="screen-kicker">Гоночный уик-энд</p><h2>${esc(event?.title||'Гоночный уик-энд')}</h2><p class="screen-desc">Практика → инспекция → квалификация → гонка · ${esc(spec.name)} · ${esc(trackById(event?.trackId||m.s.trackId).name)}</p></div><button class="btn ghost" data-ws="competition-back">← Карьера</button></header><div class="competition-grid"><article><span>01 / ПРАКТИКА</span><h3>Изучи трассу</h3><p>Без наград и влияния на карьерную статистику. Настрой машину и собери измерения.</p><button class="btn ghost" data-ws="competition-practice">Выехать на практику</button></article><article><span>02 / ИНСПЕКЦИЯ</span><h3 class="${res.ok?'pass':'fail'}">${res.ok?'Допущен':'Не допущен'}</h3><p>${rule.name}</p>${res.checks.filter(x=>!x.ok).map(x=>`<p class="fail">${esc(x.name)}: ${esc(x.detail)}</p>`).join('')}<button class="btn ghost" data-ws="competition-tune">Осмотр и настройки</button></article><article><span>03 / КВАЛИФИКАЦИЯ</span><h3>${rule.attempts} быстрых круга · ${rule.qualiSeconds/60} мин</h3><p>Лучший действительный круг определяет место. Срезка или сброс машины аннулируют текущую попытку. ИИ едет свои круги на трассе.</p><p>${rule.parc?'Закрытый парк включается на старте квалификации. Заблокированы детали, двигатель, передачи, дифференциал, подвеска, состав и аэродинамика. Разрешены TC, давление и тормоза.':'Закрытого парка нет. При изменении сетапа результат квалификации отменяется.'}</p><button class="btn primary" data-ws="competition-quali" ${res.ok?'':'disabled'}>Начать квалификацию</button></article><article><span>04 / ГОНКА</span><h3>${qualified?'Стартовая решётка готова':rule.parc?'Нужна квалификация':'Без квалификации — последний ряд'}</h3><button class="btn primary" data-ws="competition-race" ${res.ok&&(!rule.parc||qualified)?'':'disabled'}>На старт</button></article></div>${qualified?`<div class="ws-table-wrap"><table><thead><tr><th>Место</th><th>Пилот</th><th>Машина</th><th>Чистый круг</th><th>Отрыв</th></tr></thead><tbody>${this.grid.rows.map(r=>`<tr><td>${r.position}</td><td>${esc(r.name)}</td><td>${esc(r.car)}</td><td>${time(r.best)}</td><td>${r.gap===null?'—':'+'+(r.gap/1000).toFixed(3)}</td></tr>`).join('')}</tbody></table></div>`:''}`;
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
    await m.startRace({workshopApproved:true,sessionKind:kind});
  }
  completeSession(){const m=this.menu,r=m.race,kind=m.sessionKind;if(!kind)return false;
    this.sessionReport={event:m.activeCareerEventId,car:m.s.car,track:r.track.id,kind,best:r.player?.validBest||0,laps:r.player?.lapsDone||0};
    const telemetry=r.telemetry;if(telemetry){telemetry.bestLap=r.player.validBest||0;telemetry.laps=clone(r.player.lapTimes);this.tests.push(telemetry);if(this.tests.length>8)this.tests.shift();}
    if(kind==='qualifying'){const setup=activeSetup(m.career,specById(m.s.car));this.grid={eventId:m.activeCareerEventId,fingerprint:setupFingerprint(m.s.car,r.track.id,setup),rows:qualifyingGrid(r.cars)};}
    m.sessionKind='';this.sessionBanner.hidden=true;r.toMenu();
    if(m.activeCareerEventId)this.competition();else {this.open(m.s.car,'telemetry');}
    return true;
  }
}
