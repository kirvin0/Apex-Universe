"""Machined instrument surrounds fitted to each authored display quad in metres."""
import bpy
from mathutils import Matrix, Vector

AUXILIARY = {
    "kerbside": "rally-tripmeter", "cinder": "cinder-centre-display",
    "stratos": "stratos-track-display", "apex-gt": "gtr-telemetry-display",
}


def finish_instruments(car):
    trim = bpy.data.materials.new("Instrument surround | anodised aluminium")
    trim.use_nodes = True
    shader = trim.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (.055, .064, .075, 1)
    shader.inputs["Metallic"].default_value = .78
    shader.inputs["Roughness"].default_value = .32
    for source, role in [("cockpit-instrument-display", "cluster_screen"),
                         (AUXILIARY[car], "telemetry_screen")]:
        face, = [o for o in bpy.context.scene.objects if o.type == "MESH"
                 and o.get("source_name", o.name) == source]
        face["native_cockpit_role"] = role
        face["native_display_surface"] = True
        face["flip_vertical"] = True
        verts = [face.matrix_world @ v.co for v in face.data.vertices]
        centre = sum(verts, Vector()) / len(verts)
        edges = [face.matrix_world.to_3x3() @ (face.data.vertices[e.vertices[0]].co -
                 face.data.vertices[e.vertices[1]].co) for e in face.data.edges]
        width = max(edges, key=lambda v: abs(v.x) if abs(v.z)<.00001 else 0)
        height = max(edges, key=lambda v: abs(v.z) if abs(v.x)<.00001 else 0)
        w, h = width.length, height.length
        right = width.normalized()
        up = height.normalized()
        if up.z < 0: up.negate()
        if right.x < 0: right.negate()
        front = face.matrix_world.to_3x3().inverted().transposed() @ face.data.polygons[0].normal
        front.normalize()
        rotation = Matrix([right, up, right.cross(up)]).transposed().to_4x4()
        for axis in (-1, 1):
            for horizontal in (True, False):
                lip = .003 if car in ("stratos", "apex-gt") else .0045
                pos = centre + (up*(h+lip) if horizontal else right*(w+lip))*axis/2
                size = (w+2*lip,lip,.004) if horizontal else (lip,h,.004)
                bpy.ops.mesh.primitive_cube_add(size=1)
                rail = bpy.context.object
                rail.name = source + "-surround"
                rail.parent = face.parent
                rail.matrix_world = Matrix.Translation(pos-front*.001) @ rotation @ Matrix.Diagonal((*size,1))
                rail.data.materials.append(trim)
            for end in (-1, 1):
                pos = centre + right*axis*(w/2+lip/2) + up*end*(h/2+lip/2)
                bpy.ops.mesh.primitive_cylinder_add(vertices=8,radius=lip*.42,depth=.0016)
                screw = bpy.context.object
                screw.name = source+"-countersunk-fastener"
                screw.parent = face.parent
                screw.matrix_world = Matrix.Translation(pos+front*.0015) @ rotation
                screw.data.materials.append(trim)


def finish_hardware(section):
    """Fit service hardware in mesh-local coordinates so bench motion carries it."""
    target = {"engine":"cast-sump", "gearing":"gearbox-case-base",
              "suspension":"damper-body", "chassis":"damper-body", "brakes":"caliper-casting"}.get(section)
    if not target:
        return
    parts = [o for o in bpy.context.scene.objects if o.get("source_name",o.name)==target and o.type=="MESH"]
    if not parts:
        raise ValueError("Missing workshop casting: "+target)
    finish = bpy.data.materials.new("Machined service hardware")
    finish.use_nodes = True
    bsdf = finish.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Metallic"].default_value = .78
    bsdf.inputs["Base Color"].default_value = (.32,.33,.35,1)
    bsdf.inputs["Roughness"].default_value = .34
    for obj in parts:
        corners = [Vector(p) for p in obj.bound_box]
        bottom, top = min(v.z for v in corners),max(v.z for v in corners)
        mid = sum(corners,Vector())/8
        def fitting(name, z, radius, depth, sides):
            bpy.ops.mesh.primitive_cylinder_add(vertices=sides,radius=radius,depth=depth)
            mesh = bpy.context.object
            mesh.name = name
            mesh.parent = obj
            mesh.location = (mid.x,mid.y,z)
            mesh.data.materials.append(finish)
        if target=="damper-body":
            radius=max(v.x-mid.x for v in corners)
            for at in (.75,.81):
                fitting("threaded-spring-seat-lock-ring", bottom+(top-bottom)*at,radius*1.16,.008,24)
        elif section=="brakes":
            fitting("bleeder-seat",top+.002,.008,.006,6)
            fitting("bleeder-nipple",top+.007,.004,.008,12)
        else:
            fitting("drain-plug-crush-washer",bottom-.001,.017,.003,20)
            fitting("drain-plug-hex",bottom-.005,.012,.007,6)
