"""Original valley structures. Run with the project's Blender offline tools.

As in apex_park_venue, keep independent editable painted parts in the .blend
and export a mesh at the local metre pivot for every repeatable module. UV.x
is a surface class used by the weathering shader (not a texture coordinate).
"""
from pathlib import Path
import math
import sys
import random

import bpy
import bmesh
from mathutils import Vector

sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import apex_park_venue as kit
from apex_park_venue import module, xyz, beam, solid, box

ROOT=Path(__file__).resolve().parents[3]
EXPORT_FONT=ROOT/"games/apex-grand-prix-godot/assets/fonts/Exo2-ExtraBold.ttf"
SOURCE=ROOT/"art/tracks/blackstone/blackstone.blend"
EXPORT=ROOT/"games/apex-grand-prix-godot/assets/blackstone/works.glb"
WHITE="e3e1d6"
CHAR="1c2326"
INK="262e31"
SHEET="69737a"
GALV="939899"
ALLOY="b4b8b8"
TILE="868783"
CONCRETE="a69f91"
CHALK="c1b6a2"
BASALT="4d4e4b"
ASH="827364"
DARK="393d3f"
TRUSS="393833"
TAR="26272a"
WINDOW="304757"
LIGHT="effaff"
EMERGENCY="ff4517"
RUBBER="262528"
COPPER="965239"
IRON="6e4533"
OCHRE="c58731"
GOLD="ef9f16"
RED="ad3927"
CHERRY="bd2631"
ORANGE="d65d20"
COBALT="2b577b"
MARINE="266268"
MINT="a4d5be"
GRAPE="554046"
CEDAR="956842"
FONT="efefe5"
SIGN="263942"
LIME="e5e34b"
SILVER="abb4bb"

# Materials in the single GLB surface. All data remains editable in Blender.
classes={
    0:[WHITE,CHAR,INK,TILE,TAR,FONT,SIGN],
    1:[CONCRETE,CHALK,BASALT,ASH],
    2:[SHEET,GALV,ALLOY,DARK,TRUSS,SILVER],
    3:[WINDOW],
    4:[LIGHT,EMERGENCY],
    5:[IRON,COPPER,RED,COBALT,MARINE,GRAPE],
    6:[RUBBER],
    7:[OCHRE,GOLD,CHERRY,ORANGE],
    8:[CEDAR],
}
surfaces={c:i for i,classes_ in classes.items() for c in classes_}
end=kit.finish


def tint(obj,name,colour,kind=None):
    if isinstance(colour,tuple):colour,kind=colour
    kind=surfaces.get(colour,0) if kind is None else kind
    obj=end(obj,name,colour)
    uv=obj.data.uv_layers.new(name="Skin")
    uv.data.foreach_set("uv",(kind/32.,.5)*len(uv.data))
    return obj


kit.finish=tint


def pipe(name,a,b,r,c,ends=12,taper=1.):
    vec=Vector(b)-Vector(a)
    h=vec.length
    if h<.00001:return
    q=Vector(xyz(vec)).to_track_quat('Z','Y')
    r0=[(math.cos(i*math.tau/ends)*r,math.sin(i*math.tau/ends)*r) for i in range(ends)]
    points=[(x,y,0) for x,y in r0]+[(x*taper,y*taper,h) for x,y in r0]
    faces=[tuple(range(ends))[::-1],tuple(range(ends,ends*2))]
    for i in range(ends):
        j=(i+1)%ends
        faces.append((i,j,j+ends,i+ends))
    m=bpy.data.meshes.new(name)
    m.from_pydata(points,[],faces)
    m.update()
    if ends>=12:
        for i in range(2,len(faces)):m.polygons[i].use_smooth=True
    obj=bpy.data.objects.new(name,m)
    obj.location=xyz(a)
    obj.rotation_euler=q.to_euler()
    return tint(obj,name,c)


def cylinder(name,x,y,z,r,h,c,n=16,t=1.):
    return pipe(name,(x,y,z),(x,y+h,z),r,c,n,t)


def text(msg,x,y,z,size,width,c=FONT,rear=False,*,equipment=False):
    # Use the same outlines as the live signs. Keep the vehicle decals intact.
    curve=bpy.data.curves.new(msg,'FONT')
    if not equipment:
        curve.font=bpy.data.fonts.load(str(EXPORT_FONT),check_existing=True)
    curve.body=msg
    curve.align_x="CENTER"
    curve.align_y="CENTER"
    curve.size=size
    curve.resolution_u=3
    curve.space_character=1.07 if equipment else 1.16
    obj=bpy.data.objects.new(msg,curve)
    kit.collection.objects.link(obj)
    obj.location=xyz((x,y,z))
    obj.rotation_euler=(math.pi/2,0,math.pi if rear else 0)
    graph=bpy.context.evaluated_depsgraph_get()
    mesh=bpy.data.meshes.new_from_object(obj.evaluated_get(graph))
    bpy.data.objects.remove(obj,do_unlink=True)
    obj=bpy.data.objects.new(msg,mesh)
    obj.location=xyz((x,y,z))
    obj.rotation_euler=(math.pi/2,0,math.pi if rear else 0)
    if equipment:
        bound=max([abs(v.co.x) for v in mesh.vertices]+[.01])
        obj.scale.x=min(1.,width*.5/bound)
    else:
        # Fit measured ink rather than squeezing the outlines on narrow plates.
        xs=[v.co.x for v in mesh.vertices]
        ys=[v.co.y for v in mesh.vertices]
        cx,cy=(min(xs)+max(xs))*.5,(min(ys)+max(ys))*.5
        fit=min(width/(max(xs)-min(xs)),size*.705/(max(ys)-min(ys)))
        for v in mesh.vertices:
            v.co.x=(v.co.x-cx)*fit
            v.co.y=(v.co.y-cy)*fit
    tint(obj,msg,c,0)


def stripe(x,y,z,length,w,depth,c,bevel=0):
    box("Seam",(x,y,z),(length,w,depth),c,bevel)


def lamp(x,y,z,dx=.86):
    box("Sealed fitting",(x,y+.09,z),(dx+.11,.18,.27),INK,.022)
    box("LED diffuser",(x,y,z),(dx,.07,.22),LIGHT,.015)


def rails(x,y,z,width,height=1.07):
    for i in range(int(width/1.94)+2):
        px=x+width*(i/(int(width/1.94)+1)-.5)
        pipe("Stanchion",(px,y,z),(px,y+height,z),.038,OCHRE,6)
    for dy in (height*.53,height):
        pipe("Horizontal rail",(x-width/2,y+dy,z),(x+width/2,y+dy,z),.043,GOLD,7)


def window(x,y,z,w,h,panes=3):
    off=1 if z>=0 else -1
    box("Recess",(x,y,z),(w+.19,h+.18,.143),INK,.032)
    box("Insulated glass",(x,y,z+off*.084),(w,h,.044),WINDOW)
    for i in range(1,panes):
        box("Glazing bar",(x+w*(i/panes-.5),y,z+off*.129),(.079,h,.087),ALLOY)
    for edge in (-1,1):
        stripe(x,y+edge*h*.5,z+off*.138,w+.25,.091,.16,ALLOY)


def duct(x,y,z,w=2.3,d=1.32,h=1.38):
    box("Air plant",(x,y+h*.5,z),(w,h,d),GALV,.075)
    stripe(x,y+h,z,w+.14,.12,d+.12,INK,.032)
    stripe(x,y+.13,z,w+.12,.21,d+.16,BASALT)
    stripe(x,y+h*.52,z+d*.5,w*.86,h*.63,.014,CHAR)
    for a in range(4):stripe(x,y+h*(.29+.144*a),z+d*.5+.036,w*.86,.058,.045,ALLOY)


def shutter(x,y,z,w,h,sign=1,number=None):
    box("Door rebate",(x,y+.5*h,z),(w+.39,h+.2,.22),INK)
    box("Roll up door",(x,y+.5*h,z+.132*sign),(w,h,.05),(SHEET,9))
    stripe(x,y+h,z+sign*.254,w+.64,.24,.49,DARK)
    for side in (-1,1):
        box("Seal",(x+side*(w*.5+.07),y+h*.5,z+.152*sign),(.15,h,.19),ALLOY)
        cylinder("Protection",(x+side*(w*.5+.32)),y-.13,z+.58*sign,.14,1.52,GOLD,8)
        cylinder("Marking",(x+side*(w*.5+.32)),y+1.02,z+.58*sign,.143,.20,INK,8)
    lamp(x,y+h+.09,z+.48*sign)
    for i in (-1,0,1):
        stripe(x+i*w*.25,y+2.,z+.176*sign,w*.17,.49,.032,INK)
        stripe(x+i*w*.25,y+2.,z+.204*sign,w*.14,.38,.032,WINDOW)
    if number is not None:
        text("%02d"%number,x,y+h+.93,z+.26*sign,1.31,w*.6,FONT,sign<0)


def warehouse(name,width,depth,eave,colour,top,passage=False,brand=''):
    module(name)
    w=width*.5
    d=depth*.5
    rise=width*.112
    bay=9.6 if passage else 0
    n=max(3,round(depth/8.))
    # Roof, standing seams and clerestory glazing.
    for sign in (-1,1):
        a,b=sign*(w+.55),-.077*sign
        outline=[(a,eave,-d-.77),(b,eave+rise,-d-.77),(b,eave+rise,d+.77),(a,eave,d+.77)]
        solid('Pitched roof',outline+[tuple((x,y-.245,z)) for x,y,z in outline],
              [(0,1,2,3),(7,6,5,4),(1,5,6,2),(0,4,5,1),(3,2,6,7),(0,3,7,4)],(top,5))
        for i in range(n*2+1):
            z=-d+depth*i/(n*2)
            beam("Roof ridge",(a,eave+.025,z),(0,eave+rise+.025,z),.115,.096,ALLOY)
        for i in range(1,n,2):
            z=-d+depth*(i+.28)/n
            beam("Roof light",(a*.75,eave+rise*.25+.16,z),(a*.28,eave+rise*.72+.16,z),1.65,.156,WINDOW)
        # Recessed plinth, battered wall, flashing, long side windows.
        box("Footing",(sign*(w-.38),-.36,0),(.86,2.52,depth+.2),BASALT)
        box("Metal siding",(sign*(w-.205),eave*.5,0),(.41,eave,depth),(colour,5))
        stripe(sign*(w+.11),eave-.19,0,.24,.41,depth+.87,DARK)
        stripe(sign*w,eave-2.27,0,.088,1.95,depth-.5,WINDOW)
        stripe(sign*w,eave-3.23,0,.16,.13,depth,COPPER)
        for z in (-d*.83,d*.83):
            cylinder("Rainwater stack",sign*(w+.134),-.48,z,.143,eave+.28,GALV,8)
        for i in range(n+1):
            z=-d+depth*i/n
            box("Truss column",(sign*(w+.036),eave*.49,z),(.32,eave*.99,.28),DARK)
            if i<n:
                stripe(sign*(w+.087),eave-2.27,z+depth/(2*n),.12,1.94,.115,SILVER)
                if passage:
                    x=sign*(w-.73)
                    box("Inner stanchion",(x,eave*.5,z),(.51,eave,.43),TRUSS)
                    beam("Corner truss",(x,eave-3,z),(x*.69,eave-.61,z),.22,.23,SHEET)
        pre=(width-bay)*.5
        for direction in (-1,1):
            x=direction*(bay+pre)*.5
            box("Portal return",(x,eave*.5,sign*(d-.23)),(pre,eave,.46),(colour,5))
            stripe(x,-.37,sign*d,pre,2.11,.15,CONCRETE)
            if pre>9.:
                shutter(x,0.,sign*(d+.1),min(7.4,pre*.64),5.24,sign)
        if passage:
            stripe(0,eave*.5+3.26,sign*(d-.17),bay+.037,eave-6.49,.47,(colour,5))
            for s in (-1,1):
                stripe(s*(bay*.5+.07),3.22,sign*(d+.14),.44,6.51,.34,(GOLD,10))
            stripe(0,6.68,sign*(d+.16),bay+.59,.33,.29,GOLD)
        z=sign*(d+.035)
        solid("Gable face",[(-w,eave-.05,z),(0,eave+rise,z),(w,eave-.05,z)],[(0,1,2)],(top,5))
        for x in (-w,w):
            beam('Gable edge',(x,eave,z+sign*.18),(0,eave+rise,z+sign*.18),.32,.34,ALLOY)
        if brand:
            stripe(0,eave-.58,z+sign*.32,width*.62,1.52,.17,SIGN)
            text(brand,0,eave-.57,z+sign*.42,1.42,width*.576,FONT,sign<0)
    for z in range(-int(d)+3,int(d),14):
        stripe(0,eave-.15,z,width-.7,.45,.27,TRUSS)
        if passage:
            for x in (-4.,4.):lamp(x,eave-.49,z,2.67)
    stripe(0,eave+rise,0,.69,.27,depth+1.65,SILVER)
    for z in (-d*.58,0,d*.58):
        cylinder("Ventilator",0,eave+rise-.1,z,.88,1.02,GALV,12)
        cylinder("Vent cap",0,eave+rise+.88,z,1.12,.18,INK,12)


def office():
    module("Dispatch")
    box("Foundation",(0,-.7,0),(31.,2.3,17.),BASALT)
    box("Core",(0,6.78,0),(30.,13.61,16.),CHALK,.09)
    for i in range(4):
        h=2.18+3.2*i
        for side in (-1,1):
            for x in (-11.,-5.67,0.,5.67,11.):
                if i==0 and x==0.:continue
                window(x,h,8.02*side,4.35,1.63)
            stripe(0,h+1.38,8.19*side,30.77,.27,.39,BASALT)
            stripe(15.*side,h,0,.136,1.73,11.96,WINDOW)
            stripe(15.15*side,h+1.38,0,.43,.27,16.,BASALT)
    for side in (-1,1):
        box("Dark lobby",(0,1.82,side*8.15),(5.09,3.54,.35),WINDOW)
        box("Canopy",(0,3.58,side*9.67),(7.13,.53,3.66),CHERRY,.12)
        for x in (-3.13,3.13):
            cylinder("Entrance",x,-.18,side*11.06,.13,3.81,SILVER)
        # Recessed double doors with a clear transom and kickplates. Keep
        # the concrete landings within the corridor protected by the columns.
        z=side*8.404
        for x in (-2.47,-1.37,0.,1.37,2.47):
            stripe(x,1.816,z,.086,3.376,.124,SHEET)
        stripe(0,2.816,z,5.07,.116,.14,ALLOY)
        stripe(0,.57,z,5.07,.279,.14,DARK)
        for x in (-.686,.686):
            stripe(x,.804,z+side*.053,1.281,.17,.054,SILVER)
            stripe(x,1.855,z+side*.062,1.29,.059,.03,CHERRY)
            for h in (1.29,1.916):
                pipe("Mount",(x*.34,h,z),(x*.34,h,z+side*.162),.023,SILVER,8)
            cylinder("Pull handle",x*.34,1.204,z+side*.162,.031,.800,ALLOY,9)
        for x in (-1.995,1.995):
            stripe(x,1.861,z+side*.078,.44,.53,.056,SIGN)
            for j in range(3):stripe(x,1.995-.073*j,z+side*.115,.303,.028,.017,FONT)
        stripe(0,3.296,9.76*side,6.821,.059,3.297,CHAR)
        for x in (-2.08,0.,2.08):lamp(x,3.207,9.688*side)
        text('D I S P A T C H',0.,3.577,side*11.533,.41,5.88,FONT,side<0)
        for x in (-3.13,3.13):
            cylinder("Collar",x,-.21,side*11.06,.182,.871,CHAR)
            cylinder("Collar",x,.603,side*11.06,.184,.071,SILVER)
        for x in (-14.33,14.33):
            cylinder("Storm drain",x,-.97,side*8.452,.116,14.56,SHEET,9)
            for y in range(1,14,3):
                cylinder("Pipe bracket",x,y,side*8.452,.142,.08,CHAR,9)
                stripe(x,y,side*8.227,.19,.075,.537,CHAR)
        for i in range(4):
            for j in range(-2,3):
                stripe(15.09*side,2.18+3.2*i,2.23*j,.119,1.769,.067,ALLOY)
    stripe(0,13.7,0,30.95,.49,17.,DARK)
    for i in range(3):duct(5.*i-3,13.87,1.31,3.5,2.1,1.87)
    for side in (-1,1):
        stripe(0,14.75,8.*side,17.4,2.5,.345,SIGN)
        text('BLACKSTONE',0,14.79,side*8.19,2.18,16.69,FONT,side<0)


def depot():
    module("Transfer")
    # Staggered saw-tooth roof and continuous inset clerestories.
    box("Tooth mill slab",(0,-.37,0),(66,2.,43),BASALT)
    box("Kiln hall",(0,6.9,0),(65,13.8,42),(COPPER,11))
    for j in range(5):
        x=j*13.-32.5
        a=[(x,13.74,-21.44),(x+12.88,18.3,-21.44),(x+12.88,13.74,-21.44)]
        solid('Saw tooth',a+[(u,h,-z) for u,h,z in a],[(2,1,0),(3,4,5),(0,1,4,3),(1,4,5,2)],SHEET)
        stripe(x+13.,16.,0.,.26,3.8,41.9,WINDOW)
        for z in range(-20,21,5):
            beam('Purlin',(x,13.88,z),(x+13.22,18.42,z),.17,.155,SILVER)
            stripe(x+13.13,16.,z,.205,4.35,.2,GALV)
        for side in (-1,1):
            window(x+6.6,10.48,21.03*side,10.,3.41,6)
            shutter(x+6.71,.21,side*21.14,8.,6.5,side,10+j)
            stripe(x+.11,6.96,side*21.19,.47,13.95,.49,CONCRETE)
            stripe(x+6.6,8.35,side*21.16,12.76,.46,.88,INK)
    for side in (-1,1):
        for z in range(-19,22,6):
            stripe(side*32.64,6.99,z,.42,14.,.52,CONCRETE)
        stripe(side*32.59,10.31,0.,.178,3.67,41.74,WINDOW)
        stripe(side*32.59,7.56,0.,1.45,.17,42.2,DARK)
    for i in range(3):
        cylinder("Stack",25.-7.*i,16.,13.,1.,7.-i,IRON)
        cylinder("Spark collar",25.-7.*i,22.-i,13.,1.12,.4,INK)


def shipping():
    for name,color in [('FreightRed',RED),('FreightTeal',MARINE),('FreightBlue',COBALT),('FreightIvory',WHITE)]:
        module(name)
        box("Intermodal",(0,1.3,0),(2.39,2.52,12.04),(color,5),.02)
        for x in (-1.186,1.186):
            for y in (.075,2.543):stripe(x,y,0,.112,.148,12.18,INK)
            for s in (-1.,1.):
                stripe(x,1.31,s*6.013,.129,2.56,.144,color)
                for y in (.098,2.519):
                    box("ISO corner casting",(x,y,6.021*s),(.138,.171,.187),GALV,.026)
        for s in (-1.,1.):
            for x in (-.58,.58):
                stripe(x,1.31,6.042*s,1.10,2.4,.08,color)
                for dx in (-.335,.335):
                    pipe("Locking bar",(x+dx,.169,s*6.12),(x+dx,2.477,s*6.12),.026,SILVER,6)
                stripe(x,.93,s*6.155,.46,.064,.082,DARK)
                stripe(x,2.12,s*6.147,.48,.25,.031,WHITE if color!=WHITE else MARINE)
        for side in (-1,1):
            stripe(side*1.204,1.86,-3.93,.017,.78,2.38,WHITE if color!=WHITE else DARK)
            for k in range(3):
                x=side*1.22
                z=-4.5+.47*k
                beam("Freight emblem",(x,1.56,z-.155),(x,2.13,z+.16),.15,.036,RED if color==WHITE else INK)
        for k in range(3):
            stripe(.0,2.567,-3.6+3.6*k,2.16,.045,.089,ALLOY)


def silos():
    module("Reservoir")
    cylinder("Concrete berm",0,-1.7,0,10.8,2.3,BASALT,32)
    cylinder("Shell",0,.5,0,9.98,15.2,(CHALK,12),36)
    cylinder("Roof",0,15.68,0,10.26,1.66,ALLOY,36,.12)
    cylinder("Hatch",0,17.1,0,1.65,.85,INK,16)
    for h in (1.,4.7,8.,11.4,15.48):
        cylinder("Band",0,h,0,10.12,.17,IRON,36)
    cylinder("Tank ID",0,9.,0,10.04,1.36,CHERRY,36)
    for level in (16.15,16.75):
        n=27
        ring=[(9.98*math.cos(a*math.tau/n),level,9.98*math.sin(a*math.tau/n)) for a in range(n)]
        for a,b in zip(ring,ring[1:]+ring[:1]):
            pipe("Guard",a,b,.055,GALV,6)
            if level<16.2:
                pipe("Stanchion",(a[0],level-.5,a[2]),(a[0],level+.66,a[2]),.052,IRON,6)
    for x in (-.46,.46):
        cylinder("Ladder",x,.53,10.68,.062,16.42,GOLD,6)
    for i in range(36):stripe(0,.71+i*.44,10.68,1.02,.054,.083,ALLOY)
    cylinder("Riser",-2.41,.4,10.15,.26,16.9,GALV)
    pipe("Breather",(-2.41,17.08,10.15),(-2.41,17.08,7.12),.25,GALV)
    module("Kiln")
    cylinder("Stack base",0,-1.85,0,5.25,8.,BASALT)
    cylinder("Masonry",0,4.5,0,4.23,66.,(IRON,11),24,.53)
    for i in range(5):
        y=41.+6.*i
        cylinder("Chimney stripe",0,y,0,4.34-.031*(y-4.5),4.,WHITE,24,.968)
    for y in (16.,37.,60.,70.):
        r=4.34-.031*(y-4.5)
        cylinder("Service gallery",0,y,0,r+.82,.28,INK,24)
        cylinder("Safety rim",0,y+.87,0,r+.76,.17,OCHRE,24)
        for j in range(12):
            q=math.tau*j/12.
            cylinder("Stanchion",(r+.69)*math.cos(q),y,(r+.69)*math.sin(q),.065,1.04,DARK,5)
    cylinder("Flue",0,70.5,0,2.36,.74,TAR,24)
    cylinder("Beacon",0,71.1,1.98,.17,.43,EMERGENCY,8)
    module("BatchPlant")
    for x in (-4.2,4.2):
        cylinder("Tin drum",x,8.,0,3.9,23.,(SILVER,5),20)
        cylinder("Silo funnel",x,3.8,0,.75,4.26,DARK,20,5.2)
        cylinder("Silo cone",x,30.97,0,4.12,2.12,SHEET,20,.17)
        cylinder("Silo band",x,23.,0,3.97,2.8,OCHRE,20)
        for h in (14.,19.,25.,30.73):
            cylinder("Belt",x,h,0,4.03,.22,INK,20)
        for edge in (-1,1):
            for face in (-1,1):
                stripe(x+edge*2.7,4.35,face*2.7,.32,10.63,.32,IRON)
                beam("Lateral brace",(x-2.7*edge,.21,face*2.7),(x+2.7*edge,7.23,face*2.7),.21,.19,TRUSS)
    stripe(0,32.8,.0,14.4,.4,2.1,IRON)
    for s in (-1,1):rails(.0,32.95,1.*s,14.4)
    for i in (-1,1):
        cylinder("Bulk riser",.35*i,-1.1,5.55,.14,35.,DARK)
    for y in range(33):stripe(0,y,5.61,.91,.08,.28,GOLD)


def station():
    module("Charge")
    box("Roof",(0,6.09,0),(44.,.91,23.),WHITE,.15)
    for k in (-1.,1.):
        stripe(0,6.17,k*11.54,44.22,.81,.26,CHERRY,.077)
        stripe(0,5.772,k*11.52,44.03,.065,.37,LIGHT,.016)
        stripe(0,6.18,k*11.722,14.4,.91,.16,SIGN,.043)
        text('MOTERRAIN  /  ENERGY',0,6.14,11.817*k,1.06,13.9,FONT,k<0)
        stripe(22.*k,6.13,0,.25,.79,22.94,CHERRY)
        for j in (-16,-10,-4.,4.,10.,16.):
            lamp(j,5.557,k*6.95,2.14)
    # Recessed soffit, drainage rim and long roof joints. The canopy is
    # supported by the same four service islands that the car collides with.
    for z in range(-10,11,2):
        stripe(0,5.63,z,43.81,.036,.018,ALLOY)
    for x in range(-20,21,4):
        stripe(x,5.632,0,.03,.021,22.72,ALLOY)
    for s in (-1,1):
        stripe(0,6.534,s*11.47,44.08,.085,.141,ALLOY,.021)
        stripe(0,5.701,s*11.468,44.045,.076,.152,CHAR)
        stripe(s*21.84,5.633,.0,.189,.083,22.87,CHAR,.015)
    for k,x in enumerate((-15.,-5.,5.,15.)):
        ev=k==3
        lacquer=(MARINE,7) if ev else CHERRY
        box("Raised island",(x,.107,.0),(2.07,.364,14.89),BASALT,.163)
        stripe(x,.216,0,1.98,.144,14.57,CHALK,.069)
        box("Service riser",(x,3.04,0),(1.01,5.51,1.86),SILVER,.082)
        box("Suspended collar",(x,5.55,0),(1.42,.259,4.35),WHITE,.063)
        for side in (-1.,1.):
            stripe(x+side*.506,3.119,0,.049,4.836,1.78,(ALLOY,9))
            stripe(x+side*.499,1.041,0,.079,1.5,1.84,DARK)
            for y in (.37,1.738,3.67,5.341):
                stripe(x+side*.538,y,0,.038,.045,1.83,TRUSS)
            # Fire extinguisher, hanger, bottle neck and pull handle.
            cx=x+.697*side
            box("Bottle saddle",(x+side*.56,.981,0),(.163,.88,.329),CHERRY,.026)
            cylinder("Extinguisher",cx,.492,0,.123,.674,CHERRY,16)
            cylinder("Shoulder",cx,1.166,0,.123,.062,CHERRY,16,.47)
            cylinder("Collar",cx,1.23,0,.041,.086,SILVER,10)
            cylinder("Instructions",cx,.795,0,.125,.177,WHITE,16)
            for y in (.684,1.076):
                cylinder("Cradle",cx,y,0,.126,.024,DARK,12)
            stripe(cx,1.31,-.063,.059,.044,.217,INK,.011)
        for s in (-1.,1.):
            stripe(x,2.966,1.467*s,1.08,4.976,.83,lacquer,.084)
            box("Plinth",(x,.483,s*1.467),(1.09,.39,.883),DARK,.046)
            stripe(x,5.186,1.467*s,1.1,.105,.863,SILVER,.029)
            z=3.952*s
            # Recessed steel base, folded enamel doors and edge seals.
            box("Dispenser base",(x,.373,z),(1.49,.20,1.197),INK,.04)
            box("Service panel",(x,.924,z),(1.42,.924,1.14),lacquer,.034)
            box("Panel cap",(x,1.385,z),(1.427,.057,1.148),TRUSS,.012)
            box("Meter surround",(x,1.857,z),(1.4,.898,1.13),WHITE,.058)
            box("Hood",(x,2.304,z),(1.54,.166,1.24),INK,.036)
            box("Top rail",(x,2.386,z),(1.48,.041,1.206),ALLOY,.01)
            stripe(x,2.215,z,.068,.046,1.149,WHITE)
            for side in (-1.,1.):
                stripe(x+.723*side,1.761,z,.069,.471,.707,CHAR,.026)
                stripe(x+.731*side,1.858,z,.078,.297,.681,TRUSS,.024)
                stripe(x+.776*side,2.027,z,.091,.045,.749,CHAR,.022)
                stripe(x+.726*side,2.158,z,.052,.026,.841,LIGHT,.008)
                stripe(x+.715*side,.486,z,.037,.106,1.098,SILVER,.009)
                stripe(x+.707*side,.628,z,.018,.136,.8,TRUSS)
                for t in (1.,-1.):
                    stripe(x+.709*side,.928,z+t*.543,.023,.803,.036,ALLOY,.006)
                # The curved two-sided hose in handwork.py terminates here.
                stripe(x+.715*side,1.498,z-.312*s,.059,.221,.142,CHAR,.016)
                cylinder("Bollard",x+.62*side,.158,6.67*s,.14,1.145,GOLD,14)
                cylinder("Reflector",x+.62*side,.96,6.67*s,.143,.14,CHAR,14)
                cylinder("Foot collar",x+.62*side,.287,6.67*s,.176,.085,TRUSS,12)
                cylinder("Cap",x+.62*side,1.303,6.67*s,.139,.032,INK,14,.91)
    module("Pylon")
    stripe(0,5.98,0,2.98,12.23,.87,CHERRY,.21)
    box("Sign face",(0,8.711,0),(4.85,6.15,1.29),SIGN,.24)
    for s in (-1.,1.):
        text('MOTERRAIN',0,10.64,.69*s,1.38,3.92,FONT,s<0)
        text('ENERGY',0,9.59,.67*s,.77,4.37,FONT,s<0)
        stripe(0,8.766,s*.65,4.3,.174,.059,CHERRY)
        for i,k in enumerate(['95','98','EV']):
            text(k,-s*.77,8.094-i*.776,.678*s,.85,1.75,WHITE,s<0)
            stripe(s*.89,8.094-i*.776,s*.664,1.09,.34,.09,[GOLD,CHERRY,MINT][i])


def airport():
    module("Tower")
    # Octagonal flared glasshouse on a reinforced riser.
    box("Base",(0,1.93,0),(13.72,6.18,13.72),BASALT,.46)
    cylinder("Shaft",0,4.6,0,5.65,26.8,CHALK,8,.69)
    for i in range(6):
        cylinder("Riser belt",0,6.15+i*3.86,0,5.72-i*.27,.415,TILE,8)
    cylinder("Dark base",0,28.36,0,4.78,4.6,DARK,8,1.896)
    cylinder("Gallery",0,32.88,0,9.24,.63,WHITE,8)
    cylinder("Tower glass",0,33.42,0,7.19,4.63,WINDOW,8,1.221)
    cylinder("Sunshade",0,38.04,0,9.67,.67,INK,8)
    cylinder("Upper rim",0,38.64,0,9.5,.51,CHERRY,8)
    cylinder("Machine room",0,39.04,0,5.14,2.27,SHEET,8)
    cylinder("Radome",0,41.28,0,1.59,1.74,WHITE,12,.57)
    for i in range(8):
        a,b=i*.25*math.pi,(i+1)*.25*math.pi
        def at(r,y,t=a):return (r*math.cos(t),y,r*math.sin(t))
        beam("Glass post",at(7.21,33.43),at(8.82,38.08),.21,.19,ALLOY)
        for h in (34.08,34.57):
            pipe("Rail",at(9.03,h),at(9.03,h,b),.047,GALV,6)
        cylinder("Rail",at(9.03,0)[0],33,at(9.03,0)[2],.085,1.59,INK,6)
    for i in (-2.72,1.82):
        cylinder("Aerial",i,41.,2.,.13,5.96,GALV,8,.33)
        cylinder("Beacon",i,46.84,2.,.13,.37,EMERGENCY,8)
    module("Trainer")
    # K-4. Loft independent elliptical skins around the club trainer's
    # centreline. Wing sections carry camber, dihedral and rounded tips.
    def loft(name,rings,c,flip=False,cap=True):
        n=len(rings[0])
        verts=[p for section in rings for p in section]
        faces=[]
        for j in range(len(rings)-1):
            for i in range(n):
                b=j*n
                faces.append((b+i,b+(i+1)%n,b+n+(i+1)%n,b+n+i))
        smooth=len(faces)
        if cap:faces+=[tuple(reversed(range(n))),tuple(range(len(verts)-n,len(verts)))]
        if flip:faces=[f[::-1] for f in faces]
        ob=solid(name,verts,faces,c)
        for k in range(smooth):ob.data.polygons[k].use_smooth=True
        return ob
    def rings(seq,n,stem=.0):
        return [[(math.cos(i*math.tau/n)*w+stem,h+math.sin(i*math.tau/n)*r,z)
                 for i in range(n)] for z,w,r,h in seq]
    stations=[(-5.41,.054,.072,1.77),(-5.19,.146,.242,1.77),
              (-4.2,.209,.346,1.744),(-3.17,.339,.442,1.699),
              (-2.17,.508,.566,1.674),(-1.19,.666,.637,1.667),
              (-.36,.726,.697,1.66),(1.2,.712,.698,1.666),
              (1.81,.676,.649,1.672),(3.22,.557,.536,1.653),
              (3.712,.502,.49,1.637),(4.08,.369,.34,1.621)]
    loft("Monocoque",rings(stations,28),WHITE)
    canopy=[(-2.218,.091,.103,2.1),(-1.586,.303,.286,2.194),
            (-1.099,.461,.421,2.249),(-.39,.583,.537,2.258),
            (.541,.574,.538,2.249),(.89,.51,.493,2.249),
            (1.489,.364,.326,2.206),(1.91,.191,.209,2.051)]
    loft("Tinted bubble",rings(canopy,28),WINDOW)
    for station in [2,3,5,6]:
        z,w,h,b=canopy[station]
        rear=(z-.035,w+.019,h+.021,b)
        front=(z+.037,w+.016,h+.019,b)
        loft("Canopy bow",rings([rear,front],24),INK,cap=False)
    for side in (-1.,1.):
        # A continuous stripe following the actual curvature of the fuselage.
        for bottom,top,paint in [(.002,.176,CHERRY),(-.145,-.079,INK)]:
            if side<0:bottom,top=math.pi-top,math.pi-bottom
            pairs=[((w+.012)*math.cos(t),h+(r+.012)*math.sin(t),z)
                   for z,w,r,h in stations for t in (bottom,top)]
            solid("Coachline",pairs,[(2*i,2*i+1,2*i+3,2*i+2)
                  for i in range(len(stations)-1)],paint)
        for j in ([7,10] if side==1. else []):
            z,w,h,b=stations[j]
            loft("Cowl joint",rings([(z-.013,w+.014,h+.013,b),
                    (z+.013,w+.014,h+.013,b)],24),SHEET,cap=False)
        pipe("Exhaust",(side*.276,1.375,3.54),(side*.529,1.267,3.02),.085,TRUSS,12,.84)
        pipe("Exhaust opening",(side*.529,1.267,3.02),(side*.536,1.264,3.003),.059,CHAR,12)
        for x in range(4):
            beam("Cooling fin",(side*(.527+x*.011),1.53,3.68-x*.132),
                 (side*(.532+x*.012),1.626,3.596-x*.132),.026,.061,INK)
    loft("Reduction nose",rings([(4.061,.393,.364,1.62),(4.189,.292,.292,1.62)],22),CHAR)
    loft("Spinner",rings([(4.19,.291,.291,1.62),(4.31,.284,.284,1.62),
        (4.477,.237,.237,1.62),(4.594,.159,.159,1.62),(4.67,.033,.033,1.62)],24),CHERRY)
    for j in range(3):
        theta=.417+j*math.tau/3.
        def blade(r,a,z):
            return (math.cos(theta)*r-math.sin(theta)*a,
                    1.62+math.sin(theta)*r+math.cos(theta)*a,4.237+z)
        def chord(r,w,t):
            return [blade(r,v*w,u*.022+v*t) for u,v in
                    [(0.,1.),(.83,.43),(1.,-.37),(.0,-1.),(-.78,-.31),(-.69,.55)]]
        loft("Carbon blade",[chord(*k) for k in
             [(.205,.051,.041),(.575,.123,.039),(.87,.111,.025),(1.215,.065,.016)]],INK)
        loft("Safety tip",[chord(1.216,.066,.016),chord(1.29,.061,.011),chord(1.321,.042,.008)],GOLD)

    def profile(axis,c,front,span,rise,thickness):
        def station(t):
            # Leading edge is +Z. End the section with a finite trailing lip.
            distance=.5*(1.-math.cos(t))
            camber=.012*span*math.sin(math.pi*distance)
            r=math.sqrt(max(0.,distance))
            depth=thickness*span*5.*(.2969*r-.126*distance-.3516*distance**2+
                                      .2843*distance**3-.1015*distance**4)
            offset=camber+depth*(1. if t<math.pi else -1.)
            if axis=="v":return (offset,c,front-distance*span)
            return (c,rise+offset,front-distance*span)
        return [station(k*math.pi/12) for k in range(24)]
    for s in (-1.,1.):
        for rear in (False,True):
            if rear:
                data=[(0.,-3.54,1.746,1.06,.124),(1.444,-3.92,1.821,.934,.119),
                      (2.31,-4.15,1.89,.748,.115),(2.57,-4.286,1.904,.511,.11),
                      (2.65,-4.439,1.916,.203,.07)]
            else:
                data=[(0.,1.82,1.349,2.51,.153),(.74,1.82,1.349,2.51,.146),
                      (1.79,1.77,1.364,2.334,.13),(4.907,1.46,1.572,1.873,.121),
                      (6.15,1.265,1.683,1.61,.109),(6.387,1.164,1.724,1.454,.106),
                      (6.545,.825,1.753,.789,.089),(6.566,.581,1.783,.309,.06)]
            rings2=[profile("h",x*s,front,span,y,h) for x,front,y,span,h in data]
            tip=2 if rear else 4
            loft("Stabiliser" if rear else "Wing",rings2[:tip+1],WHITE,flip=s>0)
            loft("Capped edge",rings2[tip:],(CHERRY,0),flip=s>0)
            for x1,x2 in zip(data[:tip],data[1:tip+1]):
                def hinge(rows):
                    x,f,y,ch,h=rows
                    return (s*x,y+.034*ch*h/.099,f-.815*ch)
                pipe("Hinge line",hinge(x1),hinge(x2),.011 if not rear else .008,ALLOY,6)
            if not rear:
                pipe("Position light",(6.43*s,1.747,.949),(6.46*s,1.75,1.156),
                     .064,EMERGENCY if s>0 else (MINT,4),12,.73)
                stripe(3.507*s,1.582,1.489,.536,.085,.141,INK,.027)
                stripe(3.507*s,1.582,1.559,.446,.057,.127,LIGHT,.015)
        for t in (1.21,1.88):
            beam("Step",(s*.573,1.381,.27),(s*t,1.09,-.412),.046,.048,DARK)
        beam("Boarding grip",(s*1.21,1.09,-.412),(s*1.88,1.09,-.412),.074,.095,INK)
    vertical=[profile("v",*row) for row in
              [(1.71,-3.426,1.936,0.,.148),(2.42,-4.121,1.243,0.,.134),
               (3.349,-4.788,.624,0.,.112),(3.75,-4.917,.487,0.,.111),
               (3.828,-5.052,.246,0.,.096)]]
    loft("Fin",vertical[:3],(CHERRY,0))
    loft("Rudder cap",vertical[2:],WHITE)
    pipe("Fin beacon",(0.,3.795,-5.118),(0.,3.855,-5.118),.044,EMERGENCY,10)
    pipe("Air data",(-4.123,1.483,1.59),(-4.123,1.534,2.325),.017,TRUSS,8)
    for x,z in [(-1.47,-.39),(1.47,-.39),(0.,3.12)]:
        s=1 if x>=0. else -1
        radius=.31 if x else .246
        hub=radius-.018
        foot=(x-s*.146,hub+.162,z-.11)
        pipe("Compression leg",(x*.34,1.39,z+.332),foot,.079,WHITE,12,.87)
        pipe("Torque link",foot,(x*.359,1.143,z-.398),.029,TRUSS,8)
        pipe("Piston rod",foot,(x-s*.146,hub,z),.054,ALLOY,12)
        pipe("Journal",(x-.171,hub,z),(x+.168,hub,z),.081,TRUSS)
        seq=[(-.119,.61),(-.113,.86),(-.082,.97),(-.054,1.),(.054,1.),(.082,.97),(.113,.86),(.119,.61)]
        rolling=[[(x+a,hub+radius*r*math.cos(j*math.tau/24),z+radius*r*math.sin(j*math.tau/24)) for j in range(24)] for a,r in seq]
        loft("Rolling stock",rolling,RUBBER)
        pipe("Forging",(x-.125,hub,z),(x+.125,hub,z),.55*radius,ALLOY,16)
        pipe("Cutout",(x-.133,hub,z),(x+.133,hub,z),.37*radius,TRUSS,18)
        pipe("Hub cap",(x-.14,hub,z),(x+.14,hub,z),.28*radius,WHITE,14)
        if x:
            for t in (-1.,1.):stripe(x,.051,z+t*.307,.39,.148,.157,OCHRE,.024)


def wheels(x,y,z,r):
    s=1 if x>0 else -1
    # Revolved off-road casing with rounded shoulder and recessed hub.
    lip=[(-.38,.503),(-.38,.77),(-.346,.88),(-.303,.948),(-.21,.984),
         (.21,.984),(.303,.948),(.346,.88),(.38,.77),(.38,.613),(.33,.56)]
    n=32
    def point(dx,rad,a):return (x+s*dx*r,y+rad*r*math.cos(a),z+rad*r*math.sin(a))
    def ring(a):return [point(dx,rad,a) for dx,rad in lip]
    def plate(start,end,diam,c,t=1.,count=24):
        pipe("Axle",(x+s*r*start,y,z),(x+s*r*end,y,z),diam*r,c,count,t)
    count=len(lip)
    verts=[p for j in range(n) for p in ring(j*math.tau/n)]
    faces=[]
    for j in range(n):
        a,b=j*count,((j+1)%n)*count
        for k in range(count-1):
            f=(a+k,b+k,b+k+1,a+k+1)
            faces.append(f if s>0 else f[::-1])
    casing=solid("Radial tyre",verts,faces,RUBBER)
    for p in casing.data.polygons:p.use_smooth=True
    for j in range(n):
        a=(j+.37)*math.tau/n
        for k in (-1,1):
            # Two short swept tread blocks avoid long rectangular bars.
            beam("Tread block",point(k*.026,.983,a-.04),point(k*.293,.965,a+.043),.082*r,.104*r,CHAR)
    plate(-.35,.33,.559,DARK)
    plate(.32,.384,.609,ALLOY)
    plate(.382,.394,.57,OCHRE)
    plate(.393,.401,.481,TRUSS)
    plate(.40,.417,.352,GOLD)
    plate(.415,.441,.214,OCHRE,.831,16)
    for j in range(10):
        a=j*math.tau/10.
        pipe("Lug",point(.407,.287,a),point(.44,.287,a),r*.034,INK,6)
        pipe("Bore",point(.388,.523,a+.267),point(.402,.523,a+.267),r*.038,CHAR,8)
    plate(.437,.458,.105,DARK,.62,12)


def earthworks():
    module('Hauler')
    box("Ladder chassis",(0,1.57,.14),(3.8,.99,8.35),DARK,.2)
    for x in (-2.17,2.17):
        for z in (-2.47,2.68):wheels(x,1.31,z,1.32)
        box("Hopper wall",(x,3.85,-1.23),(.33,2.41,6.86),OCHRE,.17)
        for j in range(5):stripe(x*1.091,3.81,-3.77+j*1.21,.16,2.07,.15,GOLD)
        stripe(x,4.98,-1.3,.49,.24,7.29,GOLD)
    stripe(0,2.71,-1.52,4.58,.44,6.55,DARK)
    stripe(0,4.04,-4.61,4.58,2.07,.29,GOLD)
    stripe(0,3.72,2.04,4.58,2.62,.26,GOLD)
    box("Engine deck",(0,3.02,3.15),(4.61,1.04,2.55),OCHRE,.12)
    box("Cab glass",(-1.07,4.21,3.14),(1.86,1.55,1.89),WINDOW,.14)
    stripe(-1.04,4.93,3.18,2.22,.25,2.21,GOLD)
    stripe(0,5.31,2.93,5.34,.33,4.,GOLD)
    stripe(0,2.49,4.49,3.7,1.57,.27,CHAR,.11)
    for i in range(5):stripe(0,1.99+i*.223,4.645,3.51,.074,.071,SHEET)
    for x in (-1.96,1.96):
        lamp(x,3.23,4.59,.589)
        stripe(x,2.05,4.66,.19,1.99,.21,DARK)
    rails(.16,3.48,4.34,4.61,.71)
    # Paired rear discharge cylinders, an intake stack, punched radiator
    # shell and a separate service ladder all share the chassis datum.
    for sign in (-1,1):
        for z in (-2.47,2.68):
            pipe("Final drive",(0.,1.301,z),(2.17*sign,1.301,z),.38,DARK,10)
            box("Wheel lip",(2.221*sign,2.759,z),(1.04,.14,2.603),INK,.052)
        pipe("Body lift",(1.476*sign,1.187,.458),(1.476*sign,2.59,-1.853),.167,GOLD,9)
        pipe("Piston",(1.476*sign,2.59,-1.853),(1.476*sign,2.838,-2.31),.109,ALLOY,9)
        box("Fuel compartment",(2.141*sign,1.605,.123),(.696,1.35,1.927),OCHRE,.148)
        for z in [-.522,.754]:
            stripe(2.499*sign,1.62,z,.082,1.361,.115,TRUSS)
        stripe(2.486*sign,1.69,.13,.057,.471,.882,INK)
        for t in range(3):stripe(2.534*sign,1.525+.134*t,.132,.093,.045,.821,SHEET)
        # Angled ribs brace the beveled spill plates at the rear.
        for j in range(5):
            z=-3.77+j*1.21
            beam("Bolster",(sign*2.347,3.94,z),(sign*2.16,2.678,z-.665),.152,.178,OCHRE)
        for z in (-3.306,-2.02,-.891,.243):
            stripe(2.367*sign,3.316,z,.081,.162,.716,(CHERRY,5))
            stripe(2.404*sign,3.316,z-.237,.02,.162,.217,WHITE)
        stripe(sign*1.737,2.828,-4.786,.847,.316,.171,CHAR)
        for j in range(3):
            stripe(sign*(1.498+j*.253),2.831,-4.873,.186,.166,.064,[EMERGENCY,RED,WHITE][j])
        beam("Bar",(sign*2.047,1.796,-4.014),(sign*2.071,2.681,-4.404),.126,.2,DARK)
        stripe(sign*2.077,1.457,-3.894,1.126,1.723,.112,RUBBER)
        for y in (3.569,4.846):
            stripe(1.151*sign,y,-4.785,2.25,.134,.103,OCHRE)
        stripe(sign*1.147,3.612,4.107,2.143,.164,.802,TRUSS)
        for z in (2.477,3.411,4.28):cylinder("Post",sign*2.241,3.602,z,.039,.717,GOLD,7)
        for y in (3.947,4.293):
            pipe("Rail",(sign*2.241,y,2.475),(sign*2.241,y,4.333),.045,GOLD,8)
        stripe(sign*1.887,2.933,4.667,.756,.351,.231,INK,.06)
        for x in (1.694,2.057):
            pipe("Headlamp",(sign*x,2.943,4.758),(sign*x,2.943,4.813),.119,LIGHT,10)
        stripe(sign*1.17,1.438,4.666,.621,.192,.261,OCHRE)
        if sign>0:
            stripe(1.218,4.071,3.99,1.547,.862,.178,CHAR,.048)
            for i in range(5):stripe(1.219,3.764+i*.15,4.091,1.524,.043,.051,SHEET)
    for x in (-2.,-.137):stripe(x,4.216,4.08,.115,1.387,.161,OCHRE)
    for z in (2.33,3.511):stripe(-1.986,4.225,z,.099,1.379,.128,OCHRE)
    for x in (-.897,-1.814):
        beam("Wiper",(x,3.711,4.128),(x+.37,4.147,4.128),.022,.028,CHAR)
        beam("Squeegee",(x-.09,4.077,4.163),(x+.63,4.231,4.163),.043,.021,CHAR)
    pipe("Arm",(-1.851,4.69,3.54),(-2.482,4.693,3.932),.054,INK,7)
    box("Mirror",(-2.488,4.464,3.923),(.283,.576,.187),CHAR,.051)
    for x in (.574,1.05,1.55):
        cylinder("Upright",x,3.59,2.94,.168,1.34,TRUSS,10)
        cylinder("Filter",x,4.452,2.94,.203,.403,CHAR,10)
        cylinder("Rain cap",x,4.857,2.94,.223,.097,ALLOY,10)
    for x in (.232,.901):
        beam("Ladder",(x,.489,4.986),(x,3.534,4.511),.101,.075,GOLD)
        stripe(x,1.552,4.677,.072,.062,.357,CHAR)
        cylinder("Handrail",x,3.544,4.512,.036,.676,OCHRE,7)
    for i in range(9):stripe(.566,.613+.338*i,4.963-.0525*i,.69,.067,.13,ALLOY)
    for x in range(-7,8):stripe(x*.223,2.479,4.628,.026,1.48,.036,DARK)
    stripe(-.996,2.427,4.692,1.023,.376,.05,CHAR)
    text('B S V',-.996,2.421,4.723,.292,.851,GOLD,equipment=True)
    stripe(0,5.452,3.287,4.818,.113,2.314,OCHRE,.051)
    module("Digger")
    for x in (-1.304,1.304):
        box("Crawler",(x,.56,0),(.891,1.07,4.89),RUBBER,.23)
        for z in [i*.34-2.2 for i in range(14)]:
            stripe(x,1.03,z,.931,.18,.246,SHEET)
            stripe(x,.126,z,.931,.19,.246,SHEET)
        for z in (-1.8,-.9,0.,.9,1.8):pipe("Bogie",(x-.51,.54,z),(x+.51,.54,z),.444,DARK)
    cylinder("Turntable",0,.66,0,1.372,.83,DARK)
    box("Counterweight",(0,1.97,-.41),(3.87,1.21,3.93),GOLD,.26)
    stripe(0,1.93,-2.36,3.62,.85,.047,CHAR)
    text('B S V',0,1.94,-2.404,.705,3.12,FONT,True,equipment=True)
    box("Cab",(-1.14,3.21,.539),(1.47,1.683,2.18),WINDOW,.16)
    stripe(-1.14,4.06,.54,1.65,.21,2.41,GOLD)
    for s in (-1,1):
        for z in (-.442,1.443):stripe(-1.138+.64*s,3.197,z,.106,1.739,.103,CHAR)
        stripe(1.938*s,1.99,-.899,.024,.591,1.681,TRUSS)
        for j in range(6):stripe(1.974*s,2.008,j*.199-1.511,.043,.558,.073,OCHRE)
        for z in (-1.8,-.9,0.,.9,1.8):
            x=s*1.871
            pipe("Hub",(x,.54,z),(x+s*.065,.54,z),.207,SHEET,9)
            pipe("Bearing",(x+s*.043,.54,z),(x+s*.09,.54,z),.091,COPPER,8)
    cylinder("Beacon seat",-1.126,4.082,-.035,.166,.163,TRUSS)
    cylinder("Beacon",-1.126,4.22,-.035,.118,.165,ORANGE)
    cylinder("Exhaust",1.24,2.51,-1.45,.14,1.21,DARK,10)
    joints=[(.42,2.33,.68),(.42,5.73,2.91),(.42,7.12,6.32),(.42,1.33,7.21)]
    for a,b in zip(joints,joints[1:]):
        beam("Arm",a,b,.58,.75,GOLD)
        pipe("Pivot",(a[0]-.42,a[1],a[2]),(a[0]+.42,a[1],a[2]),.32,INK)
    for x in (-.03,.86):
        pipe("Hydraulic ram",(x,2.009,1.55),(x,4.57,2.83),.138,INK,10)
        pipe("Cylinder",(x,4.57,2.83),(x,5.74,3.36),.098,SILVER,10)
        pipe("Hydraulic ram",(x,6.12,3.91),(x,7.03,5.),.168,INK,10)
        pipe("Cylinder",(x,7.03,5.),(x,7.18,6.49),.092,SILVER,10)
    box("Bucket",(.42,.812,7.02),(1.96,1.52,1.16),BASALT,.26)
    for j in range(5):stripe(j*.43-.44,.17,6.16,.25,.26,1.1,COPPER)


def frame_works():
    module("Skeleton")
    for x in range(-18,19,9):
        for z in (-12.,0.,12.):
            box("Concrete column",(x,11.38,z),(.88,24.85,.88),CONCRETE,.075)
            box("Footing",(x,.18,z),(1.82,1.,1.82),BASALT,.047)
            for i in (-1,1):
                for j in (-1,1):
                    cylinder("Reinforcement",x+i*.24,23.53,z+j*.24,.034,1.42+.4*j,COPPER,5)
    for y in (4.72,9.39,14.06,18.73,23.4):
        box("Deck",(0,y,0),(38.,.49,26.),TILE,.077)
        for x in range(-18,19,9):
            stripe(x,y-.31,0.,.79,.65,25.69,CONCRETE)
        for i in (-1.,1.):
            stripe(0,y-.31,i*12.,37.62,.69,.79,CONCRETE)
        if y>13:
            rails(0,y+.23,12.76,37.76)
    box("Lift core",(-13.5,12.,-5.),(6.76,26.,8.31),CHALK,.125)
    for i in range(5):
        stripe(-13.5,i*4.68+1.6,-.83,2.96,3.088,.14,DARK)
    module("Bent")
    box("Shoe",(0,-.17,0),(6.09,2.09,7.1),BASALT,.13)
    for side in (-1,1):
        box("Abutment",(0,9.69,side*1.61),(2.053,19.635,2.3),CONCRETE,.154)
        for z in (-2.46,2.46):stripe(side*1.045,9.693,z,.104,19.55,.22,CHALK)
        beam("Brace",(0.,14.1,side*1.62),(0.,19.27,side*6.28),1.98,1.49,TILE)
    box("Pier cap",(0,19.64,0),(3.9,1.62,15.46),CHALK,.117)
    for i in range(5):
        box("Bearing pad",(0,20.54,i*3.-6.),(1.38,.29,1.31),INK,.1)
    module("TowerCrane")
    stripe(0,.27,0,8.03,1.51,7.97,DARK)
    for x in (-1.34,1.34):
        for z in (-1.34,1.34):
            stripe(x,24.67,z,.22,49.34,.22,GOLD)
        for j in range(16):
            y=1.+j*3.
            for k in (-1.,1.):
                beam("Tower lattice",(x,y,1.34*k),(x,y+3.,-1.34*k),.139,.129,OCHRE)
                beam("Tower lattice",(k*1.34,y,x),(-k*1.34,y+3.,x),.126,.14,GOLD)
            stripe(x,y,0,.19,.17,2.65,GOLD)
            stripe(0,y,x,2.65,.17,.19,OCHRE)
    cylinder("Bearing",0,49.,0,2.48,1.33,DARK,12)
    stripe(14.,50.29,0,64.,.58,3.62,GOLD)
    for side in (-1,1):
        stripe(14.,52.55,side*1.43,64.,.22,.22,GOLD)
        for i in range(-6,15):
            beam("Jib diagonal",(i*3.,50.42,side*1.43),(i*3.+1.5,52.59,side*1.43),.143,.15,OCHRE)
            beam("Jib diagonal",(i*3.+1.5,52.59,side*1.43),(i*3.+3.,50.42,side*1.43),.145,.151,OCHRE)
        for direction in (-1,1):
            beam("Kingpost",(3.*direction,50.43,side*1.27),(.0,59.,side*.29),.313,.33,GOLD)
            pipe("Stay",(0,59.,side*.29),(-16. if direction<0 else 41.,52.65,side*1.44),.073,CHAR,6)
    stripe(-15.,50.79,.0,5.68,4.38,4.,CONCRETE,.21)
    box("Operators pod",(2.75,50.87,2.85),(2.5,2.68,2.43),WINDOW,.25)
    stripe(2.75,52.24,2.85,2.74,.35,2.63,WHITE)
    for x in (24.,24.78):
        cylinder("Hoist line",x,28.,0,.041,22.58,DARK,5)
    stripe(24.4,28.,0,1.5,1.75,1.53,(GOLD,10),.28)
    cylinder("Beacon",0.,58.91,0.,.19,.48,EMERGENCY,6)


def quarry_and_lakeside():
    module("Belt")
    for x in (-1.6,1.6):
        for h in (.18,2.1):
            stripe(x,h,0,.197,.193,31.2,OCHRE)
        for k in range(-5,5):
            beam("Conveyor truss",(x,.14,k*3.1),(x,2.1,k*3.1+3.),.135,.173,GOLD)
            beam("Conveyor truss",(x,2.1,k*3.1),(x,.14,k*3.1+3.),.129,.14,IRON)
            pipe("Roller",(-1.6,.59,k*3.1),(1.6,.59,k*3.1),.177,SHEET)
    stripe(0,.71,0,2.43,.17,31.18,RUBBER)
    for k in (-1,1):
        for h in (-1,1):
            beam('Post',(1.31*k,-12.,12.19*h),(1.31*k,.013,12.19*h),.24,.24,IRON)
        beam("Rear brace",(-1.34,-11.68,12.19*k),(1.33,-.1,12.19*k),.16,.192,OCHRE)
    for s in (-1,1):
        for rail in (.41,1.27):
            stripe(s*1.6,rail,0,.098,.098,31.2,IRON)
        for i in range(5):stripe(s*1.6,1.,i*6.2-12.4,.123,2.1,.117,GOLD)
        for k in (-1,1):
            box("Anchor",(1.314*s,-11.329,12.19*k),(.711,1.204,.792),BASALT,.068)
            stripe(1.31*s,-.062,12.19*k,.798,.364,.857,TRUSS)
            beam("Knee",(1.31*s,-2.8,12.19*k),(1.31*s,.15,9.23*k),.162,.244,OCHRE)
    module("Shack")
    box("Foundation",(0,-.96,0),(11.83,2.88,8.65),BASALT)
    box("Cabin",(0,2.42,0),(11.35,4.,8.12),(CEDAR,8))
    for sign in (-1,1):
        beam("Portico roof",(0,5.86,0.),(sign*6.28,4.24,0.),10.48,.28,(SHEET,5))
        for x in (-3.62,3.62):
            window(x,2.65,sign*4.12,2.84,1.92,2)
        box("Entry",(0,1.79,4.09*sign),(1.64,2.73,.16),DARK)
        stripe(0,2.29,4.195*sign,1.35,1.24,.05,WINDOW)
        lamp(0.,3.84,4.4*sign,.56)
        for x in (-5.42,5.42):stripe(x,2.49,4.09*sign,.25,4.42,.27,INK)
        solid("Gable",[(-5.71,4.25,4.1*sign),(5.71,4.25,4.1*sign),(0,5.89,4.1*sign)],[(0,1,2)],CEDAR)
    cylinder("Flue",3.42,4.78,-1.47,.28,2.98,DARK)
    stripe(0,.12,4.86,3.52,.46,1.35,CEDAR)
    module("Pier")
    for i in range(-25,26):
        stripe(0,.0,i*.38,3.2,.19,.357,CEDAR,.016)
    for s in (-1,1):
        stripe(1.27*s,-.22,0.,.32,.37,19.41,IRON)
        for z in range(-9,10,3):
            cylinder("Pile",1.58*s,-2.61,z,.145,3.36,TRUSS,9)
            cylinder("Pile cap",1.58*s,.76,z,.15,.09,CHALK,9)
    module("Boat")
    # Patrol launch. Closed chine, gunwales with rub strip, recessed cockpit,
    # angled cabin and outboard. Section order is bow to transom.
    sections=[(0.019,.585,3.83),(.546,.52,3.39),(.971,.48,2.77),(1.205,.43,1.66),
              (1.293,.39,.39),(1.294,.346,-1.34),(1.216,.306,-3.16)]
    def path(name,points,radius,paint):
        for a,b in zip(points,points[1:]):pipe(name,a,b,radius,paint,8)
    def sheet(name,edge,other,paint,flip=False):
        n=len(edge)
        faces=[(i,i+1,i+1+n,i+n) for i in range(n-1)]
        solid(name,edge+other,[face[::-1] if flip else face for face in faces],paint)
    for k in (-1.,1.):
        p=[(k*x,y,z) for x,y,z in sections]
        path("Rub rail",p,.042,TRUSS)
        for c,h,sx,sz in ((CHERRY,.126,.988,.982),(WHITE,.341,.902,.904),
                          (MARINE,.19,.901,.948),(COBALT,.197,.09,.971)):
            q=[(x*sx,y-h,z*sz) for x,y,z in p]
            sheet("Strake",q,p,c,k<0.)
            p=q
        p=[(k*x,y,z) for x,y,z in sections]
        q=[(k*max(.007,x-.186),y+.025,z*.969) for x,y,z in sections]
        sheet("Gunwale",p,q,WHITE,k<0.)
        deck=[(0.,y+.022,z*.969) for x,y,z in sections]
        sheet("Decking",q,deck,(CEDAR,8),k<0.)
        path("Bow pulpit",[(x,y+.341,z) for x,y,z in p[:5]],.024,SILVER)
        for x,y,z in p[1:5]:
            cylinder("Stanchion",x,y,z,.021,.347,ALLOY,7)
        for x,y,z in p[2::2]:
            pipe("Fender",(x,y-.128,z),(x+k*.059,y-.409,z),.069,WHITE,10)
            cylinder("Cleat",x,y-.163,z,.043,.202,SHEET,7)
        stripe(k*1.096,.654,-1.57,.108,.41,2.67,WHITE,.046)
        stripe(k*.61,.611,-2.681,.922,.52,.396,(CHALK,0),.052)
        stripe(k*.61,.863,-2.791,1.04,.443,.191,(MARINE,0),.057)
    stripe(0.,.093,-3.097,2.432,.66,.146,CHERRY,.058)
    stripe(0.,.51,-3.1,2.385,.27,.15,WHITE,.042)
    stripe(0.,.627,.93,2.107,.606,2.48,WHITE,.119)
    stripe(0.,1.054,.76,1.958,.339,2.21,WHITE,.089)
    for k in (-1.,1.):
        p=[(k*.911,1.137,-.339),(k*.911,1.137,1.787),(k*.779,1.728,1.32),(k*.779,1.728,-.339)]
        solid("Quarter lights",p,[(0,3,2,1) if k>0. else (0,1,2,3)],WINDOW)
        path("Window beading",p+[p[0]],.045,WHITE)
        pipe("Pillar",(k*.922,1.16,.65),(k*.786,1.775,.65),.038,INK,8)
        stripe(k*.471,1.157,-.341,.883,1.392,.105,WHITE,.04)
        stripe(k*.471,1.429,-.416,.682,.427,.051,WINDOW,.026)
        stripe(k*.962,.866,.746,.055,.188,1.463,SIGN,.024)
    sheet("Windscreen",[(-.911,1.137,1.787),(.911,1.137,1.787)],
          [(-.779,1.728,1.32),(.779,1.728,1.32)],WINDOW)
    pipe("Strut",(0,1.14,1.807),(0,1.762,1.327),.031,SHEET,8)
    stripe(0,1.769,.471,1.967,.151,2.187,CHALK,.066)
    stripe(0,1.866,.271,1.191,.094,.927,WHITE,.042)
    cylinder("Radome",0.,1.897,.463,.175,.203,ALLOY)
    cylinder("Foot",-.389,1.835,-.321,.074,.164,SHEET,8)
    pipe("Whip",(-.389,1.981,-.321),(-.389,2.794,-.528),.016,INK,6)
    for s in (-1,1):
        stripe(.879*s,1.87,.992,.136,.092,.218,RED if s<0 else MARINE,.039)
    stripe(0,.026,-3.43,.418,.997,.379,SHEET,.12)
    box("Outboard",(0,.72,-3.361),(.737,.816,.748),INK,.165)
    stripe(0,.805,-3.732,.58,.135,.026,CHERRY)
    text('95',0.,.818,-3.755,.128,.344,FONT,True,equipment=True)


def circuit():
    module("Club")
    box("Service slab",(0,-.19,0),(41.23,1.05,16.9),BASALT)
    box("Service centre",(0,3.838,0),(40.87,7.86,16.),(SHEET,5))
    for x in (-15.,-5.,5.,15.):
        shutter(x,.11,8.13,7.85,5.13,1,4+int(x*.1+.5))
        shutter(x,.11,-8.13,7.85,5.13,-1)
    stripe(0.,7.933,.0,43.68,.46,19.,DARK)
    stripe(0.,7.932,9.383,43.12,.38,.28,ORANGE)
    box("Upper lounge",(-2.,9.67,-1.),(30.8,3.41,13.63),WINDOW,.122)
    for x in range(-17,14,3):
        stripe(x,9.77,5.881,.133,3.48,.232,INK)
    stripe(-2.,11.49,-1.,31.92,.56,15.79,INK)
    rails(.0,8.105,9.227,42.)
    stripe(-1.,12.48,5.8,21.,2.33,.32,SIGN)
    text('MOTERRAIN  /  SLIDE CLUB',-1.,12.49,5.985,1.96,19.71)
    module("Bleachers")
    for i in range(7):
        y=.36+i*.51
        z=3.-i*1.12
        stripe(0,y,z,22.,.22,1.13,ALLOY)
        stripe(0.,y-.31,z-.57,22.,.55,.09,SHEET)
        stripe(0.,y+.19,z,21.,.19,.67,[CHERRY,DARK,WHITE,DARK][i%4])
        stripe(0.,y+.37,z-.35,21.,.53,.145,[CHERRY,DARK,WHITE,DARK][i%4])
    for x in (-10.72,-5.,.0,5.,10.72):
        stripe(x,4.181,-4.17,.23,9.42,.24,INK)
        beam("Roof truss",(x,7.69,-4.17),(x,8.68,4.77),.18,.313,ALLOY)
        beam("Stringer",(x,.11,3.171),(x,3.48,-4.14),.21,.312,DARK)
    box("Roof",(0,8.51,.0),(23.43,.34,9.7),(SHEET,5)).rotation_euler.x=-.111
    stripe(.0,8.81,4.912,23.638,.88,.25,SIGN)
    text('B L A C K S T O N E',.0,8.81,5.062,.83,19.42)
    rails(.0,.14,4.016,22.17)
    module("OilGate")
    for sign in (-1.,1.):
        x=sign*14.37
        stripe(x,4.15,0.,1.135,9.77,1.87,INK)
        stripe(x,.41,0.,1.89,1.58,2.56,BASALT)
        stripe(x,2.77,.958,.964,.76,.119,CHERRY)
        for side in (-1.,1.):
            beam("Gusset",(x,6.11,.525*side),(.712*x,8.89,.525*side),.31,.31,SILVER)
    box("Ledger",(0.,9.18,0.),(30.57,2.49,2.27),SIGN,.14)
    for k in (-1,1):
        stripe(.0,8.17,k*1.15,29.88,.19,.075,CHERRY)
        text('MOTERRAIN   /   BLACKSTONE VALLEY',0.,9.38,1.165*k,2.088,27.87,FONT,k<0)
    for x in (-12.,-8.,-4.,0.,4.,8.,12.):
        lamp(x,7.89,0.,1.63)


def utilities():
    # A two-bay heat exchange station. Platforms rise above the pipe deck.
    module("Reformer")
    stripe(0,-.64,0,23.41,2.,28.,BASALT)
    for i in (-1,1):
        for j in (-1,1):
            x,z=5.81*i,6.45*j
            cylinder("Pressure vessel",x,.24,z,4.2,21.8,WHITE,20)
            cylinder("Parapet",x,22.,z,4.24,2.1,ALLOY,20,.23)
            cylinder("Vent",x,24.09,z,.71,2.38,DARK,12)
            for y in (1.,13.41,14.4,21.3):
                cylinder("Enamel ring",x,y,z,4.249,.43,RED if y>11. else SHEET,20)
            for offset in (-1.,1.):
                pipe("Reflux",(x+1.4*offset,1.,z+4.22*j),(x+1.4*offset,19.7,z+4.22*j),.234,SILVER,9)
            stripe(x,19.61,z+4.91*j,9.43,.34,2.18,SHEET)
            rails(x,19.72,z+5.88*j,9.2)
            for a in (-1,1):
                beam("Console",(x+a*3.71,19.61,z+5.89*j),(x+a*3.71,16.3,z+2.78*j),.24,.23,TRUSS)
        for k in (-1.,1.):
            x=10.63*i
            stripe(x,7.23,0,.32,14.89,.34,CHAR)
            for y in (4.,8.,12.):stripe(0,y,0,22.,.22,.21,SHEET)
            pipe("Heat conduit",(8.47*i,11.+k*1.76,3.),(8.47*i,11.+k*1.76,-3.),.45,OCHRE,10)

    module("Cooling")
    # Dry coolers in banks on an elevated steel plinth.
    stripe(0.,-.23,.0,18.31,.86,37.4,CONCRETE)
    for x in (-7.92,.0,7.92):
        for i in range(-2,3):
            z=i*8.
            stripe(x,3.54,z,.51,7.56,.54,TRUSS)
            if i<2:
                beam("Stay",(x,.36,z),(x,6.57,z+8.),.23,.26,GALV)
            if i%2==0:
                for s in (-1,1):stripe(0.,6.57,z,16.51,.49,.43,SHEET)
    box("Exchanger",(0,8.48,0),(17.65,3.52,36.69),(SHEET,9),.17)
    for i in range(-2,3):
        for x in (-4.2,4.2):
            z=i*7.26
            cylinder("Fan ring",x,10.22,z,3.24,.77,ALLOY,16,.942)
            cylinder("Grille",x,10.98,z,2.81,.06,INK,16)
            for deg in (0.,.785,1.57,2.355):
                beam("Fan brace",(x-2.94*math.cos(deg),11.10,z-2.94*math.sin(deg)),(x+2.94*math.cos(deg),11.10,z+2.94*math.sin(deg)),.24,.21,GALV)
            cylinder("Hub",x,11.02,z,.64,.41,GOLD,8)
    for side in (-1,1):
        stripe(0,9.43,18.41*side,17.65,.78,.26,CHERRY)
        for y in (7.21,8.19):
            pipe("Return main",(side*8.92,y,-18.31),(side*8.92,y,18.31),.43,MARINE,9)

    module("Pipeline")
    for a in (-1.,1.):
        x=a*14.5
        for b in (-1.,1.):
            z=2.21*b
            stripe(x,.32,z,1.23,3.1,1.23,CONCRETE)
            stripe(x,5.87,z,.495,10.07,.59,TRUSS)
            beam("Knee",(x,6.18,z),(x-a*2.7,9.21,z),.33,.38,IRON)
            beam("Cross bracing",(x,1.33,z),(x,8.49,-z),.26,.24,GALV)
            stripe(0,9.07,z,30.05,.44,.54,SHEET)
            stripe(0,10.89,z,30.05,.42,.49,SHEET)
            for j in range(7):
                x0=a*j*2.07
                beam("Web",(x0,9.08,z),(x0+a*1.05,10.94,z),.206,.21,DARK)
                beam("Web",(x0+a*1.05,10.94,z),(x0+a*2.07,9.08,z),.21,.205,DARK)
    for j in range(-3,4):
        stripe(j*4.85,9.,0,.47,.52,4.89,INK)
    for k in range(3):
        z=1.28*(k-1)
        pipe("Steam",(-15.03,9.93,z),(15.03,9.93,z),.59,[SILVER,GALV,RED][k],12)
        for x in (-14.83,-7.,7.,14.83):
            pipe("Flange",(x-.108,9.93,z),(x+.108,9.93,z),.672,DARK,12)
    for s in (-1.,1.):
        stripe(0.,9.85,2.52*s,14.81,1.98,.11,INK)
        text('BLACKSTONE   /   INDUSTRIES',0.,9.96,2.6*s,1.13,13.8,FONT,s<0)
        stripe(.0,9.26,2.62*s,14.81,.09,.04,ORANGE)
        for x in (-9.,-4.,4.,9.):lamp(x,8.79,1.92*s)

    module("TankFarm")
    stripe(.0,.42,0.,15.05,2.32,22.07,BASALT)
    for i in range(-1,2):
        x=i*4.6
        pipe("Horizontal tank",(x,3.44,-9.6),(x,3.44,9.6),2.01,WHITE,18)
        for s in (-1.,1.):
            pipe("End bell",(x,3.44,s*9.58),(x,3.44,s*10.51),2.01,ALLOY,18,.47)
            pipe("End valve",(x,3.44,s*10.49),(x,3.44,s*10.71),.734,RED,12)
            for z in (2.,8.):
                pipe("Ring",(x,3.44,s*z),(x,3.44,s*(z+.29)),2.054,RED if z>5 else DARK,18)
        cylinder("Manhole",x,5.25,.0,.77,.39,ALLOY,12)
        cylinder("Cover",x,5.63,.0,.83,.09,CHAR,12)
    rails(.0,1.58,10.87,14.83)
    rails(.0,1.58,-10.87,14.83)

    module("Flatbed")
    for i in (-1,1):
        for j in (-1,0,1):
            z=j*4.7
            stripe(1.34*i,.65,z,.27,2.06,.27,DARK)
            stripe(1.34*i,.115,z,.592,.32,.615,BASALT)
        stripe(1.51*i,1.,0.,.205,.46,13.41,COBALT)
    box("Container",(0.,2.85,.0),(3.25,3.28,13.78),(WHITE,5),.09)
    for i in (-1.,1.):
        stripe(1.636*i,1.436,.0,.12,.43,13.86,COBALT)
        stripe(.0,2.79,6.922*i,3.21,3.58,.075,SHEET)
        stripe(.0,2.76,6.968*i,.11,3.52,.083,INK)
        for x in (-1.18,1.18):stripe(x,2.77,7.03*i,.088,3.17,.085,SILVER)
        stripe(1.66*i,3.,0.,.114,1.86,6.91,SIGN)
        for z in [-5.,-4.,-3.]:
            pipe("Double wheel",(1.13*i,.56,z),(1.682*i,.56,z),.582,RUBBER,12)
            pipe("Steel hub",(1.68*i,.56,z),(1.71*i,.56,z),.36,SILVER,12)
            pipe("Hub cap",(1.71*i,.56,z),(1.74*i,.56,z),.22,DARK,9)
        for a in (0,1,2):
            beam("Paint",(1.732*i,2.35,a*.92-1.42),(1.732*i,3.65,a*.92-.58),.11,.61,[COBALT,ALLOY,CHERRY][a])


def roadside():
    module("Woodpile")
    for j in range(4):
        for i in range(6-j):
            x=(i+.5*j-2.5)*.51
            z=.18*math.cos(38.*(i-.56*j))
            y=.156+.43*j
            r=.246+.015*math.cos(i*37.)
            pipe("Log",(x,y,z-4.1),(x,y,z+4.1),r,[CEDAR,ASH,IRON][(i+j)%3],10,.97)
            for s in (-1,1):
                pipe("End grain",(x,y,z+4.1*s),(x,y,z+4.112*s),r*.863,CHALK,10)
    for x in (-1.59,1.59):
        for z in (-2.72,2.72):
            cylinder("Stake",x,-.73,z,.073,2.78,DARK,6)
            cylinder("Cap",x,2.,z,.074,.21,ORANGE,6)
    module("Cable")
    for x,z in [(1.31,1.31),(-1.32,-1.31),(1.32,-1.31)]:
        pipe("Drum",(x-1.,1.16,z),(x+1.,1.16,z),.89,INK,16)
        for k in (-1.,1.):
            pipe("Spool",(x+.89*k,1.16,z),(x+1.062*k,1.16,z),1.24,CEDAR,16)
            pipe("Axle",(x+1.06*k,1.16,z),(x+1.13*k,1.16,z),.33,TRUSS,9)
            stripe(x+1.06*k,1.16,z,.05,2.15,.22,ASH)
    module("Pallet")
    for y in (.05,.57,1.09,1.61):
        for x in (-1.11,0.,1.11):
            stripe(x,y,0,.31,.37,2.34,ASH)
        for z in range(-2,3):
            stripe(.0,y+.254,z*.46,2.81,.131,.41,CEDAR)
    module("Drums")
    stripe(.0,-.074,.0,2.39,.38,1.71,CEDAR)
    for i in range(-1,2):
        for j in (-1,1):
            x,z=.73*i,.4*j
            cylinder("Oil",x,.115,z,.348,1.053,CHERRY if i else COBALT,12)
            cylinder("White band",x,.48,z,.355,.388,WHITE,12)
            for y in (.16,.43,.89,1.141):
                cylinder("Crimp",x,y,z,.367,.037,DARK,12)
            cylinder("Stopper",x+.23,1.164,z,.057,.068,SILVER,6)
    module("Sections")
    for y,x in ((.873,-1.),(.873,1.),(2.48,0.)):
        for i in range(12):
            a=math.tau*i/12
            b=a+math.pi/6.
            outline=[(x+r*math.cos(t),y+r*math.sin(t),z) for z in (-4.2,4.2) for t,r in [(a,.959),(b,.959),(b,.775),(a,.775)]]
            solid("Culvert",outline,[(0,1,2,3),(7,6,5,4),(1,5,6,2),(0,4,5,1),(3,2,6,7),(0,3,7,4)],CONCRETE)
    for x in (-1.9,1.9):
        for z in (-2.61,2.61):stripe(x,.065,z,.56,.52,.33,OCHRE)
    module("Bundle")
    for i in (-1,1):
        for j in (-1,1):
            x,z=.374*i,.374*j
            for y in range(4):
                cylinder("Safety barrier",x,.032+y*.311,z,.363,.27,RUBBER,10)
                cylinder("Bead",x,y*.311,z,.326,.313,DARK,10)
            cylinder("Cavity",x,1.245,z,.193,.01,"121315",10)
            for a in range(4):
                xx=x+.33*math.sin(math.pi*a*.5)
                zz=z+.33*math.cos(math.pi*a*.5)
                stripe(xx,.64,zz,.101,1.29,.096,CHAR)
    module("GarageTent")
    # Open paddock canopy with a laced rim, concrete feet and wheel racks.
    for s in (-1,1):
        v=[(0.,5.019,-5.43),(s*6.341,3.54,-5.413),(s*6.322,3.54,5.439),(0.,5.036,5.426)]
        solid("Canvas",v+[tuple((x,y-.088,z)) for x,y,z in v],
              [(0,1,2,3),(7,6,5,4),(1,5,6,2),(0,4,5,1),(3,2,6,7),(0,3,7,4)],WHITE)
        stripe(0.,3.438,5.43*s,12.72,.82,.162,SIGN)
        stripe(0.,3.17,5.52*s,12.72,.11,.08,CHERRY)
        for x in (-4.82,4.82):text('MOTERRAIN',x,3.54,5.548*s,.61,2.83,FONT,s<0)
        stripe(6.32*s,3.442,0.,.122,.52,10.8,SIGN)
        for z in (-5.35,.0,5.35):
            stripe(6.25*s,1.468,z,.171,4.108,.171,ALLOY)
            stripe(6.25*s,.092,z,.71,.638,.71,BASALT)
            beam("Trimming",(6.27*s,2.234,z),(5.27*s,3.4,z),.115,.115,SILVER)
        stripe(6.18*s,1.01,0.,.14,2.19,10.43,CHERRY)
    module("Beacon")
    stripe(0.,-.092,0.,2.83,1.24,2.83,CONCRETE)
    cylinder("Mast",0.,.49,.0,.32,13.8,SILVER,10,.5)
    cylinder("Head",0.,14.28,.0,.27,.39,CHERRY,10)
    cylinder("Light",0.,14.36,.0,.16,.51,EMERGENCY,8)
    pipe("Strut",(.0,14.18,0.),(1.11,13.22,.0),.079,DARK,7)
    for i in range(7):
        pipe("Windsock",(1.11+i*.693,13.22-i*.13,0.),(1.11+(i+1)*.693,13.22-(i+1)*.13,0.),.65-i*.062,ORANGE if i%2==0 else WHITE,12,.91)
    module("SkidTrailer")
    stripe(0.,-.15,.0,3.74,1.6,10.47,BASALT)
    stripe(0.,2.31,.0,3.46,3.75,10.22,(ORANGE,5))
    stripe(0.,4.18,.0,3.76,.14,10.53,GALV)
    for s in (-1.,1.):
        stripe(0,2.31,5.211*s,1.47,3.31,.19,WHITE)
        stripe(0,3.16,5.322*s,1.29,1.39,.12,WINDOW)
        lamp(.0,3.91,s*5.49)
        stripe(0.,.211,s*5.63,2.14,.42,1.067,SILVER)
        for z in (-3.,0.,3.):
            stripe(1.757*s,2.86,z,.13,1.67,2.23,WHITE)
            stripe(1.843*s,2.86,z,.08,1.44,2.04,WINDOW)
            stripe(1.889*s,2.86,z,.064,1.44,.076,GALV)
    module("Scrap")
    # Pre-cast blocks and steel joists at the abandoned flyover.
    for i in range(3):
        for j in (-1.,1.):
            box("Girder",(j*1.41,.63+1.44*i,0.),(2.66,1.33,12.47),CONCRETE,.08)
            for k in (-1.,1.):
                stripe(j*1.41,.63+i*1.44,k*6.24,1.83,.77,.033,DARK)
    for x in range(-2,3):
        stripe(x,4.45,0.,.66,.25,12.81,IRON)
        stripe(x,4.83,0.,.156,.68,12.81,IRON)
        stripe(x,5.21,0.,.66,.19,12.81,COPPER)


def fleet():
    # Pilot van, low-profile tractor and two semi-trailer silhouettes share
    # wheel wells and tuning of the windscreen, lights, trim and suspension.
    def axle(z,r,w,c):
        for s in (-1,1):
            x=s*(w-r*.32)
            def wheel(title,radius,na,nb,hue,points=14):
                pipe(title,(x+s*r*na,r-.024,z),(x+s*r*nb,r-.024,z),radius*r,hue,points)
            wheel("Tyre",1.,-.352,.35,RUBBER)
            wheel("Shoulder",.813,.34,.387,CHAR)
            wheel("Forged disc",.652,.36,.404,ALLOY)
            wheel("Centre",.529,.401,.412,TRUSS)
            wheel("Dust cap",.251,.41,.476,c,9)
            stripe(x*.968,r*2.+.14,z,.93*r,.19,2.1*r,CHAR)
    def cab(name,coach,tanker):
        module(name)
        axle(3.91,.54,1.21,DARK)
        for z in (.411,-.853):axle(z,.508,1.225,SHEET)
        stripe(0,.841,2.19,1.52,.62,6.29,INK)
        stripe(0,1.25,4.248,2.489,.48,2.35,coach,.115)
        stripe(0,1.97,4.269,2.454,1.12,2.25,coach,.133)
        box("Glazing",(0,2.82,4.37),(2.47,1.08,2.084),WINDOW,.14)
        stripe(0,2.942,3.407,2.47,1.69,.67,coach,.12)
        stripe(0,3.454,4.24,2.485,.304,2.336,coach,.098)
        for s in (-1,1):
            for x in (4.009,5.27):
                stripe(s*1.22,2.77,x,.065,1.16,.135,coach)
            stripe(s*1.247,1.632,4.125,.022,.248,1.98,CHERRY)
            stripe(s*1.247,2.177,3.934,.054,.084,.294,INK)
            stripe(s*1.135,.733,5.172,.22,.464,.576,DARK)
            stripe(s*1.3,3.27,5.083,.34,.072,.062,CHAR)
            stripe(s*1.428,2.974,5.054,.155,.62,.211,INK,.035)
            stripe(s*.947,.79,5.462,.37,.189,.067,WHITE)
            stripe(s*1.122,.916,5.426,.152,.057,.089,ORANGE)
            box("Diesel tank",(s*.96,.784,2.037),(.517,.707,1.84),ALLOY,.085)
        stripe(0,.679,5.308,2.414,.689,.281,DARK,.056)
        stripe(0,1.519,5.422,1.54,1.471,.124,CHAR,.048)
        for j in range(7):stripe(0,.969+.18*j,5.487,1.501,.036,.041,SHEET)
        stripe(0,1.961,5.524,.46,.085,.064,WHITE)
        stripe(0,1.109,-4.571,2.419,.28,10.81,TRUSS)
        for z in (-8.708,-7.489):axle(z,.485,1.212,SHEET)
        if tanker:
            pipe("Vessel",(0,2.456,-9.491),(0,2.456,.381),1.205,ALLOY,22)
            for k in (-9.49,.38):
                side=-1 if k<0. else 1
                pipe("Endcap",(0,2.456,k),(0,2.456,k+side*.334),1.208,ALLOY,22,.841)
                for s in (-1,1):stripe(s*.42,2.22,k+side*.361,.44,.277,.077,ORANGE)
            for t in range(5):
                z=-8.986+2.158*t
                pipe("Band",(0,2.456,z),(0,2.456,z+.136),1.234,IRON,22)
                cylinder("Cap",0,3.622,z,.341,.118,DARK,10)
            for s in (-1,1):
                stripe(s*1.192,2.457,-4.52,.047,.398,9.94,CHERRY)
            for s in (-1.,1.):stripe(s*.24,2.569,-9.942,.048,2.972,.064,SHEET)
            for j in range(10):stripe(0,1.4+j*.28,-9.948,.51,.041,.046,ALLOY)
        else:
            box("Curtainsider",(0,2.72,-4.567),(2.491,2.99,10.781),coach,.071)
            for s in (-1,1):
                stripe(s*1.253,2.601,-4.57,.026,.594,10.732,MARINE)
                for k in range(8):
                    stripe(s*1.268,1.529,-9.8+1.489*k,.062,.5,.069,SHEET)
                for y in [1.32,4.157]:
                    stripe(s*1.252,y,-4.518,.057,.065,10.83,TRUSS)
                stripe(s*.62,2.717,-9.981,1.168,2.628,.076,TILE)
                stripe(.64*s,2.683,-10.04,.061,2.671,.053,ALLOY)
        stripe(0,.598,-9.814,2.395,.248,.239,CHAR)
        for s in (-1,1):stripe(s*.932,.703,-9.962,.444,.133,.062,RED)
    cab("Tanker",CHERRY,True)
    cab("Tractor",WHITE,False)
    module("Marshal")
    axle(1.48,.384,1.,GALV)
    axle(-1.55,.384,1.,GALV)
    box("Welded chassis",(0,.772,0),(1.54,.663,4.914),INK,.144)
    box("Panel van",(0,1.298,-.48),(2.034,1.06,4.064),CHALK,.144)
    box("Screen",(0,1.714,1.148),(2.017,.811,1.484),WINDOW,.12)
    box("Cab roof",(0,2.093,-.367),(2.026,.231,4.275),CHALK,.076)
    for s in (-1,1):
        for z in [.53,1.762]:stripe(s*.991,1.721,z,.066,.788,.081,CHALK)
        stripe(s*.988,1.926,-.897,.067,.312,2.89,CHALK)
        stripe(s*1.016,1.229,-.402,.024,.273,4.1,ORANGE)
        stripe(s*.857,1.084,-2.496,.158,.64,.193,RED)
        stripe(s*.448,1.448,-2.53,.825,.602,.044,WINDOW)
        stripe(s*1.071,1.637,1.666,.24,.188,.19,CHAR,.04)
        stripe(s*.698,1.061,2.529,.461,.204,.044,WHITE)
    stripe(0,1.124,1.605,2.,.431,1.862,CHALK,.092)
    stripe(0,.992,2.532,.96,.411,.036,INK)
    stripe(0,.606,2.424,1.977,.241,.248,CHAR,.053)
    stripe(0,2.227,.873,1.35,.109,.299,CHAR)
    for s in (-1,1):stripe(s*.458,2.315,.873,.38,.116,.216,ORANGE)
    # Pallet yard, vehicle service areas and air freight apron.
    module("Forklift")
    axle(.627,.35,.731,GOLD)
    axle(-.768,.249,.641,TRUSS)
    box("Counterweight",(0,.672,-.22),(1.245,.644,2.139),OCHRE,.16)
    box("Seat",(0,1.128,-.413),(.61,.248,.72),RUBBER,.075)
    stripe(0,1.53,-.699,.648,.81,.132,RUBBER,.035)
    for s in (-1,1):
        for z in (-.98,.49):stripe(.538*s,1.537,z,.092,2.122,.086,CHAR)
        stripe(.446*s,1.517,1.04,.121,2.893,.127,TRUSS)
        stripe(.284*s,.124,1.76,.144,.085,1.461,INK)
        stripe(.284*s,.621,1.064,.139,1.036,.14,DARK)
    for y in (.4,1.06,2.902):stripe(0,y,1.045,1.31,.133,.122,SHEET)
    cylinder("Actuator",0,.549,1.061,.119,1.916,IRON)
    stripe(0,2.623,-.281,1.294,.134,1.753,TRUSS)
    cylinder("Beacon",-.354,2.693,-.801,.094,.186,ORANGE)
    module("Feeder")
    for s in (-1,1):
        for k in (-1,1):
            box("Foot",(s*3.1,.03,k*3.046),(1.34,.66,1.22),BASALT,.071)
            stripe(s*3.1,7.77,k*3.046,.472,15.43,.471,TRUSS)
            for i in range(3):
                beam("Tie",(s*3.1,1.28+3.1*i,-k*3.),(s*3.1,4.27+3.1*i,k*3.),.128,.162,OCHRE)
        for t in (3.99,7.06,10.223):
            stripe(0,t,s*3.046,6.21,.185,.217,IRON)
        rails(0.,14.217,s*3.821,8.35)
        stripe(s*4.135,15.337,0.,.079,.088,7.66,GOLD)
        stripe(s*4.135,14.779,0.,.069,.066,7.66,GOLD)
    cylinder("Graded stone",0,.32,0,2.07,6.321,IRON,14)
    cylinder("Hopper",0,6.602,0,1.853,4.189,SHEET,12,1.65)
    stripe(0,11.316,0,6.513,1.12,6.666,IRON)
    stripe(0,14.13,0,8.451,.244,7.912,TRUSS)
    box("Sorting hut",(0,16.187,0.),(5.916,4.,5.244),(SHEET,5),.03)
    stripe(0,18.232,0,6.358,.344,5.92,DARK)
    window(0,16.168,2.637,4.131,1.641,3)
    window(0,16.168,-2.637,4.131,1.641,3)
    for s in (-1.,1.):stripe(3.441*s,8.6,2.,.268,16.64,.261,GOLD)
    for i in range(25):stripe(3.597,1.22+.469*i,1.,.181,.06,.71,SILVER)
    for sign in (-1,1):stripe(3.616,7.66,1.+sign*.337,.069,14.07,.063,ALLOY)
    cylinder("Aggregate chute",-1.92,16.306,1.06,.722,4.332,GALV,12)
    cylinder("Cap",-1.92,20.6,1.06,.829,.209,RED,12)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit.paint=bpy.data.materials.new("Valley / finishes")
    kit.paint.use_nodes=True
    shader=kit.paint.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value=.67
    pigment=kit.paint.node_tree.nodes.new("ShaderNodeVertexColor")
    pigment.layer_name="Finish"
    kit.paint.node_tree.links.new(pigment.outputs['Color'],shader.inputs['Base Color'])
    warehouse("BlueHall",31.,54.,10.7,COBALT,SHEET,True,"MOTERRAIN   /   03")
    warehouse("Northlight",27.,47.,9.5,COPPER,IRON,False,"NORTH  WORKS")
    warehouse("ColdStore",19.,38.,8.23,SHEET,GALV,False)
    warehouse("JetBay",59.,55.,14.32,SHEET,GALV,True,"BLACKSTONE   /   AERO")
    warehouse("Strip",36.,29.,10.26,WHITE,COBALT,False,"H A N G A R    2")
    office()
    depot()
    shipping()
    silos()
    station()
    airport()
    earthworks()
    frame_works()
    quarry_and_lakeside()
    circuit()
    utilities()
    roadside()
    fleet()
    SOURCE.parent.mkdir(parents=True,exist_ok=True)
    EXPORT.parent.mkdir(parents=True,exist_ok=True)
    bpy.context.preferences.filepaths.save_version=0
    # Stage isolated assemblies on a virtual yard in the editable master.
    groups=list(bpy.context.scene.collection.children)
    for j,g in enumerate(groups):
        offset=Vector([(j%6-2)*92.,(j//6-2)*96.,0.])
        for obj in g.objects:obj.location+=offset
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE),compress=True)
    names=[]
    for j,group in enumerate(groups):
        parts=list(group.objects)
        offset=Vector([(j%6-2)*92.,(j//6-2)*96.,0.])
        bpy.ops.object.select_all(action="DESELECT")
        for obj in parts:
            obj.location-=offset
            obj.select_set(True)
        bpy.context.view_layer.objects.active=parts[0]
        if len(parts)>1:bpy.ops.object.join()
        obj=bpy.context.object
        obj.name=group.name
        obj.data.name=group.name
        bpy.context.scene.cursor.location=(0,0,0)
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
        assert obj.data.uv_layers.active and obj.data.color_attributes.active_color
        assert not obj.data.validate(clean_customdata=False),obj.name
        names.append(group.name)
    bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",export_yup=True,export_animations=False)
    print("Blackstone modules",len(names),names)


if __name__=="__main__":
    build()
