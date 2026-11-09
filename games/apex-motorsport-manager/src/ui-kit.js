import {driverStatNames} from './management-state.js';
export const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
export const fmt=n=>Math.round(Number(n)||0).toLocaleString('ru-RU');
export const time=n=>Number.isFinite(n)?Math.floor(n/60)+':'+(n%60).toFixed(2).padStart(5,'0'):'—';
export const signed=n=>(n>0?'+':'')+fmt(n);
export {roundWord,lapWord,yearWord} from './format.js';
export const weatherLabel={dry:'Сухо',rain:'Дождь',showers:'Переменная погода'};
export const compoundLabel={road:'Road',sport:'Sport',hard:'Hard',soft:'Soft',wet:'Wet'};
export const statLabels=driverStatNames;
const icons={
 hq:'M3 10 12 3l9 7v10H3Z M9 20v-7h6v7',
 weekend:'M5 21V3 M5 4h13l-2 4 2 4H5',
 championship:'M8 3h8v7a4 4 0 0 1-8 0Z M8 5H4v3a4 4 0 0 0 4 4 M16 5h4v3a4 4 0 0 1-4 4 M12 14v6 M8 21h8',
 calendar:'M4 5h16v16H4Z M8 2v6 M16 2v6 M4 10h16 M8 14h2 M14 14h2 M8 17h2',
 results:'M4 20V10h4v10 M10 20V4h4v16 M16 20V7h4v13 M2 21h20',
 garage:'M3 12 2 17h20l-1-5-3-6H6Z M3 12h18 M5 17v3 M19 17v3 M6 14h2 M16 14h2',
 drivers:'M12 3a7 7 0 0 1 7 7v7H5v-7a7 7 0 0 1 7-7Z M5 11h14 M7 17v4h10v-4 M12 11v3',
 staff:'M15 7a3 3 0 1 1-6 0 3 3 0 0 1 6 0 M5 21v-3a7 7 0 0 1 14 0v3 M19 4a3 3 0 0 1 0 6 M21 14v7 M3 14v7',
 development:'M14 3a6 6 0 0 0-5 8L3 17a3 3 0 0 0 4 4l6-6a6 6 0 0 0 8-7l-4 4-4-4 4-4Z',
 facilities:'M3 21V8l6 3V5l6 4V3l6 5v13Z M7 16v2 M12 16v2 M17 16v2',
 finance:'M3 6h18v14H3Z M3 6V4h15 M16 11h5v5h-5Z',
 sponsors:'M9 4H4v16h16V4h-5 M9 3h6v4H9Z M8 12h8 M8 16h5',
 analytics:'M3 3v18h18 M6 16l5-6 4 3 6-8',
 history:'M4 8a9 9 0 1 1-1 8 M4 3v5h5 M12 7v6l4 2',
 settings:'M4 7h16 M4 17h16 M8 4v6 M16 14v6',
 events:'M9 3 4 13h7l-2 8 11-13h-8l3-5Z',
 arrow:'M5 12h14 M13 6l6 6-6 6',
 back:'M19 12H5 M11 6l-6 6 6 6',
 check:'m5 12 4 4L19 6',
 info:'M12 11v6 M12 7v1 M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0',
 close:'m6 6 12 12 M6 18 18 6',
 menu:'M4 6h16 M4 12h16 M4 18h16',
 tyre:'M20 12a8 8 0 1 1-16 0 8 8 0 0 1 16 0 M16 12a4 4 0 1 1-8 0 4 4 0 0 1 8 0',
 sun:'M12 8a4 4 0 1 1 0 8 4 4 0 0 1 0-8 M12 2v3 M12 19v3 M2 12h3 M19 12h3 M5 5l2 2 M17 17l2 2 M5 19l2-2 M17 7l2-2',
 rain:'M5 15a5 5 0 0 1 1-10 6 6 0 0 1 11-1 5 5 0 1 1 2 10 M7 17l-1 4 M13 17l-1 4 M19 17l-1 4',
};
export const icon=(id,size=20)=>'<svg class="icon" width="'+size+'" height="'+size+'" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="'+(icons[id]??icons.info)+'"/></svg>';
export const btn=(label,action,extra='',disabled=false)=>{
 const names={menu:extra.includes('mobile-close')?'Закрыть меню':'Открыть меню','rotate:left':'Повернуть машину влево','rotate:right':'Повернуть машину вправо','zoom:in':'Приблизить машину','zoom:out':'Отдалить машину'};
 const pressed=/^(garage-tab|champ-tab|staff-tab|tune-mode|tune-section|development-tab|ledger|speed|power):/.test(action);
 return '<button class="btn '+extra+'" data-action="'+esc(action)+'" '+(names[action]?'aria-label="'+names[action]+'" ':'')+(pressed?'aria-pressed="'+extra.split(' ').includes('active')+'" ':'')+(disabled?'disabled':'')+'>'+label+'</button>';
};
export const badge=(label,kind='')=>'<span class="badge '+kind+'">'+label+'</span>';
export const row=(title,sub,action='',extra='')=>'<div class="row '+extra+'"><div class="meta"><strong>'+title+'</strong><small>'+sub+'</small></div>'+action+'</div>';
export const empty=(title,detail,action='')=>'<div class="empty-state"><div class="empty-glyph">'+icon('weekend',32)+'</div><h2>'+title+'</h2><p>'+detail+'</p>'+action+'</div>';
export const meter=(value,label,detail='')=>'<div class="skill-meter"><div><span>'+label+'</span><b>'+Math.round(value??0)+(detail?'<small>'+detail+'</small>':'')+'</b></div><span class="meter"><i style="width:'+Math.max(0,Math.min(100,value??0))+'%"></i></span></div>';
export const metric=(label,value,sub='',extra='')=>'<div class="metric '+extra+'"><span>'+label+'</span><strong>'+value+'</strong>'+(sub?'<small>'+sub+'</small>':'')+'</div>';
export const initials=name=>String(name??'APEX').split(/\s+/).slice(0,2).map(s=>s[0]).join('').toUpperCase();
export function circuitSectors(track){
 const coords=track.coords,lengths=coords.map((p,i)=>Math.hypot(p[0]-coords[(i+1)%coords.length][0],p[1]-coords[(i+1)%coords.length][1])),total=lengths.reduce((sum,v)=>sum+v,0);
 const result=[];let at=0;
 for(let i=0;i<coords.length;i++){
  const a=coords[i],b=coords[(i+1)%coords.length],length=lengths[i];if(!length)continue;
  let start=0;
  while(start<length-1e-7){
   const sector=Math.min(2,Math.floor((at+start+1e-7)/total*3)),end=Math.min(length,(sector+1)*total/3-at);
   const point=t=>[a[0]+(b[0]-a[0])*t/length,a[1]+(b[1]-a[1])*t/length];
   result.push({sector,a:point(start),b:point(end),length:end-start});start=end;
  }
  at+=length;
 }
 return result;
}
export function circuitDiagram(track,showLabels=true){
 const coords=track.coords, xs=coords.map(p=>p[0]),ys=coords.map(p=>p[1]),minX=Math.min(...xs)-38,minY=Math.min(...ys)-38,w=Math.max(...xs)-minX+38,h=Math.max(...ys)-minY+38;
 const total=coords.reduce((sum,p,i)=>sum+Math.hypot(p[0]-coords[(i+1)%coords.length][0],p[1]-coords[(i+1)%coords.length][1]),0);
 const sectors=circuitSectors(track).map(segment=>'<path class="sector-'+segment.sector+'" d="M'+segment.a.join(',')+' L'+segment.b.join(',')+'"/>').join('');
 const line=coords.map(p=>p.join(',')).join(' '),a=coords[0],b=coords[1],dx=b[0]-a[0],dy=b[1]-a[1],len=Math.hypot(dx,dy)||1;
 const start='<path class="start-line" d="M'+(a[0]-dy/len*11)+','+(a[1]+dx/len*11)+' L'+(a[0]+dy/len*11)+','+(a[1]-dx/len*11)+'"/>';
 const labels=showLabels?[0,1,2].map((sector)=>{const p=coords[Math.floor(coords.length*(sector+.35)/3)%coords.length];return '<text x="'+p[0]+'" y="'+(p[1]-24)+'">S'+(sector+1)+'</text>';}).join('')+'<text class="start-label" x="'+a[0]+'" y="'+(a[1]+33)+'">СТАРТ</text>':'';
 return '<svg class="circuit-diagram" viewBox="'+[minX,minY,w,h].join(' ')+'" role="img" aria-label="Схема трассы '+esc(track.name)+', три сектора и старт"><polygon class="circuit-outline" points="'+line+'"/><g class="sector-lines">'+sectors+'</g>'+start+labels+'</svg>';
}
export function circuitFacts(track){
 const coords=track.coords,segments=coords.map((a,i)=>{const b=coords[(i+1)%coords.length],prev=coords[(i+coords.length-1)%coords.length];const ax=a[0]-prev[0],ay=a[1]-prev[1],bx=b[0]-a[0],by=b[1]-a[1];return {length:Math.hypot(bx,by),angle:Math.abs(Math.atan2(ax*by-ay*bx,ax*bx+ay*by))};});
 const length=track.length??segments.reduce((n,s)=>n+s.length,0),corners=segments.filter(s=>s.angle>.18).length;
 return {length,corners,longest:Math.max(...segments.map(s=>s.length)),type:track.id==='port-aurora'?'Скоростная городская трасса':track.id==='sierra-alta'?'Техническая горная трасса':'Сбалансированный автодром',tyres:track.id==='sierra-alta'?'Высокая':track.id==='port-aurora'?'Средняя':'Низкая',aero:track.id==='port-aurora'?'Меньше сопротивления':'Больше сцепления'};
}
export function lineChart(values,{label='Динамика',money=false}={}){
 if(!values.length)return '<p class="muted">Данные появятся после первой гонки.</p>';
 const nums=values.map(v=>Number(v.value)||0),min=money?Math.min(...nums,0):Math.min(...nums)-.5,max=money?Math.max(...nums,1):Math.max(...nums)+.5,x=i=>48+i*532/Math.max(1,nums.length-1),y=n=>18+(max-n)*126/Math.max(1,max-min);
 return '<svg class="line-chart" viewBox="0 0 600 176" role="img" aria-label="'+esc(label)+'"><path class="chart-grid" d="M48 18H580 M48 81H580 M48 144H580"/><text x="0" y="23">'+(money?fmt(max):max.toFixed(1))+'</text><text x="0" y="149">'+(money?fmt(min):min.toFixed(1))+'</text><path class="chart-area" d="M48 144L'+nums.map((v,i)=>x(i)+' '+y(v)).join('L')+'L580 144Z"/><polyline points="'+nums.map((v,i)=>x(i)+','+y(v)).join(' ')+'"/>'+values.map((v,i)=>'<circle cx="'+x(i)+'" cy="'+y(nums[i])+'" r="3"><title>'+esc(v.label)+' · '+(money?fmt(v.value)+' CR':v.value)+'</title></circle>').join('')+'<text x="48" y="171">'+esc(values[0].label)+'</text><text x="580" y="171" text-anchor="end">'+esc(values.at(-1).label)+'</text></svg>';
}
