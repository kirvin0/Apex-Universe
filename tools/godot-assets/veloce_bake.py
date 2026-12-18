"""Pack the 02–09 car draw groups with the existing daylight baker."""

from pathlib import Path
import argparse
import numpy as np
from aurora_trim_bake import bake, export


def pack_lite(work, output, rays, car, series):
    """The compact cockpit samples the incident light at the vertices only."""
    from aurora_trim_bake import read_parts, visibility, rtcore_scene, TriangleMesh
    groups, occluders, _, _ = read_parts(work / "lite.npz")
    scene = rtcore_scene.EmbreeScene()
    geometry = TriangleMesh(scene, occluders)
    skins = {}
    for key, triangles in groups.items():
        data = triangles.reshape(-1, 7)
        points, index = np.unique(data, axis=0, return_inverse=True)
        light = visibility(scene, points[:, :6], min(64, max(24,rays)), .00065)
        skins[key] = np.column_stack([data,light[index.reshape(-1)],np.zeros((len(data),2),"f")])
    export(output / f"{car}-lite.glb", skins, series)



def main():
    p = argparse.ArgumentParser()
    p.add_argument("work", type=Path)
    p.add_argument("output", type=Path)
    p.add_argument("--car", choices=["veloce", "nord", "tempest", "pinnacle", "kerbside", "cinder", "volt", "stratos", "apex-gt"], default="veloce")
    p.add_argument("--only", choices=["body", "cabin"])
    p.add_argument("--rays", type=int, default=88)
    p.add_argument("--resolution", type=int, default=2048)
    a = p.parse_args()
    series = {"veloce":"GT","nord":"RS","tempest":"TX","pinnacle":"PV","kerbside":"KT","cinder":"CN","volt":"VE","stratos":"SR","apex-gt":"GR"}[a.car]
    a.output.mkdir(exist_ok=True, parents=True)
    def pack_shell(section):
        src = np.load(a.work / f"{section}.npz")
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
                if a.car == "apex-gt":
                    for tag, value in ((3,[.96,1.,.017]),(7,.47),(8,1.),(10,.12)):
                        data[pos[:, 6] == tag, 7:10] = value
                elif a.car == "stratos":
                    for tag,value in ((3,[1., .49, .067]), (7,.55), (8,.995), (10,.15)):
                        data[pos[:, 6] == tag, 7:10] = value
                elif a.car == "volt":
                    for tag, value in ((3, [.01, .98, .83]), (7, .32), (8, .97), (10, .34), (4, .11)):
                        data[pos[:, 6] == tag, 7:10] = value
                elif a.car == "cinder":
                    data[pos[:, 6] == 3, 7:10] = [1., .18, .025]
                    data[pos[:, 6] == 7, 7:10] = .45
                    data[pos[:, 6] == 8, 7:10] = .97
                    data[pos[:, 6] == 10, 7:10] = .10
                elif a.car == "kerbside":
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
        export(a.output / f"{a.car}-{section}.glb", skins, series)

    if a.only != "cabin":
        pack_shell("body")
        if a.car in ("pinnacle","stratos","apex-gt") and a.only is None:
            pack_shell("grid")
            pack_lite(a.work,a.output,a.rays,a.car,series)
        if a.car in ("cinder","volt") and (a.work / "grid.npz").exists():
            pack_shell("grid")
    if a.only != "body":
        bake(a.work / "trim.npz", a.output, a.rays, a.resolution, a.car)
        export(a.output / f"{a.car}-trim.glb", np.load(a.work / "lit.npz"), series)


if __name__ == "__main__":
    main()
