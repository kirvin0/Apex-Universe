extends Node3D

var camera: Camera3D
var vehicle_root: Node3D
var garage_root: Node3D
var current_model: Node3D
var current_id := ""
var orbit := 0.0
var distance := 7.0
var height := 1.7
var showroom := true
var car_manifest: Dictionary = {}
var assembly_section := ""
var assembly_elapsed := 0.0
var working := false
var exploded := false
var original_transforms: Dictionary = {}
var environment_node: WorldEnvironment
var garage_environment: Environment
var animated_nodes: Array = []
var key_light: SpotLight3D
var contact_shadow: MeshInstance3D

func _ready() -> void:
	var manifest_path := "res://assets/manifest.json"
	if FileAccess.file_exists(manifest_path):
		var manifest = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
		if manifest is Dictionary:
			for entry in manifest.get("cars", []):
				car_manifest[entry.id] = entry
	garage_root = Node3D.new()
	add_child(garage_root)
	vehicle_root = Node3D.new()
	add_child(vehicle_root)
	camera = Camera3D.new()
	camera.fov = 38
	camera.near = 0.07
	camera.far = 120
	camera.current = true
	camera.cull_mask=3
	add_child(camera)
	_build_garage()
	_camera_pose()

func _material(color: Color, roughness: float = 0.5, metal: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metal
	return material

func _box(parent: Node3D, dimensions: Vector3, position_value: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	node.mesh = mesh
	node.material_override = material
	node.position = position_value
	parent.add_child(node)
	return node

func _build_garage() -> void:
	var environment := WorldEnvironment.new()
	environment_node = environment
	var setup := Environment.new()
	setup.background_mode = Environment.BG_COLOR
	setup.background_color = Color("10151d")
	setup.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	setup.ambient_light_color = Color("aab6c6")
	setup.ambient_light_energy = 0.7
	var sky := Sky.new()
	var studio_sky := ProceduralSkyMaterial.new()
	studio_sky.sky_top_color = Color("333d4d")
	studio_sky.sky_horizon_color = Color("697585")
	studio_sky.ground_horizon_color = Color("373e49")
	studio_sky.ground_bottom_color = Color("111720")
	sky.sky_material = studio_sky
	setup.sky = sky
	setup.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	setup.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	setup.tonemap_exposure = 1.0
	environment.environment = setup
	garage_environment = setup
	garage_root.add_child(environment)
	var floor_material := _material(Color("343942"), 0.72, 0.035)
	floor_material.metallic_specular = 0.25
	floor_material.albedo_texture = load("res://assets/materials/floor-albedo.jpg")
	floor_material.roughness_texture = load("res://assets/materials/floor-roughness.jpg")
	floor_material.normal_enabled = true
	floor_material.normal_texture = load("res://assets/materials/floor-normal.jpg")
	floor_material.normal_scale = 0.09
	floor_material.uv1_scale = Vector3(7, 7, 7)
	_box(garage_root, Vector3(60,0.12,60), Vector3(0,-0.06,0), floor_material).name="ShowroomFloor"
	var wall := _material(Color("202631"), 0.84, 0.05)
	_box(garage_root, Vector3(40,9,0.2), Vector3(0,4,6.2), wall)
	_box(garage_root, Vector3(0.3,9,26), Vector3(-12,4,0), wall)
	_box(garage_root, Vector3(0.3,9,26), Vector3(12,4,0), wall)
	_box(garage_root, Vector3(24,0.15,22), Vector3(0,6,1), _material(Color("151a23"),0.9))
	var beam := _material(Color("222b35"), 0.45, 0.6)
	for x in [-10,-5,0,5,10]:
		_box(garage_root, Vector3(0.11,5.4,0.3), Vector3(x,2.65,6.0), beam)
	var led := _material(Color("faf1df"), 0.3)
	led.emission_enabled = true
	led.emission = Color("ffe8cf")
	led.emission_energy_multiplier = 2.0
	for x in [-6.5,-1.0,4.5,10.0]:
		for bar in [_box(garage_root, Vector3(3.4,0.035,0.075), Vector3(x,2.5,2.2), led),_box(garage_root, Vector3(3.4,0.035,0.075), Vector3(x,2.5,5.0), led)]:
			bar.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bar.rotation.y=-0.99
	# Broad overhead reflectors are seen by the static cubemap; this gives the
	# paint a soft studio strip instead of a point-light white hotspot.
	var reflector := _material(Color("e6e9ef"),0.6)
	reflector.emission_enabled=true
	reflector.emission=Color("b8c4d4")
	reflector.emission_energy_multiplier=0.8
	for panel in [_box(garage_root,Vector3(4.8,0.025,1.6),Vector3(-1.4,4.8,0.5),reflector),_box(garage_root,Vector3(0.9,0.025,4.6),Vector3(3.2,4.4,-0.2),reflector)]:
		panel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		panel.layers=4
	var key := SpotLight3D.new()
	key_light = key
	key.position = Vector3(1.8,5.5,-1.3)
	key.light_color = Color("fff0dc")
	key.light_energy = 4.0
	key.light_specular = 0.35
	key.spot_range = 17
	key.spot_angle = 65
	key.shadow_enabled = true
	key.shadow_bias=0.08
	key.shadow_normal_bias=1.0
	key.shadow_blur=2.2
	key.shadow_caster_mask=2
	garage_root.add_child(key)
	key.look_at(Vector3(0,0.6,0))
	var rim := SpotLight3D.new()
	rim.position = Vector3(-3.5,4.2,4.2)
	rim.light_color = Color("dbe5f4")
	rim.light_energy = 2.8
	rim.light_specular = 0.3
	rim.spot_range = 18
	rim.spot_angle = 70
	garage_root.add_child(rim)
	rim.look_at(Vector3(0,0.6,0))
	var fill := OmniLight3D.new()
	fill.position = Vector3(0,3,-4)
	fill.omni_range = 12
	fill.light_energy = 0.75
	fill.light_specular = 0.15
	fill.light_color = Color("bdcbdc")
	garage_root.add_child(fill)
	var background_fill := OmniLight3D.new()
	background_fill.position = Vector3(1,3.0,4.5)
	background_fill.omni_range = 18
	background_fill.light_energy = 2.2
	background_fill.light_specular = 0.0
	background_fill.light_cull_mask=1
	background_fill.light_color = Color("aab8cb")
	garage_root.add_child(background_fill)
	var probe := ReflectionProbe.new()
	probe.position = Vector3(0,2.3,0)
	probe.size = Vector3(18,8,18)
	probe.interior = true
	probe.cull_mask = 5
	probe.intensity = 0.72
	probe.box_projection=true
	probe.ambient_mode=ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color=Color("aebdcd")
	probe.ambient_color_energy=0.3
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	garage_root.add_child(probe)
	_build_contact_shadow()

func _build_contact_shadow() -> void:
	var shadow:=MeshInstance3D.new()
	contact_shadow=shadow
	shadow.name="ShowroomContactOcclusion"
	var plane:=PlaneMesh.new()
	plane.size=Vector2(2.25,4.35)
	shadow.mesh=plane
	shadow.position.y=0.006
	shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shader:=Shader.new()
	shader.code="shader_type spatial; render_mode unshaded, blend_mix, depth_draw_never, cull_disabled; void fragment(){vec2 p=abs(UV*2.0-1.0);float r=pow(p.x,4.0)+pow(p.y,4.0);ALBEDO=vec3(0.006,0.009,0.014);ALPHA=(1.0-smoothstep(0.10,1.0,r))*0.46;}"
	var material:=ShaderMaterial.new()
	material.shader=shader
	shadow.material_override=material
	garage_root.add_child(shadow)

func show_car(id: String) -> void:
	if current_id == id and assembly_section.is_empty():
		return
	current_id = id
	assembly_section = ""
	var path := "res://assets/cars/%s-player.glb" % id
	_replace_model(path if ResourceLoader.exists(path) else "res://assets/cars/%s.glb" % id)
	vehicle_root.rotation = Vector3.ZERO
	distance = 7.0
	height = 1.7
	orbit = 0.0
	_camera_pose()

func show_assembly(id: String, section: String) -> void:
	current_id = id
	assembly_section = section
	var path := "res://assets/assemblies/%s/%s.glb" % [id,section]
	if not ResourceLoader.exists(path):
		path = "res://assets/cars/%s.glb" % id
	_replace_model(path)
	distance = 5.0 if section == "vehicle" else 2.8
	height = 1.65
	orbit = 0.0
	_camera_pose()

func _replace_model(path: String) -> void:
	if is_instance_valid(current_model):
		vehicle_root.remove_child(current_model)
		current_model.queue_free()
	current_model = null
	original_transforms.clear()
	if not ResourceLoader.exists(path):
		return
	var packed := load(path) as PackedScene
	if not packed:
		return
	current_model = packed.instantiate()
	vehicle_root.add_child(current_model)
	load("res://assets/native_assets.gd").apply_source_visibility(current_model)
	animated_nodes.clear()
	if contact_shadow:
		contact_shadow.visible=assembly_section.is_empty() or assembly_section=="vehicle"
		var bounds: Dictionary=car_manifest.get(current_id,{}).get("bounds",{})
		if bounds.has("min") and bounds.has("max"):
			contact_shadow.scale=Vector3((bounds.max[0]-bounds.min[0])/2.25,1,(bounds.max[2]-bounds.min[2])/4.35)
	for node in current_model.find_children("*", "Node3D", true, false):
		original_transforms[node.get_instance_id()] = node.transform
		if node.has_meta("source_visible"):
			node.visible = bool(node.get_meta("source_visible"))
		if node is GeometryInstance3D:
			node.layers = 2
			if "shadow" in str(node.name).to_lower():
				node.visible = false
			if node is MeshInstance3D:
				var printed:=false
				for part in node.get_meta("source_parts",[]):
					if "stripe" in str(part) or "side-sweep" in str(part) or "graphic" in str(part) or "decal" in str(part):printed=true
				# The browser uses separate shadow batches. Those GPU-only proxies
				# were intentionally stripped on export; native opaque surfaces cast
				# the actual car shadow instead of inheriting proxy-disabled flags.
				var opaque:=false
				for surface in node.mesh.get_surface_count():
					var material=node.get_active_material(surface)
					if printed and int(car_manifest.get(current_id,{}).get("art_revision",0))<2 and material is BaseMaterial3D:
						material=material.duplicate()
						material.grow=true
						material.grow_amount=0.0008
						node.set_surface_override_material(surface,material)
					if material is BaseMaterial3D and material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and material.shading_mode!=BaseMaterial3D.SHADING_MODE_UNSHADED:opaque=true
				node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if opaque else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var key := str(node.name).to_lower()
		if not assembly_section.is_empty() and ("spin" in key or "gear" in key or "pulley" in key or "fan" in key or "rotor" in key or "shaft" in key or "roller" in key or "piston" in key or "spring" in key or "damper" in key or "wheel" in key):
			animated_nodes.append(node)

func set_stage_active(active: bool) -> void:
	visible = active
	if environment_node:
		environment_node.environment = garage_environment if active else null

func apply_quality(quality: String) -> void:
	if key_light:
		key_light.shadow_enabled = quality not in ["low","medium"]
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED if quality=="low" else Viewport.MSAA_8X if quality=="cinematic" else Viewport.MSAA_2X

func paint(color: Color) -> void:
	if not current_model:
		return
	var materials := {}
	for node in current_model.find_children("*","MeshInstance3D",true,false):
		for index in node.mesh.get_surface_count():
			var original: Material = node.get_active_material(index)
			if original and original.resource_name=="exterior_paint":
				if not materials.has(original):
					var copy := original.duplicate() as StandardMaterial3D
					copy.albedo_color = color
					materials[original] = copy
				node.set_surface_override_material(index,materials[original])

func _camera_pose() -> void:
	if not is_instance_valid(camera):
		return
	var base := Vector3(0.86,height / distance,-0.51).normalized() * distance if assembly_section.is_empty() else Vector3(0.69,height / distance,-0.73).normalized()*distance
	base = base.rotated(Vector3.UP,orbit)
	camera.position = base
	var target := Vector3(0.68,0.42,0) if assembly_section.is_empty() else Vector3(0,0.5,0)
	camera.look_at(target,Vector3.UP)

func view(mode: String) -> void:
	match mode:
		"front": orbit = PI
		"rear": orbit = 0
		"side": orbit = PI * 0.5
		"top": height = distance * 0.94
		"cockpit":
			var info: Dictionary = car_manifest.get(current_id,{})
			var eye: Dictionary = info.get("eye",{"x":0.35,"y":1.15,"z":-0.32})
			camera.position = Vector3(eye.x,eye.y,eye.z)
			camera.look_at(camera.position+Vector3(0,-0.04,3))
			return
	_camera_pose()

func orbit_camera(amount: Vector2) -> void:
	orbit -= amount.x * 0.006
	height = clampf(height+amount.y*0.012,0.5,6.5)
	_camera_pose()

func zoom(amount: float) -> void:
	distance = clampf(distance+amount,2.4,13)
	_camera_pose()

func _process(delta: float) -> void:
	if not is_instance_valid(current_model) or assembly_section.is_empty() or not working:
		return
	assembly_elapsed += delta
	for node in animated_nodes:
		var key: String = str(node.name).to_lower()
		var base: Transform3D = original_transforms.get(node.get_instance_id(),node.transform)
		if "spin" in key or "gear" in key or "pulley" in key or "fan" in key or "rotor" in key or "shaft" in key or "roller" in key:
			node.transform = base.rotated_local(Vector3.RIGHT,assembly_elapsed*5)
		elif "piston" in key:
			node.transform = base
			node.position.y += sin(assembly_elapsed*12+float(node.get_index()))*0.035
		elif "spring" in key or "damper" in key or "wheel" in key:
			node.transform = base
			node.position.y += sin(assembly_elapsed*7+float(node.get_index()))*0.025
