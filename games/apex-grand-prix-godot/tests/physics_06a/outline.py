"""Static overlay of the contact hull and shipped GLB vertices, no import or render."""
import os
os.environ["OPENBLAS_NUM_THREADS"] = "1"
import json
import struct
import subprocess as sp
from run import BASE, PREFIX, ROOT, LAB, PROJECT, save
import numpy as np


def mesh(key):
    blob = sp.check_output(["git", "cat-file", "blob", f"{BASE}:{PREFIX}assets/cars/{key}-race.glb"], cwd=ROOT)
    size = struct.unpack_from("<I", blob, 12)[0]
    doc = json.loads(blob[20:20+size])
    groups = []
    wheels = {}
    def read(i, parent, body=False):
        n = doc["nodes"][i]
        name = n.get("name", "")
        if "mirror" in name.lower() or "wing" in name.lower():
            return
        if "matrix" in n:
            m = np.array(n["matrix"]).reshape(4,4).T
        else:
            x,y,z,w = n.get("rotation", [0,0,0,1])
            m = np.eye(4)
            m[:3,:3] = np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],
                                 [2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],
                                 [2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])*n.get("scale", [1,1,1])
            m[:3,3] = n.get("translation", [0,0,0])
        m = parent @ m
        if name in ("wheel_fl","wheel_rl"):
            wheels[name] = m[:3,3]
        body = body or name == "Shell"
        if body and "mesh" in n:
            for sub in doc["meshes"][n["mesh"]]["primitives"]:
                a = doc["accessors"][sub["attributes"]["POSITION"]]
                b = doc["bufferViews"][a["bufferView"]]
                assert a["componentType"] == 5126 and a["type"]=="VEC3"
                points = np.ndarray((a["count"],3),dtype="<f4",buffer=blob,
                                    offset=size+28+b.get("byteOffset",0)+a.get("byteOffset",0),
                                    strides=(b.get("byteStride",12),4))
                groups.append(points @ m[:3,:3].T + m[:3,3])
        for child in n.get("children", []):
            read(child,m,body)
    for i in doc["scenes"][doc["scene"]]["nodes"]:
        read(i, np.eye(4))
    return np.concatenate(groups), wheels


def report():
    rows = json.loads((PROJECT/"data/catalog.json").read_text("utf-8"))["cars"]
    axles = json.loads((PROJECT/"data/blackstone_axles.json").read_text("utf-8"))
    hulls = PROJECT/"scripts/driving/physics/shell.gd"
    defs = json.loads(hulls.read_text("utf-8").split("HULLS := ",1)[1].split("\nvar ",1)[0])
    svg = ['<svg xmlns="http://www.w3.org/2000/svg" width="1040" height="2540" viewBox="0 0 1040 2540"><rect width="100%" height="100%" fill="#111922"/>']
    for i,row in enumerate(rows):
        key = row["id"]
        pts,wh = mesh(key)
        b = row["body"]
        f,r = wh["wheel_fl"],wh["wheel_rl"]
        delta = max(abs(f[1]-b["wheelR"]),abs(f[2]-r[2]-row["phys"]["wb"]),
                    abs(f[0]*2-axles[key]["front"]["track"]),abs(r[0]*2-axles[key]["rear"]["track"]))
        x,y,z = pts.T
        mask = (abs(x)<b["W"]*.51)&(abs(z)<b["L"]*.51)
        height = np.quantile(y[mask],.999)
        roof = mask&(y>height*.87)
        print(key, "axle_mm",round(delta*1000,3),"edges",np.round([z[mask].min(),z[mask].max(),abs(x[mask]).max(),y[mask].min(),height,z[roof].min(),z[roof].max(),abs(x[roof]).max()],3))
        if key not in defs:
            continue
        rear,front,w,h,top_back,top_front,rw,ch = defs[key]
        for j,axis in enumerate((x,y)):
            svg.append(f'<g transform="translate({265+j*519},{130+i*252+(75 if j else 0)})"><text x="-250" y="{-187 if j else -112}" fill="white">{key} · {"side" if j else "plan"}</text>')
            # Downsample the measured cloud on a 2 cm lattice.
            ps=set(zip(np.rint(z*50).astype(int),np.rint(-axis*50).astype(int)))
            svg.append('<path stroke="#71bee6" stroke-width="1.25" d="'+"".join(f'M{u*2} {v*2}h1' for u,v in sorted(ps))+'"/>')
            contour = ([(-rear,.10),(front,.10),(front,h*.48),(top_front,h),(top_back,h),(-rear,h*.48)]
                       if j else [(-rear,-w+ch),(-rear+ch,-w),(front-ch,-w),(front,-w+ch),(front,w-ch),(front-ch,w),(-rear+ch,w),(-rear,w-ch)])
            svg.append('<polygon fill="none" stroke="#ffbc41" stroke-width="2" points="'+" ".join(f"{u*100},{-v*100}" for u,v in contour)+'"/>')
            for vec in (f,r):
                if j:svg.append(f'<circle cx="{vec[2]*100}" cy="{-vec[1]*100}" r="{100*b["wheelR"]}" fill="none" stroke="#bee685"/>')
            svg.append("</g>")
    if defs:
        save(LAB / "hulls.svg", ("".join(svg)+"</svg>").encode("utf-8"))

if __name__=="__main__":
    report()
