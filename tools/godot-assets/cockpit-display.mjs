import fs from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {createCanvas,GlobalFonts} from '@napi-rs/canvas';

// Authored parked-state instrument texture for Blender/export fallback. Godot
// replaces this face with the real vehicle's rate-limited live instruments.
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'../..');
GlobalFonts.registerFromPath(path.join(root,'games/apex-grand-prix-godot/assets/fonts/Inter.ttf'),'Inter');
const canvas=createCanvas(512,256),c=canvas.getContext('2d');
c.fillStyle='#080b0e';c.fillRect(0,0,512,256);
c.strokeStyle='#747d85';c.lineWidth=2;c.beginPath();c.arc(256,136,108,Math.PI*.73,Math.PI*2.27);c.stroke();
c.strokeStyle='#df493e';c.lineWidth=5;c.beginPath();c.arc(256,136,101,Math.PI*1.94,Math.PI*2.27);c.stroke();
c.textAlign='center';c.textBaseline='middle';
for(let i=0;i<=8;i++){
 const a=Math.PI*.73+i/8*Math.PI*1.54;
 c.strokeStyle='#e4e8ec';c.lineWidth=2;c.beginPath();c.moveTo(256+94*Math.cos(a),136+94*Math.sin(a));c.lineTo(256+103*Math.cos(a),136+103*Math.sin(a));c.stroke();
 c.fillStyle='#ccd2d8';c.font='14px Inter';c.fillText(String(i),256+80*Math.cos(a),136+80*Math.sin(a));
}
c.fillStyle='#f5f6f7';c.font='52px Inter';c.fillText('0',256,130);
c.font='15px Inter';c.fillStyle='#a8b1b9';c.fillText('km/h',256,167);
c.font='22px Inter';c.fillStyle='#f5f6f7';c.fillText('N',256,204);
c.textAlign='left';c.font='12px Inter';
for(const[x,title,value,color]of[[20,'WATER','25°C','#c9d2d8'],[385,'OIL','25°C','#c9d2d8']]){
 c.fillStyle='#9da7b0';c.fillText(title,x,104);c.fillStyle='#edf0f2';c.fillText(value,x,127);
 c.fillStyle='#303941';c.fillRect(x,148,104,6);c.fillStyle=color;c.fillRect(x,148,24,6);
}
c.textAlign='center';c.fillStyle='#a0aab3';c.font='11px Inter';c.fillText('AURORA  /  MOTORSPORT',256,22);
const output=process.argv.find(a=>a.startsWith('--output='))?.slice(9)||path.join(root,'art/vehicles/aurora/textures/aurora-cluster.png');
await fs.mkdir(path.dirname(output),{recursive:true});await fs.writeFile(output,canvas.toBuffer('image/png'));
console.log(JSON.stringify({output,width:512,height:256,state:'parked fallback; live data is bound by Godot'}));
