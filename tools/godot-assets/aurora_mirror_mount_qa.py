"""Evaluated mirror attachment paths to structural body surfaces, without mutation."""
def audit_mirror_mounts(scene=None,depsgraph=None):
    import bpy
    from mathutils.bvhtree import BVHTree
    scene=scene or bpy.context.scene;depsgraph=depsgraph or bpy.context.evaluated_depsgraph_get()
    report={'status':'skipped','ok':True,'errors':[],'sides':[],'scope':'Evaluated plate/body surface distance <=3.5mm; actual intersecting plate/arm/socket/housing surfaces, both sides.'}
    roles={o.get('native_cockpit_role'):o for o in scene.objects if o.get('native_cockpit_role')}
    declared=any(o.get('vehicle_cabin')for o in scene.objects)
    if not declared and not any(role in roles for role in ['mirror_left','mirror_right']):return report
    report['status']='complete'
    def error(code,**data):report['errors'].append({'code':code,**data})
    def geometry(obj):
        evaluated=obj.evaluated_get(depsgraph);mesh=evaluated.to_mesh();mesh.calc_loop_triangles()
        points=[obj.matrix_world@p.co for p in mesh.vertices]
        tree=BVHTree.FromPolygons(points,[tuple(t.vertices)for t in mesh.loop_triangles],all_triangles=True)
        evaluated.to_mesh_clear();return points,tree
    pillars=[geometry(o)for o in scene.objects if o.type=='MESH'and o.name.startswith('Painted A pillar')]
    for side,role in [(-1,'mirror_right'),(1,'mirror_left')]:
        if role not in roles:error('missing_mirror_role',role=role)
        parts={o.get('mirror_mount_role'):o for o in scene.objects if o.get('mirror_mount_side')==side}
        row={'side':side,'contacts':[]};report['sides'].append(row)
        for key in ['body_plate','support_arm','housing_socket','housing']:
            if key not in parts:error('missing_mirror_mount_part',side=side,role=key)
        if len(parts)<4:continue
        shapes={key:geometry(parts[key])for key in ['body_plate','support_arm','housing_socket','housing']}
        for a,b in [('body_plate','support_arm'),('support_arm','housing_socket'),('housing_socket','housing')]:
            pairs=shapes[a][1].overlap(shapes[b][1]);row['contacts'].append({'a':a,'b':b,'triangle_pairs':len(pairs)})
            if not pairs:error('disconnected_mirror_support',side=side,a=a,b=b)
        nearest=min((tree.find_nearest(p)[3]for p in shapes['body_plate'][0]for _,tree in pillars),default=None)
        row['structural_anchor_distance_m']=nearest
        if nearest is None or nearest>.0035:error('mirror_mount_off_body',side=side,distance_m=nearest)
    if any(o.name.startswith('Mirror stalk')for o in scene.objects):error('legacy_floating_mirror_stalk')
    center=roles.get('mirror_center')
    if center:
        stem=next((o for o in scene.objects if o.name=='Mirror roof mount'),None)
        housing=next((o for o in center.children_recursive if o.name.startswith('Rear view mirror housing')),None)
        ceilings=[geometry(o)for o in scene.objects if o.type=='MESH'and o.name.startswith(('Inward formed complete headlining','Formed front windshield header'))]
        if stem and housing and ceilings:
            points,tree=geometry(stem);_,head=geometry(housing)
            pad=next((o for o in scene.objects if o.name=='Mirror headliner mounting pad'),None)
            if pad:
                pp,pt=geometry(pad);nearest=min(target.find_nearest(p)[3]for p in pp for _,target in ceilings)
                row={'roof_distance_m':nearest,'housing_triangle_pairs':len(tree.overlap(head)),'pad_stem_triangle_pairs':len(pt.overlap(tree))};report['center']=row
                if nearest>.0035 or not row['housing_triangle_pairs']or not row['pad_stem_triangle_pairs']:error('disconnected_center_mirror_mount',**row)
            else:error('missing_center_mirror_ceiling_mount')
    report['ok']=not report['errors'];return report
