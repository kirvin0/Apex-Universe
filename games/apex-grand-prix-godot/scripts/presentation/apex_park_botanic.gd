extends RefCounted
## The Blender atlas replaces only existing tree prototypes, without altering
## the deterministic placement, batching, distance rules or drivable geometry.

const PACK := "res://assets/tracks/apex-park-botanic.glb"
static var _atlas: Dictionary = {}

static func replace_trees(prototypes: Dictionary) -> void:
	if _atlas.is_empty():
		var pack := load(PACK) as PackedScene
		if pack == null: return
		var graph := pack.instantiate()
		var foliage := StandardMaterial3D.new()
		foliage.resource_name = "Park forest / bark and living crown"
		foliage.vertex_color_use_as_albedo = true
		foliage.vertex_color_is_srgb = false
		foliage.roughness = .88
		foliage.metallic_specular = .18
		foliage.emission_enabled = true
		foliage.emission = Color("566e5d")
		foliage.emission_energy_multiplier = .10
		for model: MeshInstance3D in graph.find_children("*","MeshInstance3D",true,false):
			var mesh := model.mesh as ArrayMesh
			if mesh and mesh.get_surface_count() == 1:
				mesh.surface_set_material(0,foliage)
				_atlas[str(model.name)] = mesh
		graph.free()
	for id in prototypes:
		if _atlas.has(id):
			prototypes[id] = _atlas[id]
