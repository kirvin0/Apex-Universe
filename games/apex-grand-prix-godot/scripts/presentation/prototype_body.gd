extends RefCounted
## Two mid-engine prototype rigs use the same material channels, but separate
## assets and mounts. The cache key is the full GLB path, never a paint colour.
var gtr: bool
var prefix: String
var full_path: String
var grid_path: String
var cabin: GDScript
var finishes: Dictionary

func _init(is_gt_r: bool, full: String, grid: String, interior: GDScript) -> void:
	gtr=is_gt_r
	prefix="GT10" if gtr else "SR09"
	full_path=full
	grid_path=grid
	cabin=interior
	finishes=FINISH.duplicate()
	if gtr:
		finishes.merge({
			"Coil":["cdd916",.36,.3], "Harness":["e2ec17",.02,.58],
			"Pearl":["fff6df",.08,.32], "Gold":["d8ac80",.76,.25],
			"WingLip":["d2dc32",.6,.23], "BrakeL":["d71a0b",.48,.29],
			"BrakeR":["d71a0b",.48,.29],
		},true)

const FINISH = {
	"TyreL":["202128",0.,.73], "TyreR":["202128",0.,.73],
	"Coil":["824dc6",.3,.33],
	"Cabin":["171b21",.06,.77], "Harness":["a04ad2",.02,.58],
	"Caster":["111111",0.,1.], "Pearl":["f0f3f5",.03,.39],
	"Carbon":["22242b",.48,.33], "Gold":["d79c68",.68,.22],
	"Vanes":["101117",.16,.41], "Back":["08090b",0.,.86],
	"Wing":["212229",.50,.25], "Bright":["e4e3e1",.81,.23],
	"WingLip":["7958c8",.60,.23], "PodL":["202126",.48,.27], "PodR":["202126",.48,.27],
	"SideL":["162733",0.,.12], "SideR":["162733",0.,.12], "Clear":["708391",0.,.15],
	"BrakeL":["4a454b",.36,.41], "BrakeR":["4a454b",.36,.41],
	"RimL":["c7c7c8",.65,.32], "RimR":["c7c7c8",.65,.32],
	"Ruby":["760612",.29,.21], "Reverse":["bfc3cc",.54,.21],
	"Amber":["973e0f",.2,.23], "Leds":["e4efff",.13,.21]
}
static var kits := {}

func _surface(id: String) -> Material:
	if id in ["TyreL","TyreR"]:
		var tire:=ShaderMaterial.new()
		tire.shader=preload("res://scripts/presentation/pinnacle_tyre.gdshader")
		tire.set_shader_parameter("tread_scale",Vector3(245./238.,370./360.,370./360.) if gtr else Vector3(245./206.,370./340.,370./340.))
		tire.resource_name="GT radial" if gtr else "SR radial"
		return tire
	if id in ["Carbon","Wing"]:
		var carbon:=ShaderMaterial.new()
		carbon.shader=preload("res://scripts/presentation/pinnacle_carbon.gdshader")
		carbon.set_shader_parameter("wing",id=="Wing")
		return carbon
	if id=="Louvres":
		var grille := ShaderMaterial.new()
		grille.shader=preload("res://scripts/presentation/veloce_grille.gdshader")
		grille.set_shader_parameter("fill_light",.20)
		return grille
	var mat:=StandardMaterial3D.new()
	mat.resource_name=("GT-R " if gtr else "Stratos R ")+id
	mat.albedo_color=Color(finishes[id][0])
	mat.metallic=finishes[id][1]
	mat.roughness=finishes[id][2]
	if id in ["Carbon","Bumper","Pearl","Vanes","Back","Wing","Harness","Cabin"]:mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo=id in ["RimL","RimR"]
	if id in ["Amber","Leds"]:
		mat.resource_name="Warm white LED" if id=="Leds" else "Amber indicator"
		mat.emission_enabled=true
		mat.emission=Color("f1f8ff" if id=="Leds" else "ff951b")
		mat.emission_energy_multiplier=.72 if id=="Leds" else .01
	if id=="Reverse":mat.resource_name="lamp_reverseLens"
	return mat

func _prepare(stock: Dictionary, compact: bool) -> Dictionary:
	var path:= grid_path if compact else full_path
	if kits.has(path):return kits[path]
	var scene:=load(path) as PackedScene
	if not scene:return {}
	var source:=scene.instantiate()
	var ready:={}
	for id in finishes.keys()+["Jade","Stop","Louvres"]:
		if id in ["Harness","Cabin"] and not compact:continue
		if id=="Coil" and compact:continue
		var part:=source.get_node_or_null(NodePath(id)) as MeshInstance3D
		if not part or not part.mesh:
			source.free()
			return {}
		var copy:=part.mesh.duplicate() as ArrayMesh
		var finish_id: String="Jade" if id=="WingLip" else id
		copy.surface_set_material(0,stock[finish_id] if stock.has(finish_id) else _surface(id))
		ready[id]=copy
	source.free()
	kits[path]=ready
	return ready

func _mount(kit: Dictionary,parent: Node3D,id: String) -> MeshInstance3D:
	var mesh:=MeshInstance3D.new()
	mesh.name=prefix+id
	mesh.mesh=kit[id]
	# Preserve specular continuity on the crowns at chase-camera distance.
	if id in ["Jade","Carbon","Clear","Wing"]:mesh.lod_bias=8.0
	parent.add_child(mesh)
	return mesh

func install(model: Node3D, garage: bool, quality: String="high", opponent: bool=false) -> void:
	var shell:=model.find_child("Shell",true,false) as Node3D
	if not shell or shell.has_node(prefix+"Jade"):return
	var stock:={}
	var old: Array[Node]=[]
	for child in shell.get_children():
		if not child is MeshInstance3D or not child.name.begins_with("batch_Shell_"):continue
		var mat: Material=child.mesh.surface_get_material(0)
		if mat.resource_name=="exterior_paint":stock.Jade=mat
		elif mat.resource_name=="lamp_tailEmitter":stock.Stop=mat
		old.append(child)
	if stock.size()!=2:return
	var compact:=opponent or quality=="low"
	var kit:=_prepare(stock,compact)
	if kit.is_empty():return
	var hubs:={}
	for suffix in ["fl","fr","rl","rr"]:
		var wheel:=model.find_child("wheel_"+suffix,true,false) as Node3D
		if not wheel:return
		var spin:=wheel.find_child("wheel_spin_"+suffix,true,false) as Node3D
		if not spin:return
		hubs[spin]="L" if suffix.ends_with("l") else "R"
		# The brake body follows the knuckle, the disc follows the rim.
		for child in wheel.get_children():
			if child is MeshInstance3D and child.name.begins_with("batch_wheel_"):old.append(child)
		for child in spin.get_children():
			if child is MeshInstance3D and child.mesh:
				old.append(child)
	# Respect the face normal of each mirror. Housings follow the same pivot.
	var pivots:={}
	var wing:=shell.get_node_or_null("active_wing") as Node3D
	var windows:=shell.get_node_or_null("Glass") as Node3D
	if not wing or not windows:return
	for child in wing.get_children()+windows.get_children():
		if child is MeshInstance3D:old.append(child)
	for child in shell.get_children():
		if child.name=="stratos-targa-bridge" or (gtr and child.name.begins_with("gtr-")):old.append(child)
	for side in ["left","right"]:
		var pivot:=shell.find_child(side+"-door-mirror",true,false) as Node3D
		if not pivot:return
		var glass:=pivot.get_node_or_null("mirror-"+side+"-surface") as MeshInstance3D
		if not glass:return
		pivots["PodL" if side=="left" else "PodR"]=pivot
		var size:=glass.mesh.get_aabb().size*glass.scale
		pivot.set_meta("mirror_size",[size.x,size.y])
		for child in pivot.get_children():
			if child!=glass and child is MeshInstance3D:old.append(child)
	# Set the whole stalk assembly back to clear the passenger A-pillar.
	for pivot:Node3D in pivots.values():
		var side:=signf(pivot.position.x)
		pivot.position=Vector3(side*.960,.821,.395) if gtr else Vector3(side*.848,.828,.414)
	wing.position=Vector3(0,1.107,-1.929) if gtr else Vector3(0,1.092,-1.777)
	wing.rotation.x=deg_to_rad(10.0)
	for mesh in old:mesh.free()
	for id in kit:
		if id in ["Harness","Cabin"] and not opponent:continue
		if id in ["RimL","RimR","BrakeL","BrakeR","TyreL","TyreR"]:continue
		if id=="Coil":
			for tag in ["fl","fr","rl","rr"]:
				var spring:=_mount(kit,shell,id)
				spring.name=prefix+"Coil_"+tag
				var front:bool=tag.begins_with("f")
				if gtr:
					spring.position=Vector3(.558 if tag.ends_with("l") else -.558,.636,1.34 if front else -1.34)
				else:
					spring.position=Vector3((.524 if tag.begins_with("f") else .529)*(1 if tag.ends_with("l") else -1),.694,1.24 if tag.begins_with("f") else -1.24)
				spring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		if id=="Caster":
			if not garage:
				_mount(kit,shell,id).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			continue
		if id in ["WingLip","Wing"]:
			_mount(kit,wing,id)
			continue
		if id in pivots:
			_mount(kit,pivots[id],id)
			continue
		if id in ["Clear","SideL","SideR"]:
			var anchor:=windows
			if id!="Clear":
				anchor=Node3D.new()
				anchor.name=prefix+"_"+id
				anchor.set_meta("native_cockpit_role","window_left" if id=="SideL" else "window_right")
				anchor.set_meta("cockpit_travel",.422)
				windows.add_child(anchor)
			var pane:=_mount(kit,anchor,id)
			pane.set_meta("native_glazing","clear" if id=="Clear" else "tinted")
			pane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		var panel:=_mount(kit,shell,id)
		if not garage:panel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for spin in hubs:
		var tire:=_mount(kit,spin,"Tyre"+hubs[spin])
		if spin.name.begins_with("wheel_spin_r"):tire.scale.x=244.0/238.0 if gtr else 210.0/206.0
		_mount(kit,spin,"Rim"+hubs[spin])
		_mount(kit,spin.get_parent(),"Brake"+hubs[spin])
	if not opponent:
		cabin.install(shell,garage,compact)
		# Driving and reflection cameras read the same eye from the vehicle root.
		if shell.has_node("Cockpit/"+prefix+"Tub"):
			model.set_meta(&"gtr_eye" if gtr else &"stratos_eye",cabin.EYE)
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
