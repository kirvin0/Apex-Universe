"""Six separately authored track-facing buildings for APEX Park's start.

blender -b --python tools/godot-assets/apex_park_start_buildings.py
Editable per-part .blend; one vertex-painted surface per exported building.
Local -Z faces the track, -X faces cars arriving at the start.
"""
from pathlib import Path
import math
import sys
import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import apex_park_venue as kit
from apex_park_venue import box, beam, solid, label, module, chevron

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "art/tracks/apex-park/apex-park-start-buildings.blend"
EXPORT = ROOT / "games/apex-grand-prix-godot/assets/tracks/apex-park-start-buildings.glb"
INK, RED, STEEL = "253340", "BC273D", "717F85"
WOOD, STONE, IVORY = "78604B", "6B6D64", "ECE9D8"


def profile(name, shape, lo, hi, color):
    """Extrude a closed cross-section along Z for roof, wall or flashing."""
    n = len(shape)
    area = sum(x*shape[(i+1)%n][1]-y*shape[(i+1)%n][0] for i,(x,y) in enumerate(shape))
    if area < 0: shape = list(reversed(shape))
    vertices = [(x,y,z) for z in (lo,hi) for x,y in shape]
    faces = [tuple(reversed(range(n))),tuple(range(n,2*n))]
    faces += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    return solid(name,vertices,faces,color)


def roof(name, points, lo, hi, thickness, color):
    shape = points + [(x,y-thickness) for x,y in reversed(points)]
    return profile(name,shape,lo,hi,color)


def foundation(width, depth, plinth):
    box("Buried frost foundation",(0,-.17,0),(width,.75,depth),plinth,.065)
    box("Capped concrete floor slab",(0,.27,0),(width-.07,.24,depth-.08),"94938A",.03)
    for j in range(10):
        x=(j-4.5)*(width-.14)/10
        box("Split concrete relief on road edge",(x,.108,-depth*.501),(width/10-.031,.206,.038),
            ("76786F","808179","6C726B")[j%3],.005)


def glass(name,x,y,z,w,h,col=0):
    # Opaque glazing backed by actual interior geometry. Broken sheen is
    # baked onto the panes instead of rendering another camera or alpha pass.
    tones = ("476675","365563","526C78")
    box(name+" sealed insulated pane",(x,y,z),(w,h,.061),tones[col%3],.011)
    xx=w*.5; yy=h*.5
    solid(name+" diagonal reflection",
        [(x-xx+.05,y+yy*.08,z-.032),(x+xx-.052,y+yy*.60,z-.032),
         (x+xx-.052,y+yy*.37,z-.032),(x-xx+.05,y-yy*.14,z-.032)],
        [(0,1,2,3)],("587682","4C6C7A","63818A")[col%3])
    box(name+" shade band",(x,y+yy*.82,z-.035),(w*.95,h*.13,.018),"324950")
    box(name+" warm interior bar",(x,y-yy*.72,z-.038),(w*.72,.053,.015),"A29478")
    for a in (-1,1):
        box(name+" jamb",(x+a*xx,y,z-.076),(.067,h+.08,.11),INK,.01)
        box(name+" frame rail",(x,y+a*yy,z-.08),(w+.06,.065,.11),STEEL,.01)


def door(name,x,z,w=1.19):
    box(name+" recess",(x,1.57,z+.02),(w+.19,2.52,.24),INK,.028)
    box(name+" door slab",(x,1.52,z-.103),(w,2.32,.08),"414D53",.018)
    glass(name+" upper light",x,1.98,z-.165,w-.27,.93,1)
    box(name+" aluminium kick plate",(x,.57,z-.163),(w-.12,.20,.024),"78877C",.02)
    beam(name+" pull bar",(x+w*.31,1.25,z-.24),(x+w*.31,1.65,z-.24),.036,.035,STEEL)
    box(name+" weather sill",(x,.32,z-.25),(w+.12,.057,.52),"B5B0A3",.01)


def sign(number,title,z,x,y,width):
    box(title+" fascia",(x,y,z),(width,.64,.15),INK,.067)
    box(title+" racing pinstripe",(x,y-.302,z-.08),(width-.16,.047,.021),RED,.006)
    box(title+" number tile",(x+width*.395,y,z-.09),(.67,.46,.046),RED,.023)
    label(number,x+width*.395,y-.024,z-.126,.31,.52,IVORY,rear=True)
    label(title,x-width*.092,y-.023,z-.086,.28,width-1.10,IVORY,rear=True)


def race_services():
    module("StartRaceServices")
    foundation(7.68,6.20,STONE)
    # A track-facing asymmetric gable and an overhanging entry porch.
    roof("Standing-seam asymmetric main roof",[(-4.02,3.54),(-.86,5.78),(3.82,3.78)],-3.54,3.37,.23,"394A51")
    profile("Gable infill",[(-3.52,2.96),(3.42,2.96),(3.42,3.75),(-.86,5.47),(-3.52,3.58)],
            -2.44,-2.27,"7B6651")
    for z in (-3.38,-2.81,-2.20,-1.59,-.98,-.37,.24,.85,1.46,2.07,2.68,3.27):
        beam("Left sheet standing seam",(-4.00,3.56,z),(-.86,5.806,z),.052,.049,"59656B")
        beam("Right sheet standing seam",(-.86,5.806,z),(3.78,3.811,z),.052,.049,"59656B")
    beam("Shadow cap at ridge",(-.86,5.81,-3.52),(-.86,5.81,3.35),.107,.11,"263740")
    for z in (-3.50,3.36):
        beam("Wide terracotta gable bar",(-4.01,3.54,z),(-.86,5.76,z),.14,.18,RED)
        beam("Gable fascia descending",(-.86,5.76,z),(3.83,3.78,z),.14,.19,"667773")
    for x in (-3.47,3.43):
        box("End wall keel",(x,1.98,.18),(.22,3.20,5.10),"4B5355",.035)
        for k in range(14):
            z=-2.30+.367*k
            box("Individual timber rainscreen batten",(x+(.132 if x>0 else -.132),1.90,z),(.080,2.82,.238),("866B52","78614B","927354","695947")[k%4],.012)
    box("Enclosed back and mechanical core",(0,1.98,2.73),(6.86,3.20,.24),"565E58",.047)
    box("Half-height stone facing",(0,.65,-2.39),(6.91,.54,.24),"706F62",.039)
    for i,x in enumerate((-2.62,-1.21,.20)):
        glass("Reception bay %d"%i,x,1.92,-2.50,1.28,1.90,i)
    door("Entry",2.32,-2.48,1.45)
    sign("01","RACE SERVICES",-2.64,.01,3.25,6.89)
    for x in (-3.49,3.43):
        box("Porch black support",(x,1.94,-3.06),(.17,3.16,.19),INK,.022)
    box("Recessed timber soffit",(.0,3.26,-2.91),(7.13,.14,.72),"8D765B",.03)
    for x in (-2.62,-1.54,-.48,.58,1.64,2.72):
        box("Warm protected lamp",(x,3.158,-2.98),(.42,.103,.119),"DBBA8B",.027)
    box("Side-window upper bar",(-3.69,2.57,-1.05),(.083,.16,2.1),STEEL,.02)
    box("Approach-side window",(-3.64,2.01,-1.05),(.08,.99,1.98),"597584",.01)
    box("Approach-side marker",(-3.74,2.84,-1.04),(.16,.33,1.57),RED,.029)
    box("Entry access ramp",(2.3,.07,-3.34),(1.72,.24,.76),"938F81",.035)


def timing_annex():
    module("StartTimingAnnex")
    foundation(6.88,6.04,"777D76")
    box("Dark technical volume",(0,1.75,.72),(6.55,2.76,4.35),"455650",.10)
    box("Low roof slab",(-.50,3.50,-.18),(6.51,.34,6.28),"3C4B4D",.09)
    box("Raised timing equipment volume",(1.03,3.87,.37),(3.31,1.33,4.30),"59635C",.06)
    box("Raised offset roof",(1.12,4.57,.14),(3.91,.26,4.99),"35474A",.09)
    box("Continuous red roof joint",(1.1,4.56,-2.34),(3.92,.17,.086),RED,.027)
    for x in (.12,.93,1.76,2.55):
        glass("Timing clerestory",x,3.91,-1.85,.70,.70,2)
    box("Shutter wall infill",(-1.7,1.65,-1.50),(2.80,2.63,.18),"60665A",.04)
    box("Service shutter recessed leaf",(-1.63,1.63,-1.606),(2.33,2.35,.105),"535C55",.03)
    for i in range(11):
        box("Rolled aluminium seam",(-1.63,.56+.187*i,-1.666),(2.26,.027,.014),"77827B",.007)
    for i,x in enumerate((.76,2.14)):
        glass("Operations booth",x,1.72,-1.76,1.25,1.82,i+1)
    for x in (-3.03,3.03):
        box("Rock-lined end jamb",(x,1.79,-1.58),(.38,2.66,.47),"7B8074",.047)
    sign("02","TRACK OPERATIONS",-2.55,0,2.99,5.92)
    for x in (-2.58,2.60):
        box("Safety impact bollard",(x,.55,-2.77),(.14,.80,.14),"C49A59",.021)


def paddock_club():
    module("StartPaddockClub")
    foundation(8.13,7.36,"777369")
    # Open side deck, broad sloping canopy and a glazed corner at track side.
    roof("Low forward canopy", [(-4.26,3.96),(3.87,4.62)],-4.02,2.82,.33,"39474E")
    roof("Raised strip over lobby", [(-2.78,4.37),(2.84,5.12)],.43,3.62,.26,"5A6568")
    box("Timber lobby rear",(0,1.98,3.12),(7.20,3.24,.23),"665347",.04)
    box("Continuous stone sill",(.21,.60,-2.30),(6.50,.50,.27),"858071",.052)
    for j in range(4):
        glass("Panoramic lobby bay",(-.97+j*1.04),1.92,-2.46,.92,2.02,j)
    door("Recessed lobby", -2.55,-2.34,1.37)
    for x in (-3.68,3.68):
        box("Heavy exposed frame",(x,1.98,-2.46),(.27,3.35,.35),"80705E",.032)
        box("Canopy perimeter column",(x,2.09,-3.74),(.17,3.55,.18),INK,.021)
    for i in range(9):
        x=(i-4)*.85
        h=4.27+x*.081
        beam("Timber soffit rib",(x,h-.30,-3.96),(x,h-.30,-2.14),.125,.17,"9C7D5B")
    beam("Diagonal racing fascia",(-4.19,3.88,-4.045),(3.82,4.54,-4.045),.121,.206,RED)
    for i in range(7):
        z=-1.52+i*.66
        box("Corner timber fin",(3.61,1.98,z),(.20,3.02,.16),("846A4D","977756","74604E")[i%3],.024)
        box("Side sash",(3.52,1.99,z+.28),(.09,1.94,.52),"567682",.019)
    box("Entrance terrace stone cap",(-2.43,.39,-3.23),(2.82,.16,1.16),"A3A192",.065)
    sign("03","PADDOCK CLUB",-2.60,.53,3.45,5.40)
    for x in (-2.7,.05,2.7):
        box("Club porch downlight",(x,3.70+x*.08,-3.47),(.53,.07,.10),"E1BA82",.017)
    for x in (-.81,2.18):
        box("External bench foot",(x,.56,-3.25),(1.38,.26,.33),"67685B",.033)
        box("External timber seat",(x,.74,-3.25),(1.49,.12,.43),"AC8861",.032)


def scrutineering():
    module("StartScrutineering")
    foundation(6.76,4.90,"728079")
    box("Inspection office inner shell",(0,1.78,.79),(6.16,2.77,3.0),"5A6668",.07)
    roof("Cantilevered sloping scales canopy",[(-3.69,3.62),(3.59,3.31)],-2.95,2.23,.22,"435460")
    beam("Visible inspection canopy fascia",(-3.68,3.60,-2.974),(3.57,3.30,-2.974),.106,.198,RED)
    for x in (-3.12,.51,3.18):
        box("Floor-to-roof steel post",(x,1.73,-2.57),(.14,3.06,.17),"77857E",.025)
    box("Open inspection apron",(-1.28,.37,-1.86),(3.37,.091,1.65),"84877F",.02)
    box("Recessed bay entrance",(-1.23,1.63,-.76),(2.99,2.34,.16),INK,.098)
    for j in range(7):
        box("Shutter guide line",(-1.23,.67+.288*j,-.852),(2.64,.045,.02),"657477",.009)
    for x in (-2.51,.045):
        box("Scales bay vertical guard",(x,.66,-.932),(.12,.63,.17),"C19655",.04)
    glass("Inspection officer pane",1.94,1.73,-1.17,1.59,1.79,1)
    sign("04","SCRUTINEERING",-2.76,.08,3.12,5.90)


def marshal_office():
    module("StartMarshalOffice")
    foundation(5.43,4.31,"76796B")
    box("Insulated communications case",(.0,1.85,.30),(4.97,3.03,3.47),"495F5D",.07)
    roof("Raked communications roof",[(-2.87,3.27),(1.60,4.37),(2.81,3.75)],-2.34,2.39,.23,"384849")
    beam("Thin copper roof flashing",(-2.81,3.27,-2.362),(1.59,4.35,-2.362),.106,.09,"AA6046")
    beam("Copper rake end",(1.59,4.35,-2.362),(2.80,3.75,-2.362),.106,.09,"AA6046")
    glass("Dual communications panes",-1.27,1.98,-1.47,1.93,1.78,2)
    box("Oversized lower timber housing",(-1.19,.79,-1.52),(2.12,.51,.159),"897259",.027)
    door("Radio room access",1.08,-1.58,1.16)
    sign("05","MARSHAL OFFICE",-1.72,.0,2.94,4.92)
    beam("VHF antenna mast",(1.84,3.82,1.29),(1.84,5.47,1.29),.052,.052,STEEL)
    beam("Antenna crossbar",(1.45,5.11,1.29),(2.23,5.11,1.29),.041,.033,STEEL)
    for i in range(5):
        d=.085*i
        beam("Yagi element",(1.84+d,5.09,1.03+d*.4),(1.84+d,5.09,1.51-d*.5),.025,.023,STEEL)


def safety_garage():
    module("StartSafetyGarage")
    foundation(7.78,5.30,"6D756E")
    box("Masonry safety garage",(0,1.77,.68),(7.20,2.93,3.85),"697274",.11)
    roof("Sawtooth roof with clerestory",[(-3.85,3.32),(-.49,4.29),(-.49,3.54),(3.85,3.49)],-2.66,2.76,.20,"414B4D")
    for x in (-3.02,3.11):
        box("Exposed concrete garage pilaster",(x,1.70,-1.51),(.36,2.71,.56),"A3A699",.048)
    for j,x in enumerate((-1.87,.31)):
        box("Roller-door deep masonry opening",(x,1.59,-1.48),(1.99,2.39,.25),INK,.047)
        box("Red rescue-bay closure",(x,1.52,-1.62),(1.77,2.15,.095),("983447","922E3F")[j],.027)
        for k in range(10):
            box("Pressed rescue door seam",(x,.60+.204*k,-1.679),(1.70,.037,.026),"A65058",.005)
    door("Crew access",2.10,-1.59,1.48)
    sign("06","SAFETY GARAGE",-2.34,.0,3.12,6.51)
    box("Amber protected road lamp",(1.98,3.36,-2.58),(.69,.17,.23),"CFAB75",.033)
    for x in (-3.25,.04,3.19):
        box("Rubber collision bumper",(x,.59,-2.15),(.18,.75,.22),"987A53",.045)



def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = "METRIC"
    kit.paint = bpy.data.materials.new("APEX / start buildings painted concrete, wood and aluminium")
    kit.paint.use_nodes = True
    nodes = kit.paint.node_tree.nodes
    shader = nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = .77
    attrs = nodes.new("ShaderNodeVertexColor")
    attrs.layer_name = "Finish"
    kit.paint.node_tree.links.new(attrs.outputs["Color"],shader.inputs["Base Color"])
    font_file = Path("C:/Windows/Fonts/arialbd.ttf")
    kit.font = bpy.data.fonts.load(str(font_file)) if font_file.exists() else bpy.data.fonts.get("Bfont")
    race_services()
    timing_annex()
    paddock_club()
    scrutineering()
    marshal_office()
    safety_garage()
    collections = list(bpy.context.scene.collection.children)
    # Present six standalone editable buildings in a two-row layout in Blender,
    # then return each export pivot to its own centre without editing the saved file.
    for i, coll in enumerate(collections):
        for obj in coll.objects:
            obj.location.x += 11*(i%3)
            obj.location.y -= 10*(i//3)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(ART),compress=True)
    for i, coll in enumerate(collections):
        objects = list(coll.objects)
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.location.x -= 11*(i%3)
            obj.location.y += 10*(i//3)
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        bpy.ops.object.join()
        ob = bpy.context.object
        ob.name = coll.name
        bpy.context.scene.cursor.location = (0,0,0)
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
        ob.data.calc_loop_triangles()
        print(coll.name,len(ob.data.loop_triangles),"triangles")
    bpy.ops.export_scene.gltf(filepath=str(EXPORT),export_format="GLB",
                              export_yup=True,export_vertex_color="ACTIVE",
                              export_animations=False)


if __name__ == "__main__":
    main()
