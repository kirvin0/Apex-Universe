extends RefCounted
## A compact two-metre verge tile. A shared mesh contains four authored plant
## mixes; per-instance custom data chooses one mix and thins fine accents.
const SHADER := preload("res://scripts/presentation/apex_park_sward.gdshader")
const PLANT_ATLAS := preload("res://assets/tracks/apex-park-verge-plants.glb")
const PLANT_VARIANT_COUNT := 6
static var _plant_sources: Array[Dictionary] = []

static func mesh(quality: String) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 78331
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := ShaderMaterial.new()
	material.shader = SHADER
	preload("res://scripts/presentation/apex_park_wind.gd").verge=weakref(material)
	material.set_shader_parameter("end_distance", 19.0 if quality == "low" else 31.0 if quality == "medium" else 42.0)
	tool.set_material(material)
	# A few short blades tie the authored plant islands into the ground. The
	# Blender atlas supplies the larger, visibly different clump silhouettes.
	var tuft_count := 20 if quality == "low" else 34 if quality == "medium" else 58
	var centres := [Vector2(-.92,-.42),Vector2(-.42,.23),Vector2(.16,-.49),Vector2(.86,.43),Vector2(-.81,.49),Vector2(.67,-.12),Vector2(-.12,.51),Vector2(.39,.34)]
	for tuft in tuft_count:
		var group := rng.randi_range(0, 7)
		var centre: Vector2 = centres[group]
		var x := clampf(centre.x + rng.randfn(0.0,.19),-1.15,1.15)
		var z := clampf(centre.y + rng.randfn(0.0,.15),-.60,.60)
		var length := rng.randf_range(.085,.16)
		var tint := rng.randf_range(.84,1.10)
		for blade in 4:
			var root := Vector3(x+rng.randf_range(-.07,.07),-.036,z+rng.randf_range(-.06,.06))
			var angle := rng.randf_range(0.0,TAU)
			var spread := Vector3(cos(angle),0,sin(angle))
			var width := spread*rng.randf_range(.010,.019)
			var tip := root + Vector3.UP*(.025+length*rng.randf_range(.78,1.18))
			tip += Vector3(-spread.z,0,spread.x)*length*.34
			var straw := rng.randf() < .07
			var color := Color(.48,.43,.20) if straw else Color(.27,.40,.11)
			for point: Vector3 in [root-width,root+width,tip]:
				tool.set_color(color * (tint if point == tip else tint*.52))
				tool.set_uv2(Vector2(-1.0,0.0))
				tool.set_normal(Vector3.UP)
				tool.add_vertex(point)
	_append_atlas(tool)
	return tool.commit()


static func _append_atlas(tool: SurfaceTool) -> void:
	if _plant_sources.is_empty():
		var packed := PLANT_ATLAS as PackedScene
		if packed == null: return
		var atlas := packed.instantiate() as Node3D
		for model: MeshInstance3D in atlas.find_children("*","MeshInstance3D",true,false):
			if model.mesh != null and str(model.name).begins_with("VergePatch"):
				_plant_sources.append({"name":str(model.name),"mesh":model.mesh,"transform":model.transform})
		_plant_sources.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return str(a.name) < str(b.name))
		atlas.free()
	for variant in _plant_sources.size():
		var source: Dictionary = _plant_sources[variant]
		var plant_mesh := source.mesh as Mesh
		var offset: Transform3D = source.transform * Transform3D(Basis.IDENTITY,Vector3(0,-.036,0))
		for surface in plant_mesh.get_surface_count():
			var arrays: Array = plant_mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			if indices.is_empty():
				indices = PackedInt32Array()
				for index in vertices.size(): indices.append(index)
			for index in indices:
				var point := offset * vertices[index]
				var color := colors[index] if colors.size() == vertices.size() else Color.WHITE
				var density_tag := uv[index].x if uv.size() == vertices.size() else 1.0
				var normal := offset.basis.inverse().transposed()*normals[index] if normals.size() == vertices.size() else Vector3.UP
				tool.set_color(color)
				tool.set_uv2(Vector2(variant,density_tag))
				tool.set_normal(normal.normalized())
				tool.add_vertex(point)
