"""Blender background authoring of Sierra Alta's trackside terraces; no physical assets are edited."""
import bpy, json, struct, math
from collections import defaultdict
from pathlib import Path
from array import array

ROOT=Path(__file__).resolve().parents[2]
ASSET=ROOT/'games/apex-grand-prix-godot/assets/tracks'
ART=ROOT/'art/tracks/sierra-alta'
ART.mkdir(parents=True,exist_ok=True)
T=json.loads((ASSET/'sierra-alta.json').read_text())
N=T['n']
B=(ASSET/'sierra-alta.glb').read_bytes()
length, kind=struct.unpack_from('<II',B,12)
G=json.loads(B[20:20+length]); START=28+length
STEP=5
OFF=(13.45,15,17,20,24,29,34,41,49,60,74,89)
CELL=24
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
bpy.context.preferences.filepaths.save_version=0

def unpack(i):
    a=G['accessors'][i]; v=G['bufferViews'][a['bufferView']]
    fmt='<3f' if a['type']=='VEC3' else {5125:'<I',5123:'<H'}[a['componentType']]
    start=START+v.get('byteOffset',0)+a.get('byteOffset',0)
    return list(struct.iter_unpack(fmt,B[start:start+struct.calcsize(fmt)*a['count']]))

cells=defaultdict(list)
for node in G['nodes']:
    name=node.get('name','')
    if name not in ('Mesh_008','Mesh_009') and not name.startswith('infield-terrain-tile'): continue
    for p in G['meshes'][node['mesh']]['primitives']:
        xyz=unpack(p['attributes']['POSITION']); ind=unpack(p['indices'])
        for off in range(0,len(ind),3):
            a,c,d=(xyz[ind[off+j][0]] for j in range(3))
            den=(a[0]-d[0])*(c[2]-d[2])-(a[2]-d[2])*(c[0]-d[0])
            if abs(den)<1e-8: continue
            data=(a,c,d,1/den)
            for x in range(math.floor(min(a[0],c[0],d[0])/CELL),math.floor(max(a[0],c[0],d[0])/CELL)+1):
                for z in range(math.floor(min(a[2],c[2],d[2])/CELL),math.floor(max(a[2],c[2],d[2])/CELL)+1):
                    cells[x,z].append(data)

def ground(x,z):
    heights=[]
    for a,c,d,inv in cells[int(x//CELL),int(z//CELL)]:
        dx,dz=x-d[0],z-d[2]
        u=(dx*(c[2]-d[2])-dz*(c[0]-d[0]))*inv
        v=((a[0]-d[0])*dz-(a[2]-d[2])*dx)*inv
        if min(u,v,1-u-v)>-.0001: heights.append(u*a[1]+v*c[1]+(1-u-v)*d[1])
    return max(heights) if heights else -28.0

road=defaultdict(list)
for i in range(0,N,2):
    x,z=T['px'][i],T['pz'][i]
    road[int(x//CELL),int(z//CELL)].append((x,z))
def safe(x,z):
    cx,cz=int(x//CELL),int(z//CELL)
    return not any((x-a)**2+(z-b)**2<13.20**2 for i in range(cx-1,cx+2) for j in range(cz-1,cz+2) for a,b in road[i,j])

mat=bpy.data.materials.new('SierraAlta_AlpineTerraces')
mat.use_nodes=True
mat.diffuse_color=(.21,.27,.12,1)
attr=mat.node_tree.nodes.new('ShaderNodeVertexColor'); attr.layer_name='AlpinePalette'
mat.node_tree.links.new(attr.outputs['Color'],mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'])
mat.node_tree.nodes.get('Principled BSDF').inputs['Roughness'].default_value=.92
stations=list(range(0,N,STEP))
heights=[]
def mix(a,b,x): return tuple(a[i]+(b[i]-a[i])*x for i in range(3))
def smooth(a,b,x):
    x=min(1.,max(0.,(x-a)/(b-a)))
    return x*x*(3-2*x)
def form(i,side,o):
    x=T['px'][i]+T['rx'][i]*o*side
    z=T['pz'][i]+T['rz'][i]*o*side
    road_y=T['py'][i]
    base=ground(x,z)
    q=2*math.pi*i/N
    field=.5+.24*math.sin(5*q+side)+.18*math.sin(11*q+o*.045)+.08*math.sin(x*.087-z*.04)
    reach=smooth(13.45,22,o)*(1-smooth(51,89,o))
    ledge=reach*max(0.,min(14.,road_y-base-1.6))*(.36+.56*field)
    lip=.11*smooth(13.45,18,o)*smooth(89,77,o)
    altered=base+.025+ledge+lip
    rough=smooth(.41,.84,.40*field+.42*smooth(45,99,road_y)+.21*math.sin(x*.031+z*.051))
    pasture=mix((.090,.168,.063),(.24,.30,.107),field)
    color=mix(pasture,(.256,.246,.191),rough)
    dust=smooth(.39,.84,.64*smooth(36,101,road_y)+field*.45)*smooth(23,56,o)
    color=mix(color,(.48,.57,.60), dust*.65)
    return ((x,-z,altered),(*color,1),altered,safe(x,z))

for side in [-1,1]:
    rows=[[form(i,side,o) for o in OFF] for i in stations]
    heights.append([[round(v[2],3) for v in row] for row in rows])
    # Small mesh sections keep culling independent over the whole route.
    for begin in range(0,len(rows),24):
        end=min(len(rows),begin+24)
        block=[rows[i%len(rows)] for i in range(begin,end+1)]
        vertices=[v[0] for row in block for v in row]; colors=[v[1] for row in block for v in row]
        triangles=[]
        w=len(OFF)
        for k in range(len(block)-1):
            for j in range(w-1):
                quad=(k*w+j,(k+1)*w+j,(k+1)*w+j+1,k*w+j+1)
                if not all(block[v//w][v%w][3] for v in quad): continue
                a,b,c,d=quad
                triangles.append((a,b,c,d) if side==1 else (d,c,b,a))
        if not triangles: continue
        name=f'AlpineTerrace_{"Outer" if side==1 else "Inner"}_{stations[begin]:04d}'
        mesh=bpy.data.meshes.new(name)
        mesh.from_pydata(vertices,[],triangles)
        mesh.update()
        if sum(p.normal.z for p in mesh.polygons)<0:
            mesh.clear_geometry()
            mesh.from_pydata(vertices,[],[q[::-1] for q in triangles])
            mesh.update()
        obj=bpy.data.objects.new(name,mesh)
        bpy.context.collection.objects.link(obj)
        mesh.materials.append(mat)
        attr=mesh.color_attributes.new(name='AlpinePalette',type='FLOAT_COLOR',domain='POINT')
        for d,c in zip(attr.data,colors): d.color=c
        uv=mesh.uv_layers.new(name='World UV')
        for poly in mesh.polygons:
            for loop in poly.loop_indices:
                px,py,_=vertices[mesh.loops[loop].vertex_index]
                uv.data[loop].uv=(px*.041,py*.041)
        for poly in mesh.polygons: poly.use_smooth=True

bpy.ops.wm.save_as_mainfile(filepath=str(ART/'sierra-alta-alpine-terraces.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(ASSET/'sierra-alta-alpine-terraces.glb'),export_format='GLB',export_animations=False,export_all_vertex_colors=True)
(ASSET/'sierra-alta-alpine-grades.json').write_text(json.dumps({'step':STEP,'offsets':OFF,'heights':heights},separators=(',',':'))+'\n',encoding='utf-8')
print('Authored Sierra Alta shoulders:',len(bpy.context.scene.objects),'pieces and',len(stations),'grade stations')
