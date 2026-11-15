import test from 'node:test';
import assert from 'node:assert/strict';
const noop=()=>{},ctx=new Proxy({createLinearGradient:()=>({addColorStop:noop}),createRadialGradient:()=>({addColorStop:noop})},{get:(t,k)=>t[k]||noop});
globalThis.document={createElement:()=>({getContext:()=>ctx})};globalThis.window={innerWidth:1280,innerHeight:720,devicePixelRatio:1};
Object.defineProperty(globalThis,'navigator',{value:{maxTouchPoints:0},configurable:true});
const career=await import('../src/career.js');
const market=await import('../src/engineering-market.js').catch(()=>({}));
let saved;globalThis.localStorage={getItem:()=>saved,setItem:(key,value)=>{saved=value;}};

test('component orders validate funds, sequential ownership and duplicate purchases',()=>{
  assert.equal(typeof market.componentPurchaseStatus,'function');
  const p=career.createCareer();p.credits=10000;
  const quote=market.componentPurchaseStatus(p,'aurora','cooling',1);
  assert.ok(quote.canBuy&&quote.price>0);
  assert.equal(market.purchaseComponent(p,'aurora','cooling',2),false);
  assert.equal(market.purchaseComponent(p,'aurora','cooling',1),true);
  assert.equal(p.credits,10000-quote.price);assert.equal(p.upgrades.aurora.components.cooling,1);
  const balance=p.credits;
  assert.equal(market.purchaseComponent(p,'aurora','cooling',1),false);assert.equal(p.credits,balance);
  p.credits=0;assert.equal(market.purchaseComponent(p,'aurora','cooling',2),false);
});

test('orders cannot buy for unowned cars, incompatible EV assemblies or unknown tiers',()=>{
  assert.equal(typeof market.purchaseComponent,'function');
  const p=career.createCareer();p.credits=100000;
  assert.equal(market.purchaseComponent(p,'nord','cooling',1),false);
  p.ownedCars.push('volt');
  for(const args of [['volt','clutch',1],['aurora','unknown',1],['aurora','cooling',99],['aurora','cooling','1'],['aurora','cooling',0]])assert.equal(market.purchaseComponent(p,...args),false);
  assert.equal(p.credits,100000);
});

test('v9 saves migrate without changing the garage, wallet, programme or old setup',()=>{
  const p=career.createCareer();p.version=9;p.credits=4321;p.xp=2300;p.ownedCars.push('nord');p.upgrades.nord.tyres=2;
  for(const entry of Object.values(p.upgrades))delete entry.components;
  p.programs.sponsors.precision.finishes=2;
  saved=JSON.stringify(p);const restored=career.loadCareer();
  assert.equal(restored.version,10);assert.equal(restored.credits,4321);assert.equal(restored.xp,2300);
  assert.deepEqual(restored.ownedCars,p.ownedCars);assert.equal(restored.upgrades.nord.tyres,2);
  assert.equal(restored.upgrades.aurora.components.cooling,0);
  assert.equal(restored.programs.sponsors.precision.finishes,2);
});

test('owned components survive a save and cannot import incompatible or unowned installation',async()=>{
  assert.equal(typeof market.purchaseComponent,'function');
  const {factorySetup,validateSetup}=await import('../src/tuning.js');const {specById}=await import('../src/cars.js');
  const p=career.createCareer();p.credits=10000;market.purchaseComponent(p,'aurora','cooling',1);
  const setup=factorySetup(specById('aurora'));setup.components.cooling=1;
  p.workshop.aurora={active:setup,saved:[{name:'Мой мотор',trackId:'apex-park',setup}]};
  career.saveCareer(p);const loaded=career.loadCareer();
  assert.equal(loaded.upgrades.aurora.components.cooling,1);assert.equal(loaded.workshop.aurora.active.components.cooling,1);
  assert.equal(loaded.workshop.aurora.saved[0].setup.components.cooling,1);
  const forged=structuredClone(setup);forged.components.induction=2;
  const checked=validateSetup(specById('aurora'),forged,loaded.upgrades.aurora);
  assert.equal(checked.setup.components.induction,0);assert.ok(checked.errors.length);
});

async function workshopFixture(){
  const {Workshop}=await import('../src/workshop.js'),{factorySetup}=await import('../src/tuning.js'),{specById}=await import('../src/cars.js');
  const p=career.createCareer();p.credits=10000;market.purchaseComponent(p,'aurora','cooling',1);
  const w=Object.create(Workshop.prototype);w.spec=specById('aurora');w.draft=factorySetup(w.spec);w.undo=[];w.redo=[];w.render=()=>{};
  w.menu={career:p,syncSummaries:()=>{}};
  return {w,p};
}
test('closed park blocks component swaps without charging or changing the setup',async()=>{
  const {w,p}=await workshopFixture();w.lock={car:'aurora'};const before=JSON.stringify(p);
  await w.componentAction({dataset:{category:'cooling',tier:'1'}});
  assert.equal(w.draft.components.cooling,0);assert.equal(JSON.stringify(p),before);assert.match(w.message,/Закрытый парк/);
});
test('installing a purchased component is free and saved in the active setup',async()=>{
  const {w,p}=await workshopFixture(),balance=p.credits;
  await w.componentAction({dataset:{category:'cooling',tier:'1'}});
  assert.equal(p.credits,balance);assert.equal(p.workshop.aurora.active.components.cooling,1);assert.equal(w.undo.length,1);
});
test('a failed component save restores wallet, ownership, draft and the prior active setup',async()=>{
  const {w,p}=await workshopFixture(),before=JSON.stringify(p),original=globalThis.localStorage;
  globalThis.localStorage={...original,setItem:()=>{throw new Error('QuotaExceeded');}};
  try{await w.componentAction({dataset:{category:'cooling',tier:'1'}});}finally{globalThis.localStorage=original;}
  assert.equal(JSON.stringify(p),before);assert.equal(w.draft.components.cooling,0);assert.equal(w.undo.length,0);
});

test('history preserves free undo/redo but cannot swap an aggregate after closed park',async()=>{
  const {w,p}=await workshopFixture(),{parcSignature}=await import('../src/workshop.js');
  const factory=structuredClone(w.draft);w.draft.components.cooling=1;w.undo.push(factory);
  const balance=p.credits;
  await w.action('undo',{});assert.equal(w.draft.components.cooling,0);assert.equal(w.redo.length,1);
  await w.action('redo',{});assert.equal(w.draft.components.cooling,1);assert.equal(w.undo.length,1);
  w.lock={car:'aurora',track:'apex-park',signature:parcSignature('aurora','apex-park',w.draft)};
  await w.action('undo',{});
  assert.equal(w.draft.components.cooling,1);assert.equal(w.undo.length,1);assert.equal(p.credits,balance);
});
