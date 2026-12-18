extends RefCounted
## Model 09/A and its opponent silhouette share a vehicle coordinate system.
const PACK = "res://assets/interiors/stratos-body.glb"
const GRID = "res://assets/interiors/stratos-grid.glb"
const Cabin = preload("res://scripts/presentation/stratos_trim.gd")
const Builder = preload("res://scripts/presentation/prototype_body.gd")

static func install(model: Node3D, garage: bool, quality: String="high", opponent: bool=false) -> void:
	Builder.new(false, PACK, GRID, Cabin).install(model, garage, quality, opponent)
