import importlib.util
from pathlib import Path
import math
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from vehicle_geometry import VehicleGeometry


class SuspensionConstructionTests(unittest.TestCase):
    def setUp(self):
        path = ROOT / 'aurora_suspension.py'
        self.assertTrue(path.exists(), 'Shared suspension authoring module must exist')
        spec = importlib.util.spec_from_file_location('aurora_suspension', path)
        self.module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.module)

    def test_helix_is_built_on_actual_inclined_damper_axis(self):
        a, b = (.68,.40,1.25), (.59,.82,1.235)
        points = self.module.spring_points(a,b,.065,7,113)
        direction = tuple(b[i]-a[i] for i in range(3))
        length = math.sqrt(sum(x*x for x in direction))
        direction = tuple(x/length for x in direction)
        for index, point in enumerate(points):
            relative = tuple(point[i]-a[i] for i in range(3))
            along = sum(relative[i]*direction[i] for i in range(3))
            self.assertAlmostEqual(along, length*index/112, places=10)
            radius = math.sqrt(sum((relative[i]-along*direction[i])**2 for i in range(3)))
            self.assertAlmostEqual(radius,.065,places=10)

    def test_each_motion_part_has_explicit_shared_hardpoints(self):
        geometry = VehicleGeometry()
        plan = self.module.suspension_plan(geometry)
        for tag in ('fl','fr','rl','rr'):
            corner = geometry.corner(tag)
            parts = [part for part in plan if part['wheel_tag']==tag]
            self.assertTrue(parts)
            roles = {part['native_motion'] for part in parts}
            self.assertTrue({'damper_body','damper_rod','spring','suspension_link'}<=roles)
            damper = next(part for part in parts if part['native_motion']=='damper_body')
            self.assertEqual(tuple(damper['chassis_mount']),corner['strut_top'])
            self.assertEqual(tuple(damper['wheel_mount']),corner['strut_bottom'])
            self.assertTrue(all(part['rigid'] for part in parts if part['native_motion']=='suspension_link'))
            self.assertTrue(any(part.get('steer_follows') for part in parts) if tag.startswith('f') else True)

    def test_spring_wire_does_not_bind_at_full_mechanical_jounce(self):
        geometry = VehicleGeometry()
        for spring in self.module.suspension_plan(geometry):
            if spring['native_motion']!='spring': continue
            axis=tuple(spring['rest_end'][i]-spring['rest_start'][i] for i in range(3))
            compressed_length=math.sqrt(sum(x*x for x in axis))-geometry.dimensions.suspension_jounce
            solid_length=spring['turns']*spring['wire_radius']*2
            self.assertGreater(compressed_length,solid_length+.006,spring['name'])

    def test_rigid_lower_arms_and_both_tie_rods_close_at_full_travel_and_lock(self):
        self.assertTrue(callable(getattr(self.module,'solve_steering',None)),'Kinematic steering closure must be implemented')
        geometry=VehicleGeometry()
        for left in (-.055,0,.065):
            for right in (-.055,0,.065):
                for steer in (-49,-24.5,0,24.5,49):
                    result=self.module.solve_steering(geometry,math.radians(steer),{'fl':left,'fr':right})
                    self.assertTrue(result['reachable'],(left,right,steer,result))
                    self.assertLess(abs((result['angles']['fl']+result['angles']['fr'])/2+math.radians(steer)),1e-7)
                    self.assertLess(max(result['rod_errors'].values()),.0005)
                    for tag,travel in (('fl',left),('fr',right)):
                        point=self.module.lower_arm_hub(geometry,tag,travel)
                        self.assertTrue(point['reachable'])
                        self.assertLess(max(point['arm_errors']),.0005)

    def test_anti_roll_lever_and_drop_link_share_closed_rigid_endpoints(self):
        self.assertTrue(callable(getattr(self.module,'anti_roll_pose',None)))
        geometry=VehicleGeometry()
        for tag in ('fl','fr'):
            for travel in (-.055,0,.065):
                pose=self.module.anti_roll_pose(geometry,tag,travel)
                self.assertTrue(pose['reachable'])
                self.assertLess(pose['arm_error'],.0005)
                self.assertLess(pose['link_error'],.0005)

    def test_splined_halfshaft_keeps_rigid_metal_overlap_through_travel(self):
        geometry=VehicleGeometry()
        parts=self.module.suspension_plan(geometry)
        for tag in ('rl','rr'):
            shafts=[part for part in parts if part['wheel_tag']==tag and part['native_motion'] in ('plunge_shaft_inner','plunge_shaft_outer')]
            self.assertEqual(len(shafts),2)
            total=sum(math.dist(part['rest_start'],part['rest_end']) for part in shafts)
            for travel in (-.055,0,.065):
                pose=self.module.lower_arm_hub(geometry,tag,travel)
                inner=shafts[0]['chassis_mount']
                outer=tuple(shafts[0]['wheel_mount'][i]+pose['shift'][i] for i in range(3))
                self.assertGreater(total-math.dist(inner,outer),.05)

    def test_propeller_shaft_meets_shared_gearbox_output_and_diff_input(self):
        self.assertTrue(callable(getattr(self.module,'driveline_hardpoints',None)))
        from vehicle_geometry import VehicleDimensions
        for wheelbase in (2.5,2.8):
            geometry=VehicleGeometry(VehicleDimensions(wheelbase=wheelbase))
            layout={'output_axis':(0,.44,-.08),'shaft_radius':.0105}
            points=self.module.driveline_hardpoints(geometry,layout)
            self.assertEqual(points['front'],(0,.44,-.08+(wheelbase-2.5)/2))
            self.assertEqual(points['rear'],(0,.34,-wheelbase/2+.15))
            for axis in ('direction','u','v'):
                self.assertAlmostEqual(sum(value*value for value in points[axis]),1,places=10)
            self.assertAlmostEqual(sum(points['direction'][i]*points['u'][i] for i in range(3)),0,places=10)
            self.assertAlmostEqual(sum(points['direction'][i]*points['v'][i] for i in range(3)),0,places=10)

    def test_default_driveline_reads_the_actual_shared_gearbox_layout(self):
        import aurora_mechanics
        self.assertTrue(callable(getattr(aurora_mechanics,'gearbox_layout',None)), 'Source construction requires the shared gearbox output layout')
        geometry=VehicleGeometry()
        layout=aurora_mechanics.gearbox_layout()
        points=self.module.driveline_hardpoints(geometry)
        self.assertEqual(points['front'],tuple(layout['output_axis']))
        self.assertAlmostEqual(points['front'][1],.44,places=10)


if __name__ == '__main__':
    unittest.main()
