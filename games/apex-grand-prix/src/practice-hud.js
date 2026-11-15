import {captureEngineeringSample,practiceFocus,practiceMetrics} from './practice-engineering.js';

const FOCI=[['engine','Двигатель'],['gearing','Трансмиссия'],['suspension','Подвеска'],['chassis','Ходовая часть']];
const display=metric=>metric.value===null?'—':metric.unit==='°C'||metric.unit==='psi'?metric.value.toFixed(1):Math.round(metric.value).toLocaleString('ru-RU');

/** Presentation at the existing engineering-session 4Hz cadence; no private RAF. */
export class PracticeHud{
  constructor(root,onEnd){
    this.root=root;root.classList.add('practice-engineering-hud');
    root.innerHTML=`<header class="practice-hud-heading"><strong class="session-name">Практика</strong><span class="session-time"></span><button type="button" class="practice-hud-toggle" aria-expanded="true" aria-controls="practice-hud-data">Свернуть</button></header><p class="session-detail"></p><div id="practice-hud-data"><label class="practice-hud-focus">Проверяем<select aria-label="Датчики проверяемого агрегата">${FOCI.map(([id,name])=>`<option value="${id}">${name}</option>`).join('')}</select></label><div class="practice-hud-metrics">${Array.from({length:4},()=>'<div class="practice-hud-metric"><span></span><strong><b>—</b> <small></small></strong><i></i></div>').join('')}</div></div><footer class="practice-hud-footer"><small class="session-telemetry">Данные физики · 10 Гц</small><button type="button" class="practice-hud-end">Завершить сессию</button></footer>`;
    this.select=root.querySelector('select');this.toggle=root.querySelector('.practice-hud-toggle');
    this.cells=[...root.querySelectorAll('.practice-hud-metric')].map(node=>({node,label:node.querySelector('span'),value:node.querySelector('b'),unit:node.querySelector('small'),bar:node.querySelector('i')}));
    this.select.addEventListener('change',()=>{this.focus=this.select.value;if(this.record)this.record.focus=this.focus;this.draw();});
    this.toggle.addEventListener('click',()=>this.setCollapsed(!this.collapsed));
    root.querySelector('.practice-hud-end').addEventListener('click',onEnd);
  }
  setCollapsed(value){
    this.collapsed=value;this.root.dataset.collapsed=String(value);this.toggle.textContent=value?'Датчики':'Свернуть';this.toggle.setAttribute('aria-expanded',String(!value));
    this.root.querySelector('#practice-hud-data').hidden=value;
  }
  update({spec,record,player,remaining,kind,detail}){
    if(this.record!==record||this.spec?.id!==spec.id){
      this.focus=record?.focus||practiceFocus(spec,player.setup);this.select.value=this.focus;
      this.setCollapsed(globalThis.matchMedia?.('(max-height: 500px)').matches||false);
    }
    this.record=record;this.spec=spec;
    this.root.querySelector('.session-name').textContent=kind==='qualifying'?'Квалификация':'Практика';
    this.root.querySelector('.session-time').textContent=Math.floor(remaining/60)+':'+String(remaining%60).padStart(2,'0');
    this.root.querySelector('.session-detail').textContent=detail;
    this.sample=record?.samples.at(-1)||{...player.thermal,...captureEngineeringSample(player),gear:player.gear,slip:Math.max(Math.abs(player.kapF||0),Math.abs(player.kapR||0))};
    if(record)record.focus=this.focus;
    this.draw();
  }
  draw(){
    if(!this.spec||!this.sample)return;
    const metrics=practiceMetrics(this.spec,this.sample,this.focus);
    metrics.forEach((metric,index)=>{
      const cell=this.cells[index];cell.label.textContent=metric.label;cell.value.textContent=display(metric);cell.unit.textContent=metric.unit;cell.node.dataset.state=metric.state;
      const span=metric.unit==='°C'?180:metric.unit==='psi'?45:metric.unit==='об/мин'?18000:metric.unit==='%'?100:8;
      cell.bar.style.transform=`scaleX(${metric.value===null?0:Math.max(0,Math.min(1,metric.value/span))})`;
    });
  }
}
