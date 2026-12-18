extends RefCounted
## Sheet 07/B. The baked pieces share the body coordinate frame. Move them
## to the live pivots once, without scaling the movement of the controls.
const PACK = "res://assets/interiors/cinder-trim.glb"
const DAY = "res://assets/interiors/cinder-daylight.png"
const Interior = preload("res://scripts/presentation/aurora_trim.gd")
const DIALS = ["fan","temperature","distribution"]
const BUTTONS = ["lights","wipers","dim","lamp","hazard"]
const AXES = {
	"shifter":Vector3(0,.495,.056), "shift_boot":Vector3(0,.495,.056),
	"pedal_brake":Vector3(.345,.481,.675),
	"pedal_clutch":Vector3(.461,.481,.675),
	"pedal_throttle":Vector3(.225,.481,.675),
	"oil_needle":Vector3(.078,.802,.358),
	"water_needle":Vector3(0,.802,.358),
	"brake_needle":Vector3(-.078,.802,.358)
}
static var source: PackedScene

static func _anchor(parent: Node3D, role: String, p: Vector3, size: Vector3=Vector3.ZERO) -> Node3D:
	var node:=Node3D.new()
	node.name="CN07_"+role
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
	if not cockpit or not rim or cockpit.has_node("CN07Tub"):return
	var pivots:={"Tub":cockpit,"Rim":rim}
	var old: Array[Node]=[]
	var cluster: MeshInstance3D
	for child in cockpit.get_children():
		var origin:=str(child.get_meta("source_name",child.get_meta("extras",{}).get("source_name","")))
		if origin=="cockpit-instrument-display" or child.name=="cockpit-instrument-display":cluster=child
		elif child!=rim and child.name not in ["cabin-rearview-mirror","cinder-driver"]:old.append(child)
	if not cluster:return
	var names:=pivots.keys()+AXES.keys()
	for id in DIALS:names.append(id+"_spindle")
	names.append("hazard_lever")
	for id in BUTTONS:
		if id!="hazard":names.append(id+"_lever")
	if not source:source=load(PACK) as PackedScene
	if not source:return
	var parts:=source.instantiate()
	for id in names:
		var mesh:=parts.get_node_or_null(NodePath(id)) as MeshInstance3D
		if not mesh or not mesh.mesh:
			parts.free()
			return
	if garage:
		var driver:=cockpit.get_node_or_null("cinder-driver")
		if driver:old.append(driver)
	for node in old:node.free()
	for child in rim.get_children():
		if child is MeshInstance3D or child.name.begins_with("batch_"):child.free()
	rim.position=Vector3(.344,.789,.123)
	_glass(cluster,"cluster_screen",Vector3(.344,1.015,.304),Vector3(1.,1.30,1.))
	for role in AXES:pivots[role]=_anchor(cockpit,role,AXES[role])
	pivots.shifter.set_meta("selector_type","manual")
	for i in 3:
		var gauge: String=["oil","water","brake"][i]
		_anchor(cockpit,gauge+"_gauge",AXES[gauge+"_needle"])
		var dial:=_anchor(cockpit,DIALS[i]+"_dial",Vector3(.073*(1-i),.600,.382),Vector3(.058,.058,.048))
		var spindle: String=DIALS[i]+"_spindle"
		pivots[spindle]=_anchor(dial,spindle,Vector3.ZERO)
	for i in 5:
		var button:=_anchor(cockpit,BUTTONS[i]+"_switch",Vector3(.048*(2-i),.707,.364),Vector3(.044,.045,.056))
		var lever: String=BUTTONS[i]+"_lever"
		pivots[lever]=button if BUTTONS[i]=="hazard" else _anchor(button,lever,Vector3.ZERO)
	var finish:=ShaderMaterial.new()
	finish.shader=Interior.FINISH
	finish.set_shader_parameter("baked_light",load(DAY))
	finish.set_shader_parameter("detail",load(Interior.FIBRE))
	finish.set_shader_parameter("cinder",true)
	finish.set_shader_parameter("studio",garage)
	finish.set_shader_parameter("rest_to_car",Transform3D.IDENTITY)
	for id in names:
		var part:=parts.get_node(NodePath(id)) as MeshInstance3D
		var pivot: Node3D=pivots[id]
		part.owner=null
		parts.remove_child(part)
		part.name="CN07"+id
		part.transform=pivot.global_transform.affine_inverse()*shell.global_transform
		if id=="shift_boot":part.set_surface_override_material(0,finish)
		else:part.material_override=finish
		pivot.add_child(part)
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parts.free()
