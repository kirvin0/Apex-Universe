"""Aurora hard-surface panels built from shared construction surfaces.

The main authoring entry point supplies its materials/helpers. Panels retain
Solidify/Bevel modifiers in the authored master; only export copies are evaluated.
"""
from math import sin, cos, pi
from vehicle_geometry import offset_curve_3d


def rounded_bumper_loop(width,height,radius,corner_samples=8,edge_samples=20):
    centres=[(width/2-radius,height/2-radius,0),(-width/2+radius,height/2-radius,90),
             (-width/2+radius,-height/2+radius,180),(width/2-radius,-height/2+radius,270)]
    result=[]
    for index,(cx,cy,start) in enumerate(centres):
        for i in range(corner_samples):
            angle=(start+i*90/(corner_samples-1))*pi/180
            result.append((cx+radius*cos(angle),cy+radius*sin(angle)))
        x0,y0=result[-1]
        nx,ny,next_angle=centres[(index+1)%4]
        x1=nx+radius*cos(next_angle*pi/180);y1=ny+radius*sin(next_angle*pi/180)
        for j in range(1,edge_samples):
            t=j/edge_samples
            result.append((x0*(1-t)+x1*t,y0*(1-t)+y1*t))
    return result


def mark_bumper_contours_sharp(obj, points_per_loop, front_normal=None):
    """Split front/back sheet normals from aperture/depth walls, not vertices."""
    for edge in obj.data.edges:
        edge.use_edge_sharp=(edge.vertices[0]//points_per_loop==edge.vertices[1]//points_per_loop)
    obj.data.update()
    if front_normal is not None:
        normals=[tuple(item.vector)for item in obj.data.corner_normals]
        for polygon in obj.data.polygons[:points_per_loop]:
            for loop in polygon.loop_indices:
                x=obj.data.vertices[obj.data.loops[loop].vertex_index].co.x
                normals[loop]=tuple(front_normal(x))
        obj.data.normals_split_custom_set(normals)


def build_body(api, geometry):
    mesh, tube, box = (api[k] for k in ('mesh','tube','box'))
    text, cylinder, sphere = (api[k] for k in ('text','cylinder','sphere'))
    shell, cabin, glazing = (api[k] for k in ('shell','cabin','glazing'))
    paint, white, black, seal, glass, chrome, steel, led, tail, amber = (
        api[k] for k in ('paint','white','black','seal','glass','chrome','steel','led','tail','amber'))
    d=geometry.dimensions

    def panel(name, surface, nu, nv, material=paint, parent=shell, solid=True, reverse=False, **properties):
        vertices=[surface(i/nu,j/nv) for j in range(nv+1) for i in range(nu+1)]
        faces=[(j*(nu+1)+i,j*(nu+1)+i+1,(j+1)*(nu+1)+i+1,(j+1)*(nu+1)+i)
               for j in range(nv) for i in range(nu)]
        if reverse:faces=[tuple(reversed(f)) for f in faces]
        o=mesh(name,vertices,faces,material,parent,True,qa_role='body_panel' if solid else 'surface',
               qa_open_surface=not solid,**properties)
        o['qa_grid_nu']=nu;o['qa_grid_nv']=nv
        o['qa_edges']={'u0':[j*(nu+1)for j in range(nv+1)],
                       'u1':[j*(nu+1)+nu for j in range(nv+1)],
                       'v0':list(range(nu+1)),
                       'v1':[nv*(nu+1)+i for i in range(nu+1)]}
        if solid:
            m=o.modifiers.new('Editable stamped panel gauge','SOLIDIFY')
            m.thickness=d.panel_thickness;m.offset=-1;m.use_even_offset=False
        return o

    def constrained_quarter(side,region):
        from mathutils import Vector
        from mathutils.geometry import delaunay_2d_cdt
        edge='rear' if region=='rear' else 'front'
        end=-d.length/2 if region=='rear' else d.length/2
        door0=geometry.door_boundary(edge,0)
        door1=geometry.door_boundary(edge,1)
        zstart,zend=(end,door0[2]) if region=='rear' else (door0[2],end)
        outline=[]
        # Include the exact arch stations plus dense silhouette samples, so the
        # triangulation never bridges across a concave arch or a sloping aperture.
        zs=[zstart+(zend-zstart)*i/96 for i in range(97)]
        span=d.wheel_radius+.105
        for axle in (-d.wheelbase/2,d.wheelbase/2):
            zs += [axle+span*sin(-pi/2+pi*i/128)for i in range(129)
                   if zstart<axle+span*sin(-pi/2+pi*i/128)<zend]
        for z in sorted(set(round(z,10)for z in zs)):
            u=(z-zstart)/(zend-zstart)
            weight=u if region=='rear' else 1-u
            y=geometry.arch_lower(z)+weight*(door0[1]-geometry.arch_lower(door0[2]))
            outline.append((z,y))
        if region=='rear':
            outline +=[(p[2],p[1])for p in [geometry.door_boundary(edge,i/40)for i in range(1,41)]]
            outline +=[(z,geometry.belt_height(z)-.012*geometry.sy)
                       for z in [door1[2]+(end-door1[2])*i/100 for i in range(1,101)]]
        else:
            outline +=[(end,geometry.belt_height(end)-.012*geometry.sy)]
            outline +=[(z,geometry.belt_height(z)-.012*geometry.sy)
                       for z in [end+(door1[2]-end)*i/100 for i in range(1,101)]]
            outline +=[(p[2],p[1])for p in [geometry.door_boundary(edge,1-i/40)for i in range(1,40)]]
        def inside(z,y):
            state=False
            for a,b in zip(outline,outline[1:]+outline[:1]):
                if (a[1]>y)!=(b[1]>y) and z<(b[0]-a[0])*(y-a[1])/(b[1]-a[1])+a[0]:state=not state
            return state
        vertices=list(outline)
        minz,maxz=min(zstart,zend),max(zstart,zend)
        for j in range(1,17):
            y=.225*geometry.sy+.045*geometry.sy*j
            for i in range(1,45):
                z=minz+(maxz-minz)*i/45
                if inside(z,y):vertices.append((z,y))
        n=len(outline)
        result=delaunay_2d_cdt([Vector(p)for p in vertices],[(i,(i+1)%n)for i in range(n)],
                               [list(range(n))],1,1e-8,False)
        coordinates=[geometry.side_point(side,p[0],p[1])for p in result[0]]
        faces=[tuple(reversed(face)) if side>0 else tuple(face)for face in result[2]]
        obj=mesh('Formed rear quarter '+str(side)if region=='rear'else'Formed front fender '+str(side),
                 coordinates,faces,paint,shell,True,qa_role='body_panel')
        # A fair analytic surface must not inherit irregular CDT vertex averages
        # or blend its outside normal with the 2.4mm Solidify rim at an aperture.
        import bmesh
        bm=bmesh.new();bm.from_mesh(obj.data)
        for edge in bm.edges:
            if edge.is_boundary:obj.data.edges[edge.index].use_edge_sharp=True
        bm.free()
        normals=[api['v'](geometry.side_normal(side,p[2],p[1]))for p in coordinates]
        obj.data.normals_split_custom_set_from_vertices(normals)
        m=obj.modifiers.new('Editable stamped panel gauge','SOLIDIFY');m.thickness=d.panel_thickness;m.offset=-1
        m.use_quality_normals=True
        return obj

    for side in (-1,1):
        # Four complementary patches frame a real door aperture, rather than a
        # decorative line floating over a continuous door-and-quarter sheet.
        constrained_quarter(side,'rear')
        constrained_quarter(side,'front')
        panel('Door opening lower sill '+str(side),
              lambda u,t:geometry.side_point(side,
                  geometry.door_boundary('bottom',u)[2],(.225+.04*t)*geometry.sy),30,3,reverse=side>0)
        panel('Door opening upper belt '+str(side),
              lambda u,t:geometry.side_point(side,
                  geometry.door_boundary('top',u)[2],
                  geometry.belt_height(geometry.door_boundary('top',u)[2])-.012*geometry.sy*(1-t)),30,2,reverse=side>0)
        door=panel('Formed quarter and door skin '+str(side),
                   lambda u,t:geometry.door_surface(side,u,t),32,20,reverse=side>0,
                   qa_contact_group='door_panel',panel_gap=d.panel_gap)
        door['panel_id']='door_left' if side>0 else 'door_right'
        # A recessed actual jamb lies behind the prescribed gap. It is not an
        # external black tube pretending to be a door opening.
        perimeter=geometry.door_perimeter(side,samples=28)
        jamb=[]
        for x,y,z in perimeter:jamb.extend([(x-side*.001,y,z),(x-side*.020,y,z)])
        faces=[(2*i,2*i+1,2*((i+1)%len(perimeter))+1,2*((i+1)%len(perimeter))) for i in range(len(perimeter))]
        mesh('Door shut line '+str(side),jamb,faces,seal,shell,False,
             qa_role='recessed_jamb',qa_open_surface=True,qa_allow_intersections=True)
        for axle in (-d.wheelbase/2,d.wheelbase/2):
            points=[]
            span=d.wheel_radius+.105
            for i in range(97):
                z=axle+span*sin(-pi/2+pi*i/96)
                points.append(geometry.side_point(side,z,geometry.arch_lower(z),.001))
            tube('Rolled wheel arch lip',points,.0065,paint,shell)
            tube('Wheelhouse liner edge',[(x-side*.018,y-.003,z)for x,y,z in points],.007,seal,shell)
        handle=geometry.side_point(side,-.64*geometry.sz,.845*geometry.sy,.008)
        box('Flush door handle',handle,(.015,.025,.125),black,shell,.004)
        box('Handle metal inset',(handle[0]+side*.009,handle[1],handle[2]),(.003,.006,.075),chrome,shell,.0006)
        # Livery is a shallow surface offset with consistent authored normals.
        def touring(u,t):
            z=(-.68+1.20*u)*geometry.sz
            return geometry.side_point(side,z,(.55+.12*t)*geometry.sy,.00065)
        panel('White touring stripe',touring,56,2,white,solid=False,reverse=side>0)
        def number_plate(u,t):
            z=(-.28+.31*u)*geometry.sz
            return geometry.side_point(side,z,(.445+.405*t)*geometry.sy,.0010)
        panel('Conformal race number livery',number_plate,12,12,black,solid=False,reverse=side>0)
        x=geometry.side_x(-.125*geometry.sz,.64*geometry.sy)+.002
        text('Door race number','1',(side*x,.646*geometry.sy,-.125*geometry.sz),.29,white,shell,(side,0,0))
        text('Door race plate header','GRAND PRIX',(side*x,.815*geometry.sy,-.125*geometry.sz),.023,white,shell,(side,0,0))

    panel('Bonnet opening panel',lambda u,t:geometry.hood_point(2*u-1,t),36,36,reverse=True)
    panel('Crowned roof skin',lambda u,t:geometry.roof_point(2*u-1,t),36,28,reverse=True)
    for side in (-1,1):
        def fender_shoulder(u,t):
            h=offset_curve_3d(lambda q:geometry.hood_point(side,q),t,(side,0,0),d.panel_gap)
            z=h[2]
            point=geometry.side_point(side,z,geometry.belt_height(z))
            return tuple((1-u)*h[k]+u*point[k] for k in range(3))
        panel('Formed front fender shoulder',fender_shoulder,4,36,reverse=side>0)
    for centre in (-.26,.26):
        for label,surface in [('bonnet',geometry.hood_point),('roof',geometry.roof_point)]:
            def stripe(u,t):
                x=(centre+(u-.5)*.115)*geometry.sx
                edge=surface(1,t)[0]
                p=surface(x/edge,t)
                return p[0],p[1]+.00065,p[2]
            panel('Roof bonnet white stripe '+label,stripe,2,40,white,solid=False,reverse=True)

    # Window edge definitions are shared by glass, seals and structural frames.
    for side in (-1,1):
        quads={name:geometry.window_quad(name,side) for name in ('door','quarter')}
        for name,points in quads.items():
            a,b,c,e=points
            def window(u,t):
                return tuple((1-t)*((1-u)*a[k]+u*e[k])+t*((1-u)*b[k]+u*c[k]) for k in range(3))
            panel('Door side glass' if name=='door' else 'Rear quarter glass',window,18,10,glass,glazing,
                  solid=False,reverse=side<0,qa_contact_group='glazing')
            tube('Bonded window perimeter',geometry.window_seal(name,side),.008,seal,shell,True)
        dq,qq=quads['door'],quads['quarter']
        mesh('B pillar',[dq[3],dq[2],qq[1],qq[0]],[(0,1,2,3)] if side>0 else [(3,2,1,0)],
             black,shell,False,qa_role='structural_sheet',qa_open_surface=True)
        # Broad formed A/C pillars and roof header, all anchored to the glazing.
        front_bottom=(side*.80*geometry.sx,.949*geometry.sy,geometry.cowl_z)
        roof_front=geometry.roof_point(side,1)
        rear_bottom=(side*.81*geometry.sx,.967*geometry.sy,geometry.cabin_rear_z)
        roof_rear=geometry.roof_point(side,0)
        # Split the header along glazing stations instead of one twisted concave
        # ngon spanning both windows. Each patch follows its own shared roof edge.
        def roof_at(z):
            t=(z-geometry.roof_rear_z)/(geometry.roof_front_z-geometry.roof_rear_z)
            return geometry.roof_point(side,max(0,min(1,t)))
        for name,points in [('Painted A pillar',[front_bottom,roof_front,dq[1],dq[0]]),
                            ('Painted roof side rail front',[roof_at(dq[1][2]),roof_at(dq[2][2]),dq[2],dq[1]]),
                            ('Painted roof side rail rear',[roof_at(qq[1][2]),roof_at(qq[2][2]),qq[2],qq[1]]),
                            ('Formed C pillar',[qq[3],qq[2],roof_rear,rear_bottom])]:
            mesh(name,points,[tuple(range(len(points)))] if side>0 else [tuple(reversed(range(len(points))))],
                 paint,shell,False,qa_role='structural_sheet',qa_open_surface=True)
        cylinder('Mirror stalk',(side*.80*geometry.sx,1.0*geometry.sy,.54*geometry.sz),
                 (side*.946*geometry.sx,1.025*geometry.sy,.49*geometry.sz),.014,black,shell)
        sphere('Mirror sculpted housing',(side*.985*geometry.sx,1.04*geometry.sy,.49*geometry.sz),(.095,.047,.066),paint)
        box('Mirror glass',(side*.991*geometry.sx,1.044*geometry.sy,.419*geometry.sz),(.15,.066,.003),chrome,glazing,.0006)

    def glazing_panel(name,bottom,top,wbottom,wtop):
        zb,yb=bottom;zt,yt=top
        def surface(u,t):
            q=2*u-1
            return ((wbottom+(wtop-wbottom)*t)*q,yb+(yt-yb)*t+.009*(1-q*q),
                    zb+(zt-zb)*t+.018*(1-q*q)*sin(pi*t))
        panel(name,surface,32,20,glass,glazing,solid=False,reverse=name.startswith('Rear'))
        edges=[[surface(i/32,0)for i in range(33)],[surface(1,i/20)for i in range(21)],
               [surface(1-i/32,1)for i in range(33)],[surface(0,1-i/20)for i in range(21)]]
        for edge in edges:tube('Windscreen bonded seal',edge,.0075,seal,shell)
    glazing_panel('Curved laminated windscreen',(geometry.cowl_z-.015,.963*geometry.sy),
                  (geometry.roof_front_z+.005,geometry.roof_point(1,1)[1]-.008),.768*geometry.sx,.633*geometry.sx)
    glazing_panel('Rear hatch glazing',(geometry.cabin_rear_z+.04,.982*geometry.sy),
                  (geometry.roof_rear_z-.01,geometry.roof_point(1,0)[1]-.008),.77*geometry.sx,.627*geometry.sx)
    for x in (-.32,.30):
        tube('Wiper arm',[(x,.977*geometry.sy,geometry.cowl_z),(x+.10,1.01*geometry.sy,geometry.cowl_z-.17),
                          (x+.13,1.08*geometry.sy,geometry.cowl_z-.28)],.004,black,shell)
        tube('Wiper blade',[(x-.11,1.073*geometry.sy,geometry.cowl_z-.28),
                            (x+.28,1.073*geometry.sy,geometry.cowl_z-.28)],.006,seal,shell)

    # Rear hatch closes against the same rear shoulder profile.
    def hatch(u,t):
        z=-d.length/2+.047*geometry.sz+.42*geometry.sz*t
        width=geometry.body_width(z)-.035*geometry.sx
        q=2*u-1
        return (width*q,(.84+.14*t)*geometry.sy+.024*geometry.sy*(1-q*q),z)
    panel('Rear hatch lower skin',hatch,32,22,reverse=True)
    for side in (-1,1):
        def rear_shoulder(u,t):
            a=offset_curve_3d(lambda q:hatch(1 if side>0 else 0,q),t,(side,0,0),d.panel_gap)
            b=geometry.side_point(side,a[2],geometry.belt_height(a[2]))
            return tuple(a[k]*(1-u)+b[k]*u for k in range(3))
        panel('Rear hatch shoulder closure',rear_shoulder,4,22,reverse=side>0)
    edge=[hatch(i/32,0)for i in range(33)]
    vertices=[]
    for x,y,z in edge:vertices.extend([(x,y,z),(.94*x,.79*geometry.sy,-d.length/2)])
    mesh('Rear hatch closing edge',vertices,[(2*i,2*i+2,2*i+3,2*i+1)for i in range(32)],paint,shell,
         qa_role='structural_sheet',qa_open_surface=True)

    # One continuous formed bumper around a real opening, with wrapped depth.
    for front in (True,False):
        sign=1 if front else -1
        z=sign*(d.length/2+.022*geometry.sz)
        outer=rounded_bumper_loop(1.72*geometry.sx,.53*geometry.sy,.075)
        inner=rounded_bumper_loop(1.22*geometry.sx,.235*geometry.sy,.035)
        vertices=[]
        for contour,depth,cy in [(outer,0,.51*geometry.sy),(inner,0,.435*geometry.sy),
                                 (inner,-.065,.435*geometry.sy),(outer,-.115,.51*geometry.sy)]:
            for x,y in contour:vertices.append((x,y+cy,z+sign*(depth-.038*(abs(x)/(.86*geometry.sx))**4)))
        n=len(outer);faces=[]
        for row in range(4):
            nextrow=(row+1)%4
            for i in range(n):faces.append((row*n+i,row*n+(i+1)%n,nextrow*n+(i+1)%n,nextrow*n+i))
        if front:faces=[tuple(reversed(f)) for f in faces]
        bumper=mesh('Formed front bumper aperture' if front else 'Formed rear bumper aperture',vertices,faces,paint,shell,
                    bevel=.003,qa_role='solid',qa_open_surface=False)
        # The face is a shared z(x) surface. Do not shade it with the opening
        # walls, or flatten its long edges into one quad before depth sampling.
        for modifier in list(bumper.modifiers):
            if modifier.type=='WEIGHTED_NORMAL':bumper.modifiers.remove(modifier)
        mark_bumper_contours_sharp(bumper,n,lambda x:api['v']((.152*x**3/(.86*geometry.sx)**4,0,sign)).normalized())
        for y in (.36,.41,.46,.51):
            tube('Recessed grille horizontal vane',[(-.59*geometry.sx,y*geometry.sy,z-sign*.047),
                                                    (.59*geometry.sx,y*geometry.sy,z-sign*.047)],.0025,black,shell)
        for i in range(-11,12):
            x=i*.049*geometry.sx
            tube('Recessed grille vertical vane',[(x,.33*geometry.sy,z-sign*.05),(x,.54*geometry.sy,z-sign*.05)],.002,steel,shell)
        box('Bumper lower blade',(0,.239*geometry.sy,z+sign*.015),(1.70*geometry.sx,.035,.20),black,shell,.006)
        box('Registration backing',(0,.46*geometry.sy,z+sign*.018),(.32,.093,.008),black,shell,.001)
        text('APEX registration','APEX',(0,.46*geometry.sy,z+sign*.023),.055,white,shell,(0,0,sign))
        for side in (-1,1):
            box('Headlamp smoked housing' if front else 'Tail lamp optical housing',
                (side*.54*geometry.sx,.776*geometry.sy,z+sign*.012),(.40,.105,.026),black,shell,.008)
            if front:
                for i in range(3):
                    x=side*(.43+i*.09)*geometry.sx
                    cylinder('Projector reflector',(x,.778*geometry.sy,z+sign*.026),(x,.778*geometry.sy,z+sign*.034),.029,chrome,shell,24)
                    cylinder('Projector optical lens',(x,.778*geometry.sy,z+sign*.035),(x,.778*geometry.sy,z+sign*.038),.021,led,shell,24)
                box('Headlight light guide',(side*.54*geometry.sx,.741*geometry.sy,z+.04),(.33,.007,.006),led,shell,.001)
                box('Turn signal',(side*.735*geometry.sx,.778*geometry.sy,z+.04),(.012,.065,.006),amber,shell,.001)
            else:
                for y in (.758,.798):
                    box('Rear LED ribbon',(side*.54*geometry.sx,y*geometry.sy,z-.029),(.34,.009,.006),tail,shell,.001)
            box('Clear lamp cover',(side*.54*geometry.sx,.776*geometry.sy,z+sign*.041),(.40,.105,.003),glass,glazing,.0005)
    for side in (-1,1):
        x=side*.64*geometry.sx
        def mounting(z):
            t=(z-(-d.length/2+.047*geometry.sz))/(.42*geometry.sz)
            width=geometry.body_width(z)-.035*geometry.sx
            return hatch((x/width+1)/2,t)
        a=mounting(-1.68*geometry.sz);b=mounting(-1.86*geometry.sz)
        upright=mesh('Wing upright',[(x,a[1]-.002,a[2]),(x,1.421*geometry.sy,-1.67*geometry.sz),
                            (x,1.421*geometry.sy,-1.91*geometry.sz),(x,b[1]-.002,b[2])],[(0,1,2,3)],
             black,shell,False,qa_role='manufactured_sheet')
        modifier=upright.modifiers.new('Editable wing support gauge','SOLIDIFY');modifier.thickness=.008;modifier.offset=0
    box('Rear wing aerofoil',(0,1.447*geometry.sy,-1.80*geometry.sz),(1.80*geometry.sx,.048,.29),black,shell,.009)
    for side in (-1,1):box('Wing endplate',(side*.91*geometry.sx,1.455*geometry.sy,-1.80*geometry.sz),(.008,.12,.33),black,shell,.001)
    for x in (-.54,-.44):
        cylinder('Exhaust polished tip',(x,.30,-1.85*geometry.sz),(x,.30,-2.135*geometry.sz),.038,chrome,shell,24)
        cylinder('Exhaust dark bore',(x,.30,-2.137*geometry.sz),(x,.30,-2.14*geometry.sz),.031,black,shell,24)
