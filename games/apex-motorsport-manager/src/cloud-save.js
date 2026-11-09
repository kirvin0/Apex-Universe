// Keep career authority intact while bounding optional archived measurements.
// Yandex Player.setData: 200 KB per player; reserve headroom for the transport wrapper.
export const CLOUD_LIMIT=195000;
const allRivals=snapshot=>[...(snapshot.opponents??[]),...Object.values(snapshot.opponentLeagues??{}).flat()];
const bytes=data=>new TextEncoder().encode(JSON.stringify({manager:data})).length;
const pruneDetail=result=>{
 delete result.laps;delete result.sectorHistory;
 for(const entry of result.standings??[])delete entry.history;
 if(result.telemetry){delete result.telemetry.samples;delete result.telemetry.trace;}
};
export function cloudSnapshot(data){
 const snapshot=structuredClone(data);
 snapshot.results=(snapshot.results??[]).filter((result,index)=>index<30||result.season===snapshot.team.season);
 snapshot.results.forEach((result,index)=>{
  for(const entry of result.standings??[])delete entry.history;
  if(index>=6)pruneDetail(result);
 });
 snapshot.seasons=snapshot.seasons?.slice(0,50);
 // Rival totals, debt, projects, personnel and vehicle remain authoritative.
 // Their accounting history can be shortened without minting money or resetting development.
 for(const rival of allRivals(snapshot))if(rival.history)rival.history=rival.history.slice(-20);
 delete snapshot.rivalMarket; // Rebuilt from the local canonical catalog on the next context.
 if(bytes(snapshot)>CLOUD_LIMIT){
  snapshot.results.forEach((result,index)=>{if(index>=3)pruneDetail(result);});
  for(const rival of allRivals(snapshot))if(rival.history)rival.history=rival.history.slice(-8);
  if(snapshot.ledger)snapshot.ledger=snapshot.ledger.slice(0,80);
  if(snapshot.history)snapshot.history=snapshot.history.slice(0,60);
 }
 if(bytes(snapshot)>CLOUD_LIMIT){
  snapshot.results=snapshot.results.filter((result,index)=>index<12||result.season===snapshot.team.season);
  snapshot.results.forEach((result,index)=>{if(index>0)pruneDetail(result);});
  for(const rival of allRivals(snapshot))if(rival.history)rival.history=rival.history.slice(-4);
  if(snapshot.history)snapshot.history=snapshot.history.slice(0,35);
 }
 // Never trim the current race, financial balances, contracts, projects, garages,
 // earned achievements or active-season classification to make an upload fit.
 if(bytes(snapshot)>CLOUD_LIMIT)throw Error('Для этой карьеры облачная копия слишком велика. Экспортируйте файл в настройках.');
 return snapshot;
}
