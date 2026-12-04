"""Sierra Alta's authored mountain skyline prototypes.
Run Blender --background --python tools/godot-assets/sierra_alta_alpine_skyline.py.
Four opaque, closed alpine landforms; editable source atlas plus Y-up GLB.
"""
from pathlib import Path
import math
import bpy

ROOT=Path(__file__).resolve().parents[2]
ART=ROOT/"art/tracks/sierra-alta/sierra-alta-alpine-skyline.blend"
EXPORT=ROOT/"games/apex-grand-prix-godot/assets/tracks/sierra-alta-alpine-skyline.glb"

# Nominal unflared x/z footprint, summit relief, ridge spine knots,
# airy stone/shadow, subalpine scrub, folded strata and snow coverage.
MASSIFS=(
    ("SawtoothCrown",790,665,509,31,[(.12,.13,.61),(.27,.105,.76),(.39,.085,.65),(.53,.10,.95),(.66,.079,.70),(.75,.066,.83),(.88,.09,.63)],
        ("627683","778A93","455761","566860","A9B6BA"),.68),
    ("GlacierBasin",870,780,544,56,[(.11,.16,.71),(.24,.107,.95),(.37,.128,.75),(.57,.125,.67),(.74,.138,.93),(.91,.116,.71)],
        ("62737F","82939B","465B63","576664","B2BFC2"),.55),
    ("TwinPinnacles",685,710,525,85,[(.14,.155,.48),(.34,.134,.99),(.58,.10,.57),(.72,.121,.94),(.88,.107,.62)],
        ("5F7580","83939C","435763","536767","B0BDC1"),.61),
    ("SlateRampart",799,655,432,123,[(.12,.15,.61),(.30,.176,.92),(.49,.172,.84),(.62,.146,.80),(.79,.12,.76),(.91,.13,.61)],
        ("596F7A","788B93","435962","4D6159","A3B4B9"),.79),
)

def clamp(x):
    return min(1.,max(0.,x))

def smooth(a,b,x):
    x=clamp((x-a)/(b-a))
    return x*x*(3-2*x)

def linear(h):
    return tuple(((int(h[k:k+2],16)/255+.055)/1.055)**2.4 for k in (0,2,4))

def blend(a,b,t):
    return tuple(x+(y-x)*t for x,y in zip(a,b))

def mountain(spec,material):
    name,W,D,H,seed,knots,palette,snowline=spec
    rock,face,deep,wood,frost=map(linear,palette)
    vertices=[]
    faces=[]
    pigments=[]
    rows=[]
    samples=[]
    nx,nz=49,29
    def vert(x,y,z,color=(0,0,0)):
        i=len(vertices)
        vertices.append((x,-z,y))
        pigments.append(color)
        return i
    for j in range(nz):
        row=[]
        sample=[]
        v=j/(nz-1)
        for i in range(nx):
            u=i/(nx-1)
            x=(u-.5)*W
            z=(v-.5)*D
            heart=.475+.055*math.sin(u*math.tau+seed)+.035*math.sin(u*math.tau*2.7+seed*.17)
            if name=="GlacierBasin":
                heart=.69-.26*abs(u-.48)*2+.051*math.sin(u*math.tau+seed)
            if name=="TwinPinnacles":
                heart=.45+.21*(u-.5)+.058*math.cos(u*math.tau)
            if name=="SlateRampart":
                heart=.46+.09*(u-.4)+.051*math.cos(u*math.tau*1.3)
            d=v-heart
            spine=max(h*math.exp(-abs((u-at)/width)**1.68) for at,width,h in knots)
            xedge=smooth(0,.15,u)*smooth(0,.15,1-u)
            zedge=smooth(0,.18,v)*smooth(0,.22,1-v)
            core=math.exp(-abs(d/(.141 if d<0 else .19))**1.25)
            buttress_at=.26+.072*math.sin(u*math.tau*1.8+seed)
            apron=math.exp(-((v-buttress_at)/.219)**2)
            tails=math.exp(-((v-.78+.07*math.cos(u*math.tau+seed))/.202)**2)
            # Directional glacial cuts, not independent triangle jitter.
            fold=u*51.5+v*11.5+2.9*math.sin(u*9-v*5.2+seed)
            ribs=(.5+.5*math.cos(fold))**2.25
            striation=.55*math.sin(u*93.+v*29.4+seed*.7)+.21*math.cos(u*157.-v*32.1-seed*.13)
            cirque=math.exp(-((u-.50)/.29)**2-((v-.38)/.16)**2)
            glac=(.155 if name=="GlacierBasin" else .067 if name=="TwinPinnacles" else .028)*cirque
            h=xedge*zedge*(spine*(core+.145*apron+.10*tails)
                         +(.075*ribs+.025*striation)*(1.-core)*max(apron,tails)*2.1
                         +.031*core*math.sin(u*127.8+seed*.72)-glac)
            if name=="SlateRampart":
                cliff=smooth(.15,.43,v)*smooth(.0,.32,1-v)
                h+=.085*xedge*cliff*(.28+.72*math.sin(u*math.pi)**2)
            # Ripple the unelevated foot itself: no flat edge against secondary crests.
            h=H*h - 8.5 + 2.8*math.sin(u*12.+seed)*math.cos(v*17.-seed*.4)
            idx=vert(x,h,z)
            row.append(idx)
            sample.append((h,d,core,ribs,fold,cirque))
        rows.append(row)
        samples.append(sample)

    for j in range(nz):
        for i in range(nx):
            h,d,core,ribs,fold,cirque=samples[j][i]
            west=samples[j][max(0,i-1)][0]; east=samples[j][min(nx-1,i+1)][0]
            prev=samples[max(0,j-1)][i][0]; post=samples[min(nz-1,j+1)][i][0]
            dz=(post-prev)/(2*D/(nz-1))
            dx=(east-west)/(2*W/(nx-1))
            slope=math.hypot(dx,dz)
            bench=.5+.5*math.cos(h*.093+d*21.+fold*.45)
            shelf=.46*bench+.36*ribs+.18*core
            tonal=blend(deep,rock,.48+.27*shelf+.17*clamp(h/H))
            tonal=blend(tonal,face,smooth(.08,.88,shelf)*(.47+.32*smooth(.20,.90,abs(dz))))
            talus=smooth(.01,.44,1-h/(H*.61))*(.36+.45*(1-smooth(.40,1.31,slope)))
            tonal=blend(tonal,wood,talus)
            # Wind exposes sharp crest and cliff walls. Snow collects behind rib
            # shoulders and in the high basin rather than following one contour.
            lee=clamp(.65+.19*math.sin(fold+1.01)+.17*math.sin(d*27+seed))
            steep=1-smooth(.92,2.25,slope)
            edge=.96-.48*smooth(.86,.99,core)
            patch=smooth(snowline-.17,snowline+.19,h/H+.14*cirque-.042*math.sin(fold))*(.30+.55*lee)*steep*edge
            if name=="GlacierBasin":
                lower_ice=smooth(.27,.59,h/H)*cirque*(1-smooth(.31,.78,slope))*.46
                patch=min(.79,patch+lower_ice)
            pigments[rows[j][i]]=blend(tonal,frost,patch)

    for j in range(nz-1):
        for i in range(nx-1):
            a,c=rows[j],rows[j+1]
            if (i+j)%2:
                faces.extend(((c[i],a[i+1],a[i]),(c[i],c[i+1],a[i+1])))
            else:
                faces.extend(((c[i+1],a[i+1],a[i]),(c[i],c[i+1],a[i])))
    # Transition down in two talus belts, followed by a deep closed foundation.
    # This respects the grade pivot but covers grazing rays below lifted native
    # terrain/forest draw distance; never relies on a transparent fading skirt.
    border=rows[0]+[r[-1] for r in rows[1:]]+rows[-1][-2::-1]+[r[0] for r in rows[-2:0:-1]]
    previous=border
    for level,scale in enumerate((1.027,1.069,1.104)):
        ring=[]
        for k in border:
            x,nz1,y=vertices[k]
            z=-nz1
            az=math.atan2(z/(D*.5),x/(W*.5))
            rib=.66*math.sin(az*9+seed*.15)+.34*math.sin(az*17-seed*.63)
            descent=(y-28+4.0*rib,-81+10.0*rib,-215.0)[level]
            coloration=blend(wood,deep,clamp(.20+.14*rib+.24*level))
            rgba=blend(pigments[k],coloration,(.62,.92,1.)[level])
            ring.append(vert(x*(scale+rib*.006),descent,z*(scale+rib*.006),rgba))
        for i in range(len(ring)):
            j=(i+1)%len(ring)
            faces.append((previous[i],previous[j],ring[j],ring[i]))
        previous=ring
    faces.append(tuple(previous))
    mesh=bpy.data.meshes.new(name+" geometry")
    mesh.from_pydata(vertices,[],faces)
    mesh.materials.append(material)
    mesh.update()
    colors=mesh.color_attributes.new(name="Strata", type="FLOAT_COLOR",domain="CORNER")
    for p in mesh.polygons:
        p.use_smooth=True
        for loop_idx in p.loop_indices:
            colors.data[loop_idx].color=(*pigments[mesh.loops[loop_idx].vertex_index],1.)
    mesh.color_attributes.active_color=colors
    obj=bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(obj)
    mesh.calc_loop_triangles()
    print(name,len(mesh.loop_triangles),"triangles",
          "max relief",round(max(p[2] for p in vertices),2),
          "full x width",round(max(p[0] for p in vertices)-min(p[0] for p in vertices),2),
          "full z width",round(max(p[1] for p in vertices)-min(p[1] for p in vertices),2),flush=True)
    assert 1500<=len(mesh.loop_triangles)<=4000
    return obj

def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    material=bpy.data.materials.new("Sierra Alta high ridges | strata, glacial spill and scree")
    material.use_nodes=True
    shader=material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value=.91
    shader.inputs["Specular IOR Level"].default_value=.17
    vertex_color=material.node_tree.nodes.new("ShaderNodeVertexColor")
    vertex_color.layer_name="Strata"
    material.node_tree.links.new(vertex_color.outputs["Color"],shader.inputs["Base Color"])
    atlas=[mountain(spec,material) for spec in MASSIFS]
    ART.parent.mkdir(parents=True,exist_ok=True)
    EXPORT.parent.mkdir(parents=True,exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",
                              export_yup=True,export_vertex_color="ACTIVE",
                              export_animations=False)
    for i,landform in enumerate(atlas):
        landform.location=(int(i%2)*1180,int(i/2)*1160,0)
    scene=bpy.context.scene
    scene.unit_settings.system="METRIC"
    scene.unit_settings.length_unit="METERS"
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(ART),compress=True)

if __name__=="__main__":
    main()
