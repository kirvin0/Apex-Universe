import { AssemblyViewer } from './engineering-viewer.js';
import { EngineeringBench, BENCH_MODES } from './engineering-bench.js';
import { engineeringProfile, thermalStatus } from './engineering.js';
import { factorySetup } from './tuning.js';

const esc=value=>String(value).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'})[c]);
const clamp=(value,min,max)=>Math.max(min,Math.min(max,value));
const SENSOR_NAMES={coolant:'Охлаждение',oil:'Масло мотора',gearbox:'Масло коробки',clutch:'Сцепление',brakes:'Тормоза',damperF:'Амортизаторы · П',damperR:'Амортизаторы · З',motor:'Электромотор',inverter:'Инвертор'};
const moduleFor=section=>section==='dyno'?'engine':['engine','gearing','suspension'].includes(section)?section:'chassis';
const modeFor=section=>section==='suspension'?'suspension':section==='gearing'||section==='chassis'?'gearing':'pull';

/** Owns only workshop presentation and an explicitly running rig, never the wallet or race. */
export class EngineeringLab {
  constructor() {
    this.element=document.createElement('section');this.element.className='engineering-lab';
    this.exploded=false;this.heat=false;this.speed=1;this.running=false;this.lastRuns=new Map();
    this.onVisibility=()=>{if(document.hidden)this.pause();};
    document.addEventListener('visibilitychange',this.onVisibility);
    this.element.addEventListener('click',event=>{
      const button=event.target.closest('[data-lab]');if(!button||button.disabled)return;
      const action=button.dataset.lab;
      if(action==='run'){this.running?this.pause():this.start();return;}
      if(action==='reset'){this.pause();this.bench.reset();this.stockFrame=null;this.draw();return;}
      if(action==='explode')this.exploded=!this.exploded;
      if(action==='heat')this.heat=!this.heat;
      if(action==='view')this.viewer?.resetView();
      if(action==='compare'){
        this.pause();const stock=new EngineeringBench(this.spec,factorySetup(this.spec),{mode:this.bench.mode,ambient:this.ambient});
        this.stockFrame=stock.step(this.bench.elapsed);this.draw();return;
      }
      this.draw();
    });
    this.element.addEventListener('change',event=>{
      if(event.target.id==='lab-mode'){this.pause();this.mode=event.target.value;this.newBench();this.renderControls();this.draw();}
      if(event.target.id==='lab-speed')this.speed=Number(event.target.value);
      if(event.target.id==='lab-ambient'){this.pause();this.ambient=Number(event.target.value);this.newBench();this.draw();}
    });
  }
  mount(host,{spec,tuned,setup,section}) {
    const signature=JSON.stringify([spec.id,setup]);
    const changed=this.signature!==signature,sectionChanged=this.section!==section;
    if(changed||sectionChanged)this.pause();
    if(this.spec?.id!==spec.id){this.viewer?.dispose();this.viewer=null;this.element.querySelector('.lab-viewer')?.replaceChildren();}
    this.spec=spec;this.tuned=tuned;this.setup=setup;this.profile=engineeringProfile(spec);this.section=section;
    if(changed||!this.bench){this.pause();this.signature=signature;this.ambient??=25;this.mode=modeFor(section);this.newBench();}
    else if(sectionChanged&&section!=='dyno'&&modeFor(section)!==this.mode){this.pause();this.mode=modeFor(section);this.newBench();}
    host.append(this.element);
    this.element.classList.toggle('lab-compact',section!=='dyno');
    if(!this.element.querySelector('.lab-viewer'))this.build();
    if(!this.viewer){
      try{this.viewer=new AssemblyViewer({container:this.element.querySelector('.lab-viewer'),spec,section:this.viewerSection(),setup});}
      catch(error){this.element.querySelector('.lab-viewer').innerHTML='<p class="lab-fallback">3D-осмотр недоступен. Настройки, датчики и испытания работают.</p>';}
    }
    this.renderControls();this.draw();
  }
  viewerSection(){return this.section==='dyno'?BENCH_MODES.find(m=>m.id===this.mode).section:moduleFor(this.section);}
  newBench(){this.bench=new EngineeringBench(this.tuned,this.setup,{mode:this.mode,ambient:this.ambient});this.stockFrame=null;this.priorRun=this.lastRuns.get(`${this.spec.id}:${this.mode}`);}
  build() {
    this.element.innerHTML=`<div class="lab-stage"><div class="lab-stage-caption"><span>APEX ENGINEERING</span><b id="lab-assembly-name"></b></div><div class="lab-viewer" aria-label="Отдельный агрегат в 3D"></div><div class="lab-stage-bottom"><span>Перетащи для осмотра · колесо — масштаб</span><div><button data-lab="view" aria-label="Сбросить ракурс агрегата">↺</button><button data-lab="explode" aria-pressed="false">Разобрать</button><button data-lab="heat" aria-pressed="false">Теплокарта</button></div></div></div>
      <div class="lab-dashboard"><div class="lab-dashboard-head"><div><span class="screen-kicker">ИСПЫТАНИЕ АГРЕГАТА</span><h3>Испытательный стенд</h3></div><span class="lab-state" id="lab-state" role="status">Готов к запуску</span></div><div class="lab-controls"><label>Программа<select id="lab-mode">${BENCH_MODES.map(mode=>`<option value="${mode.id}">${mode.name}</option>`).join('')}</select></label><label>Температура воздуха<select id="lab-ambient"><option value="15">15 °C</option><option value="25">25 °C</option><option value="35">35 °C</option><option value="40">40 °C</option></select></label><label>Время модели<select id="lab-speed"><option value="1">×1</option><option value="4">×4</option><option value="8">×8</option></select></label></div><p id="lab-mode-description" class="lab-description"></p>
      <div class="lab-actions"><button class="btn primary" data-lab="run">Запустить стенд</button><button class="btn ghost" data-lab="reset">Сбросить</button><button class="btn ghost" data-lab="compare">Сравнить с заводским</button><span id="lab-time">0 / 18 с</span></div><progress id="lab-progress" max="1" value="0" aria-label="Прогресс испытания"></progress>
      <div class="lab-readouts"><div><small>На валу · модель</small><b><span data-lab-value="power">0</span> <i>кВт</i></b></div><div><small>Крутящий момент</small><b><span data-lab-value="torque">0</span> <i>Н·м</i></b></div><div><small>Частота вращения</small><b><span data-lab-value="rpm">0</span> <i>об/мин</i></b></div><div><small>Отдача агрегата</small><b><span data-lab-value="output">100</span> <i>%</i></b></div></div>
      <div id="lab-sensors" class="lab-sensors"></div><figure class="lab-chart"><figcaption><b>История нагрузки</b><span><i></i>Мощность <i></i><span id="lab-chart-sensor">Охлаждение</span></span></figcaption><svg viewBox="0 0 640 130" role="img" aria-label="Изменение мощности и температуры за время испытания"><path d="M0 30H640M0 70H640M0 110H640" class="lab-grid"/><polyline id="lab-power-line"/><polyline id="lab-heat-line"/></svg><div class="lab-chart-scale"><span>Начало</span><span id="lab-chart-duration"></span></div></figure><div id="lab-comparison" class="lab-comparison" hidden></div><p class="lab-model-note">Стенд рассчитывает работу игровой модели под заданной нагрузкой. Температуры влияют на отдачу, тормоза и амортизаторы в гонке. Результат не является измерением реального автомобиля. Испытания бесплатны и не дают карьерных наград.</p></div>`;
    const overlay=document.createElement('div');overlay.className='lab-overlay-metrics';
    overlay.innerHTML='<div><span id="lab-overlay-temp">25.0 °C</span><small id="lab-overlay-sensor">Охлаждение</small></div><div><span id="lab-overlay-power">0.0 кВт</span><small>На валу · модель</small></div><div><span id="lab-overlay-output">100%</span><small>Отдача агрегата</small></div>';
    this.element.querySelector('.lab-stage').append(overlay);
  }
  sensorKeys() {
    const common=this.profile.electric?['motor','inverter','coolant','gearbox']:['coolant','oil','gearbox','clutch'];
    return [...common,'brakes','damperF','damperR'];
  }
  renderControls() {
    this.element.querySelector('#lab-mode').value=this.mode;
    this.element.querySelector('#lab-speed').value=String(this.speed);
    this.element.querySelector('#lab-ambient').value=String(this.ambient);
    this.element.querySelector('#lab-mode-description').textContent=BENCH_MODES.find(m=>m.id===this.mode).description;
    const profile=this.profile,section=this.viewerSection();
    const engine=profile.electric?'Электропривод':`${profile.engine.name} · ${profile.engine.displacementLitres} л`;
    this.element.querySelector('#lab-assembly-name').textContent=`${this.spec.name} / ${section==='engine'?engine:section==='gearing'?profile.transmission.type:section==='suspension'?'Подвеска':'Ходовая часть'}`;
    this.element.querySelector('#lab-sensors').innerHTML=this.sensorKeys().map(key=>`<div class="lab-sensor" data-sensor="${key}"><span>${SENSOR_NAMES[key]}</span><strong><b>25</b> °C</strong><i><span></span></i></div>`).join('');
    this.element.querySelector('[data-lab=compare]').disabled=this.bench.elapsed<1;
  }
  draw() {
    if(!this.bench||!this.element.querySelector('#lab-state'))return;
    const frame=this.bench.frame(),thermal=frame.thermal,status=thermalStatus(this.spec,thermal);
    const text={power:frame.elapsed?frame.powerKw.toFixed(1):'0.0',torque:frame.elapsed?Math.round(frame.torqueNm):0,rpm:frame.elapsed?Math.round(frame.rpm):0,output:Math.round(thermal.powerFactor*100)};
    for(const [key,value] of Object.entries(text))this.element.querySelector(`[data-lab-value="${key}"]`).textContent=value;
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
    this.element.querySelector('#lab-time').textContent=`${frame.elapsed.toFixed(1)} / ${frame.duration} с`;
    this.element.querySelector('#lab-progress').value=frame.elapsed/frame.duration;
    this.element.querySelector('#lab-chart-duration').textContent=`${frame.duration} с`;
    this.element.querySelector('[data-lab=compare]').disabled=frame.elapsed<1;
    for(const key of ['explode','heat'])this.element.querySelector(`[data-lab="${key}"]`).setAttribute('aria-pressed',String(key==='heat'?this.heat:this.exploded));
    const heatKey=this.viewerSection()==='suspension'?'damperF':this.viewerSection()==='gearing'?'gearbox':this.profile.electric?'motor':'coolant';
    this.element.querySelector('#lab-chart-sensor').textContent=SENSOR_NAMES[heatKey];
    this.element.querySelector('#lab-overlay-temp').textContent=`${thermal[heatKey].toFixed(1)} °C`;
    this.element.querySelector('#lab-overlay-sensor').textContent=SENSOR_NAMES[heatKey];
    this.element.querySelector('#lab-overlay-power').textContent=`${text.power} кВт`;
    this.element.querySelector('#lab-overlay-output').textContent=`${text.output}%`;
    const maxPower=Math.max(1,...this.bench.samples.map(s=>s.powerKw));
    this.element.querySelector('#lab-power-line').setAttribute('points',this.bench.samples.map(s=>`${(s.t/frame.duration*640).toFixed(1)},${(120-s.powerKw/maxPower*105).toFixed(1)}`).join(' '));
    this.element.querySelector('#lab-heat-line').setAttribute('points',this.bench.samples.map(s=>`${(s.t/frame.duration*640).toFixed(1)},${(120-clamp(s[heatKey]/180,0,1)*105).toFixed(1)}`).join(' '));
    const previous=this.stockFrame||this.priorRun;
    const box=this.element.querySelector('#lab-comparison');box.hidden=!previous;
    if(previous)box.innerHTML=`<b>${this.stockFrame?'Заводская конфигурация на том же времени':'Предыдущее завершённое испытание'}</b><span>Отдача: ${Math.round(previous.thermal.powerFactor*100)}% → ${Math.round(thermal.powerFactor*100)}%</span><span>${esc(SENSOR_NAMES[heatKey])}: ${previous.thermal[heatKey].toFixed(1)} → ${thermal[heatKey].toFixed(1)} °C</span>`;
    this.viewer?.setState({section:this.viewerSection(),setup:this.setup,telemetry:{...thermal,rpm:frame.elapsed?frame.rpm:0,gear:frame.gear,suspensionPhase:frame.suspensionPhase},heat:this.heat,exploded:this.exploded,running:this.running});
  }
  start() {
    if(this.bench.frame().finished){this.priorRun=this.lastRuns.get(`${this.spec.id}:${this.mode}`);this.bench.reset();this.stockFrame=null;}
    // A paused factory snapshot describes one instant, not the subsequent running trace.
    this.stockFrame=null;
    this.running=true;this.previousTime=null;
    const tick=now=>{
      if(!this.running)return;
      const dt=this.previousTime===null?0:Math.min(.1,(now-this.previousTime)/1000);this.previousTime=now;
      const frame=this.bench.step(dt*this.speed);
      if(!this.lastDraw||now-this.lastDraw>100||frame.finished){this.draw();this.lastDraw=now;}
      if(frame.finished){this.running=false;this.lastRuns.set(`${this.spec.id}:${this.mode}`,frame);this.draw();this.raf=null;}
      else this.raf=requestAnimationFrame(tick);
    };
    this.raf=requestAnimationFrame(tick);this.draw();
  }
  pause(){this.running=false;if(this.raf!=null)cancelAnimationFrame(this.raf);this.raf=null;if(this.bench)this.draw();}
  suspend(){this.pause();this.viewer?.dispose();this.viewer=null;this.element.querySelector('.lab-viewer')?.replaceChildren();}
  dispose(){this.suspend();document.removeEventListener('visibilitychange',this.onVisibility);this.element.remove();}
}
