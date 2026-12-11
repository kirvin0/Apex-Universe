extends SceneTree
## The 22 cm painted boundaries must share the road's exact triangles and LOD.
const View = preload("res://scripts/presentation/race_view.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(valid: bool, message: String) -> void:
	if not valid:
		failures += 1
		push_error(message)

func run() -> void:
	for id: String in ["apex-park", "sierra-alta", "port-aurora", "drag-strip"]:
		var track := NativeTrack.new(JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/%s.json" % id)))
		var view := View.new()
		root.add_child(view)
		view.set_process(false)
		view.sim = {"track": track}
		view.app = {"settings": {"quality": "high", "adaptive": false}}
		view._build_world({"id": id})
		var road := view.road_mesh
		for title: String in ["Mesh_002", "Mesh_003"]:
			var paint := road.get_parent().get_node(title) as MeshInstance3D
			check(paint != null and not paint.visible, id + " has an independent edge ribbon " + title)
		for quality: String in ["high", "low", "medium", "cinematic", "low"]:
			view.app.settings.quality = quality
			view._apply_race_quality()
			var finish := road.material_overlay as ShaderMaterial if road.material_overlay else road.get_active_material(0) as ShaderMaterial
			var edge = finish.get_shader_parameter("edge_paint") if finish else null
			check(edge is Texture2D and edge == (road.get_parent().get_node("Mesh_002").mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture,
				id + "/" + quality + " lost the authored paint on the asphalt")
			check(finish != null and finish.get_shader_parameter("half_width") == track.half_width, id + "/" + quality + " incorrect road width")
		view.free()
	for asset: String in ["port-aurora-asphalt-aggregate.png","port-aurora-asphalt-normal.png","port-aurora-concrete-grain.png","apex-park-lap-signs.svg"]:
		var tex := load("res://assets/tracks/" + asset) as Texture2D
		check(tex != null and tex.get_image().has_mipmaps(), asset + " cannot minify at a distance")
	print("TRACK_EDGE_PAINT_TEST ", failures, " failures")
	quit(1 if failures else 0)
