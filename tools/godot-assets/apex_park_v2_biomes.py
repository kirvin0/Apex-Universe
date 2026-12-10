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
        self.pigments = {}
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

    def make(self,name,smooth=False):
        mesh=bpy.data.meshes.new(name+" geometry")
        mesh.from_pydata(self.v,[],self.f)
        mesh.update()
        mesh.materials.append(paint)
        colors=mesh.color_attributes.new(name="ParkPigment",type="FLOAT_COLOR",domain="CORNER")
        for p, color in zip(mesh.polygons,self.c):
            p.use_smooth=smooth
            for i in p.loop_indices:
                colors.data[i].color=self.pigments.get(mesh.loops[i].vertex_index,color)
        mesh.color_attributes.active_color=colors
        obj=bpy.data.objects.new(name,mesh)
        bpy.context.collection.objects.link(obj)
        return obj


def fir(name,seed,h,w,greens,detail):
    """Three needle silhouettes from the same wind-shaped anatomy. Near trees
    have separate drooping branches and many exposed openings; economical
    silhouettes keep the foliage in separated sprays instead of cones."""
    b=Builder(seed)
    pine=name in ("RidgePine","PineBelt")
    spruce=name=="BlueSpruce"
    count=9 if detail else 6
    lean=b.r.uniform(-.42,.52)
    stations=(.26,.36,.46,.54,.61,.68,.75,.81,.87,.92,.966) if detail else (.25,.41,.54,.66,.76,.85,.93,.975)
    root_radius=.28 if pine else .21
    b.hull([(0,-.32,0,root_radius,root_radius*.83),(.07,h*.21,.02,root_radius*.81,root_radius*.76),
            (lean*.66,h*.56,-.11,root_radius*.60,root_radius*.51),(lean,h*.83,.14,.088,.079),
            (lean*.81,h*.98,.12,.02,.02)],["726751","777160","685E50","827565"],count,.01,.14)
    spin=b.r.uniform(0,math.tau)

    def foliage_lobe(o,axis,length,width,drop,variant):
        # closed leaf spray with kinked, asymmetric outer needles. A triangular
        # strip gives the fan depth without a billboard or transparent overdraw.
        ax,az=axis
        lx,lz=-az,ax
        lift=length*drop
        def p(s,t,y):
            return b.vert((o[0]+ax*length*s+lx*width*t, o[1]+length*y+lift*s,
                            o[2]+az*length*s+lz*width*t))
        tip=p(1.0,variant*.12,.008)
        base=p(0.0,0.,.0)
        tip_side=p(.73,-.22+variant*.08,-.028)
        edge_a=p(.43,-.91,-.085)
        edge_b=p(.64,.74,-.065)
        shoulder=p(.21,.60,-.04)
        crest=p(.45,0.,.13)
        for i,(a,c) in enumerate([(base,edge_a),(edge_a,tip_side),(tip_side,tip),
                                  (tip,edge_b),(edge_b,shoulder),(shoulder,base)]):
            b.face((a,crest,c),greens[(i+2+int(variant>0))%len(greens)],b.r.uniform(.75,1.15))
        b.face((base,tip,edge_b),greens[0],.78)
        b.face((base,edge_a,tip),greens[1],.82)

    for i,t in enumerate(stations):
        y=h*t
        center=(lean*t,y,.11*math.sin(1.6*t))
        if pine:
            silhouette=(.73+.27*math.sin(math.pi*(t-.21)/.62))*max(.08,1.03-t)**.54
        else:
            silhouette=(max(.04,1.025-t)/.83)**.79
        width=w*silhouette*(.94+.10*math.sin(i*1.95+seed))
        whorl=(5 if i<6 else 4 if t<.9 else 3) if detail else (4 if i<4 else 3)
        for twig in range(whorl):
            a=spin+math.tau*(twig+(.0 if i%2 else .48))/whorl+i*.57+b.r.uniform(-.23,.23)
            dx,dz=math.cos(a),math.sin(a)
            branch=width*b.r.uniform(.77,1.39)
            sag=(-.14 if spruce else -.16 if not pine else -.055)*branch
            rise=(.10 if pine else .13 if not spruce else .05)*branch
            stagger=b.r.uniform(-.038,.037)*h*(1.0-t)
            start=(center[0],center[1]+stagger,center[2])
            join=(start[0]+dx*branch*.57,start[1]+sag,start[2]+dz*branch*.57)
            end=(start[0]+dx*branch,start[1]+sag+rise,start[2]+dz*branch)
            if detail and i<8:
                b.rod(start,join,.073*(1.-t)+.015,"665D4D",4)
                if i<5: b.rod(join,end,.032,"6C6655",3)
            # Direction and lift change continuously over the bough; a spruce
            # has dangling terminal fans, while pine needles turn towards light.
            for k,where in enumerate(([.24,.43,.58,.72] if detail else [.38,.64])):
                side=1 if (k+twig)%2 else -1
                angle=a+side*b.r.uniform(.59,1.05)
                part=(start[0]+dx*branch*where,start[1]+sag*min(1,where/.57)+rise*max(0,(where-.57)/.43),start[2]+dz*branch*where)
                size=branch*(.58-.27*where)*b.r.uniform(.78,1.14)
                foliage_lobe(part,(math.cos(angle),math.sin(angle)),size,size*(.49 if not spruce else .40),-.29 if spruce else .03+b.r.uniform(-.12,.14),side)
            foliage_lobe((join[0],join[1]-.02,join[2]),(dx,dz),branch*.61,branch*.26,.08 if pine else -.04,0)
    # Narrow upright new growth hides the last bare trunk without filling in
    # the larger gaps between whorls. Alternate azimuth, pitch and offshoots.
    for i, t in enumerate((.80,.865,.925,.972) if detail else (.89,.96)):
        root=(lean*t,h*t,.11*math.sin(1.6*t))
        for j in range(3 if detail else 2):
            a=spin+i*1.61+j*math.tau/(3 if detail else 2)
            ax,az=math.cos(a),math.sin(a)
            size=w*(1.09-t)*b.r.uniform(.76,1.10)
            foliage_lobe(root,(ax,az),size,size*.58,.56+j*.18,(-1)**j)
            if detail:
                fork=(root[0]+ax*size*.48,root[1]+size*.28,root[2]+az*size*.48)
                foliage_lobe(fork,(math.cos(a+.70),math.sin(a+.70)),size*.67,size*.29,.86,0)
    return b.make(name)

def woodland_canopy():
    """A closed, opaque distant spruce with low boughs and uneven crown breaks.

    The silhouette reads at racing distance without transparent billboards
    or rendering the individual near-field needle fans hundreds of metres away.
    """
    b = Builder(3186)
    b.hull([(0.,-.30,0.,.26,.24),(.08,3.8,.07,.19,.16),(-.21,10.8,.19,.06,.055)],
           ["635241","817160","7D745B"], 5, .04, .1)
    # Each whorl has a different azimuth and non-uniform cross section.
    # The apex curves to the windward side rather than making an upright cone.
    b.hull([
        (.02,1.65,-.07,1.04,1.05),(-.08,2.50,-.13,3.40,2.75),
        (-.42,4.51,.02,2.18,1.95),(.18,5.08,.12,2.84,2.57),
        (.18,7.0,.22,1.53,1.62),(-.28,7.42,.09,2.10,1.83),
        (-.49,9.24,.39,1.13,1.16),(-.12,9.83,.21,1.24,1.05),
        (-.52,11.86,.24,.68,.62),(-.83,13.63,.37,.025,.025),
    ],["34493C","374C3F","465846","425943","4E6550","435843",
       "52694F","4C6851","607759","799170"], 7, .31, .26, True)
    b.make("WoodlandCanopy")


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
            ["607753","7B8F62","8F9D70"],7,.21,.23,True)
    return b.make(name)


def strata(name,seed,width,depth,height,count):
    b = Builder(seed)
    w, d = width*.5, depth*.5
    # Oblique basal shelves and slumping shoulders. Keep a compact
    # footprint but break up the old stack-of-rings silhouette.
    tilt = .16 if name == "SlateCut" else -.12
    rings = [
        (-.11,-.13,-.04,.81,.82),
        (.028,.08,.07,.92,.89),
        (.13,.01,.03,.87,.82),
        (.23,-.063,-.03,.96,.93),
        (.25,.072,-.14,.91,.89),
        (.40,.12,-.17,.77,.71),
        (.43,.04,-.10,.88,.79),
        (.62,-.06,-.035,.74,.68),
        (.67,-.11,.02,.71,.64),
        (.79,-.08,.14,.56,.52),
        (.90,-.16,.19,.51,.44),
        (1.0,-.24,.21,.23,.27),
    ]
    b.hull([(w*(x+alt*tilt),height*alt,d*z,w*rx,d*rz)
            for alt,x,z,rx,rz in rings],
           ["514c40","6e7364","596d69","9ca698","64675a","727d75",
            "9ca59a","65726b","89958c","636f67","929d8c","a0aa99"],
           count,.041,.18,True)
    # Some exposed faces are set back to leave visible fissures at the
    # slope break instead of relying on a decal or transparent layer.
    original_vertex_count=len(b.v)
    for i,(x,ny,y) in enumerate(b.v[:original_vertex_count]):
        ring = i//count
        if ring in (2,4,5,8,9) and i%count in (1,2,count-2):
            b.v[i]=(x*.91,ny*.90,y+.045*height*math.sin(i*1.41))
    material_rng = random.Random(seed+713)
    for i, face in enumerate(b.f):
        p, q, r = (b.v[j] for j in face[:3])
        u = tuple(y-x for x,y in zip(p,q))
        v = tuple(y-x for x,y in zip(p,r))
        normal = (u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0])
        rise = normal[2]/max(.001,math.hypot(*normal))
        relative_y = sum(b.v[j][2] for j in face)/len(face)/height
        growth = material_rng.uniform(.38,.93)
        moss = min(.57, max(0.,rise-.24)*growth*.74)
        if relative_y < .29:
            moss = max(moss, .24*growth)
        tint = linear("5F6C42" if relative_y < .29 else "637853")
        b.c[i] = tuple(old*(1.-moss)+green*moss for old,green in zip(b.c[i],tint))
    return b.make(name)


def shrub(name,seed,tints,flower):
    b=Builder(seed)
    for i in range(7 if flower else 6):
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
            # Offset the crown along a branch rather than making uniform balls.
            drift=.11*math.cos(a)
            b.hull([(dx,-.18,dz,.19,.20),(dx*.87,h*.32,dz*.91,.42,.33),
                    (dx+drift,h*.60,dz,.40,.31),(dx+drift*2,h*.85,dz+.13,.14,.19)],
                   tints,5,.24,.25,True)
            if i%2==0:
                b.rod((dx*.63,-.03,dz*.69),(dx+drift,h*.64,dz+.05),.024,"5a5945",3)
    return b.make(name)


def ridge(name,seed,colors,snow=False):
    """Opaque heightfield with one continuous spine plus offset ridges,
    steep east-facing scarps and long eroded shoulders. All shading lives
    in actual vertex pigments, no billboards or overlays."""
    b=Builder(seed)
    nx,nz=79,35
    peaks = {
        "NearRidge":[(.16,.27,.54),(.43,.20,.71),(.68,.25,.64),(.88,.16,.51)],
        "FarRidge":[(.08,.19,.56),(.26,.177,.81),(.45,.17,.72),(.61,.15,.93),(.84,.24,.63)],
        "WestRidge":[(.16,.221,.64),(.31,.17,.53),(.47,.19,.78),(.70,.17,.75),(.88,.19,.63)],
        "EastRidge":[(.11,.20,.61),(.27,.16,.73),(.43,.12,.61),(.64,.218,.88),(.86,.153,.65)],
    }[name]
    verts=[]
    hz=[]
    for j in range(nz):
        row=[]
        coords=[]
        depth=j/(nz-1)*155.-80.
        for i in range(nx):
            t=i/(nx-1)
            x=t*235.-117.5
            edge=math.sin(math.pi*t)**.49
            spine=max(height*math.exp(-((t-at)/width)**2) for at,width,height in peaks)
            crooked=math.sin(t*7.7+seed*.03)*8.5+math.sin(t*19.1-seed*.13)*3.3
            dz=depth-crooked
            cross=math.exp(-abs(dz/(20 if dz<0 else 32))**1.42)
            # Tributary cuts widen as they leave the spine. Their different
            # lean on the two faces makes each ridge read at grazing angles.
            direction=-1. if dz<0. else 1.
            run=abs(dz)
            flow=x*(.16+.066*math.exp(-run/34.)) + direction*.143*run
            flow+=.98*math.sin(x*.047+seed*.067)+.52*math.sin(run*.086)
            gully=(.5+.5*math.cos(flow))**5
            rib=(.5+.5*math.sin(flow+.71))**2.5
            notch=math.cos(x*.078-depth*.12+seed*.07)*math.sin(x*.14+depth*.05)
            ridge_at=math.exp(-((dz-33-10*math.cos(t*6.7+seed)) / 22.)**2)
            north_spur=math.exp(-((dz+35.-14*math.sin(t*10.4))/24.)**2)
            h=65.*edge*spine*(cross+.24*ridge_at+.13*north_spur)
            sidewall=(1.-math.exp(-run/5.))*math.exp(-run/58.)
            h+=edge*sidewall*(5.6*rib - 10.4*gully)*(.6+.4*spine)
            crest=math.exp(-(dz/12.)**2)
            h+=edge*crest*(3.25*math.sin(t*57+seed*.2)+1.35*math.cos(t*114+seed))
            h+=edge*(1.55*notch+.9*math.sin(x*.27+dz*.18)*sidewall)-3.9
            point=b.vert((x,h,depth))
            row.append(point)
            coords.append((h,dz,rib,gully))
        verts.append(row)
        hz.append(coords)
    def mix(a,c,t):
        return tuple(v*(1-t)+z*t for v,z in zip(a,c))
    stone_low,stone_high=map(linear,colors)
    sediment_low,sediment_high=map(linear,("76837F","A3A393"))
    talus_low,talus_high=map(linear,("3F554E","718271"))
    shade_blue=linear("4C6472")
    snow_warm,snow_cold=map(linear,("D8E1E0","C4D0D4"))
    for j in range(nz):
        for i in range(nx):
            h,dz,rib,gully=hz[j][i]
            west=hz[j][max(0,i-1)][0]; east=hz[j][min(nx-1,i+1)][0]
            prev=hz[max(0,j-1)][i][0]; post=hz[min(nz-1,j+1)][i][0]
            dx=(east-west)*.166
            dz_slope=(post-prev)*.110
            slope=math.hypot(dx,dz_slope)
            falloff=max(0.,min(1.,(29-h)/15))
            outcrop=max(0.,min(1.,(slope-.16)*1.25))
            strata=.50+.24*math.sin(h*.81+dz*.23)+.26*rib
            stone=mix(stone_low,stone_high,strata)
            sediment=mix(sediment_low,sediment_high,.18+.59*strata)
            tone=mix(stone,sediment,outcrop*(.36+.44*rib))
            talus=mix(talus_low,talus_high,.15+.63*rib)
            tone=mix(tone,talus,falloff*(1.-.38*outcrop))
            # Exposed faces are warmer; sheltered gullies keep a cooler tint.
            illumination=max(-.37,min(.29,dx*.32-dz_slope*.23))
            tone=tuple(v*(1.+illumination) for v in tone)
            tone=mix(tone,shade_blue,gully*(.22+.24*(1.-falloff)))
            if snow:
                line=35.+4.8*math.sin(i*.27+seed)+1.9*math.cos(j*.46+i*.18)
                snow_m=max(0.,min(1.,(h-line)/12.))
                shade=1.-max(0.,min(1.,(slope-.81)*.90))
                snow_m*=shade*(.31+.52*gully+.17*rib)
                tone=mix(tone,(snow_warm if dz<0 else snow_cold),snow_m)
            b.pigments[verts[j][i]]=tone
    for j in range(nz-1):
        for i in range(nx-1):
            a,c=verts[j],verts[j+1]
            if (i+j)%2:
                b.face((a[i],a[i+1],c[i]),colors[0]); b.face((a[i+1],c[i+1],c[i]),colors[0])
            else:
                b.face((a[i],a[i+1],c[i+1]),colors[0]); b.face((a[i],c[i+1],c[i]),colors[0])
    # Connect the complete perimeter to a buried, outward-flared foundation.
    # A finite open heightfield floats on grazing camera rays when the native
    # terrain mesh ends. A woodland/talus apron overlaps adjacent massifs,
    # then the sealed base runs well below the native heightfield.
    border=(verts[0]+[row[-1] for row in verts[1:]]
            +verts[-1][-2::-1]+[row[0] for row in verts[-2:0:-1]])
    woodland=linear("455852" if not snow else "52636A")
    deep_base=linear("485753" if not snow else "4F6169")
    previous=border
    for level, expansion in enumerate((1.075,1.164,1.25)):
        ring=[]
        for i,k in enumerate(border):
            x,negative_z,y=b.v[k]
            z=-negative_z
            angle=math.atan2(z/78.,x/117.5)
            ripple=math.sin(angle*7+seed*.12)*.63+math.cos(angle*13-seed)*.37
            depth=(y-8.5+ripple*4.4, -29.+ripple*8.9, -180.)[level]
            v=b.vert((x*(expansion+ripple*.013),depth,z*(expansion+ripple*.013)))
            shade=mix(woodland,deep_base,min(1.,level*.45+.09+.11*ripple))
            b.pigments[v]=mix(b.pigments[k],shade,(.50,.86,1.)[level])
            ring.append(v)
        for i in range(len(ring)):
            j=(i+1)%len(ring)
            b.face((previous[j],previous[i],ring[i],ring[j]),colors[0])
        previous=ring
    b.face(tuple(reversed(previous)),colors[0])
    # The heightfield is indexed clockwise from above in Godot coordinates.
    # Reverse the complete shell so the imported glTF normals face outwards.
    b.f = [tuple(reversed(f)) for f in b.f]
    return b.make(name,smooth=True)

for spec in [
    ("SilverFir",61,19.5,4.0,["385445","4C6652","6C8263","577363"]),
    ("RidgePine",73,16.9,3.39,["384934","507054","728361","58715A"]),
    ("BlueSpruce",98,15.2,3.70,["344F4B","48645D","698879","54746A"]),
]:
    fir(*spec,True)
fir("PineBelt",84,14.2,3.4,["466047","5D7757","687F62"],False)
woodland_canopy()
aspen("SunAspen",85)
strata("SlateCut",24,10.8,19.5,12.4,8)
strata("GraniteTor",57,10.2,13.7,7.0,7)
strata("GlacialErratic",117,4.4,6.6,3.6,6)
shrub("JuniperBed",92,["526D46","638351","7D9C66"],False)
shrub("HeatherBed",58,["625E47","767B4B","AD8C8D"],False)
shrub("AlpineGold",96,["C99839","E8C067","F1CE72"],True)
shrub("WhiteYarrow",41,["C8C5AB","F5E9CF","E8E5C5"],True)
ridge("NearRidge",55,["4F615F","69776F"])
ridge("FarRidge",122,["5A6D79","7E8C94"],True)
ridge("WestRidge",117,["596A71","839096"],True)
ridge("EastRidge",206,["536473","798A91"],True)
# Keep the Blend as an editable atlas with isolated meshes. Put mesh transforms
# back at zero for export, so the Godot prototype nodes are direct and repeatable.
bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",export_animations=False)
for index,obj in enumerate(bpy.context.scene.objects):
    obj.location=(index%5*35,index//5*45,0)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(ART))
