extends Node3D
const RenderProfile = preload("res://scripts/presentation/render_profile.gd")
const CAR_FOCUS = Vector3(0.68,0.42,0.0)
const SHOWROOM_FOV := 38.0
# Inner clearance from the window frames, displays, floor and hanging lights.
const ORBIT_MIN := Vector3(-8.85,0.24,-24.0)
const ORBIT_MAX := Vector3(24.0,4.02,6.36)

var camera: Camera3D
var vehicle_root: Node3D
var garage_root: Node3D
var current_model: Node3D
var current_id := ""
var orbit := 0.0
var distance := 7.0
var height := 1.7
var camera_target := CAR_FOCUS
var orbit_offset := Vector2.ZERO
var detail_orbit := false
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
var rim_light: SpotLight3D
var workshop_light: OmniLight3D
var contact_shadow: MeshInstance3D
var stage_floor: ShaderMaterial
var race_display: ShaderMaterial
var reflection_surface: SubViewport
var reflection_camera: Camera3D
var reflection_geometry_dirty := true
var reflection_camera_pose := Transform3D()
var reflection_camera_shift := Vector2.ZERO
var reflection_enabled := true
var reflection_visible := false

const STUDIO_CAPTURE = preload("res://assets/reflections/paddock.jpg")
const Glazing = preload("res://scripts/presentation/vehicle_glazing.gd")
var car_glass: Array[ShaderMaterial]=[]
var glass_from_cabin := false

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
	camera.fov = SHOWROOM_FOV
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
	setup.background_color = Color("d6d7da")
	setup.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	setup.ambient_light_color = Color("fffdfa")
	setup.ambient_light_energy = .94
	var sky := Sky.new()
	var studio_sky := ShaderMaterial.new()
	studio_sky.shader = preload("res://scripts/presentation/studio_radiance.gdshader")
	if not RenderProfile.native_probe():
		studio_sky.set_shader_parameter("studio_capture",STUDIO_CAPTURE)
		studio_sky.set_shader_parameter("use_capture",true)
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.sky_material = studio_sky
	setup.sky = sky
	setup.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	setup.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	setup.tonemap_exposure = 1.0
	environment.environment = setup
	garage_environment = setup
	garage_root.add_child(environment)
	stage_floor = ShaderMaterial.new()
	stage_floor.shader = preload("res://scripts/presentation/showroom_floor.gdshader")
	stage_floor.set_shader_parameter("display_gain",preload("res://scripts/presentation/display_transfer.gd").gain(garage_environment))
	var floor_plane := PlaneMesh.new()
	floor_plane.size = Vector2(240,240)
	var floor_node := MeshInstance3D.new()
	floor_node.name = "ShowroomFloor"
	floor_node.mesh = floor_plane
	floor_node.material_override = stage_floor
	floor_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	garage_root.add_child(floor_node)
	_build_architecture()
	var led := _material(Color("faf1df"), 0.3)
	led.emission_enabled = true
	led.emission = Color("ffe8cf")
	led.emission_energy_multiplier = 2.0
	for z in [-1.8,1.25,4.3]:
		var bar := _box(garage_root,Vector3(2.5,0.03,0.11),Vector3(-6.6,4.32,z),led)
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar.rotation.y = -0.20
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
	key.position = Vector3(3.5,4.6,2.9)
	key.light_color = Color("fff0dc")
	key.light_energy = 4.65
	key.light_specular = .82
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
	rim_light = rim
	rim.position = Vector3(-3.7,3.5,-3.1)
	rim.light_color = Color("b8dbf7")
	rim.light_energy = 2.65
	rim.light_specular = .75
	rim.spot_range = 18
	rim.spot_angle = 70
	garage_root.add_child(rim)
	rim.look_at(Vector3(0,0.6,0))
	var fill := OmniLight3D.new()
	fill.position = Vector3(0,3,-4)
	fill.omni_range = 12
	fill.light_energy = 1.06
	fill.light_specular = 0.15
	fill.light_color = Color("bdcbdc")
	garage_root.add_child(fill)
	workshop_light = OmniLight3D.new()
	workshop_light.position = Vector3(2.3,3.2,-0.8)
	workshop_light.omni_range = 9.0
	workshop_light.light_color = Color("fff0db")
	workshop_light.light_energy = 0.95
	workshop_light.light_cull_mask = 2
	workshop_light.visible = false
	garage_root.add_child(workshop_light)
	var background_fill := OmniLight3D.new()
	background_fill.position = Vector3(1,3.0,4.5)
	background_fill.omni_range = 18
	background_fill.light_energy = 1.55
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
	probe.visible=RenderProfile.native_probe()
	garage_root.add_child(probe)
	# Keep the paddock in the reflection probe, including the selected paint.
	# The main camera sees a continuous white cyclorama on layer 1.
	for node in garage_root.find_children("*","GeometryInstance3D",true,false):
		if node != floor_node:
			node.layers = 4
	var sweep := MeshInstance3D.new()
	var shell := SphereMesh.new()
	shell.flip_faces = true
	shell.radius = 49.0
	shell.height = 98.0
	sweep.mesh = shell
	sweep.name = "StudioSweep"
	sweep.material_override = stage_floor
	sweep.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	garage_root.add_child(sweep)
	_build_contact_shadow()
	_build_floor_reflection()

func _build_floor_reflection() -> void:
	reflection_surface = SubViewport.new()
	reflection_surface.name = "ShowroomReflection"
	reflection_surface.transparent_bg = true
	reflection_surface.size = Vector2i(640,360)
	reflection_surface.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(reflection_surface)
	reflection_camera = Camera3D.new()
	reflection_camera.cull_mask = 2
	reflection_camera.current = true
	reflection_surface.add_child(reflection_camera)
	stage_floor.set_shader_parameter("reflected_car",reflection_surface.get_texture())

func _refresh_reflection() -> void:
	var wants_reflection := reflection_enabled and visible and assembly_section.is_empty() and camera.position.length() > 2.0 and is_instance_valid(current_model)
	if wants_reflection != reflection_visible:
		reflection_visible = wants_reflection
		stage_floor.set_shader_parameter("reflection_strength",0.52 if wants_reflection else 0.0)
		reflection_geometry_dirty = true
	if not wants_reflection:
		return
	var pose := camera.global_transform
	var shift := Vector2(camera.h_offset,camera.v_offset)
	var screen_size := get_viewport().get_visible_rect().size
	var width := 960 if showroom_quality == "cinematic" else (384 if showroom_quality == "medium" else 640)
	var reflection_size := Vector2i(width,clampi(roundi(width*screen_size.y/maxf(screen_size.x,1.0)),128,width))
	if not reflection_geometry_dirty and pose.is_equal_approx(reflection_camera_pose) and shift.is_equal_approx(reflection_camera_shift) and is_equal_approx(camera.fov,reflection_camera.fov) and reflection_size == reflection_surface.size:
		return
	reflection_geometry_dirty = false
	reflection_camera_pose = pose
	reflection_camera_shift = shift
	reflection_surface.size = reflection_size
	var mirror := Vector3(1,-1,1)
	reflection_camera.global_position = pose.origin * mirror
	reflection_camera.look_at(reflection_camera.global_position - pose.basis.z * mirror,pose.basis.y * mirror)
	reflection_camera.fov = camera.fov
	reflection_camera.h_offset = -shift.x
	reflection_camera.v_offset = shift.y
	reflection_surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	if not RenderingServer.frame_post_draw.is_connected(_cache_reflection):
		RenderingServer.frame_post_draw.connect(_cache_reflection,CONNECT_ONE_SHOT)

func _cache_reflection() -> void:
	reflection_surface.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _build_architecture() -> void:
	var wall := _material(Color("152738"),0.72,0.10)
	var frame := _material(Color("182834"),0.40,0.55)
	var wall_panels := ShaderMaterial.new()
	wall_panels.shader = preload("res://scripts/presentation/showroom_wall.gdshader")
	_box(garage_root,Vector3(30,6,0.22),Vector3(0,2.9,7.0),wall)
	_box(garage_root,Vector3(0.22,6,23),Vector3(-9.4,2.9,-3),wall_panels)
	_box(garage_root,Vector3(25,0.19,23),Vector3(0,5.15,-3),frame)

	race_display = ShaderMaterial.new()
	race_display.shader = preload("res://scripts/presentation/showroom_glazing.gdshader")
	_quad(Vector2(14.4,4.0),Vector3(-0.5,2.55,6.87),race_display).name = "RaceWindow"
	for x in range(-8,8,2):
		_box(garage_root,Vector3(0.13,4.18,0.27),Vector3(x,2.55,6.76),frame)
	for y in [0.53,1.13,4.57]:
		_box(garage_root,Vector3(14.9,0.10,0.24),Vector3(-0.5,y,6.76),frame)
	var display_housing := _material(Color("163344"),0.57,0.16)
	_box(garage_root,Vector3(0.17,1.65,4.28),Vector3(-9.24,2.62,3.49),display_housing)
	_box(garage_root,Vector3(0.17,1.65,2.5),Vector3(-9.24,2.62,-0.12),display_housing)
	var display := _quad(Vector2(2.34,1.46),Vector3(-9.13,2.62,-0.12),race_display)
	display.name = "RaceMonitor"
	display.rotation.y = PI*0.5
	var tick_material := _material(Color("3b5e74"),0.8)
	tick_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for column in [-1.67,1.65]:
		for index in 8:
			var width := 0.24+float((index*3)%5)*0.064
			_box(garage_root,Vector3(0.006,0.016,width),Vector3(-9.144,2.13+index*0.13,3.49+column),tick_material)
	_build_circuit_display()

func _quad(dimensions: Vector2, location: Vector3, material: Material) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = dimensions
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.position = location
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	garage_root.add_child(node)
	return node

func _build_circuit_display() -> void:
	var catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var track: Dictionary = catalog.tracks[0]
	var points := PackedVector2Array()
	for index in range(0,track.px.size(),12):
		points.append(Vector2(track.px[index],-track.pz[index]))
	if points.size() < 2:
		return
	var bounds := Rect2(points[0],Vector2.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	var fit := minf(2.8/maxf(1,bounds.size.x),1.12/maxf(1,bounds.size.y))
	var display_material := _material(Color("76a7bd"))
	display_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	display_material.albedo_color = Color("8ab0c2")
	var outline := ImmediateMesh.new()
	outline.surface_begin(Mesh.PRIMITIVE_LINE_STRIP,display_material)
	points.append(points[0])
	for point in points:
		var position := (point-bounds.get_center())*fit
		outline.surface_add_vertex(Vector3(-9.115,2.62+position.y,3.49+position.x))
	outline.surface_end()
	var display := MeshInstance3D.new()
	display.mesh = outline
	display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	garage_root.add_child(display)

func _build_contact_shadow() -> void:
	var shadow:=MeshInstance3D.new()
	contact_shadow=shadow
	shadow.name="ShowroomContactOcclusion"
	var plane:=PlaneMesh.new()
	plane.size=Vector2(2.25,4.35)
	shadow.mesh=plane
	shadow.position.y=0.006
	shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.material_override = preload("res://assets/native_assets.gd").contact_material()
	garage_root.add_child(shadow)

func _display_race(id: String) -> void:
	if current_id == id:
		return
	# Both screens share one resident atlas. Never fall back to another car.
	var atlas := preload("res://scripts/presentation/race_photo.gd").atlas("apex-park",id)
	race_display.set_shader_parameter("venue",atlas)
	race_display.set_shader_parameter("swatch",0)

func show_car(id: String) -> void:
	detail_orbit = false
	camera_target = CAR_FOCUS
	workshop_light.visible = false
	if current_id == id and assembly_section.is_empty():
		return
	RenderProfile.cut(get_viewport())
	_display_race(id)
	current_id = id
	assembly_section = ""
	stage_floor.set_shader_parameter("workbench",false)
	stage_floor.set_shader_parameter("display_radius",2.92)
	var path := "res://assets/cars/%s-player.glb" % id
	_replace_model(path if ResourceLoader.exists(path) else "res://assets/cars/%s.glb" % id)
	vehicle_root.rotation = Vector3.ZERO
	distance = 7.0
	height = 1.7
	orbit = 0.0
	_camera_pose()

func show_assembly(id: String, section: String, prepared: Node3D = null) -> void:
	detail_orbit = false
	camera_target = Vector3(0,0.5,0)
	workshop_light.visible = true
	RenderProfile.cut(get_viewport())
	_display_race(id)
	current_id = id
	assembly_section = section
	stage_floor.set_shader_parameter("workbench",true)
	stage_floor.set_shader_parameter("display_radius",2.92 if section in ["vehicle","suspension","chassis"] else 1.35)
	var path := "res://assets/assemblies/%s/%s.glb" % [id,section]
	if not ResourceLoader.exists(path):
		path = "res://assets/cars/%s.glb" % id
	_replace_model(path, prepared)
	distance = 5.0 if section == "vehicle" else 2.8
	height = 1.65
	orbit = 0.0
	_camera_pose()

func _fit_dyno_vehicle(model: Node3D) -> void:
	var original := model.find_child("car-"+current_id,true,false) as Node3D
	if original == null:
		return
	var car := (load("res://assets/cars/%s-player.glb"%current_id) as PackedScene).instantiate() as Node3D
	var mount := original.get_parent()
	car.transform = original.transform
	for part in ["Shell","wheel_spin_fl","wheel_spin_fr","wheel_spin_rl","wheel_spin_rr"]:
		var node := car.find_child(part,true,false)
		var old := original.find_child(part,true,false)
		if node != null and old != null:
			var extras: Dictionary = node.get_meta("extras",{}).duplicate()
			extras.motion = old.get_meta("extras",{}).get("motion","")
			node.set_meta("extras",extras)
	original.free()
	mount.add_child(car)

func _replace_model(path: String, prepared: Node3D = null) -> void:
	# Leave the broad strips in the lacquer. A hard pin light clipped
	# both S1 stripes to white at the bonnet and hatch inspection angles.
	var touring := current_id in ["aurora","veloce","nord","tempest","pinnacle","kerbside","cinder","volt","stratos","apex-gt"] and assembly_section.is_empty()
	# Avoid grazing self-shadow bands on the compound front wings.
	# Restore the normal studio bias for other models and loose assemblies.
	var curved_shell := current_id in ["pinnacle","stratos","apex-gt"] and assembly_section in ["","vehicle"]
	key_light.shadow_bias = .20 if curved_shell else .08
	key_light.shadow_normal_bias = .20 if curved_shell else 1.0
	key_light.light_specular = .11 if touring else .82
	rim_light.light_specular = .065 if touring else .75
	reflection_geometry_dirty = true
	if is_instance_valid(current_model):
		vehicle_root.remove_child(current_model)
		current_model.queue_free()
	current_model = null
	showroom_paints.clear()
	film_state={}
	car_glass.clear()
	glass_from_cabin=false
	original_transforms.clear()
	if prepared:
		current_model = prepared
	else:
		if not ResourceLoader.exists(path):
			return
		var packed := load(path) as PackedScene
		if not packed:
			return
		current_model = packed.instantiate()
	if assembly_section == "vehicle":
		# Godot imports the "-vehicle" suffix as a live physics body. The
		# stand owns this mount. Only its child shell, wheels and drums move.
		for parked: VehicleBody3D in current_model.find_children("dyno-parked","VehicleBody3D",true,false):
			parked.freeze = true
		if current_id in ["kerbside","cinder","volt","stratos","apex-gt","veloce","nord","tempest","pinnacle"]:
			_fit_dyno_vehicle(current_model)
	# Finish layers before the renderer pairs car surfaces with light masks.
	# Adding geometry on layer 1 then moving it to layer 2 leaves a stale
	# association in the 4.7 scene culler on model replacement.
	var was_visible := current_model.visible
	current_model.hide()
	for surface: GeometryInstance3D in current_model.find_children("*","GeometryInstance3D",true,false):
		surface.layers=2
	vehicle_root.add_child(current_model)
	load("res://assets/native_assets.gd").apply_source_visibility(current_model)
	if assembly_section in ["","vehicle"]:
		preload("res://scripts/presentation/coachwork.gd").fit(current_model,current_id,true,true,showroom_quality)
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
					if touring and material is StandardMaterial3D and material.resource_name == "S1 brake filament":
						material = material.duplicate()
						material.albedo_color = Color("ff7558")
						material.emission = Color("ff6443")
						material.emission_energy_multiplier = .82
						node.set_surface_override_material(surface, material)
					if material is BaseMaterial3D and material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and material.shading_mode!=BaseMaterial3D.SHADING_MODE_UNSHADED:opaque=true
				node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if opaque else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var key := str(node.name).to_lower()
		if not assembly_section.is_empty() and ("spin" in key or "gear" in key or "pulley" in key or "fan" in key or "rotor" in key or "shaft" in key or "roller" in key or "piston" in key or "spring" in key or "damper" in key or "wheel" in key):
			animated_nodes.append(node)

	if assembly_section in ["","vehicle"]:
		if assembly_section.is_empty():
			var contract=preload("res://scripts/presentation/vehicle_geometry.gd")._contract_node(current_model)
			preload("res://scripts/presentation/shell_trim.gd").install(contract if contract else current_model,current_id,true)
		preload("res://assets/native_assets.gd").finish_wheels(current_model, current_id)
		car_glass = Glazing.apply(current_model, true, STUDIO_CAPTURE, Glazing.mirror_finish(STUDIO_CAPTURE, true))
		_bind_paint()
		film_state=preload("res://scripts/presentation/factory_film.gd").bind(current_model,current_id)
	current_model.visible=was_visible

func set_stage_active(active: bool) -> void:
	visible = active
	if environment_node:
		environment_node.environment = garage_environment if active else null
	# Suspend the hidden workshop's mechanism and reflection updates.
	set_process(active)
	if not active and is_instance_valid(reflection_surface):
		reflection_surface.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_refresh_reflection()

var showroom_quality := "high"
var showroom_paints: Array[ShaderMaterial] = []
var film_state:Dictionary={}

func apply_quality(quality: String, aa: String="auto") -> void:
	showroom_quality = quality
	for finish in showroom_paints:
		finish.set_shader_parameter("detailed", quality in ["high","cinematic"])
	reflection_enabled = quality != "low"
	if key_light:
		key_light.shadow_enabled = RenderProfile.tier("shadow-tier",quality) not in ["low","medium"]
	RenderProfile.surface(get_viewport(),quality,aa)
	RenderProfile.environment(garage_environment,quality,false,true)
	if is_instance_valid(reflection_camera):
		reflection_camera.environment=RenderProfile.secondary(garage_environment)

func _bind_paint() -> void:
	var materials := {}
	var contract=preload("res://scripts/presentation/vehicle_geometry.gd")._contract_node(current_model)
	var frame:Node3D=contract if contract else current_model
	for node in current_model.find_children("*","MeshInstance3D",true,false):
		for index in node.mesh.get_surface_count():
			var original := node.mesh.surface_get_material(index) as StandardMaterial3D
			if original and original.resource_name=="exterior_paint":
				var formed:=preload("res://scripts/presentation/coachwork.gd").mount(node,current_id,current_id in ["pinnacle","stratos","apex-gt"] and showroom_quality=="low")
				var key=node if formed else original
				if not materials.has(key):
					var copy := preload("res://assets/native_assets.gd").car_paint(original, original.albedo_color, STUDIO_CAPTURE, true, showroom_quality in ["high","cinematic"], current_id)
					showroom_paints.append(copy)
					copy.set_shader_parameter("sheet",formed)
					copy.set_shader_parameter("body_from_world",frame.global_transform.affine_inverse())
					materials[key] = copy
				node.set_surface_override_material(index,materials[key])

func paint(color: Color, swatch: int = 0) -> void:
	race_display.set_shader_parameter("swatch",clampi(swatch,0,9))
	for finish in showroom_paints:
		finish.set_shader_parameter("paint_color", color)
	reflection_geometry_dirty = true

func _camera_pose() -> void:
	if not is_instance_valid(camera):
		return
	if glass_from_cabin:
		glass_from_cabin=false
		Glazing.set_cabin(car_glass,false)
	var direction := Vector3(0.86,height / distance,-0.51) if assembly_section.is_empty() else Vector3(0.69,height / distance,-0.73)
	var requested_position := direction.normalized().rotated(Vector3.UP,orbit) * distance
	# The brake hub sits below the minimum camera height. Keep the arm
	# above that plane even at maximum close-up and downward drag.
	if detail_orbit:
		requested_position.y = maxf(requested_position.y, ORBIT_MIN.y - camera_target.y + 0.02)
	# Assembly macros rotate around a service point instead of the floor.
	var arm := requested_position if detail_orbit else requested_position - camera_target
	var camera_basis := Basis.looking_at(-arm)
	var offset := camera_basis * Vector3(orbit_offset.x,orbit_offset.y,0)
	var eye_start := camera_target + offset
	var eye := eye_start + arm
	var fraction := 1.0
	for axis in 3:
		# Shorten the orbit along the sightline when the actual eye would leave the room.
		var boundary := clampf(eye[axis],ORBIT_MIN[axis],ORBIT_MAX[axis])
		var distance_to_boundary := boundary - eye_start[axis]
		if boundary != eye[axis] and distance_to_boundary * arm[axis] > 0.0:
			fraction = minf(fraction,distance_to_boundary / arm[axis])
	var safe_eye := (eye_start + arm * fraction).clamp(ORBIT_MIN,ORBIT_MAX)
	camera.transform = Transform3D(camera_basis,safe_eye - offset)
	camera.h_offset = orbit_offset.x
	camera.v_offset = orbit_offset.y
	# The menu scales to fit 16:9. Preserve the same image within its safe
	# rectangle on taller screens, also when a wall shortens the orbit.
	var frame:=1.0
	if is_inside_tree():
		var extent:=get_viewport().get_visible_rect().size
		if extent.x>0.0:frame=maxf(1.0,extent.y*16.0/(extent.x*9.0))
	camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(SHOWROOM_FOV * 0.5))*frame/fraction))

func view(mode: String) -> void:
	match mode:
		"front": orbit = PI
		"rear": orbit = 0
		"side": orbit = PI * 0.5
		"top": height = distance * 0.94
		"cockpit":
			glass_from_cabin=true
			Glazing.set_cabin(car_glass,true)
			var info: Dictionary = car_manifest.get(current_id,{})
			var eye: Dictionary = info.get("eye",{"x":0.35,"y":1.15,"z":-0.32})
			orbit_offset = Vector2.ZERO
			camera.h_offset = 0.0
			camera.v_offset = 0.0
			camera.fov = SHOWROOM_FOV
			camera.position = preload("res://scripts/presentation/volt_trim.gd").EYE if current_id=="volt" else Vector3(eye.x,eye.y,eye.z)
			if current_id=="apex-gt" and current_model:camera.position=current_model.get_meta(&"gtr_eye",camera.position)
			if current_id=="stratos" and current_model:camera.position=current_model.get_meta(&"stratos_eye",camera.position)
			if current_id=="pinnacle" and current_model:camera.position=current_model.get_meta(&"pinnacle_eye",camera.position)
			camera.look_at(camera.position+Vector3(0,-0.04,3))
			return
	_camera_pose()

func orbit_camera(amount: Vector2) -> void:
	orbit -= amount.x * 0.006
	if detail_orbit:
		height = clampf(height + amount.y * distance * 0.006, -distance, distance * 3.0)
	else:
		height = clampf(height+amount.y*0.012,0.5,6.5)
	_camera_pose()

func zoom(amount: float) -> void:
	if detail_orbit:
		var previous := distance
		distance = clampf(distance * exp(amount * 0.48), 0.29, 13)
		height *= distance / previous
		orbit_offset *= distance / previous
	else:
		distance = clampf(distance+amount,2.4 if assembly_section.is_empty() else 1.15,13)
	_camera_pose()

func _process(delta: float) -> void:
	_refresh_reflection()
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
