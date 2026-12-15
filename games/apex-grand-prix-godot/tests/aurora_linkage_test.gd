extends SceneTree
## Inspect the moving anchors in the imported game asset, including the
## shader's deformation coordinates, not only the mathematical targets.
const Rig = preload("res://scripts/presentation/cockpit_presentation.gd")
const Linkage = preload("res://scripts/presentation/aurora_linkage.gd")
const Thermal = preload("res://scripts/driving/native_thermal.gd")
const Assets = preload("res://assets/native_assets.gd")

var failures := 0
var checks := 0

func check(result: bool, message: String) -> void:
	checks += 1
	if not result:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var model := (load("res://assets/cars/aurora-player.glb") as PackedScene).instantiate() as Node3D
	root.add_child(model)
	model.transform = Transform3D(Basis(Vector3.UP, .87), Vector3(3.0, .35, -3.1))
	Assets.apply_source_visibility(model)
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars[0]
	var rig := Rig.new()
	root.add_child(rig)
	check(spec.id == "aurora" and rig.setup(model, spec), "Aurora binds to the driving adapter")
	check(rig.linkage != null and rig.linkage.folds.size() >= 2, "Shaft, leather boot and stitch geometry are coupled")
	for role in ["shift_boot", "shifter", "oil_needle", "water_needle", "brake_needle"]:
		check(rig.roles.has(role), "Model retains " + role)
	if failures:
		quit(1)
		return
	var state := {"gear":2, "gear_sel":2, "forward_speed":20.0, "rpm":.53, "shift_flash":0.0,
			"gear_time":.25, "brake":0.0, "throttle":0.0, "thermal":Thermal.create()}
	var lever: Node3D = rig.roles.shifter.node
	var neutral: Transform3D = rig.roles.shifter.base
	var origin: Transform3D = rig.roles.shift_boot.node.transform
	var mat: ShaderMaterial = rig.linkage.folds[0].material
	for f in 20: rig.tick(state, .05, false)
	for key in Linkage.SENSORS:
		var sensor: String = Linkage.SENSORS[key]
		var at_idle: float = rig.roles[key].value
		state.thermal[sensor] = Thermal.HOT[sensor]
		for f in 24: rig.tick(state, .05, false)
		check(is_equal_approx(rig.roles[key].value, .5625 * PI), "Red zone agrees with physics for " + sensor)
		check(rig.roles[key].value > at_idle, sensor + " pointer responds to heat")
		var before: Transform3D = rig.roles[key].node.transform
		state.thermal[sensor] = -12.0
		rig.tick(state, .1, false, true)
		check(before == rig.roles[key].node.transform, sensor + " stays still on pause")
		for f in 24: rig.tick(state, .05, false)
		check(is_equal_approx(rig.roles[key].value, -.75 * PI), sensor + " cold end stop")
	var scale := rig.roles.oil_needle.node as Node3D
	var pointer := scale.transform
	var ring: Transform3D = rig.roles.fan_spindle.node.transform
	rig.activate("fan_dial", 1)
	for f in 12: rig.tick(state, .05, false)
	check(pointer.is_equal_approx(scale.transform), "Brake balance knob is independent of the oil needle")
	check(not ring.is_equal_approx(rig.roles.fan_spindle.node.transform), "Outer ring follows its adjustment")
	state.gear_sel = 3
	for step in range(1, 26):
		state.shift_flash = (.25 - step * .01)
		if step == 18: state.gear = 3
		rig.tick(state, .01, false)
		var tip := (neutral.affine_inverse() * lever.transform) * Vector3.UP * .132
		if step >= 8 and step <= 12:
			check(absf(tip.z)<.0001, "The lever crosses via neutral")
		if step == 10:
			check(tip.x > .003 and tip.x < .017, "Selector is between the 1/2 and 3/4 rails")
			check(absf(rig.roles.pedal_clutch.value)>.08, "Clutch moves during disengagement")
		check(origin == rig.roles.shift_boot.node.transform, "Base trim stays fixed")
		var neck := (neutral.affine_inverse() * lever.transform) * Linkage.NECK - Linkage.NECK
		for fold in rig.linkage.folds:
			var offset: Vector3 = fold.material.get_shader_parameter("boot_offset")
			check(offset.is_equal_approx(fold.inverse * neck), "Leather and thread follow the ferrule")
	check(mat.get_shader_parameter("boot_axis") != Vector4.ZERO, "Per-vertex height deformation is bound")
	for slot in [-1, 0, 1, 2, 3, 4, 5, 6]:
		state.gear = maxi(slot,0)
		state.gear_sel = state.gear
		state.forward_speed = -2.0 if slot < 0 else 0.0
		for f in 18: rig.tick(state, .05, false)
		var p := (neutral.affine_inverse() * lever.transform) * Vector3.UP * .132
		check(Vector2(p.x,p.z).distance_to(Linkage.slot(slot)) < .001, "Lever travel at slot " + str(slot))
	var rest: Transform3D = rig.roles.shifter.base
	rig.shutdown()
	check(lever.transform == rest and rig.linkage == null, "Cached showroom restores lever and releases bindings")
	model.queue_free()
	rig.queue_free()
	await process_frame
	print("AURORA_LINKAGE_TEST ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)
