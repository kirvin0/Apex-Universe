import { AssemblyViewer } from './engineering-viewer.js';
import { EngineeringBench, BENCH_MODES, BENCH_LIVE_VALUES } from './engineering-bench.js';
import { engineeringProfile, thermalStatus } from './engineering.js';
import { factorySetup } from './tuning.js';

const esc=value=>String(value).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'})[c]);
const clamp=(value,min,max)=>Math.max(min,Math.min(max,value));
const SENSOR_NAMES={coolant:'Охлаждение',oil:'Масло двигателя',gearbox:'Масло коробки',clutch:'Сцепление',brakes:'Тормоза',damperF:'Передние амортизаторы',damperR:'Задние амортизаторы',motor:'Электромотор',inverter:'Инвертор'};
const moduleFor=section=>section==='dyno'?'engine':['engine','gearing','suspension','brakes'].includes(section)?section:'chassis';
const modeFor=section=>section==='suspension'?'suspension':['gearing','chassis','brakes'].includes(section)?'gearing':'pull';

/** Owns only workshop presentation and an explicitly running rig, never the wallet or race. */
export class EngineeringLab {
  constructor() {
    this.element=document.createElement('section');this.element.className='engineering-lab';
    this.exploded=false;this.heat=false;this.working=false;this.workingTouched=false;this.speed=1;this.running=false;this.lastRuns=new Map();
    this.onVisibility=()=>{if(document.hidden)this.pause();};
    document.addEventListener('visibilitychange',this.onVisibility);
    this.element.addEventListener('click',event=>{
      const button=event.target.closest('[data-lab]');if(!button||button.disabled)return;
      const action=button.dataset.lab.replace(/^compact-/,'');
      if(action==='run'){this.running?this.pause():this.start();return;}
      if(action==='reset'){this.pause();this.bench.reset();this.stockFrame=null;this.liveMessage='';this.working=false;this.workingTouched=false;this.draw();return;}
      if(action==='explode')this.exploded=!this.exploded;
      if(action==='heat')this.heat=!this.heat;
      if(action==='working'){this.working=!this.working;this.workingTouched=true;}
      if(action==='vehicle'||action==='aggregate'){
        this.pause();
        if(action==='vehicle'){if(this.mode!=='vehicle')this.aggregateMode=this.mode;this.mode='vehicle';}
        else this.mode=this.aggregateMode||'pull';
        this.newBench();this.renderControls();this.draw();return;
      }
      if(action==='view')this.viewer?.resetView();
      if(action==='compare'){
        if(this.bench.controlChanges.length){this.liveMessage='Для сравнения с заводскими настройками сбросьте стенд и запустите испытание заново.';this.draw();return;}
        this.pause();const stock=new EngineeringBench(this.spec,factorySetup(this.spec),{mode:this.bench.mode,ambient:this.ambient});
        this.stockFrame=stock.step(this.bench.elapsed);this.draw();return;
      }
      this.draw();
    });
    this.element.addEventListener('change',event=>{
      if(event.target.dataset?.liveValue){this.setLiveValues({[event.target.dataset.liveValue]:Number(event.target.value)});return;}
      if(event.target.id==='lab-mode'){this.pause();this.mode=event.target.value;this.newBench();this.renderControls();this.draw();}
      if(event.target.id==='lab-speed')this.speed=Number(event.target.value);
      if(event.target.id==='lab-ambient'){this.pause();this.ambient=Number(event.target.value);this.newBench();this.draw();}
    });
  }
  mount(host,{spec,tuned,setup,section,onSetupChange,modelFactory}) {
    const signature=JSON.stringify([spec.id,setup]);
    const changed=this.signature!==signature,sectionChanged=this.section!==section;
    if(changed||sectionChanged)this.pause();
    if(this.spec?.id!==spec.id){this.viewer?.dispose();this.viewer=null;this.element.querySelector('.lab-viewer')?.replaceChildren();}
    this.spec=spec;this.tuned=tuned;this.setup=setup;this.profile=engineeringProfile(spec);this.section=section;
    this.onSetupChange=onSetupChange;this.modelFactory=modelFactory;
    if(changed||!this.bench){this.pause();this.signature=signature;this.ambient??=25;this.mode=modeFor(section);this.newBench();}
    else if(sectionChanged&&section!=='dyno'&&modeFor(section)!==this.mode){this.pause();this.mode=modeFor(section);this.newBench();}
    host.append(this.element);
    this.element.classList.toggle('lab-compact',section!=='dyno');
    if(!this.element.querySelector('.lab-viewer'))this.build();
    if(!this.viewer){
      try{this.viewer=new AssemblyViewer({container:this.element.querySelector('.lab-viewer'),spec,section:this.viewerSection(),setup,modelFactory:this.modelFactory});}
      catch(error){this.element.querySelector('.lab-viewer').innerHTML='<p class="lab-fallback">3D-осмотр недоступен. Настройки, датчики и испытания работают.</p>';}
    }
    this.renderControls();this.draw();
  }
  viewerSection(){return this.section==='dyno'?BENCH_MODES.find(m=>m.id===this.mode).section:moduleFor(this.section);}
  runKey(){return `${this.spec.id}:${this.mode}:${this.ambient}`;}
  newBench(){this.bench=new EngineeringBench(this.tuned,this.setup,{mode:this.mode,ambient:this.ambient});this.stockFrame=null;this.liveMessage='';this.working=false;this.workingTouched=false;this.priorRun=this.lastRuns.get(this.runKey());}
  setLiveValues(values) {
    const before=this.bench.controlChanges.at(-1);
    const accepted=this.bench.setLiveValues(values,{acceptSetup:next=>this.onSetupChange?.(next,{source:'bench-live',keys:Object.keys(values)})});
    if(!accepted)this.liveMessage='Сейчас нельзя применить эти настройки.';
    else if(this.bench.controlChanges.at(-1)!==before){
      this.setup=this.bench.setup;this.signature=JSON.stringify([this.spec.id,this.setup]);
      this.stockFrame=null;this.priorRun=null;this.liveMessage=this.running?'Настройки применены. Испытание продолжается.':'Настройки применены.';
    }
    this.syncLiveControls();this.draw();return accepted;
  }
  syncLiveControls(){
    for(const key of Object.keys(BENCH_LIVE_VALUES)){
      const value=this.setup.values[key];this.element.querySelector(`[data-live-value="${key}"]`).value=String(value);
      this.element.querySelector(`[data-live-output="${key}"]`).textContent=`${Math.round(key==='ecu'?value*100:value)}%`;
    }
    this.element.querySelector('#lab-live-message').textContent=this.liveMessage||'';
  }
  build() {
    this.element.innerHTML=`<div class="lab-visual"><div class="lab-stage"><div class="lab-stage-caption"><span>APEX ENGINEERING</span><b id="lab-assembly-name"></b></div><div class="lab-viewer" aria-label="Отдельный агрегат в 3D"></div><div class="lab-stage-bottom"><span>Перетащи для осмотра · колесо — масштаб</span><div><button data-lab="view" aria-label="Сбросить ракурс агрегата">↺</button><button data-lab="working" aria-pressed="false" aria-describedby="lab-motion-note">В работе</button><button data-lab="explode" aria-pressed="false">Разобрать</button><button data-lab="heat" aria-pressed="false">Теплокарта</button></div></div></div><div class="lab-operation-panel"><p id="lab-motion-note" class="lab-motion-note">Движение замедлено и показано схематично, не в реальных об/мин.</p><dl id="lab-operation" class="lab-operation" aria-label="Работа агрегата"></dl><div class="lab-compact-controls"><p id="lab-compact-mode" class="lab-description"></p><div class="lab-compact-actions"><button class="btn primary" data-lab="compact-run">Запустить стенд</button><button class="btn ghost" data-lab="compact-reset">Сбросить</button><span id="lab-compact-time">0 / 18 с</span></div><span class="lab-state" id="lab-compact-state" role="status">Готов к запуску</span></div></div></div>
      <div class="lab-dashboard"><div class="lab-dashboard-head"><div><span class="screen-kicker">ИСПЫТАНИЕ АГРЕГАТА</span><h3>Испытательный стенд</h3></div><span class="lab-state" id="lab-state" role="status">Готов к запуску</span></div><div class="lab-controls"><label>Программа<select id="lab-mode">${BENCH_MODES.map(mode=>`<option value="${mode.id}">${mode.name}</option>`).join('')}</select></label><label>Температура воздуха<select id="lab-ambient"><option value="15">15 °C</option><option value="25">25 °C</option><option value="35">35 °C</option><option value="40">40 °C</option></select></label><label>Время модели<select id="lab-speed"><option value="1">×1</option><option value="4">×4</option><option value="8">×8</option></select></label></div><p id="lab-mode-description" class="lab-description"></p>
      <div class="lab-actions"><button class="btn primary" data-lab="run">Запустить стенд</button><button class="btn ghost" data-lab="reset">Сбросить</button><button class="btn ghost" data-lab="compare">Сравнить с заводским</button><span id="lab-time">0 / 18 с</span></div><progress id="lab-progress" max="1" value="0" aria-label="Прогресс испытания"></progress>
      <div class="lab-readouts"><div><small>На двигателе</small><b><span data-lab-value="powerHp">0</span> <i>л.с.</i></b><small><span data-lab-value="power">0</span> кВт</small></div><div><small>На колёсах</small><b><span data-lab-value="wheelPowerHp">0</span> <i>л.с.</i></b><small><span data-lab-value="wheelPower">0</span> кВт</small></div><div><small>Обороты</small><b><span data-lab-value="rpm">0</span> <i>об/мин</i></b></div><div><small>Мощность с учётом нагрева</small><b><span data-lab-value="output">100</span> <i>%</i></b></div></div>
      <div id="lab-sensors" class="lab-sensors"></div><figure class="lab-chart"><figcaption><b>История нагрузки</b><span><i></i>Мощность <i></i><span id="lab-chart-sensor">Охлаждение</span></span></figcaption><svg viewBox="0 0 640 130" role="img" aria-label="Изменение мощности и температуры за время испытания"><path d="M0 30H640M0 70H640M0 110H640" class="lab-grid"/><polyline id="lab-power-line"/><polyline id="lab-heat-line"/></svg><div class="lab-chart-scale"><span>Начало</span><span id="lab-chart-duration"></span></div></figure><div id="lab-comparison" class="lab-comparison" hidden></div><p class="lab-model-note">Стенд рассчитывает работу игровой модели под заданной нагрузкой. Температуры влияют на отдачу, тормоза и амортизаторы в гонке. Результат не является измерением реального автомобиля. Испытания бесплатны и не дают карьерных наград.</p></div>`;
    const overlay=document.createElement('div');overlay.className='lab-overlay-metrics';
    overlay.innerHTML='<div><span id="lab-overlay-temp">25.0 °C</span><small id="lab-overlay-sensor">Охлаждение</small></div><div><span id="lab-overlay-power">0 л.с.</span><small id="lab-overlay-power-label">На двигателе · 0 кВт</small></div><div><span id="lab-overlay-output">100%</span><small>С учётом нагрева</small></div>';
    this.element.querySelector('.lab-stage').append(overlay);
    const viewSwitch=document.createElement('div');viewSwitch.className='lab-view-switch';viewSwitch.id='lab-view-switch';
    viewSwitch.setAttribute('role','group');viewSwitch.setAttribute('aria-label','Что показать на стенде');
    viewSwitch.innerHTML='<button data-lab="aggregate" aria-pressed="true">Агрегат</button><button data-lab="vehicle" aria-pressed="false">Машина целиком</button>';
    this.element.querySelector('.lab-visual').prepend(viewSwitch);
    const liveControls=document.createElement('details');liveControls.className='lab-live-controls';
    liveControls.innerHTML=`<summary>Настройки стенда</summary>${Object.entries(BENCH_LIVE_VALUES).map(([key,rule])=>`<label><span>${rule.label}<output data-live-output="${key}"></output></span><input type="range" data-live-value="${key}" min="${rule.min}" max="${rule.max}" step="${rule.step}" aria-label="${rule.label}"></label>`).join('')}<p>Эти настройки можно менять во время испытания. Для замены деталей сначала остановите стенд.</p><p id="lab-live-message" role="status"></p>`;
    this.element.querySelector('.lab-stage').append(liveControls);
    const history=document.createElement('ol');history.id='lab-control-history';history.className='lab-control-history';history.setAttribute('aria-label','Изменения настроек');
    this.element.querySelector('.lab-chart').after(history);
    this.element.querySelector('.lab-chart svg').insertAdjacentHTML('beforeend','<g id="lab-control-marks"></g>');
    const powerNote=document.createElement('p');powerNote.className='lab-power-note';
    powerNote.textContent='Мощность рассчитывает игра. На колёсах учтены потери в коробке и приводе.';
    this.element.querySelector('.lab-readouts').after(powerNote);
    const result=document.createElement('section');result.id='lab-power-result';result.className='lab-power-result';result.hidden=true;
    this.element.querySelector('.lab-operation-panel').append(result);
    const rpmChart=document.createElement('figure');rpmChart.id='lab-rpm-chart';rpmChart.className='lab-rpm-chart';rpmChart.hidden=true;
    rpmChart.innerHTML='<figcaption><b>Мощность по оборотам</b><span><i></i>На двигателе <i></i>На колёсах</span></figcaption><svg viewBox="0 0 640 220" role="img" aria-label="Расчётная мощность двигателя и колёс в лошадиных силах по оборотам"></svg>';
    powerNote.after(rpmChart);
  }
  sensorKeys() {
    const section=this.viewerSection();
    if(section==='suspension')return ['damperF','damperR'];
    if(section==='chassis'||section==='brakes')return ['brakes'];
    if(section==='gearing')return this.profile.electric?['gearbox']:['gearbox','clutch'];
    const keys=this.profile.electric?['motor','inverter','coolant']:['coolant','oil'];
    return section==='vehicle'?[...keys,'gearbox']:keys;
  }
  heatSensor(){return this.sensorKeys()[0];}
  operationReadouts(frame) {
    const section=this.viewerSection(),active=frame.elapsed>0,thermal=frame.thermal;
    const entry=(key,label,value,unit='')=>({key,label,value:String(value),unit});
    const rpm=active?Math.round(frame.rpm):0,percent=value=>Math.round((active?value:0)*100);
    const gear=entry('gear',this.profile.electric?'Редуктор':'Передача',this.profile.electric?'Фиксированная':active?frame.gear:'—');
    if(section==='gearing')return this.profile.electric?[gear,entry('rpm','Обороты роторов',rpm,'об/мин'),entry('throttle','Запрос тяги',percent(frame.throttle),'%')]:
      [gear,entry('shift','Переключение',!active?'Ожидание':frame.shifting?'Смена передачи':'Передача включена'),entry('rpm','Входной вал',rpm,'об/мин'),entry('clutch','Пробуксовка сцепления',percent(frame.slip),'%')];
    if(section==='suspension')return [entry('road','Нагрузка от неровностей',active?frame.roadLoad.toFixed(2):'0.00','×'),entry('axles','Оси на стенде',active&&this.mode==='suspension'?'Передняя + задняя':'Без неровностей'),entry('damping','Отдача амортизаторов',Math.round(thermal.damperFactor*100),'%')];
    if(section==='chassis'||section==='brakes')return [entry('speed','Скорость стенда',active?frame.speedKmh.toFixed(1):'0.0','км/ч'),entry('brake','Торможение',percent(frame.brake),'%'),entry('brakeFactor','Отдача тормозов',Math.round(thermal.brakeFactor*100),'%'),gear];
    if(section==='vehicle')return [entry('speed','Скорость роликов',active?frame.speedKmh.toFixed(1):'0.0','км/ч'),gear,entry('rpm','Обороты двигателя',rpm,'об/мин'),entry('wheelPower','Мощность на колёсах',active?frame.wheelPowerHp.toFixed(1):'0.0','л.с.')];
    const result=[entry('rpm',this.profile.electric?'Обороты роторов':'Обороты коленвала',rpm,'об/мин'),entry('throttle',this.profile.electric?'Запрос тяги':'Газ',percent(frame.throttle),'%'),entry('fan','Настройка вентилятора',Math.round(clamp(Number.isFinite(this.setup?.values?.fanDuty)?this.setup.values.fanDuty:70,30,100)),'%')];
    if(this.profile.engine.turbo)result.push(entry('turbo','Турбина · схема',active&&frame.throttle>0?'Под нагрузкой':'Ожидание'));
    return result;
  }
  renderControls() {
    this.element.querySelector('#lab-mode').value=this.mode;
    this.element.querySelector('#lab-speed').value=String(this.speed);
    this.element.querySelector('#lab-ambient').value=String(this.ambient);
    this.element.querySelector('#lab-mode-description').textContent=BENCH_MODES.find(m=>m.id===this.mode).description;
    this.element.querySelector('#lab-compact-mode').textContent=BENCH_MODES.find(m=>m.id===this.mode).description;
    const profile=this.profile,section=this.viewerSection();
    const engine=profile.electric?'Электропривод':`${profile.engine.name} · ${profile.engine.displacementLitres} л`;
    this.element.querySelector('#lab-assembly-name').textContent=`${this.spec.name} / ${section==='engine'?engine:section==='gearing'?profile.transmission.type:section==='suspension'?'Подвеска':section==='brakes'?'Тормоза':section==='vehicle'?'Машина на роликах':'Ходовая часть'}`;
    this.element.querySelector('#lab-sensors').innerHTML=this.sensorKeys().map(key=>`<div class="lab-sensor" data-sensor="${key}"><span>${SENSOR_NAMES[key]}</span><strong><b>25</b> °C</strong><i><span></span></i></div>`).join('');
    this.element.querySelector('[data-lab=compare]').disabled=this.bench.elapsed<1||this.bench.controlChanges.length>0;
    this.element.querySelector('#lab-view-switch').hidden=this.section!=='dyno';
    for(const type of ['vehicle','aggregate'])this.element.querySelector(`[data-lab=${type}]`).setAttribute('aria-pressed',String((this.mode==='vehicle')===(type==='vehicle')));
    this.syncLiveControls();
  }
  draw() {
    if(!this.bench||!this.element.querySelector('#lab-state'))return;
    const frame=this.bench.frame(),thermal=frame.thermal,status=thermalStatus(this.spec,thermal);
    this.drawPowerPull(frame);
    const text={power:frame.elapsed?frame.powerKw.toFixed(1):'0.0',powerHp:frame.elapsed?frame.powerHp.toFixed(1):'0.0',wheelPower:frame.elapsed?frame.wheelPowerKw.toFixed(1):'0.0',wheelPowerHp:frame.elapsed?frame.wheelPowerHp.toFixed(1):'0.0',rpm:frame.elapsed?Math.round(frame.rpm):0,output:Math.round(thermal.powerFactor*100)};
    for(const [key,value] of Object.entries(text))this.element.querySelector(`[data-lab-value="${key}"]`).textContent=value;
    this.element.querySelector('#lab-operation').innerHTML=this.operationReadouts(frame).map(item=>`<div><dt>${esc(item.label)}</dt><dd>${esc(item.value)}${item.unit?` <small>${esc(item.unit)}</small>`:''}</dd></div>`).join('');
    for(const node of this.element.querySelectorAll('[data-sensor]')){
      const key=node.dataset.sensor,value=thermal[key]??25;
      node.querySelector('b').textContent=value.toFixed(1);
      node.querySelector('i>span').style.transform=`scaleX(${clamp(value/Math.max(150,this.profile.thermal?.hot?.[key]||150),0,1)})`;
      node.dataset.state=value>=(this.profile.thermal?.hot?.[key]||150)?'hot':value>=(this.profile.thermal?.warm?.[key]||110)?'warm':'normal';
    }
    const state=this.element.querySelector('#lab-state');
    const stateLabel=this.bench.elapsed===0?'Готов к запуску':`${frame.finished?'Испытание завершено':this.running?'Под нагрузкой':'Пауза'} · ${status.label}`;
    if(state.textContent!==stateLabel)state.textContent=stateLabel;
    state.dataset.state=status.level;
    const run=this.element.querySelector('[data-lab=run]');run.textContent=this.running?'Пауза':frame.finished?'Запустить заново':this.bench.elapsed>0?'Продолжить':'Запустить стенд';
    this.element.querySelector('[data-lab=compact-run]').textContent=run.textContent;
    this.element.querySelector('#lab-time').textContent=`${frame.elapsed.toFixed(1)} / ${frame.duration} с`;
    this.element.querySelector('#lab-compact-time').textContent=this.element.querySelector('#lab-time').textContent;
    const compactState=this.element.querySelector('#lab-compact-state');
    if(compactState.textContent!==stateLabel)compactState.textContent=stateLabel;
    compactState.dataset.state=status.level;
    this.element.querySelector('#lab-progress').value=frame.elapsed/frame.duration;
    this.element.querySelector('#lab-chart-duration').textContent=`${frame.duration} с`;
    const compare=this.element.querySelector('[data-lab=compare]');
    compare.disabled=frame.elapsed<1||frame.liveAdjusted;
    compare.title=frame.liveAdjusted?'После изменения настроек сбросьте стенд, чтобы сравнить с заводской машиной.':'';
    this.element.querySelector('#lab-live-message').textContent=this.liveMessage||'';
    for(const key of ['explode','heat','working'])this.element.querySelector(`[data-lab="${key}"]`).setAttribute('aria-pressed',String(key==='heat'?this.heat:key==='working'?this.working:this.exploded));
    const heatKey=this.heatSensor();
    this.element.querySelector('#lab-chart-sensor').textContent=SENSOR_NAMES[heatKey];
    this.element.querySelector('#lab-overlay-temp').textContent=`${thermal[heatKey].toFixed(1)} °C`;
    this.element.querySelector('#lab-overlay-sensor').textContent=SENSOR_NAMES[heatKey];
    this.element.querySelector('#lab-overlay-power').textContent=`${text.powerHp} л.с.`;
    this.element.querySelector('#lab-overlay-power-label').textContent=`На двигателе · ${text.power} кВт`;
    this.element.querySelector('#lab-overlay-output').textContent=`${text.output}%`;
    const maxPower=Math.max(1,...this.bench.samples.map(s=>s.powerKw));
    this.element.querySelector('#lab-power-line').setAttribute('points',this.bench.samples.map(s=>`${(s.t/frame.duration*640).toFixed(1)},${(120-s.powerKw/maxPower*105).toFixed(1)}`).join(' '));
    this.element.querySelector('#lab-heat-line').setAttribute('points',this.bench.samples.map(s=>`${(s.t/frame.duration*640).toFixed(1)},${(120-clamp(s[heatKey]/180,0,1)*105).toFixed(1)}`).join(' '));
    this.element.querySelector('#lab-control-marks').innerHTML=this.bench.controlChanges.map(change=>`<line x1="${change.t/frame.duration*640}" x2="${change.t/frame.duration*640}" y1="10" y2="120"><title>${change.t.toFixed(1)} с: изменение настроек</title></line>`).join('');
    this.element.querySelector('#lab-control-history').innerHTML=this.bench.controlChanges.map(change=>`<li><time>${change.t.toFixed(1)} с</time> ${Object.entries(change.values).map(([key,value])=>`${esc(BENCH_LIVE_VALUES[key].label)}: ${Math.round(key==='ecu'?value*100:value)}%`).join(', ')}</li>`).join('');
    const previous=frame.liveAdjusted?null:this.stockFrame||(this.priorRun?.ambient===this.ambient?this.priorRun:null);
    const box=this.element.querySelector('#lab-comparison');box.hidden=!previous;
    if(previous)box.innerHTML=`<b>${this.stockFrame?'Заводская настройка':'Предыдущее испытание'}: ${previous.elapsed.toFixed(1)} с, воздух ${previous.ambient} °C</b><span>Сейчас: ${frame.elapsed.toFixed(1)} с</span><span>Отдача: ${Math.round(previous.thermal.powerFactor*100)}% → ${Math.round(thermal.powerFactor*100)}%</span><span>${esc(SENSOR_NAMES[heatKey])}: ${previous.thermal[heatKey].toFixed(1)} → ${thermal[heatKey].toFixed(1)} °C</span>`;
    this.viewer?.setState({section:this.viewerSection(),setup:this.setup,modelFactory:this.modelFactory,telemetry:{...frame,...frame.input,...thermal,rpm:frame.elapsed?frame.rpm:0},heat:this.heat,exploded:this.exploded,working:this.working,running:this.running});
  }
  drawPowerPull(frame){
    const pull=this.mode==='pull'||this.mode==='vehicle',result=this.element.querySelector('#lab-power-result'),chart=this.element.querySelector('#lab-rpm-chart');
    result.hidden=!pull||!frame.finished;chart.hidden=!pull||frame.elapsed<=0;
    if(!pull)return;
    const peaks=this.bench.powerPeaks();
    if(frame.finished)result.innerHTML=`<h4>Итог проверки мощности</h4><p>Максимумы по записанным значениям. Расчёт игры.</p><dl><div><dt>На двигателе</dt><dd>${peaks.powerHp.toFixed(1)} л.с. <small>${peaks.powerKw.toFixed(1)} кВт</small></dd></div><div><dt>На колёсах</dt><dd>${peaks.wheelPowerHp.toFixed(1)} л.с. <small>${peaks.wheelPowerKw.toFixed(1)} кВт</small></dd></div><div><dt>Крутящий момент</dt><dd>${Math.round(peaks.torqueNm)} Н·м</dd></div></dl>`;
    if(frame.elapsed<=0)return;
    const maxRpm=Math.ceil(this.bench.model.redline/1000)*1000,maxHp=Math.max(50,Math.ceil(peaks.powerHp/50)*50);
    const x=rpm=>55+clamp(rpm/maxRpm,0,1)*570,y=hp=>175-clamp(hp/maxHp,0,1)*150;
    const samples=this.bench.samples.filter(sample=>Number.isFinite(sample.rpm)&&Number.isFinite(sample.powerHp)&&Number.isFinite(sample.wheelPowerHp));
    const points=key=>samples.map(sample=>`${x(sample.rpm).toFixed(1)},${y(sample[key]).toFixed(1)}`).join(' ');
    const grid=[0,.5,1].map(fraction=>`<path d="M55 ${y(maxHp*fraction)}H625"/><text x="47" y="${y(maxHp*fraction)+4}" text-anchor="end">${maxHp*fraction}</text><text x="${x(maxRpm*fraction)}" y="194" text-anchor="middle">${maxRpm*fraction}</text>`).join('');
    this.element.querySelector('#lab-rpm-chart svg').innerHTML=`<g class="lab-rpm-grid">${grid}</g><path class="lab-rpm-axis" d="M55 25V175H625"/><text x="15" y="16">л.с.</text><text x="625" y="214" text-anchor="end">об/мин</text><polyline class="lab-rpm-engine" points="${points('powerHp')}"/><polyline class="lab-rpm-wheel" points="${points('wheelPowerHp')}"/>`;
  }
  start() {
    if(this.running||globalThis.document?.hidden)return;
    if(this.bench.frame().finished){this.priorRun=this.lastRuns.get(this.runKey());this.bench.reset();this.stockFrame=null;this.liveMessage='';}
    // A paused factory snapshot describes one instant, not the subsequent running trace.
    this.stockFrame=null;
    if(!this.workingTouched)this.working=true;
    this.running=true;this.previousTime=null;
    const tick=now=>{
      if(!this.running)return;
      const dt=this.previousTime===null?0:Math.min(.1,(now-this.previousTime)/1000);this.previousTime=now;
      const frame=this.bench.step(dt*this.speed);
      if(!this.lastDraw||now-this.lastDraw>100||frame.finished){this.draw();this.lastDraw=now;}
      if(frame.finished){this.running=false;if(!frame.liveAdjusted)this.lastRuns.set(this.runKey(),frame);this.draw();this.raf=null;}
      else this.raf=requestAnimationFrame(tick);
    };
    this.raf=requestAnimationFrame(tick);this.draw();
  }
  pause(){this.running=false;if(this.raf!=null)cancelAnimationFrame(this.raf);this.raf=null;if(this.bench)this.draw();}
  suspend(){this.pause();this.viewer?.dispose();this.viewer=null;this.element.querySelector('.lab-viewer')?.replaceChildren();}
  dispose(){this.suspend();document.removeEventListener('visibilitychange',this.onVisibility);this.element.remove();}
}
