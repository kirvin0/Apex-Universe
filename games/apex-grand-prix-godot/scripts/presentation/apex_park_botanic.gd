extends RefCounted
## The Blender atlas replaces only existing tree prototypes, without altering
## the deterministic placement, batching, distance rules or drivable geometry.

const PACK := "res://assets/tracks/apex-park-highlands.glb"
const WIND := preload("res://scripts/presentation/apex_park_wind.gd")
const STATIC_CANOPIES := ["PineBelt", "WoodlandCanopy"]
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
		foliage.emission = Color("415c45")
		foliage.emission_energy_multiplier = .16
		var stone := foliage.duplicate() as StandardMaterial3D
		stone.resource_name = "Park / layered stone"
		stone.emission_enabled = false
		stone.roughness = .98
		# The static crown palette was painted in the display gamut.
		# The stone and canvas branch above is already linear glTF.
		foliage.vertex_color_is_srgb = preload("res://scripts/presentation/render_profile.gd").forward()
		var canvas := stone.duplicate() as StandardMaterial3D
		canvas.resource_name = "Park / racing canvas"
		canvas.cull_mode = BaseMaterial3D.CULL_DISABLED
		for model: MeshInstance3D in graph.find_children("*","MeshInstance3D",true,false):
			var mesh := model.mesh as ArrayMesh
			if mesh and mesh.get_surface_count() == 1:
				var id := str(model.name)
				var distant := id.ends_with("Far") or id in STATIC_CANOPIES
				var rock := id in ["SlateCut", "GraniteTor", "GlacialErratic"]
				mesh.surface_set_material(0, stone if rock else (foliage if distant else WIND.tree()))
				if id in ["ClubSail","RacePennants","ParkWheel"]:
					mesh.surface_set_material(0,canvas)
				_atlas[id] = mesh
		graph.free()
	if prototypes.has("Banner"):
		for id in ["ClubSail","RacePennants","ParkWheel"]:
			prototypes[id] = _atlas[id]
	for id in prototypes:
		if _atlas.has(id):
			prototypes[id] = _atlas[id]
