extends Node3D
## Player-only adapter. Named source parts remain authoritative geometry.
const Dashboard=preload("res://scripts/presentation/cockpit_dashboard.gd")
const Telemetry=preload("res://scripts/presentation/cockpit_telemetry.gd")
const Glazing=preload("res://scripts/presentation/vehicle_glazing.gd")
const Equipment=preload("res://scripts/presentation/cabin_equipment.gd")
const Horn=preload("res://scripts/presentation/cabin_horn.gd")
const DriverPanel=preload("res://scripts/driving/driver_panel.gd")
const Keys=preload("res://scripts/presentation/cabin_bindings.gd")
const Linkage = preload("res://scripts/presentation/aurora_linkage.gd")
var linkage: Linkage
const Trim = preload("res://scripts/presentation/aurora_trim.gd")
var trim: Trim
const MIRROR_LAYER=16
var equipment:=Equipment.new()
var horn: AudioStreamPlayer
var audio_settings := {}
var panel: DriverPanel
var preview := false
var glance_offset := Vector3.ZERO
var pit_badge: Label
var button_time:=0.0
const BladeRig=preload("res://scripts/roam/beam.gd")
var blades:BladeRig
var wiper_phase:=0.0
var controls: Array=[]
var ignition_requested:=false
var preview_on:=false
var preview_start:=0.
var powered:=true
var gauge_hits: Array = []
const OWNER_LAYER=1 << 19
var model: Node3D
var roles := {}
var viewports: Array=[]
var mirrors: Array=[]
var owner_layers: Dictionary={}
var cockpit_mirrors_active:=false
const RoadOptics=preload("res://scripts/presentation/road_optics.gd")
var headlights: Array=[]
var display_materials:Array[ShaderMaterial]=[]
var last_display_gain:=Vector2.ZERO
const DisplayTransfer=preload("res://scripts/presentation/display_transfer.gd")
var dashboard
var dashboard_view: SubViewport
var auxiliary_view: SubViewport
var auxiliary_dashboard
var cabin_light: OmniLight3D
var mirror_render_requests := 0
var disposed := false
var elapsed := 0.0
var mirror_quality := "medium"
var mirror_refresh_hz := 15.0
var mirror_frame_time := 1.0/60.0
var instrument_clock := 1.0
var auxiliary_clock := .04
var window_cabin_view := false
var next_mirror := 0
const Graphics=preload("res://scripts/presentation/render_profile.gd")
var mirror_sky: Environment
var sky_source: Environment
var mirror_schedule := Graphics.option("mirrors","round")
var _mirror_tier:=""
var _beam_detail:=false

var main_camera: Camera3D
var switches := {"lights":false,"wipers":0,"lamp":false,"hazards":false,"dim":false,"window_left":0.0,"window_right":0.0}
var lamp_materials: Array=[]
var headlight_materials: Array=[]
var hazard_materials: Array=[]
var last_lamp_state := -1
var modified_surfaces: Array=[]
var window_surfaces: Array=[]
var status_text := ""
var body_length := 4.115
var last_paddle_gear := -1
var paddle_pulse := 0.0
var active_paddle := ""

static func data(node: Node,key: String,fallback=null):
	if node.has_meta(key):return node.get_meta(key)
	var extras=node.get_meta("extras",{})
	return extras.get(key,fallback) if extras is Dictionary else fallback

func _face(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and bool(data(node,"native_display_surface",false)):return node
	for child in node.find_children("*","MeshInstance3D",true,false):
		if bool(data(child,"native_display_surface",false)):return child
	return null

func setup(source: Node3D,spec: Dictionary) -> bool:
	model=source
	for node in [source]+source.find_children("*","Node3D",true,false):
		var role:=str(data(node,"native_cockpit_role",""))
		if not role.is_empty():roles[role]={"node":node,"base":node.transform,"value":0.0,"face":_face(node)}
	var wide_instruments:=roles.has("cluster_screen") and bool(data(roles.cluster_screen.node,"flip_vertical",false))
	if not roles.has("cluster_screen"):
		var candidates: Array=[]
		for mesh: MeshInstance3D in source.find_children("*","MeshInstance3D",true,false):
			if mesh.mesh==null or mesh.mesh.get_surface_count()!=1:continue
			var source_name: String=str(data(mesh,"source_name",""))
			var parts=data(mesh,"source_parts",[])
			if parts.size()>1:continue
			if source_name in ["cockpit-instrument-display","instrument-display"]:candidates.append(mesh)
		# The retained single source display is the only safe legacy contract.
		# Never texture a material batch containing unrelated dashboard pieces.
		if candidates.size()==1:
			var face: MeshInstance3D=candidates[0]
			roles.cluster_screen={"node":face,"base":face.transform,"value":0.0,"face":face}
			wide_instruments=true
	if not roles.has("cluster_screen"):return false
	if spec.get("id","")=="aurora":
		trim = Trim.new()
		trim.install(model,roles,preview,mirror_quality,modified_surfaces)
		if not trim.bound:
			preload("res://scripts/presentation/cabin_finish.gd").apply(model,modified_surfaces)
		if roles.has("shift_boot") and roles.has("shifter"):
			linkage = Linkage.new()
			linkage.bind(roles.shift_boot.node, roles.shifter.node)
	if spec.get("id","")=="veloce" and roles.has("oil_gauge"):
		trim=Trim.new()
		trim.bind_touring(model.find_child("GT02Tub",true,false),mirror_quality)
		linkage=Linkage.new()
	if spec.get("id","")=="nord" and roles.has("shift_boot"):
		trim=Trim.new()
		trim.bind_touring(model.find_child("NR03Tub",true,false),mirror_quality,true)
		linkage=Linkage.new()
		linkage.bind(roles.shift_boot.node,roles.shifter.node)
	if spec.get("id","") in ["tempest","pinnacle","kerbside","cinder","volt","stratos","apex-gt"]:
		var tub_name: String = {"apex-gt":"GT10Tub","stratos":"SR09Tub","volt":"VE08Tub","cinder":"CN07Tub",
			"kerbside":"KT06Tub","pinnacle":"PV05Tub","tempest":"TX04Tub"}[spec.id]
		var tub:=model.find_child(tub_name,true,false) as MeshInstance3D
		if tub:
			trim=Trim.new()
			trim.material=tub.material_override as ShaderMaterial
			trim.bound=true
			trim.material.set_shader_parameter("fine",mirror_quality in ["high","cinematic"])
			linkage=Linkage.new()
			if spec.id=="cinder" and roles.has("shift_boot"):
				linkage.bind(roles.shift_boot.node,roles.shifter.node)
	panel=DriverPanel.new(spec)
	# Lean past the tall selector when looking down in the Tempest.
	glance_offset = Vector3.ZERO
	if spec.get("id","")=="tempest":glance_offset=Vector3(-.052,.075,.025)
	elif spec.get("id","")=="apex-gt" and trim:glance_offset=Vector3(-.085,.00,.036)
	elif spec.get("id","")=="stratos" and trim:glance_offset=Vector3(-.072,.009,.043)
	elif spec.get("id","")=="pinnacle" and trim:glance_offset=Vector3(-.11,.082,.251)
	elif spec.get("id","")=="volt" and trim:glance_offset=Vector3(-.055,.019,.016)
	elif spec.get("id","")=="nord" and trim:glance_offset=Vector3(-.052,.007,.006)
	elif roles.has("oil_gauge"): glance_offset = Vector3(-.062,.018,.052)
	equipment.install(model,spec,roles)
	for role in ["wiper_left","wiper_right"]:
		if not roles.has(role): continue
		var pivot: Node3D=roles[role].node
		var axis=data(pivot,"cockpit_axis")
		if axis is Array and axis.size()==3:
			roles[role].sweep=Vector3(axis[0],axis[1],axis[2]).normalized()
		else:
			# Some player meshes put the arm to the left of the pivot, some
			# to the right. Orient the spindle so each tip travels up the glass.
			var tip:=Vector3.ZERO
			for mesh: MeshInstance3D in pivot.find_children("*","MeshInstance3D",true,false):
				var point:=pivot.to_local(mesh.to_global(mesh.get_aabb().get_center()))
				if absf(point.x)>absf(tip.x):tip=point
			var angle:=.58 if spec.get("id","")=="volt" else .48
			roles[role].sweep=Vector3(0,cos(angle),sin(angle))*(-1 if tip.x<0 else 1)
	for role in Keys.CONTROLS:
		if not roles.has(role) or (role in DriverPanel.BUTTONS and equipment.pods): continue
		var extent=data(roles[role].node,"interaction_size")
		if extent is Array and extent.size()==3:
			var size:=Vector3(extent[0],extent[1],extent[2])
			controls.append([role,roles[role].node,AABB(-size*.5,size)])
	# Dial targets belong to the separate lower carrier. The fixed gauges
	# have their own hover volumes and never dispatch a driver action.
	if linkage:
		for role in Linkage.GAUGES:
			if not roles.has(role): continue
			var node: Node3D = roles[role].node
			var size := Vector3(.076,.076,.026)
			gauge_hits.append([role,node,AABB(-size*.5,size)])
	controls.append_array(equipment.wheel_targets)
	controls.append_array(equipment.extra_targets)
	body_length=float(spec.get("body",{}).get("L",4.115))
	dashboard_view=SubViewport.new()
	dashboard_view.name="CockpitInstruments"
	dashboard_view.size=Vector2i(512,128 if wide_instruments else 256)
	dashboard_view.disable_3d=true
	dashboard_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(dashboard_view)
	viewports.append(dashboard_view)
	match spec.get("id"):
		"apex-gt" when trim and trim.bound:
			dashboard_view.size=Vector2i(512,240)
			dashboard=preload("res://scripts/presentation/fleet_dashboard.gd").new()
			dashboard.gtr_cluster=true
		"stratos" when trim and trim.bound:
			dashboard_view.size=Vector2i(512,240)
			dashboard=preload("res://scripts/presentation/fleet_dashboard.gd").new()
			dashboard.sr_cluster=true
		"kerbside","cinder","stratos","apex-gt": dashboard=preload("res://scripts/presentation/fleet_dashboard.gd").new()
		"veloce" when trim and trim.bound:
			dashboard_view.size=Vector2i(512,172)
			dashboard=preload("res://scripts/presentation/veloce_dashboard.gd").new()
		"nord" when trim and trim.bound:
			dashboard_view.size=Vector2i(512,168)
			dashboard=preload("res://scripts/presentation/nord_dashboard.gd").new()
		"tempest":
			dashboard=preload("res://scripts/presentation/tempest_dashboard.gd").new()
			if trim and trim.bound:
				dashboard_view.size=Vector2i(512,178)
				dashboard.series=true
		"pinnacle":
			dashboard=preload("res://scripts/presentation/pinnacle_dashboard.gd").new()
			if trim and trim.bound:
				dashboard.series=true
				dashboard_view.size=Vector2i(512,160)
		"volt":
			# Match the 308 x 122 mm glass so dials and glyphs are not stretched.
			if roles.has("energy_graph"):dashboard_view.size=Vector2i(512,204)
			dashboard=preload("res://scripts/presentation/volt_dashboard.gd").new()
		_: dashboard=Dashboard.new()
	dashboard.configure(spec,wide_instruments)
	dashboard_view.add_child(dashboard)
	pit_badge=Label.new()
	pit_badge.text=" PIT 60 "
	pit_badge.add_theme_font_size_override("font_size",22)
	pit_badge.add_theme_color_override("font_color",Color("171b20"))
	var plaque:=StyleBoxFlat.new()
	plaque.bg_color=Color("ffb64a")
	plaque.set_corner_radius_all(4)
	pit_badge.add_theme_stylebox_override("normal",plaque)
	pit_badge.position=Vector2(7,4)
	if spec.id=="aurora":
		# Occupy the S1 wordmark slot without clipping half a letter.
		pit_badge.position=Vector2(13,17)
		pit_badge.custom_minimum_size=Vector2(96,34)
		pit_badge.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	pit_badge.hide()
	dashboard_view.add_child(pit_badge)
	_bind_texture(roles.cluster_screen,dashboard_view.get_texture(),false,wide_instruments or bool(data(roles.cluster_screen.node,"flip_vertical",false)))
	_bind_auxiliary(spec)
	for role in ["mirror_center","mirror_left","mirror_right"]:
		if not roles.has(role):continue
		var face: MeshInstance3D=roles[role].face
		if face==null or face.mesh==null:continue
		if preview and linkage:
			# The parked S1 reflects the same room as its paint and glazing.
			# Avoid three empty rear renders of the open side of the studio.
			var reflection := ShaderMaterial.new()
			reflection.shader = preload("res://scripts/presentation/showroom_return.gdshader")
			reflection.set_shader_parameter("venue_reflection", preload("res://assets/reflections/paddock.jpg"))
			reflection.set_shader_parameter("studio", true)
			reflection.set_shader_parameter("convex", role != "mirror_center")
			reflection.set_shader_parameter("close_view", trim and trim.bound)
			roles[role].original_material = face.material_override
			roles[role].original_layers = face.layers
			face.material_override = reflection
			continue
		var viewport:=SubViewport.new()
		viewport.name="Cockpit"+role
		var bounds:=face.mesh.get_aabb().size
		var size:=Vector2(bounds.x*face.global_basis.x.length(),bounds.y*face.global_basis.y.length())
		viewport.world_3d=get_world_3d()
		viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
		viewport.msaa_3d=Viewport.MSAA_2X
		# A zero-sized atlas drops receivers in GL when a shadowed spot
		# overlaps a mesh seen in the rear frustum. Keep a small atlas.
		viewport.positional_shadow_atlas_size=0 if preview else 512
		add_child(viewport)
		var camera:=Camera3D.new()
		camera.near=.045
		camera.far=110
		camera.fov=43
		camera.cull_mask=1048575 & ~(MIRROR_LAYER | OWNER_LAYER)
		viewport.add_child(camera)
		camera.current=true
		viewports.append(viewport)
		var entry:={"role":role,"viewport":viewport,"camera":camera,"size":size,"clock":0.0,"visible":false,"render_requests":0}
		var seat: Dictionary=spec.get("cockpit",{}).get("eye",{})
		if not seat.is_empty():
			var eye:=preload("res://scripts/presentation/volt_trim.gd").EYE if roles.has("energy_graph") else Vector3(seat.x,seat.y,seat.z)
			if spec.get("id","")=="apex-gt":eye=model.get_meta(&"gtr_eye",eye)
			if spec.get("id","")=="stratos":eye=model.get_meta(&"stratos_eye",eye)
			if spec.get("id","")=="pinnacle":eye=model.get_meta(&"pinnacle_eye",eye)
			if spec.get("id","")=="kerbside" and model.find_child("KT06Tub",true,false):eye=preload("res://scripts/presentation/kerbside_trim.gd").EYE
			entry.optical_adjustment=_mirror_adjustment(face,eye,role)
		mirrors.append(entry)
		_configure_mirror_target(entry)
		_bind_texture(roles[role],viewport.get_texture(),true,_mirror_uv_rises(face))
	_bind_windows()
	for side in [-1,1]:
		var light:=SpotLight3D.new()
		light.name="CockpitHeadlight"
		light.layers=3
		light.spot_range=42. if preview else 56.
		light.spot_angle=36. if preview else 20.5
		light.light_energy=3. if preview else 12.6
		light.light_color=Color("fff2da") if preview else Color("fff5e7")
		if not preview:
			light.spot_attenuation=.81
			light.spot_angle_attenuation=.52
			light.light_specular=.62
			light.shadow_bias=.046
			light.shadow_normal_bias=.58
			light.shadow_blur=1.23
		light.shadow_enabled=not preview and mirror_quality!="low"
		RoadOptics.driver(light,mirror_quality,preview)
		light.visible=false
		add_child(light)
		headlights.append(light)
	if roles.has("cabin_lamp"):
		cabin_light=OmniLight3D.new()
		cabin_light.layers=3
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
			if material.resource_name in ["Warm white LED","rally-switchable-light"] or equipment.headlamp_meshes.has(mesh):target=headlight_materials
			elif material.resource_name=="Amber indicator":target=hazard_materials
			else:continue
			var duplicate: StandardMaterial3D=material.duplicate()
			modified_surfaces.append({"mesh":mesh,"surface":surface,"original":mesh.get_surface_override_material(surface)})
			mesh.set_surface_override_material(surface,duplicate)
			target.append(duplicate)
	return true

# The player shell and its batched suspension remain visible to the main
# camera. Reflection cameras can now see an adjacent rival at any distance,
# including behind a solid mid-engine bulkhead, without another render pass.
func isolate_player_from_mirrors() -> void:
	for geometry: GeometryInstance3D in model.find_children("*","GeometryInstance3D",true,false):
		if geometry.layers & 1:
			owner_layers[geometry]=geometry.layers
			geometry.layers=OWNER_LAYER

func _bind_auxiliary(spec: Dictionary) -> void:
	var id: String=str(spec.get("id",""))
	var face: MeshInstance3D = roles.telemetry_screen.face if roles.has("telemetry_screen") else Telemetry.source_face(model,id)
	if face==null:return
	roles.telemetry_screen={"node":face,"base":face.transform,"value":0.0,"face":face}
	var dimensions: Vector2=Telemetry.LEGACY[id][1]
	auxiliary_view=SubViewport.new();auxiliary_view.name="CockpitAuxiliary"
	auxiliary_view.size=Vector2i(1024 if roles.has("energy_graph") else 512,roundi(512*dimensions.y/dimensions.x))
	auxiliary_view.disable_3d=true;auxiliary_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(auxiliary_view);viewports.append(auxiliary_view)
	auxiliary_dashboard=Telemetry.new();auxiliary_dashboard.configure(id,auxiliary_view.size);auxiliary_view.add_child(auxiliary_dashboard)
	_bind_texture(roles.telemetry_screen,auxiliary_view.get_texture(),false,true)
	if roles.has("energy_graph"):_bind_texture(roles.energy_graph,auxiliary_view.get_texture(),false,true)

func _bind_windows() -> void:
	for role in ["window_left","window_right"]:
		if not roles.has(role):continue
		var pivot: Node3D=roles[role].node
		for node in [pivot]+pivot.find_children("*","MeshInstance3D",true,false):
			if not node is MeshInstance3D or node.mesh==null:continue
			var relative: Transform3D=model.global_transform.affine_inverse()*node.global_transform
			for surface in node.mesh.get_surface_count():
				var source=node.get_active_material(surface)
				if not source is StandardMaterial3D and not (source is ShaderMaterial and source.shader==Glazing.GLASS_SHADER):continue
				var arrays: Array=node.mesh.surface_get_arrays(surface)
				var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
				var local: Array=[];var mean:=Vector3.ZERO;var belt:=INF
				for point in points:
					var p: Vector3=relative*point;local.append(p);mean+=p;belt=minf(belt,p.y)
				if local.is_empty():continue
				mean/=local.size()
				var variance:=0.0;var covariance:=0.0
				for p: Vector3 in local:variance+=(p.y-mean.y)*(p.y-mean.y);covariance+=(p.y-mean.y)*(p.x-mean.x)
				var material: ShaderMaterial=source.duplicate() if source is ShaderMaterial else Glazing.finish("clear",false)
				# The belt is below the lowest vertex at rest. Only lowered
				# windows need to be clipped by the moving door plane.
				material.set_shader_parameter("moving_window",false)
				material.set_shader_parameter("track_offset",Vector3.ZERO)
				modified_surfaces.append({"mesh":node,"surface":surface,"original":node.get_surface_override_material(surface)})
				node.set_surface_override_material(surface,material)
				window_surfaces.append({"role":role,"mesh":node,"material":material,"lowered":false,"belt":belt-.002,"track":-covariance/maxf(.000001,variance)})

func _update_windows() -> void:
	if window_surfaces.is_empty():return
	var body:=model.global_transform
	var up:=body.basis.y.normalized()
	for entry in window_surfaces:
		if not is_instance_valid(entry.mesh):continue
		var role: Dictionary=roles[entry.role]
		var drop: float=role.base.origin.y-role.node.position.y
		var lowered := drop != 0.0
		if entry.lowered!=lowered:
			entry.lowered=lowered
			entry.material.set_shader_parameter("moving_window",lowered)
			if not lowered:entry.material.set_shader_parameter("track_offset",Vector3.ZERO)
		if not lowered:continue
		var displacement: Vector3=entry.mesh.global_basis.inverse()*body.basis.x*(entry.track*drop)
		var point: Vector3=body*Vector3(0,entry.belt,0)
		entry.material.set_shader_parameter("track_offset",displacement)
		entry.material.set_shader_parameter("cassette_plane",Vector4(up.x,up.y,up.z,-up.dot(point)))

func _mirror_uv_rises(face: MeshInstance3D) -> bool:
	if face==null or face.mesh==null:return false
	var arrays: Array=face.mesh.surface_get_arrays(0)
	var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
	if points.size()<2 or uv.size()!=points.size():return false
	# The mirror camera uses the face's local +Y as its up direction.
	# Web canvas and Blender-authored faces have opposite vertical UV origins.
	var highest:=0
	var lowest:=0
	for i in range(1,points.size()):
		if points[i].y>points[highest].y:highest=i
		if points[i].y<points[lowest].y:lowest=i
	return uv[highest].y>uv[lowest].y

func _bind_texture(entry: Dictionary,texture: Texture2D,flip: bool,flip_vertical: bool=false) -> void:
	var face: MeshInstance3D=entry.face
	if not is_instance_valid(face):return
	entry.original_material=face.material_override
	entry.original_layers=face.layers
	if flip:
		var mirror:=ShaderMaterial.new()
		mirror.shader=preload("res://scripts/presentation/rear_view.gdshader")
		mirror.set_shader_parameter("rear_view",texture)
		mirror.set_shader_parameter("uv_scale",Vector2(-1,-1 if flip_vertical else 1))
		mirror.set_shader_parameter("uv_offset",Vector2(1,1 if flip_vertical else 0))
		face.layers=MIRROR_LAYER
		entry.live_mirror_material=mirror
		display_materials.append(mirror)
		return
	if not preview:
		var gauge=ShaderMaterial.new()
		gauge.shader=preload("res://scripts/presentation/gauge_glass.gdshader")
		gauge.set_shader_parameter("readout",texture)
		gauge.set_shader_parameter("invert_v",flip_vertical)
		display_materials.append(gauge)
		face.material_override=gauge
		return
	var material:=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture=texture
	material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR
	if flip_vertical:
		material.uv1_scale.y=-1
		material.uv1_offset.y=1
	face.material_override=material

func configure_quality(level: String) -> void:
	var selected: String=level if level in ["low","medium","high","cinematic"] else "medium"
	var override_tier:=Graphics.tier("mirror-tier",selected)
	var beam_detail:=RoadOptics.available(selected)
	mirror_schedule=Graphics.option("mirrors","round")
	if selected==mirror_quality and override_tier==_mirror_tier and _beam_detail==beam_detail:return
	_mirror_tier=override_tier
	_beam_detail=beam_detail
	mirror_quality=selected
	for beam in headlights:RoadOptics.driver(beam,selected,preview)
	if trim and trim.bound: trim.material.set_shader_parameter("fine",selected in ["high","cinematic"])
	mirror_refresh_hz=30.0 if _mirror_tier in ["high","cinematic"] else (12.0 if _mirror_tier=="low" else 15.0)
	for entry in mirrors:
		_configure_mirror_target(entry)
		entry.clock=0.0;entry.visible=false

func _configure_mirror_target(entry: Dictionary) -> void:
	var level:=Graphics.tier("mirror-tier",mirror_quality)
	var center: bool=entry.role=="mirror_center"
	var width: int=384 if center else 256
	if level=="cinematic":width=960 if center else 640
	elif level=="high":width=768 if center else 512
	elif level=="low":width=256 if center else 192
	# Keep distant geometry cheap in the much smaller secondary view.
	entry.far_plane=260.0 if level=="cinematic" else (210.0 if level=="high" else 110.0)
	entry.viewport.mesh_lod_threshold=2.0 if level=="cinematic" else 3.0
	entry.target_size=Vector2i(width,maxi(8,roundi(width*entry.size.y/maxf(.001,entry.size.x))))
	# Resizing invalidates the texture. A live glass keeps its previous image
	# until the renderer can draw the replacement at the new preset.
	if entry.render_requests==0:entry.viewport.size=entry.target_size

func _mirror_interval() -> float:
	# A sustained slow frame lowers the target frequency; the per-frame cap below
	# remains in force even when the frame rate cannot meet that target.
	var hz: float=mirror_refresh_hz
	if mirror_frame_time>.045:hz=minf(hz,12.0)
	elif mirror_frame_time>.035:hz=minf(hz,18.0 if mirror_quality in ["high","cinematic"] else 12.0)
	elif mirror_frame_time>.0185:hz=minf(hz,20.0)
	return 1.0/hz

func _mirror_in_frustum(face: MeshInstance3D,planes: Array) -> bool:
	if face==null or face.mesh==null:return false
	var bounds: AABB=face.mesh.get_aabb()
	var pose:=face.global_transform
	var center: Vector3=pose*bounds.get_center()
	var half: Vector3=bounds.size*.5
	for plane: Plane in planes:
		var extent: float=absf(plane.normal.dot(pose.basis.x))*half.x+absf(plane.normal.dot(pose.basis.y))*half.y+absf(plane.normal.dot(pose.basis.z))*half.z
		if plane.distance_to(center)>extent:return false
	return true

func sync_displays(env:Environment)->void:
	var gain:=DisplayTransfer.gain(env)
	if last_display_gain.is_equal_approx(gain):return
	last_display_gain=gain
	for mat in display_materials:mat.set_shader_parameter("display_gain",gain)

func set_mirror_sky(env: Environment) -> void:
	if not env or preview or mirrors.is_empty():return
	if sky_source != env:
		sky_source=env
		mirror_sky=Graphics.secondary(env)
	for entry in mirrors:
		if entry.camera.environment!=mirror_sky:entry.camera.environment=mirror_sky

func _update_mirrors(delta: float) -> void:
	if not preview and is_instance_valid(main_camera) and main_camera.is_inside_tree():
		var env:=main_camera.environment
		if not env:env=main_camera.get_world_3d().environment
		sync_displays(env)
		if mirror_sky and sky_source==env and mirror_sky!=env:
			mirror_sky.tonemap_exposure=env.tonemap_exposure
	if mirrors.is_empty():return
	if delta>0:mirror_frame_time=lerpf(mirror_frame_time,delta,1-exp(-2*delta))
	var interval:=_mirror_interval()
	var planes: Array=main_camera.get_frustum() if is_instance_valid(main_camera) else []
	var priority:=-1.
	var winner:=-1
	var index:=-1
	for entry in mirrors:
		index+=1
		# UPDATE_ONCE reverts to disabled on presentation. Only cancel a
		# request that is still pending, e.g. after a hidden window.
		if entry.viewport.render_target_update_mode!=SubViewport.UPDATE_DISABLED:
			entry.viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
		if mirror_schedule=="off":continue
		var visible:=_mirror_in_frustum(roles[entry.role].face,planes)
		if not visible:
			entry.clock=0.0;entry.visible=false
			continue
		if mirror_schedule=="focus":entry.age=float(entry.get("age",0.))+delta if entry.visible else interval*2.
		entry.clock=minf(float(entry.clock)+delta,interval*2) if entry.visible else interval
		entry.visible=true
		if mirror_schedule=="focus" and float(entry.clock)+.000001>=interval:
			# The wait time itself has no cap so an overdue side always wins.
			var score:=float(entry.age)/interval*(1.68 if entry.role=="mirror_center" else 1.)
			if score>priority:
				priority=score
				winner=index
	if mirror_schedule=="off":return
	if winner>=0:next_mirror=winner
	for attempt in mirrors.size():
		var entry: Dictionary=mirrors[next_mirror]
		next_mirror=(next_mirror+1)%mirrors.size()
		if not entry.visible or float(entry.clock)+.000001<interval:continue
		if not _mirror_projection(entry):
			entry.clock=0.0;entry.visible=false
			continue
		entry.clock=maxf(0.0,float(entry.clock)-interval)
		if mirror_schedule=="focus":
			entry.clock=0.
			entry.age=0.
		if entry.viewport.size!=entry.target_size:entry.viewport.size=entry.target_size
		entry.viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
		var surface: Dictionary=roles[entry.role]
		if surface.face.material_override!=surface.live_mirror_material:
			surface.face.material_override=surface.live_mirror_material
		entry.render_requests+=1
		mirror_render_requests+=1
		break # One extra 3D view per main frame.

func _pose(role: String,axis: Vector3,target: float,delta: float,response: float=14.) -> void:
	if not roles.has(role):return
	var entry: Dictionary=roles[role]
	if not is_instance_valid(entry.node):return
	var value:=lerpf(float(entry.value),target,1-exp(-response*delta))
	entry.value=value
	var pose:Transform3D=entry.base.rotated_local(axis,value)
	if entry.node.transform!=pose:entry.node.transform=pose

func fit_wipers(id:String,rig:Node3D,panes:Array)->BladeRig:
	if not blades:
		var candidate:=BladeRig.new()
		if candidate.install(id,rig,panes,self):blades=candidate
	return blades

func _drive_wipers(dt:float)->void:
	if dt<=0. or (not switches.wipers and wiper_phase==0.):return
	var previous:=wiper_phase
	# Complete the return stroke on switch-off, without snapping or
	# smoothing the tip short of the end stops at high speed.
	if not switches.wipers and wiper_phase<PI:wiper_phase=TAU-wiper_phase
	wiper_phase+=dt*(7. if switches.wipers==2 else 4.5)
	var stroke:=.5-.5*cos(wiper_phase)
	if wiper_phase>=TAU:
		wiper_phase=fmod(wiper_phase,TAU) if switches.wipers else 0.
		stroke=0.
	elif switches.wipers and previous<PI and wiper_phase>=PI:
		stroke=1.
	if blades:blades.drive(stroke)
	for role in ["wiper_left","wiper_right"]:
		if not roles.has(role):continue
		var arm:Dictionary=roles[role]
		arm.value=stroke*1.04
		arm.node.transform=arm.base.rotated_local(arm.sweep,arm.value)

func tick(vehicle,delta: float,cockpit_visible: bool,paused: bool=false) -> void:
	if disposed or roles.is_empty():return
	if not is_instance_valid(model):shutdown();return
	var dt:=0.0 if paused else clampf(delta,0,.1)
	elapsed+=dt
	var starting:=false
	if preview:
		if preview_start>0.:
			preview_start=maxf(0.,preview_start-dt)
			if preview_start==0.:preview_on=true
		powered=preview_on
		starting=preview_start>0.
	elif vehicle is NativeVehicle:
		powered=vehicle.engine_running
		starting=vehicle.crank_left>0.
	equipment.drive_key(powered,starting,equipment.ve_panel,dt)
	for pedal in [["pedal_throttle","throttle",-.25],["pedal_brake","brake",-.20]]:
		if roles.has(pedal[0]):
			_pose(pedal[0],Vector3.RIGHT,float(data(roles[pedal[0]].node,"cockpit_travel",pedal[2]))*Dashboard.number(vehicle,pedal[1]),dt)
	if roles.has("pedal_clutch"):
		_pose("pedal_clutch",Vector3.RIGHT,float(data(roles.pedal_clutch.node,"cockpit_travel",-.25))if Dashboard.number(vehicle,"shift_flash")>.001 else 0.0,dt)
	var handbrake: bool=bool(vehicle.get("handbrake")) if vehicle.get("handbrake")!=null else false
	_pose("handbrake",Vector3.RIGHT,-.5 if handbrake else 0.0,dt)
	var gear:=Dashboard.selection(vehicle)
	var reverse:=gear<0
	var sequential: bool=roles.has("shifter") and roles.shifter.node.get_meta("spring_return",false)
	if roles.has("paddle_up") or roles.has("paddle_down") or sequential:
		if last_paddle_gear>=1 and gear>=1 and gear!=last_paddle_gear:
			active_paddle="paddle_up" if gear>last_paddle_gear else "paddle_down"
			paddle_pulse=.14
		last_paddle_gear=gear
		for paddle in ["paddle_up","paddle_down"]:
			_pose(paddle,Vector3.RIGHT,-.18 if paddle==active_paddle and paddle_pulse>0.0 else 0.0,dt,32.)
		paddle_pulse=maxf(0.0,paddle_pulse-dt)
	if linkage:
		if roles.has("shift_boot"):
			linkage.update(roles.shifter, vehicle, gear, reverse, dt)
		var state = vehicle.get("thermal")
		if dt > 0.0 and state is Dictionary: linkage.readings = state
		for role in Linkage.SENSORS:
			_pose(role, Vector3.BACK, Linkage.pointer(Linkage.SENSORS[role], state), dt)
	if roles.has("shifter") and data(roles.shifter.node,"selector_type","")=="open_gate":
		preload("res://scripts/presentation/pinnacle_trim.gd").select_gear(roles.shifter,gear,reverse,dt)
	elif roles.has("shifter") and not (linkage and roles.has("shift_boot")):
		var entry: Dictionary=roles.shifter
		var lateral:= -.040 if reverse else (.020 if gear in [1,2] else -.020 if gear in [5,6] else 0.0)
		var longitudinal:= -.025 if reverse or gear in [2,4,6] else .025 if gear>0 else 0.0
		var target:=Vector3(longitudinal/.155,0,-lateral/.155)
		if sequential:
			# Pull for an upshift, push for a downshift. The pawl springs back to centre.
			var stroke:=(-.14 if active_paddle=="paddle_up" else .14) if paddle_pulse>0.0 else 0.0
			target=Vector3(stroke,0,0)
		elif data(entry.node,"selector_type","")=="sequential":
			target = Vector3(-.14 if Dashboard.number(vehicle,"shift_flash") > .001 else 0.0,0,0)
		elif data(entry.node,"selector_type","")=="rotary":
			target=Vector3(0,.58 if reverse else -.58 if gear>0 else 0.,0)
		elif data(entry.node,"selector_type","")=="dct":
			# A DCT selector stays in Drive while the clutches change ratios.
			target=Vector3(-.15 if reverse else .12 if gear>0 else 0.0,0,0)
		entry.value=lerpf(float(entry.value),1.0,1-exp(-16*dt))
		var desired: Transform3D=entry.base*Transform3D(Basis.from_euler(target),Vector3.ZERO)
		entry.node.transform=entry.node.transform.interpolate_with(desired,1-exp(-16*dt))
	for role in ["window_left","window_right"]:
		if not roles.has(role):continue
		var entry: Dictionary=roles[role]
		var target:=float(switches[role])
		entry.value=lerpf(float(entry.value),target,1-exp(-5*dt))
		# A zero-origin pane can approach the stop forever. Clamp only
		# below a single-precision step over the full travel.
		if dt>0. and absf(entry.value-target)<.0000001:entry.value=target
		var pose:Transform3D=entry.base
		pose.origin.y-=float(entry.value)*float(data(entry.node,"cockpit_travel",.48))
		if entry.node.transform!=pose:entry.node.transform=pose
	if trim: trim.show_inside(cockpit_visible)
	if window_cabin_view!=cockpit_visible:
		window_cabin_view=cockpit_visible
		for entry in window_surfaces:
			entry.material.set_shader_parameter("cabin_view",cockpit_visible)
	_update_windows()
	_drive_wipers(dt)
	for key in ["lights","wipers","lamp","dim"]:
		if equipment.ve_panel:continue # Spring contacts are animated by update_panel.
		var angle: float=-.50 if switches[key] else .50
		if key=="wipers" and switches.wipers==1: angle=0
		if roles.has(key+"_cap"):
			var cap: Dictionary=roles[key+"_cap"]
			if key in ["lights","lamp"]:
				cap.node.position=cap.base.origin+Vector3.BACK*(.005 if switches[key] else 0.)
			else:
				_pose(key+"_cap",Vector3.RIGHT,angle*.39,dt)
		elif roles.has(key+"_lever"):
			_pose(key+"_lever",Vector3.RIGHT,angle,dt)
		else:
			_pose(key+"_switch",Vector3.RIGHT,angle*.53,dt)
	button_time=maxf(0,button_time-dt)
	if roles.has("hazard_cap"):
		var cap: Dictionary=roles.hazard_cap
		cap.node.position=cap.base.origin+Vector3.BACK*(.007 if button_time>0 else 0.0)
	elif not equipment.ve_panel:
		_pose("hazard_switch",Vector3.RIGHT,-.21 if switches.hazards else 0.0,dt)
	for side in ["left","right"]:
		_pose("window_switch_"+side,Vector3.RIGHT,.22*switches["window_"+side],dt)
	for role in DriverPanel.DIALS:
		var spindle: String=role.replace("_dial","_spindle")
		var pivot: String=spindle if roles.has(spindle) else role
		_pose(pivot,Vector3.BACK,(panel.fraction(role)-.5)*(1.5*PI if pivot==spindle else 3.36),dt)
	equipment.update_panel(panel,dt)
	var blink:bool=switches.hazards and fmod(elapsed,1.0)<.5
	equipment.update(switches,blink)
	_update_lights(blink)
	if not cockpit_visible or paused:
		if not cockpit_visible and cockpit_mirrors_active:
			for entry in mirrors:
				var surface: Dictionary=roles[entry.role]
				surface.face.material_override=surface.original_material
		cockpit_mirrors_active=cockpit_visible
		instrument_clock=.08 # Refresh immediately on the first visible frame.
		auxiliary_clock=.04
		for viewport in viewports:
			if viewport.render_target_update_mode!=SubViewport.UPDATE_DISABLED:viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
		for entry in mirrors:entry.clock=0.0;entry.visible=false
		return
	if not cockpit_mirrors_active:
		# Loading warms one viewport at a time; it must not decide which
		# mirror gets first light after a lens change. Discard its artificial
		# 30 Hz clock. Side-only views still use the frustum scan below.
		mirror_frame_time=1./60.
		for index in mirrors.size():
			if mirrors[index].role=="mirror_center":
				next_mirror=index
				break
	cockpit_mirrors_active=true
	instrument_clock+=dt
	auxiliary_clock+=dt
	if instrument_clock>=.08:
		instrument_clock=0
		# Use the cluster's telltale strip. Gear and road speed stay visible.
		var status:=""
		if not preview and vehicle is NativeVehicle:
			if vehicle.parking:status="(P)"
			if not powered:
				if status!="":status+=" "
				status+="START" if starting else "OFF"
		if panel.limited:status+=(" " if status!="" else "")+"PIT 60"
		pit_badge.visible=status!=""
		if pit_badge.visible:
			var caption:=" "+status+" "
			if pit_badge.text!=caption:
				pit_badge.text=caption
				pit_badge.reset_size()
		dashboard.set_readings(vehicle,switches.lights,blink)
		dashboard_view.render_target_update_mode=SubViewport.UPDATE_ONCE
		if is_instance_valid(auxiliary_view): auxiliary_dashboard.set_readings(vehicle)
	if auxiliary_clock>=.08 and is_instance_valid(auxiliary_view) and (instrument_clock>0.0 or dt>=.08):
		auxiliary_clock=0.0
		auxiliary_view.render_target_update_mode=SubViewport.UPDATE_ONCE
	_update_mirrors(dt)

# Calibrate the optics at the designed seating position. Some source housings
# share fixed angles across vehicles with very different seating heights. The
# correction is fixed in vehicle space, so moving the eye still gives parallax.
func _mirror_adjustment(face: MeshInstance3D,seat: Vector3,role: String) -> Basis:
	var frame:=model.global_transform.affine_inverse()*face.global_transform
	var center:=frame*face.mesh.get_aabb().get_center()
	var normals: PackedVector3Array=face.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	if normals.is_empty():return Basis.IDENTITY
	var normal: Vector3=(frame.basis.inverse().transposed()*normals[0]).normalized()
	var ray: Vector3=(center-seat).normalized().bounce(normal)
	var side_target:=signf(center.x)*2.8 if role!="mirror_center" else 0.0
	var target:=Vector3(side_target,center.y,-24.0)
	return Basis(Quaternion(ray,(target-center).normalized()))

func _mirror_projection(entry: Dictionary) -> bool:
	var face: MeshInstance3D=roles[entry.role].face
	if face==null or face.mesh==null:return false
	var pose:=face.global_transform
	var center: Vector3=pose*face.mesh.get_aabb().get_center()
	if not entry.has("normal"):
		var normals: PackedVector3Array=face.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
		if normals.is_empty():return false
		entry.normal=normals[0]
	var normal: Vector3=(pose.basis.inverse().transposed()*entry.normal).normalized()
	var up: Vector3=(pose.basis*Vector3.UP).normalized()
	up=(up-normal*up.dot(normal)).normalized()
	var right: Vector3=up.cross(-normal).normalized()
	var eye: Vector3=main_camera.global_position if is_instance_valid(main_camera) else model.global_transform*Vector3(.35,1.15,-.32)
	var distance: float=(eye-center).dot(normal)
	if distance<=.02:return false
	var reflected: Vector3=eye-2*distance*normal
	var radius: float=maxf(0.0,float(data(roles[entry.role].node,"mirror_radius",0.0)))
	if radius>0:
		# Declared automotive convex optics: paraxial virtual-image approximation,
		# q=p*R/(R+2p). The glass stays planar; this is not curved-ray tracing.
		var magnification: float=radius/(radius+2*distance)
		reflected=center+(reflected-center)*magnification
		distance*=magnification
	var camera: Camera3D=entry.camera
	var optical_frame:=Basis(right,up,-normal)
	var camera_origin:=reflected
	if entry.has("optical_adjustment"):
		var vehicle_frame:=model.global_basis.orthonormalized()
		var adjustment: Basis=vehicle_frame*entry.optical_adjustment*vehicle_frame.transposed()
		optical_frame=adjustment*optical_frame
		camera_origin=center+adjustment*(reflected-center)
	camera.global_transform=Transform3D(optical_frame,camera_origin)
	var near_plane: float=distance+.002
	var offset:=Vector2((center-reflected).dot(right),(center-reflected).dot(up))*near_plane/distance
	camera.keep_aspect=Camera3D.KEEP_HEIGHT
	camera.set_frustum(entry.size.y*near_plane/distance,offset,near_plane,entry.far_plane)
	return true

func _update_lights(blink:bool) -> void:
	for index in headlights.size():
		var light: SpotLight3D=headlights[index]
		if not switches.lights:
			if light.visible:light.visible=false
			continue
		var side: float=-1.0 if index==0 else 1.0
		# Keep the emitter ahead of its fascia. Pitch down from the car's
		# sprung frame so the upper fringe meets the road near the cutoff.
		var lens=Vector3(side*.54,.75,body_length*.5+(.065 if not preview else -.03))
		light.global_position=model.global_transform*lens
		var aim=Vector3(side*.54,.6,body_length*.5+30) if preview else lens+Vector3(side*1.35,-8.7,30.)
		if light.light_projector:aim=lens+Vector3(side*.55,-30.*RoadOptics.DIP,30.)
		light.look_at(model.global_transform*aim,model.global_basis.y.normalized())
		if not light.visible:light.visible=true
	if is_instance_valid(cabin_light):
		if switches.lamp:
			cabin_light.global_position=roles.cabin_lamp.node.global_position-model.global_basis.y*.025
		if cabin_light.visible!=switches.lamp:cabin_light.visible=switches.lamp
	# Light poses follow the car, but the emitter materials only change
	# on a switch transition or on the next half-cycle of the indicators.
	var state:=int(switches.lights) | (int(blink)<<1)
	if state==last_lamp_state:return
	last_lamp_state=state
	for material in headlight_materials:
		material.emission_enabled=true
		material.emission_energy_multiplier=3.0 if switches.lights else .05
	for material in hazard_materials:
		material.emission_enabled=true
		material.emission_energy_multiplier=2.8 if blink else .02

func activate(role: String,step: int=0) -> bool:
	if disposed or (not roles.has(role) and role!="lights_switch"):return false
	if step and not role.ends_with("_dial"): return false
	if role=="ignition_switch":
		if preview:
			if preview_on or preview_start>0.:
				preview_on=false
				preview_start=0.
				status_text="Зажигание выключено"
			else:
				preview_start=.26 if equipment.ve_panel else .6
				status_text="Проверка зажигания в гараже"
		else:ignition_requested=true
		return true
	if role in DriverPanel.DIALS or role in DriverPanel.BUTTONS:
		if panel.locked:
			status_text="В сетевом заезде регулировки зафиксированы"
			return true
		if not panel.adjust(role,step):return false
		equipment.press(role)
		status_text=panel.caption(role)+"   ·   "+panel.reading(role)
		if role==DriverPanel.RESET:status_text="Возвращены настройки со старта"
		if preview:status_text="В гараже   ·   "+status_text+"   ·   Только для проверки"
		return true
	if equipment.ve_panel:equipment.press(role)
	match role:
		"horn_switch":
			if not is_instance_valid(horn):
				horn=AudioStreamPlayer.new()
				horn.stream=Horn.horn_sample()
				add_child(horn)
			var gain:=float(audio_settings.get("master",.75))*float(audio_settings.get("ambient",.5))
			horn.volume_db=linear_to_db(maxf(.00001,gain))
			horn.pitch_scale=clampf(4.15/body_length,.85,1.08)
			horn.play()
			status_text="Звуковой сигнал"
		"lights_switch":
			switches.lights=not switches.lights
			status_text="Фары включены" if switches.lights else "Фары выключены"
		"wipers_switch":
			switches.wipers=(int(switches.wipers)+1)%3
			status_text=["Дворники выключены","Обычная скорость дворников","Быстрые дворники"][switches.wipers]
		"lamp_switch":
			switches.lamp=not switches.lamp
			status_text="Свет в салоне включён" if switches.lamp else "Свет в салоне выключен"
		"dim_switch":
			switches.dim=not switches.dim
			var tint:=Color(.43,.48,.54) if switches.dim else Color.WHITE
			dashboard.modulate=tint
			if is_instance_valid(auxiliary_dashboard): auxiliary_dashboard.modulate=tint
			instrument_clock=1.0
			auxiliary_clock=1.0
			status_text="Ночная подсветка приборов" if switches.dim else "Дневная подсветка приборов"
		"hazard_switch":
			switches.hazards=not switches.hazards
			button_time=.13
			status_text="Аварийка включена" if switches.hazards else "Аварийка выключена"
		"window_switch_left","window_switch_right":
			var target: String="window_left" if role.ends_with("left") else "window_right"
			switches[target]=1.0-float(switches[target])
			status_text=Keys.CONTROLS[role][0]+(" опускается" if switches[target] else " поднимается")
		_:return false
	return true

func focus_controls(camera: Camera3D, up: Vector3, weight: float) -> void:
	if not roles.has("horn_switch") or not roles.has(DriverPanel.BIAS):return
	var console:=Vector3.ZERO
	for role in DriverPanel.DIALS:console+=roles[role].node.global_position
	var hub: Vector3=roles.horn_switch.node.global_position
	var separate := not gauge_hits.is_empty()
	var center:=hub.lerp(console/3,.56 if separate else .43)
	# Keep the instrument cluster below the position/lap card when looking
	# down at the lower S1 shelf.
	# On the V12, glance over the raised shift knob in the forward slots.
	if separate: center += model.global_basis.y * (.198 if equipment.pv_panel else .165)
	camera.global_position+=model.global_basis*glance_offset*weight
	var target:=Basis.looking_at(center-camera.global_position,up)
	camera.global_basis=camera.global_basis.orthonormalized().slerp(target,weight)
	var glance_fov:=49.0 if separate else 58.0
	if equipment.pv_panel:glance_fov=62.0
	camera.fov=lerpf(camera.fov,glance_fov,weight)


func pick(camera: Camera3D,position: Vector2) -> String:
	return _hit(controls,camera,position)

func _hit(targets: Array,camera: Camera3D,position: Vector2) -> String:
	var origin:=camera.project_ray_origin(position)
	var direction:=camera.project_ray_normal(position)
	var closest:=INF
	var selected: String=""
	for control in targets:
		var node: Node3D=control[1]
		var inverse:=node.global_transform.affine_inverse()
		var hit=control[2].intersects_ray(inverse*origin,inverse.basis*direction)
		if hit is Vector3:
			var distance: float=origin.distance_to(node.global_transform*hit)
			if distance<closest:closest=distance;selected=control[0]
	return selected

func interact(camera: Camera3D,position: Vector2,step:=0) -> bool:
	var role:=pick(camera,position)
	return activate(role,step) if not role.is_empty() else false

func mouse_action(camera: Camera3D,event: InputEventMouseButton) -> bool:
	match event.button_index:
		MOUSE_BUTTON_LEFT: return interact(camera,event.position)
		MOUSE_BUTTON_WHEEL_UP: return interact(camera,event.position,1)
		MOUSE_BUTTON_WHEEL_DOWN: return interact(camera,event.position,-1)
	return false

func hint(camera: Camera3D,position: Vector2,settings: Dictionary) -> String:
	var role:=pick(camera,position)
	if role=="ignition_switch":
		var title:="Выключить питание" if powered else "Включить питание"
		if not equipment.ve_panel:title="Заглушить двигатель" if powered else "Запустить двигатель"
		return Keys.hint(role,settings,title)
	if role.is_empty() and not gauge_hits.is_empty():
		var gauge := _hit(gauge_hits,camera,position)
		if not gauge.is_empty(): return linkage.legend(gauge)
	if role in DriverPanel.DIALS or role in DriverPanel.BUTTONS:
		var title:=Keys.hint(role,settings,panel.caption(role))
		if panel.locked: return title+"\nФиксированные настройки сетевой гонки"
		return title+"\n"+panel.reading(role)+"   ·   "+panel.help(role)
	return Keys.hint(role,settings)

func shutdown() -> void:
	if disposed:return
	disposed=true
	if blades:
		blades.release()
		blades=null
	linkage=null
	for geometry in owner_layers:
		if is_instance_valid(geometry):geometry.layers=owner_layers[geometry]
	owner_layers.clear()
	for entry in roles.values():
		if is_instance_valid(entry.node):entry.node.transform=entry.base
		if entry.has("original_material") and is_instance_valid(entry.face):
			entry.face.material_override=entry.original_material
			entry.face.layers=entry.original_layers
	for entry in modified_surfaces:
		if is_instance_valid(entry.mesh):entry.mesh.set_surface_override_material(entry.surface,entry.original)
	if trim:
		trim.release()
		trim=null
	if is_instance_valid(horn): horn.stop()
	equipment.release()
	controls.clear()
	gauge_hits.clear()
	for viewport in viewports:viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	for child in get_children():child.queue_free()
	display_materials.clear()
	mirror_sky=null
	sky_source=null
	last_display_gain=Vector2.ZERO
	viewports.clear();mirrors.clear();headlights.clear();roles.clear();modified_surfaces.clear()
	window_surfaces.clear()
	auxiliary_view=null;auxiliary_dashboard=null
	lamp_materials.clear();headlight_materials.clear();hazard_materials.clear()

func _exit_tree() -> void:shutdown()
