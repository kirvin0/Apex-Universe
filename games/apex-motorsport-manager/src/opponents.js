import {factorySetup,preset} from './tuning.js';

const teams=[
 {name:'Vector Dynamics',driver:'Ковач',skill:68,consistency:70,style:'attack'},
 {name:'Scuderia Bianca',driver:'Бьянки',skill:62,consistency:83,style:'balanced'},
 {name:'Shinkansen Racing',driver:'Сато',skill:72,consistency:66,style:'attack'},
 {name:'Orbite Sport',driver:'Обри',skill:59,consistency:80,style:'economy'},
 {name:'Nordwerk',driver:'Нордстрём',skill:66,consistency:77,style:'balanced'},
];

export function rivalEntries(state,eligible,track){
 const difficulty=state.team.difficulty??'standard';
 return teams.map((team,index)=>{
   const saved=state.opponents?.[index];
   const spec=eligible[(index+state.team.season)%eligible.length];
   const setup=preset(spec,factorySetup(spec),saved?.engineer?'track':'balanced',track.id);
   const skill=team.skill+(saved?.coach?3:0)+(difficulty==='expert'?4:difficulty==='rookie'?-3:0);
   return {id:'r'+index,name:team.name,driverName:team.driver,spec,setup,skill,consistency:team.consistency,
     condition:saved?.condition??100,mode:difficulty==='rookie'?'normal':team.style==='attack'?'push':team.style==='economy'?'save':'normal'};
 });
}

export function settleOpponents(state,participants,reward){
 state.opponents??=teams.map(()=>({credits:1700,condition:100,coach:false,engineer:false}));
 for(const car of participants){
   if(car.player)continue;
   const rival=state.opponents[Number(car.id.slice(1))];
   if(!rival)continue;
   const prize=car.finish==null?350:[2100,1550,1200,925,740,550][car.position-1];
   rival.credits=Math.max(0,rival.credits+Math.round(prize*reward)-510);
   rival.condition=Math.max(40,car.condition-3);
   if(rival.condition<93&&rival.credits>=500){rival.credits-=500;rival.condition=100;}
   if(!rival.engineer&&rival.credits>=3600){rival.credits-=2800;rival.engineer=true;}
   if(!rival.coach&&rival.credits>=4600){rival.credits-=3800;rival.coach=true;}
 }
}
