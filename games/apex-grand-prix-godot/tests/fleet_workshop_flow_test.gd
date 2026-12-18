extends SceneTree
## Exercise the authored roller scene and actual practice/race entry for every
## car by default. Command-line car IDs can narrow the run for iteration.

var checks := 0
var failures := 0

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		push_error(what)
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.profile.path = "user://tests/fleet-workshop-profile.json"
	app.settings_path = "user://tests/fleet-workshop-settings.json"
	app.practice_history_path = "user://tests/fleet-workshop-practice.json"
	app.profile.import_legacy(app.catalog.default_profile.duplicate(true))
	app.opponents = 1
	var fleet: Array = app.catalog.cars.map(func(spec): return str(spec.id))
	var requested := OS.get_cmdline_user_args()
	var cars: Array = fleet if requested.is_empty() else Array(requested)
	check(not cars.is_empty(), "The workshop test must cover at least one car")
	for id: String in cars:
		var index := fleet.find(id)
		check(index >= 0, "Catalog contains requested car: " + id)
		if index < 0:
			continue
		if id not in app.profile.data.ownedCars:
			app.profile.data.ownedCars.append(id)
		app.show_screen("garage")
		await process_frame
		app._view_car(index)
		app._choose_viewed()
		app.show_screen("home")
		check(app.world.current_id == id, "Selected car in paddock: " + id)
		app.show_screen("workshop")
		for section: String in ["engine", "gearing", "suspension", "chassis", "brakes", "vehicle"]:
			app.workshop.section_buttons[section].pressed.emit()
			await process_frame
			var assembly: Node3D = app.world.current_model
			var expected := "res://assets/assemblies/%s/%s.glb" % [id, section]
			var built := (id in ["nord","tempest","pinnacle","kerbside","cinder","volt","stratos","apex-gt"] and section!="vehicle") or (id=="veloce" and section=="gearing") or (id in ["aurora","veloce"] and section=="brakes")
			if built:
				# A kit-only section is assembled on demand. Check the actual
				# source mesh rather than the path of a discarded legacy root.
				var marker: String = {"engine":"R5Crank","gearing":"MeshG6Driven","suspension":"Wishbone1fl","chassis":"Spaceframe","brakes":"SweptTrackF"}[section]
				if id=="kerbside" and section=="engine":marker="KTThrows"
				if id=="stratos" and section=="engine":marker="SRThrows"
				if id=="volt":marker={"engine":"VEFrontRotor","gearing":"VEReduction11","suspension":"Lower1fl","chassis":"VEColdPlate"}.get(section,marker)
				if id=="cinder":marker={"engine":"CNThrows","suspension":"Lower1fl"}.get(section,marker)
				if id=="apex-gt":marker={"engine":"GRThrows","suspension":"Lower1fl","gearing":"MeshG7Driven"}.get(section,marker)
				if id=="pinnacle":marker={"engine":"PVThrows","suspension":"Lower1fl","gearing":"MeshG7Driven"}.get(section,marker)
				if id=="tempest":marker={"engine":"TXThrows","suspension":"Lower1fl","gearing":"MeshG7Driven"}.get(section,marker)
				var piece := assembly.find_child(marker,true,false) as MeshInstance3D
				var source := "res://assets/assemblies/%s/bench-detail.glb::" % id
				check(piece != null and piece.mesh.resource_path.begins_with(source) and app.world.assembly_section == section,
					"Authored workshop kit: %s/%s" % [id, section])
			else:
				check(assembly != null and assembly.scene_file_path == expected and app.world.assembly_section == section,
					"Authored workshop assembly: %s/%s" % [id, section])
		var model: Node3D = app.world.current_model
		if model != null:
			# Model names for displays and pedals differ. Test the common
			# authored cockpit and each vehicle assembly's actual support.
			for parked: VehicleBody3D in model.find_children("dyno-parked","VehicleBody3D",true,false):
				var start := parked.position
				for frame in 6: await physics_frame
				check(parked.freeze and start.is_equal_approx(parked.position),"Fixed roller support: "+id)
			# Cockpit, paint node and mounted height of the hub in metres.
			const ROLLERS = {
				"pinnacle": ["PV05Tub","PV05Jade",.405],
				"kerbside": ["KT06Tub","KT06Purple",.415],
				"cinder": ["CN07Tub","CN07Copper",.405],
				"volt": ["VE08Tub","VE08Mint",.385],
				"apex-gt": ["GT10Tub","GT10Jade",.395],
				"stratos": ["SR09Tub","SR09Jade",.375],
			}
			if id in ROLLERS:
				var mounts: Array = ROLLERS[id]
				var shell := model.find_child("Shell",true,false) as Node3D
				var tub := model.find_child(mounts[0],true,false) as Node3D
				check(shell and tub and shell.global_position.is_equal_approx(tub.global_position) and
						shell.has_node(mounts[1]), id+" body and cabin share the roller rig")
				for corner in ["fl","fr","rl","rr"]:
					var spin := model.find_child("wheel_spin_"+corner,true,false) as Node3D
					check(spin and absf(model.to_local(spin.global_position).y-float(mounts[2]))<.001,
							id+" tyre rests on the rollers: "+corner)
			if id == "tempest":
				var shell := model.find_child("Shell",true,false) as Node3D
				var tub := model.find_child("TX04Tub",true,false) as Node3D
				check(shell and tub and shell.global_position.is_equal_approx(tub.global_position) and
						shell.has_node("TX04Sun"), "Tempest body and cabin share the roller rig")
				for corner in ["fl","fr","rl","rr"]:
					var spin := model.find_child("wheel_spin_"+corner,true,false) as Node3D
					check(spin and absf(model.to_local(spin.global_position).y-.395)<.001,
							"Tempest tyre rests on the rollers: "+corner)
			if id == "veloce":
				var shell := model.find_child("Shell",true,false) as Node3D
				var tub := model.find_child("GT02Tub",true,false) as Node3D
				check(shell and tub and shell.global_position.is_equal_approx(tub.global_position),
						"Veloce cockpit stays aligned on the lifted dyno")
				for corner in ["fl","fr","rl","rr"]:
					var spin := model.find_child("wheel_spin_"+corner,true,false) as Node3D
					check(spin and absf(model.to_local(spin.global_position).y-.385)<.001,
							"Veloce tyre rests on the rollers: "+corner)
				check(model.find_child("GT02Rosso",true,false) != null and model.find_child("GT02Tub",true,false) != null,
						"Veloce uses the same body and interior on the complete vehicle dyno")
			var cockpit := model.find_child("Cockpit", true, false) as Node3D
			var driver_model := model.find_child("Aurora digital cluster" if id == "aurora" else "dyno-platform", true, false) as Node3D
			check(cockpit != null and not cockpit.find_children("*", "MeshInstance3D", true, false).is_empty()
				and driver_model != null and driver_model.is_visible_in_tree(), "Complete authored cabin in workshop: " + id)
		for session: String in ["practice", "race"]:
			if session == "practice":
				app.start_engineering(session)
			else:
				app._start_race()
			var frames := 0
			while is_instance_valid(app.race_view) and is_instance_valid(app.race_view.loading_card) and frames < 300:
				await process_frame
				frames += 1
			var view: Node = app.race_view
			var ready: bool = is_instance_valid(view) and not is_instance_valid(view.loading_card)
			check(ready and view.source_car.id == id and view.session_kind == ("practice" if session == "practice" else ""),
				"Actual session starts in selected car: %s/%s" % [id, session])
			if ready:
				for frame in 8:
					await process_frame
				view.leave("garage")
				await process_frame
	print("FLEET_WORKSHOP_FLOW ", cars, ": ", checks, " checks; ", failures, " failures")
	app.queue_free()
	await create_timer(.25).timeout
	quit(1 if failures else 0)
