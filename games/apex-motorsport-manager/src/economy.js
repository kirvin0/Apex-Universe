import {currentSeries} from './series.js';
import {ensureManagement,nextId,addHistory,limits} from './management-state.js';

const amountValid=amount=>Number.isSafeInteger(amount)&&Math.abs(amount)<=1000000000;
export function transact(state,amount,label,{id,type=amount>=0?'income':'purchase',source=amount>=0?'external':'team',recipient=amount>=0?'team':'supplier',eventId=null,allowDebt=false,settleDebt=true}={}){
  if(!state?.team||!amountValid(amount)||!Number.isSafeInteger(state.team.credits)||typeof label!=='string'||!label.length)return false;
  if(amount===0)return true;
  if(id&&state.ledger.some(entry=>entry.id===id))return false;
  if(amount<0&&!allowDebt&&((state.finance?.debt??0)>0||state.team.credits+amount<0))return false;
  const debt=state.finance?.debt??0;
  if(!amountValid(debt)||debt<0||!Number.isSafeInteger(state.team.credits+amount)||debt+Math.abs(amount)>Number.MAX_SAFE_INTEGER)return false;
  ensureManagement(state);
  if(amount<0){
    const paid=Math.min(state.team.credits,-amount);
    state.team.credits-=paid;
    state.finance.debt+=-amount-paid;
  }else{
    const repaid=settleDebt?Math.min(amount,state.finance.debt):0;
    state.finance.debt-=repaid;
    state.team.credits+=amount-repaid;
  }
  const entry={id:id??nextId(state,'tx'),amount,type,source,recipient,label,eventId,step:state.clock.rounds,balance:state.team.credits,debt:state.finance.debt};
  state.ledger.unshift(entry);
  state.ledger=state.ledger.slice(0,limits.ledger);
  return true;
}

export function changeMoney(state,amount,label){return transact(state,amount,label);}
export function upkeepCost(state){return Math.max(0,Math.round(70*state.facilities.garage+80*state.facilities.workshop+60*state.facilities.simulator+Object.values(state.factory??{}).reduce((sum,level)=>sum+level*15,0))-(state.baseEconomyRemaining?120:0));}
export function racePrize(championship,place,finished){return Math.round((finished?([1050,850,700,550,450,350][place-1]??250):180)*championship.reward);}
export function sponsorSettlement(state,place,finished){
  const sponsor=state.sponsor;
  if(!sponsor)return {income:0,penalty:0,met:false};
  const commerce=state.personnel.filter(person=>person.role==='Коммерческий директор').reduce((best,person)=>Math.max(best,person.skill),0);
  const met=finished&&place<=sponsor.goal;
  return {income:Math.round(sponsor.pay*(1+Math.min(.12,commerce/700)))+(met?sponsor.bonus:0),penalty:!met?(sponsor.penalty??0):0,met};
}

export function financialForecast(state){
  const championship=currentSeries(state),balance=state.team.credits,wages=state.personnel.reduce((sum,person)=>sum+person.wage,0),upkeep=upkeepCost(state),entryFee=championship.entryFee??0,debt=state.finance?.debt??0;
  const repayment=state.finance?.advance?Math.min(650,state.finance.advance.remaining):0;
  const expenses=wages+upkeep+entryFee+repayment;
  const forecast=(position,finished)=>{
    const sponsor=sponsorSettlement(state,position,finished);
    return balance-debt+racePrize(championship,position,finished)+sponsor.income-sponsor.penalty-expenses;
  };
  const guaranteedIncome=180*championship.reward+sponsorSettlement(state,50,false).income;
  const loss=Math.max(1,expenses-guaranteedIncome);
  return {balance,wages,upkeep,entryFee,debt,middlePrize:racePrize(championship,4,true),guaranteedIncome:Math.round(guaranteedIncome),guaranteedSponsor:sponsorSettlement(state,50,false).income,advanceDebt:state.finance?.advance?.remaining??0,advanceRepayment:repayment,projected:forecast(4,true),bestCase:forecast(1,true),worstCase:forecast(50,false),roundsRunway:Math.max(0,Math.min(99,Math.floor(Math.max(0,balance-debt)/loss)))};
}

export function requestAdvance(state){
  if(state.race||state.exhibition||state.team.credits>=1000||state.finance?.advance||state.finance?.advanceSeasons?.includes(state.team.season))return false;
  ensureManagement(state);
  if(!transact(state,1800,'Аванс · 1 800 CR + 150 CR проценты',{type:'advance',source:'finance-partner',settleDebt:false}))return false;
  state.finance.advance={principal:1800,interest:150,remaining:1950,installments:3,installment:650,season:state.team.season};
  state.finance.advanceSeasons.push(state.team.season);
  state.finance.advanceSeasons=state.finance.advanceSeasons.slice(-50);
  addHistory(state,'finance','Получен аванс','1 800 CR. Возврат: по 650 CR из следующих трёх этапов, всего 1 950 CR.');
  return true;
}

export function repayExpenseDebt(state,amount=Math.min(state.team.credits,state.finance?.debt??0)){
 if(state.race||!Number.isSafeInteger(amount)||amount<=0||amount>state.team.credits||amount>(state.finance?.debt??0))return false;
 state.finance.debt-=amount;
 if(!transact(state,-amount,'Погашение задолженности по расходам',{type:'debt-repayment',recipient:'creditors',allowDebt:true})){state.finance.debt+=amount;return false;}
 addHistory(state,'finance','Задолженность погашена',amount+' CR перечислено в счёт начисленных расходов.');return true;
}

export function settleAdvance(state,eventId){
  const advance=state.finance.advance;
  if(!advance)return 0;
  const repayment=Math.min(650,advance.remaining);
  transact(state,-repayment,'Возврат аванса · основной долг и проценты',{id:eventId+':advance',type:'advance-repayment',recipient:'finance-partner',eventId,allowDebt:true});
  advance.remaining-=repayment;
  advance.installments=Math.max(0,advance.installments-1);
  if(!advance.remaining)state.finance.advance=null;
  return repayment;
}
