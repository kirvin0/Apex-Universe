"""Nord RS trim and cockpit in vehicle metres (+X driver, +Y up, +Z nose)."""
import math
import bmesh
import bpy
from mathutils import Matrix, Vector
from veloce_materials import finish_veloce


def xyz(point):
    x, y, z = point
    return Vector((x, -z, y))


def material(name, rgb, roughness, metal=0, glow=0):
    mat = bpy.data.materials.new("Nord " + name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metal
    if glow:
        bsdf.inputs["Emission Color"].default_value = (*rgb, 1)
        bsdf.inputs["Emission Strength"].default_value = glow
    mat.diffuse_color = (*rgb, 1)
    return mat


def finish_nord():
    cabin = bpy.data.objects["Cockpit"]
    shell = bpy.data.objects["Shell"]
    dark = material("injection moulded polymer", (.023,.027,.030), .64)
    fabric = material("woven seat fabric", (.025,.027,.029), .88)
    alloy = material("machined aluminium", (.54,.56,.58), .26, .82)
    graphite = material("anodised graphite", (.066,.072,.078), .34, .63)
    lime = material("chartreuse binding", (.59,.80,.007), .48)
    red = material("safety switch", (.57,.026,.019), .32)
    white = material("etched white", (.88,.91,.90), .45)
    lamp = material("reading light diffuser", (.9,.90,.81), .30, glow=1.5)
    black = material("vent cavities", (.006,.008,.009), .9)

    def attach(obj, name, parent, mat=None):
        obj.name = "RS " + name
        obj["source_name"] = obj.name
        bpy.context.view_layer.update()
        matrix = obj.matrix_world.copy()
        obj.parent = parent
        obj.matrix_world = matrix
        if mat:
            obj.data.materials.append(mat)
        return obj

    def box(name, pos, size, mat, parent=cabin, radius=.003):
        bpy.ops.mesh.primitive_cube_add(size=1, location=xyz(pos))
        obj = bpy.context.object
        w,h,l = size
        obj.data.transform(Matrix.Diagonal((w,l,h,1)))
        if radius:
            mod = obj.modifiers.new("Pressed edge", "BEVEL")
            mod.width = min(radius, min(size)*.34)
            mod.segments = 3
            mod = obj.modifiers.new("Face normals", "WEIGHTED_NORMAL")
            mod.keep_sharp = True
        return attach(obj, name, parent, mat)

    def cylinder(name, pos, radius, depth, mat, axis=(0,0,1), parent=cabin, sides=24):
        bpy.ops.mesh.primitive_cylinder_add(vertices=sides, radius=radius, depth=depth, location=xyz(pos))
        obj = bpy.context.object
        obj.rotation_euler = xyz(axis).to_track_quat('Z','Y').to_euler()
        for face in obj.data.polygons:
            face.use_smooth = len(face.vertices)==4
        return attach(obj, name, parent, mat)

    def text(name, value, pos, height, mat):
        bpy.ops.object.text_add(location=xyz(pos),rotation=(math.pi/2,0,math.pi))
        obj=bpy.context.object
        obj.data.body=value
        obj.data.align_x='CENTER'
        obj.data.align_y='CENTER'
        obj.data.size=height
        bpy.ops.object.convert(target='MESH')
        return attach(obj,name,cabin,mat)

    def pivot(role,pos):
        obj=bpy.data.objects.new("RS "+role,None)
        bpy.context.collection.objects.link(obj)
        obj.parent=cabin
        obj.location=xyz(pos)
        obj["native_cockpit_role"]=role
        return obj

    # Tactile finishes on the large surfaces seen from the driving camera.
    for name,mat in [("dashboard-top",dark),("instrument-binnacle",dark),
                     ("dashboard-lower",graphite),("solid-roof",graphite),
                     ("front-splitter",graphite),("rear-wing",graphite)]:
        obj=bpy.data.objects[name]
        obj.data=obj.data.copy()
        obj.data.materials.clear()
        obj.data.materials.append(mat)
    for obj in list(cabin.children_recursive):
        if obj.get("source_name","") in {"door-inner-panel","front-bucket-cushion","seat-headrest"}:
            obj.data=obj.data.copy()
            obj.data.materials.clear()
            obj.data.materials.append(fabric)
    # Retire the tablet and its old free-standing dial meshes above the dash.
    for obj in list(cabin.children_recursive):
        if obj.name in {"centre-screen","centre-screen-frame","gear-knob","gear-lever","Mesh","Mesh_002","Mesh_003"}:
            bpy.data.objects.remove(obj, do_unlink=True)

    box("dashboard brushed insert",(-.33,.79,.337),(.64,.098,.018),alloy)
    box("fascia accent",(-.46,.747,.326),(.26,.012,.005),lime)
    text("passenger fascia badge","APEX",(-.54,.795,.325),.039,graphite)
    for x,w in [(-.656,.11),(-.002,.28),(.663,.10)]:
        box("vent bezel",(x,.813,.309),(w,.074,.032),alloy)
        box("vent throat",(x,.813,.288),(w-.008,.064,.014),black)
        for j in range(3):
            box("vent blade",(x,.793+j*.019,.280),(w-.015,.004,.017),graphite)
        box("vent thumb tab",(x,.815,.275),(.018,.025,.009),dark)
    box("console housing",(0,.648,.300),(.32,.195,.085),graphite)
    box("switch plate",(0,.69,.250),(.30,.085,.018),dark)
    for i,label in enumerate(["START","DRIVE","ESC","TRACK","!"]):
        x=.112-.056*i
        box(label+" switch well",(x,.680,.235),(.031,.040,.012),black)
        switch = box(label+" rocker",(x,.680,.226),(.020,.029,.015),red if i in (0,4) else alloy)
        if label=="!":
            switch["native_cockpit_role"]="hazard_switch"
            switch["native_motion"]="cockpit_switch"
            switch["interaction_size"]=[.034,.044,.022]
        text(label+" legend",label,(x,.710,.238),.012,white)
    for i,label in enumerate(["FAN","22°","AIR"]):
        x=.096-i*.096
        cylinder("control ring",(x,.595,.249),.037,.021,alloy)
        grip = cylinder("control grip",(x,.595,.232),.031,.024,graphite)
        cylinder("control face",(x,.595,.217),.026,.006,dark)
        role=["fan_dial","temperature_dial","distribution_dial"][i]
        dial=pivot(role,(x,.595,.232))
        dial["interaction_size"]=[.062,.062,.035]
        grip.parent=dial
        grip.location=(0,0,0)
        box("index",(x,.618,.211),(.003,.006,.003),lime,dial)
        text("dial legend",label,(x,.594,.212),.014,white)
    for x in [-.14,.14]:
        for y in [.567,.726]:
            cylinder("console fixing",(x,y,.247),.005,.008,alloy,sides=8)
    box("shift gate",(0,.558,-.14),(.176,.015,.16),alloy)
    box("leather boot",(0,.568,-.14),(.146,.025,.136),dark)
    shifter=pivot("shifter",(0,.566,-.14))
    cylinder("shift shaft",(0,.626,-.14),.011,.12,alloy,(0,1,0),shifter)
    box("selector",(0,.698,-.14),(.051,.060,.048),graphite,shifter,.010)
    box("selector grip",(0,.699,-.143),(.059,.041,.036),dark,shifter,.008)
    cylinder("console rotary encoder",(-.076,.565,-.31),.032,.022,graphite,(0,1,0))
    for i,role in enumerate(["pedal_clutch","pedal_brake","pedal_throttle"]):
        x=.486-.115*i
        arm=pivot(role,(x,.581,.54))
        box(role+" arm",(x,.527,.54),(.018,.108,.016),graphite,arm)
        box(role+" plate",(x,.463,.526),(.066,.106,.016),alloy,arm,.008)
        for j in range(4):
            box(role+" grip",(x,.431+.020*j,.516),(.044,.006,.004),dark,arm)
    box("footrest",(.607,.445,.535),(.073,.135,.025),graphite)
    for side in [-1,1]:
        x=side*.37
        box("seat centre stripe",(x,.474,-.34),(.047,.009,.405),lime)
        box("seat insert left",(x-.099,.474,-.34),(.14,.009,.403),fabric)
        box("seat insert right",(x+.099,.474,-.34),(.14,.009,.403),fabric)
        for k in [-1,1]:
            box("bolster piping",(x+k*.2,.475,-.34),(.006,.008,.398),lime)
        box("belt receptacle",(x-side*.255,.466,-.45),(.032,.061,.040),dark)
        box("belt release",(x-side*.255,.498,-.45),(.024,.008,.031),red)
        box("door switch island",(side*.706,.702,-.255),(.087,.012,.15),dark)
        for j in range(2):
            box("window rocker",(side*.706,.710,-.28+.057*j),(.044,.012,.035),graphite)
        box("roof lamp surround",(side*.34,1.277,-.19),(.125,.018,.068),dark)
        for k in [-1,1]:
            box("roof LED",(side*.34+k*.025,1.265,-.19),(.035,.007,.044),lamp)
        # Seven angled metal shutters fitted to each bonnet extractor.
        for j in range(7):
            box("bonnet louvre",(side*.44,.875,.855+.040*j),(.136,.011,.018),graphite,shell)
        for z in [-.81,-.44,0,.43,.79]:
            cylinder("sill fastener",(side*.921,.207,z),.008,.01,alloy,(side,0,0),shell,8)
        for z in [-2.13,-1.95]:
            cylinder("wing endplate fastener",(side*.831,1.12,z),.007,.010,alloy,(side,0,0),shell,8)
    # Replace the six slim spokes, keeping the factory barrel, hub, rotor,
    # caliper and animated pivot on each corner.
    for tag in ["fl","fr","rl","rr"]:
        spin=bpy.data.objects["wheel_spin_"+tag]
        side=1 if tag.endswith("l") else -1
        z=1.36 if tag.startswith("f") else -1.36
        candidates=[obj for obj in spin.children_recursive if obj.type=="MESH"
                    and .035 < obj.dimensions.x < .055
                    and .44 < obj.dimensions.y < .50 and .44 < obj.dimensions.z < .50]
        if len(candidates)!=1:
            raise ValueError("Missing factory spoke insert on "+tag+": "+str(candidates))
        bpy.data.objects.remove(candidates[0],do_unlink=True)
        for blade in range(5):
            angle=2*math.pi*blade/5
            points=[]
            for xx in [.047,.072]:
                for radius,tangent in [(.054,-.021),(.245,-.050),(.246,.029),(.058,.025)]:
                    y=.34+radius*math.cos(angle)-tangent*math.sin(angle)
                    longitudinal=z+radius*math.sin(angle)+tangent*math.cos(angle)
                    points.append(xyz((side*(.79+xx),y,longitudinal)))
            faces=[(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)]
            mesh=bpy.data.meshes.new("Forged blade")
            mesh.from_pydata(points,[],faces)
            bm=bmesh.new()
            bm.from_mesh(mesh)
            bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
            bm.to_mesh(mesh)
            bm.free()
            obj=bpy.data.objects.new("Forged blade",mesh)
            bpy.context.collection.objects.link(obj)
            attach(obj,"wheel blade "+tag,spin,alloy)
            bevel=obj.modifiers.new("Machined rim chamfer","BEVEL")
            bevel.width=.002
            bevel.segments=2

    # Sewn seat sections. The forward sweep of the side wings increases at
    # the ribs and tapers again where the driver's shoulders leave the seat.
    for obj in list(cabin.children_recursive):
        source=obj.get("source_name",obj.name)
        if source in {"front-bucket-back","bucket-bolster","seat-lime-seam"}:
            bpy.data.objects.remove(obj,do_unlink=True)
        elif source=="seat-headrest" and obj.matrix_world.translation.z > .96:
            obj.scale.x *= .92
    for x in [-.37,.37]:
        rows=[(.43,.180,-.515,.036),(.47,.215,-.514,.075),(.55,.218,-.525,.099),
              (.65,.203,-.55,.105),(.79,.233,-.57,.086),(.86,.221,-.583,.054),
              (.905,.148,-.598,.024),(.92,.125,-.603,.015)]
        bands=[-1,-.93,-.78,-.65,-.13,.13,.65,.78,.93,1]
        verts=[];faces=[];indices=[]
        for y,w,z,sweep in rows:
            for u in bands:
                verts.append(xyz((x+u*w,y,z+sweep*abs(u)**3)))
            for u in [1,-1]:
                verts.append(xyz((x+u*w*.97,y,z-.060)))
        stride=len(bands)+2
        for j in range(len(rows)-1):
            for k in range(stride):
                m=(k+1)%stride
                faces.append((j*stride+k,j*stride+m,(j+1)*stride+m,(j+1)*stride+k))
                indices.append(1 if k==4 else 2 if k in (0,8) else 0)
        faces.extend([tuple(reversed(range(stride))),tuple(range((len(rows)-1)*stride,len(rows)*stride))])
        indices.extend([0,0])
        mesh=bpy.data.meshes.new("Nord seat side bolsters")
        mesh.from_pydata(verts,[],faces)
        obj=bpy.data.objects.new("Seat",mesh)
        bpy.context.collection.objects.link(obj)
        attach(obj,"sculpted seat",cabin,fabric)
        mesh.materials.append(lime)
        mesh.materials.append(dark)
        for poly,mat in zip(mesh.polygons,indices):
            poly.material_index=mat
            poly.use_smooth=True
        bm=bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
    # The wheel stays on its original steering axis. Flatten both grips and
    # the bottom chord, with the alignment stripe following the rim surface.
    rim=bpy.data.objects["nord-round-steering-rim"]
    verts=[]; faces=[]
    for i in range(112):
        angle=math.tau*i/112
        cs,sn=math.cos(angle),math.sin(angle)
        x=math.copysign(abs(cs)**.74,cs)*.178
        z=math.copysign(abs(sn)**.74,sn)*(.152 if sn<0 else .164)
        for k in range(12):
            tube=math.tau*k/12
            verts.append((x+.017*cs*math.cos(tube),.017*math.sin(tube),z+.017*sn*math.cos(tube)))
    for i in range(112):
        for k in range(12):
            faces.append((i*12+k,i*12+(k+1)%12,((i+1)%112)*12+(k+1)%12,((i+1)%112)*12+k))
    mesh=bpy.data.meshes.new("Nord flat bottom stitched rim")
    mesh.from_pydata(verts,[],faces)
    rim.data=mesh
    mesh.materials.append(fabric)
    mesh.materials.append(lime)
    for i,poly in enumerate(mesh.polygons):
        poly.use_smooth=True
        poly.material_index=1 if i//12 in (27,28) else 0
    for name in ["instrument-display","instrument-binnacle"]:
        obj=bpy.data.objects[name]
        obj.location.z-=.047
    steering=bpy.data.objects["cockpit_steering"]
    steering.location.z+=.062
    bpy.data.objects["steering-column"].location.z+=.048
    bpy.data.objects["steering-column-lower"].location.z+=.018
    box("overhead switch panel",(0,1.275,-.17),(.24,.025,.094),graphite)
    for j,role in enumerate(["lights_switch","lamp_switch","wipers_switch"]):
        switch=box(role,(.062-j*.062,1.257,-.17),(.038,.016,.046),dark)
        switch["native_cockpit_role"]=role
        switch["native_motion"]="cockpit_switch"
        switch["interaction_size"]=[.044,.025,.052]
    cabin_light=pivot("cabin_lamp",(0,1.275,-.17))
    for side in [-1,1]:
        # Continuous kick panels meet the firewall and the inner door trim.
        box("cowl end closure",(side*.739,.690,.472),(.085,.312,.46),dark)
        box("sill return",(side*.727,.458,-.32),(.091,.212,2.02),dark)
        box("dash to firewall seal",(side*.66,.724,.590),(.28,.205,.20),dark)
    # Stitching follows each cushion and the padded centre armrest.
    box("console armrest",(0,.560,-.48),(.205,.063,.255),fabric,radius=.018)
    for side in [-1,1]:
        box("armrest piping",(side*.077,.594,-.48),(.004,.003,.210),lime)
    # Two floor mats outline the footwells underneath the moving controls.
    for x in [-.41,.41]:
        box("mat binding",(x,.331,.275),(.50,.006,.77),lime,radius=.010)
        box("pile mat",(x,.336,.275),(.493,.009,.759),fabric,radius=.010)
    for side in [-1,1]:
        for i in range(3):
            cylinder("pillar hardware",(side*(.756-i*.038),.919+i*.105,.55-i*.171),
                     .007,.006,alloy,(0,0,1),shell,8)
        wiper=pivot("wiper_left" if side>0 else "wiper_right",(side*.59,.872,.675))
        wiper["cockpit_axis"]=[0,-side*.84,-side*.55]
        box("wiper blade",(side*.326,.884,.660),(.53,.012,.019),dark,wiper)
        box("wiper arm",(side*.48,.879,.665),(.24,.01,.014),graphite,wiper)
        cylinder("wiper spindle",(side*.59,.872,.675),.014,.015,dark,(0,1,0),shell)
    def seam(name,start,end,width,mat):
        a,b=xyz(start),xyz(end)
        middle=(a+b)*.5
        delta=b-a
        obj=box(name,(middle.x,middle.z,-middle.y),(width,width,delta.length),mat,shell,.001)
        obj.rotation_mode="QUATERNION"
        obj.rotation_quaternion=delta.to_track_quat("Y","Z")
    for side in [-1,1]:
        seam("bonnet pressed edge",(side*.665,.862,.67),(side*.58,.748,2.28),.005,graphite)
        seam("cowl shut line",(side*.665,.862,.67),(0,.862,.67),.005,graphite)
        seam("bonnet leading seam",(side*.58,.747,2.282),(0,.747,2.282),.005,graphite)
    for obj in shell.children:
        if obj.get("source_name","")=="rear-wing":
            obj.scale.y*=1.12
    # Lift the rear plane to the roofline with the feet retained on the deck.
    for obj in list(shell.children):
        source=obj.get("source_name",obj.name)
        if source in {"rear-wing","wing-endplate"} or obj.name.startswith("RS wing endplate fastener"):
            obj.location.z+=.155
        elif source=="wing-pylon":
            obj.scale.z*=1.51
            obj.location.z+=.074
    for x in [-.62,-.36,0,.36,.62]:
        cylinder("splitter rivet",(x,.186,2.32),.009,.005,alloy,(0,1,0),shell,8)
    # Hexagonal grille drawn as one perforated mesh. Shared wall vertices
    # keep it inexpensive compared to a scene node for every cell.
    verts=[]; faces=[]
    for row in range(7):
        y=.252+row*.031
        width=.575-(y-.23)*.48
        for col in range(-19,20):
            x=(col+.5*(row%2))*.036
            if abs(x)>width-.021: continue
            first=len(verts)
            for radius in (.0207,.0168):
                for k in range(6):
                    a=math.pi/6+k*math.pi/3
                    verts.append(xyz((x+radius*math.cos(a),y+radius*math.sin(a),2.348)))
            for k in range(6):
                nxt=(k+1)%6
                faces.append((first+k,first+nxt,first+6+nxt,first+6+k))
    mesh=bpy.data.meshes.new("Stamped hex grille")
    mesh.from_pydata(verts,[],faces)
    obj=bpy.data.objects.new("RS radiator mesh",mesh)
    bpy.context.collection.objects.link(obj)
    attach(obj,"radiator mesh",shell,graphite)
    for name,role in [("mirror-centre-surface","mirror_center"),("mirror-left-surface","mirror_left"),("mirror-right-surface","mirror_right")]:
        obj=bpy.data.objects[name]
        obj["native_cockpit_role"]=role
        obj["native_display_surface"]=True
        bpy.context.view_layer.update()
        center=obj.matrix_world @ (sum((Vector(v) for v in obj.bound_box),Vector())/8)
        side=1 if role=="mirror_left" else -1 if role=="mirror_right" else 0
        target=xyz((side*2.15,1.0,-18))
        eye=xyz((.35,1.10,-.48))
        normal=(obj.matrix_world.to_3x3().inverted().transposed() @ obj.data.polygons[0].normal).normalized()
        aim=((eye-center).normalized()+(target-center).normalized()).normalized()
        rotate=Matrix.Translation(center) @ normal.rotation_difference(aim).to_matrix().to_4x4() @ Matrix.Translation(-center)
        for part in list(obj.parent.children):
            if "stem" not in part.name:
                part.matrix_world=rotate @ part.matrix_world
        obj["mirror_radius"]=.95 if side else 0
        obj["mirror_size"]=[.23,.065] if role=="mirror_center" else [.15,.077]
    # Preserve the wide UV layout used by the native digital instrument panel.
    bpy.data.objects["instrument-display"]["native_display_surface"]=True
    finish_veloce()
    for obj in bpy.context.scene.objects:
        if obj.type=="MESH" and obj.name.startswith("RS "):
            obj.modifiers.new("Export triangles","TRIANGULATE")
