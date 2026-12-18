extends RefCounted
## Sheet 08/B. The baked pieces share the body coordinate frame. Move them
## to the live pivots once, without scaling the movement of the controls.
const EYE=Vector3(.348,1.215,-.422)
const PACK = "res://assets/interiors/volt-trim.glb"
const DAY = "res://assets/interiors/volt-daylight.png"
const Interior = preload("res://scripts/presentation/aurora_trim.gd")
# Matches the 08/B switch carrier in the baked model.
const BANK_X:=-.068
const DIALS = ["fan","temperature","distribution"]
const BUTTONS = ["lights","wipers","dim","lamp","hazard"]
const AXES = {
	"shifter":Vector3(0,.666,.005), "pedal_brake":Vector3(.370,.549,.637),
	"pedal_throttle":Vector3(.245,.549,.637)
}
static var source: PackedScene

static func _anchor(parent: Node3D, role: String, p: Vector3, size: Vector3=Vector3.ZERO) -> Node3D:
	var node:=Node3D.new()
	node.name="VE08_"+role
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

# Two physical panes sample adjacent areas of the same low-rate telemetry viewport.
static func _pane(template: MeshInstance3D, role: String, x: float, left: bool) -> void:
	var arrays:=template.mesh.surface_get_arrays(0)
	var uv: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
	for i in uv.size():uv[i].x=uv[i].x*.5+(.0 if left else .5)
	arrays[Mesh.ARRAY_TEX_UV]=uv
	var pane:=ArrayMesh.new()
	pane.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	pane.surface_set_material(0,template.mesh.surface_get_material(0))
	template.mesh=pane
	_glass(template,role,Vector3(x,1.023,.263),Vector3(1.09 if left else 1.,1.,1.))

static func install(shell: Node3D, garage: bool) -> void:
	var cockpit:=shell.get_node_or_null("Cockpit") as Node3D
	var rim:=shell.find_child("cockpit_steering",true,false) as Node3D
	if not cockpit or not rim or cockpit.has_node("VE08Tub"):return
	var pivots:={"Tub":cockpit,"Rim":rim}
	var old: Array[Node]=[]
	var cluster: MeshInstance3D
	var energy: MeshInstance3D
	for child in cockpit.get_children():
		var origin:=str(child.get_meta("source_name",child.get_meta("extras",{}).get("source_name","")))
		if origin=="cockpit-instrument-display" or child.name=="cockpit-instrument-display":cluster=child
		elif origin=="volt-energy-display" or child.name=="volt-energy-display":energy=child
		elif child!=rim and child.name not in ["cabin-rearview-mirror","volt-driver"]:old.append(child)
	if not cluster or not energy:return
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
		var driver:=cockpit.get_node_or_null("volt-driver")
		if driver:old.append(driver)
	for node in old:node.free()
	for child in rim.get_children():
		if child is MeshInstance3D or child.name.begins_with("batch_"):child.free()
	rim.position=Vector3(.348,.852,.087)
	_glass(cluster,"cluster_screen",Vector3(.348,1.023,.263),Vector3(1.,1.12,1.))
	var power:=energy.duplicate() as MeshInstance3D
	power.name="VoltPowerHistory"
	cockpit.add_child(power)
	_pane(energy,"telemetry_screen",-.043,true)
	_pane(power,"energy_graph",-.435,false)
	for role in AXES:pivots[role]=_anchor(cockpit,role,AXES[role])
	pivots.shifter.set_meta("selector_type","rotary")
	for i in 3:
		var dial:=_anchor(cockpit,DIALS[i]+"_dial",Vector3(BANK_X+.071*(1-i),.839,.246),Vector3(.060,.060,.048))
		var spindle: String=DIALS[i]+"_spindle"
		pivots[spindle]=_anchor(dial,spindle,Vector3.ZERO)
	for i in 5:
		var pos:=Vector3(BANK_X+[.175,.130,-.130,-.175,0.][i],.935 if i==4 else .839,.245)
		var button:=_anchor(cockpit,BUTTONS[i]+"_switch",pos,Vector3(.041,.040,.034))
		var lever: String=BUTTONS[i]+"_lever"
		pivots[lever]=button if BUTTONS[i]=="hazard" else _anchor(button,lever,Vector3.ZERO)
	var finish:=ShaderMaterial.new()
	finish.shader=Interior.FINISH
	finish.set_shader_parameter("baked_light",load(DAY))
	finish.set_shader_parameter("detail",load(Interior.FIBRE))
	finish.set_shader_parameter("volt",true)
	finish.set_shader_parameter("studio",garage)
	finish.set_shader_parameter("rest_to_car",Transform3D.IDENTITY)
	for id in names:
		var part:=parts.get_node(NodePath(id)) as MeshInstance3D
		var pivot: Node3D=pivots[id]
		part.owner=null
		parts.remove_child(part)
		part.name="VE08"+id
		part.transform=pivot.global_transform.affine_inverse()*shell.global_transform
		part.material_override=finish
		pivot.add_child(part)
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parts.free()
