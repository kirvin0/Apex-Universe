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
        "near": (1340, 21, [(4, 49, 18), (34, 76, 22), (66, 43, 16),
                             (101, 69, 19), (139, 38, 15), (172, 82, 23),
                             (208, 46, 18), (242, 71, 20), (276, 37, 16),
                             (311, 87, 22), (344, 54, 17)]),
        "middle": (1810, 23, [(1, 38, 19), (28, 61, 16), (59, 81, 19),
                              (91, 47, 15), (122, 68, 20), (153, 94, 18),
                              (188, 52, 16), (218, 77, 20), (251, 43, 15),
                              (279, 91, 18), (311, 63, 17), (344, 42, 16)]),
        "near_palette": ("557663","91a17d","3f6453"),
        "middle_palette": ("526e60","87977d","40594e"),
        "rugged": 0.25,
        "middle_rugged": 0.46,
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
    # A full-depth radial skirt keeps the horizon continuous during free look.
    # Apex Park uses finer angular sampling for three distinct scenic planes.
    slices = 288 if settings.get("park_skyline") else 192
    bands = [(0.70,-0.36),(0.80,0.12),(0.86,0.34),(0.92,0.61),(0.98,0.82),
             (1.05,1.0),(1.24,0.46)]
    alp = settings["snow"] is not None
    park_mid = settings.get("park_skyline",False) and layer==1
    park_far = settings.get("park_skyline",False) and layer==2
    shape_rugged = settings.get("far_rugged",settings["rugged"]) if park_far else settings.get("middle_rugged",settings["rugged"]) if park_mid else settings["rugged"]
    subdivisions = 3 if alp else 4 if park_far else 2 if park_mid else 1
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
        height = hills(a,base,peaks,shape_rugged,layer)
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
            h = max(14,height)*elev + math.sin(a*20+.7*phase)*shape_rugged*(0 if b in [0,5] else 15)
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
                # Cut real angular buttresses into the tall skyline. The
                # cross-section follows several offset ridgelines, rather
                # than turning each summit into a smooth radial cone.
                mask=math.sin(math.pi*zone)**1.15
                h+=mask*(52.*ribs-88.*ravine**3)
                r+=mask*(-48.*ribs+69.*ravine**3)
            elif park_mid:
                mask=math.sin(math.pi*zone)**1.2
                h+=mask*(7.*ribs-11.*ravine**3)
                r+=mask*(-10.*ribs+13.*ravine**3)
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
                frost=max(0.,min(1.,(h-316.+17.*math.sin(13*a))/48.))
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
        face.use_smooth=not settings.get("park_skyline",False)
    return ob


def conifer_horizon(terrain, settings, material):
    """Forest rims and slope groves soften the park's distant green hills."""
    rng=np.random.default_rng(settings["seed"]+7741)
    vertices, faces, shades = [], [], []
    ground_palette=[color(s) for s in ("315744","3e684c","4c7354","587b59","354f48","688467")]
    trunk_palette=[color(s) for s in ("594c38","69553b","4e4938")]
    near_radius, near_base, near_peaks = settings["near"]

    def append_tree(x,y,z0,height,distant=False):
        spread=height*rng.uniform(.18,.25) if distant else height*rng.uniform(.17,.24)
        sides=int(rng.integers(5,7) if distant else rng.integers(5,8))
        rotation=rng.uniform(0.0,TAU)
        foliage=ground_palette[int(rng.integers(0,len(ground_palette)))]
        trunk=trunk_palette[int(rng.integers(0,len(trunk_palette)))]

        # Short, faceted trunks disappear naturally inside the crowns.
        trunk_radius=height*.018
        trunk_height=height*.21
        lower=[]
        upper=[]
        trunk_sides=5
        for side in range(trunk_sides):
            a=rotation+side/trunk_sides*TAU
            lower.append(len(vertices))
            vertices.append((x+trunk_radius*math.cos(a),y+trunk_radius*math.sin(a),z0))
            shades.append(trunk)
            upper.append(len(vertices))
            vertices.append((x+trunk_radius*.72*math.cos(a),y+trunk_radius*.72*math.sin(a),z0+trunk_height))
            shades.append(hmix(trunk,foliage,.16))
        for side in range(trunk_sides):
            nxt=(side+1)%trunk_sides
            faces.extend([(lower[side],lower[nxt],upper[side]),
                          (lower[nxt],upper[nxt],upper[side])])

        tiers=int(rng.integers(2,4) if distant else rng.integers(3,5))
        for tier in range(tiers):
            start=height*(.10+tier*.17)
            tip=min(height,start+height*rng.uniform(.35,.43))
            tier_radius=spread*(1.0-tier*.19)*rng.uniform(.91,1.08)
            ring=[]
            for side in range(sides):
                a=rotation+side/sides*TAU
                ring.append(len(vertices))
                vertices.append((x+tier_radius*math.cos(a),y+tier_radius*math.sin(a),z0+start))
                tint=float(rng.uniform(.0,.18))
                shades.append(hmix(foliage,color("7b9270"),tint))
            apex=len(vertices)
            vertices.append((x+rng.uniform(-.025,.025)*spread,
                             y+rng.uniform(-.025,.025)*spread,z0+tip))
            shades.append(hmix(foliage,color("92a17b"),.16))
            for side in range(sides):
                faces.append((ring[side],ring[(side+1)%sides],apex))

    clusters=24
    for row in range(2):
        row_phase=rng.uniform(-.4,.4)*TAU/clusters + row*.5*TAU/clusters
        for cluster in range(clusters):
            center=(cluster+rng.uniform(-.28,.28))*TAU/clusters+row_phase
            width=rng.uniform(.045,.075)
            count=int(rng.integers(10,17) if row==0 else rng.integers(5,10))
            for _ in range(count):
                angle=(center+rng.normal(0,width))%TAU
                radius=near_radius*(.83+row*.07)+rng.uniform(-23.0,23.0)
                x,y=radius*math.cos(angle),radius*math.sin(angle)
                ground=terrain(x,y)
                profile=hills(angle,near_base,near_peaks,settings["rugged"],0)
                lift=min(max(0.0,profile)*.46,max(0.0,94.0-ground)*.74)
                radial=radius/near_radius
                if radial < 1.05:
                    ridge_factor=min(1.0,max(.25,(radial-.73)/.32))
                else:
                    ridge_factor=max(0.0,1.0-(radial-1.05)/.20)
                z0=ground+lift*ridge_factor*.88
                height=float(rng.uniform(22.0,38.0))
                if rng.random()<.07:
                    height+=rng.uniform(5.0,11.0)
                append_tree(x,y,z0,height)

    # The middle ridge is still green in the source terrain, but reads as an
    # empty silhouette from the circuit. Add staggered conifer groves directly
    # to its sampled mesh surface while leaving each crest visible above them.
    middle=bpy.data.objects.get("ForestFoothills")
    if middle is not None:
        mesh=middle.data
        slices=288
        bands=len(mesh.vertices)//slices
        middle_radius=settings["middle"][0]

        def middle_surface_height(angle,radius):
            slice_position=(angle%TAU)/TAU*slices
            index=math.floor(slice_position)
            blend=slice_position-index
            next_index=(index+1)%slices
            section=[]
            for band in range(bands):
                a=mesh.vertices[index*bands+band].co
                b=mesh.vertices[next_index*bands+band].co
                x=a.x+(b.x-a.x)*blend
                y=a.y+(b.y-a.y)*blend
                z=a.z+(b.z-a.z)*blend
                section.append((math.hypot(x,y),z))
            for first,second in zip(section,section[1:]):
                if radius <= second[0]:
                    amount=max(0.0,min(1.0,(radius-first[0])/max(1e-6,second[0]-first[0])))
                    return lerp(first[1],second[1],amount)+.12
            return section[-1][1]+.12

        hill_clusters=36
        for row,radial_factor in enumerate((.78,.85,.92,.99)):
            row_phase=rng.uniform(-.4,.4)*TAU/hill_clusters + row*.5*TAU/hill_clusters
            for cluster in range(hill_clusters):
                center=(cluster+rng.uniform(-.28,.28))*TAU/hill_clusters+row_phase
                width=rng.uniform(.045,.075)
                count=int(rng.integers(12,20))
                for _ in range(count):
                    angle=(center+rng.normal(0,width))%TAU
                    radius=middle_radius*radial_factor+rng.uniform(-39.0,39.0)
                    x,y=radius*math.cos(angle),radius*math.sin(angle)
                    z0=middle_surface_height(angle,radius)
                    height=float(rng.uniform(17.0,29.0))
                    if rng.random()<.055:
                        height+=rng.uniform(4.0,8.0)
                    append_tree(x,y,z0,height,True)
    if not faces:
        return None
    return mesh_colored("DistantConiferBelt",vertices,faces,shades,material)


def mountain_horizon(settings, material):
    """Eight individually sculpted, overlapping ridges encircle the venue."""
    rng=np.random.default_rng(settings["seed"]+12091)
    vertices, faces, shades = [], [], []
    low, middle, high = [color(s) for s in ("425966","718492","a4b2b7")]
    radius=2300.0
    segments=8
    nx,ny=67,31
    width=2200.0
    half_width=width*.5
    half_depth=350.0
    for segment in range(segments):
        angle=(segment+rng.uniform(-.055,.055))*TAU/segments
        center_radius=radius+rng.uniform(-35.0,35.0)
        radial=np.array([math.cos(angle),math.sin(angle)])
        tangent=np.array([-math.sin(angle),math.cos(angle)])
        base=float(rng.uniform(24.0,37.0))
        peak_count=int(rng.integers(3,6))
        centers=np.sort(rng.uniform(-half_width*.82,half_width*.82,peak_count))
        summits=[(float(center),float(rng.uniform(265.0,405.0)),
                  float(rng.uniform(145.0,285.0))) for center in centers]
        if segment in (1,4,6):
            target=int(rng.integers(0,len(summits)))
            c,h,w=summits[target]
            summits[target]=(c,h+float(rng.uniform(55.0,95.0)),w*1.12)
        crown_shift=float(rng.uniform(-45.0,45.0))
        snowline=float(rng.uniform(382.0,416.0))
        first=len(vertices)
        for j in range(ny):
            depth=lerp(-half_depth,half_depth,j/(ny-1))
            for i in range(nx):
                along=lerp(-half_width,half_width,i/(nx-1))
                edge=max(0.0,math.sin(math.pi*i/(nx-1)))**.38
                spine=max((height*math.exp(-((along-center)/spread)**2)
                           for center,height,spread in summits),default=0.0)
                spine=edge*(57.0+spine)
                warp=34.0*math.sin(along*.008+segment*.73)+18.0*math.sin(along*.019-segment*.41)
                delta=depth-(crown_shift+warp)
                scale=158.0 if delta<0.0 else 218.0
                crest=math.exp(-abs(delta/scale)**1.36)
                back_ridge=.20*math.exp(-((delta-218.0-24.0*math.sin(along*.012+segment)) / 112.0)**2)
                spur=.13*math.exp(-((delta+176.0-30.0*math.cos(along*.014-segment)) / 92.0)**2)
                run=abs(delta)
                flow=along*.018+math.copysign(run*.031,delta)+.8*math.sin(along*.035+segment*.91)
                gully=(.5+.5*math.cos(flow))**5
                rib=(.5+.5*math.sin(flow+.71+segment*.17))**2.5
                sidewall=(1.0-math.exp(-run/36.0))*math.exp(-run/255.0)
                relief=edge*sidewall*(24.0*rib-33.0*gully)
                crest_cut=edge*math.exp(-(delta/52.0)**2)*(8.0*math.sin(along*.047+segment)+5.0*math.cos(along*.083-segment*.4))
                height=base+spine*(crest+back_ridge+spur)+relief+crest_cut
                wx=center_radius*radial[0]+along*tangent[0]+depth*radial[0]
                wy=center_radius*radial[1]+along*tangent[1]+depth*radial[1]
                vertices.append((float(wx),float(wy),height))
                facet=.5+.28*math.sin(along*.013+segment*1.7)+.22*rib
                shade=hmix(low,middle,.20+.67*facet)
                shade=hmix(shade,high,max(0.0,min(.72,(height-322.0)/156.0))*(.30+.55*rib))
                shade=hmix(shade,low,gully*.18)
                snow=max(0.0,min(1.0,(height-snowline)/42.0))*(.56+.42*rib)
                shade=hmix(shade,color("d3dedf"),snow)
                shades.append(shade)
        for j in range(ny-1):
            for i in range(nx-1):
                a=first+j*nx+i
                b=a+nx
                faces.extend([(a,b,b+1),(a,b+1,a+1)] if (i+j+segment)%2 else
                             [(a,b,a+1),(a+1,b,b+1)])
    return mesh_colored("FarMountainMassifs",vertices,faces,shades,material)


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
    ground=original_park_ground() if key=="apex-park" else None
    near=ridge("NearLandscape",0,*settings["near"],settings["near_palette"],settings,material,ground)
    if "middle" in settings:
        ridge("ForestFoothills",1,*settings["middle"],settings["middle_palette"],settings,material)
        far_layer=2
    else:
        far_layer=1
    if key=="apex-park":
        mountain_horizon(settings,material)
    else:
        ridge("FarLandscape",far_layer,*settings["far"],settings["far_palette"],settings,material)
    if ground is not None:
        conifer_horizon(ground,settings,material)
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
