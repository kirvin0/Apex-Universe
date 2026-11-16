"""Run: blender --background --threads 2 --python test_blender_asset_qa.py."""
import importlib.util
from pathlib import Path
import unittest
import sys

try:
    import bpy
except ImportError:
    bpy = None

MODULE = Path(__file__).resolve().parents[1] / "blender_asset_qa.py"
sys.path.insert(0,str(MODULE.parent))
if MODULE.exists():
    SPEC = importlib.util.spec_from_file_location("blender_asset_qa", MODULE)
    QA = importlib.util.module_from_spec(SPEC)
    SPEC.loader.exec_module(QA)
else:
    QA = None


@unittest.skipUnless(bpy, "Actual Blender source/evaluated mesh tests")
class BlenderAssetQaTests(unittest.TestCase):
    def setUp(self):
        self.assertIsNotNone(QA, "Source + evaluated Blender geometry audit is missing")
        self.previous = bpy.context.window.scene
        self.scene = bpy.data.scenes.new("QA_fixture")
        bpy.context.window.scene = self.scene
        self.addCleanup(self.restore)

    def restore(self):
        bpy.context.window.scene = self.previous
        for obj in list(self.scene.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.scenes.remove(self.scene)

    def mesh(self, name, vertices, faces, **extras):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(vertices, [], faces)
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        self.scene.collection.objects.link(obj)
        for key, value in extras.items():
            obj[key] = value
        return obj

    def audit(self):
        self.scene.view_layers[0].update()
        return QA.audit_scene(self.scene)

    def test_raw_solidify_cage_can_be_open_but_evaluated_solid_must_close(self):
        obj = self.mesh("Editable panel", [(0, 0, 0), (1, 0, 0), (1, 1, 0), (0, 1, 0)],
                        [(0, 1, 2, 3)], qa_role="body_panel", qa_open_surface=False)
        modifier = obj.modifiers.new("Retained gauge", "SOLIDIFY")
        modifier.thickness = 0.0024
        report = self.audit()
        self.assertTrue(report["ok"], report["errors"])
        self.assertEqual(report["stages"]["raw"]["summary"]["boundary_edges"], 4)
        self.assertEqual(report["stages"]["evaluated"]["summary"]["boundary_edges"], 0)
        self.assertEqual(obj.type, "MESH")
        self.assertEqual(len(obj.modifiers), 1)
        self.assertEqual(len(obj.data.polygons), 1)

    def test_bumper_face_shading_does_not_average_across_aperture_walls(self):
        import aurora_body
        outer=[(1,1),(-1,1),(-1,-1),(1,-1)]
        inner=[(.7,.5),(-.7,.5),(-.7,-.5),(.7,-.5)]
        vertices=[(x,y,z)for contour,z in [(outer,0),(inner,0),(inner,-.1),(outer,-.1)]for x,y in contour]
        faces=[(r*4+i,r*4+(i+1)%4,((r+1)%4)*4+(i+1)%4,((r+1)%4)*4+i)for r in range(4)for i in range(4)]
        obj=self.mesh('Aperture wall shading fixture',vertices,faces,qa_role='solid')
        for polygon in obj.data.polygons:polygon.use_smooth=True
        obj.data.update()
        loops=[index for face in obj.data.polygons[:4]for index in face.loop_indices]
        self.assertTrue(any(abs(obj.data.corner_normals[index].vector.z)<.95 for index in loops),
                        'Fixture must reproduce wall normals bending the otherwise flat bumper face')
        original=[tuple(v.co)for v in obj.data.vertices]
        aurora_body.mark_bumper_contours_sharp(obj,4)
        self.assertEqual(original,[tuple(v.co)for v in obj.data.vertices])
        self.assertTrue(all(abs(obj.data.corner_normals[index].vector.z)>.999 for index in loops))

    def test_open_glass_is_semantic_and_does_not_become_a_false_blocker(self):
        self.mesh("Sheet", [(0, 0, 0), (1, 0, 0), (1, 1, 0), (0, 1, 0)],
                  [(0, 1, 2, 3)], qa_role="glass", qa_open_surface=True)
        report = self.audit()
        self.assertTrue(report["ok"], report["errors"])
        self.assertEqual(report["stages"]["evaluated"]["summary"]["boundary_edges"], 4)

    def test_unclosed_declared_solid_is_a_blocker_at_both_stages(self):
        self.mesh("Broken solid", [(0, 0, 0), (1, 0, 0), (0, 1, 0)],
                  [(0, 1, 2)], qa_role="solid")
        report = self.audit()
        self.assertFalse(report["ok"])
        self.assertTrue(all(stage["errors"] for stage in report["stages"].values()))

    def test_geometric_duplicate_and_zero_area_faces_are_blockers(self):
        self.mesh("Broken geometry", [(0, 0, 0), (1, 0, 0), (0, 1, 0),
                                      (0, 0, 0), (1, 0, 0), (0, 1, 0), (2, 0, 0)],
                  [(0, 1, 2), (3, 4, 5), (0, 1, 6)], qa_open_surface=True)
        report = self.audit()
        self.assertFalse(report["ok"])
        self.assertEqual(report["stages"]["raw"]["summary"]["duplicate_faces"], 1)
        self.assertEqual(report["stages"]["raw"]["summary"]["degenerate_triangles"], 1)

    def test_consistently_inward_closed_shell_is_detected(self):
        faces = [(0, 2, 1), (0, 1, 3), (1, 2, 3), (2, 0, 3)]
        self.mesh("Inward", [(0, 0, 0), (1, 0, 0), (0, 1, 0), (0, 0, 1)],
                  [tuple(reversed(face)) for face in faces], qa_role="solid")
        report = self.audit()
        self.assertFalse(report["ok"])
        self.assertTrue(any(error["code"] == "inverted_closed_component" for error in report["errors"]))

    def test_custom_corner_normals_cannot_point_against_the_authored_triangle(self):
        obj = self.mesh("Reversed custom normals", [(0, 0, 0), (1, 0, 0), (0, 1, 0)],
                        [(0, 1, 2)], qa_open_surface=True)
        obj.data.normals_split_custom_set([(0, 0, -1)] * 3)
        report = self.audit()
        self.assertFalse(report["ok"])
        self.assertTrue(any(error["code"] == "flipped_normal_triangles" for error in report["errors"]))

    def test_curve_is_retained_and_its_actual_evaluated_caps_are_checked(self):
        curve = bpy.data.curves.new("Tube source", "CURVE")
        curve.dimensions, curve.bevel_depth, curve.bevel_resolution = "3D", 0.01, 1
        curve.use_fill_caps = True
        spline = curve.splines.new("POLY")
        spline.points.add(1)
        spline.points[0].co, spline.points[1].co = (0, 0, 0, 1), (0, 0, 1, 1)
        obj = bpy.data.objects.new("Tube source", curve)
        obj["qa_role"] = "closed_tube"
        self.scene.collection.objects.link(obj)
        report = self.audit()
        self.assertTrue(report["ok"], report["errors"])
        self.assertEqual(obj.type, "CURVE")
        self.assertGreater(report["stages"]["evaluated"]["summary"]["triangles"], 0)

    def door_fixture(self, gap):
        root = bpy.data.objects.new("Aurora_S1", None)
        root["vehicle_geometry"] = {"panel_gap": 0.0035,
                                    "contacts": {"door_gap": {"metres": 0.0035, "tolerance": 0.00025}}}
        self.scene.collection.objects.link(root)
        # Blender coordinates (game X,-Z,Y), real boundary is inset in both axes.
        self.mesh("Formed quarter and door skin 1",
                  [(1, -gap, gap), (1, -(1-gap), gap),
                   (1, -(1-gap), 1-gap), (1, -gap, 1-gap)],
                  [(0, 1, 2, 3)], qa_role="surface", qa_open_surface=True)
        perimeter = [(0, 0), (-1, 0), (-1, 1), (0, 1)]
        vertices = [(x, y, z) for y, z in perimeter for x in (0.999, 0.98)]
        self.mesh("Door shut line 1", vertices,
                  [(2*i, 2*i+1, 2*((i+1) % 4)+1, 2*((i+1) % 4)) for i in range(4)],
                  qa_role="recessed_jamb", qa_open_surface=True)

    def test_door_contact_measures_meshes_and_catches_moved_panel(self):
        self.door_fixture(0.0035)
        good = self.audit()
        self.assertTrue(good["contacts"]["doors"][0]["ok"], good["contacts"])
        self.assertAlmostEqual(good["contacts"]["doors"][0]["gap_min"], 0.0035, places=6)
        door = self.scene.objects["Formed quarter and door skin 1"]
        for vertex in door.data.vertices:
            vertex.co.y += 0.01
        door.data.update()
        bad = self.audit()
        self.assertFalse(bad["contacts"]["doors"][0]["ok"])
        self.assertTrue(any(error["code"] == "door_panel_gap" for error in bad["errors"]))

    def test_actual_evaluated_vehicle_bounds_catch_a_runaway_modifier(self):
        root = bpy.data.objects.new("Aurora_S1", None)
        root["vehicle_geometry"] = {"length": 4.115, "width": 1.79, "roof_height": 1.452}
        self.scene.collection.objects.link(root)
        obj = self.mesh("Runaway panel", [(-0.1, -0.1, 0.5), (0.1, -0.1, 0.5),
                                          (0.1, 0.1, 0.5), (-0.1, 0.1, 0.5)],
                        [(0, 1, 2, 3)], qa_role="surface", qa_open_surface=True)
        modifier = obj.modifiers.new("Runaway displacement", "DISPLACE")
        modifier.strength, modifier.mid_level = 8, 0
        report = self.audit()
        failures = [error for error in report["errors"] if error["code"] == "vehicle_bounds_exceeded"]
        self.assertTrue(failures)
        self.assertEqual(failures[0]["stage"], "evaluated")
        self.assertEqual(failures[0]["node"], "Runaway panel")

    def test_jamb_cannot_move_forward_to_the_exterior_paint_plane(self):
        self.door_fixture(0.0035)
        self.scene.objects["Door shut line 1"].location.x = 0.0012
        report = self.audit()
        self.assertFalse(report["contacts"]["doors"][0]["ok"])
        self.assertTrue(any(error["code"] == "door_jamb_not_recessed" for error in report["errors"]))

    def test_required_contact_pairs_cannot_disappear_and_leave_a_green_report(self):
        self.door_fixture(0.0035)
        root = self.scene.objects["Aurora_S1"]
        root["vehicle_geometry"].update({"length": 4.115, "width": 1.79, "roof_height": 1.452})
        self.scene.objects["Formed quarter and door skin 1"].name = "Removed door"
        self.scene.objects["Door shut line 1"].name = "Removed jamb"
        report = self.audit()
        self.assertFalse(report["ok"])
        self.assertTrue(any(error["code"] == "missing_door_contact_pair" for error in report["errors"]))

    def test_actual_seal_bvh_contact_fails_after_glass_moves_out_of_the_seal(self):
        root = bpy.data.objects.new("Aurora_S1", None)
        root["vehicle_geometry"] = {"contacts": {"window_seals": {"tolerance": 0.0001}}}
        self.scene.collection.objects.link(root)
        vertices = [(1, 0, 0), (1, -1, 0), (1, -1, 1), (1, 0, 1)]
        glass = self.mesh("Door side glass", vertices, [(0, 1, 2, 3)], qa_open_surface=True)
        curve = bpy.data.curves.new("Seal source", "CURVE")
        curve.dimensions, curve.bevel_depth, curve.bevel_resolution = "3D", 0.008, 1
        spline = curve.splines.new("POLY")
        spline.points.add(3)
        for point, coordinate in zip(spline.points, vertices):
            point.co = (*coordinate, 1)
        spline.use_cyclic_u = True
        seal = bpy.data.objects.new("Bonded window perimeter", curve)
        self.scene.collection.objects.link(seal)
        report = self.audit()
        self.assertTrue(report["contacts"]["window_seals"][0]["ok"])
        glass.location.x = 0.05
        report = self.audit()
        self.assertFalse(report["contacts"]["window_seals"][0]["ok"])
        self.assertTrue(any(error["code"] == "glass_seal_contact" for error in report["errors"]))

    def test_side_exterior_normals_are_checked_against_actual_vehicle_side(self):
        root = bpy.data.objects.new("Aurora_S1", None)
        root["vehicle_geometry"] = {"panel_gap": 0.0035}
        self.scene.collection.objects.link(root)
        self.mesh("Formed front fender 1", [(1, 0, 0), (1, 1, 0), (1, 1, 1), (1, 0, 1)],
                  [(3, 2, 1, 0)], qa_open_surface=True)
        report = self.audit()
        self.assertFalse(report["ok"])
        self.assertTrue(any(error["code"] == "exterior_surface_normals" for error in report["errors"]))

    def test_steep_but_outward_side_surface_is_valid(self):
        root = bpy.data.objects.new("Aurora_S1", None)
        root["vehicle_geometry"] = {"panel_gap": 0.0035}
        self.scene.collection.objects.link(root)
        self.mesh("Formed front fender 1", [(1, 0, 0), (1, 1, 0),
                                           (0.02, 1, 0.2), (0.02, 0, 0.2)],
                  [(0, 1, 2, 3)], qa_open_surface=True)
        report = self.audit()
        self.assertTrue(report["ok"], report["errors"])

    def revision_three_root(self):
        root = bpy.data.objects.new("Aurora_S1", None)
        root["native_revision"] = 3
        root["vehicle_geometry"] = {
            "length": 4.115, "width": 1.79, "roof_height": 1.452,
            "panel_gap": 0.0035,
            "corners": {"rl": {"hub": [0.85, 0.33, -1.4], "strut_top": [0.65, 0.9, -1.415]},
                        "rr": {"hub": [-0.85, 0.33, -1.4], "strut_top": [-0.65, 0.9, -1.415]}}}
        self.scene.collection.objects.link(root)
        return root

    def grid_panel(self, name, points, nu=1, nv=1):
        vertices = [(x, -z, y) for x, y, z in points]
        faces = [(j*(nu+1)+i, (j+1)*(nu+1)+i,
                  (j+1)*(nu+1)+i+1, j*(nu+1)+i+1)
                 for j in range(nv) for i in range(nu)]
        obj = self.mesh(name, vertices, faces, qa_role="surface", qa_open_surface=True)
        obj["qa_grid_nu"], obj["qa_grid_nv"] = nu, nv
        obj["qa_edges"] = {"u0": [j*(nu+1) for j in range(nv+1)],
                           "u1": [j*(nu+1)+nu for j in range(nv+1)],
                           "v0": list(range(nu+1)),
                           "v1": [nv*(nu+1)+i for i in range(nu+1)]}
        return obj

    def panel_gap_fixture(self, group, gap):
        main_name, shoulder_name = (("Bonnet opening panel", "Formed front fender shoulder")
                                    if group == "hood" else ("Rear hatch lower skin", "Rear hatch shoulder closure"))
        z0, z1 = (0, 1) if group == "hood" else (-2, -1.5)
        main = self.grid_panel(main_name, [(-0.6, 0.9, z0), (0.6, 0.9, z0),
                                           (-0.6, 0.9, z1), (0.6, 0.9, z1)])
        for side in (-1, 1):
            self.grid_panel(shoulder_name, [(side*(0.6+gap), 0.9, z0), (side*0.8, 0.9, z0),
                                            (side*(0.6+gap), 0.9, z1), (side*0.8, 0.9, z1)])
        return main

    def test_generic_fixtures_explicitly_skip_aurora_only_contact_extensions(self):
        self.mesh("Generic sheet", [(0, 0, 0), (1, 0, 0), (0, 1, 0)],
                  [(0, 1, 2)], qa_open_surface=True)
        report = self.audit()
        self.assertEqual(report["coverage"].get("opening_panel_gaps", {}).get("status"), "unsupported")
        self.assertEqual(report["coverage"].get("wing_mounts", {}).get("status"), "unsupported")
        self.assertEqual(report["coverage"].get("wheelhouse_alignment", {}).get("status"), "unsupported")

    def test_zero_hood_and_hatch_side_gaps_are_real_geometry_blockers(self):
        self.revision_three_root()
        self.panel_gap_fixture("hood", 0)
        self.panel_gap_fixture("hatch", 0)
        report = self.audit()
        pairs = report["contacts"].get("panel_gaps", [])
        self.assertEqual(len(pairs), 4)
        self.assertTrue(all(not pair["ok"] for pair in pairs))
        self.assertTrue({"hood_side_gap", "hatch_side_gap"} <= {e["code"] for e in report["errors"]})

    def test_nominal_panel_gaps_use_actual_edges_and_detect_a_moved_panel(self):
        self.revision_three_root()
        hood = self.panel_gap_fixture("hood", 0.0035)
        self.panel_gap_fixture("hatch", 0.0035)
        report = self.audit()
        pairs = report["contacts"].get("panel_gaps", [])
        self.assertEqual(len(pairs), 4)
        self.assertTrue(all(pair["ok"] for pair in pairs), pairs)
        hood.location.x += 0.001
        report = self.audit()
        self.assertTrue(any(e["code"] == "hood_side_gap" for e in report["errors"]))

    def test_panel_contact_uses_world_geometry_after_rebasing_artist_origins(self):
        from mathutils import Vector
        self.revision_three_root()
        self.panel_gap_fixture("hood", 0.0035)
        for obj in self.scene.objects:
            if obj.type == "MESH" and obj.name.startswith("Formed front fender shoulder"):
                center = sum((vertex.co for vertex in obj.data.vertices), Vector())/len(obj.data.vertices)
                center.x += 0.5 if center.x > 0 else -0.5
                for vertex in obj.data.vertices:
                    vertex.co -= center
                obj.location = center
        report = self.audit()
        hood = [item for item in report["contacts"].get("panel_gaps", []) if item["group"] == "hood"]
        self.assertEqual(len(hood), 2)
        self.assertTrue(all(item["ok"] for item in hood), hood)

    def wing_fixture(self, offset, solid=True):
        self.grid_panel("Rear hatch lower skin", [(-0.8, 1, -2.1), (0.8, 1, -2.1),
                                                   (-0.8, 1, -1.5), (0.8, 1, -1.5)])
        for side in (-1, 1):
            points = [(side*0.64, 1+offset, -1.68), (side*0.64, 1.4, -1.68),
                      (side*0.64, 1.4, -1.91), (side*0.64, 1+offset, -1.91)]
            upright = self.mesh("Wing upright", [(x, -z, y) for x, y, z in points],
                                [(0, 1, 2, 3)], qa_role="structural_sheet", qa_open_surface=True)
            if solid:
                modifier = upright.modifiers.new("Upright structural thickness", "SOLIDIFY")
                modifier.thickness = 0.008

    def test_wing_bottoms_are_measured_against_the_actual_hatch_surface(self):
        self.revision_three_root()
        self.wing_fixture(0.08)
        report = self.audit()
        mounts = report["contacts"].get("wing_mounts", [])
        self.assertEqual(len(mounts), 2)
        self.assertTrue(all(not mount["ok"] for mount in mounts))
        self.assertTrue(any(e["code"] == "wing_mount_clearance" for e in report["errors"]))

    def test_wing_embed_within_four_millimetres_is_valid_but_open_support_is_not(self):
        self.revision_three_root()
        self.wing_fixture(-0.002, solid=False)
        report = self.audit()
        mounts = report["contacts"].get("wing_mounts", [])
        self.assertEqual(len(mounts), 2)
        self.assertTrue(all(mount["max_hatch_distance"] < 0.004 for mount in mounts))
        self.assertTrue(any(e["code"] == "wing_support_open" for e in report["errors"]))

    def test_actual_solidified_wing_foot_cannot_exceed_mount_depth_when_its_centreline_fits(self):
        self.revision_three_root()
        self.wing_fixture(0, solid=True)
        for obj in self.scene.objects:
            if obj.type == "MESH" and obj.name.startswith("Wing upright"):
                for index in (1, 2):
                    obj.data.vertices[index].co.x += 0.4
                obj.modifiers[0].thickness = 0.016
                obj.modifiers[0].offset = 0
                obj.data.update()
        report = self.audit()
        self.assertTrue(any(e["code"] == "wing_mount_clearance" for e in report["errors"]))

    def test_wheelhouse_towers_follow_nondefault_corner_positions_in_actual_geometry(self):
        self.revision_three_root()
        towers = []
        for side in (-1, 1):
            center = (side*0.63, 0.6, -1.4)
            points = [(center[0]+dx, center[1]+dy, center[2]+dz)
                      for dx, dy, dz in [(-0.2,-0.15,-0.28),(0.2,-0.15,-0.28),(0.2,0.15,-0.28),(-0.2,0.15,-0.28),
                                         (-0.2,-0.15,0.28),(0.2,-0.15,0.28),(0.2,0.15,0.28),(-0.2,0.15,0.28)]]
            towers.append(self.mesh("Finished rear wheelhouse spring tower", [(x,-z,y) for x,y,z in points],
                                    [(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]))
        report = self.audit()
        alignment = report["contacts"].get("wheelhouse_towers", [])
        self.assertEqual(len(alignment), 2)
        self.assertTrue(all(item["ok"] for item in alignment), alignment)
        for obj in towers:
            obj.location.y -= 0.15  # the old fixed Z is 150mm ahead of this axle.
        report = self.audit()
        self.assertTrue(any(e["code"] == "wheelhouse_corner_alignment" for e in report["errors"]))

    def test_precise_wheelhouse_construction_anchor_replaces_the_strut_cover_fallback(self):
        root = self.revision_three_root()
        root["construction_anchors"] = {"rear_wheelhouse_centers": {
            "rl": [0.4985, 0.6, -1.4], "rr": [-0.4985, 0.6, -1.4]}}
        root["vehicle_geometry"]["wheel_width"] = 0.258
        root["vehicle_geometry"]["corners"]["rl"]["hub"] = [0.7725, 0.33, -1.4]
        root["vehicle_geometry"]["corners"]["rr"]["hub"] = [-0.7725, 0.33, -1.4]
        for side in (-1, 1):
            center = (side*0.4985, 0.6, -1.4)
            points = [(center[0]+dx, center[1]+dy, center[2]+dz)
                      for dx, dy, dz in [(-0.13,-0.15,-0.28),(0.13,-0.15,-0.28),(0.13,0.15,-0.28),(-0.13,0.15,-0.28),
                                         (-0.13,-0.15,0.28),(0.13,-0.15,0.28),(0.13,0.15,0.28),(-0.13,0.15,0.28)]]
            self.mesh("Finished rear wheelhouse spring tower", [(x,-z,y) for x,y,z in points],
                      [(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)])
        report = self.audit()
        towers = report["contacts"].get("wheelhouse_towers", [])
        self.assertEqual(len(towers), 2)
        self.assertTrue(all(item["ok"] for item in towers), towers)
        self.assertTrue(all(abs(item["inner_tyre_clearance"]-0.015) < 1e-5 for item in towers))
        tyre_objects = []
        for side, tag in ((1, "rl"), (-1, "rr")):
            center = (side*0.7725, 0.33, -1.4)
            points = [(center[0]+dx, center[1]+dy, center[2]+dz)
                      for dx, dy, dz in [(-0.129,-0.33,-0.33),(0.129,-0.33,-0.33),(0.129,0.33,-0.33),(-0.129,0.33,-0.33),
                                         (-0.129,-0.33,0.33),(0.129,-0.33,0.33),(0.129,0.33,0.33),(-0.129,0.33,0.33)]]
            tyre_objects.append(self.mesh("S1 radial tyre "+tag, [(x,-z,y) for x,y,z in points],
                                          [(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]))
        for tyre, side in zip(tyre_objects, (1, -1)):
            tyre.location.x = -side*0.01
        report = self.audit()
        self.assertTrue(any(e["code"] == "wheelhouse_corner_alignment" for e in report["errors"]))


if __name__ == "__main__":
    unittest.main(argv=[__file__])
