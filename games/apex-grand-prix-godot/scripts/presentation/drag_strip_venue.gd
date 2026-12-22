extends RefCounted
## Airfield and quarter-mile finish scenery: no lights, collisions or changes to race timing.

const AIRFIELD_GROUND = preload("res://scripts/presentation/drag_airfield_ground.gdshader")
const QUARTER_MILE := 402.336
const RUNOUT_METRES := 449.0
const TOWER_CLEARANCE := 8.5 # Leave both original timing boards readable on approach.
const CLEAR_HEIGHT := 7.3
const FACE_Z := 1.12
const INK := Color("16202b")
const STEEL := Color("465767")
const SILVER := Color("8597a5")
const CYAN := Color("ff682e")
const WHITE := Color("eff6f5")
const CONCRETE := Color("77838a")

static func attach(circuit: Node3D, track, quality: String) -> void:
	_dress_airfield(circuit, track, quality)
	preload("res://scripts/presentation/drag_raceway.gd").new().build(circuit, track, quality)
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
	preload("res://scripts/presentation/render_profile.gd").soften_scenery(shell)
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
	preload("res://scripts/presentation/render_profile.gd").soften_scenery(lettering)
	gantry.add_child(lettering)


static func _dress_airfield(circuit: Node3D, track, quality: String) -> void:
	var land := ShaderMaterial.new()
	land.shader = AIRFIELD_GROUND
	land.set_shader_parameter("gravel", preload("res://assets/tracks/sierra-alta-stone-grain.png"))
	land.set_shader_parameter("fine_gravel", quality in ["high", "cinematic"])
	var staging: Dictionary = track.at(track.drag_start_s)
	land.set_shader_parameter("strip_origin", Vector2(staging.x, staging.z))
	land.set_shader_parameter("strip_forward", Vector2(staging.tx, staging.tz).normalized())
	for candidate: MeshInstance3D in circuit.find_children("*", "MeshInstance3D", true, false):
		if candidate.name in ["Mesh_006", "Mesh_007", "Mesh_026", "Mesh_027"] or str(candidate.name).begins_with("infield-terrain-tile"):
			candidate.set_surface_override_material(0, land)

	var decor := Node3D.new()
	decor.name = "DragAirfield"
	circuit.add_child(decor)
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.vertex_color_is_srgb = true
	finish.roughness = .86
	finish.metallic_specular = .19
	_staging_apron(circuit,track,finish)
	var garage := SurfaceTool.new()
	garage.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Pit-side workshop at the start; all detail is outside the actual apron.
	_box(garage, Vector3(0, .4, 0), Vector3(20, 1.2, 39), CONCRETE)
	_box(garage, Vector3(1, 3.4, 0), Vector3(17, 6.7, 37), STEEL)
	_box(garage, Vector3(1, 7.0, 0), Vector3(18, .64, 38), INK)
	_box(garage, Vector3(-2, 7.55, 0), Vector3(8, .76, 35), Color("626d71"))
	_box(garage, Vector3(-7.75, 5.39, 0), Vector3(.35, .39, 36), CYAN)
	for z: float in [-13.2, -4.4, 4.4, 13.2]:
		_box(garage, Vector3(-7.62, 2.45, z), Vector3(.24, 3.8, 6.55), INK)
		_box(garage, Vector3(-7.79, 2.5, z), Vector3(.10, 3.2, 5.85), Color("707d7a"))
		if quality != "low":
			for rail: float in [1.4, 1.92, 2.44, 2.96, 3.48]:
				_box(garage, Vector3(-7.86, rail, z), Vector3(.08, .045, 5.85), STEEL)
		_box(garage, Vector3(-8.8, 4.55, z), Vector3(2.2, .22, 7.15), STEEL)
	_add_scenery(decor, garage, finish, "PitServiceSheds", _roadside(track, track.drag_start_s + 40.0, 35.0, true), 470.0)

	# Shutdown markers stand beyond the quarter mile. They are static and
	# never borrow the timing tree's red/amber/green signal.
	var marker := SurfaceTool.new()
	marker.begin(Mesh.PRIMITIVE_TRIANGLES)
	var amber := Color("e4b571")
	for side: float in [-1.0, 1.0]:
		var x: float = side * (track.apron + 3.9)
		_box(marker, Vector3(x, .92, 0), Vector3(.32, 1.84, .32), STEEL)
		_box(marker, Vector3(x, 2.2, 0), Vector3(2.1, 1.15, .16), INK)
		for slant: float in [-.58, -.02, .54]:
			_box(marker, Vector3(x + slant, 2.2, .11), Vector3(.21, .82, .045), amber, Basis(Vector3.BACK, side * .43))
	_add_scenery(decor, marker, finish, "RunoutBoards", _roadside(track, track.drag_start_s + RUNOUT_METRES, 0.0, true), 270.0)


	# Landmarks carry the airfield from registration through the taxiway to
	# the recovery bay. Distance-culled and never lit like timing signals.
	var staging_office := SurfaceTool.new()
	staging_office.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(staging_office, Vector3(0,.35,0), Vector3(8.9,.8,15.2), CONCRETE)
	_box(staging_office, Vector3(0,2.2,-2.05), Vector3(7.5,3.8,9.3), STEEL)
	_box(staging_office, Vector3(0,4.27,-1.47), Vector3(9.6,.41,14.6), INK)
	_box(staging_office, Vector3(3.83,2.62,-1.88), Vector3(.21,1.3,7.11), Color("728b90"))
	_box(staging_office, Vector3(3.99,3.67,-1.88), Vector3(.18,.22,7.30), CYAN)
	for z in [-6.4,1.55,5.63]:
		_box(staging_office, Vector3(3.99,2.22,z), Vector3(.25,4.02,.27), INK)
	_add_scenery(decor, staging_office, finish, "StagingOffice", _roadside(track, track.drag_start_s + 63.0, -28.0, true), 270.0)

	var midfield := SurfaceTool.new()
	midfield.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(midfield, Vector3(0,.38,0), Vector3(9.3,.75,18.3), CONCRETE)
	_box(midfield, Vector3(0,2.33,-2.4), Vector3(8.4,4.2,12.5), Color("697e81"))
	_box(midfield, Vector3(0,4.57,-1.1), Vector3(9.2,.39,15.3), INK)
	_box(midfield, Vector3(-4.37,2.0,-3.15), Vector3(.18,2.75,7.5), STEEL)
	_box(midfield, Vector3(-4.52,3.80,-3.15), Vector3(.18,.30,7.65), CYAN)
	_box(midfield, Vector3(1.45,5.68,-2.02), Vector3(.32,1.98,.32), SILVER)
	_box(midfield, Vector3(1.45,6.63,-2.02), Vector3(5.0,.22,.21), INK)
	for z in [4.23,7.6]:
		_box(midfield, Vector3(-3.9,2.13,z), Vector3(.2,4.24,.24), INK)
	_add_scenery(decor, midfield, finish, "MidfieldServiceHangar", _roadside(track, track.drag_start_s + 228.0, 36.0, true), 300.0)

	var recovery := SurfaceTool.new()
	recovery.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(recovery, Vector3(0,.45,0), Vector3(10.2,.9,18.2), CONCRETE)
	_box(recovery, Vector3(0,2.22,0), Vector3(8.8,3.74,16.9), STEEL)
	_box(recovery, Vector3(0,4.33,0), Vector3(10.0,.47,17.4), INK)
	_box(recovery, Vector3(4.49,2.07,-1.18), Vector3(.21,2.97,10.48), Color("697a7a"))
	_box(recovery, Vector3(4.64,3.72,-1.18), Vector3(.15,.16,10.5), SILVER)
	_box(recovery, Vector3(4.99,3.68,-1.18), Vector3(1.4,.15,11.0), INK)
	for z in [-6.3,-1.4,3.8]:
		_box(recovery, Vector3(4.60,2.14,z), Vector3(.2,2.91,.12), INK)
	_add_scenery(decor, recovery, finish, "RecoveryBay", _roadside(track, track.drag_start_s + 471.0, -28.0, true), 300.0)



# The visible runway starts only eight metres behind the grid. Extend the
# scenery upstream of station zero, beyond the playable drag strip. Use the
# start tangent, not track.at(negative_s), which follows the hidden return leg.
static func _staging_apron(circuit: Node3D, track, finish: Material) -> void:
	var yard := SurfaceTool.new()
	yard.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tarmac := Color("3c4246")
	var ochre := Color("e6ad58")
	_box(yard, Vector3(0,-.17,-74), Vector3(124,.32,148), tarmac)
	_box(yard, Vector3(0,-.06,-45), Vector3(13,.11,90), Color("252c31"))
	for side in [-1,1]:
		_box(yard, Vector3(side*6.28,.002,-42), Vector3(.16,.008,83.8), WHITE)
		_box(yard, Vector3(side*8.15,.42,-19), Vector3(.56,.85,38), CONCRETE)
		_box(yard, Vector3(side*8.15,.78,-19), Vector3(.59,.16,38), CYAN)
		for row in 5:
			var z := -5.0 - row*8.0
			_box(yard, Vector3(side*2.7,.002,z), Vector3(2.4,.01,.16), ochre)
			_box(yard, Vector3(side*10,3.8,z), Vector3(.17,7.6,.17), STEEL)
			_box(yard, Vector3(side*9.5,7.61,z), Vector3(1.6,.16,.46), SILVER)
		_box(yard, Vector3(side*20,3.0,-43), Vector3(15,6.1,56), STEEL)
		_box(yard, Vector3(side*20,6.2,-43), Vector3(16,.40,57), INK)
		# Strip windows, maintenance doors and an overhanging fascia on the
		# end walls visible when looking rearwards from the line.
		_box(yard, Vector3(side*20,4.35,-14.92), Vector3(14.98,1.52,.23), INK)
		_box(yard, Vector3(side*20,3.35,-14.9), Vector3(15,.21,.32), CYAN)
		_box(yard, Vector3(side*20,5.25,-14.35), Vector3(15.6,.19,1.47), STEEL)
		for column in range(-4,5):
			_box(yard, Vector3(side*20 + column*1.6,4.33,-14.75), Vector3(1.43,1.12,.13), Color("537997"))
		for door in [-4,0,4]:
			_box(yard, Vector3(side*20 + door,1.45,-14.87), Vector3(3.43,2.94,.34), INK)
			_box(yard, Vector3(side*20 + door,1.36,-14.64), Vector3(3.04,2.74,.19), SILVER)
		for bay in 6:
			var z := -19.0 - 9.0 * bay
			_box(yard, Vector3(side*12.44,2.4,z), Vector3(.23,4.7,7.8), INK)
			_box(yard, Vector3(side*12.29,1.9,z), Vector3(.2,3.8,7.1), SILVER)
	for stripe in 13:
		_box(yard, Vector3(0,.001,-2.0-6.0*stripe), Vector3(.13,.01,2.7), WHITE)
	# Scrutineering bays and the glazed timing room face the start.
	_box(yard, Vector3(0,3,-86), Vector3(90,6.1,10), STEEL)
	_box(yard, Vector3(0,6.2,-86), Vector3(92,.42,12), INK)
	for bay in range(-5,6):
		var x := bay * 7.8
		_box(yard, Vector3(x,2.4,-80.95), Vector3(7.2,4.8,.22), INK)
		var raised := bay % 3 == 0
		var bottom := 2.8 if raised else .0
		_box(yard, Vector3(x,(bottom+4.4)*.5,-80.80), Vector3(6.7,4.4-bottom,.14), STEEL)
		_box(yard, Vector3(x,3.33,-80.68), Vector3(6.7,.58,.15), CYAN if raised else INK)
		for column in range(-2,3):
			_box(yard, Vector3(x+column*1.27,3.33,-80.55), Vector3(.98,.38,.16), WHITE if raised else Color("678495"))
		if not raised:
			for seam in range(1,6):
				_box(yard, Vector3(x,seam*.49,-80.66), Vector3(6.71,.045,.15), INK)
		_box(yard, Vector3(x+3.45,1.04,-80.59), Vector3(.32,2.08,.54), ochre)
		_box(yard, Vector3(x,4.98,-80.74), Vector3(7.2,.27,.25), ochre if bay%3 else CYAN)
	_box(yard, Vector3(1,8.15,-85), Vector3(18,3.6,8), Color("263c51"))
	_box(yard, Vector3(1,9.98,-85), Vector3(19,.35,9), WHITE)
	for column in 10:
		_box(yard, Vector3(-8+2*column,8.15,-80.91), Vector3(.14,3.6,.16), SILVER)
	_add_scenery(circuit,yard,finish,"DragStagingApron",_roadside(track,0,0),280.0)


static func _roadside(track, station: float, offset: float, upstream := false) -> Transform3D:
	var frame: Dictionary = track.at(station)
	var heading := atan2(float(frame.tx), float(frame.tz)) + (PI if upstream else 0.0)
	return Transform3D(Basis(Vector3.UP, heading), Vector3(frame.x+frame.rx*offset, frame.y, frame.z+frame.rz*offset))


static func _add_scenery(parent: Node3D, tool: SurfaceTool, finish: Material, title: String, pose: Transform3D, distant: float) -> void:
	tool.generate_normals()
	tool.index()
	tool.set_material(finish)
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = tool.commit()
	node.transform = pose
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = distant
	preload("res://scripts/presentation/render_profile.gd").soften_distance(node, 18.0)
	parent.add_child(node)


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
