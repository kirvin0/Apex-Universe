extends RefCounted
## Distant decorative layers for the three circuits. This art is outside the
## physical world, excluded from close reflections, and shared across presets.

const DIRECTORY := "res://assets/tracks/"
const CIRCUITS := ["apex-park", "sierra-alta", "port-aurora"]
const SIERRA_GRAIN = preload("res://assets/tracks/sierra-alta-stone-grain.png")

static func apply_sky(material: ShaderMaterial, track_id: String) -> void:
	if track_id not in CIRCUITS:
		return
	# Port Aurora grades the visible cloud layer independently of the light probe.
	if track_id == "port-aurora":
		var port_sky := preload("res://scripts/roam/materials.gd").new()
		material.set_shader_parameter("alpine_atlas",port_sky.daylight())
		material.set_shader_parameter("port_evening",true)
		return
	# Only the visible sky uses the valley cloud atlas. The reflection pass
	# keeps the circuit's original lighting and captured surroundings.
	if track_id == "sierra-alta":
		var library := preload("res://scripts/roam/materials.gd").new()
		material.set_shader_parameter("alpine_atlas",library.daylight())
		material.set_shader_parameter("alpine_day",true)
		return
	var path := DIRECTORY + track_id + "-photographic-sky.hdr"
	if not ResourceLoader.exists(path):
		return
	var panorama := load(path) as Texture2D
	if panorama == null:
		return
	material.set_shader_parameter("visible_sky", panorama)
	material.set_shader_parameter("use_baked", true)

static func attach(view: Node3D, circuit: Node3D, track_id: String) -> Node3D:
	if track_id not in CIRCUITS:
		return null
	if track_id == "sierra-alta":
		# Sierra builds the two outer ranges together with their foothills.
		# Drawing the older GLB as well cuts straight through their faces.
		var skyline := circuit.get_node_or_null("SierraAltaVenue/SierraAltaDistantBackdrop/ScenicHorizon") as Node3D
		if not skyline: return view.get_node_or_null("ScenicHorizon") as Node3D
		skyline.reparent(view)
		return skyline
	var path := DIRECTORY + track_id + "-distant-horizon.glb"
	if not ResourceLoader.exists(path):
		return null
	var source := load(path) as PackedScene
	if source == null:
		return null
	var panorama := source.instantiate() as Node3D
	panorama.name = "ScenicHorizon"
	# These assets contain dry pastel atmospheric shading in vertex colours;
	# a single inexpensive fogged material replaces per-object lighting.
	var finish: Material
	if track_id == "apex-park":
		var park := ShaderMaterial.new()
		park.resource_name = "APEX Park / layered distant terrain"
		park.shader = preload("res://scripts/presentation/apex_park_distant_terrain.gdshader")
		var library := preload("res://scripts/roam/materials.gd")
		park.set_shader_parameter("strata",ImageTexture.create_from_image(library.layer("rock_face_01-c",512,false)))
		if preload("res://scripts/presentation/render_profile.gd").forward():
			park.set_shader_parameter("mineral",SIERRA_GRAIN)
		finish = park
	else:
		var vertex_paint := StandardMaterial3D.new()
		vertex_paint.resource_name = "Scenic horizon / atmospheric vertex paint"
		vertex_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		vertex_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		vertex_paint.vertex_color_use_as_albedo = true
		finish = vertex_paint
	for item: MeshInstance3D in panorama.find_children("*", "MeshInstance3D", true, false):
		item.material_override = finish
		if track_id=="apex-park" and item.name=="FarMountainMassifs" and preload("res://scripts/presentation/render_profile.gd").forward():
			var rock:=finish.duplicate(false) as ShaderMaterial
			rock.set_shader_parameter("summit",true)
			item.material_override=rock
		if track_id == "apex-park" and item.name == "DistantConiferBelt":
			var crowns := finish.duplicate() as ShaderMaterial
			crowns.set_shader_parameter("crowns",true)
			var foliage := preload("res://scripts/presentation/apex_park_wind.gd").tree()
			crowns.set_shader_parameter("profile",foliage.get_shader_parameter("profile"))
			item.material_override = crowns
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if track_id == "port-aurora" and item.name == "AcrossEstuaryTown":
			var windows := ShaderMaterial.new()
			windows.shader = preload("res://scripts/presentation/port_aurora_skyline.gdshader")
			windows.set_shader_parameter("estuary",preload("res://assets/tracks/port-aurora-estuary.png"))
			item.material_override = windows
	if track_id == "apex-park":
		var park_terrain := circuit.find_child("APEXParkTerrain", true, false)
		var lower_bands := panorama.find_child("NearLandscape", true, false) as MeshInstance3D
		if park_terrain and lower_bands:
			var tile := park_terrain.find_child("MeadowTile_*", true, false) as MeshInstance3D
			if tile:
				lower_bands.material_override = tile.get_active_material(0)
	view.add_child(panorama)
	return panorama
