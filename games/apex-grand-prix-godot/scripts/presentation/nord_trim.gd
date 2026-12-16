extends RefCounted
## Model sheet 03/B. All mesh vertices are in the common body frame.
const PACK = "res://assets/interiors/nord-trim.glb"
const DAY = "res://assets/interiors/nord-daylight.png"
const Interior = preload("res://scripts/presentation/aurora_trim.gd")
const DIALS = ["fan","temperature","distribution"]
const BUTTONS = ["lights","wipers","hazard","dim","lamp"]
const GROUPS = ["Tub","Rim","pedal_clutch","pedal_brake","pedal_throttle","shifter","boot","Domes"]
static var source: PackedScene

static func _anchor(parent: Node3D, role: String, p: Vector3, size: Vector3=Vector3.ZERO) -> Node3D:
	var node:=Node3D.new()
	node.name="NR03_"+role
	node.set_meta("native_cockpit_role",role)
	node.position=p
	if size!=Vector3.ZERO:node.set_meta("interaction_size",[size.x,size.y,size.z])
	parent.add_child(node)
	return node

static func install(shell: Node3D, garage: bool) -> void:
	var cockpit:=shell.get_node_or_null("Cockpit") as Node3D
	var rim:=shell.find_child("cockpit_steering",true,false) as Node3D
	if not cockpit or not rim or cockpit.has_node("NR03Tub"):return
	var pivots:={"Tub":cockpit,"Rim":rim}
	var old: Array[Node]=[]
	for child in cockpit.get_children():
		var role:=str(child.get_meta("native_cockpit_role",""))
		if role in ["pedal_clutch","pedal_brake","pedal_throttle","shifter"]:pivots[role]=child
		elif role=="cabin_lamp":pivots.Domes=child
		elif role.ends_with("_switch") or role.ends_with("_dial"):old.append(child)
		elif child is MeshInstance3D and child.name.begins_with("batch_"):old.append(child)
	if pivots.size()!=7:return
	var names:=GROUPS.duplicate()
	for id in DIALS:names.append(id+"_spindle")
	for id in BUTTONS:names.append(id+"_cap")
	if not source:source=load(PACK) as PackedScene
	if not source:return
	var parts:=source.instantiate()
	for id in names:
		var mesh:=parts.get_node_or_null(NodePath(id)) as MeshInstance3D
		if not mesh or not mesh.mesh:
			parts.free()
			return
	for node in old:node.free()
	for anchor in pivots.values():
		if anchor==cockpit:continue
		for child in anchor.get_children():
			if child is MeshInstance3D and child.name.begins_with("batch_"):child.free()
	cockpit.get_node("cabin-rearview-mirror").position.y=1.177
	rim.position=Vector3(.35,.831,.114)
	var display:=cockpit.get_node("instrument-display") as MeshInstance3D
	display.position=Vector3(.35,.882,.258)
	display.scale=Vector3(.8125,.8125,1.)
	pivots.shifter.position=Vector3(0,.489,-.060)
	pivots.shifter.set_meta("selector_type","dct")
	pivots.boot=_anchor(cockpit,"shift_boot",pivots.shifter.position)
	for i in 3:
		var dial:=_anchor(cockpit,DIALS[i]+"_dial",Vector3(.083*(1-i),.616,.278),Vector3(.072,.072,.054))
		var spindle: String=DIALS[i]+"_spindle"
		pivots[spindle]=_anchor(dial,spindle,Vector3.ZERO)
	for i in 5:
		var button:=_anchor(cockpit,BUTTONS[i]+"_switch",Vector3(.052*(2-i),.697,.275),Vector3(.046,.044,.026))
		var cap: String=BUTTONS[i]+"_cap"
		pivots[cap]=_anchor(button,cap,Vector3.ZERO)
	var finish:=ShaderMaterial.new()
	finish.shader=Interior.FINISH
	finish.set_shader_parameter("baked_light",load(DAY))
	finish.set_shader_parameter("detail",load(Interior.FIBRE))
	finish.set_shader_parameter("nord",true)
	finish.set_shader_parameter("studio",garage)
	finish.set_shader_parameter("rest_to_car",Transform3D.IDENTITY)
	for id in names:
		var part:=parts.get_node(NodePath(id)) as MeshInstance3D
		var pivot: Node3D=pivots[id]
		part.owner=null
		parts.remove_child(part)
		part.name="NR03"+id
		part.transform=pivot.global_transform.affine_inverse()*shell.global_transform
		if id=="boot":
			part.set_surface_override_material(0,finish)
		elif id=="Domes":
			var lamp:=StandardMaterial3D.new()
			lamp.albedo_color=Color("f9e3ca")
			lamp.emission_enabled=true
			lamp.emission=lamp.albedo_color
			lamp.emission_energy_multiplier=.72 if garage else .04
			part.material_override=lamp
		else:
			part.material_override=finish
		pivot.add_child(part)
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parts.free()
