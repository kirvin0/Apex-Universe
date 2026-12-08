extends RefCounted
## Distant decorative layers for the three circuits. This art is outside the
## physical world, excluded from close reflections, and shared across presets.

const DIRECTORY := "res://assets/tracks/"
const PROFILES := {
	"apex-park": ["245e9e", "b6d2e7", "869ba8", "fff7e7", "8ca2bc", .94],
	"sierra-alta": ["254b88", "b7d1ec", "96aab9", "fff8e9", "8595ad", .88],
	"port-aurora": ["587e9f", "dbbfad", "999da1", "fff0dc", "85889d", .90],
}

static func apply_sky(material: ShaderMaterial, track_id: String) -> void:
	if not PROFILES.has(track_id):
		return
	var path := DIRECTORY + track_id + "-scenic-clouds.png"
	if not ResourceLoader.exists(path):
		return
	var profile: Array = PROFILES[track_id]
	material.set_shader_parameter("use_baked", false)
	material.set_shader_parameter("visible_sky", null)
	material.set_shader_parameter("cloud_map", load(path))
	for i in 5:
		material.set_shader_parameter(["zenith", "horizon", "lower", "cloud_light", "cloud_shadow"][i], Color(profile[i]))
	material.set_shader_parameter("cloud_cover", profile[5])

static func show_clouds_on_low(material: ShaderMaterial, track_id: String) -> bool:
	# The new atlases have just one texture lookup and retain the silhouette
	# even on Low. Preserve the drag and unknown-track paths as before.
	if not PROFILES.has(track_id):
		return false
	var texture := material.get_shader_parameter("cloud_map") as Texture2D
	return texture != null and texture.resource_path.ends_with("-scenic-clouds.png")

static func attach(view: Node3D, circuit: Node3D, track_id: String) -> Node3D:
	if not PROFILES.has(track_id):
		return null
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
	var finish := StandardMaterial3D.new()
	finish.resource_name = "Scenic horizon / atmospheric vertex paint"
	finish.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	finish.cull_mode = BaseMaterial3D.CULL_DISABLED
	finish.vertex_color_use_as_albedo = true
	for item: MeshInstance3D in panorama.find_children("*", "MeshInstance3D", true, false):
		item.material_override = finish
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if track_id == "apex-park":
		var park_terrain := circuit.find_child("APEXParkTerrain", true, false)
		var lower_bands := panorama.find_child("NearLandscape", true, false) as MeshInstance3D
		if park_terrain and lower_bands:
			var tile := park_terrain.find_child("MeadowTile_*", true, false) as MeshInstance3D
			if tile:
				lower_bands.material_override = tile.get_active_material(0)
	view.add_child(panorama)
	return panorama
