import {spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
import fs from 'node:fs/promises';
import {createHash} from 'node:crypto';
const here=path.dirname(fileURLToPath(import.meta.url));
const repo=path.resolve(here,'../..');
const arg=name=>process.argv.find(v=>v.startsWith(`--${name}=`))?.slice(name.length+3);
const blender=arg('blender')||process.env.BLENDER_BIN||'blender';
const work=path.resolve(arg('work')||path.join(here,'work/aurora-detail'));
const assets=path.join(repo,'games/apex-grand-prix-godot/assets');
const sourceDirectory=path.join(repo,'art/vehicles/aurora');
const manifestPath=path.join(assets,'manifest.json');
const hasNativeProject=await fs.access(manifestPath).then(()=>true,()=>false);
function run(exe,args){const result=spawnSync(exe,args,{windowsHide:true,stdio:'inherit'});if(result.error)throw result.error;if(result.status!==0)throw Error(`Aurora build failed: ${exe} (${result.status})`);}
await fs.mkdir(work,{recursive:true});
if(!process.argv.includes('--install-only')){
 run(blender,['--factory-startup','--background','--threads','2','--python',path.join(here,'aurora_remodel.py'),'--','--output',work]);
 run(blender,['--factory-startup','--background','--threads','2','--python',path.join(here,'aurora_export.py'),'--','--master',path.join(work,'Aurora-S1.blend'),'--output',path.join(work,'export')]);
}
run(process.execPath,[path.join(here,'test/aurora-detail.mjs'),path.join(work,'export/aurora.glb')]);
function stats(bytes){const j=JSON.parse(bytes.subarray(20,20+bytes.readUInt32LE(12)).toString());return {json:j,meshes:j.nodes.filter(n=>n.mesh!==undefined).length,triangles:j.nodes.filter(n=>n.mesh!==undefined).flatMap(n=>j.meshes[n.mesh].primitives).reduce((n,p)=>n+j.accessors[p.indices??p.attributes.POSITION].count/3,0),bytes:bytes.length,sha:createHash('sha256').update(bytes).digest('hex')};}
const variants={};
await fs.mkdir(path.join(sourceDirectory,'export/assemblies'),{recursive:true});
for(const suffix of ['', '-player','-race']){
 const name=`aurora${suffix}.glb`;const source=path.join(work,'export',name);variants[suffix||'full']=stats(await fs.readFile(source));
 await fs.copyFile(source,path.join(sourceDirectory,'export',name));
 if(hasNativeProject)await fs.copyFile(source,path.join(assets,'cars',name));
}
for(const name of await fs.readdir(path.join(work,'export/assemblies'))){
 if(name.endsWith('.glb'))await fs.copyFile(path.join(work,'export/assemblies',name),path.join(sourceDirectory,'export/assemblies',name));
}
await fs.copyFile(path.join(work,'Aurora-S1.blend'),path.join(sourceDirectory,'Aurora-S1.blend'));
await fs.copyFile(path.join(work,'aurora-detail-report.json'),path.join(sourceDirectory,'detail-report.json'));
if(hasNativeProject){
const manifest=JSON.parse(await fs.readFile(manifestPath,'utf8'));
const car=manifest.cars.find(c=>c.id==='aurora');
Object.assign(car,{art_revision:2,art_source:'art/vehicles/aurora/Aurora-S1.blend',exported_meshes:variants.full.meshes,exported_triangles:variants.full.triangles,exported_textures:variants.full.json.images?.length||0,bytes:variants.full.bytes,file_sha256:variants.full.sha,player_meshes:variants['-player'].meshes,player_bytes:variants['-player'].bytes,player_triangles:variants['-player'].triangles,race_meshes:variants['-race'].meshes,race_bytes:variants['-race'].bytes,race_triangles:variants['-race'].triangles});
for(const assembly of manifest.assemblies.filter(a=>a.id==='aurora')){
 const target=path.join(assets,assembly.path.replace('res://assets/',''));const source=path.join(work,'export/assemblies',path.basename(target));const result=stats(await fs.readFile(source));
 await fs.copyFile(source,target);Object.assign(assembly,{art_revision:2,exported_meshes:result.meshes,exported_triangles:result.triangles,bytes:result.bytes,file_sha256:result.sha});
}
await fs.writeFile(manifestPath,JSON.stringify(manifest,null,2)+'\n');
}
console.log(JSON.stringify({installed:true,native_project_installed:hasNativeProject,car:'aurora',full_triangles:variants.full.triangles,player_triangles:variants['-player'].triangles,race_triangles:variants['-race'].triangles,player_meshes:variants['-player'].meshes}));
