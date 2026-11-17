"""Fitted mirror cups, recessed rounded glass and a driver-adjusted optical plane."""
from math import sin,cos,pi
import bpy
from mathutils import Vector

def rounded_outline(width,height,radius,samples=8):
    r=min(radius,width*.49,height*.49)
    corners=[(width/2-r,height/2-r,0),(-width/2+r,height/2-r,pi/2),(-width/2+r,-height/2+r,pi),(width/2-r,-height/2+r,3*pi/2)]
    return [(cx+r*cos(start+i*pi/2/(samples-1)),cy+r*sin(start+i*pi/2/(samples-1)))for cx,cy,start in corners for i in range(samples)]

def aim_mirror(group,geometry,center,target):
    eye=Vector((.35*geometry.sx,1.15*geometry.sy,-.32*geometry.sz));c=Vector(center)
    normal=((eye-c).normalized()+(Vector(target)-c).normalized()).normalized()
    group.rotation_mode='QUATERNION'
    # +Y in Blender is the source face's -Z forward-facing normal in game space.
    group.rotation_quaternion=Vector((normal.x,-normal.z,normal.y)).to_track_quat('Y','Z')
    group['mirror_normal_game']=list(normal)

def build_side_mirror(builder,glass,side):
    b=builder;g=b.geometry;center=(side*.991*g.sx,1.044*g.sy,.419*g.sz)
    group=b.group('Fitted exterior mirror '+str(side),parent=glass,pos=center,role='mirror_left'if side>0 else'mirror_right',mirror_revision=3,mirror_size=[.145,.062],mirror_radius=.8)
    cx,cy,cz=center
    rings=[(.188,.094,.018,.001),(.148,.075,.024,.115),(.135,.062,.020,.106),(.164,.078,.012,.001)]
    vertices=[(cx+x,cy+y,cz+depth)for w,h,r,depth in rings for x,y in rounded_outline(w,h,r)]
    n=len(vertices)//4
    faces=[(i,(i+1)%n,n+(i+1)%n,n+i)for i in range(n)]
    faces +=[tuple(n+i for i in range(n)),tuple(reversed([2*n+i for i in range(n)]))]
    faces +=[(2*n+i,2*n+(i+1)%n,3*n+(i+1)%n,3*n+i)for i in range(n)]
    faces +=[(3*n+i,3*n+(i+1)%n,(i+1)%n,i)for i in range(n)]
    paint=bpy.data.materials.get('exterior_paint')or b.materials['blue']
    cup=b.mesh('Fitted mirror cup '+str(side),vertices,faces,paint,group,True)
    cup['mirror_mount_role']='housing';cup['mirror_mount_side']=side
    contours=[rounded_outline(.168,.081,.013),rounded_outline(.147,.064,.009)]
    vertices=[(cx+x,cy+y,cz-.002)for contour in contours for x,y in contour]
    seal=b.mesh('Mirror aperture seal '+str(side),vertices,[(i,(i+1)%n,n+(i+1)%n,n+i)for i in range(n)],'black',group,True,role='interior_sheet')
    seal['qa_open_surface']=True
    solid=seal.modifiers.new('Mirror rubber rim gauge','SOLIDIFY');solid.thickness=.002;solid.offset=0
    b.face('Recessed side mirror glass '+str(side),(cx,cy,cz-.001),.145,.062,'mirror',group,radius=.008)
    aim_mirror(group,g,center,(side*1.8*g.sx,cy,g.cabin_rear_z-18))
    build_mount(b,group,side)
    return group

def build_mount(b,group,side):
    """Fixed sail bracket seats on the real front-window/pillar boundary.

    Only the head is optically aimed. Its socket is then sampled in the actual
    transformed housing frame; the supporting arm stays on the body.
    """
    g=b.geometry;a,front,_,back=map(Vector,g.window_quad('door',side))
    outer0=Vector((side*.80*g.sx,.949*g.sy,g.cowl_z));outer1=Vector(g.roof_point(side,1))
    # Cross the shared A-pillar strip by 12%, rather than ending in free glass.
    contour=[a.lerp(front,t).lerp(outer0.lerp(outer1,t),.12)for t in [.02,.24]]+[a.lerp(back,.14)]
    normal=(contour[1]-contour[0]).cross(contour[2]-contour[0]).normalized()
    if normal.x*side<0:normal=-normal
    inner=[p-normal*.001 for p in contour];outer=[p+normal*.016 for p in contour]
    vertices=[tuple(p)for p in inner+outer]
    plate=b.mesh('Mirror sail mount '+str(side),vertices,[(2,1,0),(3,4,5),(0,1,4,3),(1,2,5,4),(2,0,3,5)],'black')
    plate['mirror_mount_role']='body_plate';plate['mirror_mount_side']=side
    center=sum(contour,Vector())/3;pickup=center+normal*.010
    bpy.context.view_layer.update()
    offset=Vector((-side*.045,-.110,-.018)) # game offset(-side*.045,-.018,+.110) -> Blender
    p=group.matrix_world@offset;socket=Vector((p.x,p.z,-p.y))
    arm=b.cylinder('Mirror support arm '+str(side),tuple(pickup),tuple(socket),.014,'black')
    arm['mirror_mount_role']='support_arm';arm['mirror_mount_side']=side
    ball=b.loft('Mirror ball socket '+str(side),[(socket.y+dy,r,r,socket.x,socket.z)for dy,r in [(-.018,.004),(-.014,.012),(0,.020),(.014,.012),(.018,.004)]],'black',segments=24)
    ball['mirror_mount_role']='housing_socket';ball['mirror_mount_side']=side
    for fraction in [.15,.72]:
        point=contour[0].lerp(contour[1],fraction).lerp(contour[2],.13)
        b.cylinder('Mirror mount fastener '+str(side),tuple(point+normal*.013),tuple(point+normal*.019),.003,'chrome',segments=12)

def build_center_mount(b,mirror):
    from aurora_enclosure import ceiling_point
    ceiling=Vector(ceiling_point(b.geometry,0,1));ceiling.z-=.018
    b.box('Mirror headliner mounting pad',tuple(ceiling+Vector((0,-.003,0))),(.048,.012,.050),'black',bevel=.002)
    bpy.context.view_layer.update()
    p=mirror.matrix_world@Vector((0,0,.035));head=Vector((p.x,p.z,-p.y))
    b.cylinder('Mirror roof mount',tuple(ceiling+Vector((0,-.008,0))),tuple(head),.007,'black')

def main():
    import argparse,sys,json,hashlib
    from pathlib import Path
    sys.path.insert(0,str(Path(__file__).resolve().parent))
    from vehicle_geometry import VehicleGeometry,VehicleDimensions
    from aurora_cabin_exterior import attach_body_controls
    parser=argparse.ArgumentParser();parser.add_argument('--master',required=True,type=Path);parser.add_argument('--output',required=True,type=Path)
    args=parser.parse_args(sys.argv[sys.argv.index('--')+1:]);source=args.master.resolve();out=args.output.resolve()
    if(out/'Aurora-S1.blend').exists():raise FileExistsError('Mirror correction needs a fresh candidate')
    before=hashlib.sha256(source.read_bytes()).hexdigest();bpy.ops.wm.open_mainfile(filepath=str(source),load_ui=False)
    root=bpy.data.objects['Aurora_S1'];contract=root['vehicle_geometry'].to_dict()
    g=VehicleGeometry(VehicleDimensions(**{k:contract[k]for k in VehicleDimensions.__dataclass_fields__ if k in contract}))
    parts=attach_body_controls(root,g,force_mirrors=True)
    center=next(o for o in root.children_recursive if o.get('native_cockpit_role')=='mirror_center')
    p=center.matrix_world.translation;aim_mirror(center,g,(p.x,p.z,-p.y),(0,p.z,g.cabin_rear_z-35))
    center['mirror_revision']=3;center['mirror_radius']=0.0
    for obj in list(bpy.data.objects):
        if obj.name in ('Mirror roof mount','Mirror headliner mounting pad'):bpy.data.objects.remove(obj,do_unlink=True)
    from aurora_cabin import CabinBuilder
    center_builder=CabinBuilder(bpy.data.objects['Cockpit'],g);build_center_mount(center_builder,center);parts.extend(center_builder.parts)
    from aurora_materials import project_material_uvs
    scales={m.name:1/float(m.get('texture_metres_per_repeat',.1))for m in bpy.data.materials if m.get('texture_metres_per_repeat')}
    project_material_uvs(parts,scales)
    out.mkdir(parents=True,exist_ok=True);bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(out/'Aurora-S1.blend'),compress=False)
    assert hashlib.sha256(source.read_bytes()).hexdigest()==before
    report={'source_sha256':before,'candidate_sha256':hashlib.sha256((out/'Aurora-S1.blend').read_bytes()).hexdigest(),'source_unchanged':True,'new_parts':len(parts)}
    (out/'mirror-build-report.json').write_text(json.dumps(report,indent=2)+'\n');print('AURORA_MIRRORS '+json.dumps(report))

if __name__=='__main__':main()
