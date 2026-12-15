extends SceneTree
## Actual exported cabin, production pedal animation and visible console controls.
const Rig=preload("res://scripts/presentation/cockpit_presentation.gd")
const Assets=preload("res://assets/native_assets.gd")
var checks:=0
var failures:=0
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures+=1;push_error(message)
func _initialize() -> void:call_deferred("run")
func run() -> void:
	var assets:=""
	var output:=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--assets-dir="):assets=arg.trim_prefix("--assets-dir=")
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
	var world:=Node3D.new();root.add_child(world)
	var model: Node3D
	if assets.is_empty():model=(load("res://assets/cars/aurora-player.glb") as PackedScene).instantiate()
	else:
		var document:=GLTFDocument.new();var state:=GLTFState.new()
		if document.append_from_file(assets+"/aurora-player.glb",state)!=OK:quit(2);return
		model=document.generate_scene(state)
	world.add_child(model);Assets.apply_source_visibility(model)
	var rig:=Rig.new();world.add_child(rig)
	check(rig.setup(model,{}),"Actual exported cabin binds to production adapter")
	var vehicle:={"throttle":0.0,"brake":0.0,"shift_flash":0.0,"rpm":0.0,"gear":1,"forward_speed":0.0,"speed_kmh":0.0,"powertrain":{"idle":900,"redline":7200}}
	var report:={"pedals":[],"controls":[]}
	var initial_switches: Dictionary=rig.switches.duplicate(true)
	for role in ["pedal_throttle","pedal_brake","pedal_clutch"]:
		check(rig.roles.has(role),"Retained moving pedal "+role)
		if not rig.roles.has(role):continue
		var entry: Dictionary=rig.roles[role]
		var limit: float=Rig.data(entry.node,"cockpit_travel",0.0)
		check(absf(limit)>.1,"Authored travel survives GLB export: "+role)
		var lowest:=INF
		var meshes: Array=entry.node.find_children("*","MeshInstance3D",true,false)
		check(not meshes.is_empty(),"Moving group contains the actual arm and pad: "+role)
		for step in 13:
			var fraction:=float(step)/12.0
			vehicle.throttle=fraction if role=="pedal_throttle"else 0.0
			vehicle.brake=fraction if role=="pedal_brake"else 0.0
			vehicle.shift_flash=1.0 if role=="pedal_clutch"and step>0 else 0.0
			# Clutch input is discrete; its production easing still reaches its authored limit.
			for frame in 90:rig.tick(vehicle,1.0/60.0,false)
			var expected:=limit*(1.0 if role=="pedal_clutch"and step>0 else fraction)
			check(absf(entry.node.rotation.x-expected)<.001,"Production pedal reaches requested position "+role+"/"+str(step))
			for mesh: MeshInstance3D in meshes:
				for surface in mesh.mesh.get_surface_count():
					var points: PackedVector3Array=mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
					for point in points:lowest=minf(lowest,(mesh.global_transform*point).y)
		check(lowest>=.284,"Actual posed pedal stays at least 10mm above finished floor: "+role)
		report.pedals.append({"role":role,"minimum_y":lowest,"floor_y":.274,"travel":limit})
	vehicle.throttle=0.0;vehicle.brake=0.0;vehicle.shift_flash=0.0
	for frame in 90:rig.tick(vehicle,1.0/60.0,false)
	var camera:=Camera3D.new();world.add_child(camera);camera.current=true;camera.near=.02;camera.fov=70
	camera.position=Vector3(.35,1.15,-.32);rig.main_camera=camera
	var rendered:=DisplayServer.get_name()!="headless"
	if rendered:
		root.size=Vector2i(1280,800);root.unfocusable=true
		var environment:=Environment.new();environment.background_mode=Environment.BG_COLOR;environment.background_color=Color("353d46")
		environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.ambient_light_color=Color.WHITE;environment.ambient_light_energy=.8
		var env:=WorldEnvironment.new();env.environment=environment;world.add_child(env)
		var light:=OmniLight3D.new();light.position=Vector3(.2,1.2,-.15);light.omni_range=3;light.light_energy=.6;world.add_child(light)
		if not output.is_empty():DirAccess.make_dir_recursive_absolute(output)
	for pair in [["fan_dial","fan"],["distribution_dial","distribution"],["temperature_dial","temperature"],["lights_switch","lights"],["wipers_switch","wipers"],["lamp_switch","lamp"],["hazard_switch","hazards"]]:
		var role: String=pair[0]
		check(rig.roles.has(role),"Actual retained console control "+role)
		if not rig.roles.has(role):continue
		var node: Node3D=rig.roles[role].node
		camera.look_at(node.global_position);camera.force_update_transform()
		var before=rig.panel.fraction(role) if role in rig.panel.DIALS else rig.switches[pair[1]]
		check(rig.interact(camera,camera.unproject_position(node.global_position)),"Projected driver click reaches "+role)
		var after=rig.panel.fraction(role) if role in rig.panel.DIALS else rig.switches[pair[1]]
		check(after!=before,"Projected click changes the correct function "+role)
		var visible_pixels:=-1
		if rendered:
			var originals:={}
			var witness:=StandardMaterial3D.new();witness.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;witness.albedo_color=Color.MAGENTA
			for part: MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):originals[part]=part.material_override;part.material_override=witness
			for frame in 3:await RenderingServer.frame_post_draw
			var image:=root.get_texture().get_image();visible_pixels=0
			for y in range(image.get_height()/2-12,image.get_height()/2+13):
				for x in range(image.get_width()/2-12,image.get_width()/2+13):
					var p:=image.get_pixel(x,y)
					if p.r>.5 and p.b>.4 and p.g<.4:visible_pixels+=1
			check(visible_pixels>=3,"Actual rendered control face is visible through complete cabin: "+role)
			for part in originals:part.material_override=originals[part]
		report.controls.append({"role":role,"visible_pixels":visible_pixels})
	if rendered and not output.is_empty():
		rig.switches=initial_switches
		for name in ["pedals-released","pedals-pressed","footwell-released","footwell-pressed","console","driver"]:
			vehicle.throttle=1.0 if name.ends_with("pressed")else 0.0;vehicle.brake=vehicle.throttle;vehicle.shift_flash=vehicle.throttle
			for frame in 90:rig.tick(vehicle,1.0/60.0,true)
			camera.position=Vector3(.35,.57,-.12)if name.begins_with("footwell")else Vector3(.35,1.15,-.32)
			camera.look_at(Vector3(.38,.34,.48)if name.begins_with("pedals")or name.begins_with("footwell")else Vector3(0,.69,.44)if name=="console"else Vector3(.20,.88,.58))
			for frame in 3:await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(output+"/"+name+".png")
	report.checks=checks;report.failures=failures;report.rendered=rendered
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output);var file:=FileAccess.open(output+"/controls.json",FileAccess.WRITE);file.store_string(JSON.stringify(report,"  "))
	rig.shutdown()
	print("CONTROL_CLEARANCE_TEST ",JSON.stringify(report))
	quit(failures)
