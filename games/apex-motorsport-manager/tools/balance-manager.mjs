#!/usr/bin/env node
/**
 * Reproducible legal-API policy runs. This tool does not grant money, assign
 * results, skip races, alter ratings, or fabricate event/league progression.
 * Direct choices are the same preparation fields exposed by the UI.
 * --seed changes only race.seed after core.startRace, before the first tick;
 * official qualifying, weather, calendar and finance remain core-controlled.
 * Example: node tools/balance-manager.mjs --rounds 140 --output-dir <folder>
 */
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {resolve,join} from 'node:path';
import {tmpdir} from 'node:os';
import {createHash} from 'node:crypto';
import {isDeepStrictEqual} from 'node:util';
import * as core from '../src/core.js';
import {series,currentSeries,enterSeries,leagueStatus} from '../src/series.js';
import {createRace,runRace,setCommand} from '../src/race.js';
import {factorySetup,preset} from '../src/tuning.js';
import {cloudSnapshot,CLOUD_LIMIT} from '../src/cloud-save.js';
import {limits,driverStats,disciplines} from '../src/management-state.js';

const universe=JSON.parse(readFileSync(new URL('../src/universe.json',import.meta.url)));
const scenarioNames=['budget','strong-driver','engineering','expensive-car','good-strategy','bad-investment','overstaff-recovery','long-career'];
const sourceFiles=['core','economy','development','management-state','series','opponents','race','sim-physics','tuning','career-save','cloud-save','progression'];
const bytes=value=>Buffer.byteLength(JSON.stringify(value),'utf8');
const spec=id=>universe.cars.find(car=>car.id===id);
const selected=state=>state.garage.find(car=>car.id===state.activeCar);
const pilot=state=>state.personnel.find(person=>person.id===state.driver);
const allRosters=state=>[state.opponents??[],...Object.values(state.opponentLeagues??{})];
const sum=list=>list.reduce((total,value)=>total+value,0);
const requireThat=(value,message)=>{if(!value)throw Error(message);};
const hashSources=()=>Object.fromEntries(sourceFiles.map(name=>[name,createHash('sha256').update(readFileSync(new URL('../src/'+name+'.js',import.meta.url))).digest('hex')]));

function parseArgs(argv){
 const options={rounds:140,shortRounds:18,seed:20261109,seedCount:3,outputDir:join(tmpdir(),'apex-manager-balance'),scenario:'all',benchmark:true,progressEvery:10};
 for(let i=0;i<argv.length;i++){
  const argument=argv[i];
  if(argument==='--help'||argument==='-h'){
   console.log('Usage: node tools/balance-manager.mjs [--output-dir PATH] [--rounds 140] [--short-rounds 18] [--seed UINT32] [--seed-count 3] [--scenario all|'+scenarioNames.join('|')+'] [--no-benchmark] [--progress-every 10]');
   return null;
  }
  if(argument==='--no-benchmark'){options.benchmark=false;continue;}
  const keys={'--output-dir':'outputDir','--rounds':'rounds','--short-rounds':'shortRounds','--seed':'seed','--seed-count':'seedCount','--scenario':'scenario','--progress-every':'progressEvery'};
  const key=keys[argument];requireThat(key,'Unknown argument '+argument);requireThat(i+1<argv.length,'Missing value for '+argument);options[key]=argv[++i];
 }
 for(const key of ['rounds','shortRounds','seed','seedCount','progressEvery']){
  options[key]=Number(options[key]);requireThat(Number.isSafeInteger(options[key])&&options[key]>=(key==='seed'?0:1),'Invalid '+key);
 }
 requireThat(options.seed<=0xffffffff,'Seed must fit uint32');requireThat(options.seedCount<=10,'Seed count is bounded to10');
 requireThat(options.rounds<=1000&&options.shortRounds<=1000,'Round count is bounded to 1000');
 requireThat(options.scenario==='all'||scenarioNames.includes(options.scenario),'Unknown scenario '+options.scenario);
 options.outputDir=resolve(options.outputDir);return options;
}
function seedFor(base,round){return (base+Math.imul(round+1,2654435761))>>>0;}
function rivalAuthority(roster){return roster.map(({history,...rival})=>rival);}
function authority(state){
 return {team:state.team,clock:state.clock,finance:state.finance,garage:state.garage,activeCar:state.activeCar,personnel:state.personnel,driver:state.driver,
  sponsor:state.sponsor,facilities:state.facilities,factory:state.factory,research:state.research,projects:state.projects,construction:state.construction,
  strategy:state.strategy,qualifyingOptions:state.qualifyingOptions,achievements:state.achievements,settledEvents:state.settledEvents,
  race:state.race,opponentSeries:state.opponentSeries,opponents:rivalAuthority(state.opponents??[]),
  opponentLeagues:Object.fromEntries(Object.entries(state.opponentLeagues??{}).map(([id,roster])=>[id,rivalAuthority(roster)]))};
}
function firstDifference(a,b,path='state'){
 if(Object.is(a,b))return null;
 if(!a||!b||typeof a!=='object'||typeof b!=='object')return path;
 for(const key of new Set([...Object.keys(a),...Object.keys(b)])){
  if(!Object.hasOwn(a,key)||!Object.hasOwn(b,key))return path+'.'+key;
  const difference=firstDifference(a[key],b[key],path+'.'+key);if(difference)return difference;
 }
 return null;
}
class Audit{
 constructor(state,name){this.name=name;this.initialCash=state.team.credits;this.net=this.initialCash;this.receipts=new Map();this.actions=[];this.checks=0;this.maxSaveBytes=0;this.cloud=[];this.violations=[];this.stage='initial';}
 validate(state,stage){
  this.stage=stage;this.checks++;
  const json=JSON.stringify(state),raw=JSON.parse(json);this.maxSaveBytes=Math.max(this.maxSaveBytes,Buffer.byteLength(json));
  requireThat(core.validSave(state,universe),this.name+' invalid live career at '+stage);
  requireThat(core.validSave(raw,universe),this.name+' invalid JSON at '+stage);
  const restored=core.migrateSave(raw,universe);requireThat(restored,this.name+' cannot restore at '+stage);
  requireThat(isDeepStrictEqual(raw,restored),this.name+' changed on restore at '+stage+' / '+firstDifference(raw,restored));
  requireThat(Number.isSafeInteger(state.team.credits)&&state.team.credits>=0,'Negative/non-integer cash');
  requireThat(Number.isSafeInteger(state.finance.debt)&&state.finance.debt>=0,'Negative/non-integer expense debt');
  requireThat(state.team.credits-state.finance.debt===this.net,'Player receipt reconciliation failed at '+stage+': '+(state.team.credits-state.finance.debt)+' != '+this.net);
  requireThat(new Set(state.ledger.map(entry=>entry.id)).size===state.ledger.length,'Duplicate player receipt IDs');
  for(const person of state.personnel.filter(person=>person.role==='Пилот')){
   requireThat(person.age>=16&&person.age<=50&&person.potential<=99,'Player driver age/potential escaped bounds');
   for(const key of driverStats)requireThat(person.stats[key]>=1&&person.stats[key]<=99&&person.stats[key]<=person.potential+1e-9,'Player stat escaped potential '+person.id+'.'+key);
  }
  for(const key of ['garage','workshop','simulator'])requireThat(state.facilities[key]>=1&&state.facilities[key]<=limits.facility,'Facility escaped bounds');
  for(const key of disciplines){requireThat(state.factory[key]>=0&&state.factory[key]<=limits.factory,'Factory escaped bounds');for(const car of state.garage)requireThat(car.parts[key]>=0&&car.parts[key]<=limits.parts,'Part escaped bounds');}
  for(const level of Object.values(state.research))requireThat(level>=0&&level<=limits.research,'Research escaped bounds');
  for(const roster of allRosters(state))for(const rival of roster){
   requireThat(rival.totalIncome-rival.totalSpent===rival.credits,'Rival cash not funded '+rival.id);
   requireThat(rival.credits>=0&&rival.debt>=0,'Rival negative balance/debt');
   requireThat(rival.engineering<=5&&rival.base.level<=4,'Rival base/engineering escaped bounds');
   for(const value of Object.values(rival.development))requireThat(value>=0&&value<=6,'Rival development escaped bounds');
   for(const value of Object.values(rival.driver.stats))requireThat(value>=0&&value<=rival.driver.potential+1e-9,'Rival stat escaped potential');
  }
  return restored;
 }
 receiptsAfter(state){
  for(const receipt of [...state.ledger].reverse())if(!this.receipts.has(receipt.id)){
   this.receipts.set(receipt.id,structuredClone(receipt));
   // Paying an already-recognized expense debt transfers cash to creditors.
   // Its cost was recognized by the original wage/upkeep/entry receipt.
   if(receipt.type!=='debt-repayment')this.net+=receipt.amount;
  }
 }
 action(state,label,execute,detail={}){
  const before={cash:state.team.credits,debt:state.finance.debt};
  const accepted=execute();this.receiptsAfter(state);
  this.actions.push({round:state.clock.rounds,season:state.team.season,action:label,accepted:!!accepted,...detail,before,after:{cash:state.team.credits,debt:state.finance.debt}});
  this.validate(state,'action:'+label);return accepted;
 }
 cloudCheck(state,round){
  const before=JSON.stringify(state);
  try{
   const compact=cloudSnapshot(state),payloadBytes=bytes({manager:compact});
   requireThat(payloadBytes<=CLOUD_LIMIT,'Cloud exceeds transport budget');
   const restored=core.migrateSave(JSON.parse(JSON.stringify(compact)),universe);
   requireThat(restored&&core.validSave(restored,universe),'Cloud cannot restore');
   requireThat(isDeepStrictEqual(authority(state),authority(restored)),'Cloud changed authority / '+firstDifference(authority(state),authority(restored)));
   requireThat(JSON.stringify(state)===before,'Cloud changed local state');
   const localReplay=core.migrateSave(JSON.parse(before),universe);
   runRace(localReplay.race,30000);runRace(restored.race,30000);
   requireThat(isDeepStrictEqual(localReplay.race,restored.race),'Cloud midrace replay diverged');
   this.cloud.push({round,payloadBytes,replayEquivalent:true,authorityPreserved:true});
  }catch(error){
   const failure={round,error:error.message,localSaveBytes:bytes(state)};this.cloud.push(failure);this.violations.push({stage:'cloud',...failure});
  }
 }
}
function availableCash(state,reserve){return state.finance.debt===0&&state.team.credits>=reserve;}
function safeSponsor(state,audit){
 if(!state.sponsor)audit.action(state,'sponsor',()=>core.signSponsor(state,state.team.reputation>=28?'apex':'steady'));
}
function decisions(state,audit){
 for(const item of [...state.decisions]){
  const option=item.id==='debt-recovery'?'economize':item.id==='podium-publicity'?'rest':'save';
  audit.action(state,'decision',()=>core.resolveDecision(state,item.id,option),{id:item.id,option});
 }
}
function recover(state,audit,{allowAdvance=true,repairAt=78}={}){
 if(allowAdvance&&state.team.credits<1000&&(state.finance.debt>0||!core.serviceQuote(state).available))audit.action(state,'advance',()=>core.requestAdvance(state));
 if(state.finance.debt>0&&state.team.credits>0)audit.action(state,'repay-expense-debt',()=>core.repayExpenseDebt(state));
 if(selected(state).condition<repairAt){
  let quote=core.serviceQuote(state);
  if(!quote.available&&allowAdvance&&state.team.credits<1000){audit.action(state,'repair-advance',()=>core.requestAdvance(state));if(state.finance.debt&&state.team.credits)audit.action(state,'repay-before-repair',()=>core.repayExpenseDebt(state));quote=core.serviceQuote(state);}
  if(quote.available)audit.action(state,'service',()=>core.serviceCar(state),{quote});
 }
}
function hire(state,audit,id,assign=false){
 const result=audit.action(state,'hire:'+id,()=>core.hire(state,id,{rounds:9}));if(result&&assign)state.driver=id;return result;
}
function buyCar(state,audit,id){
 const result=audit.action(state,'buy:'+id,()=>core.buy(state,spec(id)));if(result)state.activeCar=state.garage.find(car=>car.specId===id).id;return result;
}
function renewWanted(state,audit,ids,reserve=1200){
 for(const person of [...state.personnel])if(ids.includes(person.id)&&person.remaining!=null&&person.remaining<=2&&availableCash(state,person.wage+reserve))audit.action(state,'renew:'+person.id,()=>core.renew(state,person.id));
}
function startPart(state,audit,id,reserve){
 const quote=core.projectQuote(state,universe,id,{approach:'safe'});
 if(quote?.available&&state.team.credits>=quote.cost+reserve)return audit.action(state,'development:'+id,()=>core.beginDevelopment(state,universe,id,{approach:'safe'}),{cost:quote.cost,risk:quote.risk,rounds:quote.rounds});
 return false;
}
function initialize(state,audit,name){
 if(name==='strong-driver')hire(state,audit,'d2',true);
 if(name==='engineering'){
  if(hire(state,audit,'e1'))audit.action(state,'release:eng',()=>core.releaseEmployee(state,'eng'));
  startPart(state,audit,'part:suspension',1200);
 }
 if(name==='expensive-car')buyCar(state,audit,'veloce');
 if(name==='bad-investment'){
  for(const key of ['cooling','reliability','aero','transmission','weight'])startPart(state,audit,'factory:'+key,0);
 }
 if(name==='overstaff-recovery')for(const id of ['d2','e1','m1','s1'])hire(state,audit,id,id==='d2');
 if(name==='long-career'){
  hire(state,audit,'young',true);
  for(const id of ['starter','mech'])audit.action(state,'release:'+id,()=>core.releaseEmployee(state,id));
 }
 audit.validate(state,'initialized');
}
function smartStrategy(state,c){
 const forecast=c.forecast,laps=c.laps;
 const mode=(pilot(state)?.stats.concentration??0)>=70?'push':'normal';
 const consumption=13.5*(mode==='push'?1.16:1);
 let pitLap=null,compound=forecast==='rain'?'wet':'hard';
 if(forecast==='showers')pitLap=Math.max(1,laps-6);
 else if(consumption*laps+8>100)pitLap=Math.ceil(laps/2);
 const fuel=pitLap==null?Math.ceil(consumption*laps+8):Math.ceil(Math.max(pitLap*consumption+8,consumption*laps-55+8));
 return {mode,compound,fuel:Math.max(40,Math.min(100,fuel)),pitLap,pitCompound:forecast==='dry'?'hard':'wet',powerMode:'balanced'};
}
function prepare(state,audit,name,index){
 let c=core.context(state,universe);
 const smart=['good-strategy','long-career','expensive-car','engineering','strong-driver','overstaff-recovery'].includes(name);
 const active=selected(state);
 active.setup=preset(c.spec,active.setup,'track',c.track.id);
 active.setup.compound=c.forecast==='rain'?'wet':'sport';
 state.strategy=smart?smartStrategy(state,c):{mode:'normal',compound:'sport',fuel:100,pitLap:null,pitCompound:'hard',powerMode:'balanced'};
 state.qualifyingOptions={mode:'attack',compound:c.forecast==='dry'?(c.championship.soft?'soft':'hard'):'wet'};
 // Practice comparisons are real, measured attempts, not a hidden performance bonus.
 if(name==='engineering'||name==='long-career'&&index%6===0){
  const practice=core.practice(state,universe);requireThat(practice,'Practice rejected a raceable car');
  if(practice.recommendedSetup)audit.action(state,'apply-practice',()=>core.applyPracticeRecommendation(state,universe),{comparisons:practice.comparisons.length,measuredGain:practice.time-practice.recommendedTime});
 }
 audit.validate(state,'prepared');return core.context(state,universe);
}
function releaseForRecovery(state,audit){
 for(const id of ['d2','e1','m1','s1','eng','mech'])if(state.personnel.some(person=>person.id===id))audit.action(state,'recovery-release:'+id,()=>core.releaseEmployee(state,id));
}
function pursueLeague(state,audit){
 const current=series.findIndex(item=>item.id===state.team.series),next=series[current+1];if(!next)return;
 const reserve=1800;
 if(!state.garage.some(car=>next.cars.includes(car.specId))){
  const wanted=next.id==='touring'?'veloce':'tempest',price=spec(wanted).price;
  if(availableCash(state,price+reserve)){
   for(const car of [...state.garage])if(car.id!==state.activeCar&&state.garage.length>=state.facilities.garage+1&&core.carSaleQuote(state,universe,car.id).available)audit.action(state,'sell:'+car.specId,()=>core.sellCar(state,universe,car.id));
   if(state.garage.length<state.facilities.garage+1){
    const oldActive=state.activeCar;
    if(buyCar(state,audit,wanted)&&!currentSeries(state).cars.includes(wanted))state.activeCar=oldActive;
   }
  }
 }
 for(const key of ['workshop','simulator'])if(state.facilities[key]<next[key]&&!state.construction){
  const quote=core.facilityOptions(state).find(item=>item.id===key);
  if(quote?.available&&state.team.credits>=quote.cost+reserve)audit.action(state,'construction:'+key,()=>core.startConstruction(state,key),{cost:quote.cost,rounds:quote.rounds});
 }
 if(leagueStatus(state,universe.cars).find(item=>item.id===next.id)?.available){
  audit.action(state,'enter:'+next.id,()=>enterSeries(state,next.id,universe.cars));
  core.context(state,universe);
  for(const car of [...state.garage])if(car.id!==state.activeCar&&(!next.cars.includes(car.specId)||car.specId==='aurora')&&core.carSaleQuote(state,universe,car.id).available)audit.action(state,'sell:'+car.specId,()=>core.sellCar(state,universe,car.id));
 }
}
function longPolicy(state,audit,index){
 pursueLeague(state,audit);
 renewWanted(state,audit,['young','coach'],1300);
 if(!state.personnel.some(person=>person.id==='young')&&availableCash(state,2200))hire(state,audit,'young',true);
 const next=series[series.findIndex(item=>item.id===state.team.series)+1];
 const savingForCar=next&&!state.garage.some(car=>next.cars.includes(car.specId));
 if(state.team.series==='elite'&&!state.personnel.some(person=>person.id==='coach')&&availableCash(state,18000))hire(state,audit,'coach');
 const driver=pilot(state),trainingEvery=state.personnel.some(person=>person.id==='coach')?1:savingForCar?6:3;
 if(driver&&index%trainingEvery===0&&availableCash(state,2500)){
  const weights={pace:1.7,concentration:1.25,qualifying:.75,wetWeather:.85,tyreManagement:.7,overtaking:.35,defending:.35,feedback:.25};
  const focus=[...driverStats].sort((a,b)=>(driver.potential-driver.stats[b])*weights[b]-(driver.potential-driver.stats[a])*weights[a])[0];
  const quote=core.trainingQuote(state,driver.id,focus);
  if(quote.available)audit.action(state,'train:'+focus,()=>core.trainDriver(state,driver.id,focus),{cost:quote.cost,gain:quote.gain,rounds:quote.rounds});
 }
 if(!savingForCar&&availableCash(state,6000)){
  const priorities=['part:power','part:suspension','part:transmission','part:brakes','part:aero','part:weight','research:engine','part:cooling','part:reliability'];
  const target=priorities.find(id=>core.projectQuote(state,universe,id,{approach:'safe'})?.available);
  if(target)startPart(state,audit,target,4000);
 }
 if(state.team.series==='elite'&&availableCash(state,22000)){
  const key=['power','transmission','suspension','aero','weight'].find(key=>state.factory[key]<2);
  if(key)startPart(state,audit,'factory:'+key,14000);
 }
 if(state.team.series==='elite'&&!state.garage.some(car=>car.specId==='stratos')&&availableCash(state,72000))buyCar(state,audit,'stratos');
}
function policy(state,audit,name,index){
 safeSponsor(state,audit);decisions(state,audit);
 if(name==='overstaff-recovery'&&index===4)releaseForRecovery(state,audit);
 recover(state,audit,{allowAdvance:name!=='overstaff-recovery'||index>=4,repairAt:name==='bad-investment'?55:78});
 if(name==='strong-driver'){
  renewWanted(state,audit,['d2']);
  if(index%3===0&&availableCash(state,2000)&&pilot(state)?.id==='d2'&&core.trainingQuote(state,'d2','concentration').available)audit.action(state,'train:concentration',()=>core.trainDriver(state,'d2','concentration'));
 }
 if(name==='engineering'){
  renewWanted(state,audit,['e1']);
  if(availableCash(state,2200)){const id=['part:power','part:suspension','part:brakes','part:aero','part:transmission'].find(id=>core.projectQuote(state,universe,id,{approach:'safe'})?.available);if(id)startPart(state,audit,id,1500);}
 }
 if(name==='long-career')longPolicy(state,audit,index);
 audit.validate(state,'policy');
}
function ageSummary(state){return state.personnel.filter(person=>person.role==='Пилот').map(person=>({id:person.id,age:person.age,potential:person.potential,stamina:person.stamina,skill:person.skill,stats:person.stats}));}
function scenarioSummary(state,audit,rows,visited,error){
 const places=rows.filter(row=>row.finished).map(row=>row.place),rivals=allRosters(state).flat();
 const receipts=[...audit.receipts.values()],trace=[...receipts.map(entry=>({round:entry.step,cash:entry.balance,debt:entry.debt})),...audit.actions.flatMap(action=>[{round:action.round,...action.before},{round:action.round,...action.after}]),...rows.map(row=>({round:row.number,cash:row.cash,debt:row.debt}))];
 const debtTrace=trace.filter(point=>point.debt>0),lastDebtRound=debtTrace.length?Math.max(...debtTrace.map(point=>point.round)):null;
 const costs=Object.fromEntries(['wages','upkeep','entry-fee','development','training','construction','service','purchase','car-purchase','severance','advance-repayment'].map(type=>[type,-sum(receipts.filter(entry=>entry.type===type).map(entry=>entry.amount))]));
 const typeTotals={};for(const receipt of audit.receipts.values())typeTotals[receipt.type]=(typeTotals[receipt.type]??0)+receipt.amount;
 return {initialCash:audit.initialCash,completedRounds:rows.length,finished:places.length,dnfs:rows.length-places.length,meanPlace:places.length?sum(places)/places.length:null,
  places:rows.map(row=>row.place),wins:rows.filter(row=>row.place===1&&row.finished).length,balance:state.team.credits,debt:state.finance.debt,advanceRemaining:state.finance.advance?.remaining??0,
  minCash:Math.min(audit.initialCash,...trace.map(point=>point.cash)),maxDebt:Math.max(0,...trace.map(point=>point.debt)),costs,netCashChange:state.team.credits-state.finance.debt-audit.initialCash,netCashChangePerRound:rows.length?(state.team.credits-state.finance.debt-audit.initialCash)/rows.length:null,
  peakLeague:state.team.highestLeague??state.team.series,visitedLeagues:[...visited],allFiveLeagues:visited.size===5,season:state.team.season,reputation:state.team.reputation,
  age:ageSummary(state),facilities:state.facilities,factory:state.factory,research:state.research,garage:state.garage.map(({id,specId,condition,parts,paidPrice,partsInvestment})=>({id,specId,condition,parts,paidPrice:paidPrice??0,partsInvestment:partsInvestment??0})),
  saveBytes:bytes(state),peakSaveBytes:audit.maxSaveBytes,jsonRoundtripChecks:audit.checks,cloudChecks:audit.cloud.length,cloudFailures:audit.cloud.filter(item=>item.error).length,
  receiptsObserved:audit.receipts.size,receiptTypeTotals:typeTotals,budgetReconciles:state.team.credits-state.finance.debt===audit.net,rivalBudgetReconciles:rivals.every(rival=>rival.totalIncome-rival.totalSpent===rival.credits),
  firstDebtRound:debtTrace.length?Math.min(...debtTrace.map(point=>point.round)):null,lastDebtRound,recoveryRound:lastDebtRound==null?null:rows.find(row=>row.number>=Math.max(5,lastDebtRound)&&row.debt===0)?.number??null,
  boundsPassed:!error,violations:audit.violations,error:error??null};
}
async function runScenario(name,options){
 const difficulty=name==='expensive-car'?'rookie':name==='overstaff-recovery'?'expert':'standard';
 const state=core.initial(universe,'Balance '+name,'#65766a',difficulty),audit=new Audit(state,name),rows=[],visited=new Set(['rookie']);
 const count=name==='long-career'?options.rounds:options.shortRounds;let error=null;
 // Requested count belongs to evidence, never to authority or a fabricated result.
 const began=performance.now();
 try{
  audit.validate(state,'initial');initialize(state,audit,name);
  for(let index=0;index<count;index++){
   policy(state,audit,name,index);const c=prepare(state,audit,name,index);visited.add(state.team.series);
   requireThat(core.inspect(c).length===0,'Weekend blocked: '+core.inspect(c).join(' '));
   const grid=core.qualify(state,universe);requireThat(grid?.length===6&&grid.every(car=>Number.isFinite(car.time)&&car.time>0),'Qualification failed');audit.validate(state,'qualified');
   requireThat(core.startRace(state,universe),'Start rejected');state.race.seed=seedFor(options.seed,index);audit.validate(state,'started');
   const simulationSeed=state.race.seed,atLeagueEntry=index===0||rows.at(-1)?.series!==state.team.series;
   const raceBegan=performance.now();runRace(state.race,350);audit.validate(state,'midrace');
   if(index%10===0||atLeagueEntry)audit.cloudCheck(state,index+1);
   if(name==='good-strategy'||name==='long-career'){
    const car=state.race.participants.find(car=>car.player),remaining=Math.max(0,state.race.laps-car.distance/state.race.track.length);
    if(car.fuel<remaining*13.5+4&&!car.pit&&!car.pitRequested&&car.plannedPitLap==null)setCommand(state.race,'player','mode','save');
   }
   runRace(state.race,30000);const raceMs=performance.now()-raceBegan;
   requireThat(state.race.finished,'Simulation step limit exhausted');audit.validate(state,'race-finished');
   const car=state.race.participants.find(car=>car.player),eventId=state.race.eventId;
   const row={number:index+1,season:state.team.season,round:state.team.round+1,series:state.team.series,forecast:c.forecast,contextSeed:c.seed,simulationSeed,eventId,specId:car.spec.id,driverId:state.driver,
    gridPosition:grid.findIndex(entry=>entry.id==='player')+1,place:car.position,finished:car.finish!=null,retired:car.retired,retirementReason:car.retirementReason??null,time:car.finish,best:car.best,
    condition:car.condition,fuel:car.fuel,wear:car.wear,pits:car.pitCount,pitTime:car.pitTime,errors:car.telemetry.errorCount,telemetry:structuredClone(car.telemetry),ticks:state.race.tick,raceCpuMs:raceMs,strategy:structuredClone(state.strategy)};
   requireThat(core.finish(state),'Settlement rejected at event '+eventId);audit.receiptsAfter(state);audit.validate(state,'settled');
   row.cash=state.team.credits;row.debt=state.finance.debt;row.prize=state.results[0].prize;row.sponsor=state.results[0].sponsor;row.points=state.results[0].points;rows.push(row);
   requireThat(state.results[0].eventId===eventId&&state.results[0].place===row.place&&state.results[0].finished===row.finished,'Settlement differs from actual simulation');
   if((index+1)%options.progressEvery===0||index+1===count)console.log(JSON.stringify({progress:name,round:index+1,series:state.team.series,cash:state.team.credits,debt:state.finance.debt,lastPlace:row.place}));
   // Yield between rounds so tools receive incremental output during long careers.
   await new Promise(resolve=>setImmediate(resolve));
  }
 }catch(caught){error=caught.message;audit.violations.push({stage:audit.stage,error});}
 const summary=scenarioSummary(state,audit,rows,visited,error);summary.requestedRounds=count;
 const result={name,seed:options.seed,difficulty,elapsedMs:performance.now()-began,summary,rounds:rows,actions:audit.actions,cloud:audit.cloud,receipts:[...audit.receipts.values()]};
 writeFileSync(join(options.outputDir,name+'-evidence.json'),JSON.stringify(result,null,2));
 writeFileSync(join(options.outputDir,name+'-fixture.json'),JSON.stringify(state,null,2));
 if(name==='long-career')writeFileSync(join(options.outputDir,'advanced-fixture.json'),JSON.stringify(state,null,2));
 console.log(JSON.stringify({scenario:name,seed:options.seed,completed:summary.completedRounds,meanPlace:summary.meanPlace,cash:summary.balance,maxDebt:summary.maxDebt,recoveryRound:summary.recoveryRound,peakLeague:summary.peakLeague,cloudFailures:summary.cloudFailures,error}));return result;
}
function benchmark(options){
 const baseline=core.initial(universe,'CPU benchmark','#65766a'),c=core.context(baseline,universe),times=[];let ticks=0;
 for(let index=0;index<12;index++){
  const race=createRace({...c,seed:seedFor(options.seed,index)}),start=performance.now();runRace(race,30000);
  times.push(performance.now()-start);ticks+=race.tick;requireThat(race.finished,'CPU benchmark did not finish');
 }
 const sorted=[...times].sort((a,b)=>a-b);
 return {cars:6,races:times.length,dt:.25,totalTicks:ticks,totalCpuMs:sum(times),medianRaceCpuMs:sorted[Math.floor(sorted.length/2)],minRaceCpuMs:sorted[0],maxRaceCpuMs:sorted.at(-1),ticksPerCpuSecond:ticks/sum(times)*1000,scope:'pure simulation CPU; excludes browser renderer, FPS, cloud, validation and settlement'};
}
function strategyContrasts(options){
 const rows=[];
 for(let seedIndex=0;seedIndex<options.seedCount;seedIndex++){
  const seed=(options.seed+Math.imul(seedIndex,1013904223))>>>0;
  const legal=core.initial(universe,'Strategy control','#65766a'),audit=new Audit(legal,'strategy-control');
  audit.action(legal,'sponsor',()=>core.signSponsor(legal,'steady'));
  selected(legal).setup.compound='hard';legal.qualifyingOptions={mode:'attack',compound:'hard'};
  const c=core.context(legal,universe);requireThat(c.forecast==='dry','Strategy controls require this actual first dry weekend');
  requireThat(core.qualify(legal,universe),'Control qualifying failed');
  const sharedFixture=JSON.stringify(legal),fixtureHash=createHash('sha256').update(sharedFixture).digest('hex');
  for(const variant of ['no-pit','unnecessary-pit','wrong-compound']){
   const state=core.migrateSave(JSON.parse(sharedFixture),universe),caseAudit=new Audit(state,variant);
   caseAudit.receiptsAfter(state);caseAudit.net=state.team.credits-state.finance.debt;
   state.strategy={mode:'normal',compound:variant==='wrong-compound'?'wet':'hard',fuel:100,pitLap:variant==='unnecessary-pit'?2:null,pitCompound:'hard',powerMode:'balanced'};
   requireThat(core.startRace(state,universe),'Control start failed');state.race.seed=seedFor(seed,0);
   caseAudit.validate(state,'control-start');const initial=state.race.participants.find(car=>car.player);
   const startResources={fuel:initial.fuel,wear:initial.wear,condition:initial.condition,compound:initial.tyre};
   runRace(state.race,30000);caseAudit.validate(state,'control-finished');
   const car=state.race.participants.find(car=>car.player),measurement={variant,seed,fixtureHash,forecast:c.forecast,startingCash:state.team.credits,driverId:state.driver,specId:car.spec.id,grid:state.grid.map(entry=>entry.id),startResources,
    finished:car.finish!=null,place:car.position,time:car.finish,pitCount:car.pitCount,pitTime:car.pitTime,errors:car.telemetry.errorCount,telemetry:structuredClone(car.telemetry)};
   requireThat(core.finish(state),'Control settlement failed');caseAudit.receiptsAfter(state);caseAudit.validate(state,'control-settled');
   rows.push({...measurement,cash:state.team.credits,debt:state.finance.debt,prize:state.results[0].prize,sponsor:state.results[0].sponsor});
  }
 }
 const summaries=['no-pit','unnecessary-pit','wrong-compound'].map(variant=>{
  const measured=rows.filter(row=>row.variant===variant);return {variant,races:measured.length,meanTime:sum(measured.map(row=>row.time))/measured.length,meanPlace:sum(measured.map(row=>row.place))/measured.length,meanPitTime:sum(measured.map(row=>row.pitTime))/measured.length,meanCash:sum(measured.map(row=>row.cash))/measured.length};
 });
 const result={method:'Clones of an actual qualified initial career. Same sponsor, car, driver, setup, qualifying grid, full fuel, natural dry forecast and race seed within each pair. Only the UI race plan/compound changes. Races and settlements are actual; these are observations, not an exact causal lap counterfactual.',rows,summaries};
 writeFileSync(join(options.outputDir,'strategy-contrasts.json'),JSON.stringify(result,null,2));return result;
}
async function main(){
 const options=parseArgs(process.argv.slice(2));if(!options)return;
 mkdirSync(options.outputDir,{recursive:true});const sourceHashes=hashSources(),started=new Date().toISOString(),scenarios=[];
 const selectedNames=options.scenario==='all'?scenarioNames:[options.scenario];
 for(let seedIndex=0;seedIndex<options.seedCount;seedIndex++){
  const seed=(options.seed+Math.imul(seedIndex,1013904223))>>>0,outputDir=join(options.outputDir,'seed-'+seed);mkdirSync(outputDir,{recursive:true});
  for(const name of selectedNames){
   if(name==='long-career'&&seedIndex>0)continue;
   scenarios.push(await runScenario(name,{...options,seed,outputDir}));
   if(name==='long-career')writeFileSync(join(options.outputDir,'advanced-fixture.json'),readFileSync(join(outputDir,'advanced-fixture.json')));
  }
 }
 const contrasts=strategyContrasts(options);
 const report={generatedAt:started,options,seedPolicy:'Short policies use three seeds by default: base+imul(seedIndex,1013904223), uint32. Long career uses the first seed. Only race.seed is overridden immediately after core.startRace before tick1: (scenarioSeed+imul(roundIndex+1,2654435761))>>>0. Qualifying, weather, event IDs and season progression use official core inputs.',
  mutationPolicy:'No cash, points, placement, season, car condition, driver ratings, wages, facilities, research, projects or event results are fabricated. Paid changes use exported game APIs. Setup, strategy and selected driver/car are UI-equivalent choices.',
  comparisonLimits:'Scenario policies have explicitly reported initial cash/difficulty, paid costs and equal18-round exposure; differences also include their named management choices. Three seeds are a small reproducibility sample, not proof of global balance. The strategy contrasts separately hold all preparation/finance inputs fixed within each seed.',
  sourceHashes,sourceStableDuringRun:isDeepStrictEqual(sourceHashes,hashSources()),summaries:scenarios.map(({name,seed,difficulty,elapsedMs,summary})=>({name,seed,difficulty,elapsedMs,...summary})),strategyContrasts:contrasts.summaries,benchmark:options.benchmark?benchmark(options):null};
 report.passed=scenarios.every(scenario=>!scenario.summary.error&&scenario.summary.cloudFailures===0&&scenario.summary.budgetReconciles&&scenario.summary.rivalBudgetReconciles&&scenario.summary.completedRounds===scenario.summary.requestedRounds)&&(options.scenario!=='all'&&options.scenario!=='long-career'||scenarios.find(item=>item.name==='long-career')?.summary.allFiveLeagues);
 writeFileSync(join(options.outputDir,'balance-evidence.json'),JSON.stringify(report,null,2));
 console.log(JSON.stringify({complete:report.passed,outputDir:options.outputDir,benchmark:report.benchmark,strategyContrasts:report.strategyContrasts,sourceStableDuringRun:report.sourceStableDuringRun}));
 process.exitCode=report.passed?0:1;
}
main().catch(error=>{console.error(error.stack??error.message);process.exitCode=1;});
