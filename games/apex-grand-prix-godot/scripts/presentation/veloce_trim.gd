extends RefCounted
## Model sheet 02/B. All parts are authored in the same rest frame. Fit once,
## before colour overrides, glass splitting or the first physics tick.
const PACK = "res://assets/interiors/veloce-trim.glb"
const DAY = "res://assets/interiors/veloce-daylight.png"
const Interior = preload("res://scripts/presentation/aurora_trim.gd")
const SENSORS = ["oil","water","brake"]
const DIALS = ["fan","temperature","distribution"]
const TOGGLES = ["lamp","lights","wipers","dim"]
const MOVING = ["pedal_clutch","pedal_brake","pedal_throttle","paddle_up","paddle_down",
	"vent_left","vent_right","vent_center_left","vent_center_right","shifter"]
static var source: PackedScene

static func _anchor(parent: Node3D, role: String, p: Vector3, size: Vector3=Vector3.ZERO) -> Node3D:
	var node:=Node3D.new()
	node.name="GT02_"+role
	node.set_meta("native_cockpit_role",role)
	node.position=p
	if size!=Vector3.ZERO:node.set_meta("interaction_size",[size.x,size.y,size.z])
	parent.add_child(node)
	return node

static func install(model: Node3D, garage: bool) -> void:
	var cockpit:=model.find_child("Cockpit",true,false) as Node3D
	var rim:=model.find_child("cockpit_steering",true,false) as Node3D
	if not cockpit or not rim or cockpit.has_node("GT02Tub"):return
	var pivots: Dictionary={"Tub":cockpit,"Rim":rim}
	var names:=pivots.keys()+MOVING
	var old: Array[Node]=[]
	for child in cockpit.find_children("*","Node3D",true,false):
		var role:=str(child.get_meta("native_cockpit_role",""))
		if role in MOVING:pivots[role]=child
		elif role in ["lights_switch","wipers_switch","hazard_switch","fan_dial","temperature_dial","distribution_dial"]:
			old.append(child)
		if child is MeshInstance3D and child.name.begins_with("batch_") and child.get_parent() in pivots.values():
			old.append(child)
	for role in MOVING:
		if not pivots.has(role):return
	for id in SENSORS:names.append(id+"_needle")
	for id in DIALS:names.append(id+"_spindle")
	for id in TOGGLES:names.append(id+"_lever")
	names.append("hazard_cap")
	if not source:source=load(PACK) as PackedScene
	if not source:return
	var parts:=source.instantiate()
	for id in names:
		var mesh:=parts.get_node_or_null(NodePath(id)) as MeshInstance3D
		if not mesh or not mesh.mesh:
			parts.free()
			return
	for node in old:node.free()
	for i in 3:
		var sensor:=_anchor(cockpit,SENSORS[i]+"_gauge", Vector3(.083*(1-i),.757,.413))
		var needle: String=SENSORS[i]+"_needle"
		pivots[needle]=_anchor(sensor,needle,Vector3.ZERO)
		var dial:=_anchor(cockpit,DIALS[i]+"_dial", Vector3(.081*(1-i),.612,.404),Vector3(.058,.058,.052))
		var spindle: String=DIALS[i]+"_spindle"
		pivots[spindle]=_anchor(dial,spindle,Vector3.ZERO)
	for i in 4:
		var toggle:=_anchor(cockpit,TOGGLES[i]+"_switch",Vector3(.090-i*.045,.686,.414),Vector3(.036,.039,.044))
		var handle: String=TOGGLES[i]+"_lever"
		pivots[handle]=_anchor(toggle,handle,Vector3.ZERO)
	var emergency:=_anchor(cockpit,"hazard_switch",Vector3(-.094,.686,.414),Vector3(.040,.042,.034))
	pivots.hazard_cap=_anchor(emergency,"hazard_cap",Vector3.ZERO)
	var centre:=cockpit.get_node_or_null("cabin-rearview-mirror") as Node3D
	if centre:
		centre.position.y=1.158
		for child in centre.get_children():
			if child.name.begins_with("batch_"):child.free()
	pivots.shifter.position=Vector3(.015,.510,.123)
	pivots.shifter.set_meta("selector_type","dct")
	pivots.vent_left.position=Vector3(.636,.832,.421)
	pivots.vent_right.position=Vector3(-.636,.832,.421)
	pivots.vent_center_left.position=Vector3(.076,.842,.414)
	pivots.vent_center_right.position=Vector3(-.076,.842,.414)
	var finish:=ShaderMaterial.new()
	finish.shader=Interior.FINISH
	finish.set_shader_parameter("baked_light",load(DAY))
	finish.set_shader_parameter("detail",load(Interior.FIBRE))
	finish.set_shader_parameter("veloce",true)
	finish.set_shader_parameter("studio",garage)
	finish.set_shader_parameter("rest_to_car",Transform3D.IDENTITY)
	for id in names:
		var part:=parts.get_node(NodePath(id)) as MeshInstance3D
		var pivot: Node3D=pivots[id]
		part.owner=null
		parts.remove_child(part)
		part.name="GT02"+id
		part.transform=pivot.global_transform.affine_inverse()*model.global_transform
		part.material_override=finish
		pivot.add_child(part)
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parts.free()
