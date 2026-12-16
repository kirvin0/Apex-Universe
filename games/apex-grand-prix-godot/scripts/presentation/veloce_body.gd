extends RefCounted
## Model sheet 02/A. Share the coachwork surfaces between the car in the
## showroom and the race. Keep the four independent carriers and optical rig.
const PACK = "res://assets/interiors/veloce-body.glb"
const FACTORY = {
	"Rosso":"exterior_paint", "Leds":"Warm white LED", "Stop":"lamp_tailEmitter",
	"Amber":"Amber indicator","Reverse":"lamp_reverseLens"
}
const FINISH = {
	"Pearl":["eeeef2",.24,.23], "Vanes":["1c1c23",.22,.37],
	"Bumper":["22252c",.48,.36], "Shadow":["0a0a11",.1,.60],
	"Wing":["acacb0",.77,.27],"Bright":["dedce0",.81,.20],
	"Back":["06060b",.0,.84],"RimL":["c4c6c9",.68,.37],"RimR":["c4c6c9",.68,.37]
}
static var kit := {}

static func _load_surfaces(stock: Dictionary) -> bool:
	if not kit.is_empty(): return true
	var scene := load(PACK) as PackedScene
	if not scene: return false
	var source := scene.instantiate()
	var candidate := {}
	for name in FACTORY.keys()+FINISH.keys()+["Louvres"]:
		var part := source.get_node_or_null(NodePath(name)) as MeshInstance3D
		if not part or not part.mesh or (name in FACTORY and not stock.has(FACTORY[name])):
			source.free()
			return false
		var copy := part.mesh.duplicate() as ArrayMesh
		if name in FACTORY:
			copy.surface_set_material(0,stock[FACTORY[name]])
		elif name in FINISH:
			var mat := StandardMaterial3D.new()
			mat.albedo_color=Color(FINISH[name][0])
			mat.vertex_color_use_as_albedo=name in ["RimL","RimR"]
			mat.metallic=FINISH[name][1]
			mat.roughness=FINISH[name][2]
			mat.resource_name="Veloce "+name
			copy.surface_set_material(0,mat)
		else:
			var meshwork := ShaderMaterial.new()
			meshwork.shader=preload("res://scripts/presentation/veloce_grille.gdshader")
			copy.surface_set_material(0,meshwork)
		candidate[name]=copy
	source.free()
	kit=candidate
	return true

static func _fit(parent: Node3D, id: String) -> void:
	var part := MeshInstance3D.new()
	part.name="GT02"+("Carbon" if id=="Shadow" else id)
	part.mesh=kit[id]
	parent.add_child(part)

static func install(model: Node3D, garage: bool) -> void:
	var shell := model.find_child("Shell",true,false) as Node3D
	if not shell or shell.has_node("GT02Rosso"): return
	var original := {}
	var old: Array[Node]=[]
	for child in shell.get_children():
		if not child is MeshInstance3D or not child.name.begins_with("batch_Shell_"):continue
		var mat: Material=child.mesh.surface_get_material(0)
		if not mat or mat.resource_name=="stitched-leather": continue
		original[mat.resource_name]=mat
		old.append(child)
	if not _load_surfaces(original):return
	for mesh in old: mesh.free()
	for side in ["left","right"]:
		var mirror:=shell.get_node_or_null(NodePath(side+"-door-mirror"))
		if mirror:
			for child in mirror.get_children():
				if child.name.begins_with("batch_"):child.free()
	for name in kit:
		if name not in ["RimL","RimR"]:_fit(shell,name)
	for suffix in ["fl","fr","rl","rr"]:
		var spin:=model.find_child("wheel_spin_"+suffix,true,false) as Node3D
		if not spin: continue
		for child in spin.get_children():
			if child is MeshInstance3D and child.mesh and child.mesh.surface_get_material(0).resource_name in ["satin","brushed-metal","graphite","matte-black"]:
				child.free()
		_fit(spin,"RimL" if suffix.ends_with("l") else "RimR")
	preload("res://scripts/presentation/veloce_trim.gd").install(shell,garage)
	if garage:
		var driver:=shell.find_child("veloce-seated-pilot",true,false) as Node3D
		if driver:
			driver.set_meta("source_visible",false)
			driver.hide()
