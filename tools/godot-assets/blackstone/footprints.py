"""Bake per-axle footprint dimensions from the actual rotating GLB assemblies.

Godot physics and the headless driver must agree before the renderer exists.
Use flange-to-flange width of the full-diameter carcass, not badges, caliper,
suspension or sidewall lettering. Blender exports metre-scale wheel pivots.
"""
from pathlib import Path
import json
import struct
import sys

GAME = Path(__file__).resolve().parents[3] / "games/apex-grand-prix-godot"
OUTPUT = GAME / "data/blackstone_axles.json"


def dimensions(car):
    src = GAME / ("assets/cars/" + car["id"] + "-player.glb")
    with src.open("rb") as f:
        magic, version, _, size, segment = struct.unpack("<4sIII4s", f.read(20))
        if (magic, version, segment) != (b"glTF", 2, b"JSON"):
            raise ValueError(f"{src.name}: expected glTF binary 2")
        glb = json.loads(f.read(size))
    nodes = glb["nodes"]
    by_name = {item["name"]: i for i, item in enumerate(nodes) if "name" in item}
    radius = car["body"]["wheelR"]

    def carcass(i):
        node = nodes[i]
        if "matrix" in node or "scale" in node and max(abs(k-1) for k in node["scale"]) > 1e-5:
            raise ValueError(f"{src.name}: apply transforms before exporting wheels")
        if "mesh" in node:
            for surface in glb["meshes"][node["mesh"]]["primitives"]:
                verts = glb["accessors"][surface["attributes"]["POSITION"]]
                sx, sy, sz = [b-a for a, b in zip(verts["min"], verts["max"])]
                if min(sy, sz) > 1.94 * radius:
                    yield sx
        for child in node.get("children", []):
            yield from carcass(child)

    result = {}
    for axle, key in (("f", "front"), ("r", "rear")):
        pair = []
        for side in "lr":
            tag = axle + side
            origin = nodes[by_name["wheel_" + tag]]["translation"]
            width = max(carcass(by_name["wheel_spin_" + tag]))
            if abs(origin[1]-radius) > 1e-4 or abs(abs(origin[2])*2-car["phys"]["wb"]) > 1e-4:
                raise ValueError(f"{src.name}: catalogue and GLB disagree at {tag}")
            if not 0.1 < width < 0.55:
                raise ValueError(f"{src.name}: invalid footprint at {tag}")
            pair.append((round(abs(origin[0])*2, 5), round(width, 5)))
        if pair[0] != pair[1]:
            raise ValueError(f"{src.name}: asymmetric wheels on {key} axle")
        result[key] = dict(zip(("track", "width"), pair[0]))
    return result


if __name__ == "__main__":
    catalog = json.loads((GAME / "data/catalog.json").read_text(encoding="utf-8-sig"))
    info = {car["id"]: dimensions(car) for car in catalog["cars"]}
    payload = json.dumps(info, indent=2, sort_keys=True) + "\n"
    if "--check" in sys.argv:
        if OUTPUT.read_text(encoding="utf-8") != payload:
            raise RuntimeError("Rebuild Blackstone tyre dimensions")
    else:
        OUTPUT.write_bytes(payload.encode("utf-8"))
    print(f"{len(info)*4} wheel carriers verified")
