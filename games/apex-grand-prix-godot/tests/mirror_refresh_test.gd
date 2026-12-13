extends SceneTree
const Rig=preload("res://scripts/presentation/cockpit_presentation.gd")
var checks:=0
var failures:=0
var sample:={"rpm":0.0,"gear":1,"speed_kmh":0.0,"forward_speed":0.0,"powertrain":{"idle":900.0,"redline":7200.0}}

func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures+=1;push_error(message)

func _initialize() -> void:call_deferred("run")

func add_face(model: Node,role: String,position: Vector3) -> void:
	var pivot:=Node3D.new();pivot.position=position;pivot.set_meta("native_cockpit_role",role);pivot.set_meta("mirror_size",[.24,.08]);model.add_child(pivot)
	var face:=MeshInstance3D.new();face.mesh=QuadMesh.new();face.mesh.size=Vector2(.24,.08);face.set_meta("native_display_surface",true);pivot.add_child(face)

# UPDATE_ONCE is consumed by the real render loop. These synchronous headless
# steps consume the requested pass explicitly, so no GPU or full race is needed.
func advance(rig,frames: int,delta: float) -> Array:
	var counts:=[0,0,0]
	var peak_passes:=0
	for frame in frames:
		rig.tick(sample,delta,true)
		var passes:=0
		for index in rig.mirrors.size():
			var viewport: SubViewport=rig.mirrors[index].viewport
			if viewport.render_target_update_mode==SubViewport.UPDATE_ONCE:
				counts[index]+=1;passes+=1
			viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
		peak_passes=maxi(peak_passes,passes)
	check(peak_passes<=1,"At most one mirror pass is requested in one frame")
	return counts

func run() -> void:
	root.size=Vector2i(960,540);root.unfocusable=true
	var model:=Node3D.new();root.add_child(model)
	add_face(model,"cluster_screen",Vector3(0,-10,0))
	for pair in [["mirror_center",0.0],["mirror_left",-.4],["mirror_right",.4]]:add_face(model,pair[0],Vector3(pair[1],1,0))
	var camera:=Camera3D.new();root.add_child(camera);camera.position=Vector3(0,1,2);camera.look_at(Vector3(0,1,0));camera.current=true;camera.fov=75
	var rig:=Rig.new();root.add_child(rig);rig.main_camera=camera;rig.setup(model,{})
	var counts:=advance(rig,120,1.0/60.0)
	print("MIRROR_REFRESH_COUNTS medium=",counts)
	check(counts.all(func(count):return count>=28 and count<=31),"Each of three visible mirrors receives its own 15Hz schedule")
	check(absi(counts.max()-counts.min())<=1,"The per-frame mirror budget never starves one visible mirror")
	camera.fov=10
	counts=advance(rig,60,1.0/60.0)
	check(counts.all(func(count):return count>=14 and count<=16),"A mirror partly inside the camera view keeps refreshing when its pivot is offscreen")
	camera.fov=75
	var owned_children:=rig.get_child_count()
	var old_sizes:=rig.mirrors.map(func(entry):return entry.viewport.size)
	rig.configure_quality("high")
	check(old_sizes==rig.mirrors.map(func(entry):return entry.viewport.size),"A live quality change keeps existing rendered images until each replacement can draw")
	rig.tick(sample,1./60.,true)
	var resized:=0
	for i in rig.mirrors.size():
		if rig.mirrors[i].viewport.size!=old_sizes[i]:resized+=1
	check(resized==1,"Only the scheduled visible mirror reallocates on the first frame after a quality change")
	counts=advance(rig,120,1.0/60.0)
	print("MIRROR_REFRESH_COUNTS high=",counts)
	check(counts.all(func(count):return count>=38 and count<=41),"High quality refreshes every visible mirror at 20Hz")
	check(rig.mirrors[0].viewport.size.x==768 and rig.mirrors[1].viewport.size.x==512,"High quality increases the actual center and side render detail")
	check(rig.mirrors.all(func(entry):return entry.viewport.msaa_3d==Viewport.MSAA_2X),"Mirror render targets use edge antialiasing")
	check(rig.get_child_count()==owned_children,"Changing quality reuses the existing cameras and viewports")
	check(rig.mirrors.all(func(entry):return entry.camera.far>=200.0),"High quality keeps distant rear traffic in view")
	rig.roles.mirror_right.node.position.x=10.0
	counts=advance(rig,120,1.0/60.0)
	check(counts[0]>=59 and counts[0]<=61 and counts[1]>=59 and counts[1]<=61 and counts[2]==0,"Two visible mirrors share the frame budget at 30 Hz each")
	rig.roles.mirror_right.node.position.x=.4
	advance(rig,90,1.0/20.0)
	counts=advance(rig,40,1.0/20.0)
	print("MIRROR_REFRESH_COUNTS sustained_slow=",counts)
	check(counts.all(func(count):return count>=12 and count<=14) and int(counts[0])+int(counts[1])+int(counts[2])<=40,"At 20 FPS three mirrors share a single reflection pass per frame")
	var requests: int=rig.mirror_render_requests
	rig.tick(sample,.1,true,true)
	check(rig.mirror_render_requests==requests and rig.mirrors.all(func(entry):return entry.viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED),"Pause requests no mirror passes")
	rig.tick(sample,.1,false)
	check(rig.mirror_render_requests==requests and rig.mirrors.all(func(entry):return entry.viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED),"External camera requests no mirror passes")
	camera.look_at(Vector3(0,1,10))
	advance(rig,12,1.0/60.0)
	check(rig.mirror_render_requests==requests,"Offscreen mirrors request no passes")
	camera.look_at(Vector3(0,1,0));rig.tick(sample,1.0/60.0,true)
	check(rig.mirror_render_requests>requests and rig.mirror_render_requests-requests==1,"Returning to a mirror refreshes it promptly within the frame budget")
	rig.shutdown()
	for frame in 2:await process_frame
	check(rig.viewports.is_empty() and rig.get_child_count()==0,"Mirror quality and refresh state retain no resources after teardown")
	var preset:=Rig.new();root.add_child(preset);preset.main_camera=camera;preset.configure_quality("low");preset.setup(model,{})
	counts=advance(preset,120,1.0/60.0)
	check(counts.all(func(count):return count>=23 and count<=25),"A quality preset configured before setup gives each low-quality mirror its own 12Hz schedule")
	check(preset.mirrors[0].viewport.size.x==256 and preset.mirrors[1].viewport.size.x==192,"A preset configured before setup controls the actual allocated render sizes")
	preset.shutdown()
	for frame in 2:await process_frame
	print("MIRROR_REFRESH_TEST ",checks," checks, ",failures," failures")
	quit(failures)
