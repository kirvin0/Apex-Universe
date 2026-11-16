"""Render the actual editable Aurora master, never a generated concept image."""
import bpy,sys,argparse,math
from pathlib import Path
from mathutils import Vector
p=argparse.ArgumentParser();p.add_argument('--master',required=True);p.add_argument('--output',required=True);p.add_argument('--samples',type=int,default=24);p.add_argument('--size',type=int,default=1400);p.add_argument('--shot',default='all')
a=p.parse_args(sys.argv[sys.argv.index('--')+1:]);out=Path(a.output);out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=a.master)
s=bpy.context.scene;s.render.threads_mode='FIXED';s.render.threads=2
def v(p):return Vector((p[0],-p[2],p[1]))
s.render.engine='CYCLES'
s.cycles.samples=a.samples;s.cycles.use_denoising=True;s.cycles.max_bounces=5
s.render.resolution_x=a.size;s.render.resolution_y=round(a.size*.625);s.render.resolution_percentage=100
s.render.image_settings.file_format='PNG';s.view_settings.view_transform='AgX'
w=s.world;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(.16,.20,.27,1);w.node_tree.nodes['Background'].inputs[1].default_value=.45
floor=bpy.data.materials.new('Review floor');floor.diffuse_color=(.055,.065,.08,1);floor.use_nodes=True;bs=floor.node_tree.nodes.get('Principled BSDF');bs.inputs['Base Color'].default_value=(.055,.065,.08,1);bs.inputs['Roughness'].default_value=.43;bs.inputs['Metallic'].default_value=.1
bpy.ops.mesh.primitive_plane_add(size=2000,location=(0,0,-.012));floorob=bpy.context.object;floorob.name='Review floor';floorob.data.materials.append(floor)
def area(name,pos,power,size,target,color=(1,1,1)):
 d=bpy.data.lights.new(name,'AREA');d.energy=power;d.shape='DISK';d.size=size;d.color=color;o=bpy.data.objects.new(name,d);s.collection.objects.link(o);o.location=v(pos);o.rotation_euler=(v(target)-o.location).to_track_quat('-Z','Y').to_euler()
area('Large warm key',(3,5,3),1300,5,(0,.7,0),(1,.94,.86));area('Soft blue fill',(-4,3,1),1100,4,(0,.7,0),(.76,.86,1));area('Rear contour',(1,4,-4),1700,4,(0,.7,0));area('Front reflection',(-1,2.8,4.5),350,3,(0,.8,0))
d=bpy.data.cameras.new('Review camera');cam=bpy.data.objects.new('Review camera',d);s.collection.objects.link(cam);s.camera=cam;d.clip_start=.02
shots=[('front',(5,2.5,6.7),(0,.74,.1),52),('rear',(5,2.35,-6.4),(0,.74,-.1),52),('cockpit',(.35,1.155,-.32),(.20,.88,.58),20),('cabin',(-1.30,1.65,1.1),(0,.70,-.38),30),('engine',(2.0,1.8,2.9),(0,.59,1.14),68),('underbody',(3.8,-2.2,-4.9),(0,.33,0),52),('wheel',(2.7,1.1,2.8),(.78,.34,1.25),85)]
basehidden={o.name:o.hide_render for o in s.objects}
for name,pos,target,lens in shots:
 if a.shot!='all' and name!=a.shot:continue
 for o in s.objects:
  o.hide_render=basehidden.get(o.name,False)
  q=o
  while q:
   if q.get('source_visible',True)==False or q.get('revealAt'):o.hide_render=True
   q=q.parent
 if name in ['engine','underbody']:
  for gname in ['Shell','Glass','Cockpit']:
   for o in bpy.data.objects[gname].children_recursive:o.hide_render=True
 if name=='cabin':
  for gname in ['Shell','Glass']:
   for o in bpy.data.objects[gname].children_recursive:o.hide_render=True
 if name=='underbody':floorob.hide_render=True
 if name=='cockpit':
  area('Cabin bounce',(.2,1.30,-.2),8,.8,(0,.85,.5))
 cam.location=v(pos);cam.rotation_euler=(v(target)-cam.location).to_track_quat('-Z','Y').to_euler();d.lens=lens
 s.render.filepath=str(out/(name+'.png'));bpy.ops.render.render(write_still=True)
 print('AURORA_SHOT '+name,flush=True)
