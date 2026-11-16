"""Dependency-free geometry gate for the actual exported Aurora GLBs.

Usage: python geometry_qa.py model.glb --contract assembly-contract.json --output qa.json
``audit_glb(path, contract=None)`` returns the same JSON-serializable report.

Contract policies are semantic, never inferred from material transparency or
doubleSided. ``objects`` maps exact node names to policy dictionaries;
``object_rules`` accepts ``name``/``name_prefix``/``name_glob`` selectors. Policies:
``role``, ``open_surface``, ``allow_intersections``, ``allow_nonmanifold``.
The corresponding glTF extras are prefixed ``qa_`` and inherited from ancestors.
Only ``role: solid``/``closed_solid``/``closed_tube``/``body_panel`` or explicit ``open_surface: false`` requires
closed topology. Unclassified boundaries require review; glass/trim labels alone
do not silently grant an exemption. Explicit permissions retain defect counts.

Triangle tests use world coordinates of each static mesh instance. Topology is
welded across UV/normal/material seams. Intersections are *within* each mesh,
bounded by documented budgets and confirmed with triangle narrow phase, never
inferred from AABBs. Vertex-adjacent pairs are excluded. Dynamic deformation,
cross-object penetration/contact, and sampled motion belong to authoring QA.
Material batches may export a scalar ``_QA_PART`` point attribute with
``qa_parts: {"0": {"name": "source part", "qa_role": "solid", ...}}`` extras.
Each original semantic part is audited independently before seam welding;
assembled parts may touch without becoming false duplicate/nonmanifold errors.
Triangles spanning IDs and used IDs without policy metadata are blockers.
"""
import argparse
from collections import defaultdict
from fnmatch import fnmatchcase
import itertools
import json
import math
from pathlib import Path
import struct


DEFAULT_THRESHOLDS = {
    "tiny_area_relative": 1e-12,  # square of the mesh-instance bounding diagonal
    "tiny_area_absolute": 0.0,   # square metres, optional project-specific floor
    "weld_relative": 1e-8,
    "normal_length_tolerance": 0.05,
    "intersection_triangle_limit": 1200,
    "intersection_pair_budget": 100000,
    "z_fighting_relative": 1e-6,
}
COUNTS = ("vertices", "triangles", "degenerate_triangles", "tiny_triangles",
          "duplicate_faces", "boundary_edges", "nonmanifold_edges",
          "nonmanifold_vertices",
          "inconsistent_winding_edges", "flipped_normal_triangles",
          "self_intersections", "coplanar_overlaps", "z_fighting_candidates")
COMPONENTS = {5120: ("b", 1), 5121: ("B", 1), 5122: ("h", 2),
              5123: ("H", 2), 5125: ("I", 4), 5126: ("f", 4)}
WIDTHS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4,
          "MAT2": 4, "MAT3": 9, "MAT4": 16}
IDENTITY = (1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)


class InvalidGlb(ValueError):
    pass


def _sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def _cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2],
            a[0] * b[1] - a[1] * b[0])


def _dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def _length(a):
    return math.sqrt(_dot(a, a))


def _issue(report, code, count=1, warning=False, **details):
    issue = {"code": code, "count": count}
    issue.update(details)
    report["warnings" if warning else "errors"].append(issue)


def _read_glb(path):
    data = Path(path).read_bytes()
    if len(data) < 20:
        raise InvalidGlb("Truncated GLB header")
    magic, version, length = struct.unpack_from("<III", data)
    if magic != 0x46546C67 or version != 2 or length != len(data):
        raise InvalidGlb("Expected glTF 2 GLB with an exact declared byte length")
    document, binary, offset = None, None, 12
    while offset < len(data):
        if offset + 8 > len(data):
            raise InvalidGlb("Truncated chunk header")
        size, kind = struct.unpack_from("<II", data, offset)
        offset += 8
        if size % 4 or offset + size > len(data):
            raise InvalidGlb("Unaligned or out-of-range GLB chunk")
        chunk = data[offset:offset + size]
        if kind == 0x4E4F534A:
            if document is not None or offset != 20:
                raise InvalidGlb("GLB needs one first JSON chunk")
            document = json.loads(chunk.decode("utf-8"))
        elif kind == 0x004E4942:
            if binary is not None:
                raise InvalidGlb("Multiple BIN chunks are unsupported")
            binary = chunk
        offset += size
    if not isinstance(document, dict) or document.get("asset", {}).get("version") != "2.0":
        raise InvalidGlb("Missing glTF 2 JSON document")
    binary = binary or b""
    for i, buffer in enumerate(document.get("buffers", [])):
        if i or buffer.get("uri"):
            raise InvalidGlb("Only the embedded GLB buffer is supported")
        if not 0 <= buffer.get("byteLength", -1) <= len(binary):
            raise InvalidGlb("Declared embedded buffer exceeds BIN payload")
    return document, binary


class Accessors:
    def __init__(self, document, binary):
        self.document, self.binary, self.cache = document, binary, {}

    def _rows(self, view_index, offset, count, component, width, stride=None):
        if not isinstance(view_index, int) or not 0 <= view_index < len(self.document.get("bufferViews", [])):
            raise InvalidGlb("bufferView index must be in range")
        view = self.document["bufferViews"][view_index]
        if view.get("buffer", 0) != 0:
            raise InvalidGlb("External accessor buffer is unsupported")
        if "EXT_meshopt_compression" in view.get("extensions", {}):
            raise InvalidGlb("Compressed meshopt buffer requires decompression")
        fmt, size = COMPONENTS[component]
        packed = width * size
        stride = stride or view.get("byteStride", packed)
        view_start, view_size = view.get("byteOffset", 0), view["byteLength"]
        declared = self.document.get("buffers", [{}])[0].get("byteLength", len(self.binary))
        if (min(view_start, view_size, offset, count) < 0 or stride < packed
                or stride % size or offset % size
                or view_start + view_size > min(len(self.binary), declared)
                or offset + (count - 1) * stride + packed > view_size):
            raise InvalidGlb("Accessor range/stride exceeds its bufferView")
        unpack = struct.Struct("<" + fmt * width).unpack_from
        return [unpack(self.binary, view_start + offset + i * stride) for i in range(count)]

    def read(self, index):
        if not isinstance(index, int) or index < 0:
            raise InvalidGlb("Accessor index must be a nonnegative integer")
        if index in self.cache:
            return self.cache[index]
        accessor = self.document["accessors"][index]
        component, kind, count = accessor["componentType"], accessor["type"], accessor["count"]
        width = WIDTHS[kind]
        if not isinstance(count, int) or count < 1:
            raise InvalidGlb("Accessor count must be a positive integer")
        if kind.startswith("MAT") and COMPONENTS[component][1] < 4:
            raise InvalidGlb("Padded integer matrix accessors are unsupported")
        if "bufferView" in accessor:
            rows = self._rows(accessor["bufferView"], accessor.get("byteOffset", 0),
                              count, component, width)
        else:
            rows = [(0,) * width for _ in range(count)]
            if "sparse" not in accessor:
                raise InvalidGlb("Accessor has neither a bufferView nor sparse values")
        if "sparse" in accessor:
            sparse = accessor["sparse"]
            n = sparse["count"]
            ids, values = sparse["indices"], sparse["values"]
            if ids["componentType"] not in (5121, 5123, 5125) or not 0 < n <= count:
                raise InvalidGlb("Invalid sparse accessor count/index type")
            indices = self._rows(ids["bufferView"], ids.get("byteOffset", 0),
                                 n, ids["componentType"], 1,
                                 COMPONENTS[ids["componentType"]][1])
            replacement = self._rows(values["bufferView"], values.get("byteOffset", 0),
                                     n, component, width, COMPONENTS[component][1] * width)
            previous = -1
            for (i,), row in zip(indices, replacement):
                if not previous < i < count:
                    raise InvalidGlb("Sparse accessor indices must increase within range")
                rows[i], previous = row, i
        if accessor.get("normalized") and component != 5126:
            bits = COMPONENTS[component][1] * 8
            signed = component in (5120, 5122)
            divisor = (1 << (bits - int(signed))) - 1
            rows = [tuple(max(-1.0, x / divisor) if signed else x / divisor for x in row)
                    for row in rows]
        self.cache[index] = rows
        return rows


def _multiply(a, b):
    return tuple(sum(a[k * 4 + row] * b[col * 4 + k] for k in range(4))
                 for col in range(4) for row in range(4))


def _matrix(node):
    if "matrix" in node:
        matrix = tuple(node["matrix"])
        if len(matrix) != 16 or not all(math.isfinite(x) for x in matrix):
            raise InvalidGlb("Invalid node matrix")
        return matrix
    t, q, s = node.get("translation", [0, 0, 0]), node.get("rotation", [0, 0, 0, 1]), node.get("scale", [1, 1, 1])
    if len(t) != 3 or len(q) != 4 or len(s) != 3 or not all(math.isfinite(x) for x in t + q + s):
        raise InvalidGlb("Invalid node transform")
    if abs(_length(q) - 1) > 1e-4:
        raise InvalidGlb("Node quaternion must have unit length")
    x, y, z, w = q
    return ((1-2*y*y-2*z*z)*s[0], (2*x*y+2*z*w)*s[0], (2*x*z-2*y*w)*s[0], 0,
            (2*x*y-2*z*w)*s[1], (1-2*x*x-2*z*z)*s[1], (2*y*z+2*x*w)*s[1], 0,
            (2*x*z+2*y*w)*s[2], (2*y*z-2*x*w)*s[2], (1-2*x*x-2*y*y)*s[2], 0,
            *t, 1)


def _point(m, p):
    return tuple(m[i] * p[0] + m[i+4] * p[1] + m[i+8] * p[2] + m[i+12]
                 for i in range(3))


def _worlds(document):
    nodes = document.get("nodes", [])
    parents = {}
    for i, node in enumerate(nodes):
        for child in node.get("children", []):
            if not isinstance(child, int) or not 0 <= child < len(nodes) or child in parents:
                raise InvalidGlb("Invalid child index or multiple node parents")
            parents[child] = i
    result, inherited = {}, {}

    def visit(i, active):
        if i in result:
            return
        if i in active:
            raise InvalidGlb("Node hierarchy contains a cycle")
        parent = parents.get(i)
        if parent is not None:
            visit(parent, active | {i})
        result[i] = _multiply(result[parent] if parent is not None else IDENTITY, _matrix(nodes[i]))
        inherited[i] = dict(inherited[parent]) if parent is not None else {}
        inherited[i].update(nodes[i].get("extras", {}))

    for i in range(len(nodes)):
        visit(i, set())
    return result, inherited


def _policy(name, extras, contract):
    policy = {"role": "unclassified", "allow_intersections": False,
              "allow_nonmanifold": False}
    for key in ("role", "open_surface", "allow_intersections", "allow_nonmanifold"):
        if "qa_" + key in extras:
            policy[key] = extras["qa_" + key]
    for rule in contract.get("object_rules", []):
        selectors = []
        if "name" in rule:
            selectors.append(name == rule["name"])
        if "name_prefix" in rule:
            selectors.append(name.startswith(rule["name_prefix"]))
        if "name_glob" in rule:
            selectors.append(fnmatchcase(name, rule["name_glob"]))
        if selectors and all(selectors):
            policy.update({k: rule[k] for k in policy.keys() | {"open_surface"} if k in rule})
    policy.update(contract.get("objects", {}).get(name, {}))
    for key in ("open_surface", "allow_intersections", "allow_nonmanifold"):
        if key in policy and not isinstance(policy[key], bool):
            raise InvalidGlb("Semantic policy " + key + " must be an explicit boolean")
    return policy


def _weld(positions, tolerance):
    """Euclidean welding also finds seam points on opposite sides of a hash cell."""
    exact, cells, representatives, result = {}, defaultdict(list), [], []
    neighbours = tuple(itertools.product((-1, 0, 1), repeat=3))
    for p in positions:
        if p in exact:
            result.append(exact[p])
            continue
        cell = tuple(math.floor(x / tolerance) for x in p) if tolerance else p
        found = None
        if tolerance:
            for delta in neighbours:
                key = tuple(cell[i] + delta[i] for i in range(3))
                for candidate in cells.get(key, ()):
                    if _length(_sub(p, representatives[candidate])) <= tolerance:
                        found = candidate
                        break
                if found is not None:
                    break
        if found is None:
            found = len(representatives)
            representatives.append(p)
            cells[cell].append(found)
        exact[p] = found
        result.append(found)
    return result, len(representatives)


def _orient2(a, b, c):
    return (b[0]-a[0])*(c[1]-a[1]) - (b[1]-a[1])*(c[0]-a[0])


def _projected_overlap(a, b, normal, epsilon):
    axis = max(range(3), key=lambda i: abs(normal[i]))
    keep = [i for i in range(3) if i != axis]
    pa, pb = [[(p[keep[0]]-a[0][keep[0]], p[keep[1]]-a[0][keep[1]])
               for p in tri] for tri in (a, b)]
    if _orient2(*pb) < 0:
        pb.reverse()
    polygon = pa
    for i in range(3):
        edge_a, edge_b = pb[i], pb[(i+1) % 3]
        clipped = []
        for j, current in enumerate(polygon):
            previous = polygon[j-1]
            dc, dp = _orient2(edge_a, edge_b, current), _orient2(edge_a, edge_b, previous)
            if (dc >= 0) != (dp >= 0):
                fraction = dp / (dp-dc)
                clipped.append(tuple(previous[k] + fraction*(current[k]-previous[k]) for k in range(2)))
            if dc >= 0:
                clipped.append(current)
        polygon = clipped
        if len(polygon) < 3:
            return False
    area = abs(sum(polygon[i-1][0]*p[1] - p[0]*polygon[i-1][1]
                   for i, p in enumerate(polygon))) / 2
    return area > epsilon * epsilon


def _segment_crosses_triangle(p, q, tri):
    edge1, edge2, direction = _sub(tri[1], tri[0]), _sub(tri[2], tri[0]), _sub(q, p)
    h = _cross(direction, edge2)
    determinant = _dot(edge1, h)
    scale = _length(edge1) * _length(edge2) * _length(direction)
    if abs(determinant) <= scale * 1e-12:
        return False
    offset = _sub(p, tri[0])
    u = _dot(offset, h) / determinant
    cross = _cross(offset, edge1)
    v = _dot(direction, cross) / determinant
    t = _dot(edge2, cross) / determinant
    epsilon = 1e-9
    return epsilon < t < 1-epsilon and u > epsilon and v > epsilon and u+v < 1-epsilon


def _triangle_relation(a, b, epsilon, near):
    na, nb = _cross(_sub(a[1], a[0]), _sub(a[2], a[0])), _cross(_sub(b[1], b[0]), _sub(b[2], b[0]))
    la, lb = _length(na), _length(nb)
    if not la or not lb:
        return None
    na, nb = tuple(x/la for x in na), tuple(x/lb for x in nb)
    if _length(_cross(na, nb)) < 1e-8:
        distances = [abs(_dot(na, _sub(p, a[0]))) for p in b]
        if max(distances) <= near and _projected_overlap(a, b, na, epsilon):
            return "coplanar_overlaps" if max(distances) <= epsilon else "z_fighting_candidates"
        return None
    for first, second in ((a, b), (b, a)):
        for i in range(3):
            if _segment_crosses_triangle(first[i], first[(i+1) % 3], second):
                return "self_intersections"
    return None


def _intersections(triangles, welded, positions, diagonal, thresholds, budget):
    result = {"self_intersections": 0, "coplanar_overlaps": 0,
              "z_fighting_candidates": 0, "tested_pairs": 0, "complete": True,
              "samples": []}
    if len(triangles) > thresholds["intersection_triangle_limit"]:
        result.update(complete=False, reason="triangle_limit")
        return result
    epsilon, near = diagonal * 1e-10, diagonal * thresholds["z_fighting_relative"]
    axis = max(range(3), key=lambda i: max(p[i] for p in positions)-min(p[i] for p in positions))
    boxes = []
    for number, tri in enumerate(triangles):
        points = [positions[i] for i in tri]
        lo = tuple(min(p[i] for p in points) for i in range(3))
        hi = tuple(max(p[i] for p in points) for i in range(3))
        boxes.append((lo[axis], hi[axis], number, lo, hi, points,
                      frozenset(welded[i] for i in tri)))
    boxes.sort(key=lambda item: item[0])
    for index, first in enumerate(boxes):
        for j in range(index+1, len(boxes)):
            second = boxes[j]
            if second[0] > first[1] + near:
                break
            if (first[6] & second[6]
                    or any(first[4][i]+near < second[3][i] or second[4][i]+near < first[3][i] for i in range(3))):
                continue
            if result["tested_pairs"] >= budget:
                result.update(complete=False, reason="pair_budget")
                return result
            result["tested_pairs"] += 1
            kind = _triangle_relation(first[5], second[5], epsilon, near)
            if kind:
                result[kind] += 1
                if len(result["samples"]) < 8:
                    result["samples"].append({"triangles": [first[2], second[2]], "kind": kind})
    return result


def _audit_mesh(report, document, reader, mesh_index, node_index, world, extras, contract):
    mesh = document["meshes"][mesh_index]
    name = document["nodes"][node_index].get("name", "node_"+str(node_index)) if node_index is not None else mesh.get("name", "mesh_"+str(mesh_index))
    policy_extras = dict(mesh.get("extras", {}))
    policy_extras.update(extras)
    policy = _policy(name, policy_extras, contract)
    entry = {"node": name, "node_index": node_index, "mesh_index": mesh_index,
             "policy": policy, **{key: 0 for key in COUNTS}}
    report["meshes"].append(entry)
    context = {"node": name, "mesh": mesh_index}
    positions, triangles, normals, local_degenerate = [], [], [], []
    incomplete_geometry = False
    for number, primitive in enumerate(mesh.get("primitives", [])):
        attributes = primitive.get("attributes", {})
        if "KHR_draco_mesh_compression" in primitive.get("extensions", {}):
            _issue(report, "unsupported_compressed_geometry", primitive=number, **context)
            incomplete_geometry = True
            continue
        if primitive.get("mode", 4) != 4:
            _issue(report, "unsupported_primitive_mode", mode=primitive.get("mode"), primitive=number, **context)
            incomplete_geometry = True
            continue
        try:
            rows = {key: reader.read(index) for key, index in attributes.items()}
            source = rows["POSITION"]
            if any(len(row) != 3 for row in source):
                raise InvalidGlb("POSITION must be VEC3")
        except (KeyError, IndexError, ValueError, TypeError, struct.error) as error:
            _issue(report, "invalid_accessor", message=str(error), primitive=number, **context)
            incomplete_geometry = True
            continue
        invalid = False
        for key, values in rows.items():
            if len(values) != len(source):
                _issue(report, "attribute_count_mismatch", attribute=key, primitive=number, **context)
                invalid = True
            bad = sum(not all(math.isfinite(x) for x in row) for row in values)
            if bad:
                _issue(report, "nonfinite_attribute", bad, attribute=key, primitive=number, **context)
                invalid = True
        for target_number, target in enumerate(primitive.get("targets", [])):
            _issue(report, "static_morph_base_pose_only", warning=True,
                   primitive=number, target=target_number, **context)
            for key, index in target.items():
                try:
                    values = reader.read(index)
                    if len(values) != len(source):
                        _issue(report, "attribute_count_mismatch", attribute=key,
                               primitive=number, target=target_number, **context)
                    bad = sum(not all(math.isfinite(x) for x in row) for row in values)
                    if bad:
                        _issue(report, "nonfinite_attribute", bad, attribute=key,
                               primitive=number, target=target_number, **context)
                except (KeyError, IndexError, ValueError, TypeError, struct.error) as error:
                    _issue(report, "invalid_accessor", message=str(error),
                           primitive=number, target=target_number, **context)
        if "NORMAL" not in rows:
            _issue(report, "missing_normals", primitive=number, **context)
        else:
            tolerance = report["thresholds"]["normal_length_tolerance"]
            bad = sum(len(row) != 3 or not all(math.isfinite(x) for x in row)
                      or abs(_length(row)-1) > tolerance for row in rows["NORMAL"])
            if bad:
                _issue(report, "invalid_normals", bad, primitive=number, **context)
        if invalid:
            incomplete_geometry = True
            continue
        try:
            if "indices" in primitive:
                accessor = document["accessors"][primitive["indices"]]
                if accessor["type"] != "SCALAR" or accessor["componentType"] not in (5121, 5123, 5125) or accessor.get("normalized"):
                    raise InvalidGlb("Indices must be unsigned non-normalized SCALAR")
                ids = [row[0] for row in reader.read(primitive["indices"])]
            else:
                ids = list(range(len(source)))
            if len(ids) % 3:
                _issue(report, "incomplete_triangles", primitive=number, **context)
                incomplete_geometry = True
                continue
            out = sum(i < 0 or i >= len(source) for i in ids)
            if out:
                _issue(report, "index_out_of_range", out, primitive=number, **context)
                incomplete_geometry = True
                continue
        except (KeyError, IndexError, ValueError, TypeError, struct.error) as error:
            _issue(report, "invalid_accessor", message=str(error), primitive=number, **context)
            incomplete_geometry = True
            continue
        offset = len(positions)
        positions.extend(_point(world, row) for row in source)
        # Local-space normals compare against local-space winding, which remains
        # valid under nonuniform and negative instance scale (the glTF front-face
        # convention reverses with a negative transform determinant).
        local_normals = rows.get("NORMAL", [])
        for i in range(0, len(ids), 3):
            tri = tuple(ids[i:i+3])
            triangles.append(tuple(offset + j for j in tri))
            face = _cross(_sub(source[tri[1]], source[tri[0]]), _sub(source[tri[2]], source[tri[0]]))
            local_degenerate.append(_length(face) == 0)
            normals.append(bool(local_normals) and _length(face) > 0
                           and all(_dot(face, local_normals[j]) < -_length(face)*0.1 for j in tri))
    entry["vertices"], entry["triangles"] = len(positions), len(triangles)
    if not positions:
        _issue(report, "empty_mesh_geometry", **context)
        entry["intersection_coverage"] = {"complete": False, "reason": "no_valid_geometry"}
        report["coverage"]["self_intersections"]["status"] = "partial"
        report["coverage"]["self_intersections"]["skipped_meshes"] += 1
        return
    if not all(all(math.isfinite(x) for x in p) for p in positions):
        _issue(report, "nonfinite_world_geometry", **context)
        return
    diagonal = _length(tuple(max(p[i] for p in positions)-min(p[i] for p in positions) for i in range(3)))
    entry["bounds_diagonal"] = diagonal
    thresholds = report["thresholds"]
    tiny = max(diagonal*diagonal*thresholds["tiny_area_relative"], thresholds["tiny_area_absolute"])
    entry["tiny_area_threshold"] = tiny
    welded, unique = _weld(positions, diagonal * thresholds["weld_relative"])
    entry["welded_vertices"] = unique
    edges, faces, areas, valid_triangles = defaultdict(list), set(), [], []
    links = defaultdict(lambda: defaultdict(set))
    for number, tri in enumerate(triangles):
        points = [positions[i] for i in tri]
        area = _length(_cross(_sub(points[1], points[0]), _sub(points[2], points[0]))) / 2
        areas.append(area)
        if area == 0 or local_degenerate[number]:
            entry["degenerate_triangles"] += 1
            continue
        if area <= tiny:
            entry["tiny_triangles"] += 1
        signature = tuple(sorted(points))
        if signature in faces:
            entry["duplicate_faces"] += 1
        faces.add(signature)
        ids = [welded[i] for i in tri]
        if len(set(ids)) == 3:
            for i in range(3):
                vertex, a, b = ids[i], ids[(i+1) % 3], ids[(i+2) % 3]
                links[vertex][a].add(b)
                links[vertex][b].add(a)
        for i in range(3):
            a, b = ids[i], ids[(i+1) % 3]
            if a != b:
                edges[(min(a, b), max(a, b))].append(1 if a < b else -1)
        valid_triangles.append(tri)
        entry["flipped_normal_triangles"] += int(normals[number])
    entry["min_triangle_area"] = min(areas) if areas else None
    entry["max_triangle_area"] = max(areas) if areas else None
    for graph in links.values():
        reached, pending = set(), [next(iter(graph))]
        while pending:
            vertex = pending.pop()
            if vertex not in reached:
                reached.add(vertex)
                pending.extend(graph[vertex] - reached)
        if len(reached) < len(graph) or any(len(neighbours) > 2 for neighbours in graph.values()):
            entry["nonmanifold_vertices"] += 1
    for directions in edges.values():
        if len(directions) == 1:
            entry["boundary_edges"] += 1
        elif len(directions) > 2:
            entry["nonmanifold_edges"] += 1
        elif directions[0] == directions[1]:
            entry["inconsistent_winding_edges"] += 1
    for key in ("degenerate_triangles", "tiny_triangles", "duplicate_faces", "flipped_normal_triangles"):
        if entry[key]:
            _issue(report, key, entry[key], **context)
    for key in ("nonmanifold_edges", "nonmanifold_vertices"):
        if entry[key]:
            _issue(report, key, entry[key], warning=bool(policy["allow_nonmanifold"]), **context)
    closed = policy.get("open_surface") is False or policy.get("role") in ("solid", "closed_solid", "closed_tube", "body_panel")
    if entry["boundary_edges"] and policy.get("open_surface") is not True:
        _issue(report, "open_boundary", entry["boundary_edges"], warning=not closed, **context)
    if entry["inconsistent_winding_edges"]:
        _issue(report, "inconsistent_winding_edges", entry["inconsistent_winding_edges"], warning=not closed, **context)
    coverage = report["coverage"]["self_intersections"]
    budget = max(0, thresholds["intersection_pair_budget"] - coverage["tested_pairs"])
    intersections = _intersections(valid_triangles, welded, positions, diagonal, thresholds, budget)
    if incomplete_geometry:
        intersections.update(complete=False, reason="invalid_primitive_geometry")
    entry["intersection_coverage"] = {key: intersections[key] for key in ("tested_pairs", "complete")}
    if not intersections["complete"]:
        entry["intersection_coverage"]["reason"] = intersections["reason"]
        coverage["skipped_meshes"] += 1
        coverage["status"] = "partial"
    coverage["tested_pairs"] += intersections["tested_pairs"]
    coverage["checked_meshes"] += 1
    for key in ("self_intersections", "coplanar_overlaps", "z_fighting_candidates"):
        entry[key] = intersections[key]
        if entry[key]:
            _issue(report, key, entry[key], warning=key == "z_fighting_candidates" or bool(policy["allow_intersections"]),
                   samples=[s for s in intersections["samples"] if s["kind"] == key], **context)


class _ArrayReader:
    """Already decoded, compact per-part arrays; no invented binary geometry."""
    def __init__(self, base, arrays):
        self.base, self.arrays = base, arrays

    def read(self, index):
        return self.arrays[index] if index in self.arrays else self.base.read(index)


def _audit_instance(report, document, reader, mesh_index, node_index, world, extras, contract):
    """Partition real exported arrays by authored part IDs, preserving policies."""
    mesh = document["meshes"][mesh_index]
    primitives = mesh.get("primitives", [])
    has_ids = any("_QA_PART" in primitive.get("attributes", {}) for primitive in primitives)
    if not has_ids:
        _audit_mesh(report, document, reader, mesh_index, node_index, world, extras, contract)
        return
    batch_name = document["nodes"][node_index].get("name", "node_"+str(node_index)) if node_index is not None else mesh.get("name", "mesh_"+str(mesh_index))
    context = {"node": batch_name, "mesh": mesh_index}
    metadata = extras.get("qa_parts", mesh.get("extras", {}).get("qa_parts", {}))
    if not isinstance(metadata, dict):
        _issue(report, "invalid_part_metadata", **context)
        metadata = {}
    coverage = report["coverage"]["semantic_parts"]
    coverage["partitioned_meshes"] += 1
    if coverage["status"] != "partial":
        coverage["status"] = "complete"
    grouped, bad_partition = defaultdict(list), False
    for number, primitive in enumerate(primitives):
        try:
            attributes = primitive.get("attributes", {})
            if "_QA_PART" not in attributes:
                raise InvalidGlb("Every primitive of a partitioned batch needs _QA_PART")
            if primitive.get("mode", 4) != 4:
                raise InvalidGlb("Semantic partition currently supports TRIANGLES only")
            rows = {key: reader.read(index) for key, index in attributes.items()}
            count = len(rows["POSITION"])
            if any(len(values) != count for values in rows.values()):
                raise InvalidGlb("Part attribute/base attribute counts differ")
            if any(not all(math.isfinite(x) for x in row) for values in rows.values() for row in values):
                raise InvalidGlb("Nonfinite base or part attribute")
            if any(len(row) != 1 or row[0] < 0 or row[0] != int(row[0]) for row in rows["_QA_PART"]):
                raise InvalidGlb("_QA_PART must contain finite nonnegative integer-valued SCALAR IDs")
            labels = [int(row[0]) for row in rows["_QA_PART"]]
            if "indices" in primitive:
                index_accessor = document["accessors"][primitive["indices"]]
                if (index_accessor["type"] != "SCALAR" or index_accessor["componentType"] not in (5121, 5123, 5125)
                        or index_accessor.get("normalized")):
                    raise InvalidGlb("Indices must be unsigned non-normalized SCALAR")
                indices = [row[0] for row in reader.read(primitive["indices"])]
            else:
                indices = list(range(count))
            if len(indices) % 3 or any(i < 0 or i >= count for i in indices):
                raise InvalidGlb("Invalid triangle index range/count in semantic batch")
            by_part = defaultdict(list)
            mixed = []
            for offset in range(0, len(indices), 3):
                tri = indices[offset:offset+3]
                ids = {labels[i] for i in tri}
                if len(ids) != 1:
                    mixed.append(offset//3)
                else:
                    by_part[next(iter(ids))].extend(tri)
            if mixed:
                _issue(report, "mixed_part_triangle", len(mixed), primitive=number,
                       samples=mixed[:8], **context)
                bad_partition = True
            for part_id, ids in by_part.items():
                grouped[part_id].append((primitive, rows, ids))
        except (KeyError, IndexError, ValueError, TypeError, struct.error) as error:
            _issue(report, "invalid_part_attribute", message=str(error), primitive=number, **context)
            bad_partition = True
    for part_id, source_primitives in sorted(grouped.items()):
        policy = metadata.get(str(part_id))
        if not isinstance(policy, dict):
            _issue(report, "missing_part_policy", part_id=part_id, **context)
            policy = {"name": batch_name+"/part_"+str(part_id)}
            bad_partition = True
        virtual = dict(document)
        virtual["meshes"] = list(document["meshes"])
        virtual["nodes"] = list(document.get("nodes", []))
        virtual["accessors"] = list(document.get("accessors", []))
        arrays = {}

        def add(values, descriptor):
            index = len(virtual["accessors"])
            virtual["accessors"].append({**descriptor, "count": len(values)})
            arrays[index] = values
            return index

        part_primitives = []
        for primitive, rows, ids in source_primitives:
            used = sorted(set(ids))
            remap = {old: new for new, old in enumerate(used)}
            part_primitive = {**primitive, "attributes": {}}
            for key, values in rows.items():
                if key != "_QA_PART":
                    part_primitive["attributes"][key] = add([values[i] for i in used], document["accessors"][primitive["attributes"][key]])
            part_primitive["indices"] = add([(remap[i],) for i in ids], {"componentType": 5125, "type": "SCALAR"})
            if primitive.get("targets"):
                part_primitive["targets"] = [{key: add([reader.read(index)[i] for i in used], document["accessors"][index])
                                                for key, index in target.items()} for target in primitive["targets"]]
            part_primitives.append(part_primitive)
        # The active source object's batch policy must never leak into other
        # parts. Each metadata record carries that original part's own policy.
        part_extras = {key: value for key, value in extras.items() if not key.startswith("qa_")}
        for key, value in policy.items():
            part_extras["qa_"+key if key in ("role", "open_surface", "allow_intersections", "allow_nonmanifold") else key] = value
        part_name = policy.get("name", batch_name+"/part_"+str(part_id))
        virtual["meshes"][mesh_index] = {**mesh, "name": part_name, "primitives": part_primitives, "extras": part_extras}
        if node_index is not None:
            virtual["nodes"][node_index] = {**document["nodes"][node_index], "name": part_name, "extras": part_extras}
        before_errors, before_warnings = len(report["errors"]), len(report["warnings"])
        _audit_mesh(report, virtual, _ArrayReader(reader, arrays), mesh_index, node_index, world, part_extras, contract)
        report["meshes"][-1].update(part_id=part_id, batch_node=batch_name)
        for issue in report["errors"][before_errors:] + report["warnings"][before_warnings:]:
            issue.update(part_id=part_id, batch_node=batch_name)
        coverage["audited_parts"] += 1
    if bad_partition:
        coverage["status"] = "partial"
        report["coverage"]["self_intersections"]["status"] = "partial"


def audit_glb(path, contract=None):
    """Audit binary geometry. Malformed input is a failed report, never a pass."""
    contract = contract or {}
    thresholds = dict(DEFAULT_THRESHOLDS)
    thresholds.update(contract.get("thresholds", {}))
    report = {"schema_version": 1, "file": str(path), "ok": False, "status": "fail",
              "thresholds": thresholds, "errors": [], "warnings": [], "meshes": [],
              "summary": {key: 0 for key in COUNTS},
              "coverage": {
                  "binary_attributes": "positions, normals, all base and morph attributes; interleaved and sparse accessors",
                  "triangle_quality": "world-space static mesh instances; exact degeneracy and scale-relative tiny area",
                  "topology": "all TRIANGLES primitives per mesh, position-welded across normal/UV/material seams",
                  "self_intersections": {"status": "complete", "checked_meshes": 0,
                                         "skipped_meshes": 0, "tested_pairs": 0,
                                         "scope": "within semantic part (or unpartitioned mesh); non-vertex-adjacent pairs; triangle narrow phase; static pose"},
                  "semantic_parts": {"status": "not_present", "partitioned_meshes": 0, "audited_parts": 0,
                                     "attribute": "_QA_PART", "policy": "qa_parts extras keyed by integer ID"},
                  "cross_object_intersections": {"status": "unsupported", "reason": "cross-object and cross-QA_PART contacts require authoring semantic-pair QA"},
                  "contacts": {"status": "unsupported", "reason": "authoring QA checks named contact pairs"},
                  "sampled_motion": {"status": "unsupported", "reason": "static GLB base pose only"},
                  "pivots": {"status": "skipped", "checked": 0, "reason": "no pivot positions in contract"},
              }}
    try:
        for key, value in thresholds.items():
            if not isinstance(value, (int, float)) or not math.isfinite(value) or value < 0:
                raise InvalidGlb("Invalid nonnegative finite threshold: " + key)
        document, binary = _read_glb(path)
        worlds, inherited = _worlds(document)
        reader, referenced, instance_count = Accessors(document, binary), set(), 0
        for i, node in enumerate(document.get("nodes", [])):
            if "mesh" not in node:
                continue
            index = node["mesh"]
            if not isinstance(index, int) or not 0 <= index < len(document.get("meshes", [])):
                raise InvalidGlb("Node mesh index is out of range")
            referenced.add(index)
            instance_count += 1
            if "skin" in node or node.get("weights") or document["meshes"][index].get("weights"):
                _issue(report, "static_pose_only", warning=True, node=node.get("name", str(i)))
            _audit_instance(report, document, reader, index, i, worlds[i], inherited[i], contract)
        for index in range(len(document.get("meshes", []))):
            if index not in referenced:
                _issue(report, "uninstanced_mesh", warning=True, mesh=index)
                instance_count += 1
                _audit_instance(report, document, reader, index, None, IDENTITY, {}, contract)
        pivots = contract.get("pivots", [])
        if pivots:
            report["coverage"]["pivots"] = {"status": "complete", "checked": 0,
                                               "scope": "static world-space node origins"}
        for pivot in pivots:
            matches = [i for i, node in enumerate(document.get("nodes", [])) if node.get("name") == pivot["node"]]
            if len(matches) != 1:
                _issue(report, "missing_pivot" if not matches else "ambiguous_pivot", node=pivot["node"])
                continue
            target, tolerance = pivot["position"], pivot.get("tolerance", 1e-5)
            if (len(target) != 3 or not all(math.isfinite(x) for x in target)
                    or not math.isfinite(tolerance) or tolerance < 0):
                raise InvalidGlb("Invalid pivot position/tolerance contract")
            actual = worlds[matches[0]][12:15]
            report["coverage"]["pivots"]["checked"] += 1
            if _length(_sub(actual, target)) > tolerance:
                _issue(report, "pivot_position", node=pivot["node"], expected=target,
                       actual=actual, tolerance=tolerance)
        if not report["meshes"]:
            _issue(report, "no_mesh_geometry")
    except (OSError, KeyError, IndexError, ValueError, TypeError, struct.error, OverflowError) as error:
        _issue(report, "invalid_glb", message=str(error))
        report["coverage"]["self_intersections"]["status"] = "partial"
    for entry in report["meshes"]:
        for key in COUNTS:
            report["summary"][key] += entry[key]
    report["summary"]["mesh_instances"] = instance_count if "instance_count" in locals() else 0
    report["summary"]["semantic_parts"] = len(report["meshes"])
    report["summary"]["blocker_groups"] = len(report["errors"])
    report["summary"]["warning_groups"] = len(report["warnings"])
    report["ok"] = not report["errors"]
    partial = (report["coverage"]["self_intersections"]["status"] == "partial"
               or report["coverage"]["semantic_parts"]["partitioned_meshes"] > 0)
    report["status"] = "fail" if report["errors"] else "review" if report["warnings"] or partial else "pass"
    return report


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("glb", type=Path)
    parser.add_argument("--contract", type=Path)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args(argv)
    contract = json.loads(args.contract.read_text(encoding="utf-8")) if args.contract else None
    report = audit_glb(args.glb, contract)
    encoded = json.dumps(report, indent=2, allow_nan=False)
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(encoded + "\n", encoding="utf-8")
    else:
        print(encoded)
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
