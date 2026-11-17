"""Read-only Blender source/evaluated geometry and actual assembly-contact QA.

blender --background --threads 2 --python blender_asset_qa.py -- --master CAR.blend --output QA.json
Raw cages, retained CURVE/FONT sources and modifier-evaluated meshes are reported
separately. Explicit open sheets remain valid; declared solids require closure.
Door gaps use actual boundary segments; jamb/glass contacts use evaluated BVHs.
Intersections and sampled vehicle motion have separate, explicit coverage.
"""
import argparse
from collections import defaultdict
import hashlib
import json
import math
from pathlib import Path
import sys


COUNTS = ("objects", "vertices", "faces", "triangles", "degenerate_triangles",
          "tiny_triangles", "duplicate_faces", "boundary_edges", "nonmanifold_edges",
          "nonmanifold_vertices", "inconsistent_winding_edges", "inverted_closed_components",
          "flipped_normal_triangles")
CLOSED_ROLES = {"solid", "closed_solid", "body_panel", "closed_tube"}


def _issue(stage, code, count=1, warning=False, **data):
    stage["warnings" if warning else "errors"].append({"code": code, "count": count, **data})


def _policy(obj, stage):
    role = obj.get("qa_role", "unclassified")
    explicit_open = obj.get("qa_open_surface")
    cage = stage == "raw" and any(m.type == "SOLIDIFY" and m.show_viewport for m in obj.modifiers)
    return {"role": role, "open_surface": explicit_open, "construction_cage": cage,
            "requires_closed": not cage and explicit_open is not True and (explicit_open is False or role in CLOSED_ROLES),
            "allow_nonmanifold": obj.get("qa_allow_nonmanifold", False)}


def _check_mesh(obj, mesh, stage, stage_name):
    import bmesh
    policy = _policy(obj, stage_name)
    entry = {"name": obj.name, "source_type": obj.type, "policy": policy,
             "defect_samples": {},
             **{key: 0 for key in COUNTS if key != "objects"}}
    entry["vertices"], entry["faces"] = len(mesh.vertices), len(mesh.polygons)
    stage["objects"].append(entry)
    if not mesh.vertices or not mesh.polygons:
        _issue(stage, "empty_geometry", node=obj.name)
        return
    if any(not all(math.isfinite(x) for x in vertex.co) for vertex in mesh.vertices):
        _issue(stage, "nonfinite_position", node=obj.name)
        return
    world = [obj.matrix_world @ vertex.co for vertex in mesh.vertices]
    minimum = [min(v[i] for v in world) for i in range(3)]
    maximum = [max(v[i] for v in world) for i in range(3)]
    entry["bounds_game"] = {"min": [minimum[0], minimum[2], -maximum[1]],
                             "max": [maximum[0], maximum[2], -minimum[1]]}
    entry["modifiers"] = [{"name": modifier.name, "type": modifier.type}
                          for modifier in obj.modifiers if modifier.show_viewport]
    diagonal = math.sqrt(sum((max(v[i] for v in world)-min(v[i] for v in world))**2 for i in range(3)))
    entry["bounds_diagonal"] = diagonal
    tiny_area = diagonal*diagonal*1e-12
    entry["tiny_area_threshold"] = tiny_area
    mesh.calc_loop_triangles()
    entry["triangles"] = len(mesh.loop_triangles)
    signatures = set()
    normals = [normal.vector for normal in mesh.corner_normals]
    for face in mesh.polygons:
        signature = tuple(sorted(tuple(mesh.vertices[i].co) for i in face.vertices))
        if signature in signatures:
            entry["duplicate_faces"] += 1
        signatures.add(signature)
    for triangle_index, tri in enumerate(mesh.loop_triangles):
        local = [mesh.vertices[i].co for i in tri.vertices]
        actual = [world[i] for i in tri.vertices]
        local_area = (local[1]-local[0]).cross(local[2]-local[0]).length/2
        area = (actual[1]-actual[0]).cross(actual[2]-actual[0]).length/2
        if local_area == 0 or area == 0:
            entry["degenerate_triangles"] += 1
        elif area <= tiny_area:
            entry["tiny_triangles"] += 1
        if local_area > 0:
            face_normal = (local[1]-local[0]).cross(local[2]-local[0]).normalized()
            if all(face_normal.dot(normals[i]) < -0.1 for i in tri.loops):
                entry["flipped_normal_triangles"] += 1
                samples = entry["defect_samples"].setdefault("flipped_normal_triangles", [])
                if len(samples) < 8:
                    samples.append({"triangle": triangle_index, "polygon": tri.polygon_index,
                                    "vertex_ids": list(tri.vertices),
                                    "positions_game": [[p.x, p.z, -p.y] for p in actual],
                                    "corner_normal_dots": [face_normal.dot(normals[i]) for i in tri.loops]})
    invalid_normals = sum(not all(math.isfinite(x) for x in normal) or normal.length < 0.5 for normal in normals)
    if invalid_normals:
        _issue(stage, "invalid_normals", invalid_normals, node=obj.name)
    bm = bmesh.new()
    try:
        bm.from_mesh(mesh)
        # Work on an isolated BMesh copy: exported normal/UV seam vertices must
        # not turn a closed shell into a false open-boundary finding.
        local_diag = math.sqrt(sum((max(v.co[i] for v in bm.verts)-min(v.co[i] for v in bm.verts))**2 for i in range(3)))
        bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=local_diag*1e-8)
        bm.normal_update()
        entry["boundary_edges"] = sum(len(edge.link_faces) == 1 for edge in bm.edges)
        entry["nonmanifold_edges"] = sum(len(edge.link_faces) > 2 for edge in bm.edges)
        for edge in bm.edges:
            if len(edge.link_faces) == 2:
                loops = list(edge.link_loops)
                if len(loops) == 2 and (loops[0].vert == edge.verts[0]) == (loops[1].vert == edge.verts[0]):
                    entry["inconsistent_winding_edges"] += 1
        for vertex in bm.verts:
            incident = set(vertex.link_faces)
            if not incident:
                continue
            reached, pending = set(), [next(iter(incident))]
            while pending:
                face = pending.pop()
                if face in reached:
                    continue
                reached.add(face)
                for edge in face.edges:
                    if vertex in edge.verts:
                        pending.extend(set(edge.link_faces)-reached)
            if len(reached) != len(incident):
                entry["nonmanifold_vertices"] += 1
        pending_faces = set(bm.faces)
        while pending_faces:
            component, pending = set(), [next(iter(pending_faces))]
            while pending:
                face = pending.pop()
                if face in component:
                    continue
                component.add(face)
                for edge in face.edges:
                    pending.extend(set(edge.link_faces)-component)
            pending_faces.difference_update(component)
            edges = {edge for face in component for edge in face.edges}
            if all(len(edge.link_faces) == 2 for edge in edges):
                reference = next(iter(component)).verts[0].co
                volume = 0
                for face in component:
                    points = [v.co-reference for v in face.verts]
                    for i in range(1, len(points)-1):
                        volume += points[0].dot(points[i].cross(points[i+1]))/6
                if volume < -max(local_diag**3*1e-12, 1e-20):
                    entry["inverted_closed_components"] += 1
    finally:
        bm.free()
    for code in ("degenerate_triangles", "tiny_triangles", "duplicate_faces", "inverted_closed_components", "flipped_normal_triangles"):
        if entry[code]:
            _issue(stage, "inverted_closed_component" if code == "inverted_closed_components" else code,
                   entry[code], node=obj.name, samples=entry["defect_samples"].get(code, []))
    for code in ("nonmanifold_edges", "nonmanifold_vertices", "inconsistent_winding_edges"):
        if entry[code]:
            _issue(stage, code, entry[code], warning=bool(policy["allow_nonmanifold"]), node=obj.name)
    if entry["boundary_edges"] and policy["requires_closed"]:
        _issue(stage, "open_declared_solid", entry["boundary_edges"], node=obj.name)
    elif entry["boundary_edges"] and not policy["construction_cage"] and policy["open_surface"] is not True:
        _issue(stage, "unclassified_open_boundary", entry["boundary_edges"], warning=True, node=obj.name)


def _boundary_segments(obj):
    vertices = [obj.matrix_world @ vertex.co for vertex in obj.data.vertices]
    edges = defaultdict(int)
    for face in obj.data.polygons:
        ids = list(face.vertices)
        for i, a in enumerate(ids):
            edges[tuple(sorted((a, ids[(i+1) % len(ids)])))] += 1
    return vertices, [edge for edge, count in edges.items() if count == 1]


def _outer_jamb(obj, side):
    vertices, edges = _boundary_segments(obj)
    graph = defaultdict(set)
    for a, b in edges:
        graph[a].add(b)
        graph[b].add(a)
    remaining, components = set(graph), []
    while remaining:
        component, pending = set(), [next(iter(remaining))]
        while pending:
            vertex = pending.pop()
            if vertex not in component:
                component.add(vertex)
                pending.extend(graph[vertex]-component)
        remaining.difference_update(component)
        components.append(component)
    if not components:
        return []
    outer = max(components, key=lambda group: sum(side*vertices[i].x for i in group)/len(group))
    return [(vertices[a], vertices[b]) for a, b in edges if a in outer and b in outer]


def _distance_2d(point, a, b):
    # Blender YZ is game -Z,Y: this measures the actual aperture clearance,
    # separately from the intentional transverse recess behind exterior paint.
    d = (b.y-a.y, b.z-a.z)
    length = d[0]*d[0]+d[1]*d[1]
    t = max(0, min(1, ((point.y-a.y)*d[0]+(point.z-a.z)*d[1])/length)) if length else 0
    return math.hypot(point.y-a.y-t*d[0], point.z-a.z-t*d[1])


def _bvh(obj, depsgraph):
    from mathutils.bvhtree import BVHTree
    evaluated = obj.evaluated_get(depsgraph)
    mesh = evaluated.to_mesh()
    try:
        return BVHTree.FromPolygons([obj.matrix_world @ v.co for v in mesh.vertices],
                                   [list(face.vertices) for face in mesh.polygons], all_triangles=False)
    finally:
        evaluated.to_mesh_clear()


def _source_tree(obj):
    from mathutils.bvhtree import BVHTree
    return BVHTree.FromPolygons([obj.matrix_world @ vertex.co for vertex in obj.data.vertices],
                               [list(face.vertices) for face in obj.data.polygons], all_triangles=False)


def _panel_edges(obj):
    """Read actual boundary vertex chains; legacy regular grids are inferred.

    Metadata identifies existing mesh vertices, never supplies substitute geometry.
    Checking every consecutive pair against the mesh boundary prevents stale or
    interior qa_edges from silently qualifying a panel clearance.
    """
    vertices, boundary = _boundary_segments(obj)
    boundary = {tuple(sorted(pair)) for pair in boundary}
    supplied = obj.get("qa_edges", {})
    aliases = {"u0": ("u0", "left"), "u1": ("u1", "right"),
               "v0": ("v0", "bottom"), "v1": ("v1", "top")}
    indices = {}
    for canonical, names in aliases.items():
        for name in names:
            if name in supplied:
                indices[canonical] = list(supplied[name])
                break
    nu, nv = obj.get("qa_grid_nu"), obj.get("qa_grid_nv")
    method = "qa_edges actual boundary vertex IDs" if indices else "qa_grid actual boundary vertices"
    if nu is None or nv is None:
        first = sorted(obj.data.polygons[0].vertices) if obj.data.polygons else []
        if len(first) == 4 and first[0] == 0 and first[1] == 1:
            width = first[2]
            if width >= 2 and len(vertices) % width == 0:
                nu, nv = width-1, len(vertices)//width-1
                if not indices:
                    method = "legacy quad-grid topology inferred from actual first face"
    if nu is not None and nv is not None and (int(nu)+1)*(int(nv)+1) == len(vertices):
        nu, nv = int(nu), int(nv)
        defaults = {"u0": [j*(nu+1) for j in range(nv+1)],
                    "u1": [j*(nu+1)+nu for j in range(nv+1)],
                    "v0": list(range(nu+1)),
                    "v1": [nv*(nu+1)+i for i in range(nu+1)]}
        for key, values in defaults.items():
            indices.setdefault(key, values)
    if not all(key in indices for key in ("u0", "u1")):
        raise ValueError("Cannot identify both side boundaries from qa_edges or a regular source grid")
    for key, chain in indices.items():
        if len(chain) < 2 or any(not isinstance(i, int) or not 0 <= i < len(vertices) for i in chain):
            raise ValueError("Invalid vertex IDs in qa_edges "+key)
        if any(tuple(sorted(pair)) not in boundary for pair in zip(chain, chain[1:])):
            raise ValueError("qa_edges "+key+" does not follow the actual source boundary")
    return {key: [vertices[i] for i in ids] for key, ids in indices.items()}, method


def _nearest_polyline(point, chain):
    nearest, distance = None, math.inf
    for a, b in zip(chain, chain[1:]):
        direction = b-a
        fraction = max(0, min(1, (point-a).dot(direction)/direction.length_squared)) if direction.length_squared else 0
        candidate = a+fraction*direction
        separation = (point-candidate).length
        if separation < distance:
            nearest, distance = candidate, separation
    return nearest, distance


def _chain_samples(chain):
    return list(chain) + [(a+b)/2 for a, b in zip(chain, chain[1:])]


def _evaluated_closure(obj, depsgraph):
    evaluated = obj.evaluated_get(depsgraph)
    mesh = evaluated.to_mesh()
    try:
        edges = defaultdict(int)
        for face in mesh.polygons:
            ids = list(face.vertices)
            for i, a in enumerate(ids):
                edges[tuple(sorted((a, ids[(i+1) % len(ids)])))] += 1
        return {"faces": len(mesh.polygons), "boundary_edges": sum(count == 1 for count in edges.values()),
                "nonmanifold_edges": sum(count > 2 for count in edges.values())}
    finally:
        evaluated.to_mesh_clear()


def _evaluated_foot_points(obj, depsgraph, source_chain):
    """Sample the physical extruded foot as well as its authored centreline."""
    evaluated = obj.evaluated_get(depsgraph)
    mesh = evaluated.to_mesh()
    try:
        scale = max(abs(value) for value in obj.matrix_world.to_scale())
        extent = sum(abs(modifier.thickness)*(1+abs(modifier.offset))
                     for modifier in obj.modifiers if modifier.type == "SOLIDIFY" and modifier.show_viewport)
        extent += sum(abs(modifier.width)*2 for modifier in obj.modifiers if modifier.type == "BEVEL" and modifier.show_viewport)
        tolerance = (extent+0.001)*scale
        vertices = [obj.matrix_world @ vertex.co for vertex in mesh.vertices]
        selected = {i for i, point in enumerate(vertices) if _nearest_polyline(point, source_chain)[1] <= tolerance}
        samples = [vertices[i] for i in selected]
        for edge in mesh.edges:
            a, b = edge.vertices
            if a in selected and b in selected:
                samples.append((vertices[a]+vertices[b])/2)
        return samples
    finally:
        evaluated.to_mesh_clear()


def _construction_contacts(scene, depsgraph, report):
    result = {"panel_gaps": [], "wing_mounts": [], "wheelhouse_towers": []}
    roots = [obj for obj in scene.objects if obj.name == "Aurora_S1"
             and isinstance(obj.get("native_revision"), (int, float)) and obj.get("native_revision") >= 3
             and all(key in obj.get("vehicle_geometry", {}) for key in ("length", "width", "roof_height"))]
    coverage_keys = ("opening_panel_gaps", "wing_mounts", "wheelhouse_alignment")
    if not roots:
        for key in coverage_keys:
            report["coverage"][key] = {"status": "unsupported", "reason": "requires full Aurora_S1 native_revision >= 3 construction contract"}
        return result
    contract = roots[0]["vehicle_geometry"]
    contacts = contract.get("contacts", {})
    complete = True
    for group, main_name, shoulder_prefix in (("hood", "Bonnet opening panel", "Formed front fender shoulder"),
                                               ("hatch", "Rear hatch lower skin", "Rear hatch shoulder closure")):
        main = scene.objects.get(main_name)
        shoulders = [obj for obj in scene.objects if obj.type == "MESH" and obj.name.startswith(shoulder_prefix)]
        if main is None or len(shoulders) != 2:
            _issue(report, "missing_opening_panel_pair", group=group, panel=main_name, shoulder_count=len(shoulders))
            complete = False
            continue
        try:
            main_edges, method = _panel_edges(main)
            shoulder_edges = [(obj, *_panel_edges(obj)) for obj in shoulders]
        except (KeyError, ValueError, TypeError) as error:
            _issue(report, "invalid_panel_edge_metadata", group=group, message=str(error))
            complete = False
            continue
        definition = contacts.get(group+"_gap", {})
        nominal = definition.get("metres", contract.get("panel_gap", 0.0035))
        tolerance = definition.get("tolerance", 0.00025)
        for side in (-1, 1):
            chain = min((main_edges["u0"], main_edges["u1"]),
                        key=lambda points: -side*sum(p.x for p in points)/len(points))
            samples = _chain_samples(chain)
            candidates = []
            for shoulder, edges, shoulder_method in shoulder_edges:
                if side*sum((shoulder.matrix_world @ vertex.co).x for vertex in shoulder.data.vertices) <= 0:
                    continue
                for label, points in edges.items():
                    hits = [_nearest_polyline(point, points) for point in samples]
                    candidates.append((sum(distance for _, distance in hits)/len(hits), shoulder, label,
                                       shoulder_method, hits))
            if not candidates:
                _issue(report, "missing_opening_panel_pair", group=group, side=side)
                complete = False
                continue
            _, shoulder, edge_name, shoulder_method, hits = min(candidates, key=lambda row: row[0])
            distances = [distance for _, distance in hits]
            signed = [side*(nearest.x-point.x) for point, (nearest, _) in zip(samples, hits)]
            good = all(abs(distance-nominal) <= tolerance for distance in distances) and min(signed) > 1e-5
            item = {"group": group, "side": side, "panel": main.name, "shoulder": shoulder.name,
                    "shoulder_edge": edge_name, "samples": len(samples), "gap_min": min(distances),
                    "gap_max": max(distances), "signed_inboard_clearance_min": min(signed),
                    "expected_gap": nominal, "tolerance": tolerance, "ok": good,
                    "method": "actual exterior source boundary chains; 3D segment nearest points; inboard sign checked",
                    "edge_source": [method, shoulder_method],
                    "worst_samples": [{"gap_m": distance, "point_game": [point.x, point.z, -point.y]}
                                      for distance, point in sorted(zip(distances, samples), key=lambda row: abs(row[0]-nominal), reverse=True)[:8]]}
            result["panel_gaps"].append(item)
            if not good:
                _issue(report, group+"_side_gap", **item)
    report["coverage"]["opening_panel_gaps"] = {"status": "complete" if complete else "partial",
                                                 "scope": "hood/hatch exterior source side edges versus actual shoulder boundaries"}
    hatch = scene.objects.get("Rear hatch lower skin")
    uprights = [obj for obj in scene.objects if obj.type == "MESH" and obj.name.startswith("Wing upright")]
    if hatch is None or len(uprights) != 2:
        _issue(report, "missing_wing_mount_pair", hatch=bool(hatch), uprights=len(uprights))
        report["coverage"]["wing_mounts"] = {"status": "partial", "reason": "requires hatch and both uprights"}
    else:
        tree = _source_tree(hatch)
        for obj in uprights:
            vertices, edges = _boundary_segments(obj)
            declared = obj.get("qa_mount_vertices")
            if declared is not None:
                chain = [vertices[int(i)] for i in declared]
            elif edges:
                a, b = min(edges, key=lambda edge: max(vertices[edge[0]].z, vertices[edge[1]].z))
                chain = [vertices[a], vertices[b]]
            else:
                # A preclosed source support may have no boundary. Its lowest
                # transverse pair still identifies the physical mounting foot.
                chain = sorted(vertices, key=lambda point: point.z)[:2]
            samples = [a*(1-t)+b*t for a, b in zip(chain, chain[1:]) for t in (0, 0.25, 0.5, 0.75, 1)]
            source_sample_count = len(samples)
            evaluated_samples = _evaluated_foot_points(obj, depsgraph, chain)
            samples.extend(evaluated_samples)
            hits = [tree.find_nearest(point) for point in samples]
            valid = bool(hits) and all(hit and hit[0] is not None for hit in hits)
            distances = [hit[3] for hit in hits] if valid else []
            signed = [(point-hit[0]).dot(hit[1]) for point, hit in zip(samples, hits)] if valid else []
            closure = _evaluated_closure(obj, depsgraph)
            closed = closure["faces"] > 0 and closure["boundary_edges"] == closure["nonmanifold_edges"] == 0
            fitted = valid and max(distances) <= 0.004
            item = {"node": obj.name, "samples": len(samples), "max_hatch_distance": max(distances) if distances else None,
                    "source_foot_samples": source_sample_count, "evaluated_foot_samples": len(evaluated_samples),
                    "signed_hatch_min": min(signed) if signed else None, "signed_hatch_max": max(signed) if signed else None,
                    "maximum_fit_or_embed": 0.004, "evaluated_closure": closure, "ok": fitted and closed,
                    "method": "source bottom and evaluated physical foot against actual exterior hatch BVH; support must be closed"}
            result["wing_mounts"].append(item)
            if not fitted:
                _issue(report, "wing_mount_clearance", **item)
            if not closed:
                _issue(report, "wing_support_open", **item)
        report["coverage"]["wing_mounts"] = {"status": "complete", "scope": "actual bottom-edge fit <=4mm and evaluated closed support topology"}
    towers = [obj for obj in scene.objects if obj.type == "MESH" and obj.name.startswith("Finished rear wheelhouse spring tower")]
    corners = contract.get("corners", {})
    if len(towers) != 2 or not all(tag in corners for tag in ("rl", "rr")):
        _issue(report, "missing_wheelhouse_alignment", towers=len(towers), rear_corners=all(tag in corners for tag in ("rl", "rr")))
        report["coverage"]["wheelhouse_alignment"] = {"status": "partial"}
    else:
        definition = contacts.get("wheelhouse_towers", {})
        centres = roots[0].get("construction_anchors", {}).get("rear_wheelhouse_centers", definition.get("centres", {}))
        for obj in towers:
            vertices = [obj.matrix_world @ vertex.co for vertex in obj.data.vertices]
            center = [(min(point[i] for point in vertices)+max(point[i] for point in vertices))/2 for i in range(3)]
            actual = [center[0], center[2], -center[1]]
            tag = "rl" if actual[0] > 0 else "rr"
            reference = centres.get(tag)
            if reference is None:
                reference = [corners[tag]["strut_top"][0], actual[1], corners[tag]["hub"][2]]
                xtol = definition.get("transverse_tolerance", 0.025)
                reference_kind = "legacy shared rear hub/strut contract"
            else:
                xtol = definition.get("transverse_tolerance", 0.004)
                reference_kind = "shared construction_anchors.rear_wheelhouse_centers"
            ztol = definition.get("longitudinal_tolerance", 0.004)
            good = abs(actual[0]-reference[0]) <= xtol and abs(actual[2]-reference[2]) <= ztol
            clearance = None
            tyre_source = "unsupported: neither actual rear tyre nor contract width available"
            if "wheel_width" in contract:
                outer = max(abs(point.x) for point in vertices)
                tyre_inner = abs(corners[tag]["hub"][0])-contract["wheel_width"]/2
                tyre_source = "contract tyre envelope; no actual tyre mesh in this fixture"
                tyre = scene.objects.get("S1 radial tyre "+tag)
                if tyre is not None and tyre.type == "MESH" and tyre.data.vertices:
                    tyre_inner = min(abs((tyre.matrix_world @ vertex.co).x) for vertex in tyre.data.vertices)
                    tyre_source = "actual source rear tyre vertex envelope"
                clearance = tyre_inner-outer
                good = good and clearance >= definition.get("minimum_inner_tyre_clearance", 0.015)-0.00025
            item = {"node": obj.name, "corner": tag, "actual_center_game": actual,
                    "expected_center_game": list(reference), "transverse_tolerance": xtol,
                    "longitudinal_tolerance": ztol, "ok": good, "inner_tyre_clearance": clearance,
                    "inner_tyre_clearance_source": tyre_source,
                    "method": "actual source bounds centre and outer wall versus rear construction anchors and actual tyre inner face when present",
                    "reference": reference_kind}
            result["wheelhouse_towers"].append(item)
            if not good:
                _issue(report, "wheelhouse_corner_alignment", **item)
        report["coverage"]["wheelhouse_alignment"] = {"status": "complete", "scope": "actual transverse and longitudinal tower alignment to parameterized rear corners"}
    return result


def _contacts(scene, depsgraph, report):
    result = {"doors": [], "window_seals": [], "surface_normals": [], **_construction_contacts(scene, depsgraph, report)}
    roots = [obj for obj in scene.objects if obj.get("vehicle_geometry")]
    if not roots:
        report["coverage"]["assembly_contacts"] = {"status": "skipped", "reason": "no vehicle_geometry contract"}
        return result
    contract = roots[0]["vehicle_geometry"]
    expected = contract.get("contacts", {}).get("door_gap", {})
    gap, tolerance = expected.get("metres", contract.get("panel_gap", 0.0035)), expected.get("tolerance", 0.00025)
    require_doors = bool(expected) and all(key in contract for key in ("length", "width", "roof_height"))
    for side in (-1, 1):
        panel = scene.objects.get("Formed quarter and door skin "+str(side))
        jamb = scene.objects.get("Door shut line "+str(side))
        if panel is None or jamb is None:
            if require_doors or panel is not None or jamb is not None:
                _issue(report, "missing_door_contact_pair", side=side)
            continue
        vertices, edges = _boundary_segments(panel)
        boundary = _outer_jamb(jamb, side)
        tree = _bvh(jamb, depsgraph)
        samples = [(vertices[a]+vertices[b])/2 for a, b in edges]
        gaps = [min(_distance_2d(p, a, b) for a, b in boundary) for p in samples] if boundary else []
        recesses = []
        for point in samples:
            nearest = tree.find_nearest(point)
            if nearest and nearest[0] is not None:
                recesses.append(side*(point.x-nearest[0].x))
        good_gap = bool(gaps) and all(abs(value-gap) <= tolerance for value in gaps)
        good_recess = bool(recesses) and min(recesses) >= 0.0005 and max(recesses) <= 0.021
        item = {"side": side, "panel": panel.name, "jamb": jamb.name,
                "samples": len(samples), "expected_gap": gap, "tolerance": tolerance,
                "gap_min": min(gaps) if gaps else None, "gap_max": max(gaps) if gaps else None,
                "worst_gap_samples": [{"gap_m": distance, "point_game": [point.x, point.z, -point.y]}
                                      for distance, point in sorted(zip(gaps, samples), key=lambda pair: abs(pair[0]-gap), reverse=True)[:8]],
                "recess_min": min(recesses) if recesses else None,
                "recess_max": max(recesses) if recesses else None,
                "method": "actual source boundary segments in aperture plane + evaluated jamb BVH transverse recess",
                "ok": good_gap and good_recess}
        result["doors"].append(item)
        if not good_gap:
            _issue(report, "door_panel_gap", **item)
        if not good_recess:
            _issue(report, "door_jamb_not_recessed", **item)
    seals = [obj for obj in scene.objects if obj.name.startswith("Bonded window perimeter")]
    seal_trees = [(obj, _bvh(obj, depsgraph)) for obj in seals]
    for glass in scene.objects:
        if glass.type != "MESH" or not glass.name.startswith(("Door side glass", "Rear quarter glass")):
            continue
        vertices, edges = _boundary_segments(glass)
        points = [(vertices[a]+vertices[b])/2 for a, b in edges]
        if not points or not seal_trees:
            _issue(report, "missing_glass_seal", node=glass.name)
            continue
        scored = []
        for seal, tree in seal_trees:
            hits = [tree.find_nearest(point) for point in points]
            if all(hit and hit[0] is not None for hit in hits):
                scored.append((sum(hit[3] for hit in hits)/len(hits), seal, hits))
        if not scored:
            _issue(report, "missing_glass_seal", node=glass.name)
            continue
        _, seal, hits = min(scored, key=lambda candidate: candidate[0])
        signed = [(point-hit[0]).dot(hit[1]) for point, hit in zip(points, hits)]
        good = max(signed) <= 0.0002 and max(hit[3] for hit in hits) <= 0.011
        item = {"glass": glass.name, "seal": seal.name, "samples": len(points),
                "max_signed_surface_distance": max(signed), "max_surface_distance": max(hit[3] for hit in hits),
                "method": "actual glass boundary inside evaluated seal BVH; negative signed distance is enclosed",
                "ok": good}
        result["window_seals"].append(item)
        if not good:
            _issue(report, "glass_seal_contact", **item)
    for obj in scene.objects:
        upward = obj.name.startswith(("Bonnet opening panel", "Crowned roof skin", "Roof bonnet white stripe", "Rear hatch lower skin"))
        sideways = obj.name.startswith(("Formed rear quarter ", "Formed front fender ", "Formed quarter and door skin ",
                                        "Door opening lower sill ", "Door opening upper belt ")) and obj.name.rsplit(" ", 1)[-1] in ("-1", "1")
        if obj.type != "MESH" or not (upward or sideways):
            continue
        matrix = obj.matrix_world.to_3x3().inverted().transposed()
        side = int(obj.name.rsplit(" ", 1)[-1]) if sideways else 0
        values = [((matrix @ face.normal).normalized().x*side if sideways else (matrix @ face.normal).normalized().z)
                  for face in obj.data.polygons if face.area > 0]
        # A curved wheel-arch shoulder may be steep and still face outward.
        # Positive transverse dot is the criterion; its magnitude is curvature,
        # not a flipped-normal defect. Roof/hood retain their upward requirement.
        good = bool(values) and min(values) > (1e-5 if sideways else 0.5)
        item = {"node": obj.name, "faces": len(values), "minimum_outward_dot": min(values) if values else None,
                "expected_game_normal": [side, 0, 0] if sideways else [0, 1, 0],
                "ok": good, "scope": "authored exterior sheet; evaluated inner Solidify skin is intentionally reversed"}
        result["surface_normals"].append(item)
        if not good:
            _issue(report, "exterior_surface_normals", **item)
    if "window_seals" in contract.get("contacts", {}) and len(result["window_seals"]) != 4:
        _issue(report, "missing_glass_seal_pairs", expected=4, actual=len(result["window_seals"]))
    complete = bool(result["doors"]) and (not require_doors or len(result["doors"]) == 2)
    report["coverage"]["assembly_contacts"] = {"status": "complete" if complete else "partial",
                                                 "scope": "door aperture/recess, four side glass seals, roof/bonnet authored normals"}
    return result


def audit_scene(scene=None):
    import bpy
    scene = scene or bpy.context.scene
    report = {"schema_version": 1, "ok": False, "errors": [], "warnings": [],
              "stages": {}, "coverage": {
                  "raw": "MESH source triangulation/topology/normals; CURVE/FONT control data retained",
                  "evaluated": "depsgraph mesh including modifiers, CURVE and FONT conversion; no modifier application",
                  "intersections": {"status": "delegated", "tool": "geometry_qa.py", "scope": "bounded exported triangle narrow phase"},
                  "sampled_motion": {"status": "delegated", "reason": "native vehicle envelope validation"}}}
    depsgraph = bpy.context.evaluated_depsgraph_get()
    for name in ("raw", "evaluated"):
        report["stages"][name] = {"summary": {key: 0 for key in COUNTS}, "objects": [], "errors": [], "warnings": []}
    for obj in scene.objects:
        if obj.type not in ("MESH", "CURVE", "FONT", "SURFACE"):
            continue
        raw = report["stages"]["raw"]
        if obj.type == "MESH":
            _check_mesh(obj, obj.data, raw, "raw")
        else:
            raw["objects"].append({"name": obj.name, "source_type": obj.type,
                                    "splines": len(obj.data.splines), "modifiers": len(obj.modifiers),
                                    "bevel_depth": obj.data.bevel_depth, "retained": True})
            for spline in obj.data.splines:
                points = list(spline.points) if spline.type != "BEZIER" else list(spline.bezier_points)
                if any(not all(math.isfinite(x) for x in point.co) for point in points):
                    _issue(raw, "nonfinite_curve_control_point", node=obj.name)
        evaluated = obj.evaluated_get(depsgraph)
        mesh = evaluated.to_mesh()
        try:
            _check_mesh(obj, mesh, report["stages"]["evaluated"], "evaluated")
        finally:
            evaluated.to_mesh_clear()
    roots = [obj for obj in scene.objects if obj.get("vehicle_geometry")]
    bounds_contract = roots[0]["vehicle_geometry"] if roots else {}
    has_bounds = all(key in bounds_contract for key in ("length", "width", "roof_height"))
    for name, stage in report["stages"].items():
        if has_bounds:
            for entry in stage["objects"]:
                bounds = entry.get("bounds_game")
                if not bounds:
                    continue
                body = entry.get("policy", {}).get("role") == "body_panel"
                margin_x, margin_y, margin_z = (0.025, 0.05, 0.03) if body else (0.25, 0.20, 0.20)
                limits = {"min": [-bounds_contract["width"]/2-margin_x, -0.1,
                                   -bounds_contract["length"]/2-margin_z],
                          "max": [bounds_contract["width"]/2+margin_x,
                                   bounds_contract["roof_height"]+margin_y,
                                   bounds_contract["length"]/2+margin_z]}
                if any(bounds["min"][i] < limits["min"][i] or bounds["max"][i] > limits["max"][i] for i in range(3)):
                    _issue(stage, "vehicle_bounds_exceeded", node=entry["name"], actual=bounds,
                           limits=limits, modifiers=entry.get("modifiers", []),
                           policy="body dimensions + panel tolerance" if body else "vehicle dimensions + mirror/wing/exhaust envelope")
        stage["summary"]["objects"] = len(stage["objects"])
        for entry in stage["objects"]:
            for key in COUNTS:
                if key != "objects":
                    stage["summary"][key] += entry.get(key, 0)
        report["errors"].extend({"stage": name, **issue} for issue in stage["errors"])
        report["warnings"].extend({"stage": name, **issue} for issue in stage["warnings"])
    report["contacts"] = _contacts(scene, depsgraph, report)
    sys.path.insert(0,str(Path(__file__).resolve().parent))
    from aurora_controls_qa import audit_controls
    controls = audit_controls(scene, depsgraph)
    report["contacts"]["controls"] = controls
    report["errors"].extend({"stage": "control_assembly", **issue} for issue in controls["errors"])
    report["coverage"]["control_clearance"] = {"status": controls["status"], "scope": controls["scope"]}
    from aurora_mirror_mount_qa import audit_mirror_mounts
    mirrors=audit_mirror_mounts(scene,depsgraph)
    report["contacts"]["mirror_mounts"]=mirrors
    report["errors"].extend({"stage":"mirror_assembly",**issue}for issue in mirrors["errors"])
    report["coverage"]["mirror_mounts"]={"status":mirrors["status"],"scope":mirrors["scope"]}
    report["coverage"]["actual_vehicle_bounds"] = {"status": "complete" if has_bounds else "skipped",
                                                    "scope": "raw and evaluated world vertex bounds versus vehicle_geometry construction envelope"}
    report["ok"] = not report["errors"]
    return report


def audit_source(masterpath):
    import bpy
    master = Path(masterpath).resolve()
    before = hashlib.sha256(master.read_bytes()).hexdigest()
    bpy.ops.wm.open_mainfile(filepath=str(master))
    report = audit_scene()
    report.update(master=str(master), source_sha256=before,
                  master_unchanged=hashlib.sha256(master.read_bytes()).hexdigest() == before,
                  blender_version=bpy.app.version_string)
    if not report["master_unchanged"]:
        _issue(report, "master_file_changed")
        report["ok"] = False
    return report


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--master", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args(argv if argv is not None else sys.argv[sys.argv.index("--")+1:])
    report = audit_source(args.master)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(report, indent=2, allow_nan=False)+"\n", encoding="utf-8")
    print("APEX_SOURCE_QA "+json.dumps({"ok": report["ok"], "errors": len(report["errors"]),
                                        "stages": {key: stage["summary"] for key, stage in report["stages"].items()},
                                        "output": str(args.output)}), flush=True)
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
