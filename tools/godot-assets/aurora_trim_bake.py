"""Bake static daylight and near-field contact on S1 materials and pack the close interior.

The RGB channels store short range visibility and two independent diffuse
window responses. UV2 is reserved for the large trim islands. Small turned
parts use vertex irradiance. No scene tracer is needed by the game.
"""

import argparse
import json
import struct
from pathlib import Path

import numpy as np
from scipy import ndimage
import xatlas
from embreex import rtcore_scene
from embreex.mesh_construction import TriangleMesh
from PIL import Image


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1.0e-9)


def read_parts(src):
    model = np.load(src)
    sections = {}
    casters, islands, weights = [], [], []
    cursor = 0
    data = model["vertices"]
    for group, name, size in model["parts"]:
        values = data[cursor : cursor + int(size)].reshape(-1, 3, 7)
        cursor += int(size)
        face = np.cross(values[:, 1, :3] - values[:, 0, :3], values[:, 2, :3] - values[:, 0, :3])
        area = np.linalg.norm(face, axis=1) * 0.5
        keep = area > 1.0e-12
        if not keep.any():
            continue
        casters.append(values[keep, :, :3])
        if group == "Blocker":
            continue
        values = values[keep]
        first = sum(map(len, sections.get(group, [])))
        sections.setdefault(group, []).append(values)
        if group != "Tub" or name.startswith(
            (
                "Roof headliner",
                "Cabin carpet",
                "Continuous cabin floor",
                "Rear compartment",
                "Inward formed",
                "Seat slider",
                "Cage ",
                "Main roll",
                "Finished rear",
                "Inner ",
                "Fire extinguisher",
                "Lined cabin",
                "Seat cushion upholstered",
                "Sampled inner",
            )
        ):
            continue
        # Spend texels on exposed soft surfaces, not the backs of stamped panels.
        if area.sum() < 0.005:
            continue
        normal = unit(face[keep])
        xyz = values[:, :, :3].mean(axis=1)
        want = (xyz[:, 1] > 0.27) & (xyz[:, 2] > -1.0) & (xyz[:, 2] < 0.81)
        want &= normal[:, 1] > -0.74
        want &= (normal[:, 0] * np.sign(xyz[:, 0]) < 0.79) | (abs(xyz[:, 0]) < 0.70)
        want &= (normal[:, 2] * np.sign(xyz[:, 2]) < 0.91) | (abs(xyz[:, 2]) < 0.37)
        if not want.any():
            continue
        scale = (
            0.68 if name.startswith(("Roof", "Foot", "Carpet", "Centre tunnel", "Front footwell")) else 1.0
        )
        if name.startswith(
            (
                "Blue dashboard",
                "Climate panel",
                "Woven shoulder",
                "Auxiliary switch",
                "S1 adjuster",
                "Wheel",
                "Instrument",
                "Retaining fold",
                "Shifter",
                "Quilted backrest",
            )
        ):
            scale = 1.65
        islands.append(first + np.where(want)[0])
        weights.append(scale)
    sections = {str(k): np.concatenate(v) for k, v in sections.items()}
    return sections, np.ascontiguousarray(np.concatenate(casters)), islands, weights


def unwrap(parts, islands, weights, res):
    atlas = xatlas.Atlas()
    for ids, w in zip(islands, weights):
        p = parts[ids, :, :3].reshape(-1, 3)
        v, inv = np.unique(p, axis=0, return_inverse=True)
        atlas.add_mesh((v - v.mean(axis=0)) * w, inv.astype("I").reshape(-1, 3))
    chart = xatlas.ChartOptions()
    pack = xatlas.PackOptions()
    pack.padding = 4
    pack.resolution = res
    pack.bilinear = True
    atlas.generate(chart, pack, verbose=False)
    assert atlas.atlas_count == 1
    print("Lightmap", atlas.width, atlas.height, atlas.chart_count, round(atlas.utilization, 3), flush=True)
    uv = np.zeros((len(parts), 3, 2), "f")
    for i, ids in enumerate(islands):
        _, ix, mapped = atlas[i]
        uv[ids] = mapped[ix.reshape(-1, 3)]
    return uv, (atlas.width, atlas.height)


def rasterize(parts, uv, size):
    width, height = size
    out = np.zeros((height, width, 6), "f")
    for i in np.where(uv[:, 0, 0] != 0)[0]:
        p = uv[i] * size
        x0, y0 = np.floor(p.min(axis=0)).astype(int)
        x1, y1 = np.ceil(p.max(axis=0)).astype(int)
        y, x = np.ogrid[y0:y1, x0:x1]
        a, b = p[1:] - p[0]
        det = a[0] * b[1] - a[1] * b[0]
        if abs(det) < 0.00001:
            continue
        x = x + 0.5 - p[0, 0]
        y = y + 0.5 - p[0, 1]
        u = (x * b[1] - y * b[0]) / det
        v = (y * a[0] - x * a[1]) / det
        yy, xx = np.where((u >= -0.00001) & (v >= -0.00001) & (u + v <= 1.00001))
        if not len(yy):
            continue
        q = parts[i, :, :6]
        out[y0 + yy, x0 + xx] = q[0] + u[yy, xx, None] * (q[1] - q[0]) + v[yy, xx, None] * (q[2] - q[0])
    return out


def visibility(scene, samples, rays, bias):
    normals = unit(samples[:, 3:6])
    start = samples[:, :3] + normals * bias
    # Cosine-weighted hemisphere, stratified across the unit disk.
    tangents = unit(
        np.cross(
            normals,
            np.where(abs(normals[:, 1:2]) > 0.975, np.array([1, 0, 0], "f"), np.array([0, 1, 0], "f")),
        )
    )
    v = np.cross(normals, tangents)
    result = np.zeros((len(samples), 3), "f")
    rng = np.random.default_rng(41173)
    for begin in range(0, len(samples), 8192):
        section = slice(begin, begin + 8192)
        count = len(start[section])
        phase = rng.random((count, 1), dtype=np.float32)
        theta = ((np.arange(rays, dtype="f") * 0.61803399 + phase) * (2 * np.pi))[:, :, None]
        h = (np.arange(rays, dtype="f") + 0.5)[None, :, None] / rays
        basis = np.cos(theta) * tangents[section, None, :] + np.sin(theta) * v[section, None, :]
        dirs = (np.sqrt(h) * basis + np.sqrt(1 - h) * normals[section, None, :]).reshape(-1, 3)
        origin = np.repeat(start[section], rays, axis=0)
        dist = scene.run(origin, dirs, query="DISTANCE").reshape(count, rays)
        dirs = dirs.reshape(count, rays, 3)
        near = np.minimum(dist, 0.55)
        ao = 0.45 * near / (near + 0.013) + 0.55 * near / (near + 0.11)
        # Rays reaching an aperture see bright sky, hits on upholstery
        # return a subdued bounce. Weight side windows independently.
        free = np.minimum(1, dist * 0.89)
        escape = np.where(dist > 3.0, 1.0, 0.26 * free)
        sky = np.clip(0.49 + dirs[:, :, 1] * 1.3, 0.035, 1.0)
        key = sky * (0.41 + 0.59 * dirs[:, :, 0]) * escape
        fill = sky * (0.41 - 0.59 * dirs[:, :, 0]) * escape
        result[section, 0] = ao.mean(axis=1) * 1.12
        result[section, 1] = np.sqrt(np.maximum(0, key.mean(axis=1) * 2.1))
        result[section, 2] = np.sqrt(np.maximum(0, fill.mean(axis=1) * 2.1))
    return np.clip(result, 0, 1)


def bake(src, out, rays, res, car="aurora"):
    parts, occ, islands, weights = read_parts(src)
    print("Baking", len(occ), "faces", len(islands), "UV groups", flush=True)
    uv, size = unwrap(parts["Tub"], islands, weights, res)
    grid = rasterize(parts["Tub"], uv, size)
    valid = (grid[:, :, 3:] ** 2).sum(axis=2) > 0.1
    scene = rtcore_scene.EmbreeScene()
    _geometry = TriangleMesh(scene, occ)  # Keep the Embree geometry alive until sampling ends.
    print("Sampling", valid.sum(), "texels", flush=True)
    light = np.zeros_like(grid[:, :, :3])
    light[valid] = visibility(scene, grid[valid], rays, 0.0012)
    src_index = tuple(ndimage.distance_transform_edt(~valid, return_distances=False, return_indices=True))
    light = light[src_index]
    light = ndimage.gaussian_filter(light, (0.85, 0.85, 0))
    Image.fromarray(np.rint(light * 255).astype("B")).save(out / f"{car}-daylight.png")
    print("Daylight range", np.percentile(light[valid], [5, 50, 95], axis=0), flush=True)
    skins = {}
    for name, p in parts.items():
        data = p.reshape(-1, 7)
        v, indices = np.unique(data, axis=0, return_inverse=True)
        illum = visibility(scene, v[:, :6], max(rays, 48), 0.00065)[indices.reshape(-1)]
        tex = uv.reshape(-1, 2) if name == "Tub" else np.zeros((len(data), 2), "f")
        skins[name] = np.column_stack([data, illum, tex])
    np.savez(src.parent / "lit.npz", **skins)


def grain_uv(points, name):
    """Metres per repeat. Each triangle shares a projection even on rolled edges."""
    p = points[:, :3].reshape(-1, 3, 3)
    normal = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
    axis = np.abs(normal).argmax(axis=1)
    uv = p[:, :, :2].copy()
    uv[axis == 0] = p[axis == 0][:, :, [2, 1]]
    uv[axis == 1] = p[axis == 1][:, :, [0, 2]]
    # Avoid a seam between the vertical and horizontal leg of each harness.
    for_code = points[:, 6].reshape(-1, 3)[:, 0]
    belt = (for_code == 3) | (for_code == 18)
    uv[belt, :, 0] = p[belt, :, 0]
    uv[belt, :, 1] = (p[belt, :, 1] - p[belt, :, 2]) * 0.87
    if name == "Rim":
        rim = for_code == 14
        a = p[rim] - np.array([0.36, 0.76, 0.22])
        for j, (angle, radius) in enumerate(
            [
                (np.arctan2(a[:, :, 1], a[:, :, 0]), 0.175),
                (np.arctan2(a[:, :, 2], np.linalg.norm(a[:, :, :2], axis=2) - 0.175), 0.0176),
            ]
        ):
            uv[rim, :, j] = np.unwrap(angle, axis=1) * radius
    return uv.reshape(-1, 2) / 0.126


def export(path, skins, series="S1"):
    """Independent draw surfaces. Origin is the vehicle datum for all moving parts.
    The runtime binds them to the rig's actual node transforms in rest pose.
    """
    binary = bytearray()
    doc = dict(
        asset={"version": "2.0", "generator": f"APEX {series} model bake"},
        scene=0,
        scenes=[{"nodes": []}],
        nodes=[],
        meshes=[],
        accessors=[],
        bufferViews=[],
    )

    def store(a, attr, dtype):
        kind = {"u4": 5125, "f": 5126, "u1": 5121}[dtype]
        n = len(doc["accessors"])
        a = np.ascontiguousarray(a, dtype=dtype)
        doc["bufferViews"].append(
            {
                "buffer": 0,
                "byteOffset": len(binary),
                "byteLength": a.nbytes,
                "target": 34963 if attr == "index" else 34962,
            }
        )
        spec = dict(
            bufferView=n,
            count=len(a),
            componentType=kind,
            type="SCALAR" if a.ndim == 1 else "VEC" + str(a.shape[1]),
        )
        if attr == "POSITION":
            spec.update(min=a.min(axis=0).tolist(), max=a.max(axis=0).tolist())
        if dtype == "u1":
            spec.update(normalized=True)
        doc["accessors"].append(spec)
        binary.extend(a.tobytes())
        return n

    for name, p in skins.items():
        assert len(p) % 3 == 0 and np.isfinite(p).all()
        colors = np.rint(np.column_stack((p[:, 7:10] * 255, p[:, 6])))
        assert np.min(p[:, 6]) > 0 and np.max(p[:, 6]) <= 20
        v, ind = np.unique(
            np.column_stack([p[:, :6], grain_uv(p, name), p[:, 10:], colors]), axis=0, return_inverse=True
        )
        arrays = {}
        for attr, a in [
            ("POSITION", v[:, :3]),
            ("NORMAL", unit(v[:, 3:6])),
            ("TEXCOORD_0", v[:, 6:8]),
            ("TEXCOORD_1", v[:, 8:10]),
            ("COLOR_0", v[:, 10:]),
        ]:
            arrays[attr] = store(a, attr, "u1" if attr == "COLOR_0" else "f")
        primitive = {"attributes": arrays, "indices": store(ind.ravel(), "index", "u4")}
        i = len(doc["nodes"])
        doc["nodes"].append(dict(name=name, mesh=i))
        doc["meshes"].append(dict(name=series + "_" + name, primitives=[primitive]))
        doc["scenes"][0]["nodes"].append(i)
        print(name, len(v), "vertices", len(ind) // 3, "triangles")
    doc["buffers"] = [{"byteLength": len(binary)}]
    metadata = json.dumps(doc, separators=(",", ":")).encode()
    metadata += b" " * (-len(metadata) % 4)
    path.write_bytes(
        struct.pack("<4sIIII", b"glTF", 2, 28 + len(metadata) + len(binary), len(metadata), 0x4E4F534A)
        + metadata
        + struct.pack("<II", len(binary), 0x004E4942)
        + binary
    )


def fibres(path):
    """Tileable, linear microstructure. RG is a pebbled hide normal field.
    B is thread elevation, A is non-directional short pile."""
    size = 768
    rng = np.random.default_rng(3112026)
    y, x = np.mgrid[:size, :size].astype("f")

    def noise(sigma):
        v = ndimage.gaussian_filter(rng.standard_normal(x.shape).astype("f"), sigma, mode="wrap")
        return v / v.std()

    from scipy.spatial import cKDTree

    p = np.stack((x + noise(4) * 1.3, y + noise(5) * 1.7), axis=-1)
    near = cKDTree(rng.uniform(0, size, (17200, 2)), boxsize=size).query(p, k=2)[0]
    height = np.minimum(1.0, (near[:, :, 1] - near[:, :, 0]) * 0.58)
    height = ndimage.gaussian_filter(height, 0.57, mode="wrap") + 0.11 * noise(1.2) + 0.066 * noise(0.34)
    s, t = (x * 0.25 + noise(7) * 0.024) * np.pi, (y * 0.25 + noise(6) * 0.021) * np.pi
    dobby = np.cos(2 * s) * 0.31 + np.cos(2 * t) * 0.26 + np.cos(s) * np.sin(t) * 0.67
    weave = dobby + 0.16 * noise(0.4) + 0.09 * noise((2, 0.37))
    nap = (
        0.52 * noise(0.4)
        + 0.26 * noise(1.25)
        + 0.17 * noise(4.7)
        + 0.09 * noise(14)
        + 0.13 * noise((0.5, 2))
    )
    texture = np.stack(
        (
            np.roll(height, 1, 1) - np.roll(height, -1, 1),
            np.roll(height, 1, 0) - np.roll(height, -1, 0),
            weave * 0.66,
            nap * 0.51,
        ),
        axis=2,
    )
    Image.fromarray(np.rint(127.5 + np.clip(texture, -1.0, 1.0) * 127.0).astype("B")).save(path)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--rays", type=int, default=80)
    parser.add_argument("--resolution", type=int, default=2048)
    parser.add_argument("--repack", action="store_true")
    args = parser.parse_args()
    args.output.mkdir(exist_ok=True, parents=True)
    if not args.repack:
        bake(args.source, args.output, args.rays, args.resolution)
    export(args.output / "aurora-trim.glb", np.load(args.source.parent / "lit.npz"))
    fibres(args.output / "aurora-fibres.png")
