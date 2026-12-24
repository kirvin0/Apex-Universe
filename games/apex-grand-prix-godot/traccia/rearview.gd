extends Node
const MirrorPasses=preload("res://scripts/presentation/mirror_passes.gd")
const Graphics=preload("res://scripts/presentation/render_profile.gd")
var mirrors=[]
var slots:Array[Dictionary]=[]
var passes:=MirrorPasses.new()
var source:Environment
var sky:Environment
var tier:=""
var was_active=false

func build(car):
	for sign4 in [0.,1.,-1.]:
		var center=sign4==0.
		var vp=SubViewport.new()
		var aspect:=.0775/.0206 if center else .0825/.042
		vp.size=MirrorPasses.dimensions("medium",center,aspect)
		vp.render_target_update_mode=SubViewport.UPDATE_DISABLED
		vp.positional_shadow_atlas_size=512
		vp.msaa_3d=Viewport.MSAA_2X
		vp.mesh_lod_threshold=3.
		add_child(vp)
		var rear=Camera3D.new()
		vp.add_child(rear)
		var angle:=MirrorPasses.HORIZONTAL_CENTER if center else MirrorPasses.HORIZONTAL_SIDE
		rear.fov=rad_to_deg(2.*atan(tan(deg_to_rad(angle)*.5)/aspect))
		rear.far=2800.
		rear.near=.086
		rear.current=true
		var m=StandardMaterial3D.new()
		m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_texture=vp.get_texture()
		# The reflective face is viewed along +Z: increasing local X already
		# runs from screen-right to screen-left. A second UV flip swaps lanes.
		m.albedo_color=Color(.92,.958,.97)
		m.texture_repeat=false
		m.cull_mode=BaseMaterial3D.CULL_DISABLED
		var pane=MeshInstance3D.new()
		var data=[]
		data.resize(Mesh.ARRAY_MAX)
		var coords=PackedVector3Array([Vector3.ZERO])
		var uv=PackedVector2Array([Vector2(.5,.5)])
		var indices=PackedInt32Array()
		for i in 41:
			var a=i*TAU/40.
			var x=signf(cos(a))*pow(absf(cos(a)),.48 if center else .82)
			var y=signf(sin(a))*pow(absf(sin(a)),.48 if center else .82)
			coords.append(Vector3(x*.0775,y*.0206,0) if center else Vector3(x*.0825,y*.042,0))
			uv.append(Vector2(.5+x*.5,.5-y*.5))
			if i>0:indices.append_array([0,i,i+1])
		data[Mesh.ARRAY_VERTEX]=coords
		data[Mesh.ARRAY_TEX_UV]=uv
		data[Mesh.ARRAY_INDEX]=indices
		pane.mesh=ArrayMesh.new()
		pane.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
		pane.layers=1<<17
		pane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pane.material_override=m
		rear.cull_mask&= ~(1<<17)
		pane.transform=car.mirror_pose(sign4)
		pane.translate_object_local(Vector3.FORWARD*.0016)
		car.add_child(pane)
		pane.visible=false
		mirrors.append([pane,vp,rear,sign4])
		var origin:Vector3=Vector3(0,1.018,-1.91) if center else pane.position+Vector3(.028*sign4,0,-.045)
		var heading:=Vector3(.21*sign4,-.024 if center else -.052,-1.)
		var pose:=Transform3D(Basis.looking_at(heading),origin)
		rear.global_transform=car.global_transform*pose
		slots.append({"role":"mirror_center" if center else "mirror_side","face":pane,
			"viewport":vp,"camera":rear,"target_size":vp.size,"aspect":aspect,"pose":pose,
			"visible":false,"clock":0.,"render_requests":0})

func activate(active:bool):
	if active==was_active:return
	was_active=active
	passes.reset()
	for e in slots:
		e.face.visible=active
		e.visible=false
		e.viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED

func draw_frame(eye:Camera3D,dt:float,level:String,paused:bool):
	if not was_active:return
	if paused:
		for e in slots:e.viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
		return
	var quality:=Graphics.tier("mirror-tier",level)
	if tier!=quality:
		tier=quality
		passes.reset()
		for e in slots:
			e.target_size=MirrorPasses.dimensions(tier,e.role=="mirror_center",e.aspect)
			e.viewport.mesh_lod_threshold=2. if tier=="cinematic" else 3.
	var env:=eye.environment if eye.environment else eye.get_world_3d().environment
	if source!=env:
		source=env
		sky=Graphics.secondary(env)
		for e in slots:e.camera.environment=sky
	if sky and sky!=source:sky.tonemap_exposure=source.tonemap_exposure
	passes.schedule(slots,eye,dt,tier,Graphics.option("mirrors","round"))
	for e in slots:
		if not e.due:continue
		e.camera.far=eye.far
		e.camera.global_transform=e.face.get_parent().global_transform*e.pose
		MirrorPasses.submit(e)
