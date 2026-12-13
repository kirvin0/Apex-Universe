extends RefCounted
## One optical surface per pane. Importers may set native_glazing to clear,
## tinted, inspection or liner on a mesh node. Legacy assets use their names.

const GLASS_SHADER = preload("res://scripts/presentation/cockpit_window.gdshader")
const OVERLAPPING_LINERS := [
	"windscreen-tint", "light-windshield-tint", "low-distortion-cockpit-pane",
	"volt-clear-windscreen", "cinder-clear-windscreen", "driver-glass",
]

static func classify(mesh: MeshInstance3D, source: Material) -> String:
	var named := str(mesh.get_meta("native_glazing", mesh.get_meta("extras", {}).get("native_glazing", "")))
	if named in ["clear","tinted","inspection","liner"]: return named
	if not source is StandardMaterial3D or source.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED:
		return ""
	var material_name := source.resource_name.to_lower()
	if material_name in OVERLAPPING_LINERS: return "liner"
	if "inspection-window" in material_name: return "inspection"
	if "laminated glass" in material_name: return "clear"
	if "glass" in material_name or "laminated-smoke" in material_name: return "tinted"
	# Some legacy exports used generic material names under the Glass group.
	var parent := mesh.get_parent()
	if parent and String(parent.name)=="Glass" and source.albedo_texture==null and source.albedo_color.a<.9:
		return "clear"
	return ""

static func finish(kind: String, studio: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader=GLASS_SHADER
	material.set_shader_parameter("studio",studio)
	var opacity := .105 if kind=="tinted" else .085 if kind=="inspection" else .068
	material.set_shader_parameter("tint_strength",opacity)
	return material

static func mirror_finish(venue: Texture2D, studio: bool) -> ShaderMaterial:
	var mirror := ShaderMaterial.new()
	mirror.shader = preload("res://scripts/presentation/exterior_mirror.gdshader")
	mirror.set_shader_parameter("studio",studio)
	mirror.set_shader_parameter("venue_reflection",venue)
	return mirror

static func _mirror_surface(mesh: MeshInstance3D) -> bool:
	if not mesh.get_meta("native_display_surface",false): return false
	var role := str(mesh.get_meta("native_cockpit_role",""))
	if role.is_empty() and mesh.get_parent():
		role = str(mesh.get_parent().get_meta("native_cockpit_role",""))
	return role in ["mirror_left","mirror_right","mirror_center"]

static func apply(root: Node3D, studio: bool = false, venue: Texture2D = null, mirror: ShaderMaterial = null) -> Array[ShaderMaterial]:
	var finishes := {}
	var materials: Array[ShaderMaterial]=[]
	for node: MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		if node.mesh==null: continue
		# The cockpit swaps only material_override while a live camera is
		# active. Surface overrides remain in place between camera changes.
		if mirror and node.mesh.get_surface_count()==1 and _mirror_surface(node):
			node.set_surface_override_material(0,mirror)
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		var liners := 0
		var panes := 0
		for surface in node.mesh.get_surface_count():
			var source := node.get_active_material(surface)
			var kind := classify(node,source)
			if kind.is_empty(): continue
			if kind=="liner":
				liners+=1
				continue
			panes+=1
			if not finishes.has(kind):
				finishes[kind]=finish(kind,studio)
				finishes[kind].set_shader_parameter("venue_reflection", venue)
				materials.append(finishes[kind])
			node.set_surface_override_material(surface,finishes[kind])
		if liners==node.mesh.get_surface_count() and liners>0: node.hide()
		if panes>0 and panes==node.mesh.get_surface_count():
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return materials

static func set_cabin(materials: Array[ShaderMaterial], active: bool) -> void:
	for material in materials:
		material.set_shader_parameter("cabin_view",active)
