"""Aurora suspension authoring from shared game-space hardpoints.

Rigid arms, common-rack steering and anti-roll links close geometrically while
retaining manufactured lengths. The native axle force model is unchanged;
this is not a multibody force solver. Dampers and splined halfshafts slide with
overlap, without scaling metal.
"""
from math import cos, sin, pi, sqrt, atan2, acos


def _add(a, b): return tuple(a[i]+b[i] for i in range(3))
def _sub(a, b): return tuple(a[i]-b[i] for i in range(3))
def _mul(a, value): return tuple(x*value for x in a)
def _length(a): return sqrt(sum(x*x for x in a))
def _cross(a, b): return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def _unit(a):
    length = _length(a)
    if length < 1e-8: raise ValueError('Suspension axis has zero length')
    return _mul(a,1/length)


def spring_points(start, end, radius, turns=7, samples=169):
    """Constant-wire-radius helix around the actual inclined seat-to-seat axis."""
    axis = _unit(_sub(end,start))
    first = _unit(_cross(axis,(0,0,1) if abs(axis[2])<.9 else (1,0,0)))
    second = _cross(axis,first)
    return [_add(_add(start,_mul(_sub(end,start),index/(samples-1))),
                 _add(_mul(first,radius*cos(turns*2*pi*index/(samples-1))),
                      _mul(second,radius*sin(turns*2*pi*index/(samples-1)))))
            for index in range(samples)]


def lower_arm_hub(geometry, tag, travel):
    """Intersect two rigid arm spheres with the requested joint-height plane."""
    points=geometry.corner(tag)
    rest=points['ball_joint']; a=points['arm_front_mount']; b=points['arm_rear_mount']
    y=rest[1]+travel
    first=_length(_sub(rest,a))**2-(y-a[1])**2
    second=_length(_sub(rest,b))**2-(y-b[1])**2
    dx,dz=b[0]-a[0],b[2]-a[2]; distance=sqrt(dx*dx+dz*dz)
    if first<0 or second<0 or distance<1e-8: return {'reachable':False}
    along=(first-second+distance*distance)/(2*distance)
    height_squared=first-along*along
    if height_squared< -1e-10: return {'reachable':False}
    height=sqrt(max(0,height_squared)); ux,uz=dx/distance,dz/distance
    base=(a[0]+along*ux,y,a[2]+along*uz)
    options=[(base[0]-uz*height,y,base[2]+ux*height),(base[0]+uz*height,y,base[2]-ux*height)]
    joint=min(options,key=lambda point:_length(_sub(point,rest)))
    shift=_sub(joint,rest)
    return {'reachable':True,'joint':joint,'hub':_add(geometry.wheel_center(tag),shift),'shift':shift,
            'arm_errors':[abs(_length(_sub(joint,mount))-_length(_sub(rest,mount))) for mount in (a,b)]}


def steering_hardpoints(geometry,tag):
    side=1 if tag.endswith('l') else -1
    hub=geometry.wheel_center(tag)
    inner=(side*.36*geometry.sx,.35*geometry.sy,hub[2]-.10*geometry.sz)
    outer=_add(hub,(-side*.015*geometry.sx,.03*geometry.sy,-.10*geometry.sz))
    return {'hub':hub,'inner':inner,'outer':outer,'length':_length(_sub(outer,inner))}


def _knuckle_angle(hub,points,rack):
    inner=_add(points['inner'],(rack,0,0)); r=_sub(points['outer'],points['hub'])
    d=_sub(hub,inner); dy=d[1]+r[1]
    a=d[0]*r[0]+d[2]*r[2]; b=d[0]*r[2]-d[2]*r[0]
    k=(points['length']**2-d[0]**2-d[2]**2-dy*dy-r[0]**2-r[2]**2)/2
    denominator=sqrt(a*a+b*b)
    if denominator<1e-10 or abs(k)>denominator+1e-10:return None
    arc=acos(max(-1,min(1,k/denominator))); phase=atan2(b,a)
    options=[(phase+sign*arc+pi)%(2*pi)-pi for sign in (-1,1)]
    return min(options,key=abs)


def solve_steering(geometry,center_angle,travels):
    points={tag:steering_hardpoints(geometry,tag) for tag in ('fl','fr')}
    hubs={tag:lower_arm_hub(geometry,tag,travels.get(tag,0)) for tag in ('fl','fr')}
    if not all(item['reachable'] for item in hubs.values()):return {'reachable':False}
    def sample(rack):
        angles={tag:_knuckle_angle(hubs[tag]['hub'],points[tag],rack) for tag in ('fl','fr')}
        if any(value is None for value in angles.values()):return None
        return {'angles':angles,'error':sum(angles.values())/2+center_angle,'rack':rack}
    previous=None; solution=None
    for index in range(321):
        current=sample(-.16+index*.001)
        if current is None:previous=None;continue
        if abs(current['error'])<1e-9:solution=current;break
        if previous and previous['error']*current['error']<=0:
            low,high=previous,current
            for iteration in range(48):
                middle=sample((low['rack']+high['rack'])/2)
                if middle is None:break
                if low['error']*middle['error']<=0:high=middle
                else:low=middle
            solution=sample((low['rack']+high['rack'])/2);break
        previous=current
    if solution is None:return {'reachable':False,'reason':'No shared rack position closes both tie rods at requested mean steering'}
    errors={}
    for tag,angle in solution['angles'].items():
        p=points[tag]; r=_sub(p['outer'],p['hub'])
        outer=_add(hubs[tag]['hub'],(r[0]*cos(angle)+r[2]*sin(angle),r[1],-r[0]*sin(angle)+r[2]*cos(angle)))
        inner=_add(p['inner'],(solution['rack'],0,0))
        errors[tag]=abs(_length(_sub(outer,inner))-p['length'])
    return {'reachable':True,'angles':solution['angles'],'rack':solution['rack'],'hubs':{tag:item['hub'] for tag,item in hubs.items()},'rod_errors':errors}


def steering_contract(geometry):
    poses=[solve_steering(geometry,geometry.dimensions.steer_limit_deg*pi/180*sign,{'fl':left,'fr':right})
           for left in (-geometry.dimensions.suspension_rebound,0,geometry.dimensions.suspension_jounce)
           for right in (-geometry.dimensions.suspension_rebound,0,geometry.dimensions.suspension_jounce)
           for sign in (-1,0,1)]
    if not all(pose['reachable'] for pose in poses):raise ValueError('Steering hardpoints cannot close through full specified travel/lock')
    maximum=max(abs(angle)*180/pi for pose in poses for angle in pose['angles'].values())
    return {'steer_inner_limit_deg':max(60,maximum+.5),
            'steering_hardpoints':{tag:steering_hardpoints(geometry,tag) for tag in ('fl','fr')},
            'steering_kinematics':{'model':'common translating rack, fixed tie rods, vertical simplified hub kingpins; rigid two-arm height-plane solve',
                                   'center_limit_deg':geometry.dimensions.steer_limit_deg,'sampled_inner_max_deg':maximum,
                                   'rack_limit_m':.16,'sampled_rack_max_m':max(abs(pose['rack']) for pose in poses),
                                   'force_model':'existing native bicycle/axle dynamics unchanged'}}


def anti_roll_hardpoints(geometry,tag):
    points=geometry.corner(tag); side=1 if tag.endswith('l') else -1
    upper=_add(points['ball_joint'],(-side*.07,.22,.10))
    joint=_add(points['ball_joint'],(-side*.07,-.01,.10))
    pivot=(side*.55*geometry.sx,.25*geometry.sy,geometry.dimensions.wheelbase/2+.25*geometry.sz)
    return {'pivot':pivot,'joint':joint,'upper':upper,'link_length':_length(_sub(upper,joint))}


def anti_roll_pose(geometry,tag,travel):
    points=anti_roll_hardpoints(geometry,tag); arm=lower_arm_hub(geometry,tag,travel)
    if not arm['reachable']:return {'reachable':False}
    upper=_add(points['upper'],arm['shift']); pivot=points['pivot']; old=points['joint']
    first=(old[1]-pivot[1])**2+(old[2]-pivot[2])**2
    second=points['link_length']**2-(upper[0]-old[0])**2
    dy,dz=upper[1]-pivot[1],upper[2]-pivot[2]; distance=sqrt(dy*dy+dz*dz)
    along=(first-second+distance*distance)/(2*distance); squared=first-along*along
    if second<0 or squared< -1e-10:return {'reachable':False}
    height=sqrt(max(0,squared)); uy,uz=dy/distance,dz/distance
    options=[(old[0],pivot[1]+along*uy-uz*height,pivot[2]+along*uz+uy*height),
             (old[0],pivot[1]+along*uy+uz*height,pivot[2]+along*uz-uy*height)]
    joint=min(options,key=lambda point:_length(_sub(point,old)))
    return {'reachable':True,'joint':joint,'upper':upper,'pivot':pivot,
            'arm_error':abs(_length(_sub(joint,pivot))-_length(_sub(old,pivot))),
            'link_error':abs(_length(_sub(upper,joint))-points['link_length'])}


def driveline_hardpoints(geometry,layout=None):
    if layout is None:
        from aurora_mechanics import gearbox_layout
        layout=gearbox_layout()
    output=layout['output_axis']
    delta=geometry.dimensions.wheelbase/2-1.25
    front=(output[0],output[1],output[2]+delta)
    rear=(0,.34,-geometry.dimensions.wheelbase/2+.15)
    direction=_unit(_sub(rear,front))
    u=_unit(_cross(direction,(0,1,0)))
    v=_cross(direction,u)
    return {'front':front,'rear':rear,'direction':direction,'u':u,'v':v}


def suspension_plan(geometry):
    parts=[]
    for tag in ('fl','fr','rl','rr'):
        points=geometry.corner(tag)
        side=1 if tag.endswith('l') else -1
        front=tag.startswith('f')
        top,bottom=points['strut_top'],points['strut_bottom']
        vector=_sub(top,bottom)
        def part(name, role, a, b, chassis=top, wheel=bottom, radius=.02, material='darkmetal', rigid=True, **extra):
            entry={'name':name+' '+tag,'native_motion':role,'wheel_tag':tag,
                   'chassis_mount':list(chassis),'wheel_mount':list(wheel),
                   'rest_start':list(a),'rest_end':list(b),'radius':radius,
                   'material':material,'rigid':rigid,'steer_follows':False,
                   'native_constraint_model':'kinematic link closure; native axle force model unchanged'}
            entry.update(extra)
            parts.append(entry)
        part('Front damper body' if front else 'Rear damper body','damper_body',bottom,_add(bottom,_mul(vector,.65)),radius=.034 if front else .027,sensor='damperF' if front else 'damperR')
        part('Front damper polished shaft' if front else 'Rear damper polished shaft','damper_rod',_add(top,_mul(vector,-.55)),top,radius=.013 if front else .011,material='chrome')
        if front:
            spring_bottom=_add(bottom,_mul(vector,.65))
            spring_top=_add(top,_mul(vector,-.10))
        else:
            hub=geometry.wheel_center(tag)
            spring_bottom=(hub[0]-side*.23,hub[1]+.045,hub[2])
            spring_top=(hub[0]-side*.23,hub[1]+.40,hub[2]-.025)
        part('Front coil spring' if front else 'Rear coil spring','spring',spring_bottom,spring_top,
             chassis=spring_top,wheel=spring_bottom,radius=.065 if front else .069,material='red',rigid=False,wire_radius=.0065 if front else .0075,turns=4 if front else 7)
        for key in ('arm_front_mount','arm_rear_mount'):
            mount=points[key]
            part('Lower front control arm' if front else 'Rear guided control link','suspension_link',mount,points['ball_joint'],
                 chassis=mount,wheel=points['ball_joint'],radius=.022 if front else .024)
        if front:
            steering=steering_hardpoints(geometry,tag)
            outer=steering['outer']
            part('Steering tie rod','suspension_link',steering['inner'],outer,
                 chassis=steering['inner'],wheel=outer,radius=.009,material='steel',steer_follows=True)
            bar=anti_roll_hardpoints(geometry,tag)
            part('Front anti roll drop link','anti_roll_link',bar['joint'],bar['upper'],
                 chassis=bar['joint'],wheel=bar['upper'],radius=.008,material='chrome',bar_pivot=list(bar['pivot']),bar_joint=list(bar['joint']),link_length=bar['link_length'])
            part('Front anti roll lever','anti_roll_arm',bar['pivot'],bar['joint'],
                 chassis=bar['pivot'],wheel=bar['upper'],radius=.012,material='red',bar_pivot=list(bar['pivot']),bar_joint=list(bar['joint']),link_length=bar['link_length'])
        else:
            hub=geometry.wheel_center(tag)
            inboard=(side*.13,hub[1]+.01,hub[2])
            outboard=(hub[0]-side*.0725,hub[1]+.01,hub[2])
            shaft=_sub(outboard,inboard)
            part('Rear halfshaft inner plunge','plunge_shaft_inner',inboard,_add(inboard,_mul(shaft,.65)),chassis=inboard,wheel=outboard,radius=.018,material='chrome',plunge_limit=.03)
            part('Rear halfshaft outer plunge','plunge_shaft_outer',_add(outboard,_mul(shaft,-.55)),outboard,chassis=inboard,wheel=outboard,radius=.0155,material='steel',plunge_limit=.03)
    return parts


def build_suspension(api: dict, geometry):
    cylinder,tube,group=api['cylinder'],api['tube'],api['group']
    sphere,torus,bolt=api['sphere'],api['torus'],api['bolt']
    steel,chrome,darkmetal,red,seal=(api[key] for key in ('steel','chrome','darkmetal','red','seal'))
    susp,drive,frame=api['susp'],api['drive'],api['frame']
    contract=geometry.contract()
    contract.update(steering_contract(geometry))
    api['car']['vehicle_geometry']=contract
    anchors=[]
    for part in suspension_plan(geometry):
        a,b=part['rest_start'],part['rest_end']
        material=api[part['material']]
        parent=drive if 'halfshaft' in part['name'] else susp
        metadata={key:value for key,value in part.items() if key not in ('name','radius','material','wire_radius','turns','sensor')}
        midpoint=_mul(_add(a,b),.5)
        anchor=group(part['name']+' motion',parent,midpoint,**metadata)
        anchors.append(anchor)
        if part['native_motion']=='spring':
            tube(part['name'],spring_points(a,b,part['radius'],part['turns']),part['wire_radius'],material,anchor)
            # End seats lie in planes normal to the inclined helix axis.
            axis=_unit(_sub(b,a))
            for label,point in (('lower',a),('upper',b)):
                seat_center=_add(point,_mul(axis,-.006 if label=='lower' else .006))
                seat_metadata=dict(metadata,native_motion='spring_seat_'+label)
                seat_anchor=group(part['name']+' '+label+' seat motion',parent,seat_center,**seat_metadata)
                anchors.append(seat_anchor)
                cylinder(part['name']+' '+label+' seat',_add(seat_center,_mul(axis,-.005)),_add(seat_center,_mul(axis,.005)),part['radius']+.013,darkmetal,seat_anchor,32)
        else:
            cylinder(part['name'],a,b,part['radius'],material,anchor,32,**({'sensor':part['sensor']} if 'sensor' in part else {}))
            if 'halfshaft' in part['name']:
                side=1 if part['wheel_tag'].endswith('l') else -1
                endpoints=((a,side),) if part['native_motion']=='plunge_shaft_inner' else ((b,-side),)
                for endpoint,step in endpoints:
                    for index in range(5):
                        center=_add(endpoint,(step*(.025+index*.01),0,0))
                        torus('CV boot convolution '+part['wheel_tag'],center,.026+index*.001,.005,seal,anchor,'x')
    for tag in ('fl','fr','rl','rr'):
        points=geometry.corner(tag)
        top=points['strut_top']
        cylinder('Fixed strut tower mount '+tag,_add(top,(0,-.022,0)),_add(top,(0,.006,0)),.072,steel,frame,32)
        cylinder('Strut mount rubber isolator '+tag,_add(top,(0,-.031,0)),_add(top,(0,-.021,0)),.059,seal,frame,32)
        for dx in (-.043,.043): bolt('Strut tower stud '+tag,_add(top,(dx,.006,0)),'y',.006,frame)
        ball=points['ball_joint']
        side=1 if tag.endswith('l') else -1
        anchor=group('Hub carrier '+tag,susp,geometry.wheel_center(tag),native_motion='wheel_carrier',wheel_tag=tag)
        cylinder('Ball joint upright '+tag,ball,points['strut_bottom'],.027,darkmetal,anchor,24)
        cylinder('Wheel bearing carrier '+tag,_add(geometry.wheel_center(tag),(-side*.11,0,0)),_add(geometry.wheel_center(tag),(-side*.055,0,0)),.055,steel,anchor,32)
        if tag.startswith('f'):
            cylinder('Steering knuckle arm '+tag,ball,steering_hardpoints(geometry,tag)['outer'],.018,darkmetal,anchor,24)
    front_z=geometry.dimensions.wheelbase/2
    rack_left=steering_hardpoints(geometry,'fl')['inner']
    rack_right=steering_hardpoints(geometry,'fr')['inner']
    rack=group('Steering rack motion',susp,_mul(_add(rack_left,rack_right),.5),native_motion='steering_rack')
    cylinder('Steering rack',rack_right,rack_left,.021,steel,rack,32)
    cylinder('Fixed steering rack housing',_add(rack_right,(.14,0,0)),_add(rack_left,(-.14,0,0)),.031,darkmetal,susp,32)
    cylinder('Front anti roll torsion bar',anti_roll_hardpoints(geometry,'fr')['pivot'],anti_roll_hardpoints(geometry,'fl')['pivot'],.012,red,susp,32)
    rear_z=-geometry.dimensions.wheelbase/2
    beam=group('Rear De Dion carrier motion',susp,(0,.28,rear_z),native_motion='rear_axle_beam',wheel_tags=['rl','rr'])
    tube('Rear De Dion carrier',[(-.70,.28,rear_z),(-.5,.29,rear_z-.17),(0,.28,rear_z-.23),(.5,.29,rear_z-.17),(.70,.28,rear_z)],.033,darkmetal,beam)
    # Fixed differential and propeller shaft retain the original RWD package.
    sphere('Rear differential casing',(0,.34,rear_z),(.16,.14,.18),darkmetal,drive)
    for z in (rear_z-.09,rear_z-.04,rear_z+.01,rear_z+.06):
        api['box']('Differential cooling rib',(0,.35,z),(.29,.25,.01),steel,drive,.003)
    driveline=driveline_hardpoints(geometry)
    axis=driveline['direction'];u=driveline['u'];v=driveline['v']
    cylinder('Propeller shaft',driveline['front'],driveline['rear'],.034,darkmetal,drive,32,motion='shaft',axis='z',axis_vector=list(axis),shaft_start=list(driveline['front']),shaft_end=list(driveline['rear']))
    for label,point in (('front',driveline['front']),('rear',driveline['rear'])):
        for sign in (-1,1):
            center=_add(point,_mul(axis,sign*.014))
            cylinder('Universal coupling flange '+label,_add(center,_mul(axis,-.004)),_add(center,_mul(axis,.004)),.047,steel,drive,32)
        cylinder('Universal joint cross '+label+' U',_add(point,_mul(u,-.027)),_add(point,_mul(u,.027)),.010,chrome,drive,20)
        cylinder('Universal joint cross '+label+' V',_add(point,_mul(v,-.027)),_add(point,_mul(v,.027)),.010,chrome,drive,20)
        for radial in (u,_mul(u,-1),v,_mul(v,-1)):
            position=_add(point,_mul(radial,.034))
            cylinder('Coaxial driveline flange bolt '+label,_add(position,_mul(axis,-.023)),_add(position,_mul(axis,.023)),.005,api.get('gold',steel),drive,6)
    return anchors
