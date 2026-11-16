extends Node3D
## Player-only adapter. Named source parts remain authoritative geometry.
const Dashboard=preload("res://scripts/presentation/cockpit_dashboard.gd")
const MIRROR_LAYER=16
var model: Node3D
var roles := {}
var viewports: Array=[]
var mirrors: Array=[]
var headlights: Array=[]
var dashboard
var dashboard_view: SubViewport
var cabin_light: OmniLight3D
var mirror_render_requests := 0
var disposed := false
var elapsed := 0.0
var mirror_clock := 0.0
var instrument_clock := 1.0
var next_mirror := 0
var main_camera: Camera3D
var switches := {"lights":false,"wipers":0,"lamp":false,"hazards":false,"window_left":0.0,"window_right":0.0,"fan":0,"temperature":1,"distribution":1}
var lamp_materials: Array=[]
var headlight_materials: Array=[]
var hazard_materials: Array=[]
var modified_surfaces: Array=[]
var status_text := ""
var body_length := 4.115

static func data(node: Node,key: String,fallback=null):
	if node.has_meta(key):return node.get_meta(key)
	var extras=node.get_meta("extras",{})
	return extras.get(key,fallback) if extras is Dictionary else fallback

func _face(node: Node) -> MeshInstance3D:
	for child in node.find_children("*","MeshInstance3D",true,false):
		if bool(data(child,"native_display_surface",false)):return child
	return null

func setup(source: Node3D,spec: Dictionary) -> bool:
	model=source
	for node in [source]+source.find_children("*","Node3D",true,false):
		var role:=str(data(node,"native_cockpit_role",""))
		if not role.is_empty():roles[role]={"node":node,"base":node.transform,"value":0.0,"face":_face(node)}
	if not roles.has("cluster_screen"):return false
	body_length=float(spec.get("body",{}).get("L",4.115))
	dashboard_view=SubViewport.new()
	dashboard_view.name="CockpitInstruments"
	dashboard_view.size=Vector2i(512,256)
	dashboard_view.disable_3d=true
	dashboard_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(dashboard_view)
	viewports.append(dashboard_view)
	dashboard=Dashboard.new()
	dashboard_view.add_child(dashboard)
	_bind_texture(roles.cluster_screen,dashboard_view.get_texture(),false)
	for role in ["mirror_center","mirror_left","mirror_right"]:
		if not roles.has(role):continue
		var viewport:=SubViewport.new()
		viewport.name="Cockpit"+role
		viewport.size=Vector2i(256,96) if role=="mirror_center" else Vector2i(128,64)
		viewport.world_3d=get_world_3d()
		viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
		viewport.msaa_3d=Viewport.MSAA_DISABLED
		viewport.positional_shadow_atlas_size=0
		add_child(viewport)
		var camera:=Camera3D.new()
		camera.near=.045
		camera.far=110
		camera.fov=43
		camera.cull_mask=1048575 & ~MIRROR_LAYER
		viewport.add_child(camera)
		camera.current=true
		viewports.append(viewport)
		mirrors.append({"role":role,"viewport":viewport,"camera":camera})
		_bind_texture(roles[role],viewport.get_texture(),true)
	for side in [-1,1]:
		var light:=SpotLight3D.new()
		light.name="CockpitHeadlight"
		light.spot_range=42
		light.spot_angle=36
		light.light_energy=3.0
		light.light_color=Color("fff2da")
		light.shadow_enabled=false
		light.visible=false
		add_child(light)
		headlights.append(light)
	if roles.has("cabin_lamp"):
		cabin_light=OmniLight3D.new()
		cabin_light.omni_range=2.0
		cabin_light.light_color=Color("ffe6bd")
		cabin_light.light_energy=.55
		cabin_light.shadow_enabled=false
		cabin_light.visible=false
		add_child(cabin_light)
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		if mesh.mesh==null:continue
		for surface in mesh.mesh.get_surface_count():
			var material=mesh.get_active_material(surface)
			if not material is StandardMaterial3D:continue
			var target: Array=[]
			if material.resource_name=="Warm white LED":target=headlight_materials
			elif material.resource_name=="Amber indicator":target=hazard_materials
			else:continue
			var duplicate: StandardMaterial3D=material.duplicate()
			modified_surfaces.append({"mesh":mesh,"surface":surface,"original":mesh.get_surface_override_material(surface)})
			mesh.set_surface_override_material(surface,duplicate)
			target.append(duplicate)
	return true

func _bind_texture(entry: Dictionary,texture: Texture2D,flip: bool) -> void:
	var face: MeshInstance3D=entry.face
	if not is_instance_valid(face):return
	entry.original_material=face.material_override
	entry.original_layers=face.layers
	var material:=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture=texture
	material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR
	if flip:
		material.uv1_scale=Vector3(-1,1,1)
		material.uv1_offset=Vector3(1,0,0)
		face.layers=MIRROR_LAYER
	face.material_override=material

func _pose(role: String,axis: Vector3,target: float,delta: float) -> void:
	if not roles.has(role):return
	var entry: Dictionary=roles[role]
	if not is_instance_valid(entry.node):return
	entry.value=lerpf(float(entry.value),target,1-exp(-14*delta))
	entry.node.transform=entry.base.rotated_local(axis,float(entry.value))

func tick(vehicle,delta: float,cockpit_visible: bool,paused: bool=false) -> void:
	if disposed or roles.is_empty():return
	if not is_instance_valid(model):shutdown();return
	var dt:=0.0 if paused else clampf(delta,0,.1)
	elapsed+=dt
	_pose("pedal_throttle",Vector3.RIGHT,-.25*Dashboard.number(vehicle,"throttle"),dt)
	_pose("pedal_brake",Vector3.RIGHT,-.20*Dashboard.number(vehicle,"brake"),dt)
	_pose("pedal_clutch",Vector3.RIGHT,-.25 if Dashboard.number(vehicle,"shift_flash")>.001 else 0.0,dt)
	var handbrake: bool=bool(vehicle.get("handbrake")) if vehicle.get("handbrake")!=null else false
	_pose("handbrake",Vector3.RIGHT,-.5 if handbrake else 0.0,dt)
	var gear:=int(Dashboard.number(vehicle,"gear"))
	var reverse:=Dashboard.number(vehicle,"forward_speed")<-.3
	if roles.has("shifter"):
		var entry: Dictionary=roles.shifter
		var lateral:= -.040 if reverse else (.020 if gear in [1,2] else -.020 if gear in [5,6] else 0.0)
		var longitudinal:= -.025 if reverse or gear in [2,4,6] else .025 if gear>0 else 0.0
		var target:=Vector3(longitudinal/.155,0,-lateral/.155)
		entry.value=lerpf(float(entry.value),1.0,1-exp(-16*dt))
		var desired: Transform3D=entry.base*Transform3D(Basis.from_euler(target),Vector3.ZERO)
		entry.node.transform=entry.node.transform.interpolate_with(desired,1-exp(-16*dt))
	for role in ["window_left","window_right"]:
		if not roles.has(role):continue
		var entry: Dictionary=roles[role]
		entry.value=lerpf(float(entry.value),float(switches[role]),1-exp(-5*dt))
		entry.node.transform=entry.base
		entry.node.position.y-=float(entry.value)*float(data(entry.node,"cockpit_travel",.48))
	for role in ["wiper_left","wiper_right"]:
		if not roles.has(role):continue
		var axis: Array=data(roles[role].node,"cockpit_axis",[0,.709,.705])
		var angle: float=(.5-.5*cos(elapsed*(4.5 if switches.wipers==1 else 7.0)))*1.04 if switches.wipers else 0.0
		_pose(role,Vector3(axis[0],axis[1],axis[2]).normalized(),angle,dt)
	for pair in [["lights_switch",switches.lights],["wipers_switch",switches.wipers!=0],["lamp_switch",switches.lamp]]:
		_pose(pair[0],Vector3.RIGHT,-.35 if pair[1] else .18,dt)
	_pose("fan_dial",Vector3.BACK,float(switches.fan)*.64,dt)
	_pose("temperature_dial",Vector3.BACK,(float(switches.temperature)-1)*.8,dt)
	_pose("distribution_dial",Vector3.BACK,(float(switches.distribution)-1)*.8,dt)
	for role in roles:
		if role.begins_with("vent_"):_pose(role,Vector3.RIGHT,(float(switches.distribution)-1)*.28,dt)
	_update_lights()
	if not cockpit_visible or paused:
		for viewport in viewports:viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
		return
	instrument_clock+=dt
	if instrument_clock>=.08:
		instrument_clock=0
		dashboard.set_readings(vehicle,switches.lights,switches.hazards and fmod(elapsed,1.0)<.5)
		dashboard_view.render_target_update_mode=SubViewport.UPDATE_ONCE
	mirror_clock+=dt
	if mirrors.is_empty() or mirror_clock<1.0/24.0:return
	mirror_clock=fmod(mirror_clock,1.0/24.0)
	for attempt in mirrors.size():
		var entry: Dictionary=mirrors[next_mirror]
		next_mirror=(next_mirror+1)%mirrors.size()
		var pivot: Node3D=roles[entry.role].node
		if is_instance_valid(main_camera) and not main_camera.is_position_in_frustum(pivot.global_position):continue
		var forward: Vector3=model.global_basis.z.normalized()
		var up: Vector3=model.global_basis.y.normalized()
		var outward: float=.18 if entry.role=="mirror_left" else -.18 if entry.role=="mirror_right" else 0.0
		entry.camera.global_position=pivot.global_position-forward*.03
		entry.camera.look_at(entry.camera.global_position-forward*10+model.global_basis.x*outward*10,up)
		entry.viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
		mirror_render_requests+=1
		break

func _update_lights() -> void:
	for index in headlights.size():
		var light: SpotLight3D=headlights[index]
		var side: float=-1.0 if index==0 else 1.0
		light.global_position=model.global_transform*Vector3(side*.54,.75,body_length*.5-.03)
		light.look_at(model.global_transform*Vector3(side*.54,.6,body_length*.5+30),model.global_basis.y.normalized())
		light.visible=switches.lights
	if is_instance_valid(cabin_light):
		cabin_light.global_position=roles.cabin_lamp.node.global_position-model.global_basis.y*.025
		cabin_light.visible=switches.lamp
	for material in headlight_materials:
		material.emission_enabled=true
		material.emission_energy_multiplier=3.0 if switches.lights else .05
	for material in hazard_materials:
		material.emission_enabled=true
		material.emission_energy_multiplier=2.8 if switches.hazards and fmod(elapsed,1.0)<.5 else .02

func activate(role: String) -> bool:
	match role:
		"lights_switch":switches.lights=not switches.lights;status_text="Фары включены" if switches.lights else "Фары выключены"
		"wipers_switch":switches.wipers=(int(switches.wipers)+1)%3;status_text=["Дворники выключены","Дворники: обычная скорость","Дворники: быстро"][switches.wipers]
		"lamp_switch":switches.lamp=not switches.lamp;status_text="Свет в салоне включён" if switches.lamp else "Свет в салоне выключен"
		"hazard_switch":switches.hazards=not switches.hazards;status_text="Аварийка включена" if switches.hazards else "Аварийка выключена"
		"window_switch_left","window_switch_right":
			var target: String="window_left" if role.ends_with("left") else "window_right"
			switches[target]=1.0-float(switches[target]);status_text="Стекло опускается" if switches[target] else "Стекло поднимается"
		"fan_dial":switches.fan=(int(switches.fan)+1)%4;status_text="Вентилятор салона: %d / 3"%switches.fan
		"temperature_dial":switches.temperature=(int(switches.temperature)+1)%3;status_text=["Прохладный воздух","Нейтральный воздух","Тёплый воздух"][switches.temperature]
		"distribution_dial":switches.distribution=(int(switches.distribution)+1)%3;status_text=["Воздух к ногам","Воздух к лицу","Воздух к стеклу"][switches.distribution]
		_:return false
	return true

func interact(camera: Camera3D,position: Vector2) -> bool:
	var origin:=camera.project_ray_origin(position)
	var direction:=camera.project_ray_normal(position)
	var closest:=INF
	var selected: String=""
	for role in roles:
		var node: Node3D=roles[role].node
		var extent=data(node,"interaction_size")
		if not extent is Array or extent.size()!=3:continue
		var size:=Vector3(extent[0],extent[1],extent[2])
		var inverse:=node.global_transform.affine_inverse()
		var hit=AABB(-size*.5,size).intersects_ray(inverse*origin,inverse.basis*direction)
		if hit is Vector3:
			var distance: float=origin.distance_to(node.global_transform*hit)
			if distance<closest:closest=distance;selected=role
	return activate(selected) if not selected.is_empty() else false

func shutdown() -> void:
	if disposed:return
	disposed=true
	for entry in roles.values():
		if is_instance_valid(entry.node):entry.node.transform=entry.base
		if entry.has("original_material") and is_instance_valid(entry.face):
			entry.face.material_override=entry.original_material
			entry.face.layers=entry.original_layers
	for entry in modified_surfaces:
		if is_instance_valid(entry.mesh):entry.mesh.set_surface_override_material(entry.surface,entry.original)
	for viewport in viewports:viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	for child in get_children():child.queue_free()
	viewports.clear();mirrors.clear();headlights.clear();roles.clear();modified_surfaces.clear()
	lamp_materials.clear();headlight_materials.clear();hazard_materials.clear()

func _exit_tree() -> void:shutdown()
