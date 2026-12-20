extends RefCounted
## Sheet 06/B. The baked pieces share the body coordinate frame. Move them
## to the live pivots once, without scaling the movement of the controls.
const PACK = "res://assets/interiors/kerbside-trim.glb"
const DAY = "res://assets/interiors/kerbside-daylight.png"
const Interior = preload("res://scripts/presentation/aurora_trim.gd")
const EYE := Vector3(.323,1.356,-.172)
const BONNET := Vector3(0,1.356,.878)
const DIALS = ["fan","temperature","distribution"]
const BUTTONS = ["lights","wipers","dim","lamp","hazard"]

static func frame_camera(frame:Dictionary,mode:String,pose:Transform3D,anchor:Vector3)->void:
	# Apply framing before orbit and obstacle correction, keeping the live
	# suspension, look controls, speed-dependent lens and horizon stabilizer.
	if mode=="chase":
		var offset:Vector3=anchor-frame.position
		frame.position+=Vector3(offset.x*.115,.54,offset.z*.115)
		frame.target.y+=.19
	elif mode=="cockpit":
		frame.target-=pose.basis.y*1.14
		frame.fov-=1.
	elif mode=="hood":
		frame.target-=pose.basis.y*.79
		frame.fov-=5.

const AXES = {
	"shifter":Vector3(0,.626,.174),
	"handbrake":Vector3(-.113,.584,.058),
	"pedal_brake":Vector3(.325,.651,.807),
	"pedal_clutch":Vector3(.429,.651,.807),
	"pedal_throttle":Vector3(.218,.651,.807)
}
static var source: PackedScene

static func _anchor(parent: Node3D, role: String, p: Vector3, size: Vector3=Vector3.ZERO) -> Node3D:
	var node:=Node3D.new()
	node.name="KT06_"+role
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
	if not cockpit or not rim or cockpit.has_node("KT06Tub"):return
	var pivots:={"Tub":cockpit,"Rim":rim}
	var old: Array[Node]=[]
	var cluster: MeshInstance3D
	var monitor: MeshInstance3D
	for child in cockpit.get_children():
		var origin:=str(child.get_meta("source_name",child.get_meta("extras",{}).get("source_name","")))
		if origin=="cockpit-instrument-display" or child.name=="cockpit-instrument-display":cluster=child
		elif origin=="rally-tripmeter" or child.name=="rally-tripmeter":monitor=child
		elif child!=rim and child.name not in ["cabin-rearview-mirror","rally-driver"]:old.append(child)
	if not cluster or not monitor:return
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
		var driver:=cockpit.get_node_or_null("rally-driver")
		if driver:old.append(driver)
	for node in old:node.free()
	for child in rim.get_children():
		if child is MeshInstance3D or child.name.begins_with("batch_"):child.free()
	rim.position=Vector3(.344,.979,.207)
	_glass(cluster,"cluster_screen",Vector3(.344,1.180,.389),Vector3(1.,1.32,1.))
	_glass(monitor,"telemetry_screen",Vector3(-.091,1.112,.468),Vector3(1.,1.15,1.))
	for role in AXES:pivots[role]=_anchor(cockpit,role,AXES[role])
	pivots.shifter.set_meta("selector_type","sequential")
	pivots.shifter.set_meta("spring_return",true)
	for i in 3:
		var dial:=_anchor(cockpit,DIALS[i]+"_dial",Vector3(-.237-.067*i,.906,.459),Vector3(.058,.058,.048))
		var spindle: String=DIALS[i]+"_spindle"
		pivots[spindle]=_anchor(dial,spindle,Vector3.ZERO)
	for i in 5:
		var button:=_anchor(cockpit,BUTTONS[i]+"_switch",Vector3(.024-.057*i,1.006,.430),Vector3(.049,.051,.056))
		var lever: String=BUTTONS[i]+"_lever"
		pivots[lever]=button if BUTTONS[i]=="hazard" else _anchor(button,lever,Vector3.ZERO)
	var finish:=ShaderMaterial.new()
	finish.shader=Interior.FINISH
	finish.set_shader_parameter("baked_light",load(DAY))
	finish.set_shader_parameter("detail",load(Interior.FIBRE))
	finish.set_shader_parameter("kerbside",true)
	finish.set_shader_parameter("studio",garage)
	finish.set_shader_parameter("rest_to_car",Transform3D.IDENTITY)
	for id in names:
		var part:=parts.get_node(NodePath(id)) as MeshInstance3D
		var pivot: Node3D=pivots[id]
		part.owner=null
		parts.remove_child(part)
		part.name="KT06"+id
		part.transform=pivot.global_transform.affine_inverse()*shell.global_transform
		part.material_override=finish
		pivot.add_child(part)
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if id=="Tub" or id=="Rim":
			preload("res://scripts/presentation/kerbside_hardware.gd").fit(part,id=="Rim")
	parts.free()
