"""Blender authoring primitives for the Veloce GT series 02 model sheet.
Dimensions in mm, in car axes (+X driver, +Y up, +Z forward). Curves and
fillets are real geometry. The master rig remains the source of all pivots.
"""

from math import sin, cos, pi, tau
import bpy
import numpy as np
from mathutils import Vector as V
from mathutils.geometry import tessellate_polygon

X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
SIDES = (-1, 1)
COLORS = {
    1: "292931",
    2: "343439",
    3: "1854b8",
    4: "181a1f",
    5: "0c459d",
    6: "f7f5ea",
    7: "b9b7b3",
    8: "dddcda",
    9: "101014",
    10: "42454c",
    11: "ea251b",
    12: "399dff",
    13: "babbb6",
    14: "27272e",
    15: "23242a",
    16: "af7742",
    17: "19191c",
    18: "1552ad",
    19: "07070b",
    20: "fcfbef",
}
PIGMENTS = {
    "Rosso": "bd0618",
    "Pearl": "f7f7f4",
    "Leds": "e4faff",
    "Stop": "fc0a1a",
    "Amber": "ffa751",
    "Reverse": "ecebf9",
    "Shadow": "101119",
    "Bumper": "30323b",
    "Wing": "a2a3a6",
    "Bright": "c5c6cb",
    "Louvres": "191922",
    "Vanes": "181923",
    "Back": "17171e",
    "RimL": "bfc1c5",
    "RimR": "bfc1c5",
}
frames = {}
materials = {}


def add(name, group, finish, verts, faces, smooth=True, flat=0):
    # The bench batches small fittings by pivot before creating Blender objects.
    if hasattr(group, "add_surface"):
        return group.add_surface(verts, faces, finish, smooth, flat)
    if group not in frames:
        c = bpy.data.collections.new("GT / " + group)
        bpy.context.scene.collection.children.link(c)
        frames[group] = c
    tag = group if group in PIGMENTS else finish
    if tag not in materials:
        col = PIGMENTS.get(group, COLORS[finish])
        m = bpy.data.materials.new("GT " + str(tag))
        m.diffuse_color = tuple((int(col[k : k + 2], 16) / 255.0) ** 2.2 for k in (0, 2, 4)) + (1.0,)
        m.metallic = 0.78 if finish in (7, 8, 10) else 0.16 if group == "Rosso" else 0
        m.roughness = 0.19 if finish == 8 or group == "Rosso" else 0.34 if finish in (7, 10) else 0.67
        materials[tag] = m
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(p[0] * 0.001, -p[2] * 0.001, p[1] * 0.001) for p in verts], [], faces)
    mesh.materials.append(materials[tag])
    mesh.update()
    if smooth:
        for i in range(len(faces) - flat):
            mesh.polygons[i].use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    obj["gt_skin"] = group
    obj["trim_finish"] = finish
    frames[group].objects.link(obj)
    return obj


def grid(name, g, f, rows, wrap=False, loop=False, cap=False, flip=False, smooth=True):
    n = len(rows[0])
    row_count = len(rows)
    assert all(len(r) == n for r in rows)
    faces = []
    for i in range(row_count - 1 + int(loop)):
        for j in range(n - 1 + int(wrap)):
            a = i * n
            b = (i + 1) % row_count * n
            k = (j + 1) % n
            faces.append((a + j, a + k, b + k, b + j))
    if cap:
        faces.extend([tuple(reversed(range(n))), tuple(range((row_count - 1) * n, row_count * n))])
    if flip:
        faces = [tuple(reversed(face)) for face in faces]
    return add(name, g, f, [v for r in rows for v in r], faces, smooth, 2 if cap else 0)


def arc(w, h, r, N=5):
    r = max(0.001, min(r, w * 0.4999, h * 0.4999))
    return [
        (u * (w / 2 - r) + cos((j + i / N) * pi / 2) * r, v * (h / 2 - r) + sin((j + i / N) * pi / 2) * r)
        for j, (u, v) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1)))
        for i in range(N + 1)
    ]


def rounded(name, g, f, p, w, h, d, r, b=0, a=X, u=Y, N=4):
    p = V(p)
    n = a.cross(u)
    b = min(b, r * 0.92, d * 0.49)
    cuts = [(-d / 2, 0), (d / 2, 0)]
    if b:
        cuts = [
            (-d / 2, b),
            (-d / 2 + b * 0.3, b * 0.3),
            (-d / 2 + b, 0),
            (d / 2 - b, 0),
            (d / 2 - b * 0.3, b * 0.3),
            (d / 2, b),
        ]
    return grid(
        name,
        g,
        f,
        [[p + n * z + a * x + u * y for x, y in arc(w - 2 * t, h - 2 * t, r - t, N)] for z, t in cuts],
        True,
        cap=True,
    )


def surround(name, g, f, p, w, h, r, profile, a=X, u=Y, N=5):
    p = V(p)
    n = a.cross(u)
    return grid(
        name,
        g,
        f,
        [[p + n * z + a * x + u * y for x, y in arc(w - 2 * t, h - 2 * t, r - t, N)] for z, t in profile],
        True,
        True,
    )


def ring(name, g, f, p, w, h, r, d, t, a=X, u=Y, N=5):
    b = min(d * 0.39, t * 0.35)
    return surround(
        name, g, f, p, w, h, r, [(0, 0), (d - b, 0), (d, b), (d, t - b), (d - b, t), (0, t)], a, u, N
    )


def lathe(name, g, f, p, axis, profile, N=32, loop=False, cap=True, smooth=True):
    axis = axis.normalized()
    a = axis.orthogonal().normalized()
    u = axis.cross(a)
    circle = [cos(i * tau / N) * a + sin(i * tau / N) * u for i in range(N)]
    return grid(
        name,
        g,
        f,
        [[V(p) + axis * h + r * v for v in circle] for h, r in profile],
        True,
        loop,
        cap and not loop,
        smooth=smooth,
    )


def rod(name, g, f, p, q, r, N=12, b=0):
    p = V(p)
    q = V(q)
    d = (q - p).length
    t = min(r * 0.7, d * 0.45, b)
    return lathe(
        name, g, f, p, q - p, [(0, r - t), (t, r), (d - t, r), (d, r - t)] if t else [(0, r), (d, r)], N
    )


def pipe(name, g, f, points, r, n=10, closed=False):
    points = list(map(V, points))
    a = None
    rows = []
    for i, p in enumerate(points):
        tangent = (points[(i + 1) % len(points)] if closed or i < len(points) - 1 else p) - (
            points[i - 1] if i or closed else p
        )
        tangent.normalize()
        if a is None:
            a = tangent.orthogonal()
        a = (a - a.dot(tangent) * tangent).normalized()
        u = tangent.cross(a)
        rows.append([p + r * (a * cos(k * tau / n) + u * sin(k * tau / n)) for k in range(n)])
    return grid(name, g, f, rows, True, closed, not closed)


def thread(name, g, f, path, r=0.51, pitch=5):
    vv = []
    ff = []
    for start, end in zip(path, path[1:]):
        p = V(start)
        t = V(end) - p
        count = max(1, round(t.length / pitch))
        a = t.orthogonal().normalized() * r
        b = t.normalized().cross(a)
        for i in range(count):
            k = len(vv)
            for s in (0.05, 0.86):
                mid = p + t * ((i + s) / count)
                vv.extend([mid + a, mid + b, mid - a, mid - b])
            ff.extend([(k + j, k + (j + 1) % 4, k + 4 + (j + 1) % 4, k + 4 + j) for j in range(4)])
    add(name, g, f, vv, ff)


def plate(name, g, f, p, outline, depth, a=X, u=Y, bevel=0, holes=()):
    # Through-cut the part with a common triangulation on both faces.
    axis = a.cross(u)
    loops = [outline, *holes]
    loops = [[V((x, y, 0)) for x, y in pts] for pts in loops]
    seq = [v for loop in loops for v in loop]
    size = len(seq)
    verts = [V(p) + a * v.x + u * v.y + axis * z for z in (-depth * 0.5, depth * 0.5) for v in seq]
    faces = []
    for i, j, k in tessellate_polygon(loops):
        if (seq[j] - seq[i]).cross(seq[k] - seq[i]).z < 0:
            j, k = k, j
        faces.extend([(k, j, i), (size + i, size + j, size + k)])
    first = 0
    for index, loop in enumerate(loops):
        flip = (sum(pt.cross(loop[(j + 1) % len(loop)]).z for j, pt in enumerate(loop)) < 0) != bool(index)
        for j in range(len(loop)):
            k = first + j
            next_index = first + (j + 1) % len(loop)
            face = (k, next_index, next_index + size, k + size)
            faces.append(face[::-1] if flip else face)
        first += len(loop)
    ob = add(name, g, f, verts, faces, False)
    if bevel:
        md = ob.modifiers.new("Rolled edge", "BEVEL")
        md.width = 0.001 * bevel
        md.segments = 2
        md.limit_method = "ANGLE"
        md.harden_normals = True
    return ob


def screw(p, axis, g="Tub", r=3.0):
    p = V(p)
    lathe("Countersunk cap", g, 7, p, axis, [(-1, r), (0, r), (0.7, 0.82 * r)], 10)
    rod("Hex recess", g, 19, p + axis * 0.68, p + axis * 0.78, r * 0.48, 6)


def tuples(g):
    return [o for o in frames[g].objects if o.type == "MESH"]


def save_parts(path, groups):
    bpy.context.view_layer.update()
    graph = bpy.context.evaluated_depsgraph_get()
    rows = []
    names = []
    for g in groups:
        for ob in tuples(g):
            ev = ob.evaluated_get(graph)
            mesh = ev.to_mesh()
            mesh.calc_loop_triangles()
            ix = np.empty(3 * len(mesh.loop_triangles), "i")
            mesh.loop_triangles.foreach_get("loops", ix)
            co = np.empty(len(mesh.vertices) * 3, "f")
            mesh.vertices.foreach_get("co", co)
            indices = np.empty(len(mesh.loops), "i")
            mesh.loops.foreach_get("vertex_index", indices)
            normals = np.empty(len(mesh.loops) * 3, "f")
            mesh.corner_normals.foreach_get("vector", normals)
            vertices = co.reshape(-1, 3)[indices[ix]][:, [0, 2, 1]]
            ns = normals.reshape(-1, 3)[ix][:, [0, 2, 1]]
            ns[:, 2] *= -1
            vertices[:, 2] *= -1
            rows.append(np.column_stack([vertices, ns, np.full(len(ix), ob["trim_finish"], "f")]))
            names.append((g, ob.name, len(ix)))
            ev.to_mesh_clear()
    np.savez(path, vertices=np.concatenate(rows), parts=names)
    print(path.name, len(names), "parts", sum(n for _, _, n in names) // 3, "triangles")
