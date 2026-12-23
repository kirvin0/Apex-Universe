extends SceneTree
var checks := 0
var failures := 0

func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures+=1;push_error(message)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var path := "res://scripts/presentation/cockpit_presentation.gd"
	check(ResourceLoader.exists(path),"Working cockpit presentation adapter exists")
	if not ResourceLoader.exists(path):quit(1);return
	var model := Node3D.new()
	root.add_child(model)
	var originals := {}
	var names := ["cluster_screen","pedal_throttle","pedal_brake","pedal_clutch","shifter","handbrake","mirror_center","mirror_left","mirror_right","cabin_lamp","lights_switch","wipers_switch","lamp_switch","hazard_switch","window_left","window_right","window_switch_left","window_switch_right","wiper_left","wiper_right","fan_dial","temperature_dial","distribution_dial","vent_0"]
	for index in names.size():
		var role: String=names[index]
		var pivot:=Node3D.new()
		pivot.position=Vector3(index*.04,1,0)
		pivot.set_meta("native_cockpit_role",role)
		pivot.set_meta("interaction_size",[.03,.03,.03])
		model.add_child(pivot)
		originals[role]=pivot.transform
		if role=="cluster_screen" or role.begins_with("mirror_"):
			var face:=MeshInstance3D.new()
			face.mesh=QuadMesh.new()
			if role.begins_with("mirror_"):face.rotation.y=PI
			face.set_meta("native_display_surface",true)
			pivot.add_child(face)
	var rig=load(path).new()
	root.add_child(rig)
	check(rig.setup(model,{"id":"fixture"}),"Tagged source controls bind without replacing source geometry")
	var vehicle={"speed_kmh":72.0,"rpm":.4,"gear":3,"forward_speed":20.0,"throttle":1.0,"brake":.65,"handbrake":true,"shift_flash":.1,"thermal":{"coolant":94.0,"oil":102.0},"powertrain":{"idle":900.0,"redline":7200.0}}
	var untouched=vehicle.duplicate(true)
	for frame in 12:rig.tick(vehicle,.1,true,false)
	check(rig.dashboard.readings.speed==72 and rig.dashboard.readings.gear=="3" and rig.dashboard.readings.rpm==3420,"Actual speed/RPM/gear drive the instrument screen, using the native idle-to-redline fraction")
	check(rig.dashboard.readings.coolant==94 and rig.dashboard.readings.oil==102,"Instrument temperatures come from the actual thermal reservoirs")
	check(rig.dashboard.readings.get("scale_max",0)==8000,"7200 RPM redline uses an 8000 RPM dial so its numeric labels and arc agree")
	for role in ["pedal_throttle","pedal_brake","pedal_clutch","shifter","handbrake"]:
		check(not rig.roles[role].node.transform.is_equal_approx(originals[role]),"Working control has an actual posed mesh pivot: "+role)
	check(rig.mirrors.size()==3,"Three source mirrors have separate world cameras")
	check(rig.mirror_render_requests>0 and rig.mirror_render_requests<=36,"Mirror renders are rate-limited and staggered")
	check(rig.activate("window_switch_left"),"Door rocker activates its window")
	check(rig.activate("wipers_switch"),"Wiper switch activates an actual source mechanism")
	check(rig.activate("lights_switch"),"Light switch activates headlights")
	check(rig.activate("lamp_switch"),"Cabin switch activates the overhead light")
	for frame in 12:rig.tick(vehicle,.1,true,false)
	check(rig.roles.window_left.node.position.y<originals.window_left.origin.y-.15,"Door glass really lowers into the card")
	check(not rig.roles.wiper_left.node.transform.is_equal_approx(originals.wiper_left),"Wiper pivots actually sweep")
	check(rig.headlights.all(func(light):return light.visible),"Headlight controls light the real world")
	check(rig.cabin_light.visible,"Ceiling light switches on")
	check(vehicle==untouched,"Cabin presentation never edits driving/thermal state")
	var requests: int=rig.mirror_render_requests
	rig.tick(vehicle,.1,false,false)
	check(rig.viewports.all(func(viewport):return viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED),"No instrument or mirror pass runs outside cockpit mode")
	rig.tick(vehicle,.1,true,true)
	check(rig.viewports.all(func(viewport):return viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED) and rig.mirror_render_requests==requests,"Pause suspends extra renders")
	vehicle.forward_speed=-2.0
	rig.tick(vehicle,.1,true,false)
	check(rig.dashboard.readings.gear=="R","Reverse uses actual signed motion")
	rig.shutdown()
	for frame in 3:await process_frame
	check(rig.viewports.is_empty() and rig.get_child_count()==0,"Teardown releases all owned viewport/light resources")
	rig.shutdown()
	var legacy:=Node3D.new()
	root.add_child(legacy)
	var legacy_rig=load(path).new()
	root.add_child(legacy_rig)
	check(not legacy_rig.setup(legacy,{}) and legacy_rig.get_child_count()==0,"Cars without a cabin contract retain the existing zero-overhead path")
	print("COCKPIT_PRESENTATION_TEST ",checks," checks, ",failures," failures")
	quit(failures)
