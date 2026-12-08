"""Author layered, low-cost scenic horizons and directionally unique cloud atlases.
Run from any directory with Blender: blender -b --python tools/godot-assets/circuit_horizons.py -- apex-park
Inputs are original authored silhouettes and weather profiles. No course meshes edited.
"""
import math
from pathlib import Path
import struct
import sys
import zlib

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
        "snow": None,
        "seed": 815,
        "cloud": [(8, (1250, 2700), (235, 460), (155, 310), 0.67, 1.0),
                  (4, (1000, 1800), (350, 540), (170, 245), .79, .96),
                  (8, (2400, 4150), (270, 460), (170, 265), 0.32, .62)],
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
        "cloud": [(8, (2300, 4400), (610, 1000), (230, 400), 0.24, .93),
                  (6, (1200, 2300), (410, 670), (150, 270), 0.40, .78),
                  (6, (2000, 3800), (160, 340), (220, 350), 0.22, .45)],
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
        "cloud": [(9, (2800, 5200), (130, 295), (330, 590), 0.27, .86),
                  (4, (1450, 2450), (275, 465), (235, 380), 0.38, .82),
                  (3, (1750, 2750), (565, 770), (260, 440), 0.23, .62)],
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
    mesh = bpy.data.meshes.new(label + " · geometry")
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
    if alp:
        # Keep a deeper cross-section in the alpine profile so the summits
        # can carry real buttresses and couloirs instead of triangular cards.
        bands = [(lerp(bands[i][0],bands[i+1][0],n/3.),
                  lerp(bands[i][1],bands[i+1][1],n/3.))
                 for i in range(len(bands)-1) for n in range(3)] + [bands[-1]]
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
            phase = b if not alp else b/3.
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


def png(path, array):
    height,width,channels=array.shape
    assert channels == 3
    def chunk(tag, data):
        return struct.pack(">I",len(data))+tag+data+struct.pack(">I",zlib.crc32(tag+data))
    rows=b"".join(b"\0"+row.tobytes() for row in array)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" +
        chunk(b"IHDR",struct.pack(">IIBBBBB",width,height,8,2,0,0,0)) +
        chunk(b"IDAT",zlib.compress(rows,9))+chunk(b"IEND",b""))


def cloud_map(key, config):
    # Match the existing real sky projection and its normalized RG matte/light mask.
    width,height=1536,768
    x=np.arange(width,dtype=np.float32)[None,:]
    y=np.arange(height//2,dtype=np.float32)[:,None]
    azimuth=(x+.5)/width*TAU
    elevation=(.5-(y+.5)/height)*np.pi
    horiz=np.cos(elevation)
    dy=np.sin(elevation)
    edge_noise=.030*np.sin(azimuth*135+elevation*107)+.036*np.sin(azimuth*57-elevation*85)
    edge_noise+=.017*np.cos(azimuth*221+elevation*159)+.009*np.sin(azimuth*347-elevation*229)
    rng=np.random.default_rng(config["seed"])
    mask=np.zeros((height//2,width),dtype=np.float32)
    weights=np.zeros_like(mask)
    clouds=[]
    for count, dist, alt, spread, profile, opacity in config["cloud"]:
        spin=rng.uniform(0,TAU)
        for i in range(count):
            angle=spin+i/count*TAU+rng.uniform(-.19,.19)
            clouds.append((rng.uniform(*dist),angle,rng.uniform(*alt),rng.uniform(*spread),
                           profile*rng.uniform(.72,1.28),opacity))
    sun_angle={"apex-park":.63,"sierra-alta":3.35,"port-aurora":.98}[key]
    for dist,angle,alt,spread,profile,opacity in sorted(clouds,reverse=True):
        relative=azimuth-angle
        ray_x=horiz*np.sin(relative)
        ray_z=horiz*np.cos(relative)
        columns=np.flatnonzero(np.cos(relative[0]) > .64)
        ray_x,ray_z=ray_x[:,columns],ray_z[:,columns]
        noise=edge_noise[:,columns]
        sun_x,sun_z=np.sin(sun_angle-angle),-np.cos(sun_angle-angle)
        puffs=[]
        for i in range(13):
            along=rng.uniform(-1.28,1.28)
            size=rng.uniform(.23,.48)*spread
            yy=alt+(1.0-abs(along))*spread*.37*profile+rng.uniform(-.26,.28)*spread*profile
            puffs.append((dist+rng.uniform(-.63,.65)*spread,along*spread,yy,size))
        puffs += [(dist+4,0,alt-spread*.13*profile,spread*.62),
                  (dist-8,-spread*.30,alt+spread*.21*profile,spread*.46)]
        for dz0,dx0,dy0,size in sorted(puffs,reverse=True):
            rx,ry,rz=size*(1.94-.24*profile),size*.80*profile,size*1.35
            dx,sy,dz=ray_x/rx,dy/ry,ray_z/rz
            aa=dx*dx+sy*sy+dz*dz
            bb=dx*dx0/rx+sy*dy0/ry+dz*dz0/rz
            cc=(dx0/rx)**2+(dy0/ry)**2+(dz0/rz)**2
            inside=1.-cc+bb*bb/aa + noise*(1.2 if profile>.55 else 1.85)
            coverage=np.clip((inside+.04)*2.12,0,1)*(bb>0)
            alpha=coverage*coverage*(3.-2.*coverage)*opacity
            t=(bb-np.sqrt(np.maximum(0,aa*inside)))/aa
            nx,ny,nz=dx*t-dx0/rx,sy*t-dy0/ry,dz*t-dz0/rz
            light=np.clip(.53+nx*sun_x*.20+ny*.33+nz*sun_z*.15+noise*.24,0,1)
            weights[:,columns]=weights[:,columns]*(1-alpha)+light*alpha
            mask[:,columns]=mask[:,columns]*(1-alpha)+alpha
    # High thread clouds are angular brush strokes, not more copies of the
    # ellipsoid clouds. They also carry the separate wind direction of each venue.
    streaks = {
        "apex-park": (4, .26, .030, .42, .20),
        "sierra-alta": (6, .39, .027, .58, -.35),
        "port-aurora": (4, .18, .046, .74, .10),
    }
    count,altitude,thickness,density,tilt=streaks[key]
    spin=rng.uniform(0,TAU)
    for n in range(count):
        anchor=spin+TAU*n/count
        delta=(azimuth-anchor+np.pi)%TAU-np.pi
        length=rng.uniform(.34,.68)
        mid=altitude+rng.uniform(-.050,.091)+tilt*delta*.24+.026*np.sin(delta*3.0+n)
        shear=np.sin(delta*10+elevation*138+n)*.007+edge_noise*.084
        stroke=np.exp(-((elevation-mid+shear)/thickness)**2-(delta/length)**4)
        feather=.38+.62*np.clip(.55 + .31*np.sin(delta*25.+elevation*180.+n) + edge_noise*7.,0,1)
        alpha=stroke*feather*density
        weights=weights*(1-alpha)+alpha*.83
        mask=mask*(1-alpha)+alpha
    rgb=np.zeros((height,width,3),dtype=np.uint8)
    rgb[:height//2,:,0]=(np.clip(mask,0,1)*255).astype(np.uint8)
    rgb[:height//2,:,1]=(np.clip(weights/np.maximum(mask,.001),0,1)*255).astype(np.uint8)
    png(ASSETS/(key+"-scenic-clouds.png"),rgb)


if __name__=="__main__":
    key=sys.argv[sys.argv.index("--")+1]
    settings=SCENERY[key]
    landscape(key,settings)
    cloud_map(key,settings)
