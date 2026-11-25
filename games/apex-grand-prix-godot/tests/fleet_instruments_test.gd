extends SceneTree
## Actual retained player GLBs and actual per-car drivetrain/sensor state. No saves.
const Rig=preload("res://scripts/presentation/cockpit_presentation.gd")
const Vehicle=preload("res://scripts/driving/native_vehicle.gd")
const Tuning=preload("res://scripts/domain/native_tuning.gd")
const Assets=preload("res://assets/native_assets.gd")
const Geometry=preload("res://scripts/presentation/vehicle_geometry.gd")
const Telemetry=preload("res://scripts/presentation/cockpit_telemetry.gd")
var checks:=0
var failures:=0
var records: Array=[]
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures+=1;push_error(message)
func _initialize() -> void:call_deferred("run")
func run() -> void:
	root.size=Vector2i(1280,800);root.unfocusable=true
	var output:=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
	if not output.is_empty():DirAccess.make_dir_recursive_absolute(output)
	var camera:=Camera3D.new();root.add_child(camera);camera.current=true;camera.near=.06;camera.fov=60
	var environment:=Environment.new();environment.background_mode=Environment.BG_COLOR;environment.background_color=Color("87959d")
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.ambient_light_color=Color.WHITE;environment.ambient_light_energy=.9
	var world_environment:=WorldEnvironment.new();world_environment.environment=environment;root.add_child(world_environment)
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	for spec: Dictionary in catalog.cars:
		var scene:=load("res://assets/cars/%s-player.glb"%spec.id) as PackedScene
		check(scene!=null,"Player asset exists: "+spec.id)
		if scene==null:continue
		var model: Node3D=scene.instantiate();root.add_child(model);Assets.apply_source_visibility(model)
		var binding: Dictionary=Geometry.bind(model,spec)
		for figure in binding.driver:figure.visible=false
		var rig:=Rig.new();root.add_child(rig)
		var bound: bool=rig.setup(model,spec)
		check(bound,"Actual instrument screen binds for "+spec.id)
		if not bound:model.free();rig.free();continue
		var car: Dictionary=spec.duplicate(true);car.powertrain=Tuning.drivetrain(spec,Tuning.factory_setup(spec))
		var vehicle=Vehicle.new(car);vehicle.vz=34.3;vehicle.rpm=.5;vehicle.gear=1 if vehicle.powertrain.electric else 4
		vehicle.thermal.coolant=95.0;vehicle.thermal.oil=108.0
		vehicle.throttle=.65;vehicle.brake=.2;vehicle.progress=1234.0;vehicle.wing_angle=17.0;vehicle.setup.values.frontSplit=35.0
		if not vehicle.electric.is_empty():vehicle.electric.soc=.68;vehicle.electric.packC=46.0
		rig.tick(vehicle,.1,true)
		if spec.id in ["kerbside","cinder","stratos","apex-gt"]:
			check(rig.dashboard.compact and rig.dashboard.style==spec.id,"Model-specific wide face: "+spec.id)
			for role in ["cluster_screen","telemetry_screen","mirror_left","mirror_right","pedal_brake","pedal_throttle","pedal_clutch","shifter"]:
				check(rig.roles.has(role),"Authored cabin binding: "+spec.id+"/"+role)
			check(rig.roles.cluster_screen.face!=rig.roles.telemetry_screen.face,"Independent screens: "+spec.id)
			for role in ["pedal_brake","pedal_throttle"]:
				check(not rig.roles[role].node.transform.is_equal_approx(rig.roles[role].base),"Pedal travels under input: "+spec.id+"/"+role)
		if spec.id == "nord":
			check(rig.dashboard.nord_cluster and rig.dashboard.compact, "Nord uses its wide RS instrument face")
			for role in ["pedal_throttle","pedal_brake","shifter"]:
				check(rig.roles.has(role) and not rig.roles[role].node.transform.is_equal_approx(rig.roles[role].base), "Moving Nord control: "+role)
			check(rig.activate("hazard_switch") and rig.activate("fan_dial"), "Nord switchgear responds to input")
			check(rig.mirrors.size()==3, "Nord has three separately rendered mirrors")
			for mirror in rig.mirrors:
				check(rig._mirror_projection(mirror), "Nord mirror faces the driver's eye: "+mirror.role)
			check(rig.activate("wipers_switch"), "Nord wiper switch starts both blades")
			var tips := {}
			for role in ["wiper_left","wiper_right"]:
				check(rig.roles.has(role), "Nord wiper spindle binds: "+role)
				if not rig.roles.has(role):continue
				var spindle: Node3D=rig.roles[role].node
				var farthest:=Vector3.ZERO
				for child in spindle.find_children("*","MeshInstance3D",true,false):
					for vertex in child.mesh.get_faces():
						var point:=spindle.to_local(child.to_global(vertex))
						if point.length_squared()>farthest.length_squared():farthest=point
				check(farthest.length()>.4, "Nord blade reaches across screen: "+role)
				tips[role]=[farthest,spindle.to_global(farthest)]
			for frame in 6:rig.tick(vehicle,.1,true)
			for role in tips:
				var tip: Vector3=rig.roles[role].node.to_global(tips[role][0])
				check(tip.y>tips[role][1].y+.15 and tip.z<tips[role][1].z-.10, "Nord blade sweeps up the glass: "+role)
		if spec.id == "volt":
			check(rig.dashboard.get_script()==preload("res://scripts/presentation/volt_dashboard.gd"), "Volt electric cluster binds")
			check(rig.mirrors.size()==3, "Volt has three rear views")
			for mirror in rig.mirrors:
				check(rig._mirror_projection(mirror), "Volt mirror projects toward driver: "+mirror.role)
			for role in ["pedal_throttle","pedal_brake","shifter"]:
				check(rig.roles.has(role) and not rig.roles[role].node.transform.is_equal_approx(rig.roles[role].base), "Volt actuator follows input: "+role)
			for role in ["fan_dial","hazard_switch","wipers_switch"]:
				check(rig.activate(role), "Volt switchgear responds: "+role)
			check(rig.roles.has("wiper_left") and rig.roles.has("wiper_right"), "Volt paired blades bind")
		if spec.id == "pinnacle":
			check(rig.dashboard.get_script()==preload("res://scripts/presentation/pinnacle_dashboard.gd"), "V12 analogue cluster is active")
			check(rig.mirrors.size()==3, "V12 mirror surfaces remain independent")
			for mirror in rig.mirrors:
				check(rig._mirror_projection(mirror), "V12 mirror faces the driver: "+mirror.role)
			for role in ["pedal_throttle","pedal_brake","shifter"]:
				check(rig.roles.has(role) and not rig.roles[role].node.transform.is_equal_approx(rig.roles[role].base), "V12 actuator follows input: "+role)
			for role in ["fan_dial","temperature_dial","distribution_dial","hazard_switch"]:
				check(rig.activate(role), "V12 console control responds: "+role)
		if spec.id == "tempest":
			check(rig.dashboard.compact and rig.mirrors.size()==3, "Tempest instruments and mirrors bind")
			for mirror in rig.mirrors:
				check(rig._mirror_projection(mirror), "Tempest mirror projects toward driver: "+mirror.role)
			for role in ["pedal_throttle","pedal_brake","shifter"]:
				check(rig.roles.has(role) and not rig.roles[role].node.transform.is_equal_approx(rig.roles[role].base), "Tempest moving control: "+role)
			check(rig.activate("fan_dial") and rig.activate("hazard_switch"), "Tempest switchgear responds")
		var auxiliary_face: MeshInstance3D
		var auxiliary_original: Material
		if Telemetry.LEGACY.has(spec.id):
			check(is_instance_valid(rig.auxiliary_view),"Actual secondary telemetry surface binds independently: "+spec.id)
			if is_instance_valid(rig.auxiliary_view):
				auxiliary_face=rig.roles.telemetry_screen.face;auxiliary_original=rig.roles.telemetry_screen.original_material
				var aux: Dictionary=rig.auxiliary_dashboard.readings
				check(aux.gas==65 and aux.brake==20 and is_equal_approx(aux.km,1.234)and aux.wing==17 and aux.front==35,"Secondary screen reads real pedals/distance/wing/drive split: "+spec.id)
		var readings: Dictionary=rig.dashboard.readings
		check(readings.speed==123 and readings.gear==str(vehicle.gear),"Actual speed/gear are live: "+spec.id)
		check(readings.rpm==roundi(vehicle.powertrain.idle+.5*(vehicle.powertrain.redline-vehicle.powertrain.idle)),"Engine-specific RPM conversion: "+spec.id)
		check(readings.redline==vehicle.powertrain.redline,"Engine-specific redline: "+spec.id)
		check(readings.coolant==95 and readings.oil==108,"Independent sensor reservoirs: "+spec.id)
		check(rig.dashboard.car_title==str(spec.name).to_upper(),"Instrument identity matches actual car: "+spec.id)
		if vehicle.powertrain.electric:check(readings.electric and readings.battery==68 and readings.pack==46,"Actual battery data on electric car: "+spec.id)
		vehicle.vz=-12.0;vehicle.rpm=.8;vehicle.thermal.coolant=102.0;vehicle.thermal.oil=119.0;vehicle.throttle=.15;vehicle.brake=.7
		rig.tick(vehicle,.1,true)
		check(readings.speed==43 and readings.gear=="R" and readings.coolant==102 and readings.oil==119,"Changing direction and temperature updates the same screen: "+spec.id)
		if is_instance_valid(rig.auxiliary_view):check(rig.auxiliary_dashboard.readings.gear=="R"and is_equal_approx(rig.auxiliary_dashboard.readings.gas,15)and is_equal_approx(rig.auxiliary_dashboard.readings.brake,70),"Secondary values change with the primary instead of remaining parked: "+spec.id)
		var record: Dictionary={"id":spec.id,"name":spec.name,"redline":readings.redline,"rpm":readings.rpm,"speed":readings.speed,"gear":readings.gear,"electric":readings.electric,"screen_size":[rig.dashboard_view.size.x,rig.dashboard_view.size.y]}
		if DisplayServer.get_name()!="headless":
			for frame in 3:await RenderingServer.frame_post_draw
			var image: Image=rig.dashboard_view.get_texture().get_image()
			var bright:=0
			for y in range(0,image.get_height(),4):
				for x in range(0,image.get_width(),4):
					var pixel:=image.get_pixel(x,y)
					if pixel.r+pixel.g+pixel.b>.7:bright+=1
			check(bright>15,"Actual GPU instrument image contains text: "+spec.id)
			if not output.is_empty():image.save_png(output+"/"+spec.id+"-screen.png")
		var face: MeshInstance3D=rig.roles.cluster_screen.face
		var original=rig.roles.cluster_screen.original_material
		if DisplayServer.get_name()!="headless":
			await inspect_display(camera,face,spec.cockpit.eye,spec.id,output)
			if is_instance_valid(rig.auxiliary_view):
				var auxiliary_image: Image=rig.auxiliary_view.get_texture().get_image()
				var lit:=0
				for y in range(0,auxiliary_image.get_height(),4):
					for x in range(0,auxiliary_image.get_width(),4):
						var pixel:=auxiliary_image.get_pixel(x,y)
						if pixel.r+pixel.g+pixel.b>.7:lit+=1
				check(lit>15,"Actual GPU secondary display contains live graphics: "+spec.id)
				if not output.is_empty():auxiliary_image.save_png(output+"/"+spec.id+"-aux-screen.png")
				await inspect_display(camera,auxiliary_face,spec.cockpit.eye,spec.id+"-aux",output)
		rig.tick(vehicle,.1,false)
		check(rig.viewports.all(func(viewport):return viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED),"All primary/secondary screens stop outside the cockpit: "+spec.id)
		rig.shutdown();check(face.material_override==original,"Race cleanup restores original mesh material: "+spec.id)
		if auxiliary_face!=null:check(auxiliary_face.material_override==auxiliary_original,"Secondary cleanup restores original source material: "+spec.id)
		records.append(record);rig.free();model.free()
		await process_frame
	if not output.is_empty():
		var file:=FileAccess.open(output+"/instruments.json",FileAccess.WRITE);file.store_string(JSON.stringify({"checks":checks,"failures":failures,"cars":records},"  "))
	print("FLEET_INSTRUMENTS_TEST ",checks," checks, ",failures," failures")
	quit(failures)

func inspect_display(camera: Camera3D,face: MeshInstance3D,eye: Dictionary,id: String,output: String) -> void:
	camera.position=Vector3(eye.x,eye.y,eye.z)
	camera.look_at(face.global_transform*face.mesh.get_aabb().get_center())
	var live: Material=face.material_override
	var witness:=StandardMaterial3D.new();witness.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;witness.albedo_color=Color.MAGENTA
	face.material_override=witness
	for frame in 3:await RenderingServer.frame_post_draw
	var witness_image:=root.get_texture().get_image()
	var pixel:=witness_image.get_pixel(witness_image.get_width()/2,witness_image.get_height()/2)
	check(pixel.r>.5 and pixel.b>.4 and pixel.g<.4,"Actual screen is physically visible from this car's driver eye: "+id)
	var chart:=Image.create(8,8,false,Image.FORMAT_RGBA8);chart.fill(Color.BLUE)
	chart.fill_rect(Rect2i(0,0,8,4),Color.RED)
	var chart_material: StandardMaterial3D=live.duplicate();chart_material.albedo_texture=ImageTexture.create_from_image(chart)
	face.material_override=chart_material
	for frame in 3:await RenderingServer.frame_post_draw
	var chart_capture:=root.get_texture().get_image()
	var arrays: Array=face.mesh.surface_get_arrays(0)
	var normal: Vector3=(face.global_basis.inverse().transposed()*(arrays[Mesh.ARRAY_NORMAL]as PackedVector3Array)[0]).normalized()
	var up: Vector3=(Vector3.UP-normal*Vector3.UP.dot(normal)).normalized()
	var low:=INF;var high:=-INF
	for point: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		var height: float=(face.global_transform*point).dot(up);low=minf(low,height);high=maxf(high,height)
	var center: Vector3=face.global_transform*face.mesh.get_aabb().get_center()
	var colors: Array=[]
	for direction in [1,-1]:
		var logical: Vector2=camera.unproject_position(center+up*(high-low)*.25*direction)
		var point: Vector2=logical/root.get_visible_rect().size*Vector2(chart_capture.get_size())
		colors.append(chart_capture.get_pixel(clampi(roundi(point.x),0,chart_capture.get_width()-1),clampi(roundi(point.y),0,chart_capture.get_height()-1)))
	check(colors[0].r>.5 and colors[0].b<.3 and colors[1].b>.5 and colors[1].r<.3,"Live instrument texture is upright on the physical glass: "+id)
	face.material_override=live
	for frame in 3:await RenderingServer.frame_post_draw
	if not output.is_empty():root.get_texture().get_image().save_png(output+"/"+id+"-cockpit.png")
