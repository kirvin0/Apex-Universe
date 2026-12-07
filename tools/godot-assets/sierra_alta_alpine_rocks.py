"""Generate Sierra Alta's rock library. Run with blender -b -t 2 -P this_file."""
import math
import random
from pathlib import Path

import bpy
from mathutils import Vector

REPO = Path(__file__).resolve().parents[2]
ART = REPO / "art/tracks/sierra-alta/sierra-alta-alpine-rocks.blend"
EXPORT = REPO / "games/apex-grand-prix-godot/assets/tracks/sierra-alta-alpine-rocks.glb"
ART.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)

material = bpy.data.materials.new("Alpine rock / linear pigment")
material.diffuse_color = (.23, .216, .195, 1)
material.use_nodes = True
nodes = material.node_tree.nodes
bsdf = nodes.get("Principled BSDF")
bsdf.inputs["Roughness"].default_value = .88
color = nodes.new("ShaderNodeVertexColor")
color.layer_name = "Pigment"
material.node_tree.links.new(color.outputs["Color"], bsdf.inputs["Base Color"])

SLATE = (.210, .204, .189)
SHALE = (.198, .177, .152)
GRANITE = (.278, .270, .247)
GN = (.193, .195, .188)
LICHEN = (.245, .248, .177)
SNOW = (.734, .802, .855)


def mix(a, b, t):
    return tuple(x * (1 - t) + y * t for x, y in zip(a, b))


class Rock:
    def __init__(self, seed):
        self.rand = random.Random(seed)
        self.v = []
        self.f = []
        self.p = []

    def facet(self, indices, tint, grain=.12, split=False):
        if split and len(indices) == 4:
            f = self.rand.choice(((0, 1, 2, 0, 2, 3), (0, 1, 3, 1, 2, 3)))
            for i in (0, 3):
                self.facet(tuple(indices[f[j]] for j in range(i, i + 3)), tint, grain * .56)
            return
        exposure = 1 + self.rand.uniform(-grain, grain)
        self.f.append(indices)
        self.p.append(tuple(max(0, min(1, k * exposure)) for k in tint))

    def shard(self, pos, size, base, layers, n=8, yaw=0, slant=.09, rake=.10, snow=0.0, lichen=.10):
        """Draw angular, skewed bedding rings; the last ring is the roof shoulder."""
        ox, oy, oz = pos
        w, d, h = size
        c, s = math.cos(yaw), math.sin(yaw)
        r = self.rand
        samples = []
        for i in range(n):
            angle = 2 * math.pi * (i + r.uniform(-.24, .24)) / n
            radius = r.uniform(.81, 1.095)
            samples.append((math.cos(angle) * radius, math.sin(angle) * radius))
        rings = []
        ring_colors = []
        for i, (height, footprint, pigment) in enumerate(layers):
            rings.append([])
            ring_colors.append(pigment)
            for face_index,(x, y) in enumerate(samples):
                zz_phase = face_index*1.24 + yaw
                # Bedding remains coherent across the form, but fractures off at the crown.
                jitter = (r.uniform(-.065, .065) - .042 * math.sin(zz_phase + i*.79)) if i else 0
                taper = footprint * (1 + jitter)
                dx = w * ((x * taper * .5) + rake * height)
                dy = d * ((y * taper * .5) - .055 * height)
                zz = (height + slant*x + .051*y + r.uniform(-.026, .026)) * h
                rings[-1].append(len(self.v))
                self.v.append((ox + dx * c - dy * s, oy + dx * s + dy * c, oz + zz))
        self.facet(tuple(reversed(rings[0])), mix(base, (.08, .074, .059), .35))
        for k, (lower, upper) in enumerate(zip(rings, rings[1:])):
            pigment = ring_colors[k + 1]
            for i in range(n):
                j = (i + 1) % n
                normal_exposure = samples[i][1]
                dirt = max(.0, .13 * (1 - k / len(rings)) + r.uniform(-.05, .06))
                tint = mix(base, (.09, .078, .063), dirt)
                if pigment < 0:
                    tint = mix(tint, (.072, .077, .081), -pigment * 1.05)
                else:
                    tint = mix(tint, (.378, .365, .319), pigment)
                if k > 1 and r.random() < lichen:
                    tint = mix(tint, LICHEN, r.uniform(.22, .45))
                # Leave bare dark rock in exposed slots rather than encasing the asset in white.
                if snow and k >= len(rings) - 3 and normal_exposure <= snow * .65 and r.random() < snow * .64:
                    tint = mix(tint, SNOW, .58 if k == len(rings) - 3 else .89)
                t = (lower[i], lower[j], upper[j], upper[i])
                self.facet(t, tint, split=(abs(pigment) < .34 and r.random() < .61))
        crown = rings[-1]
        top_p = sum((Vector(self.v[i]) for i in crown), Vector()) / n
        top_p.z += h * r.uniform(.045, .12)
        top_p.x += w * r.uniform(-.13, .13)
        top_p.y += d * r.uniform(-.11, .11)
        tip = len(self.v)
        self.v.append(tuple(top_p))
        for i in range(n):
            tint = mix(base, GRANITE, r.uniform(.1, .40))
            if snow and r.random() < snow:
                tint = mix(tint, SNOW, r.uniform(.78, .97))
            elif lichen > .1 and r.random() < lichen:
                tint = mix(tint, LICHEN, .35)
            self.facet((crown[i], crown[(i + 1) % n], tip), tint, grain=.15)

    def mesh(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.v, [], self.f)
        mesh.update()
        mesh.materials.append(material)
        colors = mesh.color_attributes.new(name="Pigment", type="FLOAT_COLOR", domain="CORNER")
        for face, rgb in zip(mesh.polygons, self.p):
            for i in face.loop_indices:
                # Stable mottling by local position; always subtle against the bedding palette.
                x, y, z = mesh.vertices[mesh.loops[i].vertex_index].co
                v = 1 + .037 * math.sin(4.1 * x + 7.7 * y + 3.2 * z)
                colors.data[i].color = (*(min(1.0, k * v) for k in rgb), 1)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj


# height fraction, ring footprint scale, and sediment contrast
CUT = [(-.16, 1.02, 0), (.04, 1.02, .10), (.21, 1.00, .29), (.26, 1.043, -.37),
       (.33, 1.028, .05), (.45, .96, .07), (.50, .98, -.29), (.61, .93, .12),
       (.64, .95, .34), (.71, .91, -.29), (.85, .79, .13)]
TALUS = [(-.16, .86, 0), (.16, 1.06, -.03), (.40, .97, .04), (.58, .98, .15),
         (.67, .85, -.25), (.90, .66, .05)]
SHELF = [(-.19, .79, 0), (.09, .91, .04), (.28, .96, -.31), (.38, 1.055, .33),
         (.55, 1.026, .18), (.60, 1.073, -.51), (.69, 1.025, .24), (.83, .91, .05)]
NEEDLE = [(-.10, 1.02, 0), (.14, .99, -.12), (.30, .84, .09), (.36, .86, -.31),
          (.52, .69, .05), (.59, .66, -.28), (.76, .52, .18), (.88, .33, .09)]
SNOWCAP = [(-.16, .92, 0), (.06, 1.0, -.10), (.33, .98, .09), (.42, 1.01, -.39),
           (.58, .95, .05), (.71, .855, .15), (.84, .80, .16)]
SCREE = [(-.11, .82, 0), (.18, 1, .04), (.52, .94, -.05), (.84, .61, .16)]

rocks = []
r = Rock(27143)
r.shard((-.33, -.55, 0), (7.9, 4.65, 3.8), SLATE, CUT, n=10, yaw=.06, slant=.11, rake=-.08)
r.shard((2.44, .48, 0), (3.4, 2.98, 2.66), SHALE, CUT, n=8, yaw=-.19, slant=.09, rake=-.08, lichen=.16)
r.shard((-1.87, 1.14, 0), (3.65, 2.74, 1.14), GN, TALUS, yaw=.32, slant=.13)
rocks.append(r.mesh("RoadCutSlate"))

r = Rock(1937)
r.shard((0, 0, 0), (3.42, 2.78, 2.05), GRANITE, TALUS, yaw=.34, slant=-.10, rake=.045, lichen=.22)
r.shard((.91, .86, -.05), (1.34, 1.22, .74), SLATE, SCREE, n=7, yaw=-.62, rake=-.06)
rocks.append(r.mesh("TalusBoulder"))

r = Rock(70911)
r.shard((0, -.22, 0), (10.45, 4.4, 2.32), SHALE, SHELF, n=12, yaw=.06, slant=.12, rake=.025, lichen=.15)
r.shard((-.19, -.72, .94), (7.88, 3.24, 1.31), SLATE, SHELF, n=9, yaw=-.065, slant=.21, rake=.03)
r.shard((3.11, .62, -.08), (4.11, 2.57, 1.21), GRANITE, SCREE, yaw=.14, slant=.09)
rocks.append(r.mesh("LongShelf"))

r = Rock(10297)
r.shard((-1.18, -.26, 0), (3.31, 4.06, 7.68), GN, NEEDLE, n=8, yaw=-.29, slant=.062, rake=-.12)
r.shard((1.57, -.52, 0), (3.55, 3.66, 6.05), SLATE, NEEDLE, n=8, yaw=.22, slant=.091, rake=.07)
r.shard((.68, 1.00, .03), (2.12, 2.34, 3.27), SHALE, NEEDLE, n=7, yaw=.45, slant=.05, rake=.07)
r.shard((-1.9, 1.1, 0), (2.21, 1.96, 1.78), SLATE, TALUS, n=7, yaw=-.4, slant=.10)
rocks.append(r.mesh("AlpineNeedles"))

r = Rock(33042)
r.shard((-.68, -.42, 0), (6.25, 4.56, 4.24), SLATE, SNOWCAP, n=10, yaw=-.21, slant=.11, rake=-.08, snow=.91)
r.shard((2.32, .42, -.08), (2.71, 3.86, 2.62), GN, SNOWCAP, n=8, yaw=.32, slant=.055, snow=.83)
r.shard((-.91, 1.35, -.15), (3.77, 2.63, 1.37), SLATE, TALUS, n=7, yaw=.26, snow=.58)
rocks.append(r.mesh("SnowCrown"))

r = Rock(8779)
for i in range(16):
    theta = i * 2.39996
    spread = math.sqrt(i / 16)
    x = 2.17 * spread * math.cos(theta)
    y = 1.41 * spread * math.sin(theta)
    size = ((1.88, 1.68, 1.45), (1.69, 1.44, 1.03), (1.55, .91, .88))[i] if i < 3 else (
        r.rand.uniform(.42, 1.16), r.rand.uniform(.31, .76), r.rand.uniform(.25, .65))
    r.shard((x, y, -.12 * spread), size, (SLATE, SHALE, GN, GRANITE)[i % 4],
            SCREE, n=6 if i > 2 else 8, yaw=theta, slant=.14, lichen=.18)
rocks.append(r.mesh("ScreeCluster"))

# glTF standalone models share a ground-level origin; source .blend has an editing lineup.
for obj in rocks:
    obj.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(EXPORT), export_format="GLB", use_selection=True,
                          export_texcoords=False, export_normals=True, export_materials="EXPORT")
for obj, (x, y) in zip(rocks, ((-10, 0), (0, 0), (10, 0), (-10, -10), (0, -10), (10, -10))):
    obj.location = (x, y, 0)
    obj.data.calc_loop_triangles()
    print(f"ALPINE {obj.name} triangles={len(obj.data.loop_triangles)} size={tuple(round(k, 3) for k in obj.dimensions)}")
bpy.context.view_layer.objects.active = rocks[0]
bpy.ops.wm.save_as_mainfile(filepath=str(ART))
