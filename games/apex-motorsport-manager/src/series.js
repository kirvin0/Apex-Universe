const POINTS = [25, 18, 15, 12, 10, 8];
export const series = [
  {id:'rookie', name:'Rookie Cup', cars:['aurora','veloce','nord','kerbside'], laps:4, rounds:3, reward:1, reputation:0, soft:false},
  {id:'touring', name:'Club Touring Series', cars:['veloce','nord','kerbside','cinder','volt'], laps:5, rounds:4, reward:1.6, reputation:6, soft:true},
  {id:'gt', name:'APEX GT Championship', cars:['cinder','tempest','volt','stratos','apex-gt'], laps:6, rounds:5, reward:2.4, reputation:18, soft:true},
  {id:'elite', name:'APEX Elite Series', cars:['tempest','pinnacle','stratos','apex-gt'], laps:8, rounds:6, reward:3.6, reputation:36, soft:true},
];

export function currentSeries(state) {
  return series.find(entry => entry.id === state.team.series) ?? series[0];
}

export function seasonTable(state, season = state.team.season) {
  const scores = new Map();
  for (const result of state.results) {
    if (result.season !== season) continue;
    for (const entry of result.standings) {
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
  if (state.team.reputation < entry.reputation) return false;
  const car = state.garage.find(item => entry.cars.includes(item.specId) && catalog.some(spec => spec.id === item.specId));
  if (!car) return false;
  state.team.series = id;
  state.activeCar = car.id;
  state.practice = null;
  return true;
}

export function roundForecast(seed) {
  // The forecast is stable across retries and shared by practice, qualification and race.
  const pattern = seed % 5;
  return pattern === 0 ? 'rain' : pattern === 1 ? 'showers' : 'dry';
}
