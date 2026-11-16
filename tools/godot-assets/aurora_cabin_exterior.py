"""Retain the source glass/wiper geometry as addressable cabin actuators."""
from math import sin,pi
from mathutils import Vector
from aurora_cabin import CabinBuilder,parent_keep,v

def attach_body_controls(root,geometry,legacy_parts=None):
    roles={obj.get('native_cockpit_role'):obj for obj in root.children_recursive if obj.get('native_cockpit_role')}
    shell=next(o for o in root.children_recursive if o.name=='Shell')
    glass=next(o for o in root.children_recursive if o.name=='Glass')
    b=CabinBuilder(shell,geometry);g=geometry
    for side,role in [(1,'mirror_left'),(-1,'mirror_right')]:
        if role not in roles:
            center=(side*.991*g.sx,1.044*g.sy,.419*g.sz)
            group=b.group('Exterior '+role,parent=glass,pos=center,role=role)
            for obj in list(glass.children):
                if obj.name.startswith('Mirror glass'):
                    x=(obj.matrix_world@obj.data.vertices[0].co).x
                    if x*side>0:parent_keep(obj,group)
            b.face('Live side mirror face',(center[0],center[1],center[2]-.0021),.145,.062,'mirror',group)
    for side,role in [(1,'window_left'),(-1,'window_right')]:
        if role in roles:continue
        for obj in list(glass.children):
            if obj.name.startswith('Door side glass'):
                coords=[obj.matrix_world@Vector(c)for c in obj.bound_box]
                center=sum(coords,Vector())/len(coords)
                if center.x*side>0:
                    group=b.group('Door '+role,parent=glass,pos=(center.x,center.z,-center.y),role=role,cockpit_travel=.48*g.sy)
                    parent_keep(obj,group)
    # Wipers start from the same sampled windscreen surface as build_body.
    zb=g.cowl_z-.015;yb=.963*g.sy;zt=g.roof_front_z+.005;yt=g.roof_point(1,1)[1]-.008
    def surface(u,t):
        q=2*u-1;return ((.768*g.sx+(.633-.768)*g.sx*t)*q,
            yb+(yt-yb)*t+.009*(1-q*q)+.007,
            zb+(zt-zb)*t+.018*(1-q*q)*sin(pi*t))
    axis=Vector((0,-(zt-zb),yt-yb)).normalized()
    for side,u,role in [(-1,.28,'wiper_right'),(1,.72,'wiper_left')]:
        if role in roles:continue
        pivot=surface(u,.022)
        group=b.group('Windscreen '+role,pos=pivot,role=role,cockpit_axis=list(axis))
        # Replace only the known generated wipers; preserve all body panels.
        for obj in list(shell.children):
            if obj.name.startswith(('Wiper arm','Wiper blade')):
                points=[obj.matrix_world@Vector(p.co[:3])for p in obj.data.splines[0].points]
                if (sum(p.x for p in points)/len(points))*side>0:
                    import bpy
                    if legacy_parts is not None and obj in legacy_parts:legacy_parts.remove(obj)
                    bpy.data.objects.remove(obj,do_unlink=True)
        b.tube('Wiper arm',[pivot,surface(u+.06,.11),surface(u+.11,.23)],.004,'black',group)
        b.tube('Wiper blade',[surface(u-.02+.26*i/10,.23)for i in range(11)],.005,'black',group)
    return b.parts
