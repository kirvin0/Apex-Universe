import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import * as THREE from '../../../games/apex-grand-prix/vendor/three.module.js';
const path = process.argv[2];
if (!path) throw Error('Usage: node test/aurora-detail.mjs full-model.glb');
const bytes = readFileSync(path);
assert.equal(bytes.readUInt32LE(0),0x46546c67,'Real glTF binary required');
const gltf = JSON.parse(bytes.subarray(20,20+bytes.readUInt32LE(12)).toString());
const nodes = gltf.nodes || [];
const names = nodes.map(n=>n.name||'');
const parents=new Map();for(let i=0;i<nodes.length;i++)for(const child of nodes[i].children||[])parents.set(child,i);
function ancestors(i){const result=[];while(parents.has(i)){i=parents.get(i);result.push(names[i]);}return result;}
for(let i=0;i<nodes.length;i++){
 if(names[i].startsWith('Thumb button'))assert.ok(ancestors(i).includes('cockpit_steering'),'Steering buttons must turn with the wheel');
 if(names[i].startsWith('Valve head'))assert.ok(names[parents.get(i)].startsWith('Intake exhaust valve'),'Valve head must move with its stem');
 if(names[i].startsWith('Gear tooth'))assert.ok(names[parents.get(i)].startsWith('Helical gear wheel'),'Gear teeth must rotate with their wheel');
 if(names[i].startsWith('Vented brake disc'))assert.ok(ancestors(i).some(n=>n.startsWith('wheel_spin_')),'Rotors must spin with hubs');
 if(names[i].startsWith('Four piston fixed caliper'))assert.ok(ancestors(i).some(n=>n.startsWith('wheel_'))&&!ancestors(i).some(n=>n.startsWith('wheel_spin_')),'Calipers must steer but must not spin');
}
assert.ok(names.includes('Hollow formed transmission tunnel'),'Driveline needs an open-bottom transmission tunnel');
assert.ok(names.some(n=>n.startsWith('Finished rear wheelhouse spring tower')),'Cabin must cover rear spring towers');
for (const required of ['Formed quarter and door skin','Bonnet opening panel','Crowned roof skin','Door shut line','Curved laminated windscreen','Projector optical lens','Contoured bucket backrest','Harness rotary buckle','Aurora dashboard sculpted top','Drilled pedal pad','I4 aluminium cylinder block','Turbo compressor housing','Water radiator core','Six speed transmission casing','Front coil spring','Rear coil spring','Rear differential casing','Vented brake disc','Four piston fixed caliper']) {
  assert.ok(names.some(n=>n.startsWith(required)),`Detailed real component missing: ${required}`);
}
const cabinContract=nodes.find(node=>node.extras?.vehicle_cabin)?.extras.vehicle_cabin;
if(cabinContract){
 const roles=new Set(nodes.map(node=>node.extras?.native_cockpit_role).filter(Boolean));
 for(const role of ['cluster_screen','pedal_throttle','pedal_brake','pedal_clutch','shifter','handbrake','mirror_center','mirror_left','mirror_right','window_left','window_right','wiper_left','wiper_right'])assert.ok(roles.has(role),`Retained functional cabin part missing: ${role}`);
 const display=nodes.findIndex(node=>node.extras?.native_cockpit_role==='cluster_screen');
 assert.ok(nodes[display].children.some(index=>nodes[index].mesh!==undefined),'Live cluster retains an actual mesh surface');
}else assert.ok(names.some(name=>name.startsWith('Gauge engraved graduation')),'Legacy analogue instruments retain their actual marks');
const worlds = new Map();
function walk(index,parent) {
 const n=nodes[index]; const local=new THREE.Matrix4();
 if(n.matrix)local.fromArray(n.matrix);
 else local.compose(new THREE.Vector3().fromArray(n.translation||[0,0,0]),new THREE.Quaternion().fromArray(n.rotation||[0,0,0,1]),new THREE.Vector3().fromArray(n.scale||[1,1,1]));
 const world=parent.clone().multiply(local);worlds.set(index,world);
 for(const child of n.children||[])walk(child,world);
}
for(const i of gltf.scenes[gltf.scene||0].nodes)walk(i,new THREE.Matrix4());
const binaryStart=28+bytes.readUInt32LE(12);
function triples(accessorIndex){const a=gltf.accessors[accessorIndex];const view=gltf.bufferViews[a.bufferView];const start=binaryStart+(view.byteOffset||0)+(a.byteOffset||0);const stride=view.byteStride||12;return Array.from({length:a.count},(_,i)=>new THREE.Vector3(bytes.readFloatLE(start+i*stride),bytes.readFloatLE(start+i*stride+4),bytes.readFloatLE(start+i*stride+8)));}
for(let i=0;i<nodes.length;i++)if(names[i].startsWith('Roof bonnet white stripe')){
 const primitive=gltf.meshes[nodes[i].mesh].primitives[0];const normalMatrix=new THREE.Matrix3().getNormalMatrix(worlds.get(i));const normals=triples(primitive.attributes.NORMAL).map(n=>n.applyMatrix3(normalMatrix).normalize());
 assert.ok(normals.every(n=>n.y>.9),'Bonnet/roof stripes need outward normals so native expansion cannot push them into the body');
}
const hatchIndex=names.indexOf('Rear hatch closing edge');
const hatchPrimitive=gltf.meshes[nodes[hatchIndex].mesh].primitives[0];
const hatchMaxY=Math.max(...triples(hatchPrimitive.attributes.POSITION).map(p=>p.applyMatrix4(worlds.get(hatchIndex)).y));
const hatchSkin=names.indexOf('Rear hatch lower skin');
assert.ok(hatchSkin>=0,'A separate rear hatch panel is required');
const skinPrimitive=gltf.meshes[nodes[hatchSkin].mesh].primitives[0];
const skinPoints=triples(skinPrimitive.attributes.POSITION).map(p=>p.applyMatrix4(worlds.get(hatchSkin)));
const closingPoints=triples(hatchPrimitive.attributes.POSITION).map(p=>p.applyMatrix4(worlds.get(hatchIndex)));
const rearZ=Math.min(...skinPoints.map(p=>p.z));
const rearSkinEdge=skinPoints.filter(p=>Math.abs(p.z-rearZ)<1e-5);
assert.ok(rearSkinEdge.length>2,'Hatch needs a sampled closing boundary');
assert.ok(rearSkinEdge.every(p=>closingPoints.some(q=>p.distanceTo(q)<.0001)),
 'Rear closing panel must share the real hatch boundary, including its crown');
const hatchNormalMatrix=new THREE.Matrix3().getNormalMatrix(worlds.get(hatchIndex));
assert.ok(triples(hatchPrimitive.attributes.NORMAL).every(n=>n.applyMatrix3(hatchNormalMatrix).z<-.1),'Rear closing panel normals must face outside the car');
const construction=nodes.find(node=>node.extras?.vehicle_geometry)?.extras.vehicle_geometry;
const track=construction?.track??1.545, wheelbase=construction?.wheelbase??2.5;
const wheelY=construction?.wheel_center_y??.33;
for(const [tag,x,z] of [['fl',track/2,wheelbase/2],['fr',-track/2,wheelbase/2],['rl',track/2,-wheelbase/2],['rr',-track/2,-wheelbase/2]]){
 const i=names.indexOf('wheel_'+tag);assert.ok(i>=0,`Missing steering pivot ${tag}`);
 const p=new THREE.Vector3().setFromMatrixPosition(worlds.get(i));
  assert.ok(p.distanceTo(new THREE.Vector3(x,wheelY,z))<.0001,`Wheel ${tag} differs from its construction contract: ${p.toArray()}`);
 assert.ok(names.includes('wheel_spin_'+tag),`Missing spin pivot ${tag}`);
}
assert.ok(names.includes('cockpit_steering'),'Steering wheel must remain animatable');
assert.ok(gltf.materials.some(m=>m.name==='exterior_paint'),'Car paint must remain configurable');
let triangles=0;
for(const m of gltf.meshes)for(const primitive of m.primitives){
 assert.ok(primitive.attributes.NORMAL!==undefined,'Normals must be exported');
 for(const id of Object.values(primitive.attributes)){
  const acc=gltf.accessors[id];
  for(const bound of [...(acc.min||[]),...(acc.max||[])])assert.ok(Number.isFinite(bound),'Nonfinite accessor');
 }
 triangles+=(gltf.accessors[primitive.indices??primitive.attributes.POSITION].count)/3;
}
assert.ok(triangles<400000,`Single car mesh budget exceeded: ${triangles}`);
console.log(JSON.stringify({file:path,nodes:nodes.length,meshes:gltf.meshes.length,triangles,checks:'detail names, finite geometry, PBR paint and all animation pivots passed'}));
