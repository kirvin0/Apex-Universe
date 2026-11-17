"""Shared cabin hardpoints in the existing metre/+Y-up/+Z-nose frame."""
from dataclasses import dataclass
from vehicle_geometry import VehicleGeometry

PEDAL_LIMITS={'pedal_throttle':-.25,'pedal_brake':-.20,'pedal_clutch':-.25}

@dataclass(frozen=True)
class CabinLayout:
    geometry: VehicleGeometry

    @property
    def seat_width(self):return .46

    @property
    def dash_width(self):return 1.49*self.geometry.sx

    @property
    def anchors(self):
        g=self.geometry;seat=.36*g.sx;cowl=g.cowl_z
        pedal_y=.274+g.dimensions.wheel_radius-.33+.216
        return {'driver_seat':(seat,.44,-.46*g.dimensions.wheelbase/2.5),
                'passenger_seat':(-seat,.44,-.46*g.dimensions.wheelbase/2.5),
                'steering':(seat,.760*g.sy,cowl-.54),
                'cluster':(seat,.94*g.sy,cowl-.285),
                'console':(0,.740*g.sy,cowl-.335),
                'shifter':(0,.584,cowl-.75),
                'handbrake':(.095,.48,cowl-1.0),
                'pedal_throttle':(seat-.08,pedal_y,cowl-.28),
                'pedal_brake':(seat+.025,pedal_y,cowl-.28),
                'pedal_clutch':(seat+.145,pedal_y,cowl-.28),
                'mirror_center':(0,1.29*g.sy,cowl-.40),
                'lamp':(0,1.395*g.sy,-.12*g.sz)}

    @property
    def tunnel_sections(self):
        shift=self.geometry.dimensions.wheelbase/2-1.25
        return [(-self.geometry.dimensions.wheelbase/2+.235,0,.12,.40),
                (-.5+shift,0,.12,.43),(-.20+shift,0,.12,.50),
                (-.08+shift,.0525,.17,.56),(.20+shift,.0525,.17,.56),
                (.42+shift,.0525,.17,.56),(.55+shift,0,.235,.67),
                (.63+shift,0,.235,.67),(self.geometry.cowl_z-.03,0,.235,.67)]

    def contract(self):
        return {'schema_version':1,'anchors':{key:list(value)for key,value in self.anchors.items()},
                'display_size':[512,256],'mirror_roles':['mirror_center','mirror_left','mirror_right'],
                'pedal_roles':['pedal_throttle','pedal_brake','pedal_clutch'],
                'steering_ratio':1.4,'reference':'user approved front cabin image; fitted to factory Aurora dimensions',
                'scope':'presentation hardpoints; original driving-force model remains authoritative'}

def tunnel_mesh(geometry,trim=False):
    vertices=[];sections=CabinLayout(geometry).tunnel_sections
    for z,center,width,top in sections:
        offset=.014 if trim else 0;w=width+offset;h=top+offset;floor=.27 if trim else .22
        for x,y in [(-w,floor),(-w,h-.045),(-w*.69,h-.015),(0,h),(w*.69,h-.015),(w,h-.045),(w,floor)]:vertices.append((center+x,y,z))
    faces=[(j*7+i,(j+1)*7+i,(j+1)*7+i+1,j*7+i+1)for j in range(len(sections)-1)for i in range(6)]
    return vertices,faces
