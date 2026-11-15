// Separate optional local test archive. Never writes career money, XP or setups.
const KEY='apex-grand-prix.practice.v1',MAX_RUNS=8,MAX_POINTS=1800,MAX_CHARS=1800000;
const META=['id','car','track','setup','conditions','initialThermal','focus','time','top','accelerationMs','bestLap','laps','kind','savedAt'];
const forbidden=new Set(['__proto__','prototype','constructor']);
const clone=value=>JSON.parse(JSON.stringify(value));
function valid(record){
  if(!record||typeof record.car!=='string'||record.car.length>64||typeof record.track!=='string'||record.track.length>80||!record.setup||typeof record.setup!=='object'||Array.isArray(record.setup))return false;
  if(record.id!==undefined&&(typeof record.id!=='string'||record.id.length>100))return false;
  if(record.focus!==undefined&&!['engine','gearing','suspension','chassis'].includes(record.focus))return false;
  for(const key of ['savedAt','time','top','accelerationMs','bestLap'])if(record[key]!==undefined&&(!Number.isFinite(record[key])||record[key]<0))return false;
  if(record.savedAt!==undefined&&record.savedAt>8640000000000000)return false;
  return Array.isArray(record.samples)&&record.samples.length>0&&record.samples.length<=MAX_POINTS&&record.samples.every((sample,i)=>sample&&Number.isFinite(sample.t)&&sample.t>=0&&(!i||sample.t>record.samples[i-1].t));
}

function encode(record){
  const columns=[...new Set(record.samples.flatMap(sample=>Object.keys(sample)))].filter(key=>!forbidden.has(key)&&/^[a-zA-Z][a-zA-Z0-9]*$/.test(key)&&record.samples.some(sample=>Number.isFinite(sample[key])));
  const meta=Object.fromEntries(META.filter(key=>record[key]!==undefined).map(key=>[key,record[key]]));
  return {...clone(meta),columns,data:record.samples.map(sample=>columns.map(key=>Number.isFinite(sample[key])?Math.round(sample[key]*1e4)/1e4:null))};
}

function decode(record){
  if(!Array.isArray(record?.columns)||record.columns.length>100||!Array.isArray(record.data)||record.data.length>MAX_POINTS)return null;
  if(!record.columns.every(key=>typeof key==='string'&&!forbidden.has(key)&&/^[a-zA-Z][a-zA-Z0-9]*$/.test(key)))return null;
  const meta=Object.fromEntries(META.filter(key=>record[key]!==undefined).map(key=>[key,record[key]]));
  const samples=record.data.map(row=>Array.isArray(row)&&row.length===record.columns.length?Object.fromEntries(record.columns.flatMap((key,i)=>Number.isFinite(row[i])?[[key,row[i]]]:[])):null);
  const result={...meta,samples};return valid(result)?result:null;
}

export function loadPracticeHistory(storage){
  try{
    if(storage===undefined)storage=globalThis.localStorage;
    const raw=storage?.getItem(KEY);if(!raw||raw.length>MAX_CHARS)return [];
    const saved=JSON.parse(raw);if(saved.version!==1||!Array.isArray(saved.records))return [];
    return saved.records.slice(-MAX_RUNS).map(decode).filter(Boolean);
  }catch{return [];}
}

export function savePracticeHistory(records,storage){
  try{
    if(storage===undefined)storage=globalThis.localStorage;
    const retained=records.filter(valid).slice(-MAX_RUNS).map(encode);
    let payload=JSON.stringify({version:1,records:retained});
    while(payload.length>MAX_CHARS&&retained.length>1){retained.shift();payload=JSON.stringify({version:1,records:retained});}
    if(!storage?.setItem||payload.length>MAX_CHARS)return {ok:false,count:0,reason:'Отчёт доступен в этой игре, но локальный архив переполнен.'};
    storage.setItem(KEY,payload);return {ok:true,count:retained.length};
  }catch{return {ok:false,count:0,reason:'Не удалось сохранить архив испытаний. Текущий отчёт остаётся доступен.'};}
}
