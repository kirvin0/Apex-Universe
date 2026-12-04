"""APEX Park 2 environmental meshes, in metres. Blender 4.x/5.x.
Run: blender -b --python tools/godot-assets/apex_park_v2_biomes.py
All pivots are at grade. Palette is painted per face; one material for all assets.
"""
import math
import random
from pathlib import Path
import bpy

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "art/tracks/apex-park/apex-park-v2-biomes.blend"
EXPORT = ROOT / "games/apex-grand-prix-godot/assets/tracks/apex-park-v2-biomes.glb"
bpy.ops.wm.read_factory_settings(use_empty=True)
paint = bpy.data.materials.new("Park Ecology / painted rough mineral and foliage")
paint.use_nodes = True
nodes = paint.node_tree.nodes
bsdf = nodes.get("Principled BSDF")
bsdf.inputs["Roughness"].default_value = .88
bsdf.inputs["Specular IOR Level"].default_value = .23
attr = nodes.new("ShaderNodeVertexColor")
attr.layer_name = "ParkPigment"
paint.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])


def linear(hexcolor, value=1):
    values = [int(hexcolor[i:i+2],16)/255 for i in [0,2,4]]
    return tuple(min(1, ((a+.055)/1.055)**2.4 * value) for a in values)+(1.0,)


class Builder:
    def __init__(self, seed):
        self.v, self.f, self.c = [], [], []
        self.r = random.Random(seed)

    def vert(self, p):
        self.v.append((p[0], -p[2], p[1]))
        return len(self.v)-1

    def face(self, v, tint, value=1):
        self.f.append(v)
        self.c.append(linear(tint, value))

    def hull(self, rings, palette, count, twist=0, amplitude=.12, triangulate=False):
        indices = []
        for j,(cx,y,cz,rx,rz) in enumerate(rings):
            seq=[]
            for i in range(count):
                angle=math.tau*i/count+j*twist
                f=self.r.uniform(1-amplitude,1+amplitude)
                dy=self.r.uniform(-amplitude,amplitude)*min(rx,rz)
                seq.append(self.vert((cx+math.cos(angle)*rx*f,y+dy,cz+math.sin(angle)*rz*f)))
            indices.append(seq)
        for j,(a,b) in enumerate(zip(indices,indices[1:])):
            for i in range(count):
                ni=(i+1)%count
                shade=self.r.uniform(.78,1.22)
                if triangulate:
                    self.face((a[i],b[i],b[ni]),palette[j%len(palette)],shade)
                    self.face((a[i],b[ni],a[ni]),palette[j%len(palette)],shade*self.r.uniform(.8,1.15))
                else:
                    self.face((a[i],b[i],b[ni],a[ni]),palette[j%len(palette)],shade)
        self.face(tuple(indices[-1][::-1]),palette[-1])
        self.face(tuple(indices[0]),palette[0])

    def rod(self, a, b, r, tint, count=5):
        d=(b[0]-a[0],b[1]-a[1],b[2]-a[2])
        mag=math.hypot(*d)
        n=tuple(x/mag for x in d)
        right=(n[1],-n[0],0) if abs(n[2])<.95 else (0,-n[2],n[1])
        side=tuple(x/math.hypot(*right) for x in right)
        other=(n[1]*side[2]-n[2]*side[1],n[2]*side[0]-n[0]*side[2],n[0]*side[1]-n[1]*side[0])
        verts=[]
        for p,s in [(a,r),(b,r*.37)]:
            verts.append([self.vert(tuple(p[j]+s*(math.cos(math.tau*i/count)*side[j]+math.sin(math.tau*i/count)*other[j]) for j in range(3))) for i in range(count)])
        for i in range(count):
            ni=(i+1)%count
            self.face((verts[0][i],verts[0][ni],verts[1][ni],verts[1][i]),tint,self.r.uniform(.74,1.18))

    def make(self,name):
        mesh=bpy.data.meshes.new(name+" geometry")
        mesh.from_pydata(self.v,[],self.f)
        mesh.update()
        mesh.materials.append(paint)
        colors=mesh.color_attributes.new(name="ParkPigment",type="FLOAT_COLOR",domain="CORNER")
        for p, color in zip(mesh.polygons,self.c):
            for i in p.loop_indices:
                colors.data[i].color=color
        mesh.color_attributes.active_color=colors
        obj=bpy.data.objects.new(name,mesh)
        bpy.context.collection.objects.link(obj)
        return obj


def fir(name,seed,h,w,greens,detail):
    b=Builder(seed)
    b.hull([(0,-.17,0,.24,.22),(0,h*.30,0,.18,.16),(.38,h*.72,.02,.07,.07),(.53,h,.04,.025,.02)],["715845","6C5949"],7,.08)
    count=8 if detail else 6
    bands=7 if detail else 4
    for i in range(bands):
        t=i/(bands-1)
        y=h*(.23+t*.66)
        radius=w*(1-.82*t)*(1+.08*math.sin(i*2.7))
        lean=(t-.25)*.70
        b.hull([(lean,y-.19-radius*.11,.10,radius*.68,radius*.57),
                (lean+.12,y,.04,radius,radius*.88),
                (lean+.26,y+h*(.12 if detail else .19),.08,radius*.44,radius*.42),
                (lean+.22,y+h*.19,0,radius*.08,radius*.09)],greens,count,.14,.23,detail)
        if detail and i < bands-1:
            # Hand-shaped radial branch sprays break the stacked cone outline.
            # Broad at the trunk and turned upward at their taper, like conifers.
            for j in range(4 if i < 4 else 3):
                a=math.tau*(j+.11*i)/4+b.r.uniform(-.27,.27)+seed*.07
                d=(math.cos(a),math.sin(a))
                side=(-d[1],d[0])
                def pt(along,across,height):
                    return b.vert((lean+radius*(d[0]*along+side[0]*across),
                                   y+height*radius, radius*(d[1]*along+side[1]*across)))
                reach=b.r.uniform(1.02,1.38)
                p=pt(.32,0,.37); l=pt(.70,-.31,-.02); r=pt(.74,.27,.03)
                tip=pt(reach,.025,b.r.uniform(-.05,.26)); ridge=pt(.78,-.04,.21)
                b.face((p,tip,ridge),greens[2],.83)
                b.face((p,ridge,l),greens[2],1.17)
                b.face((l,ridge,tip),greens[1],1.02)
                b.face((p,r,tip),greens[0],.79)
                b.face((p,tip,l),greens[0],.84)
                b.face((p,tip,r),greens[1],.98)
                if i < 3 and j < 2:
                    b.rod((lean,y+.10,0),(lean+d[0]*radius*.84,y-.30,d[1]*radius*.84),.063,"695434")
    return b.make(name)


def aspen(name,seed):
    b=Builder(seed)
    b.hull([(0,-.10,0,.23,.22),(0,3.8,0,.16,.17),(-.32,7.8,.26,.055,.05)],["D5C8A8","B3A58F"],7,.06)
    for i in range(8):
        a=i*2.399
        w=b.r.uniform(1.0,2.4)
        y=b.r.uniform(4.5,8.5)
        dx,dz=math.cos(a)*w,math.sin(a)*w
        b.rod((0,max(2.5,y-2.6),0),(dx,y,dz),.073,"B0A294")
        b.hull([(dx,y-.57,dz,1.07,.88),(dx+.1,y+.22,dz,1.53,1.39),(dx-.22,y+1.6,dz,1.08,.94),(dx-.33,y+2.2,dz,.38,.31)],
            ["688442","8DA556","9FB766"],7,.21,.23,True)
    return b.make(name)


def strata(name,seed,width,depth,height,count):
    b=Builder(seed)
    w=width*.5
    d=depth*.5
    b.hull([(0,-1.7,0,w*.95,d*.94),(.17,height*.12,.07,w,d),
            (w*.056,height*.30,d*.085,w*.90,d*.97),(-w*.035,height*.52,-d*.04,w*.92,d*.80),
            (.0,height*.68,-d*.14,w*.77,d*.74),(-w*.19,height*.86,-d*.17,w*.60,d*.57),
            (-w*.12,height,d*.08,w*.34,d*.42)],
            ["535957","737771","89897C","676F6F","A6A694","999F91"],count,.074,.29,True)
    return b.make(name)


def shrub(name,seed,tints,flower):
    b=Builder(seed)
    for i in range(7 if flower else 8):
        a=i*2.399
        dx=b.r.uniform(.16,.86)*math.cos(a)
        dz=b.r.uniform(.18,.93)*math.sin(a)
        h=b.r.uniform(.24,.68) if flower else b.r.uniform(.39,1.06)
        if flower:
            stem=(dx,h,dz)
            b.rod((dx*.50,-.04,dz*.45),stem,.022,"77944E",3)
            r=b.r.uniform(.052,.098)
            center=b.vert((dx,h-.021,dz))
            base=b.vert((dx,h-.076,dz))
            tips=[b.vert((dx+math.cos(a+math.tau*j/5)*r,h+.008*math.cos(j*2.7),dz+math.sin(a+math.tau*j/5)*r)) for j in range(5)]
            for j in range(5):
                nxt=(j+1)%5
                b.face((center,tips[nxt],tips[j]),tints[j%len(tints)])
                b.face((base,tips[j],tips[nxt]),tints[0],.84)
            v1=b.vert((dx,h*.48,dz)); v2=b.vert((dx+.075,h*.52,dz-.050)); v3=b.vert((dx+.24,h*.40,dz+.14))
            b.face((v1,v2,v3),"92AA55"); b.face((v3,v2,v1),"77944E")
        else:
            b.hull([(dx,-.22,dz,.27,.25),(dx,h*.52,dz,.52,.45),(dx+.04,h,dz,.23,.31)],tints,7,.14,.25,True)
    return b.make(name)


def ridge(name,seed,colors,snow=False):
    b=Builder(seed)
    n=37
    silhouette=[]
    peaks=[(.13,.135,.62),(.33,.145,.71),(.52,.105,.89),(.71,.165,.76),(.91,.105,.72)] if snow else [(.25,.23,.70),(.59,.22,.86),(.82,.19,.64)]
    for i in range(n):
        t=i/(n-1)
        valley=math.sin(math.pi*t)**.57
        massif=max(height*math.exp(-((t-at)/width)**2) for at,width,height in peaks)
        detail=.83+.11*math.sin(t*29+seed*.5)+.07*math.sin(t*63+seed*.3)+.025*math.cos(t*115)
        silhouette.append((t*160-80,max(0,68*valley*massif*detail), 6.6*math.sin(t*13)))
    rings=[]
    profiles=[(65,-.25),(39,.13),(21,.49),(0,1.0),(-18,.69),(-39,.22),(-60,-.27)]
    for j,(depth,factor) in enumerate(profiles):
        row=[]
        for i,(x,h,z) in enumerate(silhouette):
            xx=x+2.8*math.sin(i*1.1+j*.41) if j!=3 else x
            fracture=math.sin(i*.65+j*2.1)*min(3.2,h*.075)
            row.append(b.vert((xx,h*factor+(0 if j==3 else fracture),z+depth)))
        rings.append(row)
    for j in range(len(rings)-1):
        for i in range(n-1):
            a,c=rings[j],rings[j+1]
            color=colors[j%len(colors)]
            # Irregular fractured snow lines on the higher distant rims. Snow is
            # painted onto the actual mountain mesh; no overlays or z-fighting.
            prominence=max(silhouette[i][1],silhouette[i+1][1])
            upper=(snow and j in [2,3] and prominence > 33.2 + 3.8*math.sin(i*.89))
            frost="CCD8DB" if j==2 else "A6BAD0"
            use=frost if upper and i%7 not in [1,4,5] else color
            b.face((a[i],a[i+1],c[i+1]),use,b.r.uniform(.85,1.12))
            b.face((a[i],c[i+1],c[i]),frost if upper and i%4 in [0,1] else color,b.r.uniform(.81,1.17))
    return b.make(name)


for spec in [
    ("SilverFir",61,19.5,4.0,["355140","4B6D54","618271","587869"]),
    ("RidgePine",73,16.9,3.39,["334D39","46674D","628065","557758"]),
    ("BlueSpruce",98,15.2,3.70,["365F58","528079","729990","557F73"]),
]:
    fir(*spec,True)
fir("PineBelt",84,14.2,3.4,["466047","5D7757","687F62"],False)
aspen("SunAspen",85)
strata("SlateCut",24,10.8,19.5,12.4,8)
strata("GraniteTor",57,10.2,13.7,7.0,7)
strata("GlacialErratic",117,4.4,6.6,3.6,6)
shrub("JuniperBed",92,["526D46","638351","7D9C66"],False)
shrub("HeatherBed",58,["625E47","767B4B","AD8C8D"],False)
shrub("AlpineGold",96,["C99839","E8C067","F1CE72"],True)
shrub("WhiteYarrow",41,["C8C5AB","F5E9CF","E8E5C5"],True)
ridge("NearRidge",55,["7D8D81","889C93","536E63","607E71"])
ridge("FarRidge",122,["82949E","9CACAA","788FA2","667A87"],True)
# Keep the Blend as an editable atlas with isolated meshes. Put mesh transforms
# back at zero for export, so the Godot prototype nodes are direct and repeatable.
bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",export_animations=False)
for index,obj in enumerate(bpy.context.scene.objects):
    obj.location=(index%5*35,index//5*45,0)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(ART))