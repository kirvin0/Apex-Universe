"""Real, minimal binary glTF fixtures for the production geometry audit."""
import importlib.util
import json
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import unittest


MODULE = Path(__file__).resolve().parents[1] / "geometry_qa.py"
if MODULE.exists():
    SPEC = importlib.util.spec_from_file_location("geometry_qa", MODULE)
    QA = importlib.util.module_from_spec(SPEC)
    SPEC.loader.exec_module(QA)
else:
    QA = None


def write_glb(path, positions, triangles, normals=None, extras=None,
              interleaved=False, mutate=None, nodes=None):
    """Independent fixture writer; all expected counts are hand-derived."""
    if normals is None:
        normals = [(0, 0, 1)] * len(positions)
    payload = bytearray()
    views = []
    accessors = []
    if interleaved:
        for p, n in zip(positions, normals):
            payload.extend(struct.pack("<6f", *p, *n))
        views.append({"buffer": 0, "byteOffset": 0,
                      "byteLength": len(payload), "byteStride": 24})
        accessors.extend([
            {"bufferView": 0, "byteOffset": 0, "componentType": 5126,
             "count": len(positions), "type": "VEC3"},
            {"bufferView": 0, "byteOffset": 12, "componentType": 5126,
             "count": len(normals), "type": "VEC3"},
        ])
    else:
        for values in (positions, normals):
            start = len(payload)
            for row in values:
                payload.extend(struct.pack("<3f", *row))
            views.append({"buffer": 0, "byteOffset": start,
                          "byteLength": len(payload) - start})
            accessors.append({"bufferView": len(views) - 1,
                              "componentType": 5126, "count": len(values),
                              "type": "VEC3"})
    start = len(payload)
    flat = [i for tri in triangles for i in tri]
    payload.extend(struct.pack("<" + "I" * len(flat), *flat))
    views.append({"buffer": 0, "byteOffset": start,
                  "byteLength": len(payload) - start})
    accessors.append({"bufferView": len(views) - 1, "componentType": 5125,
                      "count": len(flat), "type": "SCALAR"})
    document = {
        "asset": {"version": "2.0"},
        "buffers": [{"byteLength": len(payload)}],
        "bufferViews": views, "accessors": accessors,
        "meshes": [{"name": "fixture", "primitives": [
            {"attributes": {"POSITION": 0, "NORMAL": 1}, "indices": 2}]}],
        "nodes": nodes or [{"name": "part", "mesh": 0, "extras": extras or {}}],
        "scenes": [{"nodes": [0]}], "scene": 0,
    }
    if mutate:
        mutate(document, payload)
    json_bytes = json.dumps(document, separators=(",", ":")).encode()
    json_bytes += b" " * (-len(json_bytes) % 4)
    payload += b"\0" * (-len(payload) % 4)
    glb = (struct.pack("<III", 0x46546C67, 2, 28 + len(json_bytes) + len(payload))
           + struct.pack("<II", len(json_bytes), 0x4E4F534A) + json_bytes
           + struct.pack("<II", len(payload), 0x004E4942) + payload)
    path.write_bytes(glb)
    return path


PLANE = [(0, 0, 0), (1, 0, 0), (0, 1, 0)]
TETRA_POS = [(0, 0, 0), (1, 0, 0), (0, 1, 0), (0, 0, 1)]
TETRA_FACES = [(0, 2, 1), (0, 1, 3), (1, 2, 3), (2, 0, 3)]


def with_parts(ids, metadata):
    def mutate(document, payload):
        start = len(payload)
        payload.extend(struct.pack("<" + "f"*len(ids), *ids))
        document["bufferViews"].append({"buffer": 0, "byteOffset": start,
                                          "byteLength": len(ids)*4})
        document["accessors"].append({"bufferView": len(document["bufferViews"])-1,
                                      "componentType": 5126, "count": len(ids), "type": "SCALAR"})
        document["meshes"][0]["primitives"][0]["attributes"]["_QA_PART"] = len(document["accessors"])-1
        document["nodes"][0]["extras"]["qa_parts"] = metadata
        document["buffers"][0]["byteLength"] = len(payload)
    return mutate


class GeometryQaTests(unittest.TestCase):
    def setUp(self):
        self.assertIsNotNone(QA, "The exported GLB geometry audit is missing")
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.path = Path(self.temp.name) / "fixture.glb"

    def audit(self, positions=PLANE, triangles=((0, 1, 2),), contract=None, **kwargs):
        write_glb(self.path, positions, triangles, **kwargs)
        return QA.audit_glb(self.path, contract)

    def codes(self, report, severity="errors"):
        return {issue["code"] for issue in report[severity]}

    def test_interleaved_positions_and_normals_are_read_from_binary(self):
        report = self.audit(interleaved=True, extras={"qa_open_surface": True})
        self.assertTrue(report["ok"], report["errors"])
        self.assertEqual(report["summary"]["triangles"], 1)
        self.assertEqual(report["summary"]["boundary_edges"], 3)
        self.assertNotIn("open_boundary", self.codes(report, "warnings"))

    def test_exact_degenerate_triangle_is_a_blocker(self):
        report = self.audit(triangles=[(0, 1, 1)])
        self.assertFalse(report["ok"])
        self.assertEqual(report["summary"]["degenerate_triangles"], 1)
        self.assertIn("degenerate_triangles", self.codes(report))

    def test_tiny_triangle_threshold_tracks_the_object_scale(self):
        for scale in [0.001, 1, 1000]:
            with self.subTest(scale=scale):
                positions = [(scale * x, scale * y, 0)
                             for x, y in [(0, 0), (1, 0), (0, 1),
                                          (0.5, 0.5), (0.500001, 0.5),
                                          (0.5, 0.500001)]]
                report = self.audit(positions, [(0, 1, 2), (3, 4, 5)])
                self.assertEqual(report["summary"]["tiny_triangles"], 1)
                self.assertEqual(report["summary"]["degenerate_triangles"], 0)

    def test_out_of_range_indices_fail_without_crashing_the_audit(self):
        report = self.audit(triangles=[(0, 1, 999)])
        self.assertFalse(report["ok"])
        self.assertIn("index_out_of_range", self.codes(report))

    def test_actual_position_nan_is_rejected_even_without_accessor_bounds(self):
        report = self.audit([(0, 0, 0), (float("nan"), 0, 0), (0, 1, 0)])
        self.assertIn("nonfinite_attribute", self.codes(report))

    def test_zero_and_nonfinite_normals_are_rejected(self):
        for normal in [(0, 0, 0), (float("inf"), 0, 1)]:
            with self.subTest(normal=normal):
                report = self.audit(normals=[normal] * 3)
                self.assertFalse(report["ok"])
                self.assertTrue(self.codes(report) & {"invalid_normals", "nonfinite_attribute"})

    def test_attribute_length_mismatch_is_rejected(self):
        report = self.audit(normals=[(0, 0, 1)] * 2)
        self.assertIn("attribute_count_mismatch", self.codes(report))

    def test_normal_winding_disagreement_is_detected_from_actual_normals(self):
        report = self.audit(normals=[(0, 0, -1)] * 3)
        self.assertEqual(report["summary"]["flipped_normal_triangles"], 1)
        self.assertIn("flipped_normal_triangles", self.codes(report))

    def test_closed_solid_inconsistent_face_winding_is_a_blocker(self):
        report = self.audit(TETRA_POS, [(0, 1, 2)] + TETRA_FACES[1:],
                            extras={"qa_role": "solid"})
        self.assertEqual(report["summary"]["inconsistent_winding_edges"], 3)
        self.assertIn("inconsistent_winding_edges", self.codes(report))

    def test_normalized_signed_byte_normals_are_decoded(self):
        def normalized(document, payload):
            start = len(payload)
            payload.extend(struct.pack("<9b", *([0, 0, 127] * 3)))
            document["bufferViews"].append({"buffer": 0, "byteOffset": start,
                                              "byteLength": 9})
            document["accessors"][1].update(bufferView=3, componentType=5120,
                                              normalized=True)
            document["buffers"][0]["byteLength"] = len(payload)
        report = self.audit(mutate=normalized, extras={"qa_open_surface": True})
        self.assertTrue(report["ok"], report["errors"])

    def test_sparse_position_replacement_is_audited(self):
        def sparse(document, payload):
            start = len(payload)
            payload.extend(struct.pack("<I3f", 1, 1, 0, 0))
            document["bufferViews"].extend([
                {"buffer": 0, "byteOffset": start, "byteLength": 4},
                {"buffer": 0, "byteOffset": start+4, "byteLength": 12}])
            document["accessors"][0]["sparse"] = {
                "count": 1, "indices": {"bufferView": 3, "componentType": 5125},
                "values": {"bufferView": 4}}
            document["buffers"][0]["byteLength"] = len(payload)
        report = self.audit([(0, 0, 0), (0, 0, 0), (0, 1, 0)],
                            mutate=sparse, extras={"qa_open_surface": True})
        self.assertTrue(report["ok"], report["errors"])
        self.assertEqual(report["meshes"][0]["min_triangle_area"], 0.5)

    def test_negative_buffer_view_reference_cannot_alias_the_last_view(self):
        report = self.audit(mutate=lambda d, b: d["accessors"][0].update(bufferView=-2))
        self.assertIn("invalid_accessor", self.codes(report))

    def test_invalid_morph_attributes_are_not_hidden_by_valid_base_geometry(self):
        def target(document, payload):
            start = len(payload)
            payload.extend(struct.pack("<9f", float("nan"), *([0] * 8)))
            document["bufferViews"].append({"buffer": 0, "byteOffset": start,
                                              "byteLength": 36})
            document["accessors"].append({"bufferView": 3, "componentType": 5126,
                                          "count": 3, "type": "VEC3"})
            document["meshes"][0]["primitives"][0]["targets"] = [{"POSITION": 3}]
            document["buffers"][0]["byteLength"] = len(payload)
        report = self.audit(mutate=target)
        self.assertIn("nonfinite_attribute", self.codes(report))

    def test_invalid_geometry_marks_intersection_coverage_partial(self):
        report = self.audit(triangles=[(0, 1, 999)])
        self.assertEqual(report["coverage"]["self_intersections"]["status"], "partial")

    def test_accessor_cannot_read_beyond_its_own_buffer_view(self):
        report = self.audit(mutate=lambda d, b: d["bufferViews"][0].update(byteLength=12))
        self.assertIn("invalid_accessor", self.codes(report))

    def test_geometric_duplicate_faces_detect_separate_seam_vertices(self):
        report = self.audit(PLANE + PLANE, [(0, 1, 2), (5, 4, 3)])
        self.assertEqual(report["summary"]["duplicate_faces"], 1)
        self.assertIn("duplicate_faces", self.codes(report))

    def test_uv_and_normal_seams_do_not_make_a_closed_tetrahedron_open(self):
        positions, normals = [], []
        for tri in TETRA_FACES:
            for i in tri:
                positions.append(TETRA_POS[i])
                normals.append((0, 0, 1))
        report = self.audit(positions, [(0, 1, 2), (3, 4, 5),
                                        (6, 7, 8), (9, 10, 11)], normals=normals,
                            extras={"qa_role": "solid"})
        self.assertEqual(report["summary"]["boundary_edges"], 0)
        self.assertEqual(report["summary"]["nonmanifold_edges"], 0)
        self.assertNotIn("open_boundary", self.codes(report))

    def test_open_sheet_is_only_a_warning_without_semantic_policy(self):
        report = self.audit()
        self.assertTrue(report["ok"])
        self.assertIn("open_boundary", self.codes(report, "warnings"))

    def test_declared_closed_solid_cannot_silently_have_holes(self):
        report = self.audit(extras={"qa_role": "solid"})
        self.assertIn("open_boundary", self.codes(report))

    def test_declared_closed_tube_cannot_become_an_open_lod_without_a_blocker(self):
        report = self.audit(extras={"qa_role": "closed_tube"})
        self.assertIn("open_boundary", self.codes(report))

    def test_contract_prefix_can_explicitly_allow_an_open_sheet(self):
        report = self.audit(contract={"object_rules": [
            {"name_prefix": "part", "role": "glass", "open_surface": True}]})
        self.assertTrue(report["ok"])
        self.assertNotIn("open_boundary", self.codes(report, "warnings"))
        self.assertEqual(report["meshes"][0]["policy"]["role"], "glass")

    def test_open_surface_permission_does_not_excuse_nonmanifold_branch(self):
        positions = PLANE + [(0, -1, 0), (0, 0, 1)]
        report = self.audit(positions, [(0, 1, 2), (1, 0, 3), (0, 1, 4)],
                            extras={"qa_open_surface": True})
        self.assertEqual(report["summary"]["nonmanifold_edges"], 1)
        self.assertIn("nonmanifold_edges", self.codes(report))

    def test_two_closed_components_pinched_at_one_vertex_are_nonmanifold(self):
        # Each tetrahedron alone is closed; their shared point has two separate
        # link cycles, something an edge-incidence-only check cannot detect.
        positions = TETRA_POS + [(-1, 0, 0), (0, -1, 0), (0, 0, -1)]
        other = [(0, 5, 4), (0, 4, 6), (4, 5, 6), (5, 0, 6)]
        report = self.audit(positions, TETRA_FACES + other)
        self.assertEqual(report["summary"]["nonmanifold_edges"], 0)
        self.assertEqual(report["summary"].get("nonmanifold_vertices"), 1)
        self.assertIn("nonmanifold_vertices", self.codes(report))

    def test_string_boolean_cannot_silently_allow_an_intersection(self):
        report = self.audit(contract={"objects": {"part": {
            "open_surface": "false", "allow_intersections": "false"}}})
        self.assertFalse(report["ok"])
        self.assertIn("invalid_glb", self.codes(report))

    def test_local_collinearity_survives_world_transform_roundoff(self):
        import math
        report = self.audit([(0, 0, 0), (1, 0, 0), (2, 0, 0)],
                            nodes=[{"name": "part", "mesh": 0,
                                    "translation": [0.13, 0.27, 0.19],
                                    "rotation": [0, 0, math.sin(0.35), math.cos(0.35)]}])
        self.assertEqual(report["summary"]["degenerate_triangles"], 1)
        self.assertEqual(report["summary"]["tiny_triangles"], 0)

    def test_triangle_crossing_is_confirmed_by_narrow_phase(self):
        positions = [(0, 0, 0), (2, 0, 0), (0, 2, 0),
                     (0.5, 0.5, -1), (0.5, 0.5, 1), (1.5, 0.5, 1)]
        report = self.audit(positions, [(0, 1, 2), (3, 4, 5)])
        self.assertEqual(report["summary"]["self_intersections"], 1)
        self.assertIn("self_intersections", self.codes(report))

    def test_overlapping_aabbs_alone_do_not_prove_triangle_intersection(self):
        positions = [(0, 0, 0), (2, 0, 0), (0, 2, 0),
                     (2, 2, 0), (2, 1.1, 0), (1.1, 2, 0)]
        report = self.audit(positions, [(0, 1, 2), (3, 4, 5)])
        self.assertEqual(report["summary"]["self_intersections"], 0)
        self.assertEqual(report["summary"]["coplanar_overlaps"], 0)

    def test_coplanar_positive_area_overlap_is_detected(self):
        positions = [(0, 0, 0), (2, 0, 0), (0, 2, 0),
                     (0.25, 0.25, 0), (1.25, 0.25, 0), (0.25, 1.25, 0)]
        report = self.audit(positions, [(0, 1, 2), (3, 4, 5)])
        self.assertEqual(report["summary"]["coplanar_overlaps"], 1)
        self.assertIn("coplanar_overlaps", self.codes(report))

    def test_near_parallel_overlap_is_reported_as_z_fighting_review(self):
        positions = PLANE + [(x, y, 1e-7) for x, y, _ in PLANE]
        report = self.audit(positions, [(0, 1, 2), (3, 4, 5)])
        self.assertEqual(report["summary"]["z_fighting_candidates"], 1)
        self.assertIn("z_fighting_candidates", self.codes(report, "warnings"))

    def test_semantic_intent_can_allow_an_intersection_without_hiding_it(self):
        positions = [(0, 0, 0), (2, 0, 0), (0, 2, 0),
                     (0.5, 0.5, -1), (0.5, 0.5, 1), (1.5, 0.5, 1)]
        report = self.audit(positions, [(0, 1, 2), (3, 4, 5)],
                            extras={"qa_open_surface": True,
                                    "qa_allow_intersections": True})
        self.assertTrue(report["ok"])
        self.assertEqual(report["summary"]["self_intersections"], 1)
        self.assertTrue(report["meshes"][0]["policy"]["allow_intersections"])

    def test_intersection_budget_exhaustion_is_visible_as_partial_coverage(self):
        report = self.audit(PLANE + PLANE, [(0, 1, 2), (3, 4, 5)],
                            contract={"thresholds": {"intersection_triangle_limit": 1}})
        self.assertEqual(report["coverage"]["self_intersections"]["status"], "partial")
        self.assertEqual(report["coverage"]["self_intersections"]["skipped_meshes"], 1)

    def test_world_scale_changes_measured_area_and_pivot_contract_uses_world_space(self):
        report = self.audit(nodes=[{"name": "parent", "translation": [1, 2, 3],
                                    "children": [1]},
                                   {"name": "part", "mesh": 0, "scale": [2, 2, 2],
                                    "translation": [0.5, 0, 0],
                                    "extras": {"qa_open_surface": True}}],
                            contract={"pivots": [{"node": "part",
                                                  "position": [1.5, 2, 3],
                                                  "tolerance": 1e-6}]})
        self.assertAlmostEqual(report["meshes"][0]["min_triangle_area"], 2.0)
        self.assertNotIn("pivot_position", self.codes(report))
        self.assertEqual(report["coverage"]["pivots"]["checked"], 1)

    def test_missing_or_moved_required_pivot_is_a_blocker(self):
        for node in ["missing", "part"]:
            with self.subTest(node=node):
                report = self.audit(contract={"pivots": [{"node": node,
                                                          "position": [1, 2, 3],
                                                          "tolerance": 1e-6}]})
                self.assertTrue(self.codes(report) & {"missing_pivot", "pivot_position"})

    def test_truncated_glb_returns_a_machine_readable_failure(self):
        self.path.write_bytes(b"glTF")
        report = QA.audit_glb(self.path)
        self.assertFalse(report["ok"])
        self.assertIn("invalid_glb", self.codes(report))

    def test_export_with_an_empty_mesh_cannot_pass(self):
        report = self.audit(mutate=lambda d, b: d["meshes"][0].update(primitives=[]))
        self.assertFalse(report["ok"])
        self.assertIn("empty_mesh_geometry", self.codes(report))

    def test_nonfinite_pivot_tolerance_cannot_disable_the_position_check(self):
        report = self.audit(contract={"pivots": [{"node": "part", "position": [1, 2, 3],
                                                  "tolerance": float("nan")}]})
        self.assertFalse(report["ok"])

    def test_cli_writes_report_and_returns_nonzero_for_bad_geometry(self):
        write_glb(self.path, PLANE, [(0, 1, 1)])
        output = Path(self.temp.name) / "report.json"
        result = subprocess.run([sys.executable, str(MODULE), str(self.path),
                                 "--output", str(output)], capture_output=True, text=True)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertFalse(json.loads(output.read_text(encoding="utf-8"))["ok"])

    def test_coincident_closed_parts_keep_independent_topology_in_one_draw_mesh(self):
        normals = [(-0.57735027, -0.57735027, -0.57735027),
                   (0.90453403, -0.30151134, -0.30151134),
                   (-0.30151134, 0.90453403, -0.30151134),
                   (-0.30151134, -0.30151134, 0.90453403)]
        triangles = TETRA_FACES + [tuple(i+4 for i in tri) for tri in TETRA_FACES]
        report = self.audit(TETRA_POS+TETRA_POS, triangles, normals=normals+normals,
                            extras={"qa_role": "solid"},
                            mutate=with_parts([0]*4+[1]*4, {
                                "0": {"name": "part_a", "qa_role": "solid"},
                                "1": {"name": "part_b", "qa_role": "solid"}}))
        self.assertTrue(report["ok"], report["errors"])
        self.assertEqual(report["summary"]["boundary_edges"], 0)
        self.assertEqual(report["summary"]["nonmanifold_edges"], 0)
        self.assertEqual(report["summary"]["duplicate_faces"], 0)
        self.assertEqual(report["summary"]["mesh_instances"], 1)
        self.assertEqual(report["summary"].get("semantic_parts"), 2)
        self.assertEqual(report["coverage"]["cross_object_intersections"]["status"], "unsupported")
        self.assertEqual(report["status"], "review")

    def test_duplicate_faces_within_one_semantic_part_still_fail(self):
        report = self.audit(PLANE+PLANE, [(0, 1, 2), (3, 4, 5)],
                            mutate=with_parts([0]*6, {"0": {"name": "same_part", "qa_open_surface": True}}))
        self.assertEqual(report["summary"]["duplicate_faces"], 1)
        self.assertFalse(report["ok"])

    def test_triangle_spanning_semantic_part_ids_is_a_blocker(self):
        report = self.audit(mutate=with_parts([0, 0, 1], {
            "0": {"name": "part_a", "qa_open_surface": True},
            "1": {"name": "part_b", "qa_open_surface": True}}))
        self.assertFalse(report["ok"])
        self.assertIn("mixed_part_triangle", self.codes(report))

    def test_every_used_part_id_needs_an_explicit_semantic_policy(self):
        report = self.audit(mutate=with_parts([1]*3, {"0": {"name": "different_part"}}))
        self.assertFalse(report["ok"])
        self.assertIn("missing_part_policy", self.codes(report))

    def test_part_policy_replaces_the_active_source_objects_batch_policy(self):
        report = self.audit(extras={"qa_role": "solid", "qa_open_surface": False},
                            mutate=with_parts([0]*3, {
                                "0": {"name": "open_glass", "qa_role": "glass", "qa_open_surface": True}}))
        self.assertTrue(report["ok"], report["errors"])
        self.assertEqual(report["meshes"][0]["node"], "open_glass")
        self.assertEqual(report["meshes"][0]["policy"]["role"], "glass")


if __name__ == "__main__":
    unittest.main()
