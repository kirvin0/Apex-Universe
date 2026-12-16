extends RefCounted
## Sheet 04/B. The baked pieces share the body coordinate frame. Move them
## to the live pivots once, without scaling the movement of the controls.
const PACK = "res://assets/interiors/tempest-trim.glb"
const DAY = "res://assets/interiors/tempest-daylight.png"
const Interior = preload("res://scripts/presentation/aurora_trim.gd")
const DIALS = ["fan","temperature","distribution"]
const BUTTONS = ["lights","wipers","hazard","dim","lamp"]
const AXES = {
	"shifter":Vector3(0,.470,.054),
	"pedal_brake":Vector3(.344,.437,.812),
	"pedal_throttle":Vector3(.240,.437,.812),
	"paddle_up":Vector3(.244,.649,.206),
	"paddle_down":Vector3(.444,.649,.206)
}
static var source: PackedScene

static func _anchor(parent: Node3D, role: String, p: Vector3, size: Vector3=Vector3.ZERO) -> Node3D:
	var node:=Node3D.new()
	node.name="TX04_"+role
	node.set_meta("native_cockpit_role",role)
	node.position=p
	if size!=Vector3.ZERO:node.set_meta("interaction_size",[size.x,size.y,size.z])
	parent.add_child(node)
	return node

static func _glass(face: MeshInstance3D, role: String, p: Vector3, size: Vector3) -> void:
	face.position=p
	face.scale=size
	face.set_meta("native_cockpit_role",role)
	face.set_meta("native_display_surface",true)
	face.set_meta("flip_vertical",true)

static func install(shell: Node3D, garage: bool) -> void:
	var cockpit:=shell.get_node_or_null("Cockpit") as Node3D
	var rim:=shell.find_child("cockpit_steering",true,false) as Node3D
	if not cockpit or not rim or cockpit.has_node("TX04Tub"):return
	var pivots:={"Tub":cockpit,"Rim":rim}
	var old: Array[Node]=[]
	var cluster: MeshInstance3D
	var monitor: MeshInstance3D
	for child in cockpit.get_children():
		var origin:=str(child.get_meta("source_name",child.get_meta("extras",{}).get("source_name","")))
		if origin=="cockpit-instrument-display":cluster=child
		elif origin=="track-console-display":monitor=child
		elif child!=rim and child.name not in ["cabin-rearview-mirror","tempest-helmet-and-suit"]:old.append(child)
	if not cluster or not monitor:return
	var names:=pivots.keys()+AXES.keys()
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
	if garage:
		var driver:=cockpit.get_node_or_null("tempest-helmet-and-suit")
		if driver:old.append(driver)
	for node in old:node.free()
	for child in rim.get_children():
		if child is MeshInstance3D or child.name.begins_with("batch_"):child.free()
	var mirror:=cockpit.get_node("cabin-rearview-mirror") as Node3D
	for child in mirror.get_children():
		if child.name.begins_with("batch_"):child.free()
	mirror.position.y=1.028
	rim.position=Vector3(.344,.661,.168)
	_glass(cluster,"cluster_screen",Vector3(.344,.822,.340),Vector3(1.,1.30,1.))
	_glass(monitor,"telemetry_screen",Vector3(0,.798,.415),Vector3(.802,.802,1.))
	for role in AXES:pivots[role]=_anchor(cockpit,role,AXES[role])
	pivots.shifter.set_meta("selector_type","dct")
	for i in 3:
		var dial:=_anchor(cockpit,DIALS[i]+"_dial",Vector3(.087*(1-i),.510,.349),Vector3(.073,.073,.060))
		var spindle: String=DIALS[i]+"_spindle"
		pivots[spindle]=_anchor(dial,spindle,Vector3.ZERO)
	for i in 5:
		var button:=_anchor(cockpit,BUTTONS[i]+"_switch",Vector3(.052*(2-i),.580,.348),Vector3(.045,.037,.026))
		var cap: String=BUTTONS[i]+"_cap"
		pivots[cap]=_anchor(button,cap,Vector3.ZERO)
	var finish:=ShaderMaterial.new()
	finish.shader=Interior.FINISH
	finish.set_shader_parameter("baked_light",load(DAY))
	finish.set_shader_parameter("detail",load(Interior.FIBRE))
	finish.set_shader_parameter("tempest",true)
	finish.set_shader_parameter("studio",garage)
	finish.set_shader_parameter("rest_to_car",Transform3D.IDENTITY)
	for id in names:
		var part:=parts.get_node(NodePath(id)) as MeshInstance3D
		var pivot: Node3D=pivots[id]
		part.owner=null
		parts.remove_child(part)
		part.name="TX04"+id
		part.transform=pivot.global_transform.affine_inverse()*shell.global_transform
		part.material_override=finish
		pivot.add_child(part)
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parts.free()
