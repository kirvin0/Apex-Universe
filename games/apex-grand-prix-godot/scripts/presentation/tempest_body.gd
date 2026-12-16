extends RefCounted
## Sheet 04/A. Retain the rig, switchable paint, lamps, side mirrors and glazing.
const PACK = "res://assets/interiors/tempest-body.glb"
const FINISH = {
	"Caster":["111111",0.,1.], "Ivory":["fff4de",.02,.37], "Bay":["53555e",.6,.38],
	"Vanes":["19191d",.28,.32], "Bumper":["34353d",.49,.33],
	"Shadow":["101117",.04,.59], "Back":["08090b",0.,.86],
	"Wing":["96979a",.78,.27], "Bright":["e4e3e1",.81,.23],
	"BrakeL":["e3b557",.32,.32], "BrakeR":["e3b557",.32,.32],
	"RimL":["c7c7c8",.65,.43], "RimR":["c7c7c8",.65,.43],
	"Ruby":["760612",.29,.21], "Reverse":["bfc3cc",.54,.21],
	"Amber":["973e0f",.2,.23], "Leds":["e4efff",.13,.21]
}
static var kit := {}

static func _surface(id: String) -> Material:
	if id=="Louvres":
		var grille := ShaderMaterial.new()
		grille.shader=preload("res://scripts/presentation/veloce_grille.gdshader")
		grille.set_shader_parameter("fill_light",.20)
		return grille
	var mat:=StandardMaterial3D.new()
	mat.resource_name="Tempest X "+id
	mat.albedo_color=Color(FINISH[id][0])
	mat.metallic=FINISH[id][1]
	mat.roughness=FINISH[id][2]
	if id in ["Bumper","Shadow","Vanes","Back"]:mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo=id in ["RimL","RimR"]
	if id in ["Amber","Leds"]:
		mat.resource_name="Warm white LED" if id=="Leds" else "Amber indicator"
		mat.emission_enabled=true
		mat.emission=Color("f1f8ff" if id=="Leds" else "ff951b")
		mat.emission_energy_multiplier=.72 if id=="Leds" else .01
	if id=="Reverse":mat.resource_name="lamp_reverseLens"
	return mat

static func _prepare(stock: Dictionary) -> bool:
	if not kit.is_empty():return true
	var scene:=load(PACK) as PackedScene
	if not scene:return false
	var source:=scene.instantiate()
	var ready:={}
	for id in FINISH.keys()+["Sun","Stop","Louvres"]:
		var part:=source.get_node_or_null(NodePath(id)) as MeshInstance3D
		if not part or not part.mesh:
			source.free()
			return false
		var copy:=part.mesh.duplicate() as ArrayMesh
		copy.surface_set_material(0,stock[id] if stock.has(id) else _surface(id))
		ready[id]=copy
	source.free()
	kit=ready
	return true

static func _mount(parent: Node3D,id: String) -> MeshInstance3D:
	var mesh:=MeshInstance3D.new()
	mesh.name="TX04"+("Carbon" if id=="Shadow" else id)
	mesh.mesh=kit[id]
	parent.add_child(mesh)
	return mesh

static func install(model: Node3D, garage: bool) -> void:
	var shell:=model.find_child("Shell",true,false) as Node3D
	if not shell or shell.has_node("TX04Sun"):return
	var stock:={}
	var old: Array[Node]=[]
	for child in shell.get_children():
		if not child is MeshInstance3D or not child.name.begins_with("batch_Shell_"):continue
		var mat: Material=child.mesh.surface_get_material(0)
		if mat.resource_name=="exterior_paint":stock.Sun=mat
		elif mat.resource_name=="lamp_tailEmitter":stock.Stop=mat
		old.append(child)
	if stock.size()!=2 or not _prepare(stock):return
	var hubs:={}
	for suffix in ["fl","fr","rl","rr"]:
		var wheel:=model.find_child("wheel_"+suffix,true,false) as Node3D
		if not wheel:return
		var spin:=wheel.find_child("wheel_spin_"+suffix,true,false) as Node3D
		if not spin:return
		hubs[spin]="L" if suffix.ends_with("l") else "R"
		# Preserve the two original tyre groups. The rotor and rim spin
		# with the tyre. The brake body follows the knuckle alone.
		for child in wheel.get_children():
			if child is MeshInstance3D and child.name.begins_with("batch_wheel_"):old.append(child)
		for child in spin.get_children():
			if child is MeshInstance3D and child.mesh and child.mesh.surface_get_material(0).resource_name not in ["Material_37"]:
				old.append(child)
	# Keep both optically calibrated pivots. The new pods are part of the
	# coachwork and must not surround a second copy of the factory housing.
	for side in ["left","right"]:
		var pivot:=shell.find_child(side+"-door-mirror",true,false) as Node3D
		if not pivot:return
		var glass:=pivot.get_node_or_null("mirror-"+side+"-surface") as MeshInstance3D
		if not glass:return
		pivot.position=Vector3(pivot.position.x,.882,.485)
		glass.scale=Vector3(1.17,1.30,1.)
		var size:=glass.mesh.get_aabb().size*glass.scale
		pivot.set_meta("mirror_size",[size.x,size.y])
		for child in pivot.get_children():
			if child!=glass and child is MeshInstance3D:old.append(child)
	for mesh in old:mesh.free()
	for id in kit:
		if id in ["RimL","RimR","BrakeL","BrakeR"]:continue
		if id=="Caster":
			if not garage:
				_mount(shell,id).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			continue
		var panel:=_mount(shell,id)
		if not garage:panel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for spin in hubs:
		_mount(spin,"Rim"+hubs[spin])
		_mount(spin.get_parent(),"Brake"+hubs[spin])
	preload("res://scripts/presentation/tempest_trim.gd").install(shell,garage)
	if garage:
		# The long tail and splitter sit outside the central overhead spot.
		for side in [-1,1]:
			var bounce:=OmniLight3D.new()
			bounce.position=Vector3(0,1.58,3.8*side)
			bounce.omni_range=5.
			bounce.light_energy=2.3
			bounce.light_color=Color("f6f7ff")
			bounce.light_specular=.13
			bounce.light_cull_mask=2
			shell.add_child(bounce)
