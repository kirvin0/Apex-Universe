import importlib.util
from pathlib import Path
import sys
import unittest
import math
from collections import Counter
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
try:
    from aurora_mechanics import perforated_rotor, involute_gear, gear_pairs
except ImportError:
    perforated_rotor=involute_gear=gear_pairs=None


class MechanicsTests(unittest.TestCase):
    def test_large_factory_gears_have_valid_monotonic_root_profiles(self):
        for left,right,module in gear_pairs():
            for teeth in (left,right):
                vertices,_=involute_gear(teeth,module)
                outline=vertices[:len(vertices)//4]
                angles=[math.atan2(p[1],p[0])for p in outline]
                for a,b in zip(angles,angles[1:]+angles[:1]):
                    self.assertLess((b-a)%(2*math.pi),math.pi/teeth)
                self.assertGreaterEqual(min(math.hypot(x,y)for x,y,z in outline),module*(teeth/2-1.25)-1e-10)

    def test_stock_gear_teeth_match_actual_factory_catalog_ratios(self):
        import json
        catalog=json.loads((Path(__file__).resolve().parents[3]/'games/apex-grand-prix-godot/data/catalog.json').read_text(encoding='utf-8'))
        stock=next(car for car in catalog['cars']if car['id']=='aurora')['hardware']['ratios']
        self.assertEqual(len(stock),len(gear_pairs()))
        for expected,(left,right,module) in zip(stock,gear_pairs()):
            self.assertAlmostEqual(left/right,expected,places=10)

    def test_actual_mating_profiles_do_not_penetrate_at_either_end_or_midplane(self):
        from aurora_mechanics import mating_helix
        def inside(p,poly):
            hit=False
            for a,b in zip(poly,poly[1:]+poly[:1]):
                if (a[1]>p[1])!=(b[1]>p[1]) and p[0]<(b[0]-a[0])*(p[1]-a[1])/(b[1]-a[1])+a[0]:hit=not hit
            return hit
        def distance(p,a,b):
            vx,vy=b[0]-a[0],b[1]-a[1];squared=vx*vx+vy*vy
            t=max(0,min(1,((p[0]-a[0])*vx+(p[1]-a[1])*vy)/squared))if squared else 0
            return math.hypot(p[0]-a[0]-t*vx,p[1]-a[1]-t*vy)
        for left,right,module in gear_pairs():
            for section in (0,.5,1):
                polygons=[]
                for x,teeth,phase,twist in zip((0,.105),(left,right),(0,math.pi+math.pi/right),mating_helix(left,right)):
                    vertices,_=involute_gear(teeth,module,helix=twist);n=len(vertices)//4
                    lower=vertices[:n];upper=vertices[2*n:3*n]
                    cross=[tuple(a[k]*(1-section)+b[k]*section for k in (0,1))for a,b in zip(lower,upper)]
                    polygons.append([(x+xx*math.cos(phase)-yy*math.sin(phase),xx*math.sin(phase)+yy*math.cos(phase))for xx,yy in cross])
                for src,dst in ((polygons[0],polygons[1]),(polygons[1],polygons[0])):
                    depth=max((min(distance(p,a,b)for a,b in zip(dst,dst[1:]+dst[:1]))for p in src if inside(p,dst)),default=0)
                    self.assertLess(depth,.00005,(left,right,section,depth))

    def test_pair_shafts_fit_bores_and_share_handed_linear_pitch(self):
        import aurora_mechanics as mechanics
        self.assertTrue(callable(getattr(mechanics,'gearbox_layout',None)))
        layout=mechanics.gearbox_layout()
        self.assertLess(layout['shaft_radius'],layout['bore_radius'])
        self.assertAlmostEqual(layout['shaft_axes'][1][0]-layout['shaft_axes'][0][0],.105)
        for left,right,module in gear_pairs():
            twists=mechanics.mating_helix(left,right)
            self.assertAlmostEqual(left*twists[0]+right*twists[1],0,places=10)

    def assert_closed(self,vertices,faces):
        edges=Counter()
        for face in faces:
            self.assertEqual(len(face),len(set(face)))
            for a,b in zip(face,face[1:]+face[:1]):edges[tuple(sorted((a,b)))]+=1
        self.assertTrue(all(n==2 for n in edges.values()),Counter(edges.values()))
        return len(vertices)-len(edges)+len(faces)

    def test_rotor_has_real_through_holes_and_closed_manifold(self):
        self.assertIsNotNone(perforated_rotor)
        vertices,faces=perforated_rotor()
        # Central opening +64 drillings: genus65, not cylinders over a solid disc.
        self.assertEqual(self.assert_closed(vertices,faces),2-2*65)
        self.assertLess(sum(len(f)-2 for f in faces),6000)

    def test_gears_share_pitch_and_actual_shaft_distance(self):
        self.assertIsNotNone(gear_pairs)
        for left,right,module in gear_pairs():
            self.assertAlmostEqual((left+right)*module/2,.105,places=10)
            self.assertGreaterEqual(min(left,right),18)

    def test_involute_gear_is_closed_and_has_no_zero_area_triangles(self):
        self.assertIsNotNone(involute_gear)
        for teeth in (18,24,42):
            vertices,faces=involute_gear(teeth,.0035)
            self.assertEqual(self.assert_closed(vertices,faces),0) # One shaft bore.
            for face in faces:
                a=vertices[face[0]]
                for j in range(1,len(face)-1):
                    b,c=vertices[face[j]],vertices[face[j+1]]
                    u=[b[i]-a[i] for i in range(3)];v=[c[i]-a[i] for i in range(3)]
                    cross=[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]]
                    self.assertGreater(sum(x*x for x in cross),1e-22)


if __name__=='__main__':unittest.main()
