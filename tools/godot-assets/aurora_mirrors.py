"""Fitted mirror cups, recessed rounded glass and a driver-adjusted optical plane."""
from math import sin,cos,pi
import bpy
from mathutils import Vector

def rounded_outline(width,height,radius,samples=8):
    r=min(radius,width*.49,height*.49)
    corners=[(width/2-r,height/2-r,0),(-width/2+r,height/2-r,pi/2),(-width/2+r,-height/2+r,pi),(width/2-r,-height/2+r,3*pi/2)]
    return [(cx+r*cos(start+i*pi/2/(samples-1)),cy+r*sin(start+i*pi/2/(samples-1)))for cx,cy,start in corners for i in range(samples)]

def aim_mirror(group,geometry,center,target):
    eye=Vector((.35*geometry.sx,1.15*geometry.sy,-.32*geometry.sz));c=Vector(center)
    normal=((eye-c).normalized()+(Vector(target)-c).normalized()).normalized()
    group.rotation_mode='QUATERNION'
    # +Y in Blender is the source face's -Z forward-facing normal in game space.
    group.rotation_quaternion=Vector((normal.x,-normal.z,normal.y)).to_track_quat('Y','Z')
    group['mirror_normal_game']=list(normal)

def build_side_mirror(builder,glass,side):
    b=builder;g=b.geometry;center=(side*.991*g.sx,1.044*g.sy,.419*g.sz)
    group=b.group('Fitted exterior mirror '+str(side),parent=glass,pos=center,role='mirror_left'if side>0 else'mirror_right',mirror_revision=2,mirror_size=[.145,.062])
    cx,cy,cz=center
    rings=[(.188,.094,.018,.001),(.148,.075,.024,.115),(.135,.062,.020,.106),(.164,.078,.012,.001)]
    vertices=[(cx+x,cy+y,cz+depth)for w,h,r,depth in rings for x,y in rounded_outline(w,h,r)]
    n=len(vertices)//4
    faces=[(i,(i+1)%n,n+(i+1)%n,n+i)for i in range(n)]
    faces +=[tuple(n+i for i in range(n)),tuple(reversed([2*n+i for i in range(n)]))]
    faces +=[(2*n+i,2*n+(i+1)%n,3*n+(i+1)%n,3*n+i)for i in range(n)]
    faces +=[(3*n+i,3*n+(i+1)%n,(i+1)%n,i)for i in range(n)]
    paint=bpy.data.materials.get('exterior_paint')or b.materials['blue']
    b.mesh('Fitted mirror cup '+str(side),vertices,faces,paint,group,True)
    contours=[rounded_outline(.168,.081,.013),rounded_outline(.147,.064,.009)]
    vertices=[(cx+x,cy+y,cz-.002)for contour in contours for x,y in contour]
    seal=b.mesh('Mirror aperture seal '+str(side),vertices,[(i,(i+1)%n,n+(i+1)%n,n+i)for i in range(n)],'black',group,True,role='interior_sheet')
    seal['qa_open_surface']=True
    solid=seal.modifiers.new('Mirror rubber rim gauge','SOLIDIFY');solid.thickness=.002;solid.offset=0
    b.face('Recessed side mirror glass '+str(side),(cx,cy,cz-.001),.145,.062,'mirror',group,radius=.008)
    aim_mirror(group,g,center,(side*1.3*g.sx,1.0*g.sy,g.cabin_rear_z-3))
    return group
