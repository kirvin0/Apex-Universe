// Pure practice measurements. Thermal replay is a calculation under sampled load,
// never a counterfactual road run or a source of factory lap/acceleration figures.
import { factorySetup, parameterSchema } from './tuning.js';
import { createThermalState, engineeringProfile, stepThermal } from './engineering.js';

const finite=value=>typeof value==='number'&&Number.isFinite(value);
const thermalKeys=['coolant','oil','gearbox','clutch','brakes','damperF','damperR','motor','inverter'];
const inputKeys={rpmFraction:'thermalRpmFraction',throttle:'thermalThrottle',brake:'thermalBrake',slip:'thermalSlip',roadLoad:'thermalRoadLoad',speedKmh:'thermalSpeedKmh',ambient:'thermalAmbient'};
const sectionFocus={engine:'engine',gearing:'gearing',diff:'gearing',suspension:'suspension',chassis:'chassis',tyres:'chassis',brakes:'chassis',aero:'chassis'};
const MAX_GAP=.5,MIN_COMPARISON_SECONDS=5;

export function captureEngineeringSample(car){
  const result={};
  for(const [key,column] of Object.entries(inputKeys))if(finite(car?.thermalInput?.[key]))result[column]=car.thermalInput[key];
  const model=car?.powertrain;
  if(finite(model?.redline)&&finite(model?.idle)){
    if(finite(car?.rpm))result.actualRpm=model.idle+car.rpm*(model.redline-model.idle);
    else if(finite(car?.revFrac))result.actualRpm=car.revFrac*model.redline;
  }
  for(const [index,suffix] of [[0,'F'],[1,'R']]){
    if(finite(car?.contact?.[index]))result['contact'+suffix]=car.contact[index];
    const cold=car?.setup?.values?.['pressure'+suffix],temperature=car?.tyreTemp?.[index];
    if(finite(cold)&&finite(temperature))result['pressure'+suffix]=cold+(temperature-65)*.035;
  }
  if(finite(car?.steer))result.steering=car.steer*180/Math.PI;
  if(finite(car?.engineLoad))result.engineLoad=car.engineLoad;
  for(const key of Object.keys(result))if(!finite(result[key]))delete result[key];
  return result;
}

export function practiceFocus(spec,setup,section){
  if(Object.hasOwn(sectionFocus,section))return sectionFocus[section];
  if(!spec?.phys)return 'engine';
  const baseline=factorySetup(spec),scores={engine:0,gearing:0,suspension:0,chassis:0};
  const components={induction:'engine',internals:'engine',cooling:'engine',transmission:'gearing',clutch:'gearing',dampers:'suspension',brakeCooling:'chassis'};
  for(const [key,focus] of Object.entries(components))if(finite(setup?.components?.[key])&&setup.components[key]!==baseline.components[key])scores[focus]+=2;
  for(const [key,focus] of Object.entries({engine:'engine',tyres:'chassis',brakes:'chassis',aero:'chassis'}))if(finite(setup?.installed?.[key])&&setup.installed[key]!==baseline.installed[key])scores[focus]+=2;
  for(const parameter of parameterSchema(spec))if(finite(setup?.values?.[parameter.key])&&Math.abs(setup.values[parameter.key]-baseline.values[parameter.key])>1e-8)scores[sectionFocus[parameter.section]]++;
  if(setup?.compound&&setup.compound!==baseline.compound)scores.chassis++;
  return Object.keys(scores).reduce((best,key)=>scores[key]>scores[best]?key:best,'engine');
}

const definitions={
  actualRpm:['Обороты','об/мин'],powerFactor:['Доступная мощность','%',100],gear:['Передача',''],
  coolant:['Охлаждающая жидкость','°C'],oil:['Масло','°C'],motor:['Электромотор','°C'],inverter:['Инвертор','°C'],
  gearbox:['Коробка передач','°C'],clutch:['Сцепление','°C'],brakes:['Тормоза','°C'],
  damperF:['Амортизаторы спереди','°C'],damperR:['Амортизаторы сзади','°C'],
  contactF:['Контакт спереди','%',100],contactR:['Контакт сзади','%',100],
  pressureF:['Давление спереди','psi'],pressureR:['Давление сзади','psi'],slip:['Продольное скольжение','%',100],
};

export function practiceMetrics(spec,sample,focus='engine'){
  const profile=engineeringProfile(spec),electric=profile.electric;
  const keys=focus==='gearing'?(electric?['gearbox','actualRpm','powerFactor','slip']:['gearbox','clutch','actualRpm','gear']):
    focus==='suspension'?['damperF','damperR','contactF','contactR']:
    focus==='chassis'?['brakes','pressureF','pressureR','slip']:
    electric?['motor','inverter','actualRpm','powerFactor']:['coolant','oil','actualRpm','powerFactor'];
  return keys.map(key=>{
    const [baseLabel,unit,multiplier=1]=definitions[key],raw=sample?.[key],scaled=finite(raw)?raw*multiplier:null,value=finite(scaled)?scaled:null;
    const label=electric&&key==='gearbox'?'Редуктор':baseLabel;
    let state=value===null?'unavailable':'normal';
    if(value!==null&&thermalKeys.includes(key))state=raw>=profile.thermal.hot[key]?'hot':raw>=profile.thermal.warm[key]?'warm':'normal';
    if(key==='powerFactor'&&value!==null&&raw<.98)state='hot';
    return {key,label,value,unit,state};
  });
}

function unavailable(reason){return {available:false,reason,samples:[]};}
function traceIssue(record){
  const samples=record?.samples;
  if(!Array.isArray(samples)||samples.length<2)return 'Недостаточно отсчётов для сравнения.';
  if(samples.length>1800)return 'История превышает допустимый объём.';
  let previous=-Infinity;
  for(const sample of samples){
    if(!finite(sample?.t)||sample.t<0||sample.t<=previous)return 'Временная история некорректна.';
    if(previous!==-Infinity&&sample.t-previous>MAX_GAP+1e-6)return 'В истории есть пропуск нагрузки; сравнение недоступно.';
    previous=sample.t;
  }
  if(samples[0].t>.25)return 'Начало истории отсечено; сравнение недоступно.';
  if(finite(record.time)&&(record.time<0||record.time+.001<samples.at(-1).t))return 'Длительность истории некорректна.';
  if(finite(record.time)&&record.time-samples.at(-1).t>MAX_GAP+1e-6)return 'Конец истории отсечён; сравнение недоступно.';
  return '';
}

export function replayFactory(spec,record){
  const label='Заводская комплектация · расчёт по той же записанной нагрузке';
  const fail=reason=>({...unavailable(reason),label});
  if(!spec?.phys||record?.car!==spec.id)return fail('Машина для заводского расчёта не определена.');
  const issue=traceIssue(record);if(issue)return fail(issue);
  if(!thermalKeys.every(key=>finite(record.initialThermal?.[key])))return fail('Начальные температуры не записаны; заводской расчёт недоступен.');
  for(const sample of record.samples)if(!Object.values(inputKeys).every(key=>finite(sample[key])))return fail('Точные входы тепловой модели не записаны; заводской расчёт недоступен.');
  const state=createThermalState(spec),setup=factorySetup(spec),samples=[];
  for(const key of Object.keys(state))if(finite(record.initialThermal[key]))state[key]=record.initialThermal[key];
  let previous=0;
  for(const sample of record.samples){
    const input=Object.fromEntries(Object.entries(inputKeys).map(([key,column])=>[key,sample[column]]));
    // Each captured input represents the interval ending at its physical sample time.
    stepThermal(state,spec,setup,input,sample.t-previous);
    samples.push({t:sample.t,...state});previous=sample.t;
  }
  return {available:true,reason:'',label,samples};
}

function canonical(value,depth=0){
  if(depth>8)throw new Error('conditions');
  if(value===null||typeof value==='string'||typeof value==='boolean'||finite(value))return JSON.stringify(value);
  if(Array.isArray(value))return '['+value.map(item=>canonical(item,depth+1)).join(',')+']';
  if(value&&typeof value==='object')return '{'+Object.keys(value).sort().map(key=>JSON.stringify(key)+':'+canonical(value[key],depth+1)).join(',')+'}';
  throw new Error('conditions');
}

function contextIssue(record,previous){
  if(!previous)return 'Предыдущий совместимый заезд ещё не записан.';
  if(!record?.car||!record?.track||record.car!==previous.car||record.track!==previous.track)return 'Машина или трасса не совпадают; заезды несовместимы.';
  try{
    if(!record.conditions||typeof record.conditions!=='object'||Array.isArray(record.conditions)||!previous.conditions||typeof previous.conditions!=='object'||Array.isArray(previous.conditions)||!Object.keys(record.conditions).length||canonical(record.conditions)!==canonical(previous.conditions))return 'Условия заездов не совпадают или не записаны.';
  }catch{return 'Условия заездов не записаны корректно.';}
  if(!thermalKeys.every(key=>finite(record.initialThermal?.[key])&&finite(previous.initialThermal?.[key])))return 'Начальные температуры не записаны корректно.';
  return '';
}

export function practiceComparisonWindow(record,previous){
  const issue=contextIssue(record,previous)||traceIssue(record)||traceIssue(previous);
  if(issue)return {...unavailable(issue),current:[],previous:[]};
  const start=Math.max(record.samples[0].t,previous.samples[0].t),end=Math.min(record.samples.at(-1).t,previous.samples.at(-1).t),duration=end-start;
  if(duration<MIN_COMPARISON_SECONDS)return {...unavailable('Недостаточно общего времени: нужно не менее 5 с непрерывных измерений.'),current:[],previous:[]};
  const warning=thermalKeys.some(key=>Math.abs(record.initialThermal[key]-previous.initialThermal[key])>.100001)?'Температуры в начале различались; учитывай прогрев.':'';
  return {available:true,reason:'',warning,start,end,duration,current:record.samples.filter(sample=>sample.t>=start&&sample.t<=end),previous:previous.samples.filter(sample=>sample.t>=start&&sample.t<=end)};
}

export function selectPracticePrevious(record,records=[]){
  if(!Array.isArray(records))return null;
  for(let index=records.length-1;index>=0;index--){const candidate=records[index];if(candidate!==record&&practiceComparisonWindow(record,candidate).available)return candidate;}
  return null;
}
