"""Export native variants and detached Aurora assemblies from the editable master."""
import bpy,bmesh,sys,argparse,json
from pathlib import Path
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
from asset_metadata import snapshot_properties
p=argparse.ArgumentParser();p.add_argument('--master',required=True);p.add_argument('--output',required=True);p.add_argument('--cars-only',action='store_true');p.add_argument('--assemblies-only',action='store_true');p.add_argument('--sections',default='all')
a=p.parse_args(sys.argv[sys.argv.index('--')+1:]);out=Path(a.output);out.mkdir(parents=True,exist_ok=True)
def load():
 bpy.ops.wm.open_mainfile(filepath=a.master)
 root=bpy.data.objects['Aurora_S1']
 # The loaded scene is an export working copy. Never save evaluated geometry
 # over the authored file, whose curves/modifier stacks remain editable.
 bpy.context.view_layer.update()
 depsgraph=bpy.context.evaluated_depsgraph_get()
 for obj in list(root.children_recursive):
  if obj.type not in {'MESH','CURVE','FONT','SURFACE'}:continue
  evaluated=bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph),preserve_all_data_layers=True,depsgraph=depsgraph)
  if obj.type=='MESH':
   obj.modifiers.clear();obj.data=evaluated
  else:
   replacement=bpy.data.objects.new(obj.name+'_evaluated',evaluated)
   bpy.context.scene.collection.objects.link(replacement)
   replacement.matrix_world=obj.matrix_world.copy()
   transform=replacement.matrix_world.copy();replacement.parent=obj.parent;replacement.matrix_world=transform
   for key in obj.keys():replacement[key]=obj[key]
   for child in list(obj.children):
    transform=child.matrix_world.copy();child.parent=replacement;child.matrix_world=transform
   name=obj.name;bpy.data.objects.remove(obj,do_unlink=True);replacement.name=name
 # MikkTSpace tangents require triangles/quads; evaluated bevels and cylinder
 # caps can leave larger polygons. Triangulate only the isolated export copy.
 for obj in list(root.children_recursive):
  if obj.type=='MESH' and any(len(poly.vertices)>4 for poly in obj.data.polygons):
   mesh=obj.data
   mesh.calc_loop_triangles()
   custom=mesh.has_custom_normals
   old_normals={(poly.index,mesh.loops[loop].vertex_index):tuple(mesh.corner_normals[loop].vector)
                for poly in mesh.polygons for loop in poly.loop_indices} if custom else {}
   bm=bmesh.new();bm.from_mesh(mesh);bm.faces.ensure_lookup_table()
   original_face=bm.faces.layers.int.new('_original_face')
   for face in bm.faces:face[original_face]=face.index
   bmesh.ops.triangulate(bm,faces=[face for face in bm.faces if len(face.verts)>4],quad_method='BEAUTY',ngon_method='BEAUTY')
   bm.to_mesh(mesh);bm.free();mesh.update()
   if custom:
    face_ids=mesh.attributes.get('_original_face')
    normals=[]
    for poly in mesh.polygons:
     previous=face_ids.data[poly.index].value
     for loop in poly.loop_indices:
      normals.append(old_normals.get((previous,mesh.loops[loop].vertex_index),tuple(poly.normal)))
    mesh.normals_split_custom_set(normals)
   temporary=mesh.attributes.get('_original_face')
   if temporary:mesh.attributes.remove(temporary)
 return root
def allof(g):return [g]+list(g.children_recursive)

def retain_assembly_parents(selected,boundary):
 # Keep the moving parent chain of selected parts, without selecting sibling
 # meshes such as tyres. In particular calipers steer and rotors also spin.
 for obj in list(selected):
  parent=obj.parent
  while parent and parent!=boundary:
   selected.add(parent)
   parent=parent.parent

def hidden(o):
 while o:
  if not o.get('source_visible',True) or o.get('revealAt'):return True
  o=o.parent
 return False
def export(path,objects):
 bpy.ops.object.select_all(action='DESELECT')
 for o in objects:
  # Joining a UV-less active part to mapped parts can retain UVMap data but
  # lose its active index. MikkTSpace then fails even for tris/quads. Restore
  # only the missing selection on this export copy; preserve existing choices.
  if o.type=='MESH' and o.data.uv_layers and o.data.uv_layers.active is None:
   o.data.uv_layers.active_index=0
  o.select_set(True)
 bpy.ops.export_scene.gltf(filepath=str(path),use_selection=True,export_format='GLB',export_yup=True,export_apply=True,export_extras=True,export_normals=True,export_tangents=True,export_attributes=True,export_materials='EXPORT',export_cameras=False,export_lights=False)
 print('AURORA_EXPORT '+str(path),flush=True)
def dynamic(o):
 while o:
  if o.get('native_motion') or o.get('native_cockpit_role'):return True
  o=o.parent
 return False

def reduce_part(obj,ratio):
 if ratio>=1 or len(obj.data.polygons)<150:return
 original=obj.data.copy()
 modifier=obj.modifiers.new('Per-component game reduction','DECIMATE');modifier.ratio=ratio;modifier.use_collapse_triangulate=True
 bpy.context.view_layer.objects.active=obj
 bpy.ops.object.modifier_apply(modifier=modifier.name)
 bm=bmesh.new();bm.from_mesh(obj.data)
 scale=max(obj.dimensions);area_limit=max(1e-18,(scale*1e-9)**2)
 invalid=any(face.calc_area()<=area_limit for face in bm.faces)
 if not obj.get('qa_open_surface',False):invalid |= any(not edge.is_manifold for edge in bm.edges)
 bm.free()
 if invalid:
  rejected=obj.data;obj.data=original;bpy.data.meshes.remove(rejected)
  obj['lod_reduction_rejected']='would damage source topology'
 else:bpy.data.meshes.remove(original)

def batch(root,ai=False):
 protected={'Aurora_S1','Shell','Cockpit','Glass','cockpit_steering','Engine','Gearbox','Driveline','Chassis','Suspension','Brakes'}
 protected.update('wheel_'+p for p in ['fl','fr','rl','rr'])
 protected.update('wheel_spin_'+p for p in ['fl','fr','rl','rr'])
 protected.update(o.name for o in root.children_recursive if o.get('native_motion') or o.get('native_cockpit_role'))
 buckets={};part_id=0;policies={}
 omitted=[o for o in root.children_recursive if o.type=='MESH' and hidden(o)]
 for o in reversed(omitted):bpy.data.objects.remove(o,do_unlink=True)
 # A removable cover or shaft may itself be a mesh with hardware attached.
 # Resolve the original hierarchy before pruning the parent or joining its
 # material bucket. Otherwise the hardware loses both its anchor and its pose.
 discard=[]
 for o in sorted(list(root.children_recursive),key=lambda o:o.name):
  if o.type!='MESH':continue
  anchor=o.parent
  while anchor and anchor.name not in protected:anchor=anchor.parent
  if ai and anchor and anchor.name in ['Cockpit','Engine','Gearbox','Driveline','Chassis','Suspension'] and not dynamic(o):
   discard.append(o);continue
  if anchor is None:raise ValueError('Missing batch anchor for '+o.name)
  if o.parent!=anchor and o.parent.type=='MESH':
   world=o.matrix_world.copy();o.parent=anchor;o.matrix_world=world
  body=o.get('qa_role') in ['body_panel','structural_sheet','recessed_jamb']
  ratio=1 if body or dynamic(o) else .65 if ai else .65 if anchor and anchor.name in ['Engine','Gearbox','Driveline'] else 1
  reduce_part(o,ratio)
  # Persist source identity through material batching, so QA still audits each
  # manufactured part rather than mistaking mating surfaces for self-intersection.
  attribute=o.data.attributes.get('_QA_PART') or o.data.attributes.new('_QA_PART','FLOAT','POINT')
  attribute.data.foreach_set('value',[float(part_id)]*len(o.data.vertices))
  policies[str(part_id)]={'name':o.name,**{key:snapshot_properties(o[key]) for key in o.keys() if key.startswith('qa_')}}
  o['qa_part_id']=part_id;part_id+=1
  buckets.setdefault((anchor,tuple(m.name if m else '' for m in o.data.materials)),[]).append(o)
 if discard:bpy.data.batch_remove(ids=discard)
 for (anchor,mats),objects in buckets.items():
  bpy.ops.object.select_all(action='DESELECT')
  for o in objects:o.select_set(True)
  bpy.context.view_layer.objects.active=objects[0]
  names=[o.name for o in objects];ids=[str(o['qa_part_id'])for o in objects]
  if len(objects)>1:bpy.ops.object.join()
  o=bpy.context.object;transform=o.matrix_world.copy();o.parent=anchor;o.matrix_world=transform
  o.name='batch_'+anchor.name+'_'+str(len(names));o['source_parts']=names;o['native_batch']=True
  o['qa_parts']={index:policies[index]for index in ids}
 if ai:
  for name in ['Cockpit','Engine','Gearbox','Upgrade hardware']:
   group=bpy.data.objects.get(name)
   if group:
    for obj in reversed(allof(group)):bpy.data.objects.remove(obj,do_unlink=True)
 return len(buckets)
counts={}
if not a.assemblies_only:
 root=load();export(out/'aurora.glb',allof(root))
 for suffix,ai in [('player',False),('race',True)]:
  root=load();counts[suffix]=batch(root,ai);export(out/('aurora-'+suffix+'.glb'),allof(root))
if a.cars_only:
 (out/'aurora-export-report.json').write_text(json.dumps(counts,indent=2),encoding='utf-8');sys.exit(0)
# The detached models reuse the exact parts fitted to the car, recentered for
# the existing workbench camera. No enlarged block stand-ins.
sections={'engine':['Engine'],'gearing':['Gearbox','Driveline'],'suspension':['Suspension'],'chassis':['Chassis','Suspension','Driveline'],'brakes':['Brakes'],'vehicle':['Shell','Cockpit','Glass','Engine','Gearbox','Driveline','Chassis','Suspension','Brakes']}
# Keep the workshop's exposed brake pads, subframes, stock tier anchors and
# cutaways in a full Aurora build as well as a detached workshop export.
import workshop_assemblies
for section,names in sections.items():
 if a.sections!='all' and section not in a.sections.split(','):continue
 for tier in range(3):
  if section in workshop_assemblies.SECTIONS['aurora']:
   workshop_assemblies.export('aurora',section,tier,out/'assemblies',staged_master=Path(a.master))
   continue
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
  relevant={'engine':['induction','cooling'],'suspension':['dampers'],'chassis':['dampers'],'gearing':['transmission','clutch'],'brakes':['brakeCooling'],'vehicle':['induction','cooling','dampers','transmission','clutch','brakeCooling']}[section]
  if tier:
   for o in upgrade.children:
    if o.get('componentTier')==tier and o.get('componentCategory') in relevant:
     o['source_visible']=True;selected.update(allof(o))
     # Reparent with world transform to remove the hidden upgrade container.
     mat=o.matrix_world.copy();o.parent=None;o.matrix_world=mat
  retain_assembly_parents(selected,root)
  for o in list(selected):
   if o.parent and o.parent not in selected:
    mat=o.matrix_world.copy();o.parent=None;o.matrix_world=mat
  meshobs=[o for o in selected if o.type=='MESH']
  coords=[o.matrix_world@Vector(c) for o in meshobs for c in o.bound_box]
  center=Vector(((min(c.x for c in coords)+max(c.x for c in coords))/2,(min(c.y for c in coords)+max(c.y for c in coords))/2,0))
  offset=-center
  assembly_root=bpy.data.objects.new('Aurora_'+section+'_Assembly',None)
  bpy.context.scene.collection.objects.link(assembly_root)
  assembly_root['vehicle_geometry']=root['vehicle_geometry'].to_dict()
  assembly_root['assembly_section']=section
  assembly_root['asset_id']='aurora'
  for o in selected:
   if o.parent is None:
    transform=o.matrix_world.copy();o.parent=assembly_root;o.matrix_world=transform
  assembly_root.location+=offset
  selected.add(assembly_root)
  path=out/'assemblies';path.mkdir(exist_ok=True)
  export(path/(section+('' if tier==0 else '-tier'+str(tier))+'.glb'),selected)
(out/'aurora-export-report.json').write_text(json.dumps(counts,indent=2),encoding='utf-8')
