import { practiceComparisonWindow, practiceFocus, practiceMetrics, replayFactory } from './practice-engineering.js';

const finite=value=>typeof value==='number'&&Number.isFinite(value);
const escape=value=>String(value??'').replace(/[&<>"']/g,char=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[char]));
const number=(value,digits=1)=>finite(value)?value.toLocaleString('ru-RU',{minimumFractionDigits:digits,maximumFractionDigits:digits}):'—';
const thermalMetrics=new Set(['coolant','oil','gearbox','clutch','brakes','damperF','damperR','motor','inverter','powerFactor']);
const percentMetrics=new Set(['powerFactor','contactF','contactR','slip']);
const names={engine:'Силовой агрегат',gearing:'Трансмиссия',suspension:'Подвеска',chassis:'Ходовая часть'};
const cleanSamples=record=>Array.isArray(record?.samples)?record.samples.slice(-1800).filter(sample=>finite(sample?.t)&&sample.t>=0):[];
const numericValue=(sample,key)=>{const value=finite(sample?.[key])?sample[key]*(percentMetrics.has(key)?100:1):null;return finite(value)?value:null;};
const metricDigits=key=>key==='actualRpm'||key==='gear'?0:1;
const lap=milliseconds=>`${Math.floor(milliseconds/60000)}:${(milliseconds/1000%60).toFixed(3).padStart(6,'0')}`;

function valueAt(samples,key,t){
  for(let index=0;index<samples.length;index++){
    const right=samples[index];
    if(Math.abs(right.t-t)<1e-7)return numericValue(right,key);
    if(right.t>t){
      const left=samples[index-1],a=numericValue(left,key),b=numericValue(right,key);
      if(!left||a===null||b===null||right.t-left.t>.500001||right.t<=left.t)return null;
      return a+(b-a)*(t-left.t)/(right.t-left.t);
    }
  }
  return null;
}

function pointsFor(samples,key,start,end){
  const points=[];
  const first=valueAt(samples,key,start);
  if(first!==null)points.push({t:start,value:first});
  for(const sample of samples)if(sample.t>start&&sample.t<end)points.push({t:sample.t,value:numericValue(sample,key)});
  const last=valueAt(samples,key,end);
  if(last!==null)points.push({t:end,value:last});
  return points;
}

function scaleFor(series,key){
  const values=series.flatMap(item=>item.points.filter(point=>point.value!==null).map(point=>point.value));
  if(!values.length)return null;
  let min=Math.min(...values),max=Math.max(...values);
  if(['powerFactor','contactF','contactR'].includes(key)&&min>=0&&max<=100){min=0;max=100;}
  else{
    const step=key==='actualRpm'?1000:key==='gear'?1:key.startsWith('pressure')?.5:Math.max(1,10**Math.floor(Math.log10(Math.max(1,max-min))));
    min=Math.floor(min/step)*step;max=Math.ceil(max/step)*step;
    if(min===max){min-=step;max+=step;}
  }
  return {min,max};
}

function paths(points,start,end,min,max,series){
  const result=[];let active=[],lastTime=null;
  const flush=()=>{if(active.length>1)result.push(`<path class="practice-trace practice-trace-${series}" data-series="${series}" d="${active.map((point,index)=>(index?'L':'M')+point).join(' ')}"/>`);active=[];};
  for(const point of points){
    if(point.value===null||lastTime!==null&&(point.t<=lastTime||point.t-lastTime>.500001))flush();
    if(point.value!==null){
      const x=52+(point.t-start)/(end-start)*488,y=166-(point.value-min)/(max-min)*138;
      if(finite(x)&&finite(y))active.push(`${x.toFixed(2)},${y.toFixed(2)}`);
    }
    lastTime=point.t;
  }
  flush();return result.join('');
}

function chart(metric,current,previous,factory,start,end){
  const {key,label,unit}=metric;
  const series=[{name:'current',points:pointsFor(current,key,start,end)}];
  if(previous)series.push({name:'previous',points:pointsFor(previous,key,start,end)});
  if(factory&&thermalMetrics.has(key))series.push({name:'factory',points:pointsFor(factory,key,start,end)});
  const scale=scaleFor(series,key),digits=metricDigits(key);
  if(!scale||end-start<1||series[0].points.filter(point=>point.value!==null).length<2)return `<figure class="practice-chart" data-metric="${key}"><figcaption>${escape(label)} <small>${escape(unit)}</small></figcaption><p class="practice-empty">Недостаточно измерений для графика.</p></figure>`;
  const grid=[],ticks=[];
  for(let tick=0;tick<=4;tick++){
    const ratio=tick/4,y=166-ratio*138,x=52+ratio*488;
    grid.push(`<path d="M52,${y}H540"/>`);
    ticks.push(`<text x="44" y="${y+4}" text-anchor="end">${number(scale.min+ratio*(scale.max-scale.min),digits)}</text><text x="${x}" y="185" text-anchor="middle">${number(start+ratio*(end-start),1)}</text>`);
  }
  const currentEnd=valueAt(current,key,end),deltas=[];
  for(const [other,caption] of [[previous,'к предыдущему'],[factory&&thermalMetrics.has(key)?factory:null,'к заводскому расчёту']]){
    if(!other||currentEnd===null)continue;
    const otherEnd=valueAt(other,key,end);if(otherEnd===null)continue;
    const delta=currentEnd-otherEnd;
    deltas.push(`Разница ${caption}: ${delta>0?'+':''}${number(delta,digits)} ${escape(unit)}`);
  }
  return `<figure class="practice-chart" data-metric="${key}" data-time-start="${start}" data-time-end="${end}">
    <figcaption>${escape(label)} <small>${escape(unit)}</small></figcaption>
    <svg viewBox="0 0 560 210" role="img" aria-label="${escape(label)}, ${escape(unit)}; время в секундах от ${number(start)} до ${number(end)}">
      <g class="practice-grid">${grid.join('')}<path d="M52,28V166H540"/></g><g class="practice-axis">${ticks.join('')}<text x="296" y="207" text-anchor="middle">Время, с</text></g>
      ${series.map(item=>paths(item.points,start,end,scale.min,scale.max,item.name)).join('')}
    </svg><p class="practice-chart-note">${currentEnd===null?'Нет отсчёта в конце интервала.':`На ${number(end)} с: ${number(currentEnd,digits)} ${escape(unit)}`}${deltas.length?`<span>${deltas.join(' · ')}</span>`:''}</p>
  </figure>`;
}

function details(spec,record,samples,focus){
  const metrics=practiceMetrics(spec,{},focus);
  return `<details class="practice-details"><summary>Подробные измерения</summary><p>Последние ${Math.min(10,samples.length)} отсчётов. Пропуск означает, что датчик не записан.</p><div class="practice-table-wrap" tabindex="0" role="region" aria-label="Таблица измерений"><table><thead><tr><th>Время, с</th><th>Скорость, км/ч</th>${metrics.map(metric=>`<th>${escape(metric.label)}${metric.unit?', '+escape(metric.unit):''}</th>`).join('')}<th>Газ, %</th><th>Тормоз, %</th></tr></thead><tbody>${samples.slice(-10).map(sample=>`<tr><td>${number(sample.t)}</td><td>${number(sample.speed)}</td>${metrics.map(metric=>`<td>${number(numericValue(sample,metric.key),metricDigits(metric.key))}</td>`).join('')}<td>${number(finite(sample.throttle)?sample.throttle*100:null,0)}</td><td>${number(finite(sample.brake)?sample.brake*100:null,0)}</td></tr>`).join('')}</tbody></table></div><p>Температуры агрегатов и их защита рассчитаны игровой моделью. Заводской расчёт использует записанные входы с шагом телеметрии; он не определяет заводское время круга, разгон или скорость.</p></details>`;
}

export function renderPracticeReport(spec,record,previous=null){
  const samples=cleanSamples(record),focus=practiceFocus(spec,record?.setup,record?.focus),metrics=practiceMetrics(spec,samples.at(-1),focus);
  const comparison=practiceComparisonWindow(record,previous),factory=replayFactory(spec,record);
  const start=comparison.available?comparison.start:samples[0]?.t??0,end=comparison.available?comparison.end:samples.at(-1)?.t??0;
  const span=Math.max(0,end-start),duration=finite(record?.time)&&record.time>=0?record.time:Math.max(0,samples.at(-1)?.t??0);
  const measuredTop=finite(record?.top)&&record.top>=0?record.top:samples.reduce((top,sample)=>finite(sample.speed)?Math.max(top??0,sample.speed):top,null);
  const acceleration=finite(record?.accelerationMs)&&record.accelerationMs>0&&record.accelerationMs<=duration*1000&&measuredTop>=100?`${number(record.accelerationMs/1000,2)} с`:'Не измерен';
  const bestLap=finite(record?.bestLap)&&record.bestLap>0&&record.bestLap<=duration*1000?lap(record.bestLap):'Нет действительного круга';
  const stat=(label,value,unit='')=>`<div class="practice-stat"><span>${escape(label)}</span><strong>${escape(value)}${unit?` <small>${escape(unit)}</small>`:''}</strong></div>`;
  return `<section class="practice-report" aria-label="Инженерный отчёт ${record?.kind==='qualifying'?'квалификации':'практики'}">
    <header class="practice-report-head"><div><span>${record?.kind==='qualifying'?'РЕЗУЛЬТАТ КВАЛИФИКАЦИИ':'РЕЗУЛЬТАТ ПРАКТИКИ'}</span><h3>${escape(spec?.name||record?.car||'Тестовый заезд')}</h3><p>${escape(record?.trackName||record?.track||'Трасса не указана')} · ${names[focus]}</p></div><div class="practice-duration"><b>${number(duration,1)} с</b><span>${samples.length} отсчётов</span></div></header>
    <div class="practice-stats">${stat('Максимальная скорость',measuredTop===null?'Не измерена':number(measuredTop,1),measuredTop===null?'':'км/ч')}${stat('0–100 км/ч',acceleration)}${stat('Действительный круг',bestLap)}${stat('Время записи',number(duration,1),'с')}</div>
    <div class="practice-comparison-note"><p>${comparison.available?`Общий интервал: ${number(start)}–${number(end)} с. Машина, трасса и внешние условия совпадают. Вождение между заездами может отличаться; разность показаний сама по себе не определяет качество настройки.`:escape(comparison.reason)}</p>${comparison.warning?`<p>${escape(comparison.warning)}</p>`:''}${span<5?'<p>Короткий заезд: недостаточно общего времени для сопоставления результатов.</p>':''}<p>${factory.available?escape(factory.label)+'. Сопоставляются только тепловые показатели.':'Заводской расчёт недоступен: '+escape(factory.reason)}</p></div>
    <div class="practice-legend" aria-label="Обозначения линий"><span><i class="practice-legend-current"></i>Текущий заезд</span>${comparison.available?'<span><i class="practice-legend-previous"></i>Предыдущий заезд</span>':''}${factory.available?'<span><i class="practice-legend-factory"></i>Заводской тепловой расчёт</span>':''}</div>
    <div class="practice-charts">${metrics.map(metric=>chart(metric,samples,comparison.available?cleanSamples(previous):null,factory.available?factory.samples:null,start,end)).join('')}</div>
    ${details(spec,record,samples,focus)}
  </section>`;
}
