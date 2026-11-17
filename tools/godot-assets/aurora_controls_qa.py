"""Actual evaluated pedal sweeps and console sightlines; no scene/file mutation."""
import math
from collections import Counter

from vehicle_cabin import PEDAL_LIMITS
CONSOLE_ROLES=('fan_dial','distribution_dial','temperature_dial','lights_switch','wipers_switch','lamp_switch','hazard_switch')

def audit_controls(scene=None,depsgraph=None):
    import bpy
    from mathutils import Vector,Matrix
    from mathutils.bvhtree import BVHTree
    scene=scene or bpy.context.scene
    depsgraph=depsgraph or bpy.context.evaluated_depsgraph_get()
    roles={o.get('native_cockpit_role'):o for o in scene.objects if o.get('native_cockpit_role')}
    result={'status':'skipped','ok':True,'errors':[],'pedals':[],'console_intersections':[],
            'visibility':[],'footwell_structure':[],'scope':'Evaluated visible source triangles; 13 pedal poses, closed-solid containment; console/tunnel surfaces and source-eye opaque sightlines. Intentional hinge axle contact excluded.'}
    if not any(role in roles for role in PEDAL_LIMITS)and not any(o.get('vehicle_cabin')for o in scene.objects):return result
    result['status']='complete'
    def error(code,**data):result['errors'].append({'code':code,**data})
    for role in (*PEDAL_LIMITS,*CONSOLE_ROLES):
        if role not in roles:error('missing_cabin_control',role=role)
    def game(p):return Vector((p.x,p.z,-p.y))
    def visible(obj):
        while obj:
            if not obj.get('source_visible',True) or obj.hide_render:return False
            obj=obj.parent
        return True
    def bounds(points):
        return (Vector(tuple(min(p[i]for p in points)for i in range(3))),Vector(tuple(max(p[i]for p in points)for i in range(3))))
    def overlap(a,b):return all(a[0][i]<=b[1][i]and b[0][i]<=a[1][i]for i in range(3))
    def closed(mesh):
        edges=Counter(edge for face in mesh.polygons for edge in face.edge_keys)
        return bool(edges)and all(count==2 for count in edges.values())
    def contains(tree,box,point):
        if not all(box[0][i]+1e-6<point[i]<box[1][i]-1e-6 for i in range(3)):return False
        votes=0
        for direction in (Vector((.873,.317,.367)),Vector((.271,.923,.271)),Vector((.413,.193,.889))):
            direction.normalize();start=point.copy();hits=0
            for _ in range(128):
                hit=tree.ray_cast(start,direction,10.0)
                if hit[0]is None:break
                hits+=1;start=hit[0]+direction*1e-6
            else:raise RuntimeError('Solid containment ray exceeded its bounded crossing budget')
            votes+=hits%2
        return votes>=2
    entries=[]
    for obj in scene.objects:
        if obj.type not in ('MESH','CURVE','FONT')or not visible(obj):continue
        if obj.data.materials and all(m and m.diffuse_color[3]<.99 for m in obj.data.materials):continue
        evaluated=obj.evaluated_get(depsgraph);mesh=evaluated.to_mesh()
        try:
            mesh.calc_loop_triangles()
            points=[game(obj.matrix_world@p.co)for p in mesh.vertices]
            triangles=[tuple(t.vertices)for t in mesh.loop_triangles]
            if points and triangles:
                entries.append({'obj':obj,'points':points,'triangles':triangles,'bounds':bounds(points),
                                'closed':closed(mesh),'tree':BVHTree.FromPolygons(points,triangles,all_triangles=True)})
        finally:evaluated.to_mesh_clear()
    floor=next((e for e in entries if e['obj'].name=='Continuous cabin floor sills wheelhouses and bulkheads'),None)
    if floor is None:error('missing_control_floor_datum')
    for role,default_limit in PEDAL_LIMITS.items():
        if role not in roles:continue
        pivot_node=roles[role];owned=set(pivot_node.children_recursive);pivot=game(pivot_node.matrix_world.translation)
        limit=float(pivot_node.get('cockpit_travel',default_limit))
        moving=[e for e in entries if e['obj']in owned]
        collisions={};minimum=math.inf
        for step in range(13):
            rotation=Matrix.Rotation(limit*step/12,3,'X')
            for part in moving:
                points=[pivot+rotation@(p-pivot)for p in part['points']]
                tree=BVHTree.FromPolygons(points,part['triangles'],all_triangles=True);box=bounds(points)
                for fixed in entries:
                    obj=fixed['obj']
                    if obj in owned or obj.name.startswith('Pedal hinge axle')or not overlap(box,fixed['bounds']):continue
                    intersects=bool(tree.overlap(fixed['tree']))
                    enclosed=not intersects and((fixed['closed']and any(contains(fixed['tree'],fixed['bounds'],p)for p in points))or
                                               (part['closed']and any(contains(tree,box,p)for p in fixed['points'])))
                    if intersects or enclosed:
                        key=(part['obj'].name,obj.name)
                        collisions.setdefault(key,[]).append(step)
                if floor and part['obj'].name.startswith('Drilled pedal pad'):
                    for point in points:
                        hit=floor['tree'].ray_cast(Vector((point.x,.8,point.z)),Vector((0,-1,0)),1.2)
                        if hit[0]is not None:minimum=min(minimum,point.y-hit[0].y)
        row={'role':role,'limit_radians':limit,'poses':13,'pad_floor_clearance_m':minimum if math.isfinite(minimum)else None,
             'collisions':[{'moving':a,'fixed':b,'poses':steps}for(a,b),steps in collisions.items()]}
        result['pedals'].append(row)
        if collisions:error('blocked_pedal_sweep',role=role,collision_groups=len(collisions))
        if not moving or not math.isfinite(minimum)or minimum<.010:error('pedal_floor_clearance',role=role,actual=row['pad_floor_clearance_m'],minimum=.010)
    tunnel=next((e for e in entries if e['obj'].name=='Centre tunnel trim'),None)
    controls=set(o for role in CONSOLE_ROLES if role in roles for o in roles[role].children_recursive)
    prefixes=('Climate panel','Auxiliary switch','Console fixing','Cabin switch label','Climate label')
    if tunnel:
        for part in entries:
            if part['obj']in controls or part['obj'].name.startswith(prefixes):
                if overlap(part['bounds'],tunnel['bounds']):
                    pairs=part['tree'].overlap(tunnel['tree'])
                    if pairs:result['console_intersections'].append({'part':part['obj'].name,'triangle_pairs':len(pairs)})
        if result['console_intersections']:error('console_intersects_transmission_trim',parts=len(result['console_intersections']))
    else:error('missing_transmission_trim')
    roots=[o for o in scene.objects if o.get('vehicle_geometry')]
    if roots:
        from vehicle_geometry import VehicleGeometry,VehicleDimensions
        contract=roots[0]['vehicle_geometry']
        geometry=VehicleGeometry(VehicleDimensions(**{k:contract[k]for k in VehicleDimensions.__dataclass_fields__ if k in contract}))
        eye=Vector((.35*geometry.sx,1.15*geometry.sy,-.32*geometry.sz))
        floor_y=.274+geometry.dimensions.wheel_radius-.33
        for part in entries:
            longitudinal=part['obj'].name.startswith('Longitudinal chassis rail')
            crossmember=part['obj'].name.startswith('Crossmember')and abs((part['bounds'][0].z+part['bounds'][1].z)/2-(geometry.cowl_z-.04))<.005
            if not longitudinal and not crossmember:continue
            points=[p for p in part['points']if -.31<=p.z<=geometry.cowl_z-.03]
            highest=max((p.y for p in points),default=-math.inf)
            row={'part':part['obj'].name,'samples':len(points),'highest_y':highest,'maximum_y':floor_y-.006}
            result['footwell_structure'].append(row)
            if not points or highest>floor_y-.006:error('frame_intrudes_footwell',**row)
    else:eye=Vector((.35,1.15,-.32))
    for role in CONSOLE_ROLES:
        if role not in roles:continue
        target=roles[role];owned=set(target.children_recursive);center=game(target.matrix_world.translation)
        spread=.012 if role.endswith('dial')else .006
        accepted=0;seen=0;occluders=[]
        for dx in (-spread,0,spread):
            for dy in (-spread,0,spread):
                direction=(center+Vector((dx,dy,0))-eye).normalized();start=eye+direction*.06;hits=[]
                for part in entries:
                    hit=part['tree'].ray_cast(start,direction,2.0)
                    if hit[0]is not None:hits.append((hit[3],part['obj']))
                if not any(obj in owned for _,obj in hits):continue
                accepted+=1;nearest=min(hits,key=lambda h:h[0])
                if nearest[1]in owned:seen+=1
                else:occluders.append(nearest[1].name)
        row={'role':role,'samples':accepted,'visible':seen,'occluders':occluders}
        result['visibility'].append(row)
        if not accepted or seen!=accepted:error('obstructed_console_control',**row)
    result['ok']=not result['errors']
    return result
