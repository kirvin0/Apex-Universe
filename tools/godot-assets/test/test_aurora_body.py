"""Large-surface sampling regressions, independent of Blender."""
import math
from pathlib import Path
import sys
import unittest
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import aurora_body


class BumperSamplingTests(unittest.TestCase):
    def test_long_straight_contour_edges_are_sampled_before_curved_depth_projection(self):
        outer=aurora_body.rounded_bumper_loop(1.72,.53,.075)
        inner=aurora_body.rounded_bumper_loop(1.22,.235,.035)
        self.assertEqual(len(outer),len(inner),'The matched contours must loft without crossed correspondence')
        lengths=[math.dist(a,b)for a,b in zip(outer,outer[1:]+outer[:1])]
        self.assertGreater(min(lengths),1e-5)
        self.assertLess(max(lengths),.1,'A 1.5m unsampled edge flattens the intended curved bumper depth')
        self.assertAlmostEqual(max(p[0]for p in outer),.86)
        self.assertAlmostEqual(max(p[1]for p in outer),.265)


if __name__=='__main__':unittest.main()
