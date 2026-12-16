"""Pack separate 02/A and 02/B draw groups with the existing daylight baker."""

from pathlib import Path
import argparse
import numpy as np
from aurora_trim_bake import bake, export


def main():
    p = argparse.ArgumentParser()
    p.add_argument("work", type=Path)
    p.add_argument("output", type=Path)
    p.add_argument("--only", choices=["body", "cabin"])
    p.add_argument("--rays", type=int, default=88)
    p.add_argument("--resolution", type=int, default=2048)
    a = p.parse_args()
    a.output.mkdir(exist_ok=True, parents=True)
    if a.only != "cabin":
        src = np.load(a.work / "body.npz")
        sections = {}
        i = 0
        for g, n, k in src["parts"]:
            part = src["vertices"][i : i + int(k)]
            i += int(k)
            sections.setdefault(str(g), []).append(part)
        skins = {}
        for g, parts in sections.items():
            pos = np.concatenate(parts)
            data = np.empty((len(pos), 12), "f")
            data[:, :7] = pos
            data[:, 7:10] = 1.0
            if g in ("RimL", "RimR"):
                data[pos[:, 6] == 19, 7:10] = 0.01
                data[pos[:, 6] == 8, 7:10] = 0.64
            data[:, 10:] = pos[:, :2]
            skins[g] = data
        export(a.output / "veloce-body.glb", skins, "GT")
    if a.only != "body":
        bake(a.work / "trim.npz", a.output, a.rays, a.resolution, "veloce")
        export(a.output / "veloce-trim.glb", np.load(a.work / "lit.npz"), "GT")


if __name__ == "__main__":
    main()
