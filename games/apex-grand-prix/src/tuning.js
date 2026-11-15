// Canonical, versioned setup data. Pure maths: usable by physics, UI and tests without WebGL.
import { wingDragFactor } from './active-aero.js';
import { normalizeComponents, componentEffects } from './engineering.js';

export const SETUP_VERSION = 1;
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
export const clone = v => JSON.parse(JSON.stringify(v));
const architectures = {
  aurora: ['RWD', 6, 7300, 900], veloce: ['RWD', 6, 6900, 720], nord: ['FWD', 6, 6800, 780],
  kerbside: ['AWD', 6, 8000, 1120], tempest: ['RWD', 7, 8600, 850], pinnacle: ['RWD', 7, 9000, 900],
  cinder: ['RWD', 6, 6400, 650], volt: ['AWD', 1, 9800, 0], stratos: ['RWD', 6, 8800, 1000], 'apex-gt': ['RWD', 7, 8200, 780],
};
export function hardware(spec) {
  const [drive, gears, redline, idle] = architectures[spec.id] || architectures.aurora;
  const ratios = gears === 1 ? [1] : gears === 7 ? [3.2, 2.3, 1.76, 1.4, 1.16, .98, .84] : [3.3, 2.22, 1.64, 1.28, 1.04, .86];
  const radius = spec.body?.wheelR || .33;
  // Stock gearing reaches the power band near the catalog's factory maximum.
  const finalDrive = redline * .95 * 2 * Math.PI * radius / (60 * (spec.stockPhys||spec.phys).top * ratios.at(-1));
  return { drive, gears, redline, idle, ratios, radius, finalDrive,
    electric: spec.id === 'volt', turbo: ['aurora','veloce','nord','kerbside','apex-gt'].includes(spec.id),
    wing: ['veloce','nord','kerbside','tempest','pinnacle','stratos','apex-gt'].includes(spec.id),
    mass: Math.round(spec.phys.mass * 1180), classId: ['aurora','nord','kerbside','veloce'].includes(spec.id) ? 'club' : 'gt',
  };
}
export const COMPOUNDS = {
  road: { name: 'Дорожные', grip: .98, optimum: 55, window: 45, wear: .000006 },
  sport: { name: 'Спортивные', grip: 1, optimum: 65, window: 35, wear: .000014 },
  soft: { name: 'Мягкие слики', grip: 1.065, optimum: 80, window: 25, wear: .000045 },
  hard: { name: 'Жёсткие слики', grip: 1.025, optimum: 85, window: 35, wear: .000009 },
};
export const SECTIONS = [['overview','Обзор'],['quick','Быстрая настройка'],['engine','Двигатель'],['gearing','Трансмиссия'],['diff','Дифференциал'],['suspension','Подвеска'],['tyres','Шины'],['brakes','Тормоза'],['aero','Аэродинамика'],['telemetry','Телеметрия'],['inspection','Техническая инспекция'],['saved','Сохранённые настройки']];
export function parameterSchema(spec) {
  const h = hardware(spec), a = [];
  const add = (key, section, label, min, max, step, value, unit, help) => a.push({key,section,label,min,max,step,value,unit,help});
  add('ecu','engine',h.electric?'Лимит мощности привода':'Лимит мощности двигателя',.75,1,.01,1,'×','1,00× — вся доступная мощность, 0,80× — 80%. Ограничение помогает уложиться в правила серии.');
  if(h.electric) add('pedalMap','engine','Чувствительность педали газа',70,130,5,100,'%','Больше значение — машина резче реагирует на нажатие газа. Мощность при полном газе остаётся прежней.');
  add('tc','engine','Помощь при пробуксовке',0,1,.05,.8,'','Убавляет тягу, когда ведущие колёса буксуют. 0 — помощь выключена, 1 — максимальная помощь.');
  add('coolingDuct','engine','Открытие воздуховодов',25,100,1,65,'%','Больше воздуха улучшает охлаждение, но увеличивает аэродинамическое сопротивление.');
  add('fanDuty','engine','Мощность вентиляторов',30,100,1,70,'%','Усиливает охлаждение на малой скорости и расходует часть мощности привода.');
  add('finalDrive','gearing',h.electric ? 'Редуктор' : 'Главная передача',h.finalDrive*.72,h.finalDrive*1.35,.01,h.finalDrive,':1','Больше число — сильнее разгон и выше обороты на той же скорости. Максимальная скорость может снизиться.');
  h.ratios.forEach((r,i)=> { if(!h.electric) add(`gear${i+1}`,'gearing',`Передача ${i+1}`,r*.7,r*1.35,.01,r,':1','Больше число — короче передача: сильнее тяга, но раньше нужно переключаться. Меньше число — больше скорость на этой передаче.'); });
  if (!h.electric) add('shiftRpm','gearing','Автомат: переключать при',h.redline*.7,h.redline,.01*h.redline,h.redline*.94,'об/мин','Раннее переключение уменьшает обороты и тягу. Слишком позднее упирается в ограничитель.');
  add('powerLock','diff','Блокировка при разгоне',0,80,1,35,'%','Помогает ведущим колёсам тянуть вместе, когда одно разгружено в повороте. Сильная блокировка мешает машине поворачивать под газом.');
  add('coastLock','diff','Блокировка при отпускании газа',0,80,1,20,'%','Делает машину устойчивее при отпускании газа перед поворотом. Большое значение затрудняет резкую смену направления.');
  if (h.drive === 'AWD') add('frontSplit','diff','Тяга на переднюю ось',20,80,1,50,'%','Показывает, какая доля тяги достаётся передним колёсам. Остальное получают задние.');
  for (const [s,n] of [['F','Передняя ось'],['R','Задняя ось']]) {
    add(`ride${s}`,'suspension',`${n}: высота машины`,spec.id==='kerbside'?90:spec.id==='volt'?85:h.classId==='club'?75:65,spec.id==='kerbside'?190:160,1,100,'мм','Выше машина — больше места для работы подвески на кочках. Ниже — меньше крен, но легче задеть неровность.');
    add(`spring${s}`,'suspension',`${n}: жёсткость пружин`,35,130,1,70,'Н/мм','Жёсткие пружины уменьшают крен кузова. На неровной дороге колёса могут хуже держаться за покрытие.');
    add(`arb${s}`,'suspension',`${n}: стабилизатор крена`,0,60,1,25,'Н/мм','Связывает работу левого и правого колеса в повороте. Жёсткая настройка сильнее разгружает внутреннее колесо.');
    add(`bump${s}`,'suspension',`${n}: сжатие амортизатора`,1,10,.1,4,'кН·с/м','Насколько амортизатор сопротивляется сжатию на кочке. Слишком большое значение заставляет колесо хуже отрабатывать удар.');
    add(`rebound${s}`,'suspension',`${n}: возврат амортизатора`,1,14,.1,6,'кН·с/м','Управляет скоростью распрямления подвески после кочки. Слишком медленный возврат мешает колесу снова прижаться к дороге.');
    add(`camber${s}`,'suspension',`${n}: развал`,-4,0,.1,-1.5,'°','Наклон верхней части колеса внутрь машины. Помогает держать поворот, но уменьшает контакт шины на прямой.');
    add(`toe${s}`,'suspension',`${n}: схождение`,-.3,.3,.01,.05,'°','Поворот колёс внутрь или наружу при взгляде сверху. Плюс добавляет устойчивость, минус делает реакцию на руль резче.');
    add(`pressure${s}`,'tyres',`${n}: давление`,22,36,.1,28,'psi','Давление меняет жёсткость шины и сцепление. На трассе оно растёт вместе с температурой; датчики покажут горячее значение.');
  }
  add('brakeBias','brakes','Доля торможения спереди',h.drive==='FWD'?54:48,h.drive==='RWD'?72:75,.1,60,'%','Например, 60% тормозного усилия спереди и 40% сзади. Слишком большой перекос ухудшает торможение и устойчивость.');
  add('brakeForce','brakes','Усилие тормозов',65,110,1,100,'%','Сколько усилия дают установленные тормоза. Слишком сильное нажатие может вызвать скольжение; предел зависит от сцепления шин.');
  if(h.electric) add('regen','brakes','Торможение электромотором',0,100,5,60,'%','Замедляет машину электромотором и возвращает энергию в батарею. При полной батарее торможение берут на себя обычные тормоза.');
  if(h.wing) {
    add('wing','aero','Угол антикрыла',0,20,.5,10,'°','Больший угол сильнее прижимает машину к дороге в поворотах. На прямой растёт сопротивление и падает скорость.');
    if(spec.activeAero) add('wingTravel','aero','Ход активного крыла',0,100,5,100,'%','Ограничивает движение крыла от базового угла. 0% фиксирует угол. На скорости автоматика уменьшает угол на прямой и увеличивает в повороте и при торможении.');
  }
  if(h.wing||h.electric) add('aeroBalance','aero','Прижим спереди',35,55,.5,45,'%','Какая доля прижима достаётся передним колёсам. Больше спереди — охотнее поворачивает; больше сзади — устойчивее.');
  return a;
}
export function factorySetup(spec) {
  return {version:SETUP_VERSION,carId:spec.id,compound:'sport',installed:{engine:0,tyres:0,brakes:0,aero:0},components:normalizeComponents(spec).components,values:Object.fromEntries(parameterSchema(spec).map(p=>[p.key,p.value]))};
}
export function validateSetup(spec, raw, purchased = {}) {
  const out=factorySetup(spec), errors=[];
  if(raw && (raw.version!==SETUP_VERSION || raw.carId!==spec.id)) errors.push('Этот набор настроек не подходит машине или версии игры');
  const valid=raw?.version===SETUP_VERSION && raw.carId===spec.id;
  for(const p of parameterSchema(spec)) {
    // The two engineering controls were added without changing the setup format. Missing keys in
    // a pre-workshop v1 export are defaults, while explicitly invalid new values are still rejected.
    const legacyDefault=valid&&['coolingDuct','fanDuty'].includes(p.key)&&raw.values?.[p.key]===undefined;
    const v=valid&&!legacyDefault?raw.values?.[p.key]:p.value;
    out.values[p.key]=typeof v==='number' && Number.isFinite(v)?clamp(v,p.min,p.max):p.value;
    if(valid && (typeof v!=='number'||!Number.isFinite(v)||v<p.min||v>p.max)) errors.push(`Недопустимо: ${p.label}`);
  }
  // Gears must descend; reject a contradictory edit rather than silently reorder the gearbox.
  const h=hardware(spec);
  for(let i=2;i<=h.gears;i++) if(out.values[`gear${i}`]>=out.values[`gear${i-1}`]) errors.push('Передаточные числа должны уменьшаться с номером передачи');
  for(const id of Object.keys(out.installed)) {
    const owned=clamp(Math.floor(Number(purchased[id])||0),0,3),n=valid?raw.installed?.[id]:owned;
    if(valid&&(!Number.isInteger(n)||n<0||n>owned))errors.push('Недоступная деталь: '+id);
    out.installed[id]=clamp(Math.floor(Number(n)||0),0,owned);
  }
  const engineering=normalizeComponents(spec,valid?raw.components:undefined,purchased.components);
  out.components=engineering.components;errors.push(...engineering.errors);
  out.compound=valid&&COMPOUNDS[raw.compound]?raw.compound:'sport';
  if(['soft','hard'].includes(out.compound) && !out.installed.tyres) {out.compound='sport';errors.push('Для сликов нужен купленный шинный пакет');}
  return {setup:out,errors};
}
export function preset(spec, base, id, trackId) {
  const s=clone(base), f=factorySetup(spec).values,v=s.values;
  if(id==='balanced') Object.assign(v,f);
  if(id==='speed'){v.finalDrive=f.finalDrive*.84;if('wing'in v)v.wing=3;}
  if(id==='acceleration')v.finalDrive=f.finalDrive*1.15;
  if(id==='grip'){v.camberF=-2.4;v.camberR=-2.1;if('wing'in v)v.wing=16;v.tc=.9;}
  if(id==='stable'){v.brakeBias=65;v.toeR=.18;v.coastLock=45;v.arbR=18;v.tc=1;}
  if(id==='drift'){v.tc=.15;v.powerLock=75;v.coastLock=25;v.arbR=45;v.brakeBias=62;if('frontSplit'in v)v.frontSplit=25;}
  if(id==='track')return preset(spec,base,trackId==='port-aurora'?'speed':trackId==='sierra-alta'?'grip':'stable',trackId);
  return s;
}
export function drivetrain(spec,setup) {
  const h=hardware(spec),s=setup||factorySetup(spec),v=s.values,p=spec.phys;
  const effects=componentEffects(spec,s),stockEfficiency=h.electric ? .95 : .9;
  const peakTorque=h.mass*p.base*.92*h.radius/(h.ratios[0]*h.finalDrive*stockEfficiency);
  const m={...h,mass:h.mass*effects.mass,efficiency:stockEfficiency*effects.efficiency,peakTorque:peakTorque*effects.power,effects,ratios:h.electric?[1]:h.ratios.map((r,i)=>v[`gear${i+1}`]??r),final:v.finalDrive,ecu:v.ecu,shiftRpm:v.shiftRpm||h.redline};
  // Calibrate a factory car's drag once from factory engine/wheels; tuning cannot alter this baseline.
  const stock={...m,mass:h.mass,efficiency:stockEfficiency,ratios:h.ratios,final:h.finalDrive,ecu:1,peakTorque:peakTorque*(spec.stockPhys?.base??p.base)/p.base};
  let force=0;
  for(let g=1;g<=h.gears;g++) force=Math.max(force,wheelForce(stock,(spec.stockPhys||p).top,g));
  m.drag=Math.max(.12,(force-h.mass*9.81*.012)/((spec.stockPhys||p).top**2));
  m.drag*=wingDragFactor(v.wing??10)*effects.drag;
  m.rolling=m.mass*9.81*.012*(1+Math.max(0,28-(v.pressureF+v.pressureR)/2)*.015+Math.abs(v.toeF)*.1+Math.abs(v.toeR)*.1);
  return m;
}
export function rpmAt(m,speed,gear) {return Math.abs(speed)*60/(2*Math.PI*m.radius)*(m.ratios[gear-1]||m.ratios.at(-1))*m.final;}
export function speedAt(m,rpm,gear) {return rpm*2*Math.PI*m.radius/(60*m.ratios[gear-1]*m.final);}
export function torqueAt(m,rpm) {
  if(rpm>m.redline*1.015)return 0;
  const r=clamp(rpm/m.redline,0,1);
  const curve=m.electric?Math.min(1,.42/Math.max(.1,r)):(.62+.38*Math.sin(Math.PI*clamp((r-.08)/1.23,0,1)));
  return m.peakTorque*curve*m.ecu;
}
export function wheelForce(m,speed,gear) {return torqueAt(m,Math.max(m.idle,rpmAt(m,speed,gear)))*m.ratios[gear-1]*m.final*m.efficiency/m.radius;}
export function forecast(spec,setup) {
  const m=drivetrain(spec,setup);let top=0,maxPower=0;
  for(let r=0;r<=100;r++)maxPower=Math.max(maxPower,torqueAt(m,m.redline*r/100)*m.redline*r/100*Math.PI/30/1000);
  for(let v=0;v<140;v+=.25){if(m.ratios.some((_,i)=>wheelForce(m,v,i+1)>m.drag*v*v+m.rolling))top=v;else if(v>1)break;}
  return {topKmh:top*3.6,powerKw:maxPower,mass:m.mass,powerWeight:maxPower/m.mass*1000,
    gears:m.ratios.map((r,i)=>({gear:i+1,max:speedAt(m,m.redline,i+1)*3.6,shift:speedAt(m,m.shiftRpm,i+1)*3.6,drop:i<m.gears-1?m.shiftRpm*m.ratios[i+1]/r:0})),model:m};
}
export function engineer(telemetry,setup) {
  if(!telemetry?.samples?.length)return ['Общий совет: сначала проедь два чистых круга. Без измерений нельзя определить, что именно ограничивает темп.'];
  const a=telemetry.samples,n=a.length,notes=[];
  if(a.filter(x=>x.rpm>.985&&x.throttle>.8).length/n>.06)notes.push('Двигатель часто упирался в предел оборотов. Уменьши число главной передачи: обороты на той же скорости станут ниже.');
  if(a.filter(x=>x.slip>.25&&x.throttle>.6).length/n>.1)notes.push('Колёса часто буксовали при разгоне. Усиль помощь при пробуксовке или удлини низшие передачи, чтобы тяга на колёсах была мягче.');
  if(a.filter(x=>x.brake>.5&&Math.abs(x.yaw)>.6).length/n>.025)notes.push('Измерено: сильное вращение на торможении. Сдвиг баланса вперёд оставит задней оси больше бокового сцепления.');
  if(setup.values.pressureF<25||setup.values.pressureR<25)notes.push('Общий совет: низкое давление повышает сопротивление качению и чувствительность к нагреву.');
  return notes.length?notes:['Измерения не выявили устойчивой проблемы. Сравни чистые круги на одинаковой трассе, машине и составе шин.'];
}
export function encodeSetup(name,trackId,setup){return JSON.stringify({format:'apex-setup',version:1,name:String(name).slice(0,60),trackId,setup},null,2);}
export function decodeSetup(text,spec,purchased){
  if(typeof text!=='string'||text.length>30000)throw Error('Файл настроек слишком большой');
  const raw=JSON.parse(text);if(raw.format!=='apex-setup'||raw.version!==1)throw Error('Неизвестный формат настроек');
  const checked=validateSetup(spec,raw.setup,purchased);if(checked.errors.length)throw Error(checked.errors.join('. '));
  return {name:String(raw.name||'Импорт').slice(0,60),trackId:String(raw.trackId||'apex-park').slice(0,40),setup:checked.setup};
}
