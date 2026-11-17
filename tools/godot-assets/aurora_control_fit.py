"""Fit known frame members below the finished footwell, preserving axle mounts."""
def _smooth(value):
    x=max(0.0,min(1.0,value));return x*x*(3-2*x)

def footwell_rail_top(geometry,z):
    floor=.274+geometry.dimensions.wheel_radius-.33
    rear=_smooth((z+.62)/.27)
    front=1-_smooth((z-geometry.cowl_z)/.22)
    return .32+(min(.32,floor-.016)-.32)*rear*front

def fit_footwell_structure(root,geometry):
    import bmesh
    from mathutils import Vector
    modified=[]
    for obj in root.children_recursive:
        if obj.type!='MESH' or obj.parent is None or obj.parent.name!='Chassis':continue
        if obj.name.startswith('Longitudinal chassis rail'):
            inverse=obj.matrix_world.inverted()
            # Retain the construction section so repeated fitting never shrinks
            # an already fitted rail, and smaller wheels cannot flatten its base.
            section=obj.data.attributes.get('aurora_control_original_y')
            if section is None:
                section=obj.data.attributes.new('aurora_control_original_y','FLOAT','POINT')
                for vertex in obj.data.vertices:section.data[vertex.index].value=(obj.matrix_world@vertex.co).z
            changed=False
            for vertex in obj.data.vertices:
                p=obj.matrix_world@vertex.co
                top=footwell_rail_top(geometry,-p.y)
                bottom=min(.20,top-.058)
                fraction=max(0.0,min(1.0,(section.data[vertex.index].value-.20)/.12))
                fitted=bottom+fraction*(top-bottom)
                if abs(p.z-fitted)>1e-8:
                    p.z=fitted;vertex.co=inverse@p;changed=True
            if changed:
                bm=bmesh.new();bm.from_mesh(obj.data);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(obj.data);bm.free();obj.data.update()
                obj['aurora_control_fit_revision']=2;modified.append(obj)
        elif obj.name.startswith('Crossmember'):
            points=[obj.matrix_world@vertex.co for vertex in obj.data.vertices]
            center_z=-sum(p.y for p in points)/len(points)
            if abs(center_z-(geometry.cowl_z-.04))>.005:continue
            highest=max(p.z for p in points);target=.274+geometry.dimensions.wheel_radius-.33-.016
            if highest>target+1e-8:
                matrix=obj.matrix_world.copy();matrix.translation+=Vector((0,0,target-highest));obj.matrix_world=matrix
                obj['aurora_control_fit_revision']=1;modified.append(obj)
    return modified
