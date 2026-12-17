extends SceneTree
## Native geometry contract, real imported pivots, and legacy animation regression.
var checks := 0
var failures := 0
var Geometry
const Simulation = preload("res://scripts/driving/native_race.gd")

func check(value: bool, message: String) -> void:
	checks+=1
	if not value:
		failures+=1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func import_model(path: String) -> Node3D:
	if path.begins_with("res://"):
		var packed := load(path) as PackedScene
		return packed.instantiate() if packed else null
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	return document.generate_scene(state) if document.append_from_file(path,state)==OK else null

func clip_x(polygon: Array, limit: float, keep_less: bool) -> Array:
	var output: Array=[]
	if polygon.is_empty(): return output
	var previous: Vector3=polygon[-1]
	var previous_inside: bool=previous.x<=limit if keep_less else previous.x>=limit
	for current: Vector3 in polygon:
		var inside: bool=current.x<=limit if keep_less else current.x>=limit
		if inside!=previous_inside:
			output.append(previous.lerp(current,(limit-previous.x)/(current.x-previous.x)))
		if inside: output.append(current)
		previous=current
		previous_inside=inside
	return output

func triangle_intersects_tyre(triangle: Array, half_width: float, radius: float) -> bool:
	# Clip the actual body triangle against the finite tyre slab, then find
	# distance from the axle to its convex YZ projection. No bounding-box claim.
	var polygon := clip_x(clip_x(triangle,half_width,true),-half_width,false)
	if polygon.is_empty(): return false
	var minimum := INF
	var positive := false
	var negative := false
	var area := 0.0
	for index in polygon.size():
		var p: Vector3=polygon[index]
		var q: Vector3=polygon[(index+1)%polygon.size()]
		var a := Vector2(p.y,p.z)
		var b := Vector2(q.y,q.z)
		var edge := b-a
		var nearest := a+edge*clampf(-a.dot(edge)/maxf(0.000000001,edge.length_squared()),0.0,1.0)
		minimum=minf(minimum,nearest.length_squared())
		var cross_value := a.cross(b)
		area+=cross_value
		positive=positive or cross_value>0.000000001
		negative=negative or cross_value< -0.000000001
	if absf(area)>0.000000001 and not (positive and negative): minimum=0.0
	return minimum<radius*radius

func shell_clearance(model: Node3D, spec: Dictionary) -> Dictionary:
	var geometry: Dictionary=Geometry.resolve(model,spec)
	if not geometry.authored:
		geometry.suspension_jounce=0.065
		geometry.suspension_rebound=0.055
	var inner_limit := float(geometry.get("steer_inner_limit_deg",geometry.steer_limit_deg))
	var result := {"body_triangles":0,"obstacle_roots":[],"obstacle_meshes":0,"candidate_triangles":0,"tested_poses":0,"intersecting_triangles":0,"colliding_poses":[],"mesh_intersections":{},"first_collision_centers":[],"source_contract":geometry.authored,"jounce":geometry.suspension_jounce,"rebound":geometry.suspension_rebound,"center_steer_limit_deg":geometry.steer_limit_deg,"individual_wheel_sweep_limit_deg":inner_limit,"method":"finite tyre cylinder / actual static Shell, Cockpit, Chassis triangles; dynamic joints/driver excluded; 2mm inward tolerance"}
	var triangles: Array=[]
	for category in ["Shell","Cockpit","Chassis"]:
		var obstacle_root := model.find_child(category,true,false) as Node3D
		if obstacle_root==null: continue
		result.obstacle_roots.append(category)
		for node in obstacle_root.find_children("*","MeshInstance3D",true,false):
			if node.mesh==null or not Geometry._source_visible(node,model): continue
			var ancestor: Node=node
			var dynamic := false
			while ancestor!=null and ancestor!=model:
				var extras: Dictionary=ancestor.get_meta("extras",{})
				if not str(extras.get("native_motion","")).is_empty() or str(extras.get("native_role",""))=="driver_figure" or str(ancestor.name)=="cockpit_steering":
					dynamic=true
					break
				ancestor=ancestor.get_parent()
			if dynamic: continue
			result.obstacle_meshes+=1
			var transform: Transform3D=Geometry._relative(node,model)
			var faces: PackedVector3Array=node.mesh.get_faces()
			for index in range(0,faces.size(),3):
				triangles.append([transform*faces[index],transform*faces[index+1],transform*faces[index+2],category+"/"+str(node.name)])
	result.body_triangles=triangles.size()
	var centers: Dictionary=Geometry.expected_centers(geometry)
	for tag in ["fl","fr","rl","rr"]:
		var center: Vector3=centers[tag]
		var envelope := AABB(center-Vector3(0.55,0.45,0.55),Vector3(1.1,0.9,1.1))
		var candidates: Array=[]
		for triangle in triangles:
			var triangle_bounds := AABB(triangle[0],Vector3.ZERO)
			triangle_bounds=triangle_bounds.expand(triangle[1]).expand(triangle[2])
			if envelope.intersects(triangle_bounds): candidates.append(triangle)
		result.candidate_triangles+=candidates.size()
		var angles: Array=[-inner_limit,-inner_limit*0.5,0.0,inner_limit*0.5,inner_limit] if tag.begins_with("f") else [0.0]
		for angle in angles:
			var rotation := Basis(Vector3.UP,deg_to_rad(float(angle)))
			for travel in [-float(geometry.suspension_rebound),0.0,float(geometry.suspension_jounce)]:
				result.tested_poses+=1
				var collisions := 0
				var axle_center := center+Vector3.UP*float(travel)
				if geometry.has("corners"):
					var arm_pose: Dictionary=Geometry.lower_arm_hub(geometry,tag,float(travel))
					if arm_pose.reachable: axle_center=arm_pose.hub
				for triangle in candidates:
					var local: Array=[rotation*(triangle[0]-axle_center),rotation*(triangle[1]-axle_center),rotation*(triangle[2]-axle_center)]
					if triangle_intersects_tyre(local,float(geometry.wheel_width)*0.5-0.002,float(geometry.wheel_radius)-0.002):
						collisions+=1
						result.mesh_intersections[triangle[3]]=int(result.mesh_intersections.get(triangle[3],0))+1
						if result.first_collision_centers.size()<12 and result.first_collision_centers.filter(func(sample):return sample.mesh==triangle[3]).size()<2: result.first_collision_centers.append({"wheel":tag,"mesh":triangle[3],"center":str((triangle[0]+triangle[1]+triangle[2])/3.0)})
				result.intersecting_triangles+=collisions
				if collisions: result.colliding_poses.append({"wheel":tag,"steer_deg":angle,"travel_m":travel,"body_triangles":collisions})
	return result

func fixture(spec: Dictionary, authored: bool = true) -> Node3D:
	var model := Node3D.new()
	root.add_child(model)
	if authored:
		model.set_meta("extras",{"vehicle_geometry":{"schema_version":1,"wheelbase":2.5,"track":1.545,"wheel_radius":0.33,"wheel_width":0.258,"axles_z":[1.25,-1.25],"wheel_center_y":0.33,"steer_limit_deg":49.0,"suspension_jounce":0.065,"suspension_rebound":0.055}})
	for tag in ["fl","fr","rl","rr"]:
		var pivot := Node3D.new()
		pivot.name="wheel_"+tag
		pivot.position=Vector3(float(spec.body.track)*0.5*(1 if tag.ends_with("l") else -1),spec.body.wheelR,float(spec.phys.wb)*0.5*(1 if tag.begins_with("f") else -1))
		if authored:
			var extras: Dictionary=model.get_meta("extras")
			if not extras.vehicle_geometry.has("corners"): extras.vehicle_geometry.corners={}
			if not extras.vehicle_geometry.has("steering_hardpoints"): extras.vehicle_geometry.steering_hardpoints={}
			var sign_value := 1.0 if tag.ends_with("l") else -1.0
			var hub: Vector3=pivot.position
			var inner := Vector3(sign_value*0.36,0.35,hub.z-0.10)
			var outer := hub+Vector3(-sign_value*0.015,0.03,-0.10)
			extras.vehicle_geometry.corners[tag]={"hub":[hub.x,hub.y,hub.z],"ball_joint":[hub.x,hub.y-0.05,hub.z],"arm_front_mount":[sign_value*0.27,0.24,hub.z+0.18],"arm_rear_mount":[sign_value*0.27,0.24,hub.z-0.18],"strut_top":[sign_value*0.59,0.90,hub.z-0.015],"strut_bottom":[hub.x,hub.y+0.01,hub.z]}
			extras.vehicle_geometry.steering_hardpoints[tag]={"hub":[hub.x,hub.y,hub.z],"inner":[inner.x,inner.y,inner.z],"outer":[outer.x,outer.y,outer.z],"length":inner.distance_to(outer)}
			extras.vehicle_geometry.steer_inner_limit_deg=60.0
			model.set_meta("extras",extras)
		model.add_child(pivot)
		var spin := Node3D.new()
		spin.name="wheel_spin_"+tag
		pivot.add_child(spin)
		var tyre := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius=spec.body.wheelR
		mesh.bottom_radius=spec.body.wheelR
		mesh.height=0.258
		tyre.mesh=mesh
		tyre.rotation.z=PI*0.5
		spin.add_child(tyre)
	var steering := Node3D.new()
	steering.name="cockpit_steering"
	model.add_child(steering)
	return model

func run() -> void:
	check(ResourceLoader.exists("res://scripts/presentation/vehicle_geometry.gd"),"Native vehicle geometry helper must exist before integration")
	if failures:
		print("VEHICLE_GEOMETRY_TEST ",checks," checks, ",failures," failures")
		quit(failures)
		return
	Geometry=load("res://scripts/presentation/vehicle_geometry.gd")
	check(Geometry!=null and Geometry.can_instantiate(),"Native geometry/kinematics script must compile")
	if Geometry==null or not Geometry.can_instantiate():
		quit(failures)
		return
	check(triangle_intersects_tyre([Vector3(-0.2,0.0,0.0),Vector3(0.2,0.4,0.0),Vector3(0.2,-0.4,0.0)],0.129,0.33),"Clearance test catches a real triangle crossing the tyre cylinder even when vertices lie outside")
	check(not triangle_intersects_tyre([Vector3(0.5,0.0,0.0),Vector3(0.5,0.1,0.0),Vector3(0.5,0.0,0.1)],0.129,0.33),"Clearance test rejects a body triangle beyond tyre width")
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var spec: Dictionary=catalog.cars[0]
	var track_data: Dictionary=catalog.tracks[0]
	for entry in catalog.tracks:
		if entry.id=="apex-park": track_data=entry
	var model := fixture(spec)
	var geometry: Dictionary=Geometry.resolve(model,spec)
	var methods: Array=Geometry.get_script_method_list().map(func(method):return str(method.name))
	check("solve_steering" in methods,"Godot common-rack and rigid-arm closure solver must exist")
	if not "solve_steering" in methods:
		print("VEHICLE_GEOMETRY_TEST ",checks," checks, ",failures," failures")
		quit(failures)
		return
	for left in [-0.055,0.0,0.065]:
		for right in [-0.055,0.0,0.065]:
			for degrees in [-49.0,-24.5,0.0,24.5,49.0]:
				var solved: Dictionary=Geometry.solve_steering(geometry,deg_to_rad(degrees),{"fl":left,"fr":right})
				check(solved.reachable,"Native kinematic steering reaches full specified center lock and independent wheel travel")
				if not solved.reachable: continue
				check(absf((float(solved.angles.fl)+float(solved.angles.fr))*0.5+deg_to_rad(degrees))<0.00001,"Solved front wheel mean equals the real native bicycle steer")
				for tag in ["fl","fr"]:
					var hardpoints: Dictionary=geometry.steering_hardpoints[tag]
					var old_hub: Vector3=Geometry._vector(hardpoints.hub)
					var outer: Vector3=solved.hubs[tag]+Basis(Vector3.UP,float(solved.angles[tag]))*(Geometry._vector(hardpoints.outer)-old_hub)
					var inner: Vector3=Geometry._vector(hardpoints.inner)+Vector3.RIGHT*float(solved.rack)
					check(absf(outer.distance_to(inner)-float(hardpoints.length))<0.0005,"Each actual fixed tie rod closes at both endpoints within 0.5mm")
	check("anti_roll_joint" in methods,"Anti roll rigid lever/drop-link closure must be implemented")
	if not "anti_roll_joint" in methods:
		print("VEHICLE_GEOMETRY_TEST ",checks," checks, ",failures," failures")
		quit(failures)
		return
	for tag in ["fl","fr"]:
		for travel in [-0.055,0.0,0.065]:
			var side_sign := 1.0 if tag=="fl" else -1.0
			var ball: Vector3=Geometry._vector(geometry.corners[tag].ball_joint)
			var pivot := Vector3(side_sign*0.55,0.25,1.50)
			var rest_joint := ball+Vector3(-side_sign*0.07,-0.01,0.10)
			var rest_upper := ball+Vector3(-side_sign*0.07,0.22,0.10)
			var arm_pose: Dictionary=Geometry.lower_arm_hub(geometry,tag,travel)
			var upper: Vector3=rest_upper+arm_pose.shift
			var bar: Dictionary=Geometry.anti_roll_joint(pivot,rest_joint,upper,rest_joint.distance_to(rest_upper))
			check(bar.reachable,"Anti roll lever/drop-link closure reaches full jounce and rebound")
			if not bar.reachable: continue
			check(absf(bar.joint.distance_to(pivot)-rest_joint.distance_to(pivot))<0.0005,"Anti roll lever retains its rigid length")
			check(absf(bar.joint.distance_to(upper)-rest_joint.distance_to(rest_upper))<0.0005,"Anti roll drop link closes at both ends without stretching")
	check(geometry.authored,"Exported source geometry must be identified as authored")
	check(Geometry.validate(model,spec).errors.is_empty(),"Matching metre/axis/physics contract and native wheel pivots must validate")
	var hidden := Node3D.new()
	hidden.set_meta("extras",{"source_visible":false})
	model.add_child(hidden)
	var helper_mesh := MeshInstance3D.new()
	helper_mesh.mesh=BoxMesh.new()
	helper_mesh.position.y=-9.0
	hidden.add_child(helper_mesh)
	check(Geometry.validate(model,spec).errors.is_empty(),"Explicit hidden helper groups do not pollute visible vehicle ground bounds")
	hidden.free()
	var original_extras: Dictionary=model.get_meta("extras").duplicate(true)
	var incomplete_extras: Dictionary=original_extras.duplicate(true)
	incomplete_extras.vehicle_geometry.erase("wheel_radius")
	model.set_meta("extras",incomplete_extras)
	check(not Geometry.validate(model,spec).errors.is_empty(),"A partial authored contract cannot silently borrow missing source dimensions from physics")
	model.set_meta("extras",original_extras)
	model.scale=Vector3.ONE*0.5
	check(not Geometry.validate(model,spec).errors.is_empty(),"An implicit imported root scale must fail native metre alignment")
	model.scale=Vector3.ONE
	check(Geometry.expected_centers(geometry).fl.distance_to(Vector3(0.7725,0.33,1.25))<0.00001,"Source geometry maps +X driver-left and +Z front")
	var changed := spec.duplicate(true)
	changed.phys.wb=2.7
	check(not Geometry.validate(model,changed).errors.is_empty(),"Source/native wheelbase mismatch must fail instead of silently changing physics")
	model.get_node("wheel_fl").position.x+=0.04
	check(not Geometry.validate(model,spec).errors.is_empty(),"Imported wheel pivot drift must be detected")
	model.get_node("wheel_fl").position.x-=0.04
	var race=Simulation.create(spec,track_data,{"opponents":0,"skip_countdown":true,"seed":24})
	var vehicle=race.player
	var binding: Dictionary=Geometry.bind(model,spec)
	vehicle.steer=0.0
	vehicle.vx=vehicle.forward.x*10.0
	vehicle.vz=vehicle.forward.z*10.0
	Geometry.apply(binding,vehicle,0.016)
	check(absf(model.get_node("wheel_fl/wheel_spin_fl").rotation.x+10.0*0.016/0.33)<0.00001,"Wheel rotation is real travelled metres divided by physical radius")
	var front_spin: Node3D=model.get_node("wheel_fl/wheel_spin_fl")
	var rear_spin: Node3D=model.get_node("wheel_rl/wheel_spin_rl")
	var spin_start:=front_spin.rotation.x
	var rear_start:=rear_spin.rotation.x
	vehicle.steer=deg_to_rad(49.0)
	Geometry.apply(binding,vehicle,0.016)
	# Only the component parallel to the steered tyre rolls during a sideways slide.
	check(absf(front_spin.rotation.x-spin_start+cos(deg_to_rad(49.0))*10.0*0.016/0.33)<0.00001,"Lateral scrub does not add to wheel rotation")
	check(absf(rear_spin.rotation.x-rear_start+10.0*0.016/0.33)<0.00001,"Rear tyre keeps rolling straight even at full steering lock")
	check(absf((model.get_node("wheel_fl").rotation.y+model.get_node("wheel_fr").rotation.y)*0.5+vehicle.steer)<0.00001,"Solved front wheel mean reaches the physical 49 degree bicycle limit")
	check(absf(model.get_node("wheel_fl").rotation.y-model.get_node("wheel_fr").rotation.y)>0.05,"Common rack produces distinct inner and outer wheel angles")
	check(absf(model.get_node("wheel_rl").rotation.y)<0.00001,"Rear wheels retain their non-steering native pivots")
	check(absf(model.get_node("cockpit_steering").rotation.z-vehicle.steer*1.4)<0.00001,"Cockpit wheel retains its steering ratio and turns towards the physical driver's direction")
	rear_start=rear_spin.rotation.x
	vehicle.kap_r=-1.0
	Geometry.apply(binding,vehicle,0.016)
	check(absf(rear_spin.rotation.x-rear_start)<0.00001,"Rear axle stays locked while the car slides forwards")
	vehicle.kap_r=0.4
	Geometry.apply(binding,vehicle,0.016)
	check(absf(rear_spin.rotation.x-rear_start+14.0*0.016/0.33)<0.00001,"Driven wheel spins faster than the car under positive slip")
	vehicle.kap_r=0.0
	vehicle.body_drop=0.2
	Geometry.apply(binding,{"steer":vehicle.steer,"body_drop":0.2},0.016)
	check(absf(float(binding.corners.fl.travel)-0.065)<0.00001,"Physical body compression respects authored jounce hard stop")
	vehicle.body_drop=-0.2
	Geometry.apply(binding,{"steer":vehicle.steer,"body_drop":-0.2},0.016)
	check(absf(float(binding.corners.fl.travel)+0.055)<0.00001,"Physical body extension respects authored rebound hard stop")
	var legacy := fixture(spec,false)
	var old_binding: Dictionary=Geometry.bind(legacy,spec)
	check(not old_binding.geometry.authored,"Cars without a contract use the legacy path")
	var old_transform := legacy.transform
	Geometry.apply(old_binding,{"steer":vehicle.steer,"pitch":0.012,"roll":0.01,"body_drop":0.01},0.016)
	check(not legacy.transform.is_equal_approx(old_transform),"Legacy rigs receive basic bounded body response")
	check(not legacy.get_node("wheel_fl").position.is_equal_approx(Vector3(0.7725,0.33,1.25)),"Legacy wheel pivots compensate for the basic body response")
	check(absf(legacy.get_node("wheel_fl").rotation.y+vehicle.steer)<0.00001,"Legacy native steering remains exact")
	var snapshot_before: Dictionary=vehicle.snapshot()
	Geometry.apply(binding,vehicle,0.016,race.track)
	check(vehicle.snapshot()==snapshot_before,"Presentation never mutates race physics or telemetry")
	var pad := Node3D.new()
	pad.set_meta("extras",{"native_motion":"brake_pad","side":1.0,"stroke":0.001})
	model.add_child(pad)
	binding=Geometry.bind(model,spec)
	vehicle.brake=1.0
	Geometry.apply(binding,vehicle,0.016)
	check(absf(pad.position.x-0.001)<0.00001,"Brake pads follow actual brake input within exported stroke")
	var arm := Node3D.new()
	var mechanical_model := fixture(spec)
	arm.position=Vector3(0.52,0.28,1.25)
	arm.set_meta("extras",{"native_motion":"suspension_link","wheel_tag":"fl","chassis_mount":[0.27,0.24,1.25],"wheel_mount":[0.69,0.28,1.25],"rest_start":[0.27,0.24,1.25],"rest_end":[0.69,0.28,1.25],"rigid":true})
	mechanical_model.add_child(arm)
	var rod_nodes := {}
	for tag in ["fl","fr"]:
		var points: Dictionary=Geometry.resolve(mechanical_model,spec).steering_hardpoints[tag]
		var rod := Node3D.new()
		rod.position=(Geometry._vector(points.inner)+Geometry._vector(points.outer))*0.5
		rod.set_meta("extras",{"native_motion":"suspension_link","wheel_tag":tag,"chassis_mount":points.inner,"wheel_mount":points.outer,"rest_start":points.inner,"rest_end":points.outer,"rigid":true,"steer_follows":true})
		mechanical_model.add_child(rod)
		rod_nodes[tag]=rod
	var coil := Node3D.new()
	var strut_top := Vector3(0.59,0.90,1.235)
	var strut_bottom := Vector3(0.7725,0.34,1.25)
	var rest_coil_lower := strut_bottom+(strut_top-strut_bottom)*0.65
	var rest_coil_upper := strut_top-(strut_top-strut_bottom)*0.10
	var rest_coil_center := (rest_coil_lower+rest_coil_upper)*0.5
	coil.position=rest_coil_center
	coil.set_meta("extras",{"native_motion":"spring","wheel_tag":"fl","chassis_mount":[rest_coil_upper.x,rest_coil_upper.y,rest_coil_upper.z],"wheel_mount":[rest_coil_lower.x,rest_coil_lower.y,rest_coil_lower.z],"rest_start":[rest_coil_lower.x,rest_coil_lower.y,rest_coil_lower.z],"rest_end":[rest_coil_upper.x,rest_coil_upper.y,rest_coil_upper.z]})
	mechanical_model.add_child(coil)
	binding=Geometry.bind(mechanical_model,spec)
	vehicle.body_drop=0.04
	Geometry.apply(binding,{"steer":vehicle.steer,"body_drop":0.04},0.016)
	check(not arm.basis.is_equal_approx(Basis.IDENTITY),"Rigid suspension arm rotates from actual wheel travel")
	check(arm.basis.get_scale().is_equal_approx(Vector3.ONE),"Rigid suspension arm retains manufactured length without cosmetic stretching")
	check(float(arm.get_meta("native_constraint_residual",0.0))>0.0,"Unsolved native axle/rigid-link endpoint residual is reported honestly")
	for tag in ["fl","fr"]:
		var points: Dictionary=binding.geometry.steering_hardpoints[tag]
		var old_inner: Vector3=Geometry._vector(points.inner)
		var old_outer: Vector3=Geometry._vector(points.outer)
		var old_center := (old_inner+old_outer)*0.5
		var rod_transform: Transform3D=Geometry._relative(rod_nodes[tag],mechanical_model)
		var actual_inner: Vector3=rod_transform*(old_inner-old_center)
		var actual_outer: Vector3=rod_transform*(old_outer-old_center)
		var corner: Dictionary=binding.corners[tag]
		var wheel_frame: Transform3D=Geometry._relative(corner.pivot,mechanical_model)*corner.model_base.affine_inverse()
		check(actual_inner.distance_to(old_inner+Vector3.RIGHT*float(binding.rack_travel))<0.0005,"Actual rod transform closes the moving rack endpoint")
		check(actual_outer.distance_to(wheel_frame*old_outer)<0.0005,"Actual rod transform closes the steered knuckle endpoint")
	var coil_transform: Transform3D=Geometry._relative(coil,mechanical_model)
	var front_corner: Dictionary=binding.corners.fl
	var shifted_bottom: Vector3=strut_bottom+Geometry._relative(front_corner.pivot,mechanical_model).origin-front_corner.model_base.origin
	var current_axis := (strut_top-shifted_bottom).normalized()
	check(((coil_transform*(rest_coil_lower-rest_coil_center)-shifted_bottom).cross(current_axis)).length()<0.0005,"Front coil lower seat remains coaxial with the real inclined damper after travel")
	check(((coil_transform*(rest_coil_upper-rest_coil_center)-shifted_bottom).cross(current_axis)).length()<0.0005,"Front coil upper seat remains coaxial with the real inclined damper after travel")
	mechanical_model.free()
	var dynamic_model := fixture(spec)
	root.remove_child(dynamic_model)
	var carrier := Node3D.new()
	root.add_child(carrier)
	carrier.add_child(dynamic_model)
	var dynamic_binding: Dictionary=Geometry.bind(dynamic_model,spec)
	var driving=Simulation.create(spec,track_data,{"opponents":0,"skip_countdown":true,"seed":31})
	var top_speed := 0.0
	var brake_start_speed := 0.0
	var largest_travel := 0.0
	var largest_pitch := 0.0
	var largest_roll := 0.0
	var largest_contact_error := 0.0
	for frame in range(420):
		var controls := {"throttle":0.75 if frame<300 else 0.0,"brake":0.85 if frame>=300 else 0.0,"steer":0.22 if frame>=180 and frame<270 else 0.0}
		driving.step(1.0/60.0,controls)
		Geometry.ground_carrier(carrier,dynamic_binding,driving.player,driving.track)
		Geometry.apply(dynamic_binding,driving.player,1.0/60.0,driving.track)
		top_speed=maxf(top_speed,driving.player.speed_kmh)
		largest_pitch=maxf(largest_pitch,absf(float(dynamic_binding.body_pitch)))
		largest_roll=maxf(largest_roll,absf(float(dynamic_binding.body_roll)))
		if frame==299: brake_start_speed=driving.player.speed_kmh
		for tag in ["fl","fr","rl","rr"]:
			var travel: float=dynamic_binding.corners[tag].travel
			var hub: Vector3=dynamic_binding.corners[tag].pivot.global_position
			var road: Dictionary=Geometry.RenderedRoad.sample(driving.track,hub.x,hub.z,driving.player.surface.index)
			largest_contact_error=maxf(largest_contact_error,absf(hub.y-0.33-float(road.y)))
			largest_travel=maxf(largest_travel,absf(travel))
			check(travel>= -0.055001 and travel<=0.065001,"Actual race suspension stays within source hard stops")
	check(top_speed>30.0,"Actual native race accelerates while presentation is installed")
	check(driving.player.speed_kmh<brake_start_speed*0.6,"Actual native brake input slows the car while presentation is installed")
	check(largest_pitch>0.001 and largest_roll>0.001 and largest_travel>0.003,"Sprung presentation responds to real native forces and rendered track heights")
	print("NATIVE_CONTACT_SAMPLE maximum_hub_height_error_m=",largest_contact_error)
	check(largest_contact_error<0.005,"Actual race body hard stops keep wheel hubs within 5mm of their measured road contact height")
	carrier.free()
	var Motion=load("res://scripts/presentation/assembly_motion.gd")
	check(Motion!=null and Motion.can_instantiate(),"Workshop assembly motion script compiles")
	if Motion==null or not Motion.can_instantiate():
		quit(failures)
		return
	var workshop_model := fixture(spec)
	root.remove_child(workshop_model)
	var assembly_wrapper := Node3D.new()
	root.add_child(assembly_wrapper)
	assembly_wrapper.add_child(workshop_model)
	workshop_model.position=Vector3(0.25,0.4,-0.9)
	var assembly_extras: Dictionary=workshop_model.get_meta("extras")
	assembly_extras.assembly_section="suspension"
	workshop_model.set_meta("extras",assembly_extras)
	var recentered := workshop_model.transform
	var bench=load("res://scripts/engineering/native_bench.gd").new(spec,{}, {"mode":"suspension"})
	var bench_frame: Dictionary=bench.step(0.2)
	var workshop_motion=Motion.new()
	workshop_motion.configure(assembly_wrapper,spec)
	workshop_motion.apply(0.05,bench_frame,true)
	check(absf(workshop_model.get_node("wheel_fl").position.y-0.33)>0.001,"Real suspension bench telemetry drives the new native-motion rig in the workshop")
	check(absf(workshop_model.get_node("wheel_fl/wheel_spin_fl").rotation.x)>0.001,"Real bench road speed rotates native wheels")
	check(workshop_model.transform.is_equal_approx(recentered),"Detached assembly recentering remains on its contract root")
	var paused_wheel: Transform3D=workshop_model.get_node("wheel_fl").transform
	workshop_motion.apply(0.05,bench_frame,false)
	check(workshop_model.get_node("wheel_fl").transform.is_equal_approx(paused_wheel),"Paused workshop keeps the existing native mechanism pose")
	assembly_wrapper.free()
	var mechanism := Node3D.new()
	root.add_child(mechanism)
	var inclined := Node3D.new()
	inclined.set_meta("extras",{"motion":"shaft","axis":"z","axis_vector":[0.0,0.6,0.8]})
	mechanism.add_child(inclined)
	var first_gear := Node3D.new()
	first_gear.set_meta("extras",{"motion":"gearshaft","tooth_count":42,"direction":1.0,"ratio":1.0,"gear_shaft_index":0})
	mechanism.add_child(first_gear)
	var second_gear := Node3D.new()
	second_gear.set_meta("extras",{"motion":"gearshaft","tooth_count":18,"direction":-1.0,"ratio":42.0/18.0,"gear_shaft_index":1})
	mechanism.add_child(second_gear)
	var old_shaft := Node3D.new()
	old_shaft.set_meta("extras",{"motion":"gearshaft","direction":1.0})
	mechanism.add_child(old_shaft)
	var crank := Node3D.new()
	crank.set_meta("extras",{"motion":"shaft","ratio":1.0,"coupled_to_input":true})
	mechanism.add_child(crank)
	var input_shaft := Node3D.new()
	input_shaft.set_meta("extras",{"motion":"shaft","ratio":1.0,"gear_shaft_index":0,"coupled_to_input":true})
	mechanism.add_child(input_shaft)
	var clutch := Node3D.new()
	clutch.set_meta("extras",{"motion":"clutch","coupled_to_input":true})
	mechanism.add_child(clutch)
	var legacy_clutch := Node3D.new()
	legacy_clutch.set_meta("extras",{"motion":"clutch"})
	mechanism.add_child(legacy_clutch)
	var counter_shaft := Node3D.new()
	counter_shaft.set_meta("extras",{"motion":"gearshaft","gear_shaft_index":1,"stock_gear_ratios":[42.0/18.0,38.0/22.0,34.0/26.0,1.0,27.0/33.0,24.0/36.0]})
	mechanism.add_child(counter_shaft)
	var mechanism_motion=Motion.new()
	mechanism_motion.configure(mechanism,spec)
	mechanism_motion.apply(0.05,{"rpm":1900.0,"gear":2},true)
	check(inclined.basis.is_equal_approx(Basis(Quaternion(Vector3(0.0,0.6,0.8),0.1))),"Inclined shaft animation follows exported axis_vector before legacy axis labels")
	check(absf(first_gear.rotation.z-0.1)<0.00001 and absf(second_gear.rotation.z+0.1*42.0/18.0)<0.00001,"Authored gears rotate by their actual fixed tooth ratio in opposite directions")
	check(absf(first_gear.rotation.z*42.0+second_gear.rotation.z*18.0)<0.00001,"Mating gear tooth phase remains coupled")
	check(absf(old_shaft.rotation.z-0.1*(0.38+2.0*0.085))<0.00001,"Legacy schematic gearshaft animation retains its previous behavior")
	check(absf(crank.rotation.z-0.1)<0.00001 and absf(input_shaft.rotation.z-0.1)<0.00001 and absf(clutch.rotation.z-0.1)<0.00001,"Authored crank, engaged clutch and input shaft rotate in the same direction and phase")
	check(absf(counter_shaft.rotation.z+0.1*38.0/22.0)<0.00001,"Countershaft follows the selected actual stock gear ratio")
	check(absf(legacy_clutch.rotation.z+0.1)<0.00001,"Legacy clutch keeps its previous schematic rotation")
	mechanism.free()
	model.free()
	legacy.free()
	if not "--unit-only" in OS.get_cmdline_user_args():
		var asset_directory := "res://assets/cars"
		var selected_variant := ""
		var cars_only := "--cars-only" in OS.get_cmdline_user_args()
		var assemblies_only := "--assemblies-only" in OS.get_cmdline_user_args()
		var all_variants := "--all-variants" in OS.get_cmdline_user_args()
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--assets-dir="): asset_directory=arg.trim_prefix("--assets-dir=")
			if arg.begins_with("--variant="): selected_variant="-"+arg.trim_prefix("--variant=").trim_prefix("-")
		check(selected_variant in ["","-full","-player","-race"],"Requested model variant must be full, player or race")
		if not selected_variant in ["","-full","-player","-race"]:
			quit(failures)
			return
		check(not (cars_only and assemblies_only),"Choose either cars-only or assemblies-only")
		check(not (assemblies_only and not selected_variant.is_empty()),"Assembly-only validation cannot select a car variant")
		check(not (all_variants and not selected_variant.is_empty()),"All-variants validation cannot select only one variant")
		if failures:
			print("VEHICLE_GEOMETRY_TEST ",checks," checks, ",failures," failures")
			quit(failures)
			return
		var variants: Array=[] if assemblies_only else [""] if selected_variant=="-full" else ["","-player","-race"]
		for suffix in variants:
			if selected_variant!="-full" and not selected_variant.is_empty() and suffix!=selected_variant: continue
			var variant_label: String="full" if suffix=="" else suffix
			var path: String=asset_directory+"/aurora"+suffix+".glb"
			var imported: Node3D=import_model(path)
			check(imported!=null,"Actual production Aurora GLB imports: "+suffix)
			if imported==null: continue
			root.add_child(imported)
			var report: Dictionary=Geometry.validate(imported,spec)
			check(report.geometry.authored,"Production Aurora exports contain the source contract: "+suffix)
			for error in report.errors: check(false,path+": "+str(error))
			for tag in ["fl","fr","rl","rr"]:
				var pivot: Node3D=imported.find_child("wheel_"+tag,true,false)
				var spin: Node3D=imported.find_child("wheel_spin_"+tag,true,false)
				var rotor_found := false
				var caliper_found := false
				for node in pivot.find_children("*","MeshInstance3D",true,false):
					var extras: Dictionary=node.get_meta("extras",{})
					for part in extras.get("source_parts",[extras.get("source_name",node.name)]):
						var part_name := str(part).to_lower()
						if "brake disc" in part_name or "brake rotor" in part_name:
							rotor_found=true
							check(spin.is_ancestor_of(node),"Actual brake rotor spins with its hub: "+tag+suffix)
						if "fixed caliper" in part_name:
							caliper_found=true
							check(not spin.is_ancestor_of(node),"Actual fixed brake caliper follows steering/suspension without spinning: "+tag+suffix)
				check(rotor_found and caliper_found,"Actual imported brake corner contains its rotor and fixed caliper: "+tag+suffix)
			check(report.bounds.size.y>0.7 and report.bounds.size.z>3.5,"Actual imported vehicle bounds remain metre scale: "+suffix)
			var clearance := shell_clearance(imported,spec)
			check(clearance.body_triangles>100,"Clearance uses actual imported static vehicle triangles: "+suffix)
			check(clearance.intersecting_triangles==0,"Static body/cabin/chassis clear full-lock / jounce / rebound tyre envelopes: "+suffix)
			print("VEHICLE_CLEARANCE ",variant_label," ",JSON.stringify(clearance))
			print("VEHICLE_IMPORT ",variant_label," ",JSON.stringify({"checks":report.checks,"errors":report.errors,"bounds_position":str(report.bounds.position),"bounds_size":str(report.bounds.size)}))
			var imported_binding: Dictionary=Geometry.bind(imported,spec)
			check(imported_binding.links.size()>=25,"Actual suspension motion anchors survive native batching/import: "+suffix)
			vehicle.body_drop=0.065
			vehicle.pitch=0.0
			vehicle.roll=0.0
			Geometry.apply(imported_binding,{"steer":vehicle.steer,"body_drop":0.065,"pitch":0.0,"roll":0.0},0.016)
			check(float(imported_binding.max_constraint_residual)<0.0005,"Actual imported rigid suspension links close within 0.5mm at full jounce and center lock: "+suffix)
			for link in imported_binding.links:
				if str(link.data.native_motion) in ["suspension_link","damper_body","damper_rod","spring_seat_lower","spring_seat_upper","anti_roll_arm","anti_roll_link","plunge_shaft_inner","plunge_shaft_outer"]:
					check(link.node.basis.get_scale().is_equal_approx(link.base.basis.get_scale()),"Actual manufactured suspension metal never stretches: "+str(link.node.name)+suffix)
				if str(link.data.native_motion)=="suspension_link":
					var base_inverse: Transform3D=link.base.affine_inverse()
					var actual: Transform3D=Geometry._relative(link.node,imported_binding.model)
					var chassis: Vector3=Geometry._vector(link.data.chassis_mount)
					var rest_wheel: Vector3=Geometry._vector(link.data.wheel_mount)
					var corner: Dictionary=imported_binding.corners[str(link.data.wheel_tag)]
					var current: Transform3D=Geometry._relative(corner.pivot,imported_binding.model)
					var wheel: Vector3=rest_wheel+current.origin-corner.model_base.origin
					if bool(link.data.get("steer_follows",false)):
						chassis.x+=float(imported_binding.rack_travel)
						wheel=current*corner.model_base.affine_inverse()*rest_wheel
					check((actual*(base_inverse*Geometry._vector(link.data.rest_start))).distance_to(chassis)<0.0005,"Actual imported rigid arm/tie rod meets its chassis/rack mount: "+str(link.node.name)+suffix)
					check((actual*(base_inverse*Geometry._vector(link.data.rest_end))).distance_to(wheel)<0.0005,"Actual imported rigid arm/tie rod meets its hub/knuckle mount: "+str(link.node.name)+suffix)
			print("VEHICLE_MECHANICS ",variant_label," ",JSON.stringify({"anchors":imported_binding.links.size(),"max_rigid_endpoint_residual_m":imported_binding.max_constraint_residual,"note":"kinematic rigid-link closure; native axle force model unchanged"}))
			imported.free()
		if selected_variant.is_empty() and not cars_only:
			var assembly_directory := "res://assets/assemblies/aurora" if asset_directory=="res://assets/cars" else asset_directory+"/assemblies"
			var assembly_ids: Array=[]
			for category in ["engine","gearing","suspension","chassis","brakes","vehicle"]:
				for tier in range(3): assembly_ids.append(category+("-tier%d"%tier if tier else ""))
			for assembly_id: String in assembly_ids:
				var section: String=assembly_id.split("-tier")[0]
				var assembly_path: String=assembly_directory+"/"+assembly_id+".glb"
				var assembly := import_model(assembly_path)
				check(assembly!=null,"Actual workshop assembly imports: "+section)
				if assembly==null: continue
				root.add_child(assembly)
				var animation=Motion.new()
				animation.configure(assembly,spec)
				check(not animation.native_binding.is_empty(),"Actual workshop assembly retains its construction contract: "+section)
				if animation.native_binding.is_empty():
					assembly.free()
					continue
				var contract_root: Node3D=animation.native_binding.model
				var base: Transform3D=contract_root.transform
				var mode: String="suspension" if section in ["suspension","chassis","brakes"] else "gearing" if section=="gearing" else "vehicle" if section=="vehicle" else "pull"
				var source_bench=load("res://scripts/engineering/native_bench.gd").new(spec,{}, {"mode":mode})
				var frame: Dictionary=source_bench.step(0.2)
				animation.apply(0.05,frame,true,false,false,false,true)
				check(contract_root.transform.is_equal_approx(base),"Actual assembly root keeps its authored recentering while running: "+section)
				check(float(animation.native_binding.max_constraint_residual)<0.0005,"Actual running assembly keeps its rigid link endpoints closed: "+section)
				if section in ["suspension","chassis","brakes","vehicle"]:
					var front: Dictionary=animation.native_binding.corners.fl
					check(is_instance_valid(front.pivot) and is_instance_valid(front.spin),"Actual workshop wheels retain their native pivots: "+section)
					check(absf(float(front.phase))>0.001,"Actual workshop wheel rotation consumes real bench road speed: "+section)
					if mode=="suspension": check(absf(float(front.travel))>0.001,"Actual workshop suspension responds to bench road input: "+section)
				if section=="gearing":
					var coupled := 0
					var countershafts := 0
					var tooth_gears := 0
					var tooth_pairs := {}
					for entry in animation.entries:
						if bool(entry.data.get("coupled_to_input",false)):
							coupled+=1
							var expected_phase: float=animation.phase
							if int(entry.data.get("gear_shaft_index",-1))==1:
								countershafts+=1
								expected_phase=-animation.phase/float(spec.hardware.ratios[clampi(int(frame.gear)-1,0,spec.hardware.ratios.size()-1)])
							check((entry.node.basis*entry.base.basis.inverse()).is_equal_approx(Basis(Quaternion(Vector3.BACK,expected_phase))),"Imported input-dependent shaft/clutch follows its direct or selected-ratio phase: "+str(entry.node.name))
						if entry.data.has("tooth_count"):
							tooth_gears+=1
							var station := roundi(Geometry._relative(entry.node,contract_root).origin.z*10000.0)
							if not tooth_pairs.has(station): tooth_pairs[station]={}
							tooth_pairs[station][int(entry.data.gear_shaft_index)]={"teeth":int(entry.data.tooth_count),"angle":(entry.node.basis*entry.base.basis.inverse()).get_euler().z}
					check(coupled>=2 and tooth_gears==12,"Actual gearbox imports its coupled input/clutch and all six tooth-count pairs")
					check(countershafts==1,"Actual gearbox includes one input-dependent countershaft: "+assembly_id)
					var stations: Array=tooth_pairs.keys()
					stations.sort()
					check(stations.size()==6,"Actual gearbox retains six distinct meshing gear stations")
					for index in mini(6,stations.size()):
						var pair: Dictionary=tooth_pairs[stations[index]]
						check(pair.has(0) and pair.has(1),"Each actual gear station contains input and counter pinions")
						if not pair.has(0) or not pair.has(1): continue
						check(absf(float(pair[1].teeth)/float(pair[0].teeth)-float(spec.hardware.ratios[index]))<0.0000001,"Actual modeled tooth ratio equals the factory native transmission ratio")
						check(absf(float(pair[0].angle)*int(pair[0].teeth)+float(pair[1].angle)*int(pair[1].teeth))<0.001,"Actual imported mating gear phases remain tooth coupled")
					var old_angle: float=animation.output_phase
					var old_input: float=animation.phase
					frame=source_bench.step(3.4)
					animation.apply(0.05,frame,true,false,false,false,true)
					for entry in animation.entries:
						if entry.data.get("motion","")=="gearshaft" and int(entry.data.get("gear_shaft_index",-1))==1 and not entry.data.has("tooth_count"):
							var angle: float=(entry.node.basis*entry.base.basis.inverse()).get_euler().z
							check(absf(angle+old_angle+(float(animation.phase)-old_input)/float(spec.hardware.ratios[int(frame.gear)-1]))<0.00001,"Actual countershaft locks to the selected factory-ratio pinion on the live bench frame")
				print("WORKSHOP_ASSEMBLY ",assembly_id," ",JSON.stringify({"motion_anchors":animation.native_binding.links.size(),"root":str(contract_root.name),"recenter":str(base.origin),"max_rigid_endpoint_residual_m":animation.native_binding.max_constraint_residual}))
				assembly.free()
		var old_model: Node3D=(load("res://assets/cars/nord-race.glb") as PackedScene).instantiate()
		root.add_child(old_model)
		check(not Geometry.resolve(old_model,catalog.cars.filter(func(entry):return entry.id=="nord")[0]).authored,"Actual older Nord asset retains the legacy contract fallback")
		old_model.free()
	print("VEHICLE_GEOMETRY_TEST ",checks," checks, ",failures," failures")
	quit(failures)
