"""Prepare the scanned outcrop kit. Run in Blender, passing the cached survey.

Each face is fitted to its own local tangent plane. The renderer and the
offline collision baker lay that same plane over the finished cutting. An
apron along the open perimeter sinks into the grade. Three reductions retain
the original UV atlas and the detail normal on the full-resolution scan.
"""
from pathlib import Path
import math
import sys
import json
import hashlib

import bpy
import bmesh
import numpy as np

cache=Path(sys.argv[sys.argv.index('--')+1])
root=cache/"surfaces"
labels=["rock_face_01","mountainside","namaqualand_cliff_01","namaqualand_cliff_02","rock_moss_set_01"]
result={}


def array(domain,key,shape,fmt='f'):
    data=np.empty(len(domain)*shape,fmt)
    domain.foreach_get(key,data)
    return data.reshape(-1,shape)


def local(v,kind):
    # glTF coordinates (+Y up, +Z viewer side)
    p=v[:,[0,2,1]]*[1,1,-1]
    if kind==4:
        # Keep the long, lower face of each erratic seated in the soil.
        p=p[:,[2,1,0]]*[1,1,-1]
        p-=(p.min(axis=0)+p.max(axis=0))*.5
        p/=np.ptp(p,axis=0)*[.5,.87,.79]
    else:
        p-=np.median(p,axis=0)
        # Horizontal axis, height above best-fit plane, downslope coordinate
        _,_,eig=np.linalg.svd(p,full_matrices=False)
        y=eig[-1]
        if y[2]<0:y=-y
        x=np.cross(y,[0.,-1.,0.])
        x/=np.linalg.norm(x)
        p=p@np.stack([x,y,np.cross(x,y)],axis=1)
        p[:,[0,2]]-=(p[:,[0,2]].min(axis=0)+p[:,[0,2]].max(axis=0))*.5
        p[:,1]-=np.quantile(p[:,1],.21)
        w=np.ptp(p[:,0])
        p/=w
        p[:,1]*=[.93,.77,.89,1.36][kind]
    return p


def build(ob,idx,kind):
    bpy.context.view_layer.objects.active=ob
    mesh=ob.data
    bm=bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm,verts=bm.verts[:],dist=.000029)
    bmesh.ops.triangulate(bm,faces=bm.faces[:])
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    shape=local(array(mesh.vertices,"co",3),kind)
    # Landward apron for the open back of each scan. Move perimeter loops
    # only. Neighboring vertices are retained to preserve the rock overhang.
    if kind!=4:
        bm=bmesh.new()
        bm.from_mesh(mesh)
        mask=np.array([v.is_boundary for v in bm.verts])
        bm.free()
        sx,sz=np.abs(shape[:,0])*2,np.abs(shape[:,2])/(np.ptp(shape[:,2])*.5)
        rim=np.maximum(sx,sz)
        edge=mask&(rim>.61)
        amount=np.clip((rim-.82)/.16,0,1)
        shape[:,1]-=amount*amount*.073
        shape[edge,1]=np.minimum(-.04,shape[edge,1])
    mesh.vertices.foreach_set('co',np.ascontiguousarray(shape,'f').ravel())
    mesh.update()
    for poly in mesh.polygons:poly.use_smooth=True
    for level,target in enumerate(([1470,337,75] if kind==4 else [5570,1050,183])):
        mod=ob.modifiers.new('Silhouette','DECIMATE')
        mod.ratio=min(1.,target/len(mesh.polygons))
        mod.use_collapse_triangulate=True
        dg=bpy.context.evaluated_depsgraph_get()
        evaluated=ob.evaluated_get(dg)
        m=evaluated.to_mesh()
        m.calc_loop_triangles()
        idxs=array(m.loops,"vertex_index",1,"i").ravel()
        uv=array(m.uv_layers.active.data,"uv",2)
        uv[:,1]=1.-uv[:,1]
        # Independent vertices along the actual texture islands, smooth
        # shared normals on both sides. Godot fronts are clockwise.
        pos=array(m.vertices,"co",3)[idxs]
        normal=array(m.vertices,"normal",3)[idxs]
        loops=array(m.loop_triangles,"loops",3,"i")[:,::-1]
        packed,inv=np.unique(np.column_stack([pos,normal,uv]),axis=0,return_inverse=True)
        tri=inv.reshape(-1)[loops].astype("<i4")
        assert np.isfinite(packed).all() and len(tri)>0
        print(idx,level,len(tri),len(packed),packed[:,:3].min(axis=0).round(2),packed[:,:3].max(axis=0).round(2))
        result[f'v{idx}_{level}']=packed
        result[f't{idx}_{level}']=tri
        evaluated.to_mesh_clear()
        ob.modifiers.remove(mod)


records=json.loads(Path(__file__).with_name("sources.json").read_text(encoding="utf-8"))
for i,label in enumerate(labels):
    lock=next(r for r in records if r["id"]==label)
    for rel,res in lock["files"].items():
        if hashlib.sha256((root/rel).read_bytes()).hexdigest()!=res["sha256"]:raise ValueError(rel)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(root/label/(label+'.gltf')))
    objects=sorted([x for x in bpy.context.scene.objects if x.type=='MESH'],key=lambda x:x.name)
    if i<4:build(objects[0],i,i)
    else:
        for j,k in enumerate([0,2,3,5]):build(objects[k],4+j,i)
np.savez(cache/"clasts.npz",**result)
