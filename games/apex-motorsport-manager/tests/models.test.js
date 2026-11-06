
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const data=JSON.parse(readFileSync(new URL('../src/universe.json',import.meta.url)));
test('all ten Grand Prix models build with finite mesh geometry', async ()=>{
 const noop=()=>{};
 const pixels=(w,h)=>({data:new Uint8ClampedArray(w*h*4)});
 const gradient=()=>({addColorStop:noop});
 const context=new Proxy({createImageData:pixels,getImageData:(_x,_y,w,h)=>pixels(w,h),createLinearGradient:gradient,createRadialGradient:gradient,measureText:()=>({width:30})},{
  get:(target,key)=>target[key]??noop
 });
 globalThis.document={createElement:()=>({width:256,height:256,getContext:()=>context})};
 const {CAR_SPECS,buildCarModel}=await import('../src/grand-prix/cars.js');
 const {setArtQuality}=await import('../src/grand-prix/carart.js');
 setArtQuality('medium',false,false);
 for(const car of data.cars){
  const spec=CAR_SPECS.find(entry=>entry.id===car.id);
  assert.ok(spec,car.id);
  const group=buildCarModel(spec,12);
  let meshes=0;
  group.traverse(node=>{
   if(!node.isMesh)return;
   meshes++;
   const geometry=node.geometry;
   assert.ok(geometry.getAttribute('position')?.array.every(Number.isFinite),car.id+' · '+node.name);
  });
  assert.ok(meshes>10,car.id);
 }
});
