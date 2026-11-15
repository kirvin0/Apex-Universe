import assert from 'node:assert/strict';
import { test } from 'node:test';
import { factorySetup } from '../src/tuning.js';
import { createThermalState } from '../src/engineering.js';
const api=await import('../src/practice-report.js').catch(error=>{if(error.code==='ERR_MODULE_NOT_FOUND')return {};throw error;});
const spec={id:'aurora',name:'Aurora S1',phys:{top:178/3.6,base:11.2,mass:1},body:{wheelR:.33}};
function record(duration=10){
  return {car:'aurora',track:'apex-park',focus:'engine',setup:factorySetup(spec),time:duration,top:110,accelerationMs:0,bestLap:0,laps:[],initialThermal:createThermalState(spec),conditions:{ambient:25,compound:'sport'},samples:Array.from({length:duration*10+1},(_,i)=>({t:i/10,speed:i,actualRpm:3000+i,gear:2,throttle:1,brake:0,slip:0,coolant:70+i/10,oil:80+i/10,powerFactor:1,thermalRpmFraction:.7,thermalThrottle:1,thermalBrake:0,thermalSlip:0,thermalRoadLoad:.1,thermalSpeedKmh:i,thermalAmbient:25}))};
}

test('report renders labelled real engineering graphs and honest uncompleted measurements',()=>{
  assert.equal(typeof api.renderPracticeReport,'function');
  const html=api.renderPracticeReport(spec,record(),record(8));
  assert.match(html,/<details/);assert.match(html,/<svg/);assert.match(html,/°C/);assert.match(html,/об\/мин/);assert.match(html,/Время.*с/);
  assert.match(html,/data-series="current"/);assert.match(html,/data-series="previous"/);assert.match(html,/data-series="factory"/);
  assert.match(html,/data-time-end="8"/);assert.match(html,/Вождение.*отлич/);assert.match(html,/расч[её]т.*нагрузк/i);
  assert.match(html,/0–100/);assert.match(html,/Не измерен/);assert.match(html,/Нет действительного круга/);
  assert.doesNotMatch(html,/улучш|быстрее|выигрыш|экономия/i);
  assert.equal((html.match(/class="practice-stat"/g)||[]).length,4);
});

test('qualification result uses its session title and provided human track name',()=>{
  const run=record();run.kind='qualifying';run.trackName='APEX Park';
  const html=api.renderPracticeReport(spec,run);
  assert.match(html,/РЕЗУЛЬТАТ КВАЛИФИКАЦИИ/);assert.match(html,/APEX Park/);
  assert.doesNotMatch(html,/РЕЗУЛЬТАТ ПРАКТИКИ|apex-park/);
});

test('warm-start comparison keeps actual prior graphs and explicitly qualifies its starting temperatures',()=>{
  const current=record(),prior=record(8);prior.initialThermal=createThermalState(spec,40);
  const html=api.renderPracticeReport(spec,current,prior);
  assert.match(html,/data-series="previous"/);
  assert.match(html,/Температуры в начале различались; учитывай прогрев/);
  assert.doesNotMatch(html,/условия старта совпадают/);
});

test('report does not draw stock speed or shaft RPM and no invented performance delta',()=>{
  assert.equal(typeof api.renderPracticeReport,'function');
  const run=record(),html=api.renderPracticeReport(spec,run);
  const rpmChart=html.match(/<figure[^>]*data-metric="actualRpm"[\s\S]*?<\/figure>/)?.[0];
  assert(rpmChart);assert.doesNotMatch(rpmChart,/data-series="factory"/);
  assert.match(html,/Не измерен/);assert.doesNotMatch(html,/0\.00 с|0,00 с/);
});

test('incompatible and too-short comparisons explain their limits and never draw previous traces',()=>{
  assert.equal(typeof api.renderPracticeReport,'function');
  for(const prior of [{...record(),track:'other'},{...record(),car:'volt'},record(2)]){
    const html=api.renderPracticeReport(spec,record(),prior);assert.doesNotMatch(html,/data-series="previous"/);assert.match(html,/недостаточно|не совпад|несовместим/i);
  }
  const run=record();delete run.samples[5].thermalRoadLoad;
  assert.match(api.renderPracticeReport(spec,run),/Заводск[\s\S]*недоступ/i);
});

test('malicious strings are escaped and nonfinite/gapped sensor values do not create SVG coordinates',()=>{
  assert.equal(typeof api.renderPracticeReport,'function');
  const run=record();run.track='<img src=x onerror=alert(1)>';run.focus='" onclick="evil()';run.samples[4].coolant=NaN;run.samples[5].oil=Infinity;run.samples[6].actualRpm='<script>';
  const html=api.renderPracticeReport({...spec,name:'<script>alert(1)</script>'},run);
  assert.doesNotMatch(html,/<script|<img|onclick=|NaN|Infinity/);assert.match(html,/&lt;script&gt;/);assert.match(html,/&lt;img/);
  assert.doesNotThrow(()=>api.renderPracticeReport(null,{samples:[null,{t:NaN},{}]}));
});

test('missing sensor readings split a trace and unrecorded speed is not a measured zero',()=>{
  const run=record();run.samples[30].coolant=NaN;
  const html=api.renderPracticeReport(spec,run);
  const chart=html.match(/<figure[^>]*data-metric="coolant"[\s\S]*?<\/figure>/)[0];
  assert.equal((chart.match(/data-series="current"/g)||[]).length,2);
  const empty=api.renderPracticeReport(spec,{car:'aurora',track:'apex-park',samples:[]});
  assert.match(empty,/Максимальная скорость[\s\S]*Не измерена/);
});

test('EV report uses motor/inverter and suspension/chassis focus plots actual contact and hot pressure',()=>{
  assert.equal(typeof api.renderPracticeReport,'function');
  const ev={...spec,id:'volt',name:'Volt ERS'},run=record();run.car='volt';run.setup=factorySetup(ev);run.initialThermal=createThermalState(ev);for(const sample of run.samples){sample.motor=70;sample.inverter=60;}
  const html=api.renderPracticeReport(ev,run);assert.match(html,/data-metric="motor"/);assert.match(html,/data-metric="inverter"/);assert.doesNotMatch(html,/data-metric="oil"|data-metric="clutch"/);
  run.focus='suspension';for(const sample of run.samples)Object.assign(sample,{contactF:.8,contactR:.9,damperF:70,damperR:75});
  assert.match(api.renderPracticeReport(ev,run),/data-metric="contactF"[\s\S]*%/);
  run.focus='chassis';for(const sample of run.samples)Object.assign(sample,{brakes:200,pressureF:29.4,pressureR:30.1});
  assert.match(api.renderPracticeReport(ev,run),/data-metric="pressureF"[\s\S]*psi/);
});
