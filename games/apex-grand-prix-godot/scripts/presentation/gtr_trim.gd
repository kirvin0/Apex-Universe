extends RefCounted
## Sheet 10/B. The baked pieces share the body coordinate frame. Move them
## to the live pivots once, without scaling the movement of the controls.
const EYE := Vector3(.308,.972,-.366)
const PACK = "res://assets/interiors/apex-gt-trim.glb"
const LITE = "res://assets/interiors/apex-gt-lite.glb"
const DAY = "res://assets/interiors/apex-gt-daylight.png"
const Interior = preload("res://scripts/presentation/aurora_trim.gd")
const DIALS = ["fan","temperature","distribution"]
const SWITCHES = {
	"lights":Vector3(-.015,.547,.267), "wipers":Vector3(-.084,.547,.267), "dim":Vector3(-.153,.547,.267),
	"hazard":Vector3(-.049,.471,.231), "lamp":Vector3(-.119,.471,.231)
}
const AXES = {
	"handbrake":Vector3(0,.406,.117),
	"paddle_up":Vector3(.201,.746,.155), "paddle_down":Vector3(.415,.746,.155),
	"pedal_brake":Vector3(.374,.433,.631), "pedal_throttle":Vector3(.216,.433,.631)
}
static var sources := {}

static func _anchor(parent: Node3D, role: String, p: Vector3, size: Vector3=Vector3.ZERO) -> Node3D:
	var node:=Node3D.new()
	node.name="GT10_"+role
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
	if not cockpit or not rim or cockpit.has_node("GT10Tub"):return
	var pivots:={"Tub":cockpit,"Rim":rim}
	var old: Array[Node]=[]
	var cluster: MeshInstance3D
	var monitor: MeshInstance3D
	for child in cockpit.get_children():
		var origin:=str(child.get_meta("source_name",child.get_meta("extras",{}).get("source_name","")))
		if origin=="cockpit-instrument-display":cluster=child
		elif origin=="gtr-telemetry-display":monitor=child
		elif child!=rim and child.name!="gtr-helmet-and-racing-suit":old.append(child)
	if not cluster or not monitor:return
	var names:=pivots.keys()+AXES.keys()
	for id in DIALS:names.append(id+"_spindle")
	names.append("hazard_lever")
	for id in SWITCHES:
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
		var driver:=cockpit.get_node_or_null("gtr-helmet-and-racing-suit")
		if driver:old.append(driver)
	for node in old:node.free()
	for child in rim.get_children():
		if child is MeshInstance3D or child.name.begins_with("batch_"):child.free()
	rim.position=Vector3(.308,.718,.110)
	_glass(cluster,"cluster_screen",Vector3(.308,.799,.215),Vector3(.68,1.29,1.))
	_glass(monitor,"telemetry_screen",Vector3(-.286,.702,.358),Vector3(1.02,.84,1.))
	for role in AXES:
		if role.begins_with("paddle_"):
			pivots[role]=_anchor(rim,role,rim.transform.affine_inverse()*AXES[role])
		else:pivots[role]=_anchor(cockpit,role,AXES[role])
	for i in 3:
		var dial:=_anchor(cockpit,DIALS[i]+"_dial",Vector3(-.014-.070*i,.627,.309),Vector3(.054,.054,.044))
		var spindle: String=DIALS[i]+"_spindle"
		pivots[spindle]=_anchor(dial,spindle,Vector3.ZERO)
	for key in SWITCHES:
		var button:=_anchor(cockpit,key+"_switch",SWITCHES[key],Vector3(.041,.045,.054))
		var lever: String=key+"_lever"
		pivots[lever]=button if key=="hazard" else _anchor(button,lever,Vector3.ZERO)
	var finish:=ShaderMaterial.new()
	finish.shader=Interior.FINISH
	finish.set_shader_parameter("baked_light",load(DAY))
	finish.set_shader_parameter("detail",load(Interior.FIBRE))
	finish.set_shader_parameter("pinnacle",true)
	finish.set_shader_parameter("gtr",true)
	finish.set_shader_parameter("studio",garage)
	finish.set_shader_parameter("rest_to_car",Transform3D.IDENTITY)
	for id in names:
		var part:=parts.get_node(NodePath(id)) as MeshInstance3D
		var pivot: Node3D=pivots[id]
		part.owner=null
		parts.remove_child(part)
		part.name="GT10"+id
		part.transform=pivot.global_transform.affine_inverse()*shell.global_transform
		part.material_override=finish
		part.lod_bias=3.0 if not compact else 1.0
		pivot.add_child(part)
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parts.free()
	_center_mirror(cockpit)

static func _center_mirror(cockpit: Node3D) -> void:
	var face:=MeshInstance3D.new()
	face.name="GT10RearGlass"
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
