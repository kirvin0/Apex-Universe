extends SceneTree
## Actual imported player rigs, not only procedural geometry fixtures.
const Geometry=preload("res://scripts/presentation/vehicle_geometry.gd")
var checks:=0
var failures:=0
class FlatRoad extends RefCounted:
	var id:="fleet-contact-fixture"
	var half_width:=20.0
	var apron:=30.0
	var kerb_width:=0.0
	var ds:=1.0
	var mode:="circuit"
	var crown:=0.0
	func project(x:float,z:float,_hint:int=-1)->Dictionary:return {"y":0.0,"s":z,"lateral":x,"index":0,"radius":INF}
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures+=1;push_error(message)
func _initialize() -> void:call_deferred("run")
func run() -> void:
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var road:=FlatRoad.new();var report: Array=[]
	for spec: Dictionary in catalog.cars:
		var path:="res://assets/cars/"+str(spec.id)+"-player.glb"
		if not ResourceLoader.exists(path):path="res://assets/cars/"+str(spec.id)+".glb"
		var carrier:=Node3D.new();root.add_child(carrier)
		var model: Node3D=(load(path) as PackedScene).instantiate();carrier.add_child(model)
		var binding: Dictionary=Geometry.bind(model,spec)
		var car:={"pos":Vector3.ZERO,"yaw":0.0,"g_pitch":0.0,"g_roll":0.0,"a_long":0.0,"last_lat_accel":0.0,"forward_speed":20.0,"steer":0.0,"brake":0.0,"setup":spec.setup,"powertrain":{"mass":float(spec.phys.mass)*1180.0}}
		var maximum:=0.0
		for yaw in [0.0,PI/2]:
			car.yaw=yaw
			for lateral in [-1.0,1.0]:
				Geometry.reset_visual_pose(binding);car.last_lat_accel=lateral
				for frame in 90:Geometry.ground_carrier(carrier,binding,car,road);Geometry.apply(binding,car,1.0/60,road)
				check(float(binding.body_roll)*lateral<-.001,"Imported rig leans outward "+str(spec.id)+" yaw="+str(yaw))
				check((float(binding.corners.fl.travel)-float(binding.corners.fr.travel))*lateral>.001,"Outside suspension compresses on actual rig "+str(spec.id))
				for corner: Dictionary in binding.corners.values():
					check(is_instance_valid(corner.pivot),"Actual wheel pivot retained "+str(spec.id))
					if is_instance_valid(corner.pivot):maximum=maxf(maximum,absf(corner.pivot.global_position.y-float(binding.geometry.wheel_radius)-.02))
		car.last_lat_accel=0.0;car.a_long=5.0;Geometry.reset_visual_pose(binding)
		for frame in 90:Geometry.ground_carrier(carrier,binding,car,road);Geometry.apply(binding,car,1.0/60,road)
		check(float(binding.body_pitch)<-.001,"Actual acceleration raises nose "+str(spec.id))
		check(maximum<.003,"Imported wheel centers retain rendered-road contact "+str(spec.id)+": "+str(maximum))
		if binding.geometry.has("steering_hardpoints") and binding.geometry.authored:
			# The steering hardpoint must follow the inclined upright, even
			# for opposite jounce on the two sides at steering lock.
			for lean in [-.065,-.026,0.,.025]:
				for command in [-.41,0.,.41]:
					binding.corners.fl.travel=.032
					binding.corners.fr.travel=-.026
					Geometry._apply_corner_kinematics(binding,command,true,lean)
					Geometry._apply_links(binding)
					check(binding.steering_reachable and binding.max_constraint_residual<.0005,
						"Rigid steering at camber "+str(lean)+" and lock "+str(command)+" "+str(spec.id))
		report.append({"car":spec.id,"authored_links":binding.geometry.authored,"max_contact_error_m":maximum})
		carrier.free()
		await process_frame
	print("FLEET_CHASSIS_TEST ",checks," checks, ",failures," failures ",JSON.stringify(report));quit(failures)
