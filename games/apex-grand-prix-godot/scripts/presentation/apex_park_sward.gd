extends RefCounted
## A compact two-metre verge tile. A shared mesh contains four authored plant
## mixes; per-instance custom data chooses one mix and thins fine accents.
const SHADER := preload("res://scripts/presentation/apex_park_sward.gdshader")
const PLANT_ATLAS := preload("res://assets/tracks/apex-park-verge-plants.glb")
static var _plant_sources: Array[Dictionary] = []

static func mesh(quality: String) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 78331
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("end_distance", 31.0 if quality == "medium" else 46.0)
	tool.set_material(material)
	# Low wind-blown blades keep the ground connected, while the Blender atlas
	# adds irregular taller grass, clover and restrained wildflowers.
	var tuft_count := 38 if quality == "medium" else 72
	for tuft in tuft_count:
		var group := rng.randi_range(0, 7)
		var centres := [Vector2(-1.04,-.64),Vector2(-.42,.12),Vector2(.28,-.48),Vector2(.98,.56),Vector2(-.88,.63),Vector2(.72,.04),Vector2(-.06,.68),Vector2(.42,.54)]
		var centre: Vector2 = centres[group]
		var x := clampf(centre.x + rng.randfn(0.0,.22),-1.34,1.34)
		var z := clampf(centre.y + rng.randfn(0.0,.22),-.94,.94)
		var length := rng.randf_range(.085,.165)
		var tint := rng.randf_range(.72,1.12)
		for blade in 4:
			var root := Vector3(x+rng.randf_range(-.07,.07),-.036,z+rng.randf_range(-.08,.08))
			var angle := rng.randf_range(0.0,TAU)
			var spread := Vector3(cos(angle),0,sin(angle))
			var width := spread*rng.randf_range(.010,.018)
			var tip := root + Vector3.UP*(.028+length*rng.randf_range(.68,1.24))
			tip += Vector3(-spread.z,0,spread.x)*length*.40
			var straw := rng.randf() < .13
			var color := Color(.66,.65,.27) if straw else Color(.31,.47,.13)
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
