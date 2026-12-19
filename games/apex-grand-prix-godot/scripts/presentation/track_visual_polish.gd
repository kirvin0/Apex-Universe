extends RefCounted
## Art direction for APEX Park's imported visual scene. Surface overrides
## and decorative ribbons leave the source road and NativeTrack intact.

const FINISH = preload("res://scripts/presentation/apex_park_venue_finish.gd")
const PAVING = preload("res://assets/tracks/apex-park-paving.png")
const PARK_AGGREGATE = preload("res://assets/tracks/apex-park-v3-aggregate.png")
const PAVING_NORMAL = preload("res://assets/tracks/apex-park-paving-normal.png")
const PAVING_ROUGH = preload("res://assets/tracks/apex-park-paving-rough.png")
const KERB = preload("res://assets/tracks/apex-park-enamel.png")
const RAIL = preload("res://assets/tracks/apex-park-barrier-rail.png")
const ARENA_RAIL = preload("res://assets/tracks/apex-park-arena-rail.svg")
const TURF = preload("res://assets/tracks/apex-park-turf-detail.png")
const GROUND_COVER = preload("res://assets/tracks/apex-park-terrain-cover.png")
const DISTRICT_GROUND = preload("res://assets/tracks/apex-park-full-lap-ground.png")
const BIOMES = preload("res://assets/tracks/apex-park-biomes.png")
const CLOUD = preload("res://assets/tracks/apex-park-cloud-noise.png")
const RAIL_SHADER = preload("res://scripts/presentation/apex_park_rail.gdshader")
const SKY_SHADER = preload("res://scripts/presentation/apex_park_sky.gdshader")
const TURF_SHADER = preload("res://scripts/presentation/apex_park_turf.gdshader")
const VERGE_SHADER = preload("res://scripts/presentation/apex_park_verge.gdshader")
const RUNOFF_SHADER = preload("res://scripts/presentation/apex_park_runoff.gdshader")
const FENCE_SHADER = preload("res://scripts/presentation/apex_park_fence.gdshader")
const PAVEMENT_SHADER = preload("res://scripts/presentation/apex_park_pavement.gdshader")
const VENUE = preload("res://scripts/presentation/apex_park_venue.gd")
const TERRAIN = preload("res://scripts/presentation/apex_park_terrain.gd")
const KERBS = preload("res://scripts/presentation/apex_park_kerbs.gd")
const SUN_ROTATION := Vector3(-32, -62, 0)
const RUNOFFS := [[424, 478, 1], [653, 693, -1], [863, 910, 1], [1414, 1470, 1], [1766, 1826, -1], [2380, 2426, -1]]


static func sky_material() -> ShaderMaterial:
	var sky := ShaderMaterial.new()
	sky.shader = SKY_SHADER
	sky.set_shader_parameter("cirrus",preload("res://assets/tracks/apex-park-cirrus.png"))
	sky.set_shader_parameter("cloud_map", CLOUD)
	sky.set_shader_parameter("sun_direction", Basis.from_euler(SUN_ROTATION*PI/180.0).z)
	return sky


static func apply(track_root: Node3D, track_id: String, quality: String, track = null) -> Dictionary:
	if track_root == null or track_id != "apex-park":
		return {"applied": false, "overrides": 0}
	if track_root.has_meta("apex_park_visual_polish"):
		return track_root.get_meta("apex_park_visual_polish")
	var material_cache: Dictionary = {}
	var edge_finish := FINISH.mineral(Color("e5e3d8"))
	var concrete_finish := FINISH.mineral(Color("b6b7ad"))
	var hillside := ShaderMaterial.new()
	hillside.shader = TURF_SHADER
	hillside.set_shader_parameter("turf_detail", TURF)
	hillside.set_shader_parameter("terrain_cover", GROUND_COVER)
	hillside.set_shader_parameter("district_ground", DISTRICT_GROUND)
	hillside.set_shader_parameter("biome_map", BIOMES)
	var verge := ShaderMaterial.new()
	verge.shader = VERGE_SHADER
	verge.set_shader_parameter("turf_detail", TURF)
	verge.set_shader_parameter("detail_strength", .28 if quality == "low" else .66 if quality == "medium" else 1.0)
	var rail := ShaderMaterial.new()
	rail.shader = RAIL_SHADER
	rail.set_shader_parameter("rail_atlas", RAIL)
	rail.set_shader_parameter("arena_vinyl", ARENA_RAIL)
	var mesh_wire := ShaderMaterial.new()
	mesh_wire.shader = FENCE_SHADER
	var pavement := _pavement(track, quality, true) if track != null and quality != "low" else null
	var overrides := 0
	for mesh_instance: MeshInstance3D in track_root.find_children("*", "MeshInstance3D", true, false):
		if mesh_instance.mesh == null:
			continue
		var kind := _surface_kind(str(mesh_instance.name))
		if kind.is_empty():
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			if kind == "asphalt" and pavement:
				mesh_instance.set_surface_override_material(surface, pavement)
				continue
			if kind == "verge":
				mesh_instance.set_surface_override_material(surface, verge)
				continue
			if kind == "wall":
				mesh_instance.set_surface_override_material(surface, rail)
				continue
			if kind == "net":
				mesh_instance.set_surface_override_material(surface, mesh_wire)
				continue
			if kind == "edge" or kind == "concrete":
				mesh_instance.set_surface_override_material(surface, edge_finish if kind == "edge" else concrete_finish)
				continue
			var source := mesh_instance.mesh.surface_get_material(surface) as StandardMaterial3D
			if source == null:
				continue
			var cache_key := "%d:%s" % [source.get_instance_id(), kind]
			var polished: StandardMaterial3D = material_cache.get(cache_key)
			if polished == null:
				polished = _polish_material(source, kind, quality)
				material_cache[cache_key] = polished
			mesh_instance.set_surface_override_material(surface, polished)
		overrides += 1
	var venue_info := {}
	if track != null:
		var legacy_rubber := track_root.find_child("racing-line-rubber-deposits", true, false) as Node3D
		if legacy_rubber:
			legacy_rubber.hide()
		for mesh_instance: MeshInstance3D in track_root.find_children("*", "MeshInstance3D", true, false):
			if _surface_kind(str(mesh_instance.name)) in ["kerb", "outfield", "infield", "hills", "hills_distant"]:
				mesh_instance.hide()
		var terrain := TERRAIN.new()
		terrain.mount(track_root, track, hillside)
		KERBS.mount(track_root, track)
		venue_info = VENUE.attach(track_root, track, quality, terrain)
		terrain.finish_ground(hillside)
		_build_track_dressing(track_root, track)
	var report := {"applied": true, "overrides": overrides, "venue": venue_info}
	track_root.set_meta("apex_park_visual_polish", report)
	return report


static func replaces_instance(source: String) -> bool:
	if source in ["start-lights", "pit-control-room-mullions", "Mesh_023", "Mesh_028", "Mesh_029", "Mesh_034"]:
		return true
	if source.begins_with("Mesh_") and source.trim_prefix("Mesh_").is_valid_int():
		var index := source.trim_prefix("Mesh_").to_int()
		return (index >= 48 and index <= 56) or (index >= 59 and index <= 106)
	for prefix: String in ["corner-tire-stacks", "grandstand-spectator", "distant-forest", "distant-oak", "distant-pine", "oak-leaf-detail", "verge-grass-detail"]:
		if source.begins_with(prefix):
			return true
	return false


static func _surface_kind(node_name: String) -> String:
	if node_name == "Mesh":
		return "asphalt"
	if node_name in ["Mesh_002", "Mesh_003"]:
		return "edge"
	if node_name in ["Mesh_004", "Mesh_005"]:
		return "kerb"
	if node_name in ["Mesh_006", "Mesh_007"]:
		return "verge"
	if node_name in ["Mesh_008", "Mesh_009"]:
		return "outfield"
	if node_name in ["Mesh_010", "Mesh_012"]:
		return "wall"
	if node_name in ["Mesh_011", "Mesh_013"] or node_name.begins_with("catch-fence-rail"):
		return "metal"
	if node_name.begins_with("catch-fence-net"):
		return "net"
	if node_name.begins_with("infield-terrain-tile"):
		return "infield"
	if node_name == "Mesh_057":
		return "hills"
	if node_name == "Mesh_058":
		return "hills_distant"
	if node_name in ["Mesh_035", "Mesh_038", "Mesh_045"]:
		return "concrete"
	if node_name in ["Mesh_027", "Mesh_033", "Mesh_036", "Mesh_047"]:
		return "roof"
	if node_name in ["Mesh_037", "Mesh_046"]:
		return "glazing"
	return ""


static func _polish_material(source: StandardMaterial3D, kind: String, quality: String) -> StandardMaterial3D:
	var material := source.duplicate() as StandardMaterial3D
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	match kind:
		"asphalt":
			material.albedo_color = Color("9b9b9d")
			material.albedo_texture = PAVING
			material.uv1_scale = Vector3(1.45, 1.45, 1.0)
			material.roughness = .93
			material.metallic = 0.0
			material.metallic_specular = .19
			material.detail_enabled = false
			material.normal_enabled = quality != "low"
			material.normal_scale = .22
			material.normal_texture = PAVING_NORMAL
			material.roughness_texture = null if quality == "low" else PAVING_ROUGH
		"edge":
			material.albedo_color = Color("e7e5da")
			material.roughness = .85
		"kerb":
			material.albedo_texture = KERB
			material.albedo_color = Color.WHITE
			material.roughness = .76
		"metal":
			material.albedo_color = Color("829096")
			material.roughness = .53
			material.metallic = .29
		"verge", "outfield":
			material.albedo_color = _tint(material.albedo_color, Color("a7c684"))
			if quality != "low":
				material.detail_enabled = true
				material.detail_albedo = TURF
				material.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		"infield":
			material.albedo_color = _tint(material.albedo_color, Color("afc191"))
		"hills":
			material.albedo_color = _tint(material.albedo_color, Color("485931"))
		"hills_distant":
			material.albedo_color = _tint(material.albedo_color, Color("566e61"))
		"concrete":
			material.albedo_color = Color("b6b7ad")
			material.roughness = .84
		"roof":
			material.albedo_color = Color("505b5f")
			material.roughness = .88
			material.metallic = .06
			material.metallic_specular = .14
		"glazing":
			material.albedo_color = Color("385667")
			material.roughness = .34
			material.metallic = .17
	return material


static func _pavement(track, quality: String, dry_park_finish: bool = false) -> ShaderMaterial:
	var raster := Image.create_empty(track.n, 1, false, Image.FORMAT_RGB8)
	for station in track.n:
		var centre := clampf(.5 + float(track.line_offset[station]) / (track.half_width*2), 0.0, 1.0)
		var braking := 1.0 - smoothstep(35.0, 188.0, float(track.radius[station]))
		raster.set_pixel(station, 0, Color(centre, braking, 0))
	var asphalt := ShaderMaterial.new()
	asphalt.shader = PAVEMENT_SHADER
	asphalt.set_shader_parameter("aggregate_map", PAVING)
	asphalt.set_shader_parameter("normal_map", PAVING_NORMAL)
	if dry_park_finish:
		asphalt.set_shader_parameter("park_atlas",PARK_AGGREGATE)
	asphalt.set_shader_parameter("line_map", ImageTexture.create_from_image(raster))
	asphalt.set_shader_parameter("lap_length", track.length)
	asphalt.set_shader_parameter("half_width", track.half_width)
	asphalt.set_shader_parameter("use_bump", quality in ["high", "cinematic"])
	asphalt.set_shader_parameter("dry_park_finish", dry_park_finish)
	return asphalt


static func _tint(base: Color, tint: Color) -> Color:
	return Color(base.r*tint.r, base.g*tint.g, base.b*tint.b, base.a)


static func _trap_width(station: float, start: int, finish: int) -> float:
	return 2.59 * maxf(0.0, sin(PI * (station-start) / float(finish-start))) ** .72


# The wheel effects use the same tapered outline and side as the visible trap.
static func on_gravel(station: float, lateral: float) -> bool:
	if absf(lateral) < 9.57 or absf(lateral) > 12.16: return false
	for zone in RUNOFFS:
		var start: int = zone[0]
		var finish: int = zone[1]-posmod(zone[1]-start, 2)
		if station < start or station > finish or lateral * zone[2] <= 0.0: continue
		var s := start + floori((station-start)*.5)*2
		var width := lerpf(_trap_width(s, start, finish), _trap_width(mini(s+2, finish), start, finish), (station-s)*.5)
		return absf(lateral) >= 12.16-width
	return false


static func _build_track_dressing(parent: Node3D, track) -> void:
	var runoff := SurfaceTool.new()
	runoff.begin(Mesh.PRIMITIVE_TRIANGLES)
	var safety_paint := SurfaceTool.new()
	safety_paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paint_segments := 0
	for zone in RUNOFFS:
		var start: int = zone[0]
		var finish: int = zone[1]-posmod(zone[1]-start, 2)
		var side: int = zone[2]
		for s in range(start, finish, 2):
			var w0 := _trap_width(s, start, finish)
			var w1 := _trap_width(s+2, start, finish)
			_quad(runoff, track, s, s+2, side*12.16, side*(12.16-w0), side*12.16, side*(12.16-w1), Color.WHITE, Color.WHITE, false)
			if s >= start + 6 and s + 2 <= finish - 6:
				# Painted apron starts outside the visual kerb, on the same
				# decorative plane as the turf runoff. It has no driving surface.
				var outer: float = minf(track.apron - .37, track.half_width + 2.12)
				var inner: float = track.half_width + 1.62
				if outer > inner:
					_quad(safety_paint,track,s,s+2,side*inner,side*outer,side*inner,side*outer,Color.WHITE,Color.WHITE,false)
					paint_segments += 1
	var runoff_mat := ShaderMaterial.new()
	runoff_mat.shader = RUNOFF_SHADER
	runoff_mat.set_shader_parameter("turf_detail", TURF)
	_mount(parent, "TurfSafetyAprons", runoff, runoff_mat)
	if paint_segments > 0:
		var paint := FINISH.mineral(Color("416359"))
		_mount(parent,"PaintedSafetyAprons",safety_paint,paint)

	var grid := SurfaceTool.new()
	grid.begin(Mesh.PRIMITIVE_TRIANGLES)
	for slot in range(8):
		var s: float = track.length-36.0-slot*15.0
		var centre := -3.40 if slot%2 == 0 else 3.40
		for edge in [centre-1.30, centre+1.18]:
			_quad(grid, track, s-1.65, s+1.05, edge, edge+.12, edge, edge+.12, Color.WHITE, Color.WHITE)
		_quad(grid, track, s+1.05, s+1.20, centre-1.30, centre+1.30, centre-1.30, centre+1.30, Color.WHITE, Color.WHITE)
	var white := FINISH.mineral(Color("d9d9cf"))
	_mount(parent, "StartingGridPaint", grid, white)


static func _quad(tool: SurfaceTool, track, s0: float, s1: float, a0: float, b0: float, a1: float, b1: float, c0: Color, c1: Color, road: bool = true) -> void:
	var f0: Dictionary = track.at(s0)
	var f1: Dictionary = track.at(s1)
	var points := [_point(track, f0, a0, road), _point(track, f0, b0, road), _point(track, f1, a1, road), _point(track, f1, b1, road)]
	var colors := [c0, c0, c1, c1]
	for i in [0, 1, 3, 0, 3, 2]:
		var point: Vector3 = points[i]
		tool.set_color(colors[i])
		tool.set_normal(Vector3.UP)
		tool.set_uv(Vector2(point.x, point.z)*.28)
		tool.add_vertex(point)


static func _point(track, frame: Dictionary, lateral: float, road: bool) -> Vector3:
	if road:
		lateral = clampf(lateral, -track.half_width+.58, track.half_width-.58)
	var surface := -.012
	if road:
		surface = .034 + .05 * maxf(0.0, 1.0-pow(lateral/track.half_width, 2))
	return Vector3(frame.x+frame.rx*lateral, frame.y+surface, frame.z+frame.rz*lateral)


static func _mount(parent: Node3D, name: String, tool: SurfaceTool, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = name
	if material is StandardMaterial3D:
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.set_material(material)
	node.mesh = tool.commit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node
