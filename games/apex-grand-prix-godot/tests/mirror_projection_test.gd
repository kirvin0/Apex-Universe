extends SceneTree
const Rig=preload("res://scripts/presentation/cockpit_presentation.gd")
var failures:=0
var checks:=0
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures+=1;push_error(message)
func _initialize() -> void:call_deferred("run")
func face(parent: Node,role: String,where: Vector3,size: Vector2) -> MeshInstance3D:
	var pivot:=Node3D.new();pivot.position=where;pivot.set_meta("native_cockpit_role",role);pivot.set_meta("mirror_size",[size.x,size.y]);parent.add_child(pivot)
	var mesh:=MeshInstance3D.new();var quad:=QuadMesh.new();quad.size=size;mesh.mesh=quad;mesh.set_meta("native_display_surface",true);pivot.add_child(mesh);return mesh
func run() -> void:
	root.size=Vector2i(960,540);root.unfocusable=true
	var model:=Node3D.new();root.add_child(model)
	face(model,"cluster_screen",Vector3(0,-10,0),Vector2(.3,.15))
	face(model,"mirror_center",Vector3(0,1,0),Vector2(.6,.3))
	var camera:=Camera3D.new();root.add_child(camera);camera.position=Vector3(0,1,2);camera.look_at(Vector3(0,1,0));camera.current=true;camera.fov=40;camera.cull_mask=1|16
	var rig:=Rig.new();root.add_child(rig);rig.setup(model,{});rig.main_camera=camera
	var sample:={"rpm":0.0,"gear":1,"speed_kmh":0.0,"forward_speed":0.0,"powertrain":{"idle":900.0,"redline":7200.0}}
	rig.tick(sample,.1,true)
	var mirror: Dictionary=rig.mirrors[0]
	check(mirror.camera.global_position.distance_to(Vector3(0,1,-2))<.001,"Mirror camera uses the reflected driver eye, not a fixed rear-facing camera")
	check(mirror.camera.projection==Camera3D.PROJECTION_FRUSTUM,"Mirror uses the physical aperture rather than an unrelated 43-degree field of view")
	check(absf(float(mirror.viewport.size.x)/mirror.viewport.size.y-2.0)<.015,"Mirror render aspect follows its actual 2:1 glass surface")
	camera.position.x=.15;rig.tick(sample,.1,true)
	check(mirror.camera.global_position.distance_to(Vector3(.15,1,-2))<.001,"Moving the driver's eye changes the reflected origin")
	check(absf(mirror.camera.frustum_offset.x)>.10,"Off-axis frustum retains the mirror aperture when the eye moves sideways")
	# A declared convex radius must broaden the view while retaining the central
	# reflected direction. For p=2m and R=.8m the paraxial virtual distance is 1/3m.
	rig.roles.mirror_center.node.set_meta("mirror_radius",.8)
	rig._mirror_projection(mirror)
	check(mirror.camera.global_position.distance_to(Vector3(.025,1,-1.0/3.0))<.001,"Convex metadata uses its finite virtual image distance instead of the flat mirror eye")
	var broad_marker: Vector2=mirror.camera.unproject_position(Vector3(.8,1,1))
	check(broad_marker.x>0 and broad_marker.x<mirror.viewport.size.x,"Convex mirror includes an adjacent rear marker outside the small flat aperture")
	var blue_point: Vector2=mirror.camera.unproject_position(Vector3(-.24,1,1))
	var red_point: Vector2=mirror.camera.unproject_position(Vector3(.24,1,1))
	check(red_point.x<blue_point.x,"Convex virtual camera retains the horizontal orientation expected by the mirror UV flip")
	rig.roles.mirror_center.node.set_meta("mirror_radius",0.0)
	rig._mirror_projection(mirror)
	check(mirror.camera.global_position.distance_to(Vector3(.15,1,-2))<.001,"Zero curvature preserves the existing flat mirror eye and moving-head behavior")
	if DisplayServer.get_name()!="headless":
		camera.position.x=0;rig.tick(sample,.1,true)
		for pair in [[-.24,Color.BLUE],[.24,Color.RED]]:
			var marker:=MeshInstance3D.new();marker.mesh=BoxMesh.new();marker.mesh.size=Vector3(.12,.12,.08);marker.position=Vector3(pair[0],1,1)
			var material:=StandardMaterial3D.new();material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;material.albedo_color=pair[1];marker.material_override=material;marker.layers=2;root.add_child(marker)
		for frame in 12:
			rig.tick(sample,.1,true)
			await RenderingServer.frame_post_draw
		var capture:=root.get_texture().get_image();var red:=Vector2.ZERO;var blue:=Vector2.ZERO;var rn:=0;var bn:=0
		for y in range(120,420,2):
			for x in range(200,760,2):
				var pixel:=capture.get_pixel(x,y)
				if pixel.r>.6 and pixel.b<.2:red+=Vector2(x,y);rn+=1
				if pixel.b>.6 and pixel.r<.2:blue+=Vector2(x,y);bn+=1
		check(rn>10 and bn>10,"Actual GPU mirror contains both asymmetric scene markers")
		check(rn>0 and bn>0 and red.x/maxi(1,rn)>blue.x/maxi(1,bn),"The physical right red marker stays on the right in the displayed mirror")
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--output="):capture.save_png(arg.trim_prefix("--output="))
	print("MIRROR_PROJECTION_TEST ",checks," checks, ",failures," failures")
	quit(failures)
