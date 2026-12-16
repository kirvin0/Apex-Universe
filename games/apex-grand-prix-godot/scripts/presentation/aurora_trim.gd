extends RefCounted
## High-detail player trim uses the existing controls and open/closed cockpit
## anchors. Body, collision, picking and non-player meshes are left intact.
const FINISH = preload("res://scripts/presentation/aurora_trim.gdshader")
const PACK = "res://assets/interiors/aurora-trim.glb"
const DAY = "res://assets/interiors/aurora-daylight.png"
const FIBRE = "res://assets/interiors/aurora-fibres.png"
const HARDWARE = {
	"Aurora cabin satin black":4, "Brushed aluminium":7, "Machined metal":8,
	"Cast iron":15, "Satin graphite trim":4, "S1 scarlet":11, "S1 dial":19,
	"Tyre grooves":9, "Aurora cabin leather":1,
}
# Keep the resource cached between the S1 views. Other models never load it.
static var scene: PackedScene
var originals: Array[MeshInstance3D] = []
var replacements: Array[MeshInstance3D] = []
var inside := false
var material: ShaderMaterial
var bound := false

func install(model: Node3D, roles: Dictionary, showroom: bool, quality: String, modified: Array) -> void:
	if not roles.has("shift_boot") or not roles.has("shifter") or not roles.has("oil_gauge"):
		return
	var targets := {
		"Tub":model.find_child("Cockpit",true,false),
		"Rim":model.find_child("cockpit_steering",true,false),
		"Lever":roles.shifter.node,
		"Gaiter":roles.shift_boot.node,
		"Sewing":roles.shift_boot.node,
	}
	for id in ["clutch","brake","throttle","wiper_left","wiper_right","light_lever","wiper_lever","cabin_lever","dim_lever",
			"fan_dial","distribution_dial","temperature_dial","fan_spindle","distribution_spindle","temperature_spindle"]:
		var role: String = "pedal_"+id if id in ["clutch","brake","throttle"] else id
		role = {"light_lever":"lights_lever", "wiper_lever":"wipers_lever", "cabin_lever":"lamp_lever"}.get(role,role)
		if not roles.has(role): return
		targets[id]=roles[role].node
	for anchor in targets.values():
		if not anchor: return
	if not scene:
		scene = load(PACK) as PackedScene
	if not scene: return
	var parts := scene.instantiate() as Node3D
	for id in targets:
		var mesh := parts.get_node_or_null(NodePath(id)) as MeshInstance3D
		if not mesh or mesh.mesh==null or mesh.mesh.get_surface_count()!=1:
			parts.free()
			return
	var inverse := model.global_transform.affine_inverse()
	var layers: Dictionary = {}
	for anchor: Node3D in targets.values():
		if layers.has(anchor): continue
		for child in anchor.get_children():
			if child is MeshInstance3D and child.visible and child.name.begins_with("batch_"):
				originals.append(child)
				layers[anchor] = child.layers
	if layers.size()!=targets.size()-1:
		parts.free()
		originals.clear()
		return
	material = ShaderMaterial.new()
	material.shader = FINISH
	material.set_shader_parameter("baked_light",load(DAY))
	material.set_shader_parameter("detail",load(FIBRE))
	material.set_shader_parameter("studio",showroom)
	material.set_shader_parameter("fine",quality in ["high","cinematic"])
	material.set_shader_parameter("rest_to_car",Transform3D.IDENTITY)
	# Preserve the original gauges, stalks and switch housings, with a matching
	# finish. Leave the live display, indicator lights and mirrors alone.
	for mesh: MeshInstance3D in targets.Tub.find_children("*","MeshInstance3D",true,false):
		if mesh in originals or not mesh.mesh: continue
		for surface in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(surface)
			if not source or not HARDWARE.has(source.resource_name): continue
			var finish := material.duplicate() as ShaderMaterial
			finish.set_shader_parameter("hardware",HARDWARE[source.resource_name])
			finish.set_shader_parameter("rest_to_car",inverse*mesh.global_transform)
			modified.append({"mesh":mesh,"surface":surface,"original":mesh.get_surface_override_material(surface)})
			mesh.set_surface_override_material(surface,finish)
	for id: String in targets:
		var anchor: Node3D = targets[id]
		var skin := parts.get_node(NodePath(id)) as MeshInstance3D
		skin.owner = null
		parts.remove_child(skin)
		skin.name = "S1" + id
		skin.layers = layers[anchor]
		skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		skin.set_surface_override_material(0,material)
		skin.transform = anchor.global_transform.affine_inverse()*model.global_transform
		anchor.add_child(skin)
		skin.hide()
		replacements.append(skin)
	parts.free()
	_crystals(targets.Tub,layers[targets.Tub])
	bound = true
	show_inside(true)

# Faces sit immediately in front of the needles and the TFT. All four
# windows share one surface and follow the dashboard's fixed frame.
func _crystals(parent: Node3D, mask: int, veloce:=false, nord:=false) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for id in 4:
		var display := id==3
		var centre := Vector3(.36,.94,.4669) if display else Vector3(.104*(1-id),.754,.3967)
		var radius := Vector2(.175,.070) if display else Vector2(.033,.033)
		if veloce:
			centre = Vector3(.345,.969,.3638) if display else Vector3(.083*(1-id),.757,.4083)
			radius = Vector2(.153,.0515) if display else Vector2(.032,.032)
		if nord:
			if not display:continue
			centre=Vector3(.350,.882,.256)
			radius=Vector2(.13,.04266)
		var count := 4 if display else 48
		for i in count:
			for k in [-1,i,i+1]:
				var angle := TAU*float(k)/count + (PI*.25 if display else 0.)
				var xy := Vector2.ZERO if k<0 else Vector2.from_angle(angle)*(sqrt(2.) if display else 1.)
				surface.set_uv(xy*.5+Vector2(.5,.5))
				surface.set_normal(Vector3.FORWARD)
				surface.set_tangent(Plane(1,0,0,-1))
				surface.set_color(Color.WHITE if display else Color.BLACK)
				var rise := .0036 if k<0 and not display else 0.
				surface.add_vertex(centre+Vector3(xy.x*radius.x,xy.y*radius.y,-rise))
	var glass := MeshInstance3D.new()
	glass.mesh = surface.commit()
	glass.name = "NR03Crystal" if nord else ("GT02Crystals" if veloce else "S1Crystals")
	var film := ShaderMaterial.new()
	film.shader = preload("res://scripts/presentation/aurora_crystal.gdshader")
	glass.material_override = film
	glass.layers = mask
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(glass)
	glass.hide()
	replacements.append(glass)

# The GT assembly is shared with the garage. Only the thin instrument glass
# is private to the driver's camera and is released on leaving the cabin.
func bind_touring(tub: MeshInstance3D, quality: String, nord:=false) -> void:
	material = tub.material_override as ShaderMaterial
	material.set_shader_parameter("fine",quality in ["high","cinematic"])
	_crystals(tub.get_parent(),tub.layers,not nord,nord)
	bound=true
	show_inside(true)

func show_inside(value: bool) -> void:
	if inside==value or not bound: return
	inside=value
	for mesh in originals:
		mesh.visible=not value
	for mesh in replacements:
		mesh.visible=value

func release() -> void:
	for mesh in originals:
		if is_instance_valid(mesh):mesh.show()
	for mesh in replacements:
		if is_instance_valid(mesh):mesh.free()
	replacements.clear()
	originals.clear()
	material=null
	bound=false
	inside=false
