"""Vehicle-specific construction geometry, in metres, +Y up and +Z forward.

No Blender dependency: authoring, QA and engine metadata share these definitions.
This is a construction/kinematic model, not a replacement for the game's dynamics.
"""
from dataclasses import asdict, dataclass
from math import cos, sin, pi, sqrt, radians


def offset_curve_3d(curve,t,direction,distance):
    """Offset perpendicular to an actual curve tangent in 3D, not just in X."""
    e=1e-5;a=curve(max(0,t-e));b=curve(min(1,t+e))
    tangent=[b[k]-a[k]for k in range(3)]
    size=sqrt(sum(v*v for v in tangent));tangent=[v/size for v in tangent]
    dot=sum(direction[k]*tangent[k]for k in range(3))
    normal=[direction[k]-dot*tangent[k]for k in range(3)]
    size=sqrt(sum(v*v for v in normal))
    if size<1e-8:raise ValueError('Offset direction parallel to curve')
    p=curve(t)
    return tuple(p[k]+distance*normal[k]/size for k in range(3))


def smooth_profile(x, stations):
    """C1 shape-preserving Hermite profile; shared edges evaluate identically."""
    if x <= stations[0][0]:
        return stations[0][1]
    if x >= stations[-1][0]:
        return stations[-1][1]
    slopes = [(b[1]-a[1])/(b[0]-a[0]) for a, b in zip(stations, stations[1:])]
    derivatives = [slopes[0]]
    for before, after in zip(slopes, slopes[1:]):
        derivatives.append(0 if before*after <= 0 else 2*before*after/(before+after))
    derivatives.append(slopes[-1])
    for index, (a, b) in enumerate(zip(stations, stations[1:])):
        if a[0] <= x <= b[0]:
            h = b[0]-a[0]
            t = (x-a[0])/h
            return ((2*t**3-3*t*t+1)*a[1] + (t**3-2*t*t+t)*h*derivatives[index]
                    + (-2*t**3+3*t*t)*b[1] + (t**3-t*t)*h*derivatives[index+1])
    raise ValueError('Invalid surface profile')


@dataclass(frozen=True)
class VehicleDimensions:
    length: float = 4.115
    width: float = 1.79
    roof_height: float = 1.452
    wheelbase: float = 2.5
    track: float = 1.545
    wheel_radius: float = .33
    wheel_width: float = .258
    panel_gap: float = .0035
    panel_thickness: float = .0024
    steer_limit_deg: float = 49
    suspension_jounce: float = .065
    suspension_rebound: float = .055


class VehicleGeometry:
    def __init__(self, dimensions=None):
        self.dimensions = dimensions or VehicleDimensions()
        d = self.dimensions
        if not (3 < d.length < 6 and 1.4 < d.width < 2.4 and 1.2 < d.roof_height < 1.9):
            raise ValueError('Vehicle body dimensions outside supported hatchback construction range')
        if not (2 < d.wheelbase < d.length-.8 and 1.2 < d.track < d.width):
            raise ValueError('Axle dimensions do not fit vehicle')
        if not (.2 < d.wheel_radius < .45 and .15 < d.wheel_width < .38):
            raise ValueError('Invalid wheel envelope')
        if not (.0015 <= d.panel_gap <= .008 and .001 <= d.panel_thickness <= .006):
            raise ValueError('Invalid panel gauge/clearance')
        self.sx, self.sy, self.sz = d.width/1.79, d.roof_height/1.452, d.length/4.115
        self.cowl_z = d.wheelbase/2-.49*self.sz
        self.roof_front_z = self.cowl_z-.42*self.sz
        self.roof_rear_z = -d.wheelbase/2+.21*self.sz
        self.cabin_rear_z = self.roof_rear_z-.58*self.sz

    def body_width(self, z):
        stations = [(-2.0575,.715),(-1.94,.83),(-1.65,.889),(-1.25,.895),
                    (-.6,.878),(.35,.878),(1.25,.895),(1.75,.85),(2.0575,.725)]
        return self.sx*smooth_profile(z/self.sz, stations)

    def belt_height(self, z):
        return self.sy*smooth_profile(z/self.sz, [(-2.0575,.79),(-1.75,.87),(-1.1,.938),
                    (.5,.948),(1.3,.92),(1.8,.87),(2.0575,.79)])

    def arch_lower(self, z):
        d = self.dimensions
        lower = .225*self.sy
        half_width = d.wheel_radius + .105
        # Include tyre centre height, full jounce and transverse shoulder sweep.
        # A tyre's upper corner rises into the arch at steering lock, not just its crown.
        height = 2*d.wheel_radius - .225*self.sy + d.suspension_jounce + .05
        for axle in (-d.wheelbase/2, d.wheelbase/2):
            fraction = abs(z-axle)/half_width
            if fraction < 1:
                lower = max(lower, .225*self.sy + height*sqrt(1-fraction*fraction))
        return lower

    def side_x(self, z, y):
        # The fair body surface exists independently of its wheel apertures.
        # Using arch height here warps the crown into scallops around every cutout.
        lower = .225*self.sy
        t = max(0, min(1, (y-lower)/max(.02, self.belt_height(z)-lower)))
        # Broad shallow crown and a controlled upper shoulder give coherent reflections.
        return self.body_width(z) - .018*self.sx*(1-t)**2 + .012*self.sx*sin(t*pi)

    def side_point(self, side, z, y, offset=0):
        return (side*(self.side_x(z, y)+offset), y, z)

    def side_normal(self, side, z, y):
        e = 1e-5
        dz = (self.side_x(z+e,y)-self.side_x(z-e,y))/(2*e)
        dy = (self.side_x(z,y+e)-self.side_x(z,y-e))/(2*e)
        length = sqrt(1+dy*dy+dz*dz)
        return side/length, -dy/length, -dz/length

    def _door_yz(self, boundary, t):
        bottom=.265*self.sy
        if boundary in ('front','rear'):
            low,high=(.595,.675) if boundary=='front' else (-.775,-.850)
            z=(low+(high-low)*t)*self.sz
            return bottom+(self.belt_height(z)-.012*self.sy-bottom)*t,z
        a,b=(-.775,.595) if boundary=='bottom' else (-.850,.675)
        z=(a+(b-a)*t)*self.sz
        return (bottom if boundary=='bottom' else self.belt_height(z)-.012*self.sy),z

    def _door_inward(self,boundary,t):
        e=1e-5;a=self._door_yz(boundary,max(0,t-e));b=self._door_yz(boundary,min(1,t+e))
        dy,dz=b[0]-a[0],b[1]-a[1];length=sqrt(dy*dy+dz*dz)
        sign=1 if boundary in ('front','bottom') else -1
        return sign*dz/length,-sign*dy/length

    def door_boundary(self,boundary,t,inset=False,side=1):
        y,z=self._door_yz(boundary,t)
        if inset:
            gap=self.dimensions.panel_gap
            normal=self._door_inward(boundary,t)
            adjacent={'front':(('bottom',1),('top',1)),
                      'rear':(('bottom',0),('top',0)),
                      'bottom':(('rear',0),('front',0)),
                      'top':(('rear',1),('front',1))}[boundary]
            corrections=[]
            for endpoint,(other,ot) in enumerate(adjacent):
                n=self._door_inward(boundary,endpoint);m=self._door_inward(other,ot)
                det=n[0]*m[1]-n[1]*m[0]
                corner=(gap*(m[1]-n[1])/det,gap*(n[0]-m[0])/det)
                corrections.append((corner[0]-n[0]*gap,corner[1]-n[1]*gap))
            y+=normal[0]*gap+corrections[0][0]*(1-t)+corrections[1][0]*t
            z+=normal[1]*gap+corrections[0][1]*(1-t)+corrections[1][1]*t
        return self.side_point(side,z,y)

    def door_perimeter(self, side, samples=24, inset=False):
        points=[]
        for boundary,reverse in [('bottom',False),('front',False),('top',True),('rear',True)]:
            for i in range(samples):
                t=i/samples
                points.append(self.door_boundary(boundary,1-t if reverse else t,inset,side))
        return points

    def door_surface(self,side,u,t,inset=True):
        bottom=self.door_boundary('bottom',u,inset,side)
        top=self.door_boundary('top',u,inset,side)
        left=self.door_boundary('rear',t,inset,side)
        right=self.door_boundary('front',t,inset,side)
        corners=[self.door_boundary('bottom',q,inset,side)for q in (0,1)]
        corners +=[self.door_boundary('top',q,inset,side)for q in (0,1)]
        result=[]
        for k in (1,2):
            bilinear=(1-t)*((1-u)*corners[0][k]+u*corners[1][k])+t*((1-u)*corners[2][k]+u*corners[3][k])
            result.append((1-t)*bottom[k]+t*top[k]+(1-u)*left[k]+u*right[k]-bilinear)
        return self.side_point(side,result[1],result[0])

    def quarter_surface(self, side, region, u, t):
        """Coons domain bounded by aperture, belt, arch and end fascia.

        Unlike subtracting a t-dependent arch height, this cannot introduce a
        folded edge when the sloping door boundary crosses the arch station.
        """
        edge='rear' if region=='rear' else 'front'
        end=-self.dimensions.length/2 if region=='rear' else self.dimensions.length/2
        door0=self.door_boundary(edge,0)
        door1=self.door_boundary(edge,1)
        door=self.door_boundary(edge,t)
        a,b=(end,door0[2]) if region=='rear' else (door0[2],end)
        c,e=(end,door1[2]) if region=='rear' else (door1[2],end)
        zb=a+(b-a)*u;zt=c+(e-c)*u
        weight=u if region=='rear' else 1-u
        low=self.arch_lower(zb)+weight*(.265*self.sy-self.arch_lower(door0[2]))
        high=self.belt_height(zt)-.012*self.sy
        end_low=self.arch_lower(end);end_high=self.belt_height(end)-.012*self.sy
        boundary_end=end_low+(end_high-end_low)*t
        boundary_linear=door0[1]*(1-t)+door1[1]*t
        y=(1-t)*low+t*high+weight*(door[1]-boundary_linear)
        z=(1-t)*zb+t*zt
        return self.side_point(side,z,y)

    def roof_point(self, u, t):
        z=self.roof_rear_z+(self.roof_front_z-self.roof_rear_z)*t
        width=self.sx*(.65+.027*sin(pi*t))
        center=self.dimensions.roof_height-.035*(2*t-1)**2*self.sy
        return (width*u, center-.032*self.sy*u*u, z)

    def hood_point(self, u, t):
        z=self.cowl_z+.012*self.sz+(self.dimensions.length/2-.075*self.sz-self.cowl_z-.012*self.sz)*t
        width=self.body_width(z)-.035*self.sx
        edge=smooth_profile(t,[(0,.947*self.sy),(.48,.915*self.sy),(1,.80*self.sy)])
        return (width*u, edge+.028*self.sy*(1-u*u), z)

    def window_quad(self, name, side):
        # Aperture edges, glass and seal all consume these same structural stations.
        front=self.cowl_z-.09*self.sz
        back=-.73*self.sz
        roof_front=self.roof_front_z-.035*self.sz
        b_roof=-.605*self.sz
        if name=='door':
            coordinates=[(.785,.970,front),(.652,1.383,roof_front),(.662,1.410,b_roof),(.824,.962,back)]
        elif name=='quarter':
            coordinates=[(.822,.966,back-.06*self.sz),(.663,1.402,b_roof-.055*self.sz),
                         (.667,1.379,self.roof_rear_z+.02*self.sz),(.794,.988,self.cabin_rear_z+.11*self.sz)]
        else:
            raise ValueError(name)
        return [(side*x*self.sx,y*self.sy,z) for x,y,z in coordinates]

    def window_seal(self, name, side):
        return self.window_quad(name,side)

    def wheel_center(self, tag):
        d=self.dimensions
        return (d.track/2*(1 if tag.endswith('l') else -1),d.wheel_radius,
                d.wheelbase/2*(1 if tag.startswith('f') else -1))

    def static_floor_outer(self,z):
        """Inboard structural limit from the swept tyre envelope plus25mm.

        Front uses the circumscribed swept radius, not just half the tread width;
        this same construction keepout drives pans and axle crossmembers.
        """
        d=self.dimensions
        outer=.745*self.sx
        if abs(z+d.wheelbase/2)<d.wheel_radius+.12:
            outer=min(outer,d.track/2-d.wheel_width/2-.025)
        if abs(z-d.wheelbase/2)<d.wheel_radius+.12:
            swept=sqrt(d.wheel_radius*d.wheel_radius+(d.wheel_width/2)**2)
            outer=min(outer,d.track/2-swept-.025)
        return outer

    def corner(self, tag, travel=0):
        d=self.dimensions
        if not -d.suspension_rebound-1e-10 <= travel <= d.suspension_jounce+1e-10:
            raise ValueError('Travel outside mechanical stops')
        side=1 if tag.endswith('l') else -1
        x,y,z=self.wheel_center(tag)
        return {'hub':(x,y+travel,z),'brake_axis':(1.0,0.0,0.0),
                'strut_top':(side*(d.track/2-.1825),.90*self.sy,z-.015),
                'strut_bottom':(x,y+.01+travel,z),
                'arm_front_mount':(side*.27*self.sx,.24*self.sy,z+.18*self.sz),
                'arm_rear_mount':(side*.27*self.sx,.24*self.sy,z-.18*self.sz),
                'ball_joint':(x,y-.05+travel,z),
                'rack_joint':(side*.36*self.sx,.35*self.sy,z-.10*self.sz)}

    def tyre_points(self, tag, steer_deg=0, travel=0, samples=96):
        x,y,z=self.wheel_center(tag)
        d=self.dimensions
        angle=radians(steer_deg if tag.startswith('f') else 0)
        points=[]
        for dx in (-d.wheel_width/2,0,d.wheel_width/2):
            for j in range(samples):
                phase=2*pi*j/samples
                yy=d.wheel_radius*cos(phase)
                zz=d.wheel_radius*sin(phase)
                points.append((x+dx*cos(angle)+zz*sin(angle),y+yy+travel,z-dx*sin(angle)+zz*cos(angle)))
        return points

    def wheel_arch_clearance(self, tag, steer_deg, travel):
        points=self.tyre_points(tag,steer_deg,travel)
        relevant=[(x,y,z) for x,y,z in points if abs(x)<=self.body_width(z)+.012 and y>=.22*self.sy]
        return {'minimum_vertical_clearance':min(self.arch_lower(z)-y for x,y,z in relevant),
                'samples':len(relevant),'steer_deg':steer_deg,'travel':travel}

    def contract(self):
        d=self.dimensions
        return {'schema_version':1,**asdict(d),'wheel_center_y':d.wheel_radius,
                'axles_z':[d.wheelbase/2,-d.wheelbase/2],
                'corners':{tag:self.corner(tag) for tag in ('fl','fr','rl','rr')},
                'contacts':{'door_gap':{'type':'clearance','metres':d.panel_gap,'tolerance':.00025},
                            'window_seals':{'type':'shared_boundary','tolerance':.0001},
                            'wheel_mounts':{'type':'concentric','tolerance':.0001}},
                'motion_model':'construction envelope; existing native dynamics remains authoritative'}
