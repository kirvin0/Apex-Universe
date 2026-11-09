import {roundWord} from './format.js';
const POINTS = [25, 18, 15, 12, 10, 8];
export const series = [
  {id:'rookie', name:'Rookie Cup', league:'Rookie', cars:['aurora','veloce','nord','kerbside'], laps:4, rounds:3, reward:1, entryFee:120, reputation:0, finishes:0, workshop:1, simulator:1, soft:false},
  {id:'touring', name:'Club Touring Series', league:'Bronze', cars:['veloce','nord','kerbside','cinder','volt'], laps:5, rounds:4, reward:1.6, entryFee:250, reputation:6, finishes:2, workshop:1, simulator:1, soft:true},
  {id:'gt', name:'APEX GT Championship', league:'Silver', cars:['cinder','tempest','volt','stratos','apex-gt'], laps:6, rounds:5, reward:2.4, entryFee:400, reputation:18, finishes:6, workshop:2, simulator:1, soft:true},
  {id:'gold', name:'APEX Gold Championship', league:'Gold', cars:['tempest','pinnacle','stratos','apex-gt'], laps:7, rounds:5, reward:3, entryFee:550, reputation:30, finishes:10, workshop:2, simulator:2, soft:true},
  {id:'elite', name:'APEX Elite Series', league:'APEX Elite', cars:['tempest','pinnacle','stratos','apex-gt'], laps:8, rounds:6, reward:3.6, entryFee:700, reputation:36, finishes:15, workshop:3, simulator:3, soft:true},
];

export function currentSeries(state) {
  return series.find(entry => entry.id === state.team.series) ?? series[0];
}

export function seasonTable(state, season = state.team.season) {
  const scores = new Map();
  for (const result of state.results) {
    if (result.season !== season) continue;
    for (const entry of result.standings??[]) {
      const player = entry.id === 'player' || (!entry.id && entry.position === result.place);
      const id = player ? 'player' : entry.id ?? entry.name;
      const score = scores.get(id) ?? {id, name:player ? state.team.name : entry.name, points:0, wins:0};
      score.points += entry.time == null ? 0 : POINTS[entry.position-1] ?? 0;
      score.wins += Number(entry.position === 1 && entry.time != null);
      scores.set(id, score);
    }
  }
  return [...scores.values()].sort((a,b) => b.points-a.points || b.wins-a.wins || a.id.localeCompare(b.id));
}

export function enterSeries(state,id,catalog) {
  const entry = series.find(item => item.id === id);
  if (!entry || entry.id === currentSeries(state).id || state.team.round || state.grid || state.race) return false;
  if (!leagueStatus(state,catalog).find(item=>item.id===id)?.available) return false;
  const car = state.garage.find(item => entry.cars.includes(item.specId) && catalog.some(spec => spec.id === item.specId));
  if (!car) return false;
  state.team.series = id;
  const earned=state.team.highestLeague??state.team.league??'rookie';
  state.team.highestLeague=series.findIndex(s=>s.id===id)>series.findIndex(s=>s.id===earned)?id:earned;
  state.team.league=state.team.highestLeague;
  state.activeCar = car.id;
  state.practice = null;
  state.gridFingerprint = null;
  return true;
}

export function leagueStatus(state,cars){
  const completed=state.clock?.rounds??state.results.length;
  return series.map(entry=>{
    const current=entry.id===currentSeries(state).id;
    const requirements=[
      {label:'Репутация '+entry.reputation,met:state.team.reputation>=entry.reputation},
      {label:'Завершить '+entry.finishes+' '+roundWord(entry.finishes),met:completed>=entry.finishes},
      {label:'Мастерская уровня '+entry.workshop,met:state.facilities.workshop>=entry.workshop},
      {label:'Симулятор уровня '+entry.simulator,met:state.facilities.simulator>=entry.simulator},
      {label:'Автомобиль по регламенту',met:state.garage.some(car=>entry.cars.includes(car.specId)&&cars.some(spec=>spec.id===car.specId))},
      {label:'Начало сезона до квалификации',met:!state.team.round&&!state.grid&&!state.race},
    ];
    return {id:entry.id,name:entry.name,league:entry.league,requirements,available:!current&&requirements.every(requirement=>requirement.met),current};
  });
}

export function roundForecast(seed) {
  // The forecast is stable across retries and shared by practice, qualification and race.
  const pattern = seed % 5;
  return pattern === 0 ? 'rain' : pattern === 1 ? 'showers' : 'dry';
}
