"""MOTERRAIN Park whole-lap arrival landmarks, in metres; local -Z faces the track.

blender -b --python tools/godot-assets/apex_park_full_lap_arrival.py
The editable .blend has named parts. Each exported node is one opaque mesh.
"""
from pathlib import Path
import math
import sys

import bmesh
import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import apex_park_venue as kit
from apex_park_venue import beam, box, label, module, solid


ROOT = Path(__file__).resolve().parents[2]
BLEND = ROOT / "art/tracks/apex-park/apex-park-full-lap-arrival.blend"
EXPORT = ROOT / "games/apex-grand-prix-godot/assets/tracks/apex-park-full-lap-arrival.glb"

INK = "20262d"
SLATE = "46515b"
ALLOY = "788184"
CONCRETE = "a39b8f"
PEARL = "d9d4c8"
LIGHT = "f1ece2"
RED = "a42139"
SCARLET = "cc3648"
GLASS = "315260"
GLINT = "72959d"
OAK = "886853"


def prism(name, vertices, v, color):
    """Extrude a polygon; recalculate closed shell normals for either winding."""
    n = len(vertices)
    other = [(x+v[0], y+v[1], z+v[2]) for x, y, z in vertices]
    faces = [tuple(reversed(range(n))), tuple(range(n, 2*n))]
    faces += [(i, (i+1) % n, (i+1) % n+n, i+n) for i in range(n)]
    obj = solid(name, vertices+other, faces, color)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def facade_label(value, x, y, z, height, max_width, color=LIGHT):
    return label(value, x, y, z, height, max_width, color, rear=True)


def seam_roof(name, path, z0, z1, shell_color, fascia, ribs):
    # Exposed raised seams run down the actual section, not across the pitch.
    for i, ((x0, h0), (x1, h1)) in enumerate(zip(path, path[1:])):
        prism(name, [(x0,h0,z0), (x1,h1,z0), (x1,h1-.19,z0),
                     (x0,h0-.19,z0)], (0,0,z1-z0), shell_color)
        beam("Baked-enamel edge", (x0,h0-.11,z0-.018), (x1,h1-.11,z0-.018),
             .115, .052, fascia)
        for z in ribs:
            beam("Standing seam", (x0,h0+.026,z), (x1,h1+.026,z), .038,.052,ALLOY)


def pane(x, y, z, w, h, variation):
    tones = (("456971","719199"), ("375d68","63848e"),
             ("486972","79959b"), ("496d77","6d929a"))
    bottom, top = tones[variation % len(tones)]
    box("Opaque coated glazing", (x,y,z), (w,h,.09), bottom)
    # A single broad oblique reflection leaves the lower pane darker and
    # follows across neighbouring panels, unlike uniform bright stripes.
    a = .05 * math.sin(variation + .32)
    top_z = z-.049
    p = [(x-w/2+.001,y+h*.08+a,top_z),(x+w/2-.001,y+h*.21+a,top_z),
         (x+w/2-.001,y+h/2-.004,top_z),(x-w/2+.001,y+h/2-.004,top_z)]
    solid("Sky reflection in upper coating", p, [(3,2,1,0)], top)
    box("Glazing sill", (x,y-h*.51,z-.032), (w+.039,.064,.26), ALLOY)


def media_center():
    module("ArenaMediaCenter")
    box("Terrace slab", (0,.145,.12),(12.48,.29,7.58),CONCRETE,.075)
    box("Ground floor structure", (-.66,1.58,.4),(10.42,2.60,5.88),SLATE,.085)
    box("Glazed commentary deck structure", (-1.09,4.12,.15),(9.08,2.63,5.49),INK,.07)
    box("Cantilevered deck ring", (-1.09,2.98,-.10),(9.75,.39,6.18),PEARL,.067)
    box("Cantilever dark underside", (-1.09,2.76,-.10),(9.45,.09,5.95),INK)
    for x in (-5.09, -2.95, -.81, 1.33):
        beam("Exposed triangular deck tie", (x,2.06,-2.61), (x,2.73,-3.13),
             .13,.135,ALLOY)
    for i in range(7):
        x = -4.93+1.25*i
        pane(x,4.10,-2.624,1.186,1.72,i)
    for i in range(8):
        box("Glazing mullion", (-5.555+1.25*i,4.1,-2.69),(.076,1.89,.16),INK)
    box("Glazing head", (-1.18,5.024,-2.67),(8.83,.116,.22),ALLOY)
    box("Glazing transom", (-1.18,4.52,-2.69),(8.84,.041,.105),ALLOY)
    for i in range(5):
        z = -1.99+1.076*i
        box("Side gallery glazing",(-5.65,4.11,z),(.11,1.73,1.005),
            (GLASS,GLINT,"557684")[i%3])
        box("Side gallery mullion",(-5.716,4.14,z+.54),(.16,1.93,.06),INK)
    for z in (-1.85,-.38,1.09,2.56):
        box("Fins to north wall",(-5.92,1.56,z),(.3,2.4,.15),PEARL,.02)
    for i in range(4):
        x = -4.9+1.1*i
        pane(x,1.40,-2.58,1.016,1.72,i)
        box("Lower lobby jamb",(x+.55,1.40,-2.67),(.066,1.84,.15),INK)
    box("Lobby sliding door reveal",(.52,1.37,-2.57),(2.38,2.17,.23),INK,.06)
    for x in (-.03,1.08):
        pane(x,1.39,-2.709,1.02,1.94,1)
        box("Door pull",(x+.31,1.12,-2.79),(.067,.37,.075),LIGHT,.013)
    box("Lobby threshold",(.52,.306,-2.87),(2.6,.062,.61),ALLOY)
    box("Enclosed stair core",(4.15,3.54,.50),(2.55,6.52,5.35),SLATE,.055)
    box("Shadow gap at stair tower",(3.058,4.73,-2.25),(.32,3.96,.21),INK)
    box("Media red aluminum spine",(4.14,3.62,-2.26),(1.59,6.42,.25),RED,.056)
    box("Raised face of spine",(4.15,4.84,-2.405),(1.36,3.80,.064),SCARLET,.027)
    box("Stair tower cap",(4.11,6.9,.45),(2.66,.19,5.43),INK,.04)
    for y in (1.13,1.43,1.73):
        box("Stair smoke outlet",(4.15,y,-2.407),(1.07,.062,.033),INK)
    for i, char in enumerate("MOTERRAIN"):
        facade_label(char,4.15,6.08-i*.29,-2.448,.30,1.02)
    box("Observation canopy underside",(-1.10,5.49,-.315),(10.13,.14,6.65),INK)
    seam_roof("Tapered cantilever roof", [(-6.43,5.86),(2.94,5.66)],
              -3.72,3.04,PEARL,INK,[-3.4,-2.55,-1.7,-.85,0,.85,1.7,2.55])
    for x in (-5.66,-3.65,-1.64,.37,2.38):
        beam("Exposed underside stiffener",(x,5.41,-.65),(x,5.54,-3.59),
             .11,.15,ALLOY)
    box("Commentary level enamel fascia",(-1.14,5.25,-2.746),(7.94,.37,.088),INK,.021)
    facade_label("MOTERRAIN   /   MEDIA CENTER",-1.13,5.25,-2.797,.34,6.8)
    box("Lobby wayfinding panel",(1.85,1.72,-2.64),(.59,.60,.09),RED,.03)
    facade_label("01",1.85,1.72,-2.697,.40,.48)


def service_pavilion():
    module("FinishServicePavilion")
    box("Board-formed concrete plinth",(0,.14,.03),(12.65,.28,7.76),CONCRETE,.085)
    box("Service core",(1.15,1.63,.65),(9.90,2.73,5.38),SLATE,.071)
    box("Left office backing",(-4.75,1.66,.43),(2.22,2.84,5.62),INK,.044)
    box("Deep open overhang",(0,3.09,-1.72),(12.13,.15,3.90),OAK,.05)
    # Segmented off-centre folded wing profile, unlike the taller Media Center.
    path = [(-6.43,3.32),(-3.24,4.06),(1.25,4.68),(6.43,3.73)]
    seam_roof("Folded standing-seam roof", path, -3.72,3.85,
              "626b70",PEARL,[-3.19,-2.32,-1.45,-.58,.29,1.16,2.03,2.90])
    # Off-white front webs conceal the back wall but retain deep open eaves.
    for (x0,y0),(x1,y1) in zip(path,path[1:]):
        if x1 < -3.3:
            continue
        prism("Weathered canopy fascia",[(x0,y0-.22,-2.05),(x1,y1-.22,-2.05),
                                        (x1,3.08,-2.05),(x0,3.08,-2.05)],
              (0,0,.10),PEARL)
    for x in (-5.93,-3.47, -.08,3.24,5.94):
        box("Concealed footing",(x,.322,-2.965),(.48,.098,.48),ALLOY,.03)
        beam("Setback canopy support",(x,.33,-2.965),(x+.07,3.14,-2.67),
             .21,.19,INK)
        beam("Visible steel roof rafter",(x,3.047,-3.59),(x,3.086,-1.03),
             .13,.12,INK)
    for index,x in enumerate((-1.87,1.53,4.60)):
        w = (2.91,2.95,2.35)[index]
        box("Glazed service bay recess",(x,1.51,-2.08),(w+.19,2.42,.27),INK,.04)
        box("Service shutter deep in frame",(x,1.49,-2.239),(w,2.16,.071),"566169")
        for slat in range(11):
            y=.515+.194*slat
            box("Folded shutter slat",(x,y,-2.288),(w,.024,.062),
                "414b50" if slat%2==0 else "737b7c")
        box("Shutter black rubber toe", (x,.398,-2.302),(w,.092,.066),INK)
        box("Shutter threshold",(x,.295,-2.49),(w+.19,.056,.61),ALLOY)
        for side in (-1,1):
            box("Slotted shutter guide",(x+side*(w*.5+.047),1.53,-2.29),
                (.087,2.47,.139),ALLOY)
        box("Number plate",(x,2.874,-2.30),(.72,.30,.10),RED,.022)
        facade_label(str(7+index).zfill(2),x,2.873,-2.36,.266,.61)
    for i in range(7):
        box("Office vertical timber louver",(-5.70+(i%2)*.015,1.8,-1.61+.28*i),
            (.14,2.42,.074),OAK,.012)
    for i in range(3):
        pane(-5.38+.595*i,1.66,-2.45,.543,1.72,i)
    box("Front office kick plate",(-4.80,.59,-2.52),(1.91,.37,.114),INK)
    box("Office glazed transom",(-4.79,2.50,-2.53),(1.9,.057,.137),ALLOY)
    box("Track service branding",(.64,3.49,-2.125),(6.13,.49,.088),INK,.026)
    facade_label("TRACK   SERVICES",.55,3.49,-2.178,.49,5.13)
    for i in range(3):
        box("Scarlet wayfinding slash",(2.87+.158*i,3.48,-2.18),(.062,.21,.03),SCARLET)
    for x in (-3.81,5.90):
        box("Protected utility lamp body",(x,2.51,-2.66),(.18,.26,.23),INK,.034)
        box("Protected utility lamp face",(x,2.49,-2.787),(.116,.17,.029),
            "d4b68f",.017)
        box("Wall safety rail",(x,.67,-2.64),(.92,.10,.26),ALLOY,.022)
    box("Rear utility vestibule",(-.95,1.1,3.48),(2.30,1.62,.73),INK,.055)
    for i in range(5):
        box("Rear utility vent",(-.95,1.06+i*.098,3.861),(1.61,.046,.039),ALLOY)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit.paint = bpy.data.materials.new("MOTERRAIN Park / architectural vertex finishes")
    kit.paint.use_nodes = True
    b = kit.paint.node_tree.nodes.get("Principled BSDF")
    b.inputs["Roughness"].default_value = .73
    color = kit.paint.node_tree.nodes.new("ShaderNodeVertexColor")
    color.layer_name = "Finish"
    kit.paint.node_tree.links.new(color.outputs["Color"],b.inputs["Base Color"])
    font_file = Path("C:/Windows/Fonts/arialbd.ttf")
    kit.font = bpy.data.fonts.load(str(font_file)) if font_file.exists() else bpy.data.fonts.get("Bfont")
    media_center()
    service_pavilion()
    bpy.context.scene.unit_settings.system = "METRIC"
    bpy.context.scene.unit_settings.length_unit = "METERS"
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND),compress=True)
    for collection in bpy.context.scene.collection.children:
        objects = list(collection.objects)
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        bpy.ops.object.join()
        ob = bpy.context.object
        ob.name = collection.name
        bpy.context.scene.cursor.location = (0,0,0)
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
        geo = ob.data
        geo.calc_loop_triangles()
        print(collection.name, len(geo.loop_triangles), "triangles", flush=True)
    bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",
                              export_yup=True,export_vertex_color="ACTIVE")


if __name__ == "__main__":
    main()
