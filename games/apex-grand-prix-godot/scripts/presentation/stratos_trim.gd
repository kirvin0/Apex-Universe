extends RefCounted
## Sheet 09/B. The baked pieces share the body coordinate frame. Move them
## to the live pivots once, without scaling the movement of the controls.
const EYE := Vector3(.300,.987,-.37)
const PACK = "res://assets/interiors/stratos-trim.glb"
const LITE = "res://assets/interiors/stratos-lite.glb"
const DAY = "res://assets/interiors/stratos-daylight.png"
const Interior = preload("res://scripts/presentation/aurora_trim.gd")
const DIALS = ["fan","temperature","distribution"]
const BUTTONS = ["lights","wipers","hazard","dim","lamp"]
const AXES = {
	"shifter":Vector3(0,.416,.046),
	"pedal_brake":Vector3(.300,.433,.631),
	"pedal_clutch":Vector3(.441,.433,.631),
	"pedal_throttle":Vector3(.173,.433,.631)
}
static var sources := {}

static func _anchor(parent: Node3D, role: String, p: Vector3, size: Vector3=Vector3.ZERO) -> Node3D:
	var node:=Node3D.new()
	node.name="SR09_"+role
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
	if not cockpit or not rim or cockpit.has_node("SR09Tub"):return
	var pivots:={"Tub":cockpit,"Rim":rim}
	var old: Array[Node]=[]
	var cluster: MeshInstance3D
	var monitor: MeshInstance3D
	for child in cockpit.get_children():
		var origin:=str(child.get_meta("source_name",child.get_meta("extras",{}).get("source_name","")))
		if origin=="cockpit-instrument-display":cluster=child
		elif origin=="stratos-track-display":monitor=child
		elif child!=rim and child.name not in ["cabin-rearview-mirror","stratos-driver"]:old.append(child)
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
		var driver:=cockpit.get_node_or_null("stratos-driver")
		if driver:old.append(driver)
	for node in old:node.free()
	for child in rim.get_children():
		if child is MeshInstance3D or child.name.begins_with("batch_"):child.free()
	rim.position=Vector3(.300,.733,.115)
	_glass(cluster,"cluster_screen",Vector3(.300,.802,.198),Vector3(.71,1.28,1.))
	_glass(monitor,"telemetry_screen",Vector3(-.268,.717,.357),Vector3(.97,.92,1.))
	for role in AXES:pivots[role]=_anchor(cockpit,role,AXES[role])
	pivots.shifter.set_meta("spring_return",true)
	for i in 3:
		var dial:=_anchor(cockpit,DIALS[i]+"_dial",Vector3(.062*(1-i),.732,.327),Vector3(.054,.054,.044))
		var spindle: String=DIALS[i]+"_spindle"
		pivots[spindle]=_anchor(dial,spindle,Vector3.ZERO)
	for i in 5:
		var button:=_anchor(cockpit,BUTTONS[i]+"_switch",Vector3(.039*(-2-i),.619,.386),Vector3(.035,.045,.054))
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
	finish.set_shader_parameter("stratos",true)
	finish.set_shader_parameter("studio",garage)
	finish.set_shader_parameter("rest_to_car",Transform3D.IDENTITY)
	for id in names:
		var part:=parts.get_node(NodePath(id)) as MeshInstance3D
		var pivot: Node3D=pivots[id]
		part.owner=null
		parts.remove_child(part)
		part.name="SR09"+id
		part.transform=pivot.global_transform.affine_inverse()*shell.global_transform
		part.material_override=finish
		part.lod_bias=3.0 if not compact else 1.0
		pivot.add_child(part)
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parts.free()
	_center_mirror(cockpit)

static func _center_mirror(cockpit: Node3D) -> void:
	var face:=MeshInstance3D.new()
	face.name="SR09RearGlass"
	var screen:=QuadMesh.new()
	screen.size=Vector2(.211,.057)
	face.mesh=screen
	face.rotation.y=PI
	face.position=Vector3(0,1.044,.129)
	face.set_meta("native_cockpit_role","mirror_center")
	face.set_meta("native_display_surface",true)
	face.set_meta("mirror_size",[.211,.057])
	face.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cockpit.add_child(face)
