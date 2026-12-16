extends RefCounted
## Physical pointer, cable and linkage travel for the S1 / 01 cockpit.

const Dashboard = preload("res://scripts/presentation/cockpit_dashboard.gd")
const Thermal = preload("res://scripts/driving/native_thermal.gd")
const NECK := Vector3(0, .067, 0)
const STICK := .132
const SENSORS := {
	"oil_needle": "oil",
	"water_needle": "coolant",
	"brake_needle": "brakes"
}

const GAUGES := {
	"oil_gauge": ["oil", "Температура масла"],
	"water_gauge": ["coolant", "Температура охлаждающей жидкости"],
	"brake_gauge": ["brakes", "Температура тормозов"]
}
var readings: Dictionary = {}
var folds: Array[Dictionary] = []
var previous_slot := 0
var engaged_slot := 0
var last_remaining := 0.0
var duration := 0.0

func bind(boot: Node3D, lever: Node3D) -> void:
	# Batching can change a mesh origin. Project the height of each vertex
	# onto the lever rest axis once. The trim ring itself stays on the tunnel.
	var rest := lever.global_transform.affine_inverse()
	for mesh: MeshInstance3D in boot.find_children("*", "MeshInstance3D", true, false):
		if not mesh.mesh or not mesh.visible: continue
		var m := rest * mesh.global_transform
		var axis := Vector4(m.basis.x.y, m.basis.y.y, m.basis.z.y, m.origin.y) / NECK.y
		for surface in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(surface) as ShaderMaterial
			if not source: continue
			var mat := source.duplicate() as ShaderMaterial
			mesh.set_surface_override_material(surface, mat)
			mat.set_shader_parameter("boot_axis", axis)
			folds.append({"material":mat, "inverse":m.basis.inverse()})

static func slot(gear: int) -> Vector2:
	if gear < 0: return Vector2(-.040, -.025)
	if gear == 0: return Vector2.ZERO
	return Vector2(.020 * (1 - floori((gear - 1) * .5)), .025 if gear % 2 else -.025)

func update(entry: Dictionary, vehicle, gear: int, reverse: bool, dt: float) -> void:
	if dt <= 0.0: return
	var remaining := Dashboard.number(vehicle, "shift_flash")
	var selection := -1 if reverse else gear
	if remaining > 0 and not reverse:
		selection = int(Dashboard.number(vehicle, "gear_sel", gear))
	if remaining > last_remaining or selection != engaged_slot:
		previous_slot = engaged_slot
		engaged_slot = selection
		duration = maxf(remaining + dt, Dashboard.number(vehicle, "gear_time"))
	last_remaining = remaining
	# Leave the old rail, move across the gate, then engage. The native
	# clutch locks the ratio at 72% of its shift. Reverse has its own rail.
	var pos := slot(selection)
	var moving := remaining > 0 and not reverse
	# The Nord has a gated manual override. Automatic clutch swaps do
	# not move the lever out of Drive.
	if entry.node.get_meta("selector_type","")=="dct" and not vehicle.get("manual"):
		pos = Vector2(0,-.020 if reverse else .016 if gear>0 else 0.)
		moving = false
	if moving:
		var old := slot(previous_slot)
		var t := 1.0 - remaining / duration
		pos.x = lerpf(old.x, pos.x, smoothstep(.31, .49, t))
		pos.y = old.y * (1 - smoothstep(.04, .31, t)) + pos.y * smoothstep(.49, .72, t)
	var base: Transform3D = entry.base
	# Z rotation shortens the lever's projection into the longitudinal
	# plane. Account for it even on the outer reverse rail.
	var length_yz := sqrt(STICK * STICK - pos.x * pos.x)
	var target := base * Transform3D(Basis.from_euler(Vector3(asin(pos.y / length_yz), 0,
			-asin(pos.x / STICK))), Vector3.ZERO)
	var node: Node3D = entry.node
	node.transform = target if moving else node.transform.interpolate_with(target, 1 - exp(-27 * dt))
	var neck := (base.basis.inverse() * node.basis) * NECK - NECK
	for fold in folds:
		fold.material.set_shader_parameter("boot_offset", fold.inverse * neck)

func legend(role: String) -> String:
	var info: Array = GAUGES[role]
	var value := Dashboard.number(readings, info[0], NAN)
	return str(info[1]) + ("   ·   " + Dashboard.temperature(value) if is_finite(value) else "")

static func pointer(sensor: String, state) -> float:
	var degrees := Dashboard.number(state, sensor) if state is Dictionary else 0.0
	# Tick 21 of 24 is the first red mark. Match the simulator's fade
	# thresholds exactly, including the much hotter brake circuit.
	var fraction := clampf(degrees * .875 / float(Thermal.HOT[sensor]), 0, 1)
	return lerpf(-.75 * PI, .75 * PI, fraction)
