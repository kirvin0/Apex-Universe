"""Author layered, low-cost scenic horizons.
Run from any directory with Blender: blender -b --python tools/godot-assets/circuit_horizons.py -- apex-park
Inputs are original authored terrain silhouettes. No course meshes edited.
"""
import math
from pathlib import Path
import sys

import bpy
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "art/tracks"
ASSETS = ROOT / "games/apex-grand-prix-godot/assets/tracks"
TAU = math.tau
# Each profile is hand-composed in world azimuth (Blender xy, Godot x/-z).
# Entries are azimuth, elevation gain above base, shoulder width.
SCENERY = {
    "apex-park": {
        "near": (1340, 27, [(12, 78, 20), (62, 115, 32), (107, 66, 22),
                             (157, 89, 29), (230, 122, 33), (301, 115, 35), (339, 66, 20)]),
        "far": (1930, 81, [(10, 145, 24), (72, 219, 31), (128, 138, 29),
                              (171, 170, 21), (226, 214, 26), (290, 225, 28), (328, 168, 22)]),
        "near_palette": ("65897d","92a592","537e78"),
        "far_palette": ("95aabc","bec8d2","7a92a9"),
        "rugged": 0.32,
        "park_skyline": True,
        "snow": None,
        "seed": 815,
    },
    "sierra-alta": {
        "near": (1260, 94, [(1, 180, 17), (47, 253, 21), (83, 180, 18), (131, 242, 22),
                              (172, 172, 16), (222, 279, 27), (268, 220, 19), (317, 302, 21)]),
        "far": (1820, 143, [(23, 415, 16), (55, 460, 15), (103, 329, 15),
                               (147, 455, 17), (194, 410, 15), (238, 497, 20),
                               (282, 450, 13), (337, 519, 18)]),
        "near_palette": ("75889a","c1c6c7","5f768c"),
        "far_palette": ("9aabc1","e0e8ec","8198b1"),
        "rugged": 1.0,
        "snow": (295, 430),
        "seed": 1643,
    },
    "port-aurora": {
        "near": (920, 0, [(3, 35, 18), (54, 46, 22), (122, 70, 21),
                           (164, 37, 17), (204, 65, 16), (278, 31, 16), (323, 33, 17)]),
        "far": (1770, 12, [(36, 110, 26), (86, 165, 21), (136, 108, 24),
                              (191, 87, 22), (265, 55, 18), (329, 94, 25)]),
        "near_palette": ("8596a2","a6afb4","738995"),
        "far_palette": ("98a8b5","b7b9ba","8f9fae"),
        "rugged": .20,
        "snow": None,
        "seed": 3211,
        "estuary": True,
    },
}


def lerp(a, b, t):
    return a + (b-a)*t


def srgb_linear(s):
    f = int(s, 16)/255
    return (f+.055)**2.4/(1.055**2.4) if f > .04045 else f/12.92


def color(s):
    return tuple(srgb_linear(s[i:i+2]) for i in (0, 2, 4))


def hmix(a, b, t):
    return tuple(lerp(x, y, t) for x, y in zip(a,b))


def angular_delta(a, b):
    return (a-b+math.pi)%TAU-math.pi


def hills(a, base, peaks, rugged, layer):
    accum = 0.
    strongest = 0.
    for azimuth, height, width in peaks:
        d = angular_delta(a, math.radians(azimuth))
        sigma = math.radians(width)
        ang = d / sigma
        if ang > 0.0:
            ang *= lerp(1.0,1.42,rugged)
        p = lerp(math.exp(-2.2*ang*ang), max(0.0,1.0-abs(ang))**.92, rugged)
        v = height*p
        strongest = max(strongest,v)
        accum += v
    wave = 6*math.cos(7*a+.45*layer)+7*math.sin(11*a+.9+layer)
    ridges = 6*math.sin(31*a+layer*.6)+5*math.cos(47*a+layer)
    cracks = math.sin(75*a+layer)*math.cos(43*a-.8)
    return base + .79*strongest + .21*accum + wave + rugged*(ridges + 11*cracks)


def mesh_colored(label, vertices, faces, shades, material):
    mesh = bpy.data.meshes.new(label + " В· geometry")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    shade = mesh.color_attributes.new(name="ScenicColors", type="FLOAT_COLOR", domain="POINT")
    for record, rgb in zip(shade.data, shades):
        record.color = (*rgb,1)
    mesh.color_attributes.active_color = shade
    ob = bpy.data.objects.new(label, mesh)
    bpy.context.collection.objects.link(ob)
    ob.data.materials.append(material)
    return ob


def original_park_ground():
    """Sample the original local DEM so the rising skirt blends into the park."""
    image=bpy.data.images.load(str(ASSETS/"apex-park-elevation.png"))
    image.colorspace_settings.name="Non-Color"
    width,height=image.size
    pixels=np.empty(width*height*4,dtype=np.float32)
    image.pixels.foreach_get(pixels)
    rgba=np.rint(pixels.reshape(height,width,4)*255.0)
    ground=-64.0+(rgba[:,:,0]*256.0+rgba[:,:,1])*(256.0/65535.0)
    bpy.data.images.remove(image)
    def sample(x,y):
        # Blender image pixels start bottom-left, and glTF's Z is Blender -Y.
        u=max(0.,min(width-1.0001,(x+1792.0)/8.0))
        v=max(0.,min(height-1.0001,(1792.0+y)/8.0))
        i,j=int(u),int(v)
        du,dv=u-i,v-j
        return float(lerp(lerp(ground[j,i],ground[j,i+1],du),
                          lerp(ground[j+1,i],ground[j+1,i+1],du),dv))
    return sample


def ridge(name, layer, radius, base, peaks, palette, settings, material, terrain=None):
    # Seven depth bands, subdivided to allow atmospheric facets rather than a flat card.
    slices = 192
    bands = [(0.70,-0.36),(0.80,0.12),(0.86,0.34),(0.92,0.61),(0.98,0.82),
             (1.05,1.0),(1.24,0.46)]
    alp = settings["snow"] is not None
    park_far = settings.get("park_skyline",False) and layer==1
    subdivisions = 3 if alp else 2 if park_far else 1
    if subdivisions > 1:
        # Keep a deeper cross-section in the alpine profile so the summits
        # can carry real buttresses and couloirs instead of triangular cards.
        bands = [(lerp(bands[i][0],bands[i+1][0],n/subdivisions),
                  lerp(bands[i][1],bands[i+1][1],n/subdivisions))
                 for i in range(len(bands)-1) for n in range(subdivisions)] + [bands[-1]]
    vertices, shades, faces = [], [], []
    mid, bright, dark = [color(x) for x in palette]
    for j in range(slices):
        a = j/slices*TAU
        offset = 1.0 + .045*math.sin(5*a+.6*layer)+.018*math.cos(13*a-.7)
        height = hills(a,base,peaks,settings["rugged"],layer)
        windswept = (.5+.5*math.sin(22*a + layer))**1.4
        if settings.get("estuary") and layer==0:
            # Leave genuine open-water channels between headlands. Part of
            # this decorative shore sits below sea level rather than blocking
            # the entire bay with one dark wall.
            channel = max(math.exp(-(angular_delta(a,math.radians(gap))/.19)**2)
                          for gap in (104,253))
            height = lerp(height,-19.0,channel)
        for b,(rad, elev) in enumerate(bands):
            zone = b/(len(bands)-1)
            phase = b/subdivisions
            r = radius * (rad*offset+.016*math.cos(a*17+2.7*phase))
            h = max(14,height)*elev + math.sin(a*20+.7*phase)*settings["rugged"]*(0 if b in [0,5] else 15)
            if settings.get("estuary") and layer==0:
                h = min(h, -5.+max(0.,height)*max(0.,elev))
            ravine = .5+.5*math.sin(33*a + zone*5.7 + 1.15*math.cos(a*11+zone))
            ribs = .5+.5*math.cos(49*a-zone*8.6+1.6*math.sin(a*17-zone*1.4))
            if alp:
                relief = max(0.,min(1.,zone*3.1)) * (.42+.58*math.sin(math.pi*zone)**2)
                h += relief*(15.*ribs - 57.*ravine**3)
                r += relief*(-23.*ribs + 37.*ravine**3)
                # The glacier shells already in the game rise to 230/365m.
                # Preserve their snow strips; this middle ridge is a saddle,
                # not another taller silhouette pasted in front of them.
                if layer==0:
                    h *= .52
            if park_far:
                mask=math.sin(math.pi*zone)**1.35
                h+=mask*(13.*ribs-27.*ravine**3)
                r+=mask*(-19.*ribs+25.*ravine**3)
            x,y=r*math.cos(a),r*math.sin(a)
            if terrain:
                # Buried leading/trailing skirts. The grassy ramp uses the
                # same world-space surface as the local DEM in the game.
                rise=(-.15,.015,.19,.48,.77,1.0,-.15)[b]
                ground=terrain(x,y)
                lift=rise*height*.46
                # Do not lay a new snow band over the sunny grass on the existing high hills.
                h=ground + min(lift, max(0.0,94.0-ground)*.74)
            vertices.append((x,y,h))
            tint = (.5+.5*math.sin(10*a+math.cos(a*3)*.65))*.45+windswept*.26
            base_shade = hmix(dark,mid,min(.95,tint + .10 + .37*zone))
            shade = hmix(base_shade,bright, (.13 + .63*tint) * min(1., zone*1.5))
            if settings["snow"]:
                cap = settings["snow"][layer]+ 23*math.sin(13*a)+19*math.cos(24*a+.6*phase) - 74*ravine**4
                snow = min(1,max(0,(h-cap)/65))
                windward=.5+.5*math.sin(48*a+2.0*phase+math.cos(a*11)*.55)
                bands_of_stone = .61 + .39*math.cos(17*a+2.8*phase)**2
                stone = hmix(dark,mid,.29+.63*ribs)
                shade = hmix(shade,stone,.34+.21*ravine)
                shade = hmix(shade,bright,snow*(.64+.35*windward)*bands_of_stone)
            if park_far:
                facet=.52+.28*math.sin(31*a-3.7*zone)+.20*ribs
                cold_face=hmix(dark,mid,.28+.60*facet)
                sunlight=hmix(mid,bright,.34+.61*facet)
                shade=hmix(cold_face,sunlight,.16+.55*ribs*(1.-.52*ravine))
                frost=max(0.,min(1.,(h-238.+17.*math.sin(13*a))/41.))
                shade=hmix(shade,bright,frost*(.33+.52*ravine))
                shade=hmix(shade,mid,(1.-max(0.,elev))*.45)
            shades.append(shade)
    size=len(bands)
    for j in range(slices):
        for b in range(size-1):
            a,c = j*size+b, ((j+1)%slices)*size+b
            faces += [(a,c,c+1),(a,c+1,a+1)] if (j+b)%2 else [(a,c,a+1),(a+1,c,c+1)]
    ob=mesh_colored(name,vertices,faces,shades,material)
    for face in ob.data.polygons:
        face.use_smooth=True
    return ob


def box(vertices, faces, shades, x, y, xw, yw, height, offset, c, rotation=0.0):
    n=len(vertices)
    ux,uy=math.cos(rotation),math.sin(rotation)
    vertices.extend([(x+sx*xw*ux-sy*yw*uy,y+sx*xw*uy+sy*yw*ux,h+offset)
                     for h in (0,height) for sx,sy in ((-1,-1),(1,-1),(1,1),(-1,1))])
    faces.extend(tuple(n+i for i in f) for f in [(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7),(4,5,6,7)])
    shades.extend([c]*8)


def harbor_town(material):
    # Broken low coastal town across the estuary. Tall silos form a separate
    # industrial cluster. No copy of gameplay cranes or horizon-wide city wall.
    vertices, faces, shades = [], [], []
    rng=np.random.default_rng(92)
    for azimuth, count, hband, radius in [(28,26,(17,53),805),(152,13,(18,43),795),
                                          (213,22,(21,69),778),(300,14,(15,42),816)]:
        for i in range(count):
            a=math.radians(azimuth +(i/(count-1)-.5)*29 + rng.uniform(-.45,.45))
            r=radius+rng.uniform(-43,46)
            h=rng.uniform(*hband)
            c=color(rng.choice(["637a8c","7e8d94","8e9799","718498","82929b"]))
            x,y=r*math.cos(a),r*math.sin(a)
            scale=rng.uniform(8,19)
            box(vertices,faces,shades,x,y,scale,scale*.62,h,2.,c)
            if i%7==3:
                box(vertices,faces,shades,x,y,scale*.32,scale*.26,h*.16,h+2.,hmix(c,color("9c9993"),.30))
    # A two-bay working bridge links the remote headland with the outer quays.
    # It is one high-contrast angular landmark among lower building shapes.
    angle=math.radians(257)
    r=800.
    x,y=r*math.cos(angle),r*math.sin(angle)
    tangent=angle+math.pi/2
    tx,ty=math.cos(tangent),math.sin(tangent)
    box(vertices,faces,shades,x,y,112.,5.6,4.2,21.,color("73818b"),tangent)
    for along in (-75.,-32.,32.,75.):
        x1,y1=x+tx*along,y+ty*along
        box(vertices,faces,shades,x1,y1,2.1,3.8,25.,0.,color("7c8991"),tangent)
    for along in (-43.,43.):
        x1,y1=x+tx*along,y+ty*along
        box(vertices,faces,shades,x1,y1,4.1,2.7,51.,0.,color("6a7c8b"),tangent)
        box(vertices,faces,shades,x1,y1,3.0,8.0,4.1,46.,color("83929b"),tangent)
    return mesh_colored("AcrossEstuaryTown",vertices,faces,shades,material)


def landscape(key,settings):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    material=bpy.data.materials.new("Baked atmospheric light / vertex color")
    material.use_nodes=True
    tree=material.node_tree
    bsdf=tree.nodes.get("Principled BSDF")
    attribute=tree.nodes.new("ShaderNodeVertexColor")
    attribute.layer_name="ScenicColors"
    tree.links.new(attribute.outputs["Color"],bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value=1
    near= ridge("NearLandscape",0,*settings["near"],settings["near_palette"],settings,material, original_park_ground() if key=="apex-park" else None)
    far= ridge("FarLandscape",1,*settings["far"],settings["far_palette"],settings,material)
    if key=="port-aurora":
        harbor_town(material)
    bpy.context.view_layer.objects.active=near
    near.select_set(True)
    bpy.context.scene.unit_settings.system="METRIC"
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(ART/key/(key+"-distant-horizon.blend")),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(ASSETS/(key+"-distant-horizon.glb")), export_format="GLB",
                              export_animations=False, export_vertex_color="ACTIVE",
                              export_extras=False)
    print("Skyline mesh polygons:",sum(len(o.data.polygons) for o in bpy.data.objects if o.type=="MESH"))


if __name__=="__main__":
    key=sys.argv[sys.argv.index("--")+1]
    settings=SCENERY[key]
    landscape(key,settings)
