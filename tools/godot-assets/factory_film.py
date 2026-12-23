"""Split authored graphics at their Blender object boundaries.

Run each *_series_*.py with --only body --out WORK/<prefix>, then
python factory_film.py WORK. Only changed material batches are exported.
Original GLBs, paint geometry, driver controls and colliders stay intact.
"""
import collections
import json
from pathlib import Path
import struct
import sys
import numpy as np

GAME = Path(__file__).resolve().parents[2] / "games/apex-grand-prix-godot"
CARS = dict(veloce="GT02", nord="NR03", tempest="TX04", kerbside="KT06",
            pinnacle="PV05", cinder="CN07", volt="VE08", stratos="SR09", gtr="GT10")


def layer(car, material, name):
    if name in ("A", "P", "E", "X", "APEX", "Grand Prix", "KERBSIDE TURBO"):
        return "Brand"
    if name in ("1", "White numeral", "Race number", "Competition numeral", "Racing number",
                "GT door plate", "Race plaque", "Race placard", "Number shield", "Number panel",
                "Number surround", "Door number 1", "Black race number ground"):
        return "Number"
    if name == "Printed competition band":
        return "Number" if material in ("Chalk", "Shadow") else "Side"
    if name in ("Diagonal door graphic", "Door film", "Swept graphic", "Sweep", "Sill graphic",
                "Triple sill graphic", "Touring side stripe"):
        return "Side"
    if name.startswith(("Roof bonnet white stripe", "Bonnet leading stripe")) or name in (
            "Twin enamel band", "Roof paint", "Wing stripe", "Le Mans centre band",
            "Roof band", "Nose flick", "Rear band", "Stripe lip", "Split ribbon", "Ribbon edge"):
        return "Top"
    # These are actual sections of the metal shell. Never leave a gap.
    if car == "tempest" and material == "Ivory" and name in ("Crowned roof", "Sculpted aluminium", "Pearl turn"):
        return "Metal"
    if car == "cinder" and material in ("Pearl", "Black") and name in (
            "Arched fastback roof", "Graphite centre stripe", "Ivory edging", "Returned deck"):
        return "Metal"
    if car == "volt" and material == "Pearl" and name == "Flash":
        return "Top"
    return "Base"


def batches(work, car):
    src = np.load(work / car / "body.npz")
    vertices = src["vertices"]
    offset = 0
    for group, name, count in src["parts"]:
        n = int(count)
        key = "Carbon" if group == "Shadow" else group
        yield CARS[car] + key, layer(car, group, name.split(".")[0]), vertices[offset:offset+n,:6]
        offset += n
    assert offset == len(vertices)


def aurora():
    # Touring S1 shipped with per-vertex part IDs rather than the kit format.
    raw = (GAME / "assets/cars/aurora-player.glb").read_bytes()
    size = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:20+size])

    def attr(key):
        a = doc["accessors"][key]
        b = doc["bufferViews"][a["bufferView"]]
        start = 28 + size + b.get("byteOffset", 0) + a.get("byteOffset", 0)
        dtype = {5123:"<u2", 5125:"<u4", 5126:"<f4"}[a["componentType"]]
        return np.frombuffer(raw, dtype, a["count"] * (3 if a["type"]=="VEC3" else 1), start)

    for node in doc["nodes"]:
        if node.get("name") not in ("batch_Shell_16", "batch_Shell_75"):
            continue
        p = doc["meshes"][node["mesh"]]["primitives"][0]
        data = p["attributes"]
        xyz = np.column_stack([attr(data[k]).reshape(-1,3) for k in ("POSITION","NORMAL")])
        ids = attr(data["_QA_PART"])
        ix = attr(p["indices"])
        assert (np.ptp(ids[ix].reshape(-1,3), axis=1)==0).all()
        for code in np.unique(ids):
            name = node["extras"]["qa_parts"][str(int(code))]["name"].split(".")[0]
            yield node["name"], layer("aurora", "", name), xyz[ix[ids[ix] == code]]


def write(car, source):
    groups = collections.defaultdict(lambda: collections.defaultdict(list))
    for group, role, points in source:
        groups[group][role].append(points)
    binary = bytearray()
    doc = dict(asset={"version":"2.0"}, scene=0, scenes=[{"nodes":[]}],
               nodes=[], meshes=[], accessors=[], bufferViews=[])

    def store(a, attr):
        index = len(doc["accessors"])
        a = np.ascontiguousarray(a, dtype="<u4" if attr == "indices" else "<f4")
        doc["bufferViews"].append(dict(buffer=0,byteOffset=len(binary),byteLength=a.nbytes))
        desc = dict(bufferView=index, count=len(a), componentType=5125 if a.ndim==1 else 5126,
                    type="SCALAR" if a.ndim==1 else "VEC3")
        if attr == "POSITION":
            desc.update(min=a.min(axis=0).tolist(), max=a.max(axis=0).tolist())
        doc["accessors"].append(desc)
        binary.extend(a.tobytes())
        return index

    for group, roles in groups.items():
        if set(roles)=={"Base"}:
            continue
        for role, parts in roles.items():
            vertices, ix = np.unique(np.concatenate(parts), axis=0, return_inverse=True)
            assert ix.size%3==0 and ix.size>0
            name = group + "__" + role
            attrs = {k: store(a, k) for k,a in [("POSITION",vertices[:,:3]), ("NORMAL",vertices[:,3:6])]}
            doc["meshes"].append(dict(name=name,primitives=[dict(attributes=attrs,indices=store(ix.ravel(),"indices"))]))
            i = len(doc["nodes"])
            doc["nodes"].append(dict(name=name,mesh=i))
            doc["scenes"][0]["nodes"].append(i)
    assert any(n["name"].endswith("__Number") for n in doc["nodes"])
    doc["buffers"] = [dict(byteLength=len(binary))]
    info = json.dumps(doc,separators=(",",":")).encode()
    info += b" " * (-len(info)%4)
    header = struct.pack("<4sIIII",b"glTF",2,28+len(info)+len(binary),len(info),0x4E4F534A)
    target = GAME / "assets/film" / (car + ".glb")
    target.parent.mkdir(exist_ok=True)
    target.write_bytes(header+info+struct.pack("<II",len(binary),0x004E4942)+binary)
    print(car,len(doc["nodes"]),len(binary))


if __name__ == "__main__":
    write("aurora",aurora())
    for name in CARS:
        write("apex-gt" if name=="gtr" else name, batches(Path(sys.argv[1]),name))
