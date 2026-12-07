"""Cheap topology/material guard for the native Apex Park authored atlas."""
import json
from pathlib import Path
import struct
import unittest

ASSETS = Path(__file__).resolve().parents[3] / "games/apex-grand-prix-godot/assets/tracks"


def glb_models(name):
    path = ASSETS / (name + ".glb")
    with path.open("rb") as file:
        magic, version, total, json_bytes, kind = struct.unpack("<4sIIII", file.read(20))
        if (magic, version, total, kind) != (b"glTF", 2, path.stat().st_size, 0x4e4f534a):
            raise ValueError(f"{path} is not a valid glTF binary")
        gltf = json.loads(file.read(json_bytes))
    models = {}
    for node in gltf["nodes"]:
        if "mesh" not in node:
            continue
        if node["name"] in models:
            raise ValueError(f"Duplicated prototype {node['name']}")
        primitive, = gltf["meshes"][node["mesh"]]["primitives"]
        assert primitive.get("mode", 4) == 4 and "COLOR_0" in primitive["attributes"]
        accessor = gltf["accessors"][primitive["attributes"]["POSITION"]]
        triangles = gltf["accessors"][primitive["indices"]]["count"] // 3
        models[node["name"]] = (triangles, accessor["min"], accessor["max"])
    return models


class ApexParkArt(unittest.TestCase):
    def test_botanic_contains_complete_opaque_near_far_and_hero_library(self):
        atlas = glb_models("apex-park-botanic")
        species = "Oak OakAmber Birch Fir FirBlue DwarfFir PineTall SpruceTall Aspen".split()
        specialist = "SilverFir RidgePine BlueSpruce PineBelt WoodlandCanopy SunAspen WoodlandOldFir RidgeWindPine".split()
        self.assertEqual(set(atlas), set(species + [name + "Far" for name in species] + specialist))
        for name, (tri, lo, hi) in atlas.items():
            distant = name.endswith("Far") or name in {"PineBelt", "WoodlandCanopy"}
            with self.subTest(name=name):
                self.assertLessEqual(tri, 175 if distant else 1900)
                self.assertLess(lo[1], 0.)
                self.assertGreater(hi[1], 3.)

    def test_architecture_has_named_atlased_pieces_for_each_district(self):
        atlas = glb_models("apex-park-circuit-architecture")
        self.assertEqual(set(atlas), set("""ArenaMediaCenter WoodlandRangerStation RidgeViewingGallery
          ChicaneRaceControl WoodlandBridgeApproach FinishServicePavilion
          MarshalPost SectorBoard FenceBracket""".split()))
        for name, (tri, lo, hi) in atlas.items():
            with self.subTest(name=name):
                self.assertLess(tri, 1800)
                self.assertGreaterEqual(lo[0], -6.9)
                self.assertLessEqual(hi[0], 6.9)
                self.assertGreaterEqual(lo[2], -4.1)
                self.assertLessEqual(hi[2], 4.1)


if __name__ == "__main__":
    unittest.main()
