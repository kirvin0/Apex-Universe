"""Pack the 02, 03, 04 or 05 car draw groups with the existing daylight baker."""

from pathlib import Path
import argparse
import numpy as np
from aurora_trim_bake import bake, export


def main():
    p = argparse.ArgumentParser()
    p.add_argument("work", type=Path)
    p.add_argument("output", type=Path)
    p.add_argument("--car", choices=["veloce", "nord", "tempest", "pinnacle", "kerbside"], default="veloce")
    p.add_argument("--only", choices=["body", "cabin"])
    p.add_argument("--rays", type=int, default=88)
    p.add_argument("--resolution", type=int, default=2048)
    a = p.parse_args()
    series = {"veloce":"GT","nord":"RS","tempest":"TX","pinnacle":"PV","kerbside":"KT"}[a.car]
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
                if a.car == "kerbside":
                    data[pos[:, 6] == 3, 7:10] = [.18, .81, .02]
                    data[pos[:, 6] == 7, 7:10] = .45
                    data[pos[:, 6] == 8, 7:10] = .95
                    data[pos[:, 6] == 10, 7:10] = .088
                elif a.car == "pinnacle":
                    data[pos[:, 6] == 3, 7:10] = [.012, .79, .76]
                    data[pos[:, 6] == 7, 7:10] = .41
                    data[pos[:, 6] == 8, 7:10] = .94
                    data[pos[:, 6] == 10, 7:10] = .09
                elif a.car == "tempest":
                    data[pos[:, 6] == 3, 7:10] = [1., .48, .012]
                    data[pos[:, 6] == 7, 7:10] = .41
                elif a.car == "nord":
                    data[pos[:, 6] == 7, 7:10] = 0.53
                    data[pos[:, 6] == 10, 7:10] = 0.422
            data[:, 10:] = pos[:, :2]
            skins[g] = data
        export(a.output / f"{a.car}-body.glb", skins, series)
    if a.only != "body":
        bake(a.work / "trim.npz", a.output, a.rays, a.resolution, a.car)
        export(a.output / f"{a.car}-trim.glb", np.load(a.work / "lit.npz"), series)


if __name__ == "__main__":
    main()
