extends RefCounted
## Metres, +Y up, +Z forward, +X driver-left. Presentation never edits physics.
## Sprung-body presentation uses existing native acceleration without changing forces.
## Authored hardpoints add rigid-link closure; other rigs retain basic corner travel.
const VisualChassis=preload("res://scripts/presentation/visual_chassis.gd")
const RenderedRoad=preload("res://scripts/presentation/rendered_road.gd")
const TAGS := ["fl","fr","rl","rr"]
const POINT_FIELDS := ["hub","ball_joint","arm_front_mount","arm_rear_mount","strut_top","strut_bottom","inner","outer","wheel_mount","chassis_mount","bar_pivot","bar_joint","lever_axis","lever_joint","lever_hub","lever_eye","rest_start","rest_end"]

static func _contract(model: Node3D) -> Dictionary:
	var node := _contract_node(model)
	if node==null: return {}
	var extras=node.get_meta("extras",{})
	var data=node.get_meta("vehicle_geometry",extras.get("vehicle_geometry",{}) if extras is Dictionary else {})
	return data.duplicate(true)

static func _contract_node(model: Node3D) -> Node3D:
	for node in [model]+model.find_children("*","Node3D",true,false):
		var extras=node.get_meta("extras",{})
		var data=node.get_meta("vehicle_geometry",extras.get("vehicle_geometry",{}) if extras is Dictionary else {})
		if data is Dictionary and not data.is_empty(): return node
	return null

static func resolve(model: Node3D, spec: Dictionary) -> Dictionary:
	var body: Dictionary=spec.get("body",{})
	var phys: Dictionary=spec.get("phys",{})
	var source := _contract(model)
	var wb := float(phys.get("wb",2.5))
	var radius := float(body.get("wheelR",0.33))
	# Legacy pivots support a bounded basic rig; these limits do not claim authored hardpoints.
	var data := {"schema_version":1,"wheelbase":wb,"track":float(body.get("track",1.6)),"wheel_radius":radius,"wheel_width":0.258,"axles_z":[wb*0.5,-wb*0.5],"wheel_center_y":radius,"steer_limit_deg":float(phys.get("steer",49)),"suspension_jounce":0.065,"suspension_rebound":0.055}
	data.merge(source,true)
	data.authored=not source.is_empty()
	return data

static func _expected_center(geometry: Dictionary,tag: String) -> Vector3:
	var front:=tag.begins_with("f")
	var track:float=geometry.track if front else geometry.get("rear_track",geometry.track)
	return Vector3(track*0.5*(1.0 if tag.ends_with("l") else -1.0),float(geometry.wheel_center_y),float(geometry.axles_z[0 if front else 1]))

static func expected_centers(geometry: Dictionary) -> Dictionary:
	var centers := {}
	for tag in TAGS:
		centers[tag]=_expected_center(geometry,tag)
	return centers

static func _relative(node: Node3D, model: Node3D) -> Transform3D:
	var transform := Transform3D.IDENTITY
	var current: Node=node
	while current!=model and current is Node3D:
		transform=current.transform*transform
		current=current.get_parent()
	return transform

static func bounds(model: Node3D, subtree: Node3D = null) -> AABB:
	var origin: Node3D=model if subtree==null else subtree
	var result := AABB()
	var first := true
	for node in [origin]+origin.find_children("*","MeshInstance3D",true,false):
		if not node is MeshInstance3D or node.mesh==null: continue
		if not _source_visible(node,model): continue
		var relative:=_relative(node,model)
		var box: AABB=relative*node.get_aabb()
		# Material batches can be expressed in the frame of their first part.
		# Rotating the enclosing box can put its empty corners under the road.
		# Measure those oblique meshes from their actual imported vertices.
		var basis:=relative.basis.orthonormalized()
		if not (_axis_aligned(basis.x) and _axis_aligned(basis.y) and _axis_aligned(basis.z)):
			var first_point:=true
			for surface in node.mesh.get_surface_count():
				var points: PackedVector3Array=node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
				for point in points:
					var actual:=relative*point
					box=AABB(actual,Vector3.ZERO) if first_point else box.expand(actual)
					first_point=false
		result=box if first else result.merge(box)
		first=false
	return result

static func _axis_aligned(axis: Vector3) -> bool:
	var absolute:=axis.abs()
	return absolute.is_equal_approx(Vector3.RIGHT) or absolute.is_equal_approx(Vector3.UP) or absolute.is_equal_approx(Vector3.BACK)

static func _source_visible(node: Node, model: Node) -> bool:
	var current: Node=node
	while current!=null:
		var extras=current.get_meta("extras",{})
		if not bool(current.get_meta("source_visible",extras.get("source_visible",true) if extras is Dictionary else true)): return false
		if current==model: break
		current=current.get_parent()
	return true

static func validate(model: Node3D, spec: Dictionary) -> Dictionary:
	var geometry := resolve(model,spec)
	var errors: Array=[]
	var checks := 0
	if geometry.authored:
		var source := _contract(model)
		for field in ["schema_version","wheelbase","track","wheel_radius","wheel_width","axles_z","wheel_center_y","steer_limit_deg","suspension_jounce","suspension_rebound"]:
			checks+=1
			if not source.has(field): errors.append("Incomplete source geometry contract: "+field)
	if not model.basis.is_equal_approx(Basis.IDENTITY) or model.position.length()>0.0001: errors.append("Imported root must retain native metre scale, origin and axes")
	checks+=1
	if int(geometry.schema_version)!=1: errors.append("Unsupported vehicle geometry schema")
	checks+=1
	for pair in [["wheelbase",spec.get("phys",{}).get("wb",2.5)],["track",spec.get("body",{}).get("track",1.6)],["wheel_radius",spec.get("body",{}).get("wheelR",0.33)],["steer_limit_deg",spec.get("phys",{}).get("steer",49)]]:
		checks+=1
		if absf(float(geometry[pair[0]])-float(pair[1]))>0.0001: errors.append("Source/native physics mismatch: "+str(pair[0]))
	if not geometry.axles_z is Array or geometry.axles_z.size()!=2:
		errors.append("axles_z must contain front and rear axle positions")
		return {"geometry":geometry,"checks":checks+1,"errors":errors,"bounds":bounds(model)}
	checks+=1
	if absf(float(geometry.axles_z[0])-float(geometry.axles_z[1])-float(geometry.wheelbase))>0.0001: errors.append("Axle spacing does not match the wheelbase")
	if float(geometry.wheel_radius)<=0.0 or float(geometry.wheel_width)<=0.0 or float(geometry.track)<=0.0: errors.append("Wheel dimensions must be positive metres")
	if float(geometry.suspension_jounce)<0.0 or float(geometry.suspension_rebound)<0.0: errors.append("Suspension limits must be positive distances")
	var centers := expected_centers(geometry)
	for tag in TAGS:
		var pivot := model.find_child("wheel_"+tag,true,false) as Node3D
		var spin := model.find_child("wheel_spin_"+tag,true,false) as Node3D
		checks+=1
		if pivot==null or spin==null:
			errors.append("Missing native steering/spin pivot: "+tag)
			continue
		checks+=5
		if _relative(pivot,model).origin.distance_to(centers[tag])>0.0001: errors.append("Wheel pivot differs from authored center: "+tag)
		if not pivot.is_ancestor_of(spin): errors.append("Spin pivot must follow its own steering/suspension pivot: "+tag)
		if _relative(spin,model).origin.distance_to(centers[tag])>0.0001: errors.append("Wheel spin axis does not pass through axle center: "+tag)
		if _relative(pivot,model).basis.y.distance_to(Vector3.UP)>0.0001: errors.append("Steering axis must be native +Y: "+tag)
		if _relative(spin,model).basis.x.distance_to(Vector3.RIGHT)>0.0001: errors.append("Rolling axis must be native +X: "+tag)
		if geometry.authored:
			checks+=2
			var wheel_bounds := bounds(model,spin)
			if absf(wheel_bounds.size.y-float(geometry.wheel_radius)*2.0)>0.035 or absf(wheel_bounds.size.z-float(geometry.wheel_radius)*2.0)>0.035: errors.append("Imported tyre diameter differs from native rolling radius: "+tag)
			var tyre_width: float=geometry.wheel_width if tag.begins_with("f") else geometry.get("rear_wheel_width",geometry.wheel_width)
			if absf(wheel_bounds.size.x-tyre_width)>0.045: errors.append("Imported tyre width differs from source contract: "+tag)
	var box := bounds(model)
	checks+=2
	if box.position.y< -0.025: errors.append("Visible imported geometry extends below the ground plane")
	if box.size.z<3.0 or box.size.z>7.0 or box.size.x<1.0 or box.size.x>3.5: errors.append("Imported vehicle bounds do not use the native metre scale")
	return {"geometry":geometry,"checks":checks,"errors":errors,"bounds":box}

# The automatic mesh simplifier can remove an entire sector of a smooth tyre.
# Resample the imported casing profile around the axle for its distant LOD.
# This references existing vertices (including normals and UVs) in the same draw.
static func _tread_lod_indices(points: PackedVector3Array, frame: Transform3D, radius: float, half_width: float) -> PackedInt32Array:
	const SEGMENTS := 32
	var profile := [Vector2(-1.0, .77), Vector2(-1.0, .90), Vector2(-.33, 1.0),
			Vector2(.33, 1.0), Vector2(1.0, .90), Vector2(1.0, .77)]
	var selected := PackedInt32Array()
	var errors := PackedFloat32Array()
	selected.resize(SEGMENTS * profile.size())
	selected.fill(-1)
	errors.resize(selected.size())
	errors.fill(INF)
	for i in points.size():
		var vertex := frame * points[i]
		var angle := atan2(vertex.z, vertex.y)
		var sector := posmod(roundi(angle * SEGMENTS / TAU), SEGMENTS)
		var direction := Vector2.from_angle(sector * TAU / SEGMENTS)
		for j in profile.size():
			var target := Vector3(profile[j].x * half_width, direction.x * profile[j].y * radius, direction.y * profile[j].y * radius)
			# Keep the two tread rings on the rolling radius. On the decimated
			# S1 race tyre the closest point laterally can sit below the tread.
			var error := vertex.distance_squared_to(target)
			if profile[j].y==1.0:
				error -= .90 * (vertex.x-target.x) * (vertex.x-target.x)
				var radial_error := radius-Vector2(vertex.y,vertex.z).length()
				error += 8.0*radial_error*radial_error
			var slot: int = sector * profile.size() + j
			if error < errors[slot]:
				errors[slot] = error
				selected[slot] = i
	if selected.has(-1):
		return PackedInt32Array()
	var indices := PackedInt32Array()
	for i in SEGMENTS:
		var row := i * profile.size()
		var next := ((i + 1) % SEGMENTS) * profile.size()
		for j in profile.size() - 1:
			indices.append_array(PackedInt32Array([selected[row+j], selected[row+j+1], selected[next+j+1],
					selected[row+j], selected[next+j+1], selected[next+j]]))
	return indices

static func _preserve_tyre_lod(spin: Node3D, radius: float) -> void:
	# The rally tyre has its own authored tread LOD, including individual blocks.
	if spin.find_child("rally-tread-lod*", true, false) != null:
		return
	for part: MeshInstance3D in spin.find_children("*", "MeshInstance3D", true, false):
		var source := part.mesh as ArrayMesh
		if source == null or source.get_surface_count() != 1 or not _source_visible(part, spin):
			continue
		if source.has_meta("native_tyre_casing"):
			return
		var frame := _relative(part, spin)
		var box := frame * source.get_aabb()
		if box.size.x < .4 * radius or box.size.y < 1.96 * radius or box.size.z < 1.96 * radius:
			continue
		if source.surface_get_array_index_len(0) < 600:
			continue
		var variants: Dictionary = source.get_meta("native_tyre_lods", {})
		var key := [frame, radius]
		if variants.has(key):
			part.mesh = variants[key]
			return
		var surface := RenderingServer.mesh_get_surface(source.get_rid(), 0)
		var lods: Array = surface.get("lods", [])
		if lods.is_empty():
			continue
		var arrays := source.surface_get_arrays(0)
		var indices := _tread_lod_indices(arrays[Mesh.ARRAY_VERTEX], frame, radius, box.size.x * .5)
		if indices.is_empty():
			continue
		var levels := {}
		# Keep the intermediate imported surface. Replace only the coarse levels
		# where progressively deleting wheel sectors breaks contact as it rolls.
		if lods.size() > 1:
			var first_lod: PackedByteArray = lods[0].index_data
			var stride := 2 if source.surface_get_array_len(0) <= 65536 else 4
			var imported := PackedInt32Array()
			imported.resize(first_lod.size() / stride)
			for i in imported.size():
				imported[i] = first_lod.decode_u16(i*stride) if stride == 2 else first_lod.decode_u32(i*stride)
			levels[float(lods[0].edge_length)] = imported
		levels[float(lods[mini(1, lods.size()-1)].edge_length)] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], levels,
				source.surface_get_format(0) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		mesh.surface_set_material(0, source.surface_get_material(0))
		mesh.surface_set_name(0, source.surface_get_name(0))
		mesh.resource_name = source.resource_name
		mesh.set_meta("native_tyre_casing", true)
		variants[key] = mesh
		source.set_meta("native_tyre_lods", variants)
		part.mesh = mesh
		return

# Decode immutable Blender metadata once. Keep the public entry dictionaries
# (the rigid render batch and workshop refer to the same solved pose).
# This cache is per binding, never shared by two instances of a car.
class Link:
	enum Part { ROD, LOWER, UPPER, SPRING, CARRIER, AXLE, RACK, BAR_ARM, BAR_LINK }
	var part:=Part.ROD
	var tag:String
	var steer:=false
	var driveshaft:=false
	var axial:=false
	var guided:=false
	var ratio:=1.
	var rest_wheel:Vector3
	var rest_chassis:Vector3
	var rest_direction:Vector3
	var strut_top:Vector3
	var bottom:Vector3
	var wheel_projection:float
	var chassis_projection:float
	var lever: String
	var length:float
	var node:Node3D
	var base:Transform3D
	var entry:Dictionary
	var data:Dictionary

	func _init(binding:Dictionary, geometry:Dictionary):
		entry=binding
		data=entry.data
		node=entry.node
		base=entry.base
		tag=data.get("wheel_tag","")
		match data.native_motion:
			"rear_axle_beam": part=Part.AXLE
			"steering_rack": part=Part.RACK
			"wheel_carrier": part=Part.CARRIER
			"anti_roll_arm": part=Part.BAR_ARM
			"anti_roll_link": part=Part.BAR_LINK
			"damper_body","spring_seat_lower","plunge_shaft_outer": part=Part.LOWER
			"damper_rod","spring_seat_upper","plunge_shaft_inner": part=Part.UPPER
			"spring": part=Part.SPRING
		if part>Part.SPRING:return
		if not entry.has("rest_length") or not entry.has("manufactured_length"):
			tag=""
			return
		steer=data.get("steer_follows",false)
		driveshaft=data.native_motion in ["plunge_shaft_inner","plunge_shaft_outer"]
		axial=part!=Part.ROD
		lever=data.get("lever_part","")
		ratio=data.get("wheel_motion_ratio",1.)
		rest_wheel=data.wheel_mount
		rest_chassis=data.chassis_mount
		rest_direction=entry.rest_direction
		length=entry.manufactured_length
		if data.has("wheel_motion_ratio") or not (tag.begins_with("f") or data.get("strut_gaiter",false)):return
		if data.native_motion not in ["spring","spring_seat_lower","spring_seat_upper"]:return
		var pins:Dictionary=geometry.get("corners",{}).get(tag,{})
		if not pins.has("strut_top") or not pins.has("strut_bottom"):return
		strut_top=pins.strut_top
		bottom=pins.strut_bottom
		var axis:=(strut_top-bottom).normalized()
		wheel_projection=(rest_wheel-bottom).dot(axis)
		chassis_projection=(rest_chassis-strut_top).dot(axis)
		guided=true

static func bind(model: Node3D, spec: Dictionary) -> Dictionary:
	var coordinate_frame := _contract_node(model)
	if coordinate_frame!=null: model=coordinate_frame
	var state := {"model":model,"base":model.transform,"geometry":resolve(model,spec),"corners":{},"steering":model.find_child("cockpit_steering",true,false),"shell":model.find_child("Shell",true,false),"driver":[],"pads":[],"links":[],"max_constraint_residual":0.0,"rack_travel":0.0,"pose_targets":{},"steering_reachable":true,"unreachable_steering_frames":0,"body_pose_scale":1.0,"body_pose_reachable":true}
	state.samples=preload("res://scripts/presentation/vehicle_samples.gd").new()
	state.motion=null
	state.kinematics=[]
	state.chassis=VisualChassis.create(spec)
	state.body_pitch=0.0
	state.body_roll=0.0
	state.body_drop=0.0
	var parent_frames := {}
	for group in ["corners","steering_hardpoints"]:
		for points in state.geometry.get(group,{}).values(): _cache_vectors(points)
	for tag in TAGS:
		var pivot := model.find_child("wheel_"+tag,true,false) as Node3D
		var spin := model.find_child("wheel_spin_"+tag,true,false) as Node3D
		if spin: _preserve_tyre_lod(spin, float(state.geometry.wheel_radius))
		var model_base := _relative(pivot,model) if pivot else Transform3D.IDENTITY
		state.corners[tag]={"pivot":pivot,"spin":spin,"base":pivot.transform if pivot else Transform3D.IDENTITY,"model_base":model_base,"model_base_inverse":model_base.affine_inverse(),"parent_frame":_parent_frame(pivot,model,parent_frames) if pivot else {},"spin_base":spin.transform if spin else Transform3D.IDENTITY,"phase":0.0,"travel":0.0,"road_cache":{}}
	# The rally blade and fastback lip follow the setup angle. Only active-aero
	# vehicles vary wing_angle dynamically in the driving simulation.
	if (spec.get("activeAero",false) or spec.get("id") in ["kerbside","cinder","stratos","apex-gt"]) and state.shell:
		var wing := state.shell.get_node_or_null("active_wing") as Node3D
		if wing and (wing.has_node("PV05Wing") or wing.has_node("KT06Wing") or wing.has_node("CN07Wing") or wing.has_node("SR09Wing") or wing.has_node("GT10Wing")):state.active_wing=wing
	var coils: String={"apex-gt":"GT10Coil_","stratos":"SR09Coil_","volt":"VE08Coil_","cinder":"CN07Coil_","kerbside":"KT06Coil_"}.get(spec.get("id",""),"")
	if not coils.is_empty() and state.shell and state.shell.has_node(coils+"fl"):
		state.coils={}
		for tag in TAGS:state.coils[tag]=state.shell.get_node(coils+tag)
	if state.steering: state.steering_base=state.steering.transform
	for node in model.find_children("*","Node3D",true,false):
		var extras=node.get_meta("extras",{})
		if str(node.get_meta("native_role",extras.get("native_role","") if extras is Dictionary else ""))=="driver_figure": state.driver.append(node)
		if extras is Dictionary and extras.get("native_motion","")=="brake_pad": state.pads.append({"node":node,"base":node.transform,"side":float(extras.get("side",1.0)),"stroke":clampf(float(extras.get("stroke",0.001)),0.0,0.003)})
		if extras is Dictionary and extras.get("native_motion","") in ["suspension_link","damper_body","damper_rod","spring","spring_seat_lower","spring_seat_upper","wheel_carrier","rear_axle_beam","steering_rack","anti_roll_arm","anti_roll_link","plunge_shaft_inner","plunge_shaft_outer"]:
			var data: Dictionary=extras.duplicate(true)
			_cache_vectors(data)
			var entry := {"node":node,"base":_relative(node,model),"parent_frame":_parent_frame(node,model,parent_frames),"data":data}
			if data.has("rest_start") and data.has("rest_end"):
				var segment: Vector3=data.rest_end-data.rest_start
				entry.manufactured_length=segment.length()
				entry.rest_segment_direction=segment.normalized()
				entry.rest_midpoint_offset=entry.base.origin-(data.rest_start+data.rest_end)*0.5
			if data.has("chassis_mount") and data.has("wheel_mount"):
				var strut_axis: bool=str(data.native_motion) in ["damper_body","damper_rod","spring","spring_seat_lower","spring_seat_upper","plunge_shaft_inner","plunge_shaft_outer"]
				var rest_axis: Vector3=data.chassis_mount-data.wheel_mount if strut_axis else data.wheel_mount-data.chassis_mount
				entry.rest_length=maxf(0.00001,rest_axis.length())
				entry.rest_direction=rest_axis/float(entry.rest_length)
				entry.base_wheel_offset=entry.base.origin-data.wheel_mount
			state.links.append(entry)
			state.kinematics.append(Link.new(entry,state.geometry))
	return state

static func _cache_vectors(points: Dictionary) -> void:
	for field in POINT_FIELDS:
		if points.has(field): points[field]=_vector(points[field])

static func _parent_frame(node: Node3D, model: Node3D, frames: Dictionary) -> Dictionary:
	var parent := node.get_parent() as Node3D
	if frames.has(parent): return frames[parent]
	var chain: Array=[]
	var current := parent
	while current!=model and current!=null:
		chain.append({"node":current,"base":current.transform})
		current=current.get_parent() as Node3D
	var frame := {"parent":parent,"chain":chain,"inverse":_relative(parent,model).affine_inverse() if parent!=null else Transform3D.IDENTITY}
	frames[parent]=frame
	return frame

static func _parent_inverse(frame: Dictionary, model: Node3D) -> Transform3D:
	# Imported grouping frames normally remain static. Check exact transforms;
	# an animated ancestor retains the original live model-relative calculation.
	for ancestor in frame.chain:
		if ancestor.node.transform!=ancestor.base: return _relative(frame.parent,model).affine_inverse()
	return frame.inverse

static func _number(vehicle, key: String, fallback: float = 0.0) -> float:
	var value=vehicle.get(key)
	return float(value) if value is float or value is int else fallback

static func reset_visual_pose(state:Dictionary)->void:
	if state.has("chassis"):state.chassis=VisualChassis.create(state.chassis.spec)
	if is_instance_valid(state.get("model")):state.model.transform=state.base
	state.body_pitch=0.0;state.body_roll=0.0;state.body_drop=0.0
	for corner:Dictionary in state.get("corners",{}).values():
		if is_instance_valid(corner.get("pivot")):corner.pivot.transform=corner.base
		corner.travel=0.0
		corner.get("road_cache",{}).clear()

static func ground_carrier(carrier:Node3D,state:Dictionary,vehicle,track,phase:float=0.)->void:
	if not is_instance_valid(carrier):return
	state.placement_changed=false
	if vehicle is Object:
		var revision:=int(vehicle.get_meta("visual_placement",0))
		if state.has("placement_revision")and state.placement_revision!=revision:
			reset_visual_pose(state)
			state.placement_changed=true
		state.placement_revision=revision
	var position=vehicle.get("pos")
	if not position is Vector3:return
	var yaw:=_number(vehicle,"yaw")
	# Resolve the same sub-tick pose for the visible car, wheel contacts and
	# chase rig. Ghosts already have a pose interpolated by the network feed.
	# Do this before sampling the road, without writing into the simulation.
	var in_valley:bool=track is NativeTrack and track.mode=="roam"
	state.motion=state.samples.at_phase(vehicle,phase) if vehicle is NativeVehicle and state.has("samples") else null
	var motion=state.motion
	if motion:
		position=motion.pos
		yaw=motion.yaw
		state.placement_changed=state.placement_changed or state.samples.snapped
		state.samples.snapped=false
	elif phase>0. and vehicle is NativeVehicle and not vehicle.ghost and not (in_valley and vehicle.remote) and not state.placement_changed:
		position.x+=vehicle.vx*phase
		position.z+=vehicle.vz*phase
		yaw+=vehicle.omega*phase
		if in_valley:position.y+=vehicle.ride_velocity*phase
	# Only assign the final carrier transform. An intermediate pose dirties
	# every child (the meshes, lights and every wheel) twice.
	if (in_valley or motion!=null) and vehicle is NativeVehicle:
		var shell=vehicle.dynamics.shell
		var pose:Transform3D=shell.body_pose(position,yaw,motion.pitch if motion else vehicle.g_pitch,motion.lean if motion else vehicle.g_roll)
		if in_valley and (phase>0. or motion!=null) and not vehicle.ghost and vehicle.dynamics.landing_time>0.:
			pose.origin.y+=maxf(0.,shell.terrain_depth(track,pose))
		carrier.global_transform=pose
	elif track==null or in_valley:
		carrier.global_transform=Transform3D(Basis.from_euler(Vector3(_number(vehicle,"g_pitch"),-yaw,_number(vehicle,"g_roll"))),position)
	if track==null:return
	# In the valley the sprung pose also includes jumps and contact with
	# the floor. Grounding to a ribbon here would pull the body back down.
	if in_valley or motion!=null:
		state.chassis.support_height=position.y
		state.road_height=position.y
		state.chassis.road_speed=vehicle.ride_velocity if in_valley else vehicle.dynamics.vertical
		return
	var heading:=Basis(Vector3.UP,-yaw)
	var surface=vehicle.get("surface")
	var hint:=int(surface.get("index",-1)) if surface is Dictionary else -1
	var heights:={}
	var points:={}
	for tag in TAGS:
		var corner:Dictionary=state.corners[tag]
		if not is_instance_valid(corner.pivot):continue
		var point:Vector3=state.base*corner.model_base.origin
		points[tag]=point
		var world:Vector3=position+heading*point
		heights[tag]=RenderedRoad.height(track,world.x,world.z,hint,corner.road_cache)
	if heights.size()!=4:
		carrier.global_transform=Transform3D(Basis.from_euler(Vector3(_number(vehicle,"g_pitch"),-yaw,_number(vehicle,"g_roll"))),position)
		return
	var front:float=(float(heights.fl)+float(heights.fr))*0.5
	var rear:float=(float(heights.rl)+float(heights.rr))*0.5
	var left:float=(float(heights.fl)+float(heights.rl))*0.5
	var right:float=(float(heights.fr)+float(heights.rr))*0.5
	var pitch:=-atan2(front-rear,float(state.geometry.wheelbase))
	var lean:=atan2(left-right,float(state.geometry.track))
	var basis:=heading*Basis.from_euler(Vector3(pitch,0.0,lean))
	var support:=0.0
	for tag in TAGS:support+=float(heights[tag])+float(state.geometry.wheel_radius)-(basis*points[tag]).y
	position.y=support*0.25
	carrier.global_transform=Transform3D(basis,position)
	state.chassis.support_height=position.y
	state.road_height=position.y
	var vx=vehicle.get("vx")
	var vz=vehicle.get("vz")
	if (vx is float or vx is int) and (vz is float or vz is int):
		# Native poses repeat above 60Hz; differentiate physical road velocity instead
		# of treating each repeated render position as a suspension impact.
		state.chassis.road_speed=-(basis.y.x*float(vx)+basis.y.z*float(vz))/maxf(0.2,basis.y.y)

static func _body_transform(base: Transform3D, angles: Vector3, drop: float, amount: float) -> Transform3D:
	return Transform3D(base.basis*Basis.from_euler(angles*amount),base.origin-Vector3.UP*drop*amount)

static func _body_travels(state: Dictionary, pose: Transform3D, parent: Transform3D, targets: Dictionary) -> Dictionary:
	var world := parent*pose
	var denominator := maxf(0.2,world.basis.y.y)
	var values := {}
	for tag in targets:
		var corner: Dictionary=state.corners[tag]
		values[tag]=(float(targets[tag])-(world*corner.model_base.origin).y)/denominator
	return values

static func _travels_fit(values: Dictionary, geometry: Dictionary) -> bool:
	for value in values.values():
		if float(value)< -float(geometry.suspension_rebound)-0.00000001 or float(value)>float(geometry.suspension_jounce)+0.00000001: return false
	return true

static func _surface_y(vehicle,track,tag:String,point:Vector3,hint:int,cache:Dictionary)->float:
	if track is NativeTrack and track.mode=="roam" and vehicle is NativeVehicle:
		return vehicle.rolling_height(TAGS.find(tag),Vector2(point.x,point.z))
	return RenderedRoad.height(track,point.x,point.z,hint,cache)

static func _fit_body_pose(state: Dictionary, vehicle, track, road_hint: int = -1, pose:Dictionary={}) -> void:
	var model: Node3D=state.model
	var base: Transform3D=state.base
	var angles := Vector3(float(pose.pitch) if pose.has("pitch") else _number(vehicle,"pitch"),0.0,float(pose.roll) if pose.has("roll") else -_number(vehicle,"roll")*0.9)
	var drop := float(pose.drop) if pose.has("drop") else _number(vehicle,"body_drop")
	var parent_node := model.get_parent() as Node3D
	var parent := parent_node.global_transform if parent_node else Transform3D.IDENTITY
	var neutral := parent*base
	var desired := _body_transform(base,angles,drop,1.0)
	var posed := parent*desired
	var denominator:=maxf(0.2,posed.basis.y.y)
	var geometry:Dictionary=state.geometry
	var low_stop:=-float(geometry.suspension_rebound)-0.00000001
	var high_stop:=float(geometry.suspension_jounce)+0.00000001
	var fits:=true
	var targets:Dictionary=state.pose_targets
	targets.clear()
	for tag in TAGS:
		var corner: Dictionary=state.corners[tag]
		if not is_instance_valid(corner.pivot): continue
		var point: Vector3=neutral*corner.model_base.origin
		var height:=point.y
		if track!=null:
			height=_surface_y(vehicle,track,tag,point,road_hint,corner.road_cache)+float(geometry.wheel_radius)
		targets[tag]=height
		var hub:Vector3=posed*corner.model_base.origin
		var travel:=(height-hub.y)/denominator
		if travel<low_stop or travel>high_stop:fits=false
	state.body_pose_scale=1.0
	state.body_pose_reachable=true
	# Most frames are inside the hard stops. Only construct the extra
	# travel dictionaries when a constrained pose actually needs solving.
	if fits:
		model.transform=desired
		return
	var neutral_travels := _body_travels(state,base,parent,targets)
	if not _travels_fit(neutral_travels,state.geometry):
		state.body_pose_reachable=false
		state.body_pose_scale=0.0
		model.transform=base
		# The carrier samples level hubs first. At a sharp kerb its tilt can
		# put one hub on a different triangle. Refit the visual support plane
		# to the four measured heights only if all four hard stops then fit.
		if track is NativeTrack and track.mode!="roam" and neutral_travels.size()==4:
			var front:float=(neutral_travels.fl+neutral_travels.fr)*.5
			var rear:float=(neutral_travels.rl+neutral_travels.rr)*.5
			var left:float=(neutral_travels.fl+neutral_travels.rl)*.5
			var right:float=(neutral_travels.fr+neutral_travels.rr)*.5
			var slope:=Vector3(-atan2(front-rear,geometry.wheelbase),0.,atan2(left-right,geometry.track))
			var fit:=_body_transform(base,slope,-(front+rear)*.5,1.)
			var centre:=Vector3(0.,geometry.wheel_center_y,0.)
			fit.origin+=base.basis*centre-fit.basis*centre
			if _travels_fit(_body_travels(state,fit,parent,targets),geometry):
				model.transform=fit
				state.body_pose_reachable=true
		return
	var target_travels := _body_travels(state,desired,parent,targets)
	var amount := 1.0
	for tag in target_travels:
		var start := float(neutral_travels[tag])
		var end := float(target_travels[tag])
		if end>float(state.geometry.suspension_jounce): amount=minf(amount,(float(state.geometry.suspension_jounce)-start)/maxf(0.000000001,end-start))
		if end< -float(state.geometry.suspension_rebound): amount=minf(amount,(-float(state.geometry.suspension_rebound)-start)/minf(-0.000000001,end-start))
	# A conservative angular margin normally avoids iterative fitting; a bounded
	# fallback handles unusual road poses without modifying force-state telemetry.
	if angles.length_squared()>0.000000001: amount*=0.998
	amount=clampf(amount,0.0,1.0)
	desired=_body_transform(base,angles,drop,amount)
	if not _travels_fit(_body_travels(state,desired,parent,targets),state.geometry):
		var low := 0.0
		var high := amount
		for iteration in range(18):
			var middle := (low+high)*0.5
			if _travels_fit(_body_travels(state,_body_transform(base,angles,drop,middle),parent,targets),state.geometry): low=middle
			else: high=middle
		amount=low
		desired=_body_transform(base,angles,drop,amount)
	state.body_pose_scale=amount
	model.transform=desired

static func apply(state: Dictionary, vehicle, delta: float, track = null, solve_links := true) -> void:
	var model: Node3D=state.model
	if not is_instance_valid(model): return
	var geometry: Dictionary=state.geometry
	var motion=state.get("motion")
	var steer:float=motion.steer if motion else _number(vehicle,"steer")
	var dt := clampf(delta,0.0,0.1)
	var solve_hubs:bool=geometry.authored and geometry.has("corners") and geometry.has("steering_hardpoints")
	var surface=vehicle.get("surface")
	# Physics already tracks the current route segment, including at crossings.
	# Reuse its bounded nearest search for the nearby presentation wheel samples.
	var road_hint := int(surface.get("index",-1)) if surface is Dictionary else -1
	var pose:Dictionary
	if motion:
		# The carrier already holds the supported rigid pose, including flight
		# and inversion. Do not ground the hull a second time on the ribbon.
		model.transform=state.base
		state.body_pose_scale=1.
		state.body_pose_reachable=true
		pose={"pitch":0.,"roll":0.,"drop":0.}
	else:
		pose=VisualChassis.update(state.chassis,vehicle,dt,geometry)
		_fit_body_pose(state,vehicle,track,road_hint,pose)
	state.body_pitch=float(pose.pitch)*float(state.body_pose_scale)
	state.body_roll=float(pose.roll)*float(state.body_pose_scale)
	state.body_drop=float(pose.drop)*float(state.body_pose_scale)
	if float(state.body_pose_scale)<0.999 and bool(state.chassis.initialized):
		state.chassis.q=Vector3(state.body_pitch,state.body_roll,state.body_drop)
		state.chassis.velocity=Vector3.ZERO
	# Pivot/spin nodes are descendants. Their motion cannot move the body.
	var body_world := model.global_transform if model.is_inside_tree() else model.transform
	for index in TAGS.size():
		var tag: String = TAGS[index]
		var corner: Dictionary=state.corners[tag]
		var pivot: Node3D=corner.pivot
		if is_instance_valid(pivot):
			var travel := 0.0
			if motion:
				travel=motion.stroke[index]
				if motion.airborne or body_world.basis.y.y<.24:travel=-float(geometry.suspension_rebound)
				elif not vehicle.dynamics.free_drive and motion.load[index]>.04:
					var centre:Vector3=body_world*corner.model_base.origin
					var road:=_surface_y(vehicle,track,tag,centre,road_hint,corner.road_cache)
					travel=(road+float(geometry.wheel_radius)-centre.y)/maxf(.24,body_world.basis.y.y)
			elif track!=null:
				var point: Vector3=body_world*corner.model_base.origin
				var height:=_surface_y(vehicle,track,tag,point,road_hint,corner.road_cache)
				travel=(height+float(geometry.wheel_radius)-point.y)/maxf(0.2,body_world.basis.y.y)
			else:
				var neutral:Vector3=state.base*corner.model_base.origin
				var posed:Vector3=model.transform*corner.model_base.origin
				travel=neutral.y-posed.y
			if motion and corner.has("skins") and not corner.skins.is_empty():
				travel-=clampf(motion.load[index]*.008,0.,.016)
			corner.travel=clampf(travel,-float(geometry.suspension_rebound),float(geometry.suspension_jounce))
			if not solve_hubs:_fallback_pivot(corner,model,tag,steer)
			pivot.set_meta("native_travel",corner.travel)
		var spin: Node3D=corner.spin
		if is_instance_valid(spin):
			if motion:
				corner.phase=motion.angular[index]
			else:
				var rolling:float=vehicle.rolling_at(index) if vehicle is NativeVehicle else _number(vehicle,"forward_speed")
				corner.phase=fmod(float(corner.phase)-rolling*dt/maxf(0.001,float(geometry.wheel_radius)),TAU)
			spin.transform=Transform3D(Basis(Vector3.RIGHT,float(corner.phase))*corner.spin_base.basis,corner.spin_base.origin)
	var front_tilt:float=clampf(motion.camber.x,-.11,.06) if motion else 0.
	if solve_hubs: _apply_corner_kinematics(state,steer,true,front_tilt)
	if motion:
		for i in 4:
			var corner:Dictionary=state.corners[TAGS[i]]
			if not is_instance_valid(corner.pivot):continue
			var angle:float=clampf(motion.camber[i/2],-.11,.06)*(-1. if i%2==0 else 1.)
			# On an articulated front end the tie-rod solver has already
			# inclined the steering pickup and the complete upright together.
			if i>=2 or not solve_hubs or not state.steering_reachable:
				corner.pivot.rotate_object_local(Vector3.BACK,angle)
			if corner.has("skins"):
				var rate:=absf(vehicle.rolling_at(i))/maxf(.1,geometry.wheel_radius)
				preload("res://scripts/presentation/shell_trim.gd").patch(corner,motion.load[i],rate)
	if state.has("active_wing") and vehicle.get("wing_angle")!=null:
		state.active_wing.rotation.x=deg_to_rad(clampf(_number(vehicle,"wing_angle",10.0),0.,20.))
	if is_instance_valid(state.steering):
		state.steering.transform=state.steering_base
		state.steering.rotation.z=state.steering_base.basis.get_euler().z+steer*1.4
	for pad in state.pads:
		if is_instance_valid(pad.node):
			var sliding:Transform3D=pad.base
			sliding.origin.x+=float(pad.side)*clampf(_number(vehicle,"brake"),0.0,1.0)*float(pad.stroke)
			pad.node.transform=sliding
	if state.has("coils"): _compress_coils(state)
	if geometry.authored and solve_links: _apply_links(state)

static func _compress_coils(state: Dictionary) -> void:
	# Helices hang from the tower. The lower seat travels with the hub.
	for tag in TAGS:
		state.coils[tag].scale.y=maxf(.1,1.0-float(state.corners[tag].travel)/.120)

static func _vector(value) -> Vector3:
	if value is Vector3: return value
	return Vector3(float(value[0]),float(value[1]),float(value[2])) if value is Array and value.size()>=3 else Vector3.ZERO

static func fixture_pose(state: Dictionary, telemetry: Dictionary, delta: float, road_phase: float, running: bool, reduced_motion: bool = false) -> void:
	# NativeBench supplies a controlled road/load programme. This does not infer
	# a race force solution or invent telemetry for the driving simulation.
	var speed := float(telemetry.get("speedKmh",0.0))
	var steer := float(telemetry.get("steer",sin(road_phase*0.35)*0.06*minf(1.0,absf(speed)/8.0)))
	var proxy := {"steer":steer,"forward_speed":speed/3.6,"brake":float(telemetry.get("brake",0.0)),"pitch":0.0,"roll":0.0,"body_drop":0.0}
	apply(state,proxy,delta if running and not reduced_motion else 0.0)
	var geometry: Dictionary=state.geometry
	var load_value := clampf(float(telemetry.get("roadLoad",0.0)),0.0,2.0)
	for tag in TAGS:
		var corner: Dictionary=state.corners[tag]
		var offset := PI if tag in ["fr","rl"] else 0.0
		var travel := sin(road_phase+offset)*0.0325*load_value
		var measured=telemetry.get("wheel_travel",{})
		if measured is Dictionary and measured.has(tag):
			# Keep the live readings available even when bench animation is disabled.
			travel = 0.0 if reduced_motion else float(measured[tag])
		corner.travel=clampf(travel,-float(geometry.suspension_rebound),float(geometry.suspension_jounce))
		if is_instance_valid(corner.pivot):
			corner.pivot.transform=corner.base
			corner.pivot.position.y+=float(corner.travel)
			corner.pivot.set_meta("native_travel",corner.travel)
	_apply_corner_kinematics(state,steer)
	_apply_links(state)
	if state.has("coils"): _compress_coils(state)
	state.model.set_meta("native_pose_source","controlled_bench_road_input")

static func lower_arm_hub(geometry: Dictionary, tag: String, travel: float) -> Dictionary:
	if not geometry.get("corners",{}).has(tag): return {"reachable":false}
	var data: Dictionary=geometry.corners[tag]
	var rest := _vector(data.ball_joint)
	var a := _vector(data.arm_front_mount)
	var b := _vector(data.arm_rear_mount)
	var y := rest.y+travel
	var first := rest.distance_squared_to(a)-pow(y-a.y,2.0)
	var second := rest.distance_squared_to(b)-pow(y-b.y,2.0)
	var line := Vector2(b.x-a.x,b.z-a.z)
	var distance := line.length()
	if first<0.0 or second<0.0 or distance<0.00000001: return {"reachable":false}
	var along := (first-second+distance*distance)/(2.0*distance)
	var height_squared := first-along*along
	if height_squared< -0.000000001: return {"reachable":false}
	var height := sqrt(maxf(0.0,height_squared))
	var unit := line/distance
	var center := Vector3(a.x+along*unit.x,y,a.z+along*unit.y)
	var one := center+Vector3(-unit.y*height,0.0,unit.x*height)
	var two := center-Vector3(-unit.y*height,0.0,unit.x*height)
	var joint := one if one.distance_squared_to(rest)<two.distance_squared_to(rest) else two
	var shift := joint-rest
	var hub: Vector3=_expected_center(geometry,tag)+shift
	return {"reachable":true,"joint":joint,"hub":hub,"shift":shift}

# The hub, tie rod and inner mounting point do not move during a rack
# solve. Prepare them once for the Newton probes and any bracketing pass.
class TieRod:
	var solved_angle:float
	var x: float
	var dz: float
	var dy: float
	var lever: Vector3
	var length_sq: float

	func _init(hub: Vector3, inner: Vector3, arm: Vector3, length: float):
		x=float(hub.x)-float(inner.x)
		dz=float(hub.z)-float(inner.z)
		dy=float(hub.y)-float(inner.y)+float(arm.y)
		lever=arm
		length_sq=pow(length,2.0)

	func angle(rack: float)->float:
		# Keep rack arithmetic in scalar double precision for 1e-8 convergence.
		var dx:=x-rack
		var a := dx*lever.x+dz*lever.z
		var b := dx*lever.z-dz*lever.x
		var k := (length_sq-dx*dx-dz*dz-dy*dy-lever.x*lever.x-lever.z*lever.z)*0.5
		var denominator := sqrt(a*a+b*b)
		if denominator<0.0000000001 or absf(k)>denominator+0.0000000001: return INF
		var arc := acos(clampf(k/denominator,-1.0,1.0))
		var phase := atan2(b,a)
		var first := wrapf(phase-arc,-PI,PI)
		var second := wrapf(phase+arc,-PI,PI)
		return first if absf(first)<absf(second) else second

static func _rod(hub: Vector3, points: Dictionary, tilt:=0.)->TieRod:
	var lever:=_vector(points.outer)-_vector(points.hub)
	if tilt!=0.:lever=lever.rotated(Vector3.BACK,tilt)
	return TieRod.new(hub,_vector(points.inner),lever,float(points.length))

static func anti_roll_joint(pivot: Vector3, rest_joint: Vector3, upper: Vector3, link_length: float) -> Dictionary:
	var first := pow(rest_joint.y-pivot.y,2.0)+pow(rest_joint.z-pivot.z,2.0)
	var second := link_length*link_length-pow(upper.x-rest_joint.x,2.0)
	var line := Vector2(upper.y-pivot.y,upper.z-pivot.z)
	var distance := line.length()
	if second<0.0 or distance<0.00000001: return {"reachable":false}
	var along := (first-second+distance*distance)/(2.0*distance)
	var squared := first-along*along
	if squared< -0.000000001: return {"reachable":false}
	var height := sqrt(maxf(0.0,squared))
	var unit := line/distance
	var center := Vector3(rest_joint.x,pivot.y+along*unit.x,pivot.z+along*unit.y)
	var one := center+Vector3(0.0,-unit.y*height,unit.x*height)
	var two := center-Vector3(0.0,-unit.y*height,unit.x*height)
	return {"reachable":true,"joint":one if one.distance_squared_to(rest_joint)<two.distance_squared_to(rest_joint) else two}

# Front pushrods and rear pullrods swing about Z. Reuse the two-circle
# solution in the transverse plane and cache one rigid pose per corner.
static func _rocker_pose(d: Dictionary, travel: Vector3) -> Transform3D:
	var pivot: Vector3=d.lever_axis
	var joint: Vector3=d.lever_joint
	var pickup: Vector3=d.lever_hub
	var target:=pickup+travel
	var ans:=anti_roll_joint(Vector3(pivot.z,pivot.x,pivot.y),Vector3(joint.z,joint.x,joint.y),
		Vector3(target.z,target.x,target.y),joint.distance_to(pickup))
	if not ans.reachable: return Transform3D.IDENTITY
	var end:=Vector3(ans.joint.y,ans.joint.z,ans.joint.x)
	var rotation:=Basis(Quaternion((joint-pivot).normalized(),(end-pivot).normalized()))
	return Transform3D(rotation,pivot-rotation*pivot)

# Retain the latest angular pair on the local rods. The fallback can probe
# hundreds of rack positions. Allocate the result only once per car/frame.
static func _steering_sample(left_rod: TieRod, right_rod: TieRod, rack: float, center_angle: float)->float:
	left_rod.solved_angle=left_rod.angle(rack)
	right_rod.solved_angle=right_rod.angle(rack)
	return (left_rod.solved_angle+right_rod.solved_angle)*0.5+center_angle

static func solve_steering(geometry: Dictionary, center_angle: float, travels: Dictionary, previous_rack: float = 0.0, front_tilt:=0.) -> Dictionary:
	if not geometry.has("steering_hardpoints"): return {"reachable":false}
	var hubs := {}
	var arms := {}
	for tag in ["fl","fr"]:
		var corner := lower_arm_hub(geometry,tag,float(travels.get(tag,0.0)))
		if not corner.reachable: return {"reachable":false}
		hubs[tag]=corner.hub
		arms[tag]=corner
	var points: Dictionary=geometry.steering_hardpoints
	var left_rod:=_rod(hubs.fl,points.fl,-front_tilt)
	var right_rod:=_rod(hubs.fr,points.fr,front_tilt)
	var solved:=false
	var rack := clampf(previous_rack,-0.16,0.16)
	# Warm-start Newton keeps ordinary race updates bounded to a few evaluations.
	for iteration in range(12):
		var error:=_steering_sample(left_rod,right_rod,rack,center_angle)
		if not is_finite(error):break
		if absf(error)<0.00000001:
			solved=true
			break
		var probe:=_steering_sample(left_rod,right_rod,rack+0.00001,center_angle)
		if not is_finite(probe):break
		var derivative := (probe-error)/0.00001
		if absf(derivative)<0.000001: break
		rack=clampf(rack-clampf(error/derivative,-0.025,0.025),-0.16,0.16)
	if not solved:
		var previous:=INF
		var low:=0.
		for index in range(321):
			rack=-0.16+index*0.001
			var current:=_steering_sample(left_rod,right_rod,rack,center_angle)
			if not is_finite(current):
				previous=INF
				continue
			if absf(current)<0.00000001:
				solved=true
				break
			if is_finite(previous) and previous*current<=0.0:
				var high:=rack
				for iteration in range(36):
					rack=(low+high)*0.5
					var middle:=_steering_sample(left_rod,right_rod,rack,center_angle)
					if not is_finite(middle):break
					if previous*middle<=0.0:high=rack
					else:
						low=rack
						previous=middle
				rack=(low+high)*0.5
				solved=is_finite(_steering_sample(left_rod,right_rod,rack,center_angle))
				break
			previous=current
			low=rack
	if not solved:return {"reachable":false}
	return {"reachable":true,"angles":{"fl":left_rod.solved_angle,"fr":right_rod.solved_angle},"rack":rack,"hubs":hubs,"arms":arms}

static func _fallback_pivot(corner:Dictionary, model:Node3D,tag:String,steer:float) -> void:
	var pivot:Node3D=corner.pivot
	if not is_instance_valid(pivot):return
	var desired:Transform3D=corner.model_base
	desired.origin.y+=float(corner.travel)
	pivot.transform=_parent_inverse(corner.parent_frame,model)*desired
	if tag.begins_with("f"):pivot.rotation.y=corner.base.basis.get_euler().y-steer

# Resolve the final pivot before writing it. The unarticulated pose is
# still used for older imports or an unreachable assembly.
static func _apply_corner_kinematics(state: Dictionary, center_steer: float, deferred_pose:=false, front_tilt:=0.) -> void:
	var geometry: Dictionary=state.geometry
	if not geometry.has("corners") or not geometry.has("steering_hardpoints"): return
	var travels := {}
	for tag in TAGS: travels[tag]=state.corners[tag].travel
	var steering := solve_steering(geometry,center_steer,travels,float(state.rack_travel),front_tilt)
	state.steering_reachable=bool(steering.reachable)
	if not steering.reachable:
		state.unreachable_steering_frames=int(state.unreachable_steering_frames)+1
		if deferred_pose:
			for tag in TAGS:_fallback_pivot(state.corners[tag],state.model,tag,center_steer)
		return
	state.rack_travel=float(steering.rack)
	state.solved_angles=steering.angles
	var model: Node3D=state.model
	for tag in TAGS:
		var corner: Dictionary=state.corners[tag]
		var arm:Dictionary=steering.arms[tag] if steering.arms.has(tag) else lower_arm_hub(geometry,tag,float(corner.travel))
		if not arm.reachable or not is_instance_valid(corner.pivot):
			if deferred_pose:_fallback_pivot(corner,model,tag,center_steer)
			continue
		var desired: Transform3D=corner.model_base
		desired.origin+=arm.shift
		if tag.begins_with("f"):
			var tilt:float=-front_tilt if tag=="fl" else front_tilt
			desired.basis=Basis(Vector3.UP,float(steering.angles[tag]))*Basis(Vector3.BACK,tilt)*desired.basis
		corner.pivot.transform=_parent_inverse(corner.parent_frame,model)*desired

static func _apply_links(state: Dictionary) -> void:
	state.max_constraint_residual=0.0
	if state.links.is_empty():return
	var model: Node3D=state.model
	var wheel_frames := {}
	for tag in TAGS:
		var corner: Dictionary=state.corners[tag]
		if not is_instance_valid(corner.pivot): continue
		var current: Transform3D=_relative(corner.pivot,model)
		wheel_frames[tag]={"current":current,"frame":current*corner.model_base_inverse}
	var rack:float=state.rack_travel
	var worst:=0.
	for link:Link in state.kinematics:
		var node:=link.node
		if not is_instance_valid(node):continue
		var entry:=link.entry
		var part:=link.part
		var base:=link.base
		var desired:=base
		if part==Link.Part.AXLE:
			var left:float=state.corners.rl.travel
			var right:float=state.corners.rr.travel
			desired.origin.y+=(left+right)*.5
			desired.basis=Basis(Vector3.BACK,atan2(left-right,float(state.geometry.track)))*base.basis
		elif part==Link.Part.RACK:
			desired.origin.x+=rack
		else:
			if not wheel_frames.has(link.tag):continue
			var corner:Dictionary=state.corners[link.tag]
			var frame:Dictionary=wheel_frames[link.tag]
			var current:Transform3D=frame.current
			var wheel_frame:Transform3D=frame.frame
			if part==Link.Part.CARRIER:
				desired=wheel_frame*base
			elif part==Link.Part.BAR_ARM or part==Link.Part.BAR_LINK:
				var data:=link.data
				var upper:Vector3=data.wheel_mount+current.origin-corner.model_base.origin
				var bar_pivot:Vector3=data.bar_pivot
				var bar:=anti_roll_joint(bar_pivot,data.bar_joint,upper,float(data.link_length))
				if not bar.reachable:continue
				var start:Vector3=bar_pivot if part==Link.Part.BAR_ARM else bar.joint
				var end:Vector3=bar.joint if part==Link.Part.BAR_ARM else upper
				var rotation:=Basis(Quaternion(entry.rest_segment_direction,(end-start).normalized()))
				desired.basis=rotation*base.basis
				desired.origin=(start+end)*.5+rotation*entry.rest_midpoint_offset
				var residual:=absf(start.distance_to(end)-float(entry.manufactured_length))
				node.set_meta("native_constraint_residual",residual)
				worst=maxf(worst,residual)
			else:
				var chassis:=link.rest_chassis
				var wheel:=link.rest_wheel
				var neutral:Vector3=corner.model_base.origin
				if link.steer:
					chassis.x+=rack
					wheel=wheel_frame*wheel
				else:wheel+=(current.origin-neutral)*link.ratio
				if not link.lever.is_empty():
					if not frame.has("rocker"):
						frame.rocker=_rocker_pose(link.data,current.origin-neutral)
					var pose:Transform3D=frame.rocker
					match link.lever:
						"arm":wheel=pose*link.rest_wheel
						"rod":chassis=pose*link.rest_chassis
						"damper":
							var eye:Vector3=link.data.lever_eye
							var moved:=pose*eye
							var rest_dir:=(link.rest_chassis-eye).normalized()
							var line:=(link.rest_chassis-moved).normalized()
							wheel=moved+line*(link.rest_wheel-eye).dot(rest_dir)
				elif link.guided:
					var bottom:=link.bottom+current.origin-neutral
					var line:=(link.strut_top-bottom).normalized()
					wheel=bottom+line*link.wheel_projection
					chassis=link.strut_top+line*link.chassis_projection
				var axis:=chassis-wheel if link.axial else wheel-chassis
				var length_value:=maxf(.00001,axis.length())
				var direction:=axis/length_value
				var ref:=link.rest_direction
				var rotation:=Basis(Quaternion(ref,direction))
				if link.driveshaft:
					rotation=Basis(direction,signf(ref.x)*float(corner.phase))*rotation
				desired.basis=rotation*base.basis
				match part:
					Link.Part.LOWER:
						desired.origin=wheel+rotation*entry.base_wheel_offset
					Link.Part.UPPER:
						desired.origin=chassis+rotation*(base.origin-chassis)
					Link.Part.SPRING:
						var ratio:=length_value/float(entry.rest_length)
						var stretch:=Basis(Vector3.RIGHT+ref*(ref.x*(ratio-1.)),Vector3.UP+ref*(ref.y*(ratio-1.)),Vector3.BACK+ref*(ref.z*(ratio-1.)))
						desired.basis=rotation*stretch*base.basis
						desired.origin=(chassis+wheel)*.5+rotation*stretch*(base.origin-(chassis+link.rest_wheel)*.5)
					_:
						desired.origin=chassis+direction*link.length*.5+rotation*entry.rest_midpoint_offset
						var residual:=absf(length_value-link.length)
						node.set_meta("native_constraint_residual",residual)
						worst=maxf(worst,residual)
		node.transform=_parent_inverse(entry.parent_frame,model)*desired
		entry.model_pose=desired
	state.max_constraint_residual=worst
