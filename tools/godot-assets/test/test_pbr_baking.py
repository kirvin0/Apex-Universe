"""Texture-bake math and optional real Blender integration regression tests."""
import importlib.util
import math
from pathlib import Path
import tempfile
import unittest

try:
    import bpy
except ImportError:
    bpy = None


MODULE = Path(__file__).resolve().parents[1] / "pbr_baking.py"
if MODULE.exists():
    SPEC = importlib.util.spec_from_file_location("pbr_baking", MODULE)
    BAKING = importlib.util.module_from_spec(SPEC)
    SPEC.loader.exec_module(BAKING)
else:
    BAKING = None


class TileBakingTests(unittest.TestCase):
    def setUp(self):
        self.assertIsNotNone(BAKING, "Production high-to-low texture baking is missing")

    def test_each_authored_relief_is_periodic_in_position_and_slope(self):
        for kind in ("seat_fabric", "dashboard_polymer", "cast_metal"):
            for coordinate in (0, 0.123, 0.5, 0.991, 1):
                with self.subTest(kind=kind, coordinate=coordinate):
                    self.assertAlmostEqual(BAKING.surface_height(kind, 0, coordinate),
                                           BAKING.surface_height(kind, 1, coordinate), places=12)
                    self.assertAlmostEqual(BAKING.surface_height(kind, coordinate, 0),
                                           BAKING.surface_height(kind, coordinate, 1), places=12)
                    for a, b in zip(BAKING.surface_normal(kind, 0, coordinate),
                                    BAKING.surface_normal(kind, 1, coordinate)):
                        self.assertAlmostEqual(a, b, places=7)

    def test_reliefs_are_distinct_nonflat_geometry_within_bounded_ray_height(self):
        signatures = []
        for kind in ("seat_fabric", "dashboard_polymer", "cast_metal"):
            values = [BAKING.surface_height(kind, x / 29, y / 31)
                      for y in range(32) for x in range(30)]
            self.assertGreater(max(values)-min(values), 1e-5)
            self.assertGreater(min(values), 0)
            self.assertLess(max(values), BAKING.RECIPES[kind]["cage_extrusion"])
            signatures.append(tuple(round(x, 8) for x in values))
        self.assertEqual(len(set(signatures)), 3)

    def test_identity_normal_calibration_rejects_gamma_or_channel_errors(self):
        good = BAKING.calibrate_identity_normal([0.5, 0.5, 1, 1] * 16)
        self.assertTrue(good["ok"])
        bad = BAKING.calibrate_identity_normal([0.735, 0.735, 1, 1] * 16)
        self.assertFalse(bad["ok"])

    def test_orm_packs_real_ao_red_then_linear_roughness_and_metallic(self):
        packed = BAKING.pack_orm_pixels([0.2, 0.2, 0.2, 1, 0.8, 0.8, 0.8, 1], 0.6, 0.7)
        self.assertEqual(packed, [0.2, 0.6, 0.7, 1, 0.8, 0.6, 0.7, 1])

    def test_orm_cannot_hide_nonfinite_bake_pixels(self):
        with self.assertRaises(ValueError):
            BAKING.pack_orm_pixels([float("nan"), 0, 0, 1], 0.5, 0)

    def test_seam_validation_rejects_a_step_at_the_tile_wrap(self):
        width = 32
        pixels = [channel for y in range(width) for x in range(width)
                  for channel in (x/(width-1), 0.5, 1, 1)]
        report = BAKING.seam_metrics(pixels, width, width)
        self.assertFalse(report["ok"])
        self.assertGreater(report["wrap_p95"], 0.5)

    def test_seam_validation_accepts_continuous_periodic_texel_centres(self):
        width = 32
        pixels = [channel for y in range(width) for x in range(width)
                  for channel in (0.5+0.2*math.sin(2*math.pi*(x+0.5)/width),
                                  0.5+0.2*math.sin(2*math.pi*(y+0.5)/width), 1, 1)]
        self.assertTrue(BAKING.seam_metrics(pixels, width, width)["ok"])

    def test_normal_validation_rejects_invalid_tangent_space_vectors(self):
        self.assertTrue(BAKING.normal_metrics([0.5, 0.5, 1, 1] * 4)["ok"])
        self.assertFalse(BAKING.normal_metrics([0, 0, 0, 1] * 4)["ok"])
        self.assertFalse(BAKING.normal_metrics([float("nan"), 0.5, 1, 1] * 4)["ok"])


@unittest.skipUnless(bpy is not None, "Run with Blender --background --threads 2 --python this_test.py")
class BlenderTileIntegrationTests(unittest.TestCase):
    def test_real_high_to_low_bake_preserves_open_scene_and_retains_packed_sources(self):
        self.assertIsNotNone(BAKING)
        scene = bpy.context.scene
        scene.render.engine = "BLENDER_EEVEE"
        scene.render.resolution_x, scene.render.resolution_y = 713, 419
        scene.render.threads_mode, scene.render.threads = "FIXED", 1
        original_threads = scene.render.threads  # --threads overrides RNA on 5.3.
        original_objects = {obj.as_pointer(): (obj.matrix_world.copy(), obj.select_get())
                            for obj in scene.objects}
        original_file = bpy.data.filepath
        original_active = bpy.context.view_layer.objects.active
        with tempfile.TemporaryDirectory(prefix="tile-bake-test-",
                                         dir="D:/APEX-Art/Aurora-production") as directory:
            report = BAKING.bake_material_tiles(directory, 256)
            self.assertTrue(report["ok"], report)
            self.assertTrue(report["original_scene_preserved"])
            self.assertEqual(bpy.context.scene, scene)
            self.assertEqual(bpy.data.filepath, original_file)
            self.assertEqual(scene.render.engine, "BLENDER_EEVEE")
            self.assertEqual((scene.render.resolution_x, scene.render.resolution_y), (713, 419))
            self.assertEqual(scene.render.threads, original_threads)
            self.assertEqual(bpy.context.view_layer.objects.active, original_active)
            self.assertEqual({obj.as_pointer() for obj in scene.objects}, set(original_objects))
            for obj in scene.objects:
                matrix, selected = original_objects[obj.as_pointer()]
                self.assertEqual(obj.matrix_world, matrix)
                self.assertEqual(obj.select_get(), selected)
            self.assertEqual(len(list(Path(directory).glob("*-normal.png"))), 3)
            self.assertEqual(len(list(Path(directory).glob("*-ao.png"))), 3)
            self.assertEqual(len(list(Path(directory).glob("*-orm.png"))), 3)
            for material in report["materials"].values():
                self.assertEqual(material["provenance"]["high_triangles"], 32768)
                self.assertEqual(material["provenance"]["low_triangles"], 2)
                self.assertTrue(material["checks"]["normal_direction"]["ok"])
                self.assertLess(material["checks"]["ao_finite"]["min"], 1)
            with bpy.data.libraries.load(report["source_blend"], link=False) as (source, target):
                self.assertEqual(len(source.scenes), 1)
                target.scenes = source.scenes
            retained = target.scenes[0]
            self.assertEqual(len(retained.objects), 8)
            lows = [obj for obj in retained.objects if obj.get("bake_role") == "low"]
            highs = [obj for obj in retained.objects if obj.get("bake_role") == "high"]
            self.assertEqual(len(lows), 4)
            self.assertEqual(len(highs), 4)
            for low in lows:
                self.assertEqual(len(low.data.polygons), 2)
                self.assertTrue(low.data.uv_layers.active)
                images = [node.image for node in low.data.materials[0].node_tree.nodes
                          if node.type == "TEX_IMAGE"]
                self.assertTrue(images)
                self.assertTrue(all(image.packed_file for image in images))


if __name__ == "__main__":
    unittest.main(argv=[__file__])
