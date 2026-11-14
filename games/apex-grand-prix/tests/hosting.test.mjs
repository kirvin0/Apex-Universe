import test from 'node:test';
import assert from 'node:assert/strict';
const noop=()=>{},gradient={addColorStop:noop};
const ctx=new Proxy({createImageData(w,h){return {data:new Uint8ClampedArray(w*h*4)}},createLinearGradient:()=>gradient,createRadialGradient:()=>gradient,measureText:()=>({width:20})},{get:(t,k)=>k in t?t[k]:noop});
globalThis.document={createElement:()=>({width:256,height:256,getContext:()=>ctx})};
globalThis.window={innerWidth:1280,innerHeight:720,devicePixelRatio:1};
Object.defineProperty(globalThis,'navigator',{value:{maxTouchPoints:0},configurable:true});
const {Menu}=await import('../src/menu.js');

test('hosted invitations stay on the game origin despite legacy launcher parameters',()=>{
  globalThis.location=new URL('https://apex-test.onrender.com/?inviteOrigin=https%3A%2F%2Fother.free.pinggy.net');
  const menu={publicOrigin:'',lanOrigin:'',isLoopbackPage:Menu.prototype.isLoopbackPage};
  assert.equal(Menu.prototype.lanAddress.call(menu),'https://apex-test.onrender.com');
});

test('desktop invites retain discovered LAN and explicit verified tunnel origins',()=>{
  const menu={publicOrigin:'',lanOrigin:'http://192.168.1.40:8123',isLoopbackPage:Menu.prototype.isLoopbackPage};
  globalThis.location=new URL('http://localhost:8123/');
  assert.equal(Menu.prototype.lanAddress.call(menu),'http://192.168.1.40:8123');
  globalThis.location=new URL('http://localhost:8123/?inviteOrigin=https%3A%2F%2Frace.free.pinggy.net');
  assert.equal(Menu.prototype.lanAddress.call(menu),'https://race.free.pinggy.net');
  globalThis.location=new URL('http://localhost:8123/?inviteOrigin=https%3A%2F%2Fevil.invalid');
  assert.equal(Menu.prototype.lanAddress.call(menu),'http://192.168.1.40:8123');
});
