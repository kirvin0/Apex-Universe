"""Review CLI/specification tests run without importing Blender or rendering."""
from contextlib import redirect_stderr
import importlib.util
import io
from pathlib import Path
import subprocess
import sys
import unittest

MODULE = Path(__file__).resolve().parents[1] / "aurora_review.py"
SPEC = importlib.util.spec_from_file_location("aurora_review", MODULE)
REVIEW = importlib.util.module_from_spec(SPEC)
try:
    SPEC.loader.exec_module(REVIEW)
except ModuleNotFoundError as error:
    if error.name not in ("bpy", "mathutils"):
        raise
    REVIEW = None


class AuroraReviewTests(unittest.TestCase):
    def setUp(self):
        self.assertIsNotNone(REVIEW, "Review parser must be import-safe outside Blender")

    def test_defaults_preserve_existing_cycle_studio_quality(self):
        args = REVIEW.parse_args(["--master", "artist.blend", "--output", "review"])
        self.assertEqual((args.renderer, args.lighting, args.samples, args.size),
                         ("cycles", "studio", 24, 1400))
        self.assertEqual(args.shots, [shot["name"] for shot in REVIEW.shot_specs()])

    def test_existing_and_requested_view_names_remain_available(self):
        names = {shot["name"] for shot in REVIEW.shot_specs()}
        self.assertEqual(names, {"front", "rear", "cockpit", "cabin", "engine", "underbody", "wheel",
                                 "front-ortho", "rear-ortho", "side", "top", "door-join", "roof-join", "cabin-reference"})

    def test_reference_cabin_view_is_inside_body_behind_the_front_seats(self):
        shot={s['name']:s for s in REVIEW.shot_specs()}['cabin-reference']
        self.assertFalse(shot['hide_groups'])
        self.assertLess(shot['position'][2],-.9)
        self.assertGreater(shot['target'][2],.4)
        self.assertEqual(shot['position'][0],0)

    def test_comma_selection_keeps_requested_order_and_rejects_unknown_views(self):
        self.assertEqual(REVIEW.select_shots("top,front-ortho,top"), ["top", "front-ortho"])
        with self.assertRaises(ValueError):
            REVIEW.select_shots("front,typo")
        with self.assertRaises(ValueError):
            REVIEW.select_shots("")

    def test_only_declared_cutaways_remove_body_groups(self):
        shots = {shot["name"]: shot for shot in REVIEW.shot_specs()}
        self.assertEqual({name for name, shot in shots.items() if shot["hide_groups"]},
                         {"cabin", "engine", "underbody"})
        self.assertEqual(shots["cabin"]["hide_groups"], ["Shell", "Glass"])
        self.assertEqual(shots["engine"]["hide_groups"], ["Shell", "Glass", "Cockpit"])
        self.assertFalse(shots["underbody"]["floor"])
        self.assertTrue(shots["front"]["floor"])

    def test_orthographic_inspection_views_have_no_perspective_distortion(self):
        shots = {shot["name"]: shot for shot in REVIEW.shot_specs()}
        for name in ("front-ortho", "rear-ortho", "side", "top"):
            self.assertEqual(shots[name]["projection"], "ORTHO")
        self.assertEqual(shots["front"]["projection"], "PERSP")

    def test_orthographic_fit_uses_actual_camera_frame_aspect(self):
        # At scale 1 a wide Blender camera spans 1 horizontally and .625 vertically.
        points = [(-1.1, -.75, -7), (1.1, .75, -7)]
        frame = [(-.5, -.3125, -1), (.5, .3125, -1)]
        self.assertAlmostEqual(REVIEW.fit_ortho_scale(points, frame), 2.688)
        # Portrait cameras fit the other sensor axis; no hard-coded aspect assumption.
        portrait = [(-.3125, -.5, -1), (.3125, .5, -1)]
        self.assertAlmostEqual(REVIEW.fit_ortho_scale(points, portrait), 3.9424)

    def test_eevee_identifier_matches_both_supported_blender_generations(self):
        self.assertEqual(REVIEW.renderer_engine("eevee", (5, 3, 0)), "BLENDER_EEVEE")
        self.assertEqual(REVIEW.renderer_engine("eevee", (4, 5, 16)), "BLENDER_EEVEE_NEXT")
        self.assertEqual(REVIEW.renderer_engine("cycles", (4, 5, 16)), "CYCLES")

    def test_neutral_lighting_has_white_narrow_reflection_strips(self):
        lights = REVIEW.lighting_specs("neutral")
        self.assertGreaterEqual(len(lights), 3)
        self.assertTrue(all(light["color"] == (1, 1, 1) for light in lights))
        self.assertGreaterEqual(sum(light["shape"] == "RECTANGLE" and
                                    light["size"] / light["size_y"] >= 8 for light in lights), 2)

    def test_neutral_rear_and_cutaway_cabin_have_visible_inspection_fill(self):
        fills=REVIEW.inspection_fill_specs("neutral")
        self.assertEqual(set(fills),{"rear-ortho","cabin"})
        self.assertLess(fills["rear-ortho"]["position"][2],-3)
        self.assertGreater(fills["cabin"]["position"][1],1.5)
        self.assertTrue(all(light["color"]==(1,1,1) and light["energy"]>0 for light in fills.values()))
        self.assertEqual(REVIEW.inspection_fill_specs("studio"),{})

    def test_review_floor_meets_actual_ground_and_has_no_near_stage_edge(self):
        spec = REVIEW.floor_spec([(0, 0, -.003), (1, 2, 1.5)])
        self.assertAlmostEqual(spec["top_z"], -.004)
        self.assertAlmostEqual(spec["center_z"] + spec["dimensions"][2] / 2, -.004)
        self.assertGreaterEqual(min(spec["dimensions"][:2]), 1000)

    def test_invalid_settings_and_unknown_shot_fail_before_opening_master(self):
        base = ["--master", "artist.blend", "--output", "review"]
        for extra in (["--size", "0"], ["--samples", "-1"], ["--shot", "typo"],
                      ["--renderer", "bad"], ["--lighting", "bad"]):
            with self.subTest(extra=extra), redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
                REVIEW.parse_args(base + extra)

    def test_help_works_without_blender_and_does_not_open_a_source(self):
        result = subprocess.run([sys.executable, str(MODULE), "--help"], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("--renderer", result.stdout)
        self.assertIn("--lighting", result.stdout)


if __name__ == "__main__":
    unittest.main()
