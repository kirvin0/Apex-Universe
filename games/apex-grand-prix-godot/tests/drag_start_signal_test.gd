extends SceneTree

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func lit_lenses(view: Node) -> Array[int]:
	var lit: Array[int] = []
	for i in view.drag_tree_lamps.size():
		if view.drag_tree_lamps[i].emission_energy_multiplier > 0.0:
			lit.append(i)
	return lit

func run() -> void:
	var local := OS.get_user_data_dir().replace(String.chr(92),"/").to_lower()
	var isolated := OS.get_environment("APEX_ISOLATED_ROOT").replace(String.chr(92),"/").to_lower()
	if not isolated.is_empty() and not local.begins_with(isolated+"/"):
		push_error("Isolated profile not verified; game was not started")
		quit(2)
		return
	var app := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	app.profile.path = "user://tests/drag-start-profile.json"
	app.settings_path = "user://tests/drag-start-settings.json"
	app.profile.import_legacy(app.catalog.default_profile.duplicate(true))
	app.settings.camera = "cockpit"
	app.settings.hud = "minimal"
	app.settings.quality = "low"
	app.settings.reduced_motion = true
	app.show_screen("races")
	check(app.body.find_child("DragSetupRules",true,false) == null, "Circuit setup does not get drag instructions")
	var start_car: String = app.selected_car
	app._select_track("drag-strip")
	var rules := app.body.find_child("DragSetupRules",true,false) as Label
	var controls := app.body.find_child("DragSetupControls",true,false) as Label
	check(rules != null and rules.text.contains("зелёного") and rules.text.contains("штраф"), "Drag setup explains when to launch and what an early launch costs")
	check(controls != null and controls.text.contains("Shift") and controls.text.contains("RB") and controls.text.contains("Ctrl") and controls.text.contains("LB"), "Manual drag setup explains shifts on keyboard and gamepad")
	app.selected_car = "volt"
	app.show_screen("races")
	controls = app.body.find_child("DragSetupControls",true,false) as Label
	check(controls != null and not controls.text.contains("Shift") and controls.text.contains("Одна передача вперёд"), "Volt is not told to shift gears")
	app.selected_car = start_car
	app.opponents = 1
	app._start_race()
	while is_instance_valid(app.race_view) and is_instance_valid(app.race_view.loading_card):
		await process_frame
	var view: Node = app.race_view
	check(view != null and view.sim.settings.mode == "drag","The native free-race entry opens drag mode")
	if view == null or view.sim.settings.mode != "drag":
		app.queue_free()
		await process_frame
		quit(1)
		return
	view.set_process(false)
	_check_drag_venue(view)
	_check_airfield(view)
	_check_runway(view)
	check(view.drag_tree_lamps.size() == 5,"All five authored 3D lenses are controlled")
	check(view.camera_mode == "cockpit" and view.start_panel.is_visible_in_tree() and not view.drag_go_label.visible,"The cockpit gets the countdown even on minimal HUD")
	check(lit_lenses(view).is_empty(),"Before the countdown advances the lenses are dark")
	var message := view.start_panel.get_node_or_null("DragStartMessage") as Label
	check(message != null and message.is_visible_in_tree() and message.text.contains("ЗЕЛЁНОГО"),"Minimal cockpit HUD tells the pilot to wait")

	for expected in range(1,4):
		for tick in 60:
			if view.sim.lights >= expected: break
			view.sim.step(1.0/60)
		view._update_start_signal()
		check(view.sim.state == "countdown" and view.sim.lights == expected and lit_lenses(view) == range(expected),"Only the elapsed ambers light up: %d" % expected)
		view.camera_mode = "hood"
		check(view.start_panel.visible and not view.drag_go_label.visible,"Hood camera shows the same countdown")
		view.camera_mode = "cockpit"
		check(view.start_panel.visible,"Switching back to cockpit keeps the countdown")

	view.sim.step(1.0/60,{"throttle":1.0})
	view._update_start_signal()
	check(view.sim.player.drag_penalty_ms == 1000 and lit_lenses(view) == [0,1,2,4],"A false start lights red without changing the existing penalty")
	check(message != null and message.is_visible_in_tree() and message.text.contains("+1 с"),"The HUD acknowledges the penalty even when the light tree is outside the camera")
	var before_pause: float = view.sim.clock
	view._pause()
	view.sim.step(1.0/60)
	view._update_start_signal()
	check(view.sim.clock == before_pause and not view.start_panel.visible,"Pause freezes simulation and hides the cue")
	view._resume()
	view._update_start_signal()
	check(view.start_panel.visible and not view.drag_go_label.visible,"Resuming the countdown does not jump to go")

	for tick in 100:
		if view.sim.state == "racing": break
		view.sim.step(1.0/60)
	view._update_start_signal()
	check(view.sim.state == "racing" and view.start_panel.is_visible_in_tree() and view.drag_go_label.is_visible_in_tree(),"Green START appears at the real launch tick in the cockpit")
	check(lit_lenses(view) == [3],"Only green lights at go")
	check(message != null and not message.is_visible_in_tree(),"Start cue and penalty do not overlap at green")
	for tick in 75: view.sim.step(1.0/60)
	view._update_start_signal()
	check(not view.start_panel.visible and lit_lenses(view).is_empty(),"The launch cue and 3D lights turn off after the start")
	_drive_quarter_mile(view, false)
	var penalty := view.overlay.find_child("DragFinishPenalty",true,false) as Label
	check(view.results_shown and view.sim.player.finish_time==view.sim.player.drag_raw_time_ms+1000,"Early launch still drives a real full quarter-mile and classification includes exactly one second")
	check(penalty != null and penalty.is_visible_in_tree() and penalty.text.contains("+1 с"),"The finished classification explains the added time")
	view.leave("races")
	await process_frame
	app._start_race()
	while is_instance_valid(app.race_view) and is_instance_valid(app.race_view.loading_card):
		await process_frame
	view = app.race_view
	view.set_process(false)
	view._restart()
	check(view.sim.state == "countdown" and not view.sim.player.false_start and view.start_panel.visible and not view.drag_go_label.visible and lit_lenses(view).is_empty(),"Restart resets the cue, bulbs, and false-start state")
	# Play the actual quarter mile after restarting, including the result
	# transition, instead of only testing the pre-launch presentation.
	var sim = view.sim
	var heard := _drive_quarter_mile(view, true)
	check(sim.player.finished and sim.player.drag_penalty_ms == 0 and sim.player.drag_distance_m >= 402.336
		and sim.player.drag_time_ms > 0 and view.results_shown, "A clean full quarter-mile leads to actual results")
	check(view.overlay.find_child("DragFinishPenalty",true,false) == null,"Clean quarter-mile has no penalty notice")
	var playing := false
	for emitter in view.native_audio.players:
		playing = playing or emitter.playing
	check(heard and not playing and not view.native_audio.race_active, "Finish stops the engine that was playing during the run")
	view.leave("home")
	await process_frame
	app.queue_free()
	# Let Godot drain stopped audio streams before shutting down the test runner.
	await create_timer(0.25).timeout
	print("DRAG START SIGNAL: %d checks; %d failures" % [checks,failures])
	quit(failures)

func _drive_quarter_mile(view: Node, with_audio: bool) -> bool:
	var sim = view.sim
	var heard := false
	for tick in 2200:
		if sim.state == "finished": break
		var input := {}
		if sim.state == "racing":
			input = {"throttle": 1.0, "shift_up": sim.player.rpm > .89 and sim.player.gear < sim.player.powertrain.gears}
		sim.step(1.0/60.0, input)
		if with_audio and sim.state == "racing":
			view.native_audio.update_vehicle(sim.player, sim.cars, 1.0/60.0, {"state": sim.state,
				"lights": sim.lights, "player_finished": sim.player.finished})
			heard = heard or view.native_audio.race_active
	return heard

func _check_drag_venue(view: Node) -> void:
	var gantry := view.find_child("DragQuarterMileGantry",true,false) as Node3D
	check(gantry != null,"The actual drag race loads its quarter-mile landmark")
	if not gantry: return
	var station: float = view.sim.track.drag_start_s + 402.336
	var frame: Dictionary = view.sim.track.at(station)
	check(is_equal_approx(float(gantry.get_meta("finish_station_m")), station) and gantry.position.is_equal_approx(Vector3(frame.x, frame.y, frame.z)),"The landmark is centered over the existing finish stripe")
	check(gantry.basis.z.dot(Vector3(frame.tx, 0, frame.tz)) < -.99,"The sign faces the approaching lanes")
	var shell := gantry.get_node("BatchedSteelAndTrim") as MeshInstance3D
	var wordmark := gantry.get_node("QuarterMileWordmark") as Label3D
	check(wordmark.text == "1/4 MILE" and wordmark.position.z > 1.12,"The wordmark sits on the front face")
	check(shell.mesh.get_surface_count() == 1 and gantry.get_child_count() == 2,"Steel frame and trim cost one mesh surface plus the sign")
	check(gantry.find_children("*","Light3D",true,false).is_empty() and gantry.find_children("*","CollisionObject3D",true,false).is_empty(),"The landmark adds no signal lights or physical obstacles")
	var clear := true
	var vertices: PackedVector3Array = shell.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for p in vertices:
		if absf(p.x) < view.sim.track.apron and p.y < 7.29:
			clear = false
			break
	check(clear,"The added geometry never intrudes on lanes or runoff up to 7.3 m")

func _check_runway(view: Node) -> void:
	var district := view.find_child("RunwayNine",true,false) as Node3D
	check(district != null,"The playable strip has its own spectator and airfield districts")
	if not district: return
	var t = view.sim.track
	var anchor: Dictionary = t.at(t.drag_start_s)
	check(district.position.is_equal_approx(Vector3(anchor.x,anchor.y,anchor.z)) and district.basis.x.dot(Vector3(anchor.tx,0,anchor.tz)) > .999, "Distance boards share the start line and driving direction")
	check(district.find_children("*","Light3D",true,false).is_empty() and district.find_children("*","CollisionObject3D",true,false).is_empty(), "Dressing has no extra start signals or physical obstacles")
	for title in ["RaceControl0","LaunchTerraces0","Apron0","SpeedTrap0","LeftBank0","RightBank0","SandstoneRange","TreeLine0"]:
		check(district.has_node(title),"Missing airfield detail: "+title)
	var groups := district.find_children("*","MultiMeshInstance3D",true,false)
	check(groups.size() <= 30, "Track props are batched by zone and finish")
	var clear := true
	# The dummy rendering server returns identity for every MultiMesh transform.
	if DisplayServer.get_name() != "headless":
		for item: MultiMeshInstance3D in groups:
			var instances := item.multimesh
			for i in instances.instance_count:
				var bounds := instances.get_instance_transform(i) * instances.mesh.get_aabb()
				if bounds.end.x < -t.drag_start_s or bounds.position.x>517. or bounds.end.y<=.01:continue
				if bounds.position.y<7.3 and bounds.position.z < t.apron and bounds.end.z > -t.apron:
					push_error("Runway obstruction in %s at %s"%[item.name,bounds])
					clear=false
					break
		check(clear, "Keep the entire lane and recovery area clear below 7.3 metres")
	var material := view.road_mesh.get_surface_override_material(0) as ShaderMaterial
	check(material != null and material.shader.resource_path.ends_with("drag_launch_pad.gdshader") and is_equal_approx(float(material.get_shader_parameter("launch_station")),t.drag_start_s), "Prepared strips are aligned at the real grid even at low quality")
	var finish := view.find_child("drag-quarter-mile-finish",true,false) as MeshInstance3D
	var paint := finish.get_surface_override_material(0) as ShaderMaterial
	var line:Dictionary=t.at(t.drag_start_s+402.336)
	var metres := Vector2(line.x-anchor.x,line.z-anchor.z).length()
	check(finish.visible and paint!=null and is_equal_approx(float(paint.get_shader_parameter("finish_offset")),metres),"Checker pattern follows the existing surveyed timing stripe")

func _check_airfield(view: Node) -> void:
	var scenery := view.find_child("DragAirfield", true, false) as Node3D
	check(scenery != null and scenery.get_child_count() == 5, "The native track gets staging, midfield, and shutdown airfield scenery")
	if scenery == null:
		return
	check(scenery.find_children("*", "Light3D", true, false).is_empty() and scenery.find_children("*", "CollisionObject3D", true, false).is_empty(), "Airfield dressing must not affect the signal tree or driving physics")
	var track = view.sim.track
	for name in ["PitServiceSheds", "StagingOffice", "MidfieldServiceHangar", "RunoutBoards", "RecoveryBay"]:
		check(scenery.has_node(name), "%s is part of the actual venue" % name)
	for prop: MeshInstance3D in scenery.get_children():
		var clear := true
		var vertices: PackedVector3Array = prop.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for vertex in vertices:
			var point := prop.transform * vertex
			if not track.clear_of_samples(point.x, point.z, track.apron + 1.0):
				clear = false
				break
		check(clear and prop.mesh.get_surface_count() == 1, "%s stays beyond both aprons in a single draw" % prop.name)
	var apron := view.find_child("DragStagingApron", true, false) as MeshInstance3D
	check(apron!=null and apron.mesh.get_surface_count()==1 and apron.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Rear staging yard shares one shadowless draw")
	if apron:
		var frame_zero: Dictionary = track.at(0)
		var behind := true
		for vertex in apron.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var relative: Vector3 = apron.transform * vertex - Vector3(frame_zero.x,frame_zero.y,frame_zero.z)
			if relative.dot(Vector3(frame_zero.tx,0,frame_zero.tz)) > .001: behind=false
		check(behind and apron.get_child_count()==0,"Staging yard stays behind the first playable road sample and has no collision children")
	var signs := scenery.get_node("RunoutBoards") as MeshInstance3D
	var finish: Dictionary = track.at(track.drag_start_s + 402.336)
	var delta := signs.position - Vector3(finish.x, finish.y, finish.z)
	check(delta.dot(Vector3(finish.tx, 0, finish.tz)) > 25.0, "Shutdown boards stand beyond the quarter-mile finish")
	var airfield_ground := view.find_child("infield-terrain-tile", true, false) as MeshInstance3D
	var material := airfield_ground.get_surface_override_material(0) as ShaderMaterial if airfield_ground else null
	check(material != null and material.shader.resource_path.ends_with("drag_airfield_ground.gdshader"), "Existing infield uses the airfield finish without replacing its mesh")
	if material:
		var frame: Dictionary = track.at(track.drag_start_s)
		check(material.get_shader_parameter("strip_origin").is_equal_approx(Vector2(frame.x, frame.z))
			and material.get_shader_parameter("strip_forward").dot(Vector2(frame.tx,frame.tz)) > .99,
			"The painted taxiway follows the airfield beside the race, not the physical road")
