extends RefCounted
## Model 10/A and its opponent silhouette share a vehicle coordinate system.
const PACK = "res://assets/interiors/apex-gt-body.glb"
const GRID = "res://assets/interiors/apex-gt-grid.glb"
const Cabin = preload("res://scripts/presentation/gtr_trim.gd")
const Builder = preload("res://scripts/presentation/prototype_body.gd")

static func install(model: Node3D, garage: bool, quality: String="high", opponent: bool=false) -> void:
	Builder.new(true, PACK, GRID, Cabin).install(model, garage, quality, opponent)
