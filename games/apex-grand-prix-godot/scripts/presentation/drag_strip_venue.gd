extends RefCounted
## Landmark for the quarter-mile finish. Pure scenery: no lights, collisions or changes to race timing.

const QUARTER_MILE := 402.336
const TOWER_CLEARANCE := 8.5 # Leave both original timing boards readable on approach.
const CLEAR_HEIGHT := 7.3
const FACE_Z := 1.12
const INK := Color("16202b")
const STEEL := Color("465767")
const SILVER := Color("8597a5")
const CYAN := Color("64cad8")
const WHITE := Color("eff6f5")
const CONCRETE := Color("77838a")

static func attach(circuit: Node3D, track, quality: String) -> void:
	var station := float(track.drag_start_s) + QUARTER_MILE
	var frame: Dictionary = track.at(station)
	var gantry := Node3D.new()
	gantry.name = "DragQuarterMileGantry"
	gantry.set_meta("finish_station_m", station)
	circuit.add_child(gantry)
	# +Z is the front face of the sign, pointed at the approaching drivers.
	gantry.transform = Transform3D(Basis(Vector3.UP, atan2(float(frame.tx), float(frame.tz)) + PI), Vector3(frame.x, frame.y, frame.z))

	var span := float(track.apron) + TOWER_CLEARANCE
	var detailed := quality in ["medium", "high", "cinematic"]
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		var x: float = side * span
		_box(mesh, Vector3(x, .24, 0), Vector3(3.1, .48, 3.6), CONCRETE)
		_box(mesh, Vector3(x, 4.25, 0), Vector3(1.48, 8.15, 2.45), STEEL)
		_box(mesh, Vector3(x, 4.95, 1.26), Vector3(.74, 6.1, .16), INK)
		_box(mesh, Vector3(x, 4.95, 1.35), Vector3(.15, 5.85, .06), CYAN)
		_box(mesh, Vector3(x, .95, 0), Vector3(1.82, .72, 2.62), INK)
		if detailed:
			for height in [1.65, 3.05, 6.6, 8.1]:
				_box(mesh, Vector3(x, height, 0), Vector3(1.62, .15, 2.6), SILVER)
			var bay := (span - 8.2) / 5.0
			for z in [-.84, .84]:
				for i in 5:
					var a := Vector3(side * (span - i * bay), CLEAR_HEIGHT + .14, z)
					var b := Vector3(side * (span - (i + 1) * bay), CLEAR_HEIGHT + 1.49, z)
					_beam(mesh, a, b, .16, SILVER)
	# Slender profiles at the sides leave the sky visible through the truss.
	for y in [CLEAR_HEIGHT + .15, CLEAR_HEIGHT + 1.55]:
		for z in [-.87, .87]:
			_box(mesh, Vector3(0, y, z), Vector3(span * 2.0, .30, .32), STEEL)
	var center_y := CLEAR_HEIGHT + 1.09
	_box(mesh, Vector3(0, center_y, 0), Vector3(17.3, 2.18, FACE_Z * 2.0), INK)
	for y in [center_y - .95, center_y + .95]:
		_box(mesh, Vector3(0, y, FACE_Z + .025), Vector3(17.05, .095, .055), CYAN)
	# Checkers are physical panels, not emissive cues or new timing lights.
	for side in [-1.0, 1.0]:
		for row in 2:
			for col in 4:
				if (col + row) % 2 == 0:
					_box(mesh, Vector3(side * (5.45 + col * .63), center_y + (row - .5) * .63, FACE_Z + .027), Vector3(.60, .60, .055), WHITE)

	mesh.generate_normals()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = .71
	# All parts use one mesh and draw submission, including the detailed truss.
	mesh.set_material(material)
	var shell := MeshInstance3D.new()
	shell.name = "BatchedSteelAndTrim"
	shell.mesh = mesh.commit()
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.visibility_range_end = 560.0
	gantry.add_child(shell)

	var lettering := Label3D.new()
	lettering.name = "QuarterMileWordmark"
	lettering.text = "1/4 MILE"
	lettering.font = preload("res://scripts/presentation/race_instruments.gd").italic(710)
	lettering.font_size = 104
	lettering.pixel_size = .015
	lettering.outline_size = 0
	lettering.modulate = WHITE
	lettering.double_sided = false
	lettering.position = Vector3(0, center_y, FACE_Z + .06)
	lettering.visibility_range_end = 560.0
	gantry.add_child(lettering)

static func _beam(tool: SurfaceTool, start: Vector3, end: Vector3, width: float, color: Color) -> void:
	var direction := end - start
	var pitch := atan2(-direction.x, direction.y)
	_box(tool, (start + end) / 2.0, Vector3(width, direction.length(), width), color, Basis(Vector3.BACK, pitch))

static func _box(tool: SurfaceTool, center: Vector3, size: Vector3, color: Color, basis := Basis.IDENTITY) -> void:
	var h := size * .5
	var corners := [
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z),
	]
	# Clockwise front faces in Godot; hard normals keep the steel's volume readable.
	tool.set_smooth_group(-1)
	tool.set_color(color)
	for face in [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1], [3, 2, 6, 7], [0, 3, 7, 4], [1, 5, 6, 2]]:
		for i in [0, 1, 2, 0, 2, 3]:
			tool.add_vertex(center + basis * corners[face[i]])
