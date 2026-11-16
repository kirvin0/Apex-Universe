"""Export native variants and detached Aurora assemblies from the editable master."""
import bpy,sys,argparse,json
from pathlib import Path
from mathutils import Vector
p=argparse.ArgumentParser();p.add_argument('--master',required=True);p.add_argument('--output',required=True);p.add_argument('--cars-only',action='store_true');p.add_argument('--sections',default='all')
a=p.parse_args(sys.argv[sys.argv.index('--')+1:]);out=Path(a.output);out.mkdir(parents=True,exist_ok=True)
def load():bpy.ops.wm.open_mainfile(filepath=a.master);return bpy.data.objects['Aurora_S1']
def allof(g):return [g]+list(g.children_recursive)
def hidden(o):
 while o:
  if not o.get('source_visible',True) or o.get('revealAt'):return True
  o=o.parent
 return False
def export(path,objects):
 bpy.ops.object.select_all(action='DESELECT')
 for o in objects:o.select_set(True)
 bpy.ops.export_scene.gltf(filepath=str(path),use_selection=True,export_format='GLB',export_yup=True,export_apply=True,export_extras=True,export_normals=True,export_materials='EXPORT',export_cameras=False,export_lights=False)
 print('AURORA_EXPORT '+str(path),flush=True)
def batch(root,ai=False):
 protected={'Aurora_S1','Shell','Cockpit','Glass','cockpit_steering','Engine','Gearbox','Driveline','Chassis','Suspension','Brakes'}
 protected.update('wheel_'+p for p in ['fl','fr','rl','rr']);protected.update('wheel_spin_'+p for p in ['fl','fr','rl','rr'])
 buckets={}
 # Decide visibility before deleting any parent, or a hidden piston's rings
 # could become unparented visible meshes and lose their animation anchor.
 omitted=[o for o in root.children_recursive if o.type=='MESH' and hidden(o)]
 for o in reversed(omitted):bpy.data.objects.remove(o,do_unlink=True)
 for o in list(root.children_recursive):
  if o.type!='MESH':continue
  anchor=o.parent
  while anchor and anchor.name not in protected:anchor=anchor.parent
  if ai and anchor and anchor.name in ['Cockpit','Engine','Gearbox','Driveline']:
   bpy.data.objects.remove(o,do_unlink=True);continue
  if ai and anchor and anchor.name in ['Chassis','Suspension']:
   bpy.data.objects.remove(o,do_unlink=True);continue
  buckets.setdefault((anchor,tuple(m.name if m else '' for m in o.data.materials)),[]).append(o)
 for (anchor,mats),objects in buckets.items():
  bpy.ops.object.select_all(action='DESELECT')
  for o in objects:o.select_set(True)
  bpy.context.view_layer.objects.active=objects[0];names=[o.name for o in objects]
  if len(objects)>1:bpy.ops.object.join()
  o=bpy.context.object;mat=o.matrix_world.copy();o.parent=anchor;o.matrix_world=mat;o.name='batch_'+anchor.name+'_'+str(len(names));o['source_parts']=names;o['native_batch']=True
  ratio=.36 if ai else .5 if anchor.name in ['Engine','Gearbox','Driveline','Chassis','Suspension'] or 'Tyre grooves' in mats else 1
  if ratio<1 and len(o.data.polygons)>150:
   dec=o.modifiers.new('Game mesh reduction','DECIMATE');dec.ratio=ratio
   bpy.context.view_layer.objects.active=o
   bpy.ops.object.modifier_apply(modifier=dec.name)
 if ai:
  for name in ['Cockpit','Engine','Gearbox','Driveline','Chassis','Suspension','Upgrade hardware']:
   group=bpy.data.objects.get(name)
   if group:
    for obj in reversed(allof(group)):bpy.data.objects.remove(obj,do_unlink=True)
 return len(buckets)
root=load();export(out/'aurora.glb',allof(root))
counts={}
for suffix,ai in [('player',False),('race',True)]:
 root=load();counts[suffix]=batch(root,ai);export(out/('aurora-'+suffix+'.glb'),allof(root))
if a.cars_only:
 (out/'aurora-export-report.json').write_text(json.dumps(counts,indent=2),encoding='utf-8');sys.exit(0)
# The detached models reuse the exact parts fitted to the car, recentered for
# the existing workbench camera. No enlarged block stand-ins.
sections={'engine':['Engine'],'gearing':['Gearbox','Driveline'],'suspension':['Suspension'],'chassis':['Chassis','Suspension','Driveline'],'brakes':['Brakes'],'vehicle':['Shell','Cockpit','Glass','Engine','Gearbox','Driveline','Chassis','Suspension','Brakes']}
for section,names in sections.items():
 if a.sections!='all' and section not in a.sections.split(','):continue
 for tier in range(3):
  root=load();selected=set()
  for name in names:selected.update(allof(bpy.data.objects[name]))
  if section in ['brakes','chassis','vehicle']:
   for o in root.children_recursive:
    if o.get('assembly')=='brakes':selected.update(allof(o))
  if section in ['suspension','chassis','vehicle']:
   for name in ['wheel_fl','wheel_fr','wheel_rl','wheel_rr']:selected.update(allof(bpy.data.objects[name]))
  # Components stay category-labelled for mixed hardware installations.
  for o in list(selected):
   if o.type=='MESH' and o.get('revealAt'):
    o['source_visible']=False
   if o.get('componentCategory'):
    o['componentTier']=tier
  upgrade=bpy.data.objects['Upgrade hardware']
  relevant={'engine':['induction','cooling'],'suspension':['dampers'],'chassis':['dampers'],'gearing':[],'brakes':[],'vehicle':['induction','cooling','dampers']}[section]
  if tier:
   for o in upgrade.children:
    if o.get('componentTier')==tier and o.get('componentCategory') in relevant:
     o['source_visible']=True;selected.update(allof(o))
     # Reparent with world transform to remove the hidden upgrade container.
     mat=o.matrix_world.copy();o.parent=None;o.matrix_world=mat
  for o in list(selected):
   if o.parent and o.parent not in selected:
    mat=o.matrix_world.copy();o.parent=None;o.matrix_world=mat
  meshobs=[o for o in selected if o.type=='MESH']
  coords=[o.matrix_world@Vector(c) for o in meshobs for c in o.bound_box]
  center=Vector(((min(c.x for c in coords)+max(c.x for c in coords))/2,(min(c.y for c in coords)+max(c.y for c in coords))/2,0))
  offset=-center
  for o in selected:
   if o.parent is None:o.location+=offset
  path=out/'assemblies';path.mkdir(exist_ok=True)
  export(path/(section+('' if tier==0 else '-tier'+str(tier))+'.glb'),selected)
(out/'aurora-export-report.json').write_text(json.dumps(counts,indent=2),encoding='utf-8')
