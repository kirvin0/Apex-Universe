import sys,unittest,math
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
try:
    from vehicle_cabin import CabinLayout
except ImportError:
    CabinLayout=None
from vehicle_geometry import VehicleGeometry,VehicleDimensions

class CabinLayoutTests(unittest.TestCase):
    def layout(self,**dimensions):
        self.assertIsNotNone(CabinLayout,'Shared cabin construction module is required')
        return CabinLayout(VehicleGeometry(VehicleDimensions(**dimensions)))

    def test_reference_places_cluster_behind_driver_wheel_and_console_between_seats(self):
        c=self.layout();a=c.anchors
        self.assertGreater(a['steering'][0],0)
        self.assertEqual(a['cluster'][0],a['steering'][0])
        self.assertGreater(a['cluster'][2],a['steering'][2]+.15)
        self.assertGreater(a['cluster'][1],a['steering'][1])
        self.assertEqual(a['console'][0],0)
        self.assertGreater(a['driver_seat'][0],a['shifter'][0])
        self.assertLess(a['passenger_seat'][0],a['shifter'][0])
        self.assertGreater(a['handbrake'][0],0,'Handbrake remains on the driver side of the tunnel')

    def test_enlarged_car_keeps_manufactured_seats_and_coupled_dash_clearances(self):
        stock=self.layout();wide=self.layout(length=4.4,width=1.96,roof_height=1.52,wheelbase=2.8,track=1.65)
        self.assertGreater(wide.anchors['driver_seat'][0],stock.anchors['driver_seat'][0])
        self.assertEqual(wide.seat_width,stock.seat_width)
        self.assertAlmostEqual(wide.anchors['cluster'][2]-wide.anchors['steering'][2],stock.anchors['cluster'][2]-stock.anchors['steering'][2])
        self.assertGreater(wide.dash_width,stock.dash_width)
        self.assertLess(wide.anchors['shifter'][1],wide.anchors['steering'][1]-.10)

    def test_instrument_pedal_and_mirror_contract_is_explicit(self):
        c=self.layout();contract=c.contract()
        self.assertEqual(contract['schema_version'],1)
        self.assertEqual(contract['display_size'],[512,256])
        self.assertEqual(set(contract['mirror_roles']),{'mirror_center','mirror_left','mirror_right'})
        self.assertEqual(set(contract['pedal_roles']),{'pedal_throttle','pedal_brake','pedal_clutch'})
        self.assertGreater(c.anchors['pedal_throttle'][2],c.anchors['driver_seat'][2]+.6)
        self.assertLess(c.anchors['pedal_clutch'][0],c.anchors['pedal_throttle'][0]+.4)

    def test_tunnel_covers_real_gearcase_and_bellhousing_without_widening_seat_gap(self):
        c=self.layout()
        samples=c.tunnel_sections
        rear=min(samples,key=lambda row:abs(row[0]+.5))
        self.assertLess(rear[2]*2,.27)
        case=min(samples,key=lambda row:abs(row[0]-.2))
        self.assertGreater(case[1]+case[2],.1975+.015)
        self.assertLess(case[1]-case[2],-.0925-.015)
        self.assertGreater(case[3],.53+.015)
        bell=min(samples,key=lambda row:abs(row[0]-.63))
        self.assertGreater(bell[2],.21+.015)
        self.assertGreater(bell[3],.64+.02)
        self.assertGreater(c.anchors['shifter'][1],case[3]+.008)

    def test_pedal_pads_clear_the_finished_floor_through_the_entire_stroke(self):
        for c in [self.layout(),self.layout(length=4.4,width=1.96,roof_height=1.52,wheelbase=2.8,track=1.65)]:
            floor=.274+c.geometry.dimensions.wheel_radius-.33
            for role,height,limit in [('pedal_throttle',.145,-.25),('pedal_brake',.113,-.20),('pedal_clutch',.113,-.25)]:
                for step in range(13):
                    angle=limit*step/12
                    for y in [-.122-height/2,-.122+height/2]:
                        for z in [-.0345,-.0295]:
                            actual=c.anchors[role][1]+y*math.cos(angle)-z*math.sin(angle)
                            self.assertGreaterEqual(actual-floor,.010,role+' must not enter the floor at pose '+str(step))

if __name__=='__main__':unittest.main()
