extends RefCounted
## Sheet 08/A. Retain the rig, switchable paint, lamps, side mirrors and glazing.
const PACK = "res://assets/interiors/volt-body.glb"
const GRID = "res://assets/interiors/volt-grid.glb"
const FINISH = {
	"Harness":["21dabf",.06,.65],
	"Wing":["15171d",.21,.35],"Trace":["26f5e1",.18,.29],"Teal":["103941",.22,.39], "Coil":["29d9be",.21,.32], "Caster":["111111",0.,1.], "Pearl":["f0f3f5",.03,.39],
	"Cladding":["3d3f48",.31,.45], "Black":["14151b",.16,.54],
	"Steel":["cbc9c4",.65,.32],
	"PodL":["242630",.21,.34],"PodR":["242630",.21,.34],
	"TyreL":["24242a",.06,.75],"TyreR":["24242a",.06,.75],
	"Smoked":["212a35",0.,.14],"Hot":["ff493c",.02,.21],
	"SideL":["162733",0.,.12], "SideR":["162733",0.,.12], "Clear":["708391",0.,.15],
	"BrakeL":["09b3a5",.36,.41], "BrakeR":["09b3a5",.36,.41],
	"RimL":["dedcda",.65,.32], "RimR":["dedcda",.65,.32],
	"Ruby":["760612",.29,.21], "Reverse":["bfc3cc",.54,.21],
	"Amber":["973e0f",.2,.23], "Leds":["e4efff",.13,.21]
}
static var kits := {}

static func _surface(id: String) -> Material:
	if id=="Louvres":
		var grille := ShaderMaterial.new()
		grille.shader=preload("res://scripts/presentation/veloce_grille.gdshader")
		grille.set_shader_parameter("fill_light",.20)
		return grille
	var mat:=StandardMaterial3D.new()
	mat.resource_name="Volt E-RS "+id
	mat.albedo_color=Color(FINISH[id][0])
	mat.metallic=FINISH[id][1]
	mat.roughness=FINISH[id][2]
	if id in ["Teal","Black","Cladding","Pearl","Steel","PodL","PodR"]:mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	if id in ["Hot","Trace"]:
		mat.emission_enabled=true
		mat.emission=mat.albedo_color
		mat.emission_energy_multiplier=.8
	mat.vertex_color_use_as_albedo=id in ["RimL","RimR"]
	if id in ["Amber","Leds"]:
		mat.resource_name="Warm white LED" if id=="Leds" else "Amber indicator"
		mat.emission_enabled=true
		mat.emission=Color("f1f8ff" if id=="Leds" else "ff951b")
		mat.emission_energy_multiplier=.72 if id=="Leds" else .01
	if id=="Reverse":mat.resource_name="lamp_reverseLens"
	return mat

static func _prepare(stock: Dictionary, grid: bool) -> Dictionary:
	var path: String=GRID if grid else PACK
	if kits.has(path):return kits[path]
	var scene:=load(path) as PackedScene
	if not scene:return {}
	var source:=scene.instantiate()
	var ready:={}
	for id in FINISH.keys()+["Mint","CapL","CapR","Stop","Louvres"]:
		if (id=="Coil" and grid) or (id=="Harness" and not grid):continue
		var part:=source.get_node_or_null(NodePath(id)) as MeshInstance3D
		if not part or not part.mesh:
			source.free()
			return {}
		var copy:=part.mesh.duplicate() as ArrayMesh
		var finish: String="Mint" if id in ["CapL","CapR"] else id
		copy.surface_set_material(0,stock[finish] if stock.has(finish) else _surface(finish))
		ready[id]=copy
	source.free()
	kits[path]=ready
	return ready

static func _mount(kit: Dictionary,parent: Node3D,id: String) -> MeshInstance3D:
	var mesh:=MeshInstance3D.new()
	mesh.name="VE08"+id
	mesh.mesh=kit[id]
	parent.add_child(mesh)
	return mesh

static func install(model: Node3D, garage: bool, grid:=false) -> void:
	var shell:=model.find_child("Shell",true,false) as Node3D
	if not shell or shell.has_node("VE08Mint"):return
	var stock:={}
	var old: Array[Node]=[]
	for child in shell.get_children():
		if child.name in ["volt-extended-panoramic-roof"]:
			old.append(child)
			continue
		if not child is MeshInstance3D or not child.name.begins_with("batch_Shell_"):continue
		var mat: Material=child.mesh.surface_get_material(0)
		if mat.resource_name=="exterior_paint":stock.Mint=mat
		elif mat.resource_name=="lamp_tailEmitter":stock.Stop=mat
		old.append(child)
	if stock.size()!=2:return
	var kit:=_prepare(stock,grid)
	if kit.is_empty():return
	var hubs:={}
	for suffix in ["fl","fr","rl","rr"]:
		var wheel:=model.find_child("wheel_"+suffix,true,false) as Node3D
		if not wheel:return
		var spin:=wheel.find_child("wheel_spin_"+suffix,true,false) as Node3D
		if not spin:return
		hubs[spin]="L" if suffix.ends_with("l") else "R"
		for child in wheel.get_children():
			if child is MeshInstance3D and child.name.begins_with("batch_wheel_"):old.append(child)
		old.append_array(spin.get_children())
	# Respect the face normal of each mirror. Housings follow the same pivot.
	var pivots:={}
	var windows:=shell.get_node_or_null("Glass") as Node3D
	if not windows:return
	old.append_array(windows.get_children())
	for side in ["left","right"]:
		var pivot:=shell.find_child(side+"-door-mirror",true,false) as Node3D
		if not pivot:return
		var glass:=pivot.get_node_or_null("mirror-"+side+"-surface") as MeshInstance3D
		if not glass:return
		pivot.position=Vector3(.986 if side=="left" else -.986,1.036,.302)
		pivots["PodL" if side=="left" else "PodR"]=pivot
		pivots["CapL" if side=="left" else "CapR"]=pivot
		glass.scale.y=1.28
		glass.position.z=-.004
		var size:=glass.mesh.get_aabb().size*glass.scale
		pivot.set_meta("mirror_size",[size.x,size.y])
		for child in pivot.get_children():
			if child!=glass and child is MeshInstance3D:old.append(child)
	for mesh in old:mesh.free()
	for id in kit:
		if id in ["RimL","RimR","BrakeL","BrakeR","TyreR","TyreL"]:continue
		if id=="Coil":
			for tag in ["fl","fr","rl","rr"]:
				var spring:=_mount(kit,shell,id)
				spring.name="VE08Coil_"+tag
				spring.position=Vector3(.654*(1 if tag.ends_with("l") else -1),.727,1.390 if tag.begins_with("f") else -1.390)
				spring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		if id=="Caster":
			if not garage:
				_mount(kit,shell,id).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			continue
		if id in pivots:
			_mount(kit,pivots[id],id)
			continue
		if id in ["Clear","Smoked","SideL","SideR"]:
			var anchor:=windows
			if id.begins_with("Side"):
				anchor=Node3D.new()
				anchor.name="VE08_"+id
				anchor.set_meta("native_cockpit_role","window_left" if id=="SideL" else "window_right")
				anchor.set_meta("cockpit_travel",.465)
				windows.add_child(anchor)
			var pane:=_mount(kit,anchor,id)
			pane.set_meta("native_glazing","clear" if id=="Clear" else "tinted")
			pane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		var panel:=_mount(kit,shell,id)
		if not garage:panel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for spin in hubs:
		_mount(kit,spin,"Rim"+hubs[spin])
		_mount(kit,spin,"Tyre"+hubs[spin])
		_mount(kit,spin.get_parent(),"Brake"+hubs[spin])
	if not grid and shell.has_node("Cockpit"):
		preload("res://scripts/presentation/volt_trim.gd").install(shell,garage)
	if garage:
		# Bring out the recessed front grille and rear diffuser.
		for side in [-1,1]:
			var bounce:=OmniLight3D.new()
			bounce.position=Vector3(0,1.85,3.6*side)
			bounce.omni_range=5.
			bounce.light_energy=2.3
			bounce.light_color=Color("f6f7ff")
			bounce.light_specular=.13
			bounce.light_cull_mask=2
			shell.add_child(bounce)
