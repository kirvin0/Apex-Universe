"""Editable APEX Park botanic atlas. Run from Blender in background.

Tree batches use opaque silhouette meshes, one rough vertex-colour material,
and distinct far geometry, never camera-facing alpha foliage. Units are metres.
"""
from pathlib import Path
import math
import random

import bmesh
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "art/tracks/apex-park/apex-park-botanic.blend"
EXPORT = ROOT / "games/apex-grand-prix-godot/assets/tracks/apex-park-botanic.glb"
bpy.ops.wm.read_factory_settings(use_empty=True)
mat = bpy.data.materials.new("APEX botanic вЂў opaque bark and foliage")
mat.use_nodes = True
nodes = mat.node_tree.nodes
shader = nodes.get("Principled BSDF")
shader.inputs["Roughness"].default_value = .86
paint = nodes.new("ShaderNodeVertexColor")
paint.layer_name = "Pigment"
mat.node_tree.links.new(paint.outputs["Color"], shader.inputs["Base Color"])


def rgb(code, brightness):
    vals = [int(code[i:i+2], 16)/255 for i in (0, 2, 4)]
    return tuple(min(1., brightness*((v+.055)/1.055)**2.4) for v in vals)+(1.,)


class Tree:
    def __init__(self, seed):
        self.r = random.Random(seed)
        self.verts, self.faces, self.colors, self.smooth = [], [], [], []

    def v(self, p):
        self.verts.append(tuple(p))
        return len(self.verts)-1

    def face(self, ids, tone, shade=1., smooth=False):
        self.faces.append(ids)
        self.colors.append(rgb(tone, shade))
        self.smooth.append(smooth)

    def shell(self, rings, sides, palette, twig=False):
        rng = self.r
        indices = []
        for center, size, phase in rings:
            row = []
            for i in range(sides):
                a = i*math.tau/sides + phase
                jitter = rng.uniform(.86, 1.14) if not twig else rng.uniform(.91, 1.09)
                row.append(self.v((center[0]+math.cos(a)*size[0]*jitter,
                                   center[1]+math.sin(a)*size[1]*jitter,
                                   center[2]+rng.uniform(-.06,.06)*min(size))))
            indices.append(row)
        self.face(tuple(reversed(indices[0])), palette[0], .72)
        for level, (a, b) in enumerate(zip(indices, indices[1:])):
            for i in range(sides):
                j=(i+1)%sides
                self.face((a[i], a[j], b[j], b[i]), palette[(level+i%3)%len(palette)],
                          rng.uniform(.79,1.12), True)
        self.face(tuple(indices[-1]), palette[-1], 1.04)

    def branch(self, a, b, radius, bark):
        delta = (Vector(b)-Vector(a)).normalized()
        u = delta.cross(Vector((0,0,1)))
        if u.length < .1: u = delta.cross(Vector((0,1,0)))
        u.normalize()
        v = delta.cross(u)
        sides = 5
        rows = [[self.v(Vector(p)+(u*math.cos(j*math.tau/sides)+v*math.sin(j*math.tau/sides))*r)
                 for j in range(sides)] for p,r in ((a,radius),(b,radius*.32))]
        for j in range(sides):
            k=(j+1)%sides
            self.face((rows[0][j],rows[0][k],rows[1][k],rows[1][j]),bark[j%len(bark)],.93,True)

    def spray(self, center, azimuth, span, width, droop, greens):
        a = Vector((math.cos(azimuth), math.sin(azimuth), 0))
        n = Vector((-a.y,a.x,0))
        o = Vector(center)
        r = self.r
        def p(x,y,z):
            return self.v(o+a*(x*span)+n*(y*width)+Vector((0,0,(z+x*droop)*span)))
        # A scalloped fan, thick at the spine and broken into organic lobes.
        rim=[p(0,0,0),p(.31,-.82,-.055),p(.51,-.47,-.028),p(.69,-.61,-.04),
             p(1.,r.uniform(-.17,.23),0),p(.71,.64,-.035),p(.53,.49,-.025),p(.27,.88,-.04)]
        top=p(.46,.018,.25); under=p(.32,0,-.17)
        for i, j in enumerate(rim):
            k=rim[(i+1)%len(rim)]
            self.face((j,k,top),greens[(i+1)%len(greens)],r.uniform(.82,1.14),True)
            self.face((k,j,under),greens[0],r.uniform(.77,.94),True)

    def shape_crown(self, phase, height, spread, broad, far):
        # Lean changes between whorls on conifers, while deciduous crowns
        # stay broad. Normalize each axis to keep the original prototype
        # bounds, clearances and any foundations calculated from the AABB.
        bounds = [(min(p[i] for p in self.verts), max(p[i] for p in self.verts)) for i in range(3)]
        shifted = []
        for x, y, z in self.verts:
            t = max(0., min(1., z / height))
            crown = max(0., t-.24) / .76
            sway = .075 if far else .15
            azimuth = math.atan2(y, x)
            scallop = 1. + (.11 if broad else .17) * crown * math.sin(azimuth*3. + phase + t*8.6)
            shifted.append((x*scallop + spread*sway*crown*math.sin(phase+t*6.4),
                            y*scallop + spread*sway*crown*math.cos(phase+t*7.7),
                            z + height*.045*crown*math.sin(azimuth*2. + phase+t*5.)))
        new_bounds = [(min(p[i] for p in shifted), max(p[i] for p in shifted)) for i in range(3)]
        self.verts = [
            tuple(lo + (p[i]-nlo)*(hi-lo)/(nhi-nlo)
                  for i, ((lo, hi), (nlo, nhi)) in enumerate(zip(bounds, new_bounds)))
            for p in shifted
        ]

    def export(self, name):
        mesh=bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts, [], self.faces)
        mesh.materials.append(mat)
        attr=mesh.color_attributes.new(name="Pigment", type="FLOAT_COLOR", domain="CORNER")
        for p,col,smooth in zip(mesh.polygons,self.colors,self.smooth):
            p.use_smooth=smooth
            for i in p.loop_indices:
                attr.data[i].color=col
        m=bmesh.new()
        m.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(m,faces=list(m.faces))
        m.to_mesh(mesh)
        m.free()
        mesh.update()
        mesh.color_attributes.active_color=mesh.color_attributes["Pigment"]
        ob=bpy.data.objects.new(name,mesh)
        bpy.context.collection.objects.link(ob)
        mesh.calc_loop_triangles()
        print(name,len(mesh.loop_triangles))
        return ob


def model(name, seed, height, spread, form, far=False):
    b=Tree(seed)
    r=b.r
    bark_light=["a49b85","767064","c5b7a0","6c635a"]
    bark_dark=["685245","7b604c","4b3b33","886d54"]
    greens={
        "fir":["385749","4a6856","557560","607e65"],
        "spruce":["314c46","42625a","53766a","5c8172"],
        "pine":["405b42","567458","69845b","6d8661"],
        "birch":["4b6945","69814f","788d55","90a462"],
        "oak":["3f5737","59784a","648350","7d9458"],
        "amber":["5a653a","778048","90874c","a59558"],
    }[form]
    broad=form in ("birch","oak","amber")
    pine=form=="pine"
    mid_detail=name in {"Fir","FirBlue","DwarfFir","PineTall","SpruceTall"}
    bark=bark_light if form=="birch" else bark_dark
    bend=r.uniform(-.65,.66)*height*.09
    spin=r.uniform(0,math.tau)
    def trunk(t):
        return (bend*t*t, math.sin(t*2.7)*bend*.65, height*t)
    width=min(.46, height*(.041 if form in ("oak","amber") else .024))
    b.shell([(trunk(t), (width*s,width*s*.84), j*.08)
             for j,(t,s) in enumerate(((-.027,1.48),(.18,.85),(.57,.48),(.965,.06)) if far else ((-.027,1.48),(.055,1.),(.25,.78),(.53,.55),(.78,.32),(.965,.06)))],
            6 if far or mid_detail else 8,bark,True)
    if broad:
        count=4 if far else 8
        for i in range(count):
            t=.40+.46*(i/(count-1))
            a=spin+2.399*i+r.uniform(-.38,.38)
            span=spread*(1.07-.43*t)*r.uniform(.63,1.01)
            root=trunk(t)
            c=(root[0]+math.cos(a)*span,root[1]+math.sin(a)*span,
               min(height*1.03,root[2]+height*r.uniform(.10,.24)))
            if not far: b.branch(root,c,width*.29,bark)
            lobes=1 if far else 3
            for j in range(lobes):
                scale=spread*r.uniform(.27,.49)
                d=(c[0]+math.cos(a+j*2.4)*scale*.61,c[1]+math.sin(a+j*2.4)*scale*.61,
                   c[2]+scale*(j-.4)*.43)
                b.shell([((d[0],d[1],d[2]+scale*k),(scale*x,scale*x*.86),a+j*.55+k*.57)
                         for k,x in (((-.72,.35),(-.19,1.),(.72,.30)) if far else ((-.72,.37),(-.28,1.),(.26,.86),(.77,.20)))],
                        5 if far else 6, greens)
    elif far:
        # Remote trees (including the repeated skyline belt) need silhouette
        # and colour depth, not the inner twig network of the hero mesh.
        start=.38 if pine else .21
        rings=[]
        for i in range(4):
            t=start+(1.-start)*(i/4.)
            w=spread*(1.04-t)**(.60 if pine else .76)
            for phase,width_factor in ((0.,.65),(.045,1.12)):
                center=list(trunk(t+phase))
                center[0]+=r.uniform(-.17,.17)*w
                center[1]+=r.uniform(-.16,.16)*w
                rings.append((center,(w*width_factor,w*.88*width_factor),spin+i*.63+phase))
        rings.append((trunk(1.02),(.034,.033),spin+1.))
        b.shell(rings,6,greens)
    else:
        levels=6 if mid_detail else 8
        start=.43 if pine else .26
        # Older trees hold dark growth along the branch roots. The splays
        # break their silhouette, but the canopy is not an exposed pole.
        crown=[]
        for i,(t,f) in enumerate(((start-.025,.22),(start+.045,.53),(start+.14,.37),
                                   (start+.22,.44),(.79,.24),(.89,.22),(.97,.10),(1.025,.009))):
            w=spread*f
            c=list(trunk(t))
            c[0]+=r.uniform(-.17,.17)*w
            c[1]+=r.uniform(-.22,.22)*w
            crown.append((c,(w,w*.86),spin+i*.63))
        b.shell(crown,5 if mid_detail else 6,greens)
        for i in range(levels):
            t=start+(.985-start)*(i/(levels-1))
            width_at=spread*max(.075,1.04-t)**(.56 if pine else .80)
            if pine: width_at*=.82+.31*math.sin((t-start)/(.99-start)*math.pi)
            whorl=4 if not mid_detail and form=="fir" and i<levels-4 else 3
            for j in range(whorl):
                a=spin+i*.63+j*math.tau/whorl+r.uniform(-.27,.27)
                root=Vector(trunk(t))
                root.z+=r.uniform(-.29,.29)*width_at
                dx,dy=math.cos(a),math.sin(a)
                span=width_at*r.uniform(.80,1.19)
                dz=-span*(.16 if form=="spruce" else .075 if pine else .10)
                if not mid_detail and i<5:
                    b.branch(root,root+Vector((dx*span*.84,dy*span*.84,dz)),width*.28*(1-t),bark)
                for side,k in (((-1 if (i+j)%2 else 1,.22),) if mid_detail else ((-1,.19),(1,.43))):
                    pt=root+Vector((dx*span*k,dy*span*k,dz*k))
                    b.spray(pt,a+side*r.uniform(.55,.95),span*.68,span*.38,-.16 if form=="spruce" else .17,greens)
                pt=root+Vector((dx*span*.49,dy*span*.49,dz*.49))
                b.spray(pt,a,span*.64,span*.40,.17 if pine else -.04,greens)
    b.shape_crown(spin, height, spread, broad, far)
    return b.export(name)


legacy=[
 ("Oak",93,5.3,3.8,"oak"),("OakAmber",94,5.7,4.0,"amber"),("Birch",13,8.0,2.25,"birch"),
 ("Fir",82,8.,2.15,"fir"),("FirBlue",42,7.9,2.07,"spruce"),("DwarfFir",74,4.4,1.75,"fir"),
 ("PineTall",59,14.4,3.7,"pine"),("SpruceTall",9,12.9,3.25,"spruce"),("Aspen",37,11.3,2.72,"birch"),
]
for row in legacy:
    name,seed,h,s,kind=row
    model(*row)
    model(name+"Far",seed,h,s,kind,True)
for row,far in [
 (("SilverFir",61,19.5,4.1,"fir"),False),(("RidgePine",73,16.9,4.2,"pine"),False),
 (("BlueSpruce",98,15.2,4.0,"spruce"),False),(("PineBelt",84,14.2,3.7,"pine"),True),
 (("WoodlandCanopy",3186,13.2,4.16,"fir"),True),(("SunAspen",85,9.6,3.3,"birch"),False),
 (("WoodlandOldFir",111,15.8,4.55,"fir"),False),(("RidgeWindPine",117,13.8,4.65,"pine"),False),
]:
    model(*row,far)

bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",export_animations=False)
for i,o in enumerate(bpy.context.scene.objects):
    o.location=((i%7)*14,(i//7)*15,0)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(ART),compress=True)
