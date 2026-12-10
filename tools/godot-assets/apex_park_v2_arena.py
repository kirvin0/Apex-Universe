"""Author the Arena's production modules (metres, existing placement pivots).
blender -b --python tools/godot-assets/apex_park_v2_arena.py
Keep editable per-part Blender meshes; GLB exports one painted surface per module.
"""
from pathlib import Path
import math
import random
import sys

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import apex_park_venue as kit
from apex_park_venue import box, beam, solid, label, module, finish, xyz, rgb

ROOT = Path(__file__).resolve().parents[2]
BLEND = ROOT / "art/tracks/apex-park/apex-park-v2-arena.blend"
EXPORT = ROOT / "games/apex-grand-prix-godot/assets/tracks/apex-park-v2-arena.glb"

INK = "242733"
SLATE = "46515b"
ALLOY = "828b91"
ASH = "a39b90"
PLASTER = "d1c9bb"
PEARL = "e9e9df"
WHITE = "ffffff"
RED = "b11b34"
CORAL = "db3e4d"
GLASS = "385b69"
LIGHT_GLASS = "7195a1"
SKY = "9cafaf"

FACES = [(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]


# Author sheets in memory; PNG pixels are packed into the editable .blend and
# embedded in the GLB by glTF. White default region keeps existing colour paint.
ATLAS_CELLS = {
    "neutral": (0,0), "roof": (1,0), "glass": (2,0), "metal": (3,0),
    "concrete": (0,1), "shutter": (1,1), "screen": (2,1), "fascia": (3,1),
    "lamp": (0,2),
}
ATLAS_RES = 768
ATLAS_CELL = ATLAS_RES//4

def make_atlas():
    rng = np.random.default_rng(293100)
    side = ATLAS_CELL
    v,u = np.mgrid[0:side,0:side].astype(np.float32)/(side-1)
    noise = rng.normal(0.0,1.0,(side,side)).astype(np.float32)
    rgb = np.ones((ATLAS_RES,ATLAS_RES,4),dtype=np.float32)
    rough = rgb.copy()
    emission = np.zeros_like(rgb)
    emission[:,:,3] = 1.
    for name,(cx,cy) in ATLAS_CELLS.items():
        color = np.ones((side,side,3),dtype=np.float32)
        value = np.full((side,side),.76,dtype=np.float32)
        if name == "roof":
            rib = np.mod(u*9, 1.)
            seam = np.exp(-((rib-.058)/.041)**2)
            ridge = np.exp(-((rib-.114)/.040)**2)
            grain = .012*noise + .022*np.sin(u*math.pi*51 + v*.86)
            base = .73+.091*np.cos(2*math.pi*rib)+grain-.21*seam+.065*ridge
            color = base[:,:,None] * np.array([.94,.90,.83])
            value = .71+.17*seam-.054*ridge
        if name == "glass":
            reflect = np.clip((v-.05)*1.31,0,1)
            diagonal = np.exp(-((v-.52-u*.28)/.142)**2)
            cloud = np.sin(u*math.pi*2.7+.51)*np.sin(v*math.pi*3.1)
            interior = np.clip(1.-v*4.,0,1)
            tint = .48 + .27*reflect + .16*diagonal + .061*cloud + .073*interior
            color = tint[:,:,None] * np.array([.76,.94,1.08])
            value = .36-.12*reflect + .033*interior
        if name == "metal":
            grain = .82+.038*np.cos(u*2*math.pi*27)+.013*noise
            rolled = .060*np.sin(v*math.pi*.92)
            speck = np.clip(-noise-.42,0,2)*.027
            color = (grain + rolled - speck)[:,:,None] * np.array([.89,.95,1.0])
            value = .62+.06*np.sin(v*2*math.pi)+speck
        if name == "concrete":
            macro = np.sin(u*math.pi*7)*np.sin(v*math.pi*5)*.045
            pores = np.clip(-noise-1.08,0,2)*.071
            runoff = .12*(1-v)*np.sin(u*math.pi*9+.9)**8
            smooth = .88+.023*noise+macro-pores-runoff
            color = smooth[:,:,None] * np.array([.96,.944,.906])
            value = .87+.023*noise+runoff*.30
        if name == "shutter":
            phase = np.mod(v*12,1)
            seam = np.exp(-((phase-.12)/.053)**2)
            top = np.exp(-((phase-.31)/.089)**2)
            dirt = .075*np.clip((.27-v)*4.,0,1)*(1.+np.sin(u*45.)*.45)
            color = (.72+.10*np.sin(phase*math.pi)+.01*noise-.24*seam+.062*top-dirt)[:,:,None] * np.array([.91,.956,.99])
            value = .70+.18*seam-.07*top
        if name == "screen":
            lines = .89+.045*np.cos(v*2*math.pi*47)*np.cos(u*2*math.pi*57)
            color = lines[:,:,None]*np.ones(3)
            value = .53
        if name == "lamp":
            value = .38
        if name == "fascia":
            grid = .88+.02*np.sin(u*2*math.pi*17)+.023*np.cos(v*2*math.pi*13)+noise*.01
            color = grid[:,:,None] * np.array([.97,.985,1.])
            value = .56
        ys = slice(cy*side,(cy+1)*side)
        xs = slice(cx*side,(cx+1)*side)
        rgb[ys,xs,:3] = np.clip(color,0,1)
        rough[ys,xs,:3] = np.clip(value,0,1) if isinstance(value,float) else np.clip(value,0,1)[:,:,None]
        if name == "lamp":
            ell = np.clip(1.-((u-.5)*1.78)**2-((v-.5)*1.92)**2,0,1)
            emission[ys,xs,:3] = (ell*.39)[:,:,None] * np.array([1.,.66,.35])
    return (rgba_image("Arena architectural albedo",rgb),rgba_image("Arena roughness",rough,True),
            rgba_image("Arena light masks",emission))


def rgba_image(name, rgba, linear=False):
    image = bpy.data.images.new(name,width=ATLAS_RES,height=ATLAS_RES,alpha=False)
    if linear:
        image.colorspace_settings.name = "Non-Color"
    image.pixels.foreach_set(np.ascontiguousarray(rgba).ravel())
    image.file_format = "PNG"
    image.pack()
    return image


def surface_type(name):
    key = name.lower()
    if "warm protected lamp" in key or "white runway tube" in key:
        return "lamp"
    if "soffit" in key:
        return "roof"
    if any(v in key for v in ("glass","glazing","panorama","reflect","northlight")):
        return "glass"
    if "equipment shutter" in key:
        return "shutter"
    if "display" in key:
        return "screen"
    if any(v in key for v in ("concrete","ledges","foundation","casting ledge","riser","plinth","stone")):
        return "concrete"
    if any(v in key for v in ("fascia","enamel","livery","timing beam")):
        return "fascia"
    if any(v in key for v in ("metal","aluminium","cladding","shell","ribbed")) and "seat" not in key:
        return "metal"
    return "neutral"


def author_uv(part):
    mesh = part.data
    uv = mesh.uv_layers.new(name="APEX_ArenaAtlas") if not mesh.uv_layers else mesh.uv_layers.active
    if len(mesh.vertices)==0:
        return
    cx,cy = ATLAS_CELLS[surface_type(part.name)]
    lo = [min(v.co[k] for v in mesh.vertices) for k in range(3)]
    hi = [max(v.co[k] for v in mesh.vertices) for k in range(3)]
    for face in mesh.polygons:
        # Box and shell faces read as coherent panels; bevels occupy their own short edge.
        ax = max(range(3),key=lambda k: abs(face.normal[k]))
        h0,h1 = ((1,2),(0,2),(1,0))[ax]
        for j in face.loop_indices:
            p = mesh.vertices[mesh.loops[j].vertex_index].co
            u = (p[h0]-lo[h0])/max(.001,hi[h0]-lo[h0])
            v = (p[h1]-lo[h1])/max(.001,hi[h1]-lo[h1])
            uv.data[j].uv = ((cx+.066+u*.868)*.25,(cy+.066+v*.868)*.25)


def roof_strip(name, profile, half_span, thickness, top, fascia):
    """Folded standing-seam roof, sculpted nose and real metal underside."""
    for (x, y), (x2, y2) in zip(profile, profile[1:]):
        p = [(x,y,-half_span),(x2,y2,-half_span),(x2,y2,half_span),(x,y,half_span)]
        solid(name, p + [(a,b-thickness,c) for a,b,c in p], FACES, top)
    x, y = profile[0]
    box("Folded rim and gutter", (x+.025,y-thickness*.45,0),
        (.22,thickness*1.17,half_span*2), fascia, .025)


def painted_people(people):
    bones, faces, shades = [], [], []
    def add(vertices, polygons, color):
        i = len(bones)
        bones.extend(xyz(p) for p in vertices)
        faces.extend(tuple(i+j for j in p) for p in polygons)
        shades.extend(rgb(color)*len(p) for p in polygons)
    for (x,y,z,lean,height,w,jacket,skin) in people:
        # Rounded shoulders, forward lap/thigh and a tapered neck create a
        # human silhouette even when individuals are a few pixels tall.
        body=[]
        for yy,ww,dd,xx in ((.04,.72,.72,0),(.34,1.,1.,lean)):
            for a,b in ((-1,-.45),(-.57,-1),(.55,-1),(1,-.45),(.66,1),(-.66,1)):
                body.append((x+b*height*.112*dd+xx,y+yy*height,z+a*w*.5*ww))
        trunk = [tuple(reversed(range(6)))]+[tuple(range(6,12))]
        trunk += [(i,(i+1)%6,(i+1)%6+6,i+6) for i in range(6)]
        add(body,trunk,jacket)
        hx, hy = x+lean+.017, y+.55*height
        ring = [(hx+math.cos(i*math.tau/6)*.076,hy,z+math.sin(i*math.tau/6)*.076) for i in range(6)]
        head = ring+[(hx+.007,hy+.101,z),(hx+.003,hy-.087,z)]
        add(head,[(i,(i+1)%6,6) for i in range(6)]+[(7,(i+1)%6,i) for i in range(6)],skin)
    if not bones:
        return
    mesh = bpy.data.meshes.new("Faceted spectator silhouettes")
    mesh.from_pydata(bones,[],faces)
    mesh.update()
    shape = bpy.data.objects.new(mesh.name,mesh)
    finish(shape,mesh.name,INK)
    flat = [v for color in shades for v in color]
    shape.data.color_attributes.active_color.data.foreach_set("color",flat)


def seat_shells(seats):
    # A single indexed shell: the bucket, hip wings and curved backrest
    # are continuous. Retain the old width, seat pitch and top clearance.
    vertices, faces, shades = [], [], []
    profile = [(-.30,.025),(.14,.025),(.14,.425),(.056,.425),
               (.022,.162),(-.285,.122)]
    for x, y, z, tint in seats:
        start = len(vertices)
        for side in (-1, 1):
            for i,(dx,dy) in enumerate(profile):
                half_width = (.211,.208,.169,.188,.196,.214)[i]
                vertices.append(xyz((x+dx,y+dy,z+side*half_width)))
        shell = [(5,4,3,2,1,0),(6,7,8,9,10,11)]
        shell += [(i,(i+1)%6,(i+1)%6+6,i+6) for i in range(6)]
        for i, face in enumerate(shell):
            faces.append(tuple(start+j for j in face))
            shade = rgb(tint)
            scale = (.79,.83,.62,.78,.88,1.14,1.06,1.01)[i]
            shades.extend((*[min(1.0, c*scale) for c in shade[:3]],1.0) for _ in face)
    if not vertices:
        return
    mesh=bpy.data.meshes.new("Moulded grandstand seat shells")
    mesh.from_pydata(vertices,[],faces)
    mesh.update()
    shape=bpy.data.objects.new(mesh.name,mesh)
    finish(shape,mesh.name,INK)
    shape.data.color_attributes.active_color.data.foreach_set("color",[v for col in shades for v in col])


def seating(name, club, aisle, detail):
    module(name)
    span = 6.0
    rows = 12 if club else 8
    back_x = .72 + (rows-1)*.92
    top = .74+(rows-1)*.54
    rng = random.Random(7731 if club else 3992)
    box("Terrace concrete raft", (back_x*.50,.07,0),
        (back_x+1.5,1.54,11.99), SLATE, .10)
    if detail:
        shells = []
        people = []
        for i in range(rows):
            x, y = .72+i*.92, .74+i*.54
            box("Casting ledge", (x,y-.23,0), (.924,.47,12), PLASTER)
            box("Revealed concrete riser", (x-.475,y-.112,0), (.045,.32,11.96), ASH)
            for k in range(19):
                z = (k-9)*.615
                if aisle and abs(z) < 1.46:
                    continue
                bright = (i in [1,2,3,8,9] if club else i in [3,4,5])
                tint = rng.choice((RED,CORAL,RED,"80152d") if bright else ("2c3546","3e4a5b","50586a"))
                shells.append((x,y,z,tint))
                occupancy = (.65 if i < 4 else .40) if club else (.45 if i<3 else .25)
                if rng.random() < occupancy:
                    jacket = rng.choice(("d58448","5b7189","ddb26a","d6c6b0","446869","b92e4a","343d51"))
                    people.append((x-.14,y+.16,z+rng.uniform(-.041,.041),rng.uniform(-.09,.075),
                                   rng.uniform(.72,.93),rng.uniform(.26,.35),jacket,
                                   rng.choice(("8e604b","c49b78","c68c6e","4c3a36"))))
            if aisle:
                box("Visible half step", (x-.245,y-.11,0),(.46,.20,2.52), ASH)
                box("Step nosing", (x-.484,y+.014,0),(.025,.038,2.46), PEARL)
        seat_shells(shells)
        if people:
            painted_people(people)
        for z in (-4.2,-2.8,0,2.8,4.2):
            box("Perimeter railing upright",(-.027,1.20,z),(.085,1.03,.095),ALLOY)
    else:
        for i in range(rows):
            x, y = .72+i*.92, .74+i*.54
            box("Simplified bleacher tier",(x,y-.15,0),(.92,.44,12),ASH)
            tint = RED if i in (1,2,3,8,9) else SLATE
            if aisle:
                for z in (-3.72,3.72):
                    box("Far seat rows",(x,y+.19,z),(.56,.39,4.44),tint)
            else:
                box("Far seat rows",(x,y+.19,0),(.56,.39,11.61),tint)
    box("Chamfered graphite fascia shell",(.075,.83,0),(.26,.64,11.98),"353E4B",.055)
    box("Continuous red front pinstripe",(-.075,.64,0),(.045,.084,11.92),RED)
    box("Drawn brushed-metal cap",(-.047,1.034,0),(.058,.071,11.92),"BAC6C7",.014)
    for z in (-4.65,-1.55,1.55,4.65):
        box("Glazed graphite fascia cassette",(-.058,.84,z),(.026,.26,2.52),
            "424E5D" if club else "687578",.008)
    if detail:
        for z in (-5.58,-3.12,0,3.12,5.58):
            box("Folded vertical cladding joint",(-.068,.85,z),(.021,.255,.045),ALLOY)
    if aisle:
        box("Tiger amber access lintel",(-.079,.91,0),(.019,.142,1.28),"BC975E",.008)
        for z in (-.43,-.22,0,.22,.43):
            beam("Exit lintel staggered marking",(-.092,.87,z),(-.092,.957,z+.058),.016,.056,INK)
    box("Front safety rail",(-.034,1.49,0),(.102,.07,11.98),ALLOY)
    box("Back concourse", (back_x+.85,top-.10,0),(1.72,.24,11.99),SLATE)
    box("Concourse guard", (back_x+1.7,top+.59,0),(.13,1.22,11.95),INK)
    if aisle and detail:
        for z in (-1.37,1.37):
            beam("Stepped stair balustrade",(.14,1.40,z),(back_x+.38,top+.86,z),.093,.080,RED)
        box("Entry gate blade",(.06,1.01,0),(.14,.62,2.44),INK)
        for side in (-1,1):
            z = side*1.37
            for row in range(1,rows,3):
                x,y = .72+row*.92,.74+row*.54
                beam("Stair handrail stanchion",(x,y+.01,z),(x+.057,y+.81,z),.066,.066,ALLOY)
                box("Visible silver edge tread",(x-.18,y+.092,0),(.11,.031,2.44),"AEB9BA",.004)
    if club:
        # Tall aluminium origami roof. Geometry may rise, but retain the
        # original negative-X reach and the 12 m repeat pitch.
        roof = [(-1.48,top+4.57),(.15,top+5.13),(4.20,top+5.26),(7.70,top+4.59),(back_x+1.84,top+3.26)]
        roof_strip("Warm silver upper roof",roof,span-.018,.28,"B9C1BA","A65440")
        for x,y in roof[1:-1]:
            box("Long standing seam", (x,y+.025,0), (.086,.062,11.98), ALLOY)
        for z in ((-5.77,0.0) if detail else (-5.77,)):
            beam("Raked rear steel mast",(back_x+1.54,-.58,z),(back_x+.78,top+3.87,z),.39,.31,INK)
            beam("Taper truss top chord",(-1.36,top+4.03,z),(back_x+.91,top+3.55,z),.23,.20,SLATE)
            beam("Capacity truss thrust link",(back_x+1.52,top+.66,z),(3.04,top+3.85,z),.23,.20,SLATE)
        # Exposed underside like the concept: bronze soffit lining over
        # steel Warren frames. Roof surface is thinner from the approach.
        hanging = [(x,y-.339) for x,y in roof]
        roof_strip("Dark cedar soffit",hanging,span-.056,.075,"9B785A",SLATE)
        if detail:
            for z in (-5.77,0.0,5.77):
                control = [(-1.28,top+4.26),(1.60,top+4.79),(4.24,top+4.92),(7.52,top+4.27),(back_x+1.33,top+3.22)]
                lower = [(x,y-.76) for x,y in control]
                for i in range(len(control)-1):
                    x0,y0=control[i]
                    x1,y1=control[i+1]
                    l0,l1=lower[i],lower[i+1]
                    beam("Warren truss diagonal",(x0,y0,z),(*l1,z),.107,.11,SLATE)
                    beam("Continuous lower truss chord",(*l0,z),(*l1,z),.13,.14,INK)
                    if i % 2:
                        beam("Truss rise",(*l0,z),(x1,y1,z),.078,.081,ALLOY)
            for x,y in hanging[1:4]:
                box("Transverse roof purlin",(x,y-.17,0),(.15,.16,11.86),INK,.018)
            # Pale structural ties frame the dark ceiling in the driver's view.
            for z in (-5.74,0,5.74):
                beam("Visible alloy canopy edge tie",(-1.28,top+4.15,z),
                     (1.60,top+4.68,z),.118,.113,"B9C1BA")
            for z in (-3.15,3.15):
                beam("Continuous warm soffit light",(-.86,top+4.49,z),
                     (.66,top+4.63,z),.048,.084,"E9C68A")
            for x,y in ((.6,top+4.45),(3.75,top+4.78),(7.18,top+4.46)):
                for z in (-4.32,-1.48,1.48,4.32):
                    box("Framed luminaire",(x,y-.15,z),(.58,.14,.53),INK,.044)
                    box("Warm protected lamp",(x,y-.223,z),(.40,.043,.34),"e9c68a",.024)
    else:
        # Ridge layout retains an open terrace in front; a stepped
        # slender rear shade ribbon frames the valley without blocking it.
        roof_strip("Ridge concourse sunshade",
                   [(4.18,top+2.67),(5.47,top+2.83),(back_x+1.72,top+2.44)],5.98,.17,PEARL,RED)
        for z in (-5.76, 5.76):
            beam("Ridge frame upright", (back_x+1.58,top-.25,z),
                (back_x+1.46,top+2.38,z),.23,.25,INK)
            if detail:
                beam("Ridge steel brace",(back_x+1.52,top+1.15,z),(5.1,top+2.54,z),.15,.12,RED)


def stand_end(name, reach, height, legend):
    module(name)
    face = [(0.01,-.63),(reach,-.63),(reach,height),(reach-1.6,height),(.01,.94)]
    p = [(x,y,z) for z in (-.16,.06) for x,y in face]
    solid("Raked ventilated end wall",p,[(4,3,2,1,0),(5,6,7,8,9)]+
          [(i,(i+1)%5,(i+1)%5+5,i+5) for i in range(5)],INK)
    for i in range(12):
        x = reach*(i+1)/13
        h = min(height-.08,.94+(height-.94)*x/(reach-1.6))
        box("Raised deep slotted panel",(x,h*.5-.17,-.205),(.13,h+.18,.19),SLATE)
    beam("Pale raked crown datum",(.1,1.02,-.26),(reach-1.73,height+.06,-.26),.17,.18,PEARL)
    box("Wayfinding enamel band",(reach*.52,.86,-.25),(reach*.78,.99,.14),RED,.04)
    label(legend,reach*.52,.85,-.335,.55,reach*.68,PEARL,rear=True)


def glazing(name, width, lo, hi, z, ratio=3):
    low = hi-lo
    n = round(width/ratio)
    step = width/n
    for i in range(n):
        x = (i-(n-1)*.5)*step
        tint = (GLASS,"456a77","42616e","506f79")[i%4]
        box(name,(x,(lo+hi)*.5,z),(step-.16,low,.11),tint,.017)
        box("Upper diffuse sky reflection",(x,hi-low*.19,z-.059),
            (step-.21,low*.28,.018), LIGHT_GLASS)
        box("FaГ§ade bronze-capped transom",(x,lo+low*.43,z-.084),
            (step-.14,.052,.11),"a6a8a3")
        box("Protruding steel mullion",(x-step*.5,lo+low*.5,z-.10),
            (.11,low+.11,.23),INK,.012)


def tower():
    module("ControlSuite")
    box("Deep stone and concrete foundation",(0,.06,0),(14.6,2.5,11.8),ASH,.19)
    box("Core services and lift shaft",(0,5.9,.55),(11.8,12.5,10.3),SLATE,.28)
    for y in (2.12,6.20,10.27):
        box("Wraparound concrete floor line",(0,y,-.04),(14.1,.38,11.08),PEARL,.079)
    glazing("Race administration glazing",12.3,2.32,5.75,-5.24,2.05)
    glazing("Operations glazing",12.3,6.47,9.82,-5.24,2.05)
    for x in (-5.95,5.95):
        box("Ribbed tower jamb", (x,6.32,-5.45), (.41,8.52,.46),PEARL,.07)
    for side in (-1,1):
        for i in range(5):
            z=-3.6+1.78*i
            box("Vertical side stair glazing",(side*5.96,6.24,z),(.09,7.50,1.58),GLASS)
            box("Raked steel fin",(side*5.99,6.24,z-.84),(.28,8.20,.12),ALLOY)
    # A crown which projects past the quiet, vertical support shaft.
    for y,w,d,z in [(10.75,16.75,13.3,-.25),(14.52,18.05,13.6,-.39),(18.04,19.40,13.7,-.52)]:
        box("Expressed cantilever slab",(0,y,z),(w,.52,d),PEARL,.16)
    box("Command suite lower steel ring",(0,12.55,-.71),(16.4,3.35,12.44),SLATE,.21)
    box("Panoramic stewards level",(0,16.25,-.61),(17.4,3.27,12.59),SLATE,.24)
    glazing("Panoramic timing views",15.89,11.00,14.20,-6.98,2.0)
    glazing("Panoramic steward views",16.75,14.84,17.92,-7.00,2.0)
    for side in (-1,1):
        x=side*8.74
        for i in range(6):
            z=-5.0+1.84*i
            for y,outer,tint in [(12.62,8.29,"63818e"),(16.33,8.76,"7795a0")]:
                sx = side*outer
                box("Tower panorama at side",(sx,y,z),(.10,2.79,1.68),tint,.021)
                for dy in (-.88,.18):
                    box("Side window horizontal transom",(sx+side*.06,y+dy,z),(.07,.061,1.69),ALLOY,.015)
                box("Side panorama mullion",(sx+side*.068,y+.06,z+.87),(.21,3.28,.13),SLATE)
                if i%2 == 0:
                    box("Upper glass inset daylight band",(sx+side*.057,y+.71,z),(.014,.54,1.49),"b1c8cc")
        beam("Command deck diagonal fairing",(side*6.09,9.78,-5.67),(side*8.68,14.48,-6.99),.46,.51,RED)
        beam("Crown exterior mast",(side*8.81,10.86,-7.06),(side*9.17,17.92,-7.04),.41,.46,PEARL)
    box("Broadcast balcony",(0,10.83,-7.31),(15.46,.30,1.33),ALLOY,.055)
    for i in range(10):
        box("Low tinted guard",((i-4.5)*1.5,11.43,-7.92),(1.44,.95,.072),LIGHT_GLASS)
    box("Championship name band",(0,14.53,-7.18),(16.74,.61,.27),INK,.035)
    box("Name band pinstripe",(0,14.25,-7.34),(16.74,.09,.04),RED)
    label("APEX   /   RACE CONTROL",0,14.53,-7.34,.44,14.58,PEARL,rear=True)
    # Tapered timing crown: keep the original tower pivot but give it a
    # chamfered top silhouette and a genuine wraparound glazed viewing room.
    def ring(w, d, cut, y):
        return [(-w+cut,y,-d),(w-cut,y,-d),(w,y,-d+cut),(w,y,d-cut),
                (w-cut,y,d),(-w+cut,y,d),(-w,y,d-cut),(-w,y,-d+cut)]

    def band(name, lower, upper, tint):
        faces = [(i,i+8,(i+1)%8+8,(i+1)%8) for i in range(8)]
        solid(name,lower+upper,faces,tint)

    glass_a = ring(8.1,5.1,1.58,18.55)
    glass_b = ring(9.7,6.3,1.74,22.26)
    band("Championship stone crown footing",ring(8.54,5.57,1.56,18.20),ring(8.50,5.53,1.56,18.55),SLATE)
    tint = ["7798a9","638798","638991","456371","496975","496a7a","648793","6c90a7"]
    for i in range(8):
        j = (i+1)%8
        solid("Angled race control glazing", [glass_a[i],glass_a[j],glass_b[j],glass_b[i]], [(0,3,2,1)], tint[i])
        beam("Crown exterior mullion",glass_a[i],glass_b[i],.22,.21,INK)
        divisions = 7 if i in (0,4) else 5 if i in (2,6) else 2
        for k in range(1,divisions):
            ratio = k/divisions
            a = tuple(x+(y-x)*ratio for x,y in zip(glass_a[i],glass_a[j]))
            b = tuple(x+(y-x)*ratio for x,y in zip(glass_b[i],glass_b[j]))
            beam("Crown glazing mullion",a,b,.093,.132,SLATE)
    band("Crown wraparound fascia",ring(9.91,6.51,1.75,22.18),ring(10.27,6.72,1.75,23.28),INK)
    band("Scarlet racing crown",ring(10.27,6.72,1.75,23.23),ring(10.43,6.80,1.75,23.45),RED)
    roof = ring(10.43,6.80,1.75,23.45)
    solid("Crown weatherproof roof",roof,[(7,6,5,4,3,2,1,0)],SLATE)
    label("APEX",0,22.82,-6.774,.80,8.0,PEARL,rear=True)
    label("APEX",0,22.82,6.774,.80,8.0,PEARL)
    for x,height in [(-6.9,3.8),(.72,2.4),(6.9,3.3)]:
        box("Crown signal pole",(x,23.45+height*.5,-.4),(.105,height,.105),ALLOY,.012)
    box("Crown red team banner",(-5.65,25.30,-.45),(2.42,1.37,.074),RED,.03)
    box("Crown charcoal team banner",(5.65,25.01,-.45),(2.42,1.37,.074),INK,.03)
    label("A",-5.65,25.28,-.495,.91,1.4,WHITE,rear=True)
    label("A",5.65,24.99,-.495,.91,1.4,WHITE,rear=True)
    for x in (-7.15,7.15):
        box("Low control inset stripe",(x,2.2,-5.72),(.28,2.16,.16),RED,.024)


def pit():
    module("PitBay")
    # Keep building shell behind this new layered front; duplicated on
    # established 12.2 m pitch. All protrusions face away from that shell.
    box("Recessed garage interior", (0,2.34,-.185),(10.9,4.67,.205),INK,.053)
    box("Equipment shutter",(-.65,2.08,-.291),(8.24,3.88,.085),SLATE,.028)
    # Curtain folds come from the atlas; actual service jambs and depth
    # retain view-dependent shape and shadow at cockpit distance.
    for x in (-4.74,3.56):
        box("Roller door aluminium jamb",(x,2.25,-.49),(.18,4.2,.36),ALLOY,.026)
    box("Upper roller grille shadow",(-.65,4.24,-.44),(8.25,.25,.24),INK,.027)
    box("Inset rubber impact sill",(-.61,.12,-.50),(8.52,.23,.43),INK,.04)
    box("Pedestrian access inset",(4.47,1.57,-.306),(1.39,3.19,.073),INK,.03)
    box("Northlight inset",(4.47,2.41,-.355),(.86,1.13,.052),LIGHT_GLASS,.021)
    for x in (-5.65,5.65):
        box("Deep folded vertical cladding", (x,2.70,-.31),(.51,5.40,.74),PEARL,.053)
        box("Lower bumper casing", (x,.51,-.75),(.54,1.02,.216),RED,.046)
    for i,y in enumerate((4.78,7.79,10.94)):
        box("Continuous ribbon slab", (0,y,-1.34),(12.187,.34,2.74),"B9C1BA" if i<2 else "777D79",.064)
        box("Dark underside", (0,y-.20,-2.64),(12.165,.107,.173),INK)
    for x in (-5.40,-1.80,1.80,5.40):
        beam("Tapered sunbreak rib",(x,8.64,-2.18),(x+.25,10.67,-2.02),.168,.14,"A88968")
    roof_strip("Copper edge of club canopy",[(-6.02,10.83),(0.,11.19),(6.02,10.83)],1.26,.105,"8B9288","A65440")
    box("Pit level enamel band",(0,5.19,-1.38),(10.75,.45,.21),RED,.037)
    label("APEX     /     GARAGES",1.20,5.18,-1.51,.33,7.36,WHITE,rear=True)
    glazing("Team suite glass",11.21,5.62,7.59,-1.47,1.89)
    glazing("Hospitality glazing",11.21,8.03,10.57,-1.46,1.89)
    for x in (-5.52,5.52):
        beam("Angular faГ§ade frame",(x,4.9,-2.52),(x*.99,7.6,-2.05),.28,.21,ALLOY)
        beam("Upper blade",(x*.99,7.82,-2.13),(x,10.63,-1.74),.30,.26,PEARL)
    for x in (-3.64,3.64):
        box("Ceiling light", (x,4.51,-1.96),(1.33,.12,.43),WHITE,.045)
    box("Gutter", (0,10.68,-2.66),(12.15,.15,.215),RED,.026)
    for x in (-4.58,-1.54,1.54,4.58):
        box("Balcony safety glazing",(x,8.28,-2.48),(2.97,.71,.075),LIGHT_GLASS,.012)
    box("Aluminium balcony grip", (0,8.65,-2.50),(12.15,.10,.08),ALLOY,.016)

    # Package one separate architecture landmark, not an array of repeated signs.
    module("PitBayMedia")
    # Repeat the production bay itself at this one station; media and lighting
    # are part of the assembly, not individual runtime Decorative nodes.
    previous = bpy.data.collections["PitBay"]
    for part in previous.objects:
        duplicate = part.copy()
        duplicate.data = part.data.copy()
        kit.collection.objects.link(duplicate)
    box("Cantilevered broadcast cabinet", (0,8.52,-2.61),(10.54,4.05,.43),INK,.126)
    box("Red spun aluminium shroud", (0,8.50,-2.87),(10.21,3.83,.12),RED,.056)
    box("Inert display glazing", (0,8.52,-2.95),(9.90,3.52,.083),"182d42",.045)
    # Baked vector signage on the screen. It is intentionally not a promise
    # of live race timing and doesn't need a SubViewport or emissive draw.
    solid("Crimson sweep",
          [(-4.84,7.23,-3.00),(-4.84,7.94,-3.00),(3.8,10.22,-3.00),(4.83,10.22,-3.00),(4.83,9.73,-3.00),(-3.12,7.23,-3.00)],
          [(5,4,3,2,1,0)],"542744")
    label("APEX",.03,9.09,-3.03,1.30,8.15,PEARL,rear=True)
    label("G R A N D   P R I X",.00,7.91,-3.04,.49,8.85,"9bb5c0",rear=True)
    for x in (-5.05,5.05):
        beam("Jumbotron lower brace",(x,6.53,-2.43),(x,6.01,-1.49),.17,.23,ALLOY)
    for k in range(10):
        box("Low resolution display bezel detail", ((k-4.5)*.54,6.675,-3.03),(.30,.017,.025),CORAL)

    module("PitNumberRail")
    for bay in range(12):
        # The existing pit position advances along +Z and its X-axis points
        # along -Z. Centre this once across all bays at physical bay 5.5.
        x = -(bay-5.5)*12.2
        box("Number plate steel recess",(x+4.08,5.31,-1.545),(2.28,.70,.13),INK,.048)
        box("Number plate red border",(x+4.08,5.02,-1.624),(2.18,.065,.028),RED,.014)
        label(f"{bay+1:02d}",x+4.08,5.29,-1.642,.53,1.78,WHITE,rear=True)
        if bay in (1,4,8,11):
            station = x + 2.4
            box("Pit roof pennant pole",(station,13.43,-1.26),(.13,5.1,.13),ALLOY,.025)
            box("Pit roof banner",(station+1.02,14.04,-1.32),(1.96,2.53,.078),RED if bay%2==1 else INK,.032)
            label("A",station+1.02,14.10,-1.37,1.33,1.32,WHITE,rear=True)
            label("A",station+1.02,14.10,-1.27,1.33,1.32,WHITE)

    module("PitGallery")
    box("Glazed bridge gallery base",(0,-.08,-.204),(15.12,4.72,.28),INK,.038)
    glazing("Box gallery glazing",14.75,-1.78,2.21,-.375,2.05)
    box("Projecting lower separator",(0,-2.20,-.87),(15.14,.28,1.85),PEARL,.051)
    roof_strip("Continuous raised timing-gallery visor",
               [(-7.59,2.69),(-6.87,2.91),(6.87,2.91),(7.59,2.69)],1.48,.235,PEARL,RED)
    box("Red faГ§ade blade",(0,2.54,-1.48),(15.15,.13,.18),RED,.023)
    for x in (-6.90,-3.45,0,3.45,6.90):
        beam("Steel visor bracket",(x,1.68,-.46),(x,2.54,-1.32),.157,.19,ALLOY)


def gantry():
    """Exact legacy В±14.5 placement and active lamp receivers at y=9.34."""
    module("Gantry")
    for direction in (-1,1):
        x = direction*14.5
        box("Bolted structural plinth",(x,.38,0),(2.32,.90,3.24),ASH,.13)
        box("Fabricated portal column",(x,5.51,0),(1.60,11.02,2.13),SLATE,.16)
        box("Protective steel shell",(x,2.37,0),(1.76,4.36,2.25),INK,.12)
        # Entire brace lies outboard of the unchanged inner footing.
        beam("Column tension brace",(x+direction*.60,6.12,0),(x+direction*2.39,.45,0),.38,.35,ALLOY)
        for z,side in [(-1.145,-1),(1.145,1)]:
            box("Graphite column face",(x,3.16,z),(1.54,5.65,.084),INK,.046)
            for i in range(3):
                marker_x = x+direction*(-.63+i*.23)
                kit.chevron(marker_x,1.58,z+side*.065,.124,.79,RED,rear=side<0)
            for y in (.16,.54,.91):
                box("Visible column coupler", (x+direction*.52,6.45+y,z+side*.032),(.18,.060,.16),ALLOY)
    # Everything spanning the drivable course remains above the original
    # lower beam. At the centre the signal pod preserves the y/z lamp grid.
    box("Graphite timing beam", (0,11.18,0),(31.1,2.87,2.48),INK,.21)
    box("Upper silver structural cap", (0,12.58,0),(31.23,.25,2.58),ALLOY,.066)
    box("Lower recessed timing rack", (0,9.30,0),(5.15,.66,1.35),INK,.082)
    for x in (-12.75,-9.6,-6.5,6.5,9.6,12.75):
        box("Underside LED integrated housing",(x,9.80,0),(.77,.15,.65),SLATE,.036)
        box("Underside white runway tube",(x,9.719,0),(.61,.049,.46),"ddd2b8",.022)
    for z,side in [(-1.279,-1),(1.279,1)]:
        box("Rolled black livery fascia",(0,11.18,z),(28.30,2.48,.105),"292d39",.097)
        box("Fascia silver rim upper",(0,12.45,z+side*.03),(28.32,.078,.068),ALLOY,.014)
        box("Fascia metallic bottom rim",(0,9.947,z+side*.03),(28.32,.088,.068),SLATE,.015)
        for sign in (-1,1):
            # Two red dynamic strokes and checker tiles read at speed.
            for i in range(2):
                start = sign*10.2-.8+i*.55
                kit.chevron(start,10.26,z+side*.075,.42,1.62,RED if i==0 else CORAL,rear=side<0)
            for row in range(2):
                for i in range(2):
                    if (i+row)%2==0:
                        box("Blunted chequer emboss",
                            (sign*9.15+(i-.5)*.51,10.83+row*.43,z+side*.076),
                            (.46,.36,.025),PEARL,.023)
        regular = kit.font
        kit.font = wordmark_font
        wordmark = label("APEX Park",0,11.31,z+side*.080,2.39,17.1,WHITE,rear=side<0)
        wordmark.scale.x *= 1.44
        kit.font = regular
        label("G R A N D   P R I X",0,10.24,z+side*.081,.395,12.6,"cbbfb3",rear=side<0)
        for index in range(5):
            x=-1.60+index*.8
            box("Inactive lamp lens backing", (x,9.34,side*.682),(.51,.28,.085),"572434",.051)
            box("Raised signal hood", (x,9.546,side*.719),(.54,.075,.16),INK,.025)


def main():
    global wordmark_font
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit.paint = bpy.data.materials.new("APEX Arena / Baked architectural finishes")
    kit.paint.use_nodes = True
    b = kit.paint.node_tree.nodes.get("Principled BSDF")
    albedo, roughness, emission = make_atlas()
    nodes = kit.paint.node_tree.nodes
    links = kit.paint.node_tree.links
    uv = nodes.new("ShaderNodeUVMap")
    uv.uv_map = "APEX_ArenaAtlas"
    base = nodes.new("ShaderNodeTexImage")
    base.image = albedo
    links.new(uv.outputs["UV"],base.inputs["Vector"])
    links.new(base.outputs["Color"],b.inputs["Base Color"])
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = roughness
    links.new(uv.outputs["UV"],texture.inputs["Vector"])
    split = nodes.new("ShaderNodeSeparateColor")
    links.new(texture.outputs["Color"],split.inputs["Color"])
    links.new(split.outputs["Green"],b.inputs["Roughness"])
    lights = nodes.new("ShaderNodeTexImage")
    lights.image = emission
    links.new(uv.outputs["UV"],lights.inputs["Vector"])
    links.new(lights.outputs["Color"],b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = 1.
    color = kit.paint.node_tree.nodes.new("ShaderNodeVertexColor")
    color.layer_name = "Finish"
    # Exporter's recognized multiply of base texture and COLOR_0.
    multiply = nodes.new("ShaderNodeMixRGB")
    multiply.blend_type = "MULTIPLY"
    multiply.inputs[0].default_value = 1.0
    links.new(base.outputs["Color"],multiply.inputs[1])
    links.new(color.outputs["Color"],multiply.inputs[2])
    links.new(multiply.outputs[0],b.inputs["Base Color"])
    font_file = Path("C:/Windows/Fonts/arialbd.ttf")
    kit.font = bpy.data.fonts.load(str(font_file)) if font_file.exists() else bpy.data.fonts.get("Bfont")
    italic = font_file.with_name("arialbi.ttf")
    wordmark_font = bpy.data.fonts.load(str(italic)) if italic.exists() else kit.font
    for club, group in [(True, "Club"),(False, "Ridge")]:
        for aisle, name in [(True,"Stairs"),(False,"Grandstand")]:
            seating(group+name,club,aisle,True)
            seating(group+name+"Far",club,aisle,False)
    stand_end("ClubEnd",12.17,6.93,"APEX  /  GRANDSTAND A")
    stand_end("RidgeEnd",8.54,4.96,"APEX  /  RIDGE TERRACE")
    tower()
    pit()
    gantry()
    for parts in bpy.context.scene.collection.children:
        for part in parts.objects:
            author_uv(part)
    bpy.context.scene.unit_settings.system = "METRIC"
    bpy.context.scene.unit_settings.length_unit = "METERS"
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND),compress=True)
    # glTF multiplies its base texture with COLOR_0 natively. Bake the
    # Blender-only preview mix away so the exporter can trace the image.
    links.new(base.outputs["Color"],b.inputs["Base Color"])
    for collection in bpy.context.scene.collection.children:
        objects = list(collection.objects)
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        if len(objects) > 1:
            bpy.ops.object.join()
        ob = bpy.context.object
        ob.name = collection.name
        bpy.context.scene.cursor.location = (0,0,0)
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
        geo = ob.data
        geo.calc_loop_triangles()
        print(collection.name, len(geo.loop_triangles), "triangles", flush=True)
    bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",export_yup=True,export_vertex_color="ACTIVE")


if __name__ == "__main__":
    main()