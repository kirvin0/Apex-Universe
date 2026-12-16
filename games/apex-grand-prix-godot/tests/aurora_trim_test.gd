extends SceneTree
## Exercise the cockpit swap on the imported driver car at a non-identity pose.
const Rig = preload("res://scripts/presentation/cockpit_presentation.gd")
const Assets = preload("res://assets/native_assets.gd")

var failures := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var model := (load("res://assets/cars/aurora-player.glb") as PackedScene).instantiate() as Node3D
	root.add_child(model)
	model.transform = Transform3D(Basis(Vector3.UP, .87), Vector3(3.0, .35, -3.1))
	Assets.apply_source_visibility(model)
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars[0]
	var state := {"gear":2, "gear_sel":2, "gear_time":.25, "shift_flash":.16, "forward_speed":19.,
		"rpm":.67, "speed_kmh":68., "throttle":.8, "brake":.5, "thermal":{"oil":87., "coolant":94., "brakes":352.}}
	for preview in [true, false]:
		var rig := Rig.new()
		root.add_child(rig)
		rig.preview = preview
		rig.configure_quality("cinematic")
		check(rig.setup(model,spec) and rig.trim and rig.trim.bound, "Trim binds to the imported player car")
		if failures:
			quit(1)
			return
		var trim := rig.trim
		var old := trim.originals.duplicate()
		var skins := trim.replacements.duplicate()
		check(old.size() > 0 and skins.size() == 21, "20 movable or fixed subassemblies plus glass")
		check(rig.linkage.folds.size() == 2, "Stitch and gaiter move together")
		for surface in ["detail","baked_light"]:
			check(trim.material.get_shader_parameter(surface) is Texture2D, "Pack contains " + surface)
		var anchors := {}
		for skin: MeshInstance3D in skins:
			if skin.name != "S1Crystals":
				check(skin.global_transform.is_equal_approx(model.global_transform), "Rest space " + str(skin.name))
			check(skin.mesh.get_surface_count() == 1, "Single surface for " + str(skin.name))
			anchors[str(skin.name)] = skin.get_parent()
		check(anchors.S1Rim == model.find_child("cockpit_steering",true,false), "Rim on steering shaft")
		rig.switches.wipers = 2
		for visible in [true, false, true]:
			rig.tick(state,.06,visible)
			for mesh in old:
				check(mesh.visible != visible, "Low detail visibility " + str(mesh.name))
			for mesh in skins:
				check(mesh.visible == visible, "Close detail visibility " + str(mesh.name))
		for id in ["clutch","brake","throttle","wiper_left","wiper_right"]:
			var entry: Dictionary = rig.roles["pedal_"+id if id in ["clutch","brake","throttle"] else id]
			check(anchors["S1"+id] == entry.node and entry.node.transform != entry.base, "Moving " + id)
		rig.configure_quality("low")
		check(not trim.material.get_shader_parameter("fine"), "No fine relief on low preset")
		rig.shutdown()
		for mesh in old:
			check(mesh.visible, "Cached source restored " + str(mesh.name))
		for mesh in skins:
			check(not is_instance_valid(mesh), "No inspection meshes left on cached car")
		rig.queue_free()
		await process_frame
	model.queue_free()
	await process_frame
	print("AURORA_TRIM_TEST ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
