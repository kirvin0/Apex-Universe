import importlib.util
import math
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
try:
    import vehicle_geometry as geometry
except ImportError:
    geometry = None


class VehicleGeometryTests(unittest.TestCase):
    def setUp(self):
        self.assertIsNotNone(geometry, 'Shared vehicle construction module is required')
        self.car = geometry.VehicleGeometry()

    def test_default_axles_match_existing_physics(self):
        self.assertEqual(self.car.wheel_center('fl'), (.7725, .33, 1.25))
        self.assertEqual(self.car.wheel_center('rr'), (-.7725, .33, -1.25))
        self.assertEqual(self.car.contract()['steer_limit_deg'], 49)

    def test_door_contour_uses_actual_body_surface(self):
        for side in (-1, 1):
            for point in self.car.door_perimeter(side, samples=80):
                x, y, z = point
                self.assertLess(abs(abs(x) - self.car.side_x(z, y)), 1e-10)

    def test_real_door_and_aperture_have_prescribed_clearance(self):
        for t in (0, .1, .3, .6, 1):
            for boundary in ('front', 'rear', 'bottom', 'top'):
                p = self.car.door_boundary(boundary, t, inset=False)
                q = self.car.door_boundary(boundary, t, inset=True)
                distance = math.dist(p, q)
                self.assertGreaterEqual(distance, self.car.dimensions.panel_gap * .90)
                self.assertLessEqual(distance, self.car.dimensions.panel_gap * 1.6)

    def test_window_seal_reuses_glass_edge(self):
        for name in ('door', 'quarter'):
            for side in (-1, 1):
                glass = self.car.window_quad(name, side)
                seal = self.car.window_seal(name, side)
                self.assertEqual(glass, seal)

    def test_arch_envelope_clears_full_steering_and_travel(self):
        for tag in ('fl', 'fr', 'rl', 'rr'):
            for steer in (-60, -49, -24.5, 0, 24.5, 49, 60):
                for travel in (-.055, 0, .065):
                    result = self.car.wheel_arch_clearance(tag, steer, travel)
                    self.assertGreaterEqual(result['minimum_vertical_clearance'], -.0001, (tag, steer, travel, result))

    def test_parameter_changes_move_dependent_parts_together(self):
        car = geometry.VehicleGeometry(geometry.VehicleDimensions(wheelbase=2.8, track=1.65, length=4.4, width=1.96, roof_height=1.52))
        self.assertEqual(car.wheel_center('fl'), (.825, .33, 1.4))
        for tag in ('fl', 'fr', 'rl', 'rr'):
            self.assertEqual(car.corner(tag)['hub'], car.wheel_center(tag))
            self.assertEqual(car.corner(tag)['brake_axis'], (1.0, 0.0, 0.0))
        self.assertNotEqual(car.door_boundary('front', .5), self.car.door_boundary('front', .5))
        self.assertAlmostEqual(car.roof_point(0, .5)[1], 1.52, places=7)

    def test_body_profile_has_no_station_kinks(self):
        for z in (-1.65, -1.25, -.6, .35, 1.25, 1.75):
            eps = 1e-5
            left = (self.car.body_width(z) - self.car.body_width(z-eps)) / eps
            right = (self.car.body_width(z+eps) - self.car.body_width(z)) / eps
            self.assertLess(abs(left-right), .002)

    def test_invalid_dimensions_are_rejected(self):
        for values in ({'track': .1}, {'wheelbase': 9}, {'panel_gap': -.001}, {'wheel_radius': 0}):
            with self.assertRaises(ValueError):
                geometry.VehicleGeometry(geometry.VehicleDimensions(**values))

    def test_wheel_cutouts_do_not_warp_the_body_surface(self):
        shifted=geometry.VehicleGeometry(geometry.VehicleDimensions(wheelbase=2.8))
        for z in (-1.25,-1.1,1.1,1.25):
            for y in (.72,.80,.90):
                self.assertAlmostEqual(self.car.side_x(z,y),shifted.side_x(z,y),places=10,
                    msg='An arch is a cutout of the body, not a coordinate system for its crown')

    def test_shared_static_keepouts_clear_front_steering_and_rear_tyres(self):
        self.assertTrue(callable(getattr(self.car,'static_floor_outer',None)))
        for tag in ('fl','fr','rl','rr'):
            x,y,z=self.car.wheel_center(tag)
            limit=self.car.static_floor_outer(z)
            for steer in (-60,-30,0,30,60):
                points=self.car.tyre_points(tag,steer,.065)
                self.assertGreater(min(abs(p[0])for p in points)-limit,.02)


if __name__ == '__main__':
    unittest.main()
