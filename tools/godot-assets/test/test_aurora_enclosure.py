import sys,unittest,math
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from aurora_enclosure import liner_sections
from vehicle_geometry import VehicleGeometry,VehicleDimensions

class EnclosureTests(unittest.TestCase):
    def geometries(self):
        return [VehicleGeometry(),VehicleGeometry(VehicleDimensions(length=4.4,width=1.96,roof_height=1.52,wheelbase=2.8,track=1.65))]

    def test_floor_shoulders_and_door_liners_share_exact_vertices(self):
        for g in self.geometries():
            sections=liner_sections(g)
            self.assertGreater(len(sections),100)
            for row in sections:
                self.assertEqual(len(row),8)
                for a,b in zip(row,reversed(row)):
                    self.assertAlmostEqual(a[0],-b[0]);self.assertEqual(a[1:],b[1:])
                self.assertGreater(row[7][0],row[5][0])
                self.assertGreater(row[7][1],row[6][1])
                self.assertGreaterEqual(row[5][1],row[4][1])

    def test_wheelhouse_roof_keeps_the_real_full_jounce_tyre_envelope_clear(self):
        for g in self.geometries():
            d=g.dimensions
            for row in liner_sections(g):
                dz=row[0][2]+d.wheelbase/2
                if abs(dz)>=d.wheel_radius:continue
                tyre_top=d.wheel_radius+d.suspension_jounce+math.sqrt(d.wheel_radius**2-dz**2)
                self.assertGreaterEqual(row[5][1]-.008-tyre_top,.025)
                self.assertLessEqual(row[5][0]+.008,d.track/2-d.wheel_width/2-.025)

    def test_no_near_duplicate_stations_and_arch_ends_reach_the_floor(self):
        for g in self.geometries():
            sections=liner_sections(g);d=g.dimensions
            self.assertGreaterEqual(min(b[0][2]-a[0][2]for a,b in zip(sections,sections[1:])),.004-1e-9)
            end=-d.wheelbase/2+d.wheel_radius+d.suspension_jounce+.035
            row=min(sections,key=lambda r:abs(r[0][2]-end))
            self.assertAlmostEqual(row[0][2],end)
            self.assertAlmostEqual(row[5][1],row[4][1],places=7)
