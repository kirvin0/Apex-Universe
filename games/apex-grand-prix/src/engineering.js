// Shared deterministic workshop/race model. Temperatures are a game simulation, not measurements.
// No renderer, career state or tuning imports: both the race and loaded bench consume this module.
const clamp=(n,min,max)=>Math.max(min,Math.min(max,n));
const finite=(n,fallback=0)=>typeof n==='number'&&Number.isFinite(n)?n:fallback;
const tier=n=>clamp(Math.floor(finite(n)),0,2);
const freeze=value=>{for(const child of Object.values(value))if(child&&typeof child==='object')freeze(child);return Object.freeze(value);};

export const COMPONENT_CATEGORIES=freeze([
  {id:'induction',section:'engine',name:'Впуск и наддув'},
  {id:'internals',section:'engine',name:'Силовой агрегат'},
  {id:'cooling',section:'engine',name:'Охлаждение'},
  {id:'transmission',section:'gearing',name:'Трансмиссия'},
  {id:'clutch',section:'gearing',name:'Сцепление'},
  {id:'dampers',section:'suspension',name:'Амортизаторы'},
  {id:'brakeCooling',section:'chassis',name:'Охлаждение тормозов'},
]);
const sensorKeys=['coolant','oil','gearbox','clutch','brakes','damperF','damperR','motor','inverter'];
const warm={coolant:102,oil:120,gearbox:110,clutch:160,brakes:460,damperF:92,damperR:92,motor:100,inverter:82};
const hot={coolant:118,oil:142,gearbox:135,clutch:205,brakes:620,damperF:118,damperR:118,motor:130,inverter:105};
const construction={
  aurora:['inline',4,1.6,true,0,'Рядная турбочетвёрка','6-ступ. механическая',6,'MacPherson','Торсионная балка',1,1.02],
  veloce:['vee',6,3,true,0,'V6 с двумя турбинами','6-ступ. DCT',6,'Двойные рычаги','Многорычажная',1.65,1.06],
  nord:['inline',5,2.5,true,0,'Рядная турбопятёрка','6-ступ. DCT',6,'MacPherson','Многорычажная',1.3,1.04],
  kerbside:['boxer',4,2,true,0,'Оппозитная турбочетвёрка','6-ступ. секвентальная AWD',6,'Раллийный MacPherson','Раллийный MacPherson',1.5,.94],
  tempest:['vee',10,5.2,false,0,'Атмосферный V10','7-ступ. DCT',7,'Двойные рычаги','Двойные рычаги',2.05,1.03],
  pinnacle:['vee',12,6.5,false,0,'Атмосферный V12','7-ступ. DCT',7,'Pushrod / двойные рычаги','Pushrod / двойные рычаги',2.6,1.08],
  cinder:['vee',8,6.2,false,0,'Атмосферный V8','6-ступ. механическая',6,'Двойные рычаги','Независимая многорычажная',1.25,1.12],
  volt:['electric',0,0,false,2,'Два электромотора и инвертор','Одноступенчатые редукторы AWD',1,'Двойные рычаги','Пневматическая многорычажная',1.9,.97],
  stratos:['boxer',6,4,false,0,'Атмосферная оппозитная шестёрка','6-ступ. секвентальная',6,'MacPherson с отдельным кулаком','Пятирычажная',1.8,.98],
  'apex-gt':['vee',8,4,true,0,'Гоночный V8 с двумя турбинами','7-ступ. секвентальная',7,'Pushrod / двойные рычаги','Pullrod / двойные рычаги',2.35,.96],
};
const profiles=Object.fromEntries(Object.entries(construction).map(([id,row])=>{
  const [architecture,cylinders,displacementLitres,turbo,motors,name,type,gears,front,rear,priceFactor,heatFactor]=row;
  return [id,freeze({id,name,electric:architecture==='electric',engine:{architecture,cylinders,displacementLitres,turbo,motors,name},transmission:{type,gears},suspension:{front,rear},thermal:{warm:{...warm},hot:{...hot},heatFactor},priceFactor})];
}));
export function engineeringProfile(specOrId){const id=typeof specOrId==='string'?specOrId:specOrId?.id;return Object.hasOwn(profiles,id)?profiles[id]:profiles.aurora;}

const optionCache=new Map();
const catalog={
  induction:[440,'Спортивный впуск','Усиленный наддув / впуск','Мощность +3%; тепловая нагрузка +5%.','Мощность +7%; тепловая нагрузка +12%.'],
  internals:[580,'Облегчённая поршневая','Усиленная поршневая','Мощность +2%; масса −0,2%; тепловая нагрузка +2%.','Мощность +5%; масса −0,4%; тепловая нагрузка +4%.'],
  cooling:[330,'Радиатор увеличенного объёма','Гоночный контур охлаждения','Теплоотвод +35%; масса +0,3%; сопротивление +0,2%.','Теплоотвод +75%; масса +0,6%; сопротивление +0,4%.'],
  transmission:[540,'Оптимизированные шестерни','Гоночная коробка','КПД +1%; переключения быстрее; масса −0,2%.','КПД +2%; переключения быстрее; масса −0,4%.'],
  clutch:[290,'Усиленное сцепление','Многодисковое сцепление','КПД +0,3%; теплоотвод сцепления +30%.','КПД +0,6%; теплоотвод сцепления +65%.'],
  dampers:[390,'Регулируемые амортизаторы','Выносные резервуары','Поддержка контакта на неровностях +12%; теплоотвод +35%.','Поддержка контакта на неровностях +25%; теплоотвод +75%.'],
  brakeCooling:[250,'Воздуховоды тормозов','Гоночные воздуховоды','Теплоотвод тормозов +40%; сопротивление +0,2%.','Теплоотвод тормозов +85%; сопротивление +0,4%.'],
};
export function componentOptions(specOrId,category){
  const profile=engineeringProfile(specOrId),key=profile.id+':'+category;
  if(optionCache.has(key))return optionCache.get(key);
  const stock={tier:0,name:'Заводская деталь',price:0,description:'Исходная конструкция без доплаты.'};
  const row=Object.hasOwn(catalog,category)?catalog[category]:null,options=[stock];
  if(row&&!(profile.electric&&['induction','clutch'].includes(category))){
    for(let n=1;n<=2;n++){
      let name=row[n],description=row[n+2];
      if(category==='induction'&&!profile.engine.turbo){name=n===1?'Спортивный впуск':'Впуск переменной длины';}
      if(profile.electric&&category==='internals'){name=n===1?'Обмотки и инвертор Sport':'Высокотоковый привод';description=n===1?'Мощность +2%; масса −0,2%; тепловая нагрузка +2%.':'Мощность +5%; масса −0,4%; тепловая нагрузка +4%.';}
      if(profile.electric&&category==='transmission'){name=n===1?'Оптимизированный редуктор':'Прецизионные редукторы';description=n===1?'КПД +1%; масса −0,2%. Один фиксированный передаточный ряд.':'КПД +2%; масса −0,4%. Прецизионная главная пара без переключения передач.';}
      options.push({tier:n,name,price:Math.round(row[0]*profile.priceFactor*(n===1?1:2.35)/10)*10,description});
    }
  }
  freeze(options);optionCache.set(key,options);return options;
}
export function normalizeComponents(specOrId,raw,owned={}){
  const profile=engineeringProfile(specOrId),components={},errors=[];
  if(raw!==undefined&&(!raw||typeof raw!=='object'||Array.isArray(raw)))errors.push('Некорректные компоненты');
  const source=raw&&typeof raw==='object'&&!Array.isArray(raw)?raw:{};
  for(const key of Object.keys(source))if(!Object.hasOwn(catalog,key))errors.push('Неизвестный компонент: '+key);
  for(const {id,name} of COMPONENT_CATEGORIES){
    const requested=source[id]??0,max=profile.electric&&['induction','clutch'].includes(id)?0:tier(owned?.[id]);
    if(!Number.isInteger(requested)||requested<0||requested>max)errors.push('Недоступный компонент: '+name);
    components[id]=clamp(tier(requested),0,max);
  }
  return {components,errors};
}

// The setup object is stable during a race. Check scalars to support live workshop edits without
// serializing it or allocating a fresh effects object on every simulation frame.
const effectsCache=new WeakMap();
export function componentEffects(specOrId,setup){
  const profile=engineeringProfile(specOrId),c=setup?.components,v=setup?.values;
  const induction=profile.electric?0:tier(c?.induction),internals=tier(c?.internals),cooling=tier(c?.cooling),transmission=tier(c?.transmission),clutch=profile.electric?0:tier(c?.clutch),dampers=tier(c?.dampers),brakeCooling=tier(c?.brakeCooling);
  const duct=clamp(finite(v?.coolingDuct,65),25,100),fan=clamp(finite(v?.fanDuty,70),30,100);
  const cached=setup&&effectsCache.get(setup);
  if(cached&&cached.id===profile.id&&cached.induction===induction&&cached.internals===internals&&cached.cooling===cooling&&cached.transmission===transmission&&cached.clutch===clutch&&cached.dampers===dampers&&cached.brakeCooling===brakeCooling&&cached.duct===duct&&cached.fan===fan)return cached.effects;
  const coolingGain=[1,1.35,1.75][cooling];
  const effects=Object.freeze({
    power:(1+[0,.03,.07][induction])*(1+[0,.02,.05][internals]),
    efficiency:(1+.01*transmission+.003*clutch)*(1-(fan-70)*.00008),
    mass:1-.002*internals-.002*transmission+.003*cooling,
    drag:1+(duct-65)*.00035+.002*cooling+.002*brakeCooling,
    cooling:coolingGain*(.5+.5*duct/65),fanCooling:coolingGain*fan/70,
    gearCooling:1+.18*transmission+.08*cooling,clutchCooling:[1,1.3,1.65][clutch],
    damperSupport:[1,1.12,1.25][dampers],damperCooling:[1,1.35,1.75][dampers],brakeCooling:[1,1.4,1.85][brakeCooling],
    heat:(1+[0,.05,.12][induction])*(1+.02*internals),shiftTime:.12*(1-.15*transmission-.06*clutch),
  });
  if(setup&&typeof setup==='object')effectsCache.set(setup,{id:profile.id,induction,internals,cooling,transmission,clutch,dampers,brakeCooling,duct,fan,effects});
  return effects;
}

export function createThermalState(specOrId,ambient=25){
  const t=clamp(finite(ambient,25),-30,60);
  return {coolant:t,oil:t,gearbox:t,clutch:t,brakes:t,damperF:t,damperR:t,motor:t,inverter:t,time:0,powerFactor:1,brakeFactor:1,damperFactor:1};
}
// Exact reservoir solution of dT/dt = heat - conductance*(T-ambient). Power protection
// couples the reservoirs, integrated in bounded .1 s substeps to limit frame-rate drift.
function reservoir(state,key,ambient,heat,conductance,dt){
  const start=clamp(finite(state[key],ambient),ambient,1100);
  const equilibrium=ambient+heat/conductance;
  state[key]=clamp(equilibrium+(start-equilibrium)*Math.exp(-conductance*dt),ambient,1100);
}
const fade=(temperature,threshold,span,min)=>clamp(1-Math.max(0,temperature-threshold)/span,min,1);
function thermalFactors(state,electric){
  state.powerFactor=electric?Math.min(fade(state.motor,hot.motor,95,.4),fade(state.inverter,hot.inverter,70,.4)):
    Math.min(fade(state.coolant,hot.coolant,100,.4),fade(state.oil,hot.oil,120,.4),fade(state.clutch,hot.clutch,160,.55));
  state.powerFactor=Math.min(state.powerFactor,fade(state.gearbox,hot.gearbox,140,.65));
  state.brakeFactor=fade(state.brakes,hot.brakes,650,.5);
  state.damperFactor=fade(Math.max(state.damperF,state.damperR),hot.damperF,160,.65);
}
export function stepThermal(state,specOrId,setup,input={},dt){
  if(!Number.isFinite(dt)||dt<=0)return state;
  const elapsed=Math.min(dt,30),profile=engineeringProfile(specOrId),effects=componentEffects(profile.id,setup);
  const ambient=clamp(finite(input.ambient,25),-30,60),rpm=clamp(finite(input.rpmFraction),0,1.2),throttle=clamp(finite(input.throttle),0,1),speed=clamp(Math.abs(finite(input.speedKmh)),0,450),brake=clamp(finite(input.brake),0,1),slip=clamp(Math.abs(finite(input.slip)),0,2),road=clamp(finite(input.roadLoad),0,2);
  const requestedWork=throttle*(.3+.7*rpm)*effects.heat*profile.thermal.heatFactor;
  const air=Math.min(2.5,speed/120),flow=(.18+.65*air)*effects.cooling+.3*effects.fanCooling;
  const steps=Math.ceil(elapsed/.1),h=elapsed/steps;
  // Hardware protection limits delivered power and therefore its waste heat. The small idle/RPM
  // losses remain; shutting the throttle and preserving airflow is still the quickest cooldown.
  for(const key of sensorKeys)state[key]=clamp(finite(state[key],ambient),ambient,1100);
  thermalFactors(state,profile.electric);
  for(let n=0;n<steps;n++){
    const work=requestedWork*state.powerFactor;
    reservoir(state,'coolant',ambient,(profile.electric?.95:2.5)*work+(profile.electric?0:.14*rpm),.025*flow,h);
    reservoir(state,'oil',ambient,profile.electric?0:1.7*work+.1*rpm,.015*(.25+.75*flow),h);
    reservoir(state,'gearbox',ambient,(.65*work+.16*rpm)*effects.efficiency,.011*(.5+.45*air)*effects.gearCooling,h);
    reservoir(state,'clutch',ambient,profile.electric?0:(.22*work+1.65*throttle*slip),.012*(.5+.4*air)*effects.clutchCooling,h);
    reservoir(state,'brakes',ambient,brake*speed*.2,.016*(1+air*1.35)*effects.brakeCooling,h);
    reservoir(state,'damperF',ambient,road*(.12+speed/120)*3.2,.014*(1+air*.4)*effects.damperCooling,h);
    reservoir(state,'damperR',ambient,road*(.12+speed/120)*(3.1+slip*.3),.014*(1+air*.4)*effects.damperCooling,h);
    reservoir(state,'motor',ambient,profile.electric?2.4*work:0,.022*flow,h);
    reservoir(state,'inverter',ambient,profile.electric?1.5*work:0,.022*flow,h);
    thermalFactors(state,profile.electric);
  }
  state.time=Math.max(0,finite(state.time))+elapsed;
  return state;
}
export function thermalStatus(specOrId,state){
  const profile=engineeringProfile(specOrId),hotspots=[],warming=[];
  for(const sensor of sensorKeys){
    if(profile.electric&&['oil','clutch'].includes(sensor)||!profile.electric&&['motor','inverter'].includes(sensor))continue;
    const value=finite(state?.[sensor]);
    if(value>=profile.thermal.hot[sensor])hotspots.push(sensor);
    else if(value>=profile.thermal.warm[sensor])warming.push(sensor);
  }
  return hotspots.length?{level:'hot',label:'Перегрев: снизь нагрузку или усили охлаждение',hotspots}:
    warming.length?{level:'warm',label:'Температура повышена',hotspots:warming}:{level:'normal',label:'Температура в рабочем диапазоне',hotspots:[]};
}
