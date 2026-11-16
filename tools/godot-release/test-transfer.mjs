import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import vm from 'node:vm';

const html = await fs.readFile(new URL('../../games/apex-grand-prix/save-transfer.html', import.meta.url), 'utf8');
const script = html.match(/<script>([\s\S]*?)<\/script>/)?.[1];
assert(script, 'standalone transfer utility contains its browser script');

function page(storage, origin='http://127.0.0.1:8123') {
  const elements=new Map(), downloads=[], reads=[];
  function element(id) {
    if (!elements.has(id)) elements.set(id,{textContent:'',disabled:false,listeners:{},addEventListener(event,callback){this.listeners[event]=callback;}});
    return elements.get(id);
  }
  let objectUrl;
  const context={
    document:{getElementById:element,body:{appendChild(){}},createElement(){return {click(){downloads.push({blob:objectUrl,filename:this.download});},remove(){}};}},
    localStorage:{getItem(key){reads.push(key);return storage[key] ?? null;}},
    location:{origin,protocol:new URL(origin).protocol}, Blob,
    URL:{createObjectURL(blob){objectUrl=blob;return 'blob:test';},revokeObjectURL(){}},
    setTimeout(){},Date,JSON,Number,Array,Error,SyntaxError,
  };
  vm.runInNewContext(script,context,{filename:'save-transfer.html'});
  return {elements,downloads,reads,click(id){element(id).listeners.click();}};
}

test('browser utility downloads only the current origin game keys in a portable envelope',async()=>{
  const career={version:10,credits:4321,ownedCars:['aurora','veloce']};
  const settings={quality:'high',volume:.4};
  const practice={version:1,records:[]};
  const state=page({'apex-gp-career-v1':JSON.stringify(career),'apex-gp-settings':JSON.stringify(settings),'apex-grand-prix.practice.v1':JSON.stringify(practice)});
  assert.equal(state.elements.get('download').disabled,false);
  assert.equal(state.elements.get('origin').textContent,'http://127.0.0.1:8123');
  state.click('download');
  assert.equal(state.downloads.length,1);
  assert.match(state.downloads[0].filename,/^APEX-browser-save-\d{4}-\d{2}-\d{2}\.json$/);
  assert.deepEqual(JSON.parse(await state.downloads[0].blob.text()),{format:'apex-save',version:1,career,settings,practice});
  assert.deepEqual([...new Set(state.reads)].sort(),['apex-gp-career-v1','apex-gp-settings','apex-grand-prix.practice.v1'].sort());
});

test('missing or malformed saves disable download and show a useful status',()=>{
  for(const storage of [{},{'apex-gp-career-v1':'not-json'}]){
    const state=page(storage);
    assert.equal(state.elements.get('download').disabled,true);
    assert.notEqual(state.elements.get('status').textContent,'');
    assert.equal(state.downloads.length,0);
  }
});

test('download snapshots fresh wallet state at click time without writing browser storage',async()=>{
  const storage={'apex-gp-career-v1':JSON.stringify({version:10,credits:900,ownedCars:['aurora']})};
  const state=page(storage);
  storage['apex-gp-career-v1']=JSON.stringify({version:10,credits:1450,ownedCars:['aurora']});
  state.click('download');
  assert.equal(JSON.parse(await state.downloads[0].blob.text()).career.credits,1450);
});
