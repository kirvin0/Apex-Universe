extends SceneTree
## Exercises the actual full, player and AI exports with the production adapters.
const Geometry=preload("res://scripts/presentation/vehicle_geometry.gd")
const Assets=preload("res://assets/native_assets.gd")
const Cockpit=preload("res://scripts/presentation/cockpit_presentation.gd")
const CONTROLS=["cluster_screen","pedal_throttle","pedal_brake","pedal_clutch","shifter","mirror_center","mirror_left","mirror_right","fan_dial","temperature_dial","distribution_dial","lights_switch","hazard_switch","wipers_switch","wiper_left","wiper_right","paddle_up","paddle_down","vent_center_left","vent_center_right"]
var checks:=0
var failures:=0

func check(value: bool,message: String) -> void:
	checks+=1
	if not value:
		failures+=1
		push_error(message)

func _initialize() -> void:call_deferred("run")

func import_model(path: String) -> Node3D:
	if path.begins_with("res://"):
		var packed:=load(path) as PackedScene
		return packed.instantiate() if packed!=null else null
	var document:=GLTFDocument.new()
	var state:=GLTFState.new()
	return document.generate_scene(state) if document.append_from_file(path,state)==OK else null

func posed(rig,role: String) -> bool:
	return not rig.roles[role].node.transform.is_equal_approx(rig.roles[role].base)

func check_suspension(binding: Dictionary,label: String) -> void:
	var arms: Array=binding.links.filter(func(entry):return entry.data.native_motion=="suspension_link")
	check(arms.size()==20,label+" retains four control-arm tubes and one toe/steering link per corner")
	check(binding.geometry.has("steering_hardpoints"),label+" reads the manufactured rack endpoints")
	if arms.size()!=20 or not binding.geometry.has("steering_hardpoints"):return
	var peak:=0.0
	for travel in [-.055,.065]:
		var opposite: float=.065 if travel<0 else -.055
		for turn in [-45.0,0.0,45.0]:
			var measured:={"fl":travel,"fr":opposite,"rl":opposite,"rr":travel}
			var telemetry:={"steer":deg_to_rad(turn),"wheel_travel":measured,"roadLoad":1.0}
			Geometry.fixture_pose(binding,telemetry,.05,0,true)
			check(binding.steering_reachable,label+" rack reaches %.0f° at %.0f mm"%[turn,travel*1000])
			for tag in measured:
				var solved: Dictionary=Geometry.lower_arm_hub(binding.geometry,tag,measured[tag])
				var pivot: Node3D=binding.corners[tag].pivot
				var actual:=Geometry._relative(pivot,binding.model)
				check(solved.reachable and actual.origin.distance_to(solved.hub)<.0005,label+" real wheel tracks the lower-ball-joint arc "+tag)
			for entry in arms:
				var data: Dictionary=entry.data
				var corner: Dictionary=binding.corners[data.wheel_tag]
				var pose:=Geometry._relative(entry.node,binding.model)
				var motion: Transform3D=pose*entry.base.affine_inverse()
				var hub:=Geometry._relative(corner.pivot,binding.model)
				var wheel_frame: Transform3D=hub*corner.model_base_inverse
				var target_in: Vector3=data.chassis_mount
				var target_out: Vector3=data.wheel_mount+hub.origin-corner.model_base.origin
				if data.get("steer_follows",false):
					target_in.x+=binding.rack_travel
					target_out=wheel_frame*data.wheel_mount
				peak=maxf(peak,(motion*data.rest_start).distance_to(target_in))
				peak=maxf(peak,(motion*data.rest_end).distance_to(target_out))
			check(binding.max_constraint_residual<.0005,label+" rigid arm lengths close under combined travel/steer")
	check(peak<.0005,label+" both actual imported endpoints of every rigid arm stay attached")
	print("VELOCE_LINKS ",label," peak attachment error mm=",peak*1000)

func check_cabin(model: Node3D,spec: Dictionary,label: String) -> void:
	var camera:=Camera3D.new();root.add_child(camera)
	var eye: Dictionary=spec.cockpit.eye
	camera.position=Vector3(eye.x,eye.y,eye.z);camera.near=.06;camera.fov=78
	camera.look_at(camera.position+Vector3(0,-.04,3))
	var rig:=Cockpit.new();root.add_child(rig);rig.main_camera=camera
	var bound: bool=rig.setup(model,spec)
	check(bound,label+" live cockpit binds")
	if not bound:rig.free();camera.free();return
	for role in CONTROLS:check(rig.roles.has(role),label+" retains "+role)
	if not CONTROLS.all(func(role):return rig.roles.has(role)):
		rig.shutdown();rig.free();camera.free();return
	for role in ["cluster_screen","mirror_center","mirror_left","mirror_right"]:
		var face: MeshInstance3D=rig.roles[role].face
		check(face!=null and face.mesh!=null,label+" retained mapped surface "+role)
		if face==null or face.mesh==null:continue
		check(face.mesh.get_surface_count()==1,label+" isolated surface "+role)
		var arrays: Array=face.mesh.surface_get_arrays(0)
		var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
		check(uv.size()==points.size() and not uv.is_empty(),label+" mapped UVs "+role)
	check(rig.mirrors.size()==3,label+" three source mirrors")
	for entry in rig.mirrors:
		check(rig._mirror_projection(entry),label+" mirror projects from real driver eye "+entry.role)
		var face: MeshInstance3D=rig.roles[entry.role].face
		# The renderer binds the live material only on a visible mirror's first refresh.
		var live:=rig.roles[entry.role].get("live_mirror_material") as ShaderMaterial
		check(live!=null,label+" mirror material prepared for "+entry.role)
		if live==null:continue
		var arrays: Array=face.mesh.surface_get_arrays(0)
		var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
		var max_error:=0.0
		check(live.get_shader_parameter("rear_view")==entry.viewport.get_texture(),"Mirror samples its own live camera")
		var scale: Vector2=live.get_shader_parameter("uv_scale")
		var offset: Vector2=live.get_shader_parameter("uv_offset")
		for i in points.size():
			var projected: Vector2=entry.camera.unproject_position(face.global_transform*points[i])/Vector2(entry.viewport.size)
			var mapped:=uv[i]*scale+offset
			max_error=maxf(max_error,projected.distance_to(mapped))
		check(max_error<.006,label+" physically projected scene stays upright and correctly handed on "+entry.role)
	var vehicle:={"speed_kmh":72.0,"rpm":.4,"gear":3,"forward_speed":20.0,"throttle":1.0,"brake":.65,"shift_flash":.1,"thermal":{"coolant":94.0,"oil":102.0},"powertrain":{"idle":720.0,"redline":6900.0}}
	for frame in 12:rig.tick(vehicle,.1,true)
	check(rig.dashboard.readings.speed==72 and rig.dashboard.readings.gear=="3" and rig.dashboard.readings.rpm==3192,label+" drive signals reach actual cluster")
	check(rig.dashboard.readings.coolant==94 and rig.dashboard.readings.oil==102,label+" live temperatures")
	for role in ["pedal_throttle","pedal_brake","pedal_clutch","shifter"]:check(posed(rig,role),label+" movable linkage "+role)
	var drive_position: Transform3D=rig.roles.shifter.node.transform
	vehicle.gear=4;rig.tick(vehicle,.04,true)
	check(posed(rig,"paddle_up") and not posed(rig,"paddle_down"),label+" upshift actuates only right paddle")
	for frame in 24:rig.tick(vehicle,.1,true)
	check(drive_position.is_equal_approx(rig.roles.shifter.node.transform),label+" DCT selector stays in Drive across shifts")
	vehicle.gear=3;rig.tick(vehicle,.04,true)
	check(posed(rig,"paddle_down") and not posed(rig,"paddle_up"),label+" downshift actuates only left paddle")
	for role in ["fan_dial","temperature_dial","distribution_dial","lights_switch","wipers_switch","hazard_switch"]:
		check(rig.activate(role),label+" actual control activates "+role)
	for frame in 6:rig.tick(vehicle,.1,true)
	for vent in ["vent_center_left","vent_center_right"]:
		check(not posed(rig,vent),label+" race controls leave the vents fixed")
	for role in ["fan_dial","temperature_dial","distribution_dial","hazard_switch","wiper_left","wiper_right"]:
		check(posed(rig,role),label+" visibly moves "+role)
	check(not rig.hazard_materials.is_empty() and not rig.headlight_materials.is_empty(),label+" exterior lamps bind to the same cockpit controls")
	check(rig.switches.hazards and rig.headlights[0].visible,label+" lighting controls reach driving presentation")
	rig.tick(vehicle,.1,false)
	check(rig.viewports.all(func(viewport):return viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED),label+" cockpit views idle outside the cabin")
	rig.shutdown();rig.free();camera.free()

func run() -> void:
	var directory:="res://assets/cars"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--assets-dir="):directory=arg.trim_prefix("--assets-dir=")
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var spec: Dictionary=catalog.cars.filter(func(car):return car.id=="veloce")[0]
	for variant in ["full","player","race"]:
		var name: String="veloce"+("" if variant=="full" else "-"+variant)+".glb"
		var model:=import_model(directory+"/"+name)
		check(model!=null,"Actual Veloce imports "+variant)
		if model==null:continue
		root.add_child(model);Assets.apply_source_visibility(model)
		var validation:=Geometry.validate(model,spec)
		check(validation.geometry.authored,variant+" fitted axle dimensions survived export")
		for issue in validation.errors:check(false,variant+" "+str(issue))
		var binding:=Geometry.bind(model,spec)
		Geometry.apply(binding,{"steer":.15,"forward_speed":12.0,"brake":.7,"pitch":0.0,"roll":0.0,"body_drop":0.0},.05)
		for tag in ["fl","fr","rl","rr"]:check(absf(float(binding.corners[tag].phase))>.01,variant+" actual wheel rolls "+tag)
		if variant=="race":
			check(model.find_child("Cockpit",true,false)==null,"AI omits interior")
			check(model.find_children("*","MeshInstance3D",true,false).size()<120,"AI draw budget")
		else:
			check(binding.driver.size()==1,variant+" exactly one hideable driver")
			check(model.find_child("cockpit_steering",true,false)!=null,variant+" steering pivot")
			check_cabin(model,spec,variant)
			check_suspension(binding,variant)
		model.free()
	print("VELOCE_IMPORT_TEST ",checks," checks, ",failures," failures")
	quit(mini(failures,1))
