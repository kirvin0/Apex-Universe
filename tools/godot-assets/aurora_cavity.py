"""Bake diffuse visibility for the S1 / 01 interior directly from the player GLB.

Usage: python aurora_cavity.py path/to/aurora-player.glb path/to/aurora-cavity.png
Requires NumPy and SciPy on the authoring machine. No game-time mesh reads.
The 144 slices are packed into a 12 by 12 linear R8 lookup without mips.
"""
import argparse
import itertools
import json
import struct
import zlib
from pathlib import Path

import numpy as np
from scipy.ndimage import gaussian_filter
from scipy.spatial.transform import Rotation

GRID = np.array([144, 96, 144])
OFFSET = np.array([72, 0, 88])
DENSITY = 64  # cells per metre


def triangles(path):
    raw = path.read_bytes()
    magic, version, _, size = struct.unpack_from("<4sIII", raw)
    assert magic == b"glTF" and version == 2
    doc = json.loads(raw[20:20+size])
    binary = memoryview(raw)[28+size:]

    def values(index):
        a = doc["accessors"][index]
        view = doc["bufferViews"][a["bufferView"]]
        dtype = np.dtype({5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}[a["componentType"]])
        width = {"SCALAR": 1, "VEC3": 3}[a["type"]]
        start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.ndarray((a["count"], width), dtype, buffer=binary, offset=start,
                          strides=(view.get("byteStride", dtype.itemsize * width), dtype.itemsize))

    def visit(index, parent, solid=False):
        n = doc["nodes"][index]
        solid |= n.get("name") in {"Cockpit", "Shell"}
        if not n.get("extras", {}).get("source_visible", True):
            return
        if n.get("extras", {}).get("native_cockpit_role", "").startswith(("window_", "wiper_")):
            return
        m = np.eye(4)
        if "matrix" in n:
            m = np.array(n["matrix"]).reshape(4, 4).T
        else:
            m[:3, :3] = Rotation.from_quat(n.get("rotation", [0, 0, 0, 1])).as_matrix() * n.get("scale", 1)
            m[:3, 3] = n.get("translation", [0, 0, 0])
        m = parent @ m
        if solid and "mesh" in n:
            for prim in doc["meshes"][n["mesh"]]["primitives"]:
                mat = doc["materials"][prim["material"]]
                if mat.get("alphaMode", "OPAQUE") != "OPAQUE":
                    continue
                xyz = values(prim["attributes"]["POSITION"]) @ m[:3, :3].T + m[:3, 3]
                yield (xyz * DENSITY + OFFSET)[values(prim["indices"]).reshape(-1, 3)]
        for child in n.get("children", []):
            yield from visit(child, m, solid)

    for node in doc["scenes"][doc.get("scene", 0)]["nodes"]:
        yield from visit(node, np.eye(4))


def voxelise(faces):
    field = np.zeros(GRID, bool)
    # Split the longest edge until the gap between samples is sub-voxel.
    while len(faces):
        faces = faces[((faces.min(axis=1) < GRID) & (faces.max(axis=1) >= 0)).all(axis=1)]
        edges = np.roll(faces, -1, axis=1) - faces
        lengths = np.einsum("ijk,ijk->ij", edges, edges)
        split = lengths.max(axis=1) > .49
        samples = np.floor(faces[~split].mean(axis=1)).astype(int)
        inside = ((samples >= 0) & (samples < GRID)).all(axis=1)
        field[tuple(samples[inside].T)] = True
        i = lengths[split].argmax(axis=1)
        v = faces[split]
        a, b, c = v[np.arange(len(i)), (i + np.arange(3)[:, None]) % 3]
        mid = (a + b) * .5
        faces = np.vstack((np.stack((a, mid, c), 1), np.stack((b, mid, c), 1)))
    return field


def irradiance(solid):
    # March 26 directions. Weight nearby occluders most, and let the sky
    # diffuse through the glass. Ignore the first cell to avoid self-shadow.
    light = np.zeros(GRID, np.float32)
    total = 0.0
    for direction in itertools.product((-1, 0, 1), repeat=3):
        length = np.linalg.norm(direction)
        if length == 0:
            continue
        weight = 1 + .5 * direction[1] / length
        total += weight
        clear = np.ones(GRID, bool)
        distance = int(27 / length)
        for i in range(2, distance + 1):
            delta = np.asarray(direction) * i
            dst = tuple(slice(max(0, -s), n - max(0, s)) for n, s in zip(GRID, delta))
            src = tuple(slice(max(0, s), n - max(0, -s)) for n, s in zip(GRID, delta))
            clear[dst] &= ~solid[src]
            light += clear * np.float32(weight / (distance - 1))
    return np.clip(gaussian_filter(light / total, sigma=.84), 0, 1)


def save_lut(path, light):
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))

    data = np.rint(light.T * 255).astype(np.uint8)
    tiles = data.reshape(12, 12, 96, 144).transpose(0, 2, 1, 3).reshape(1152, 1728)
    scanlines = b"".join(b"\0" + row.tobytes() for row in tiles)
    header = struct.pack(">IIBBBBB", 1728, 1152, 8, 0, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) +
                     chunk(b"IDAT", zlib.compress(scanlines, 9)) + chunk(b"IEND", b""))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("glb", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    solid = voxelise(np.concatenate(list(triangles(args.glb))))
    if solid.sum() < 50000:
        raise ValueError("No complete S1 cabin found")
    print("S1 cavity cells", solid.sum(), flush=True)
    save_lut(args.output, irradiance(solid))
