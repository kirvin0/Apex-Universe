extends RefCounted
## Sheet 05/B. The baked pieces share the body coordinate frame. Move them
## to the live pivots once, without scaling the movement of the controls.
const EYE := Vector3(.248,.899,-.332)
const PACK = "res://assets/interiors/pinnacle-trim.glb"
const LITE = "res://assets/interiors/pinnacle-lite.glb"
const DAY = "res://assets/interiors/pinnacle-daylight.png"
const Interior = preload("res://scripts/presentation/aurora_trim.gd")
const DIALS = ["fan","temperature","distribution"]
const BUTTONS = ["lights","wipers","hazard","dim","lamp"]
const AXES = {
	"shifter":Vector3(0,.470,.040),
	"pedal_brake":Vector3(.292,.410,.609),
	"pedal_clutch":Vector3(.421,.410,.609),
	"pedal_throttle":Vector3(.183,.410,.609),
	"paddle_up":Vector3(.178,.595,.137),
	"paddle_down":Vector3(.386,.595,.137),
	"oil_needle":Vector3(-.168,.573,.225),
	"water_needle":Vector3(-.238,.573,.225),
	"brake_needle":Vector3(-.308,.573,.225)
}
static var sources := {}

static func _anchor(parent: Node3D, role: String, p: Vector3, size: Vector3=Vector3.ZERO) -> Node3D:
	var node:=Node3D.new()
	node.name="PV05_"+role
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

static func install(shell: Node3D, garage: bool, compact: bool=false) -> void:
	var cockpit:=shell.get_node_or_null("Cockpit") as Node3D
	var rim:=shell.find_child("cockpit_steering",true,false) as Node3D
	if not cockpit or not rim or cockpit.has_node("PV05Tub"):return
	var pivots:={"Tub":cockpit,"Rim":rim}
	var old: Array[Node]=[]
	var cluster: MeshInstance3D
	var monitor: MeshInstance3D
	for child in cockpit.get_children():
		var origin:=str(child.get_meta("source_name",child.get_meta("extras",{}).get("source_name","")))
		if origin=="cockpit-instrument-display":cluster=child
		elif origin=="pinnacle-aero-display":monitor=child
		elif child!=rim and child.name not in ["cabin-rearview-mirror","pinnacle-driver"]:old.append(child)
	if not cluster or not monitor:return
	var names:=pivots.keys()+AXES.keys()
	for id in DIALS:names.append(id+"_spindle")
	names.append("hazard_lever")
	for id in BUTTONS:
		if id!="hazard":names.append(id+"_lever")
	var path:=LITE if compact else PACK
	if not sources.has(path):sources[path]=load(path)
	var source:=sources[path] as PackedScene
	if not source:return
	var parts:=source.instantiate()
	for id in names:
		var mesh:=parts.get_node_or_null(NodePath(id)) as MeshInstance3D
		if not mesh or not mesh.mesh:
			parts.free()
			return
	if garage:
		var driver:=cockpit.get_node_or_null("pinnacle-driver")
		if driver:old.append(driver)
	for node in old:node.free()
	for child in rim.get_children():
		if child is MeshInstance3D or child.name.begins_with("batch_"):child.free()
	rim.position=Vector3(.282,.610,.091)
	_glass(cluster,"cluster_screen",Vector3(.282,.750,.221),Vector3(1.,1.14,1.))
	_glass(monitor,"telemetry_screen",Vector3(-.238,.513,.236),Vector3(.83,.64,1.))
	for role in AXES:pivots[role]=_anchor(cockpit,role,AXES[role])
	pivots.shifter.set_meta("selector_type","open_gate")
	for i in 3:
		var gauge: String=["oil","water","brake"][i]
		_anchor(cockpit,gauge+"_gauge",AXES[gauge+"_needle"])
		var dial:=_anchor(cockpit,DIALS[i]+"_dial",Vector3(.068*(1-i),.484,.180),Vector3(.058,.034,.058))
		dial.rotation.x=PI/2
		var spindle: String=DIALS[i]+"_spindle"
		pivots[spindle]=_anchor(dial,spindle,Vector3.ZERO)
	for i in 5:
		var button:=_anchor(cockpit,BUTTONS[i]+"_switch",Vector3(.042*(2-i),.573,.242),Vector3(.035,.045,.054))
		if i==2:
			pivots.hazard_lever=button
		else:
			var lever: String=BUTTONS[i]+"_lever"
			pivots[lever]=_anchor(button,lever,Vector3.ZERO)
	var finish:=ShaderMaterial.new()
	finish.shader=Interior.FINISH
	finish.set_shader_parameter("baked_light",load(DAY))
	finish.set_shader_parameter("detail",load(Interior.FIBRE))
	finish.set_shader_parameter("pinnacle",true)
	finish.set_shader_parameter("studio",garage)
	finish.set_shader_parameter("rest_to_car",Transform3D.IDENTITY)
	for id in names:
		var part:=parts.get_node(NodePath(id)) as MeshInstance3D
		var pivot: Node3D=pivots[id]
		part.owner=null
		parts.remove_child(part)
		part.name="PV05"+id
		part.transform=pivot.global_transform.affine_inverse()*shell.global_transform
		part.material_override=finish
		part.lod_bias=3.0 if not compact else 1.0
		pivot.add_child(part)
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parts.free()


# The selector carriage translates along the machined gate. Cross-row
# changes have to clear the detent before moving sideways.
static func select_gear(entry: Dictionary, gear: int, reverse: bool, dt: float) -> void:
	var lane:=0.
	var slot:=0.
	if reverse: slot=-.048
	elif gear==7: slot=.048
	elif gear>0:
		lane=.032 if gear<=2 else -.032 if gear>=5 else 0.
		slot=.031 if gear%2 else -.031
	var p:Vector3=entry.node.position-entry.base.origin
	var travel:=maxf(0.,dt)*.76
	for i in 3:
		var dx:=lane-p.x
		var target:=Vector3(lane,0,slot)
		if absf(dx)>.00001:
			target=Vector3(p.x,0,0) if absf(p.z)>.00001 else Vector3(lane,0,0)
		var prev:=p
		p=p.move_toward(target,travel)
		travel-=p.distance_to(prev)
		if travel<=.00001:break
	entry.node.position=entry.base.origin+p
