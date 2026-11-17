extends SceneTree
## Procedural CPU-only regressions: real Geometry code, no imported meshes or renderer.
const Geometry=preload("res://scripts/presentation/vehicle_geometry.gd")
const Road=preload("res://scripts/presentation/rendered_road.gd")
const Chassis=preload("res://scripts/presentation/visual_chassis.gd")
var checks:=0
var failures:=0

class RoadFixture extends RefCounted:
	var id:="chassis-fixture"
	var half_width:=8.0
	var apron:=12.0
	var kerb_width:=1.0
	var ds:=1.0
	var mode:="circuit"
	var crown:=0.05
	var grade_z:=0.0
	var grade_x:=0.0
	var corner_radius:=INF
	var height_offset:=0.0
	var project_calls:=0
	func project(x:float,z:float,_hint:int=-1)->Dictionary:
		project_calls+=1
		return {"index":int(floor(z)),"s":z,"lateral":-x,"y":height_offset+grade_z*z+grade_x*x,"radius":corner_radius}

class SampledRoadFixture extends RoadFixture:
	var py:=PackedFloat64Array([0.0,0.1,0.2,0.3,0.4])
	var radius:=PackedFloat64Array([100.0,100.0,100.0,100.0,100.0])

class CurvedMeshFixture extends SampledRoadFixture:
	var px:=PackedFloat64Array([0.0,0.4,1.0,1.4,2.0])
	var pz:=PackedFloat64Array([0.0,1.0,2.0,3.0,4.0])
	var rx:=PackedFloat64Array([-1.0,-0.98,-0.9,-0.9,-0.9])
	var rz:=PackedFloat64Array([0.0,0.2,0.435,0.435,0.435])

class CacheMeshFixture extends SampledRoadFixture:
	var px:=PackedFloat64Array([0.0,0.0,0.0,0.0,0.0])
	var pz:=PackedFloat64Array([0.0,1.0,2.0,3.0,4.0])
	var rx:=PackedFloat64Array([-1.0,-1.0,-1.0,-1.0,-1.0])
	var rz:=PackedFloat64Array([0.0,0.0,0.0,0.0,0.0])

func check(value:bool,message:String)->void:
	checks+=1
	if not value:
		failures+=1
		push_error(message)

func cached_height(track,x:float,z:float,hint:int,cache:Dictionary)->float:
	var road=Road.new()
	if road.has_method("height"):return float(road.call("height",track,x,z,hint,cache))
	return float(Road.sample(track,x,z,hint).y)

func height_cache_cases()->void:
	var track:=CacheMeshFixture.new()
	var cache:={}
	var first:=cached_height(track,-0.25,0.5,0,cache)
	var second:=cached_height(track,-0.26,0.51,0,cache)
	check(track.project_calls==1,"An interior same-triangle height reuses barycentrics without another route projection")
	check(absf(second-float(Road.sample(track,-0.26,0.51,0).y))<0.000001,"Cached height follows the actual triangle plane after movement")
	var before:=track.project_calls
	var edge:={}
	cached_height(track,-7.8,0.5,0,edge)
	cached_height(track,-7.8,0.5,0,edge)
	check(track.project_calls==before+2,"Outer asphalt cells never hide layered apron or kerb queries")
	before=track.project_calls
	var layered:={}
	cached_height(track,-7.95,0.5,0,layered)
	var layered_height:=cached_height(track,-7.95,0.51,0,layered)
	check(track.project_calls==before+2 and layered.is_empty(),"A kerb-overlap query never enters the interior triangle cache")
	check(absf(layered_height-float(Road.sample(track,-7.95,0.51,0).y))<0.000001,"Layered kerb height retains the full surface winner")
	var another:=CacheMeshFixture.new()
	another.py=PackedFloat64Array([1.0,1.1,1.2,1.3,1.4])
	var changed:=cached_height(another,-0.25,0.5,0,cache)
	check(another.project_calls==1 and absf(changed-first-1.0)<0.000001,"A triangle cache cannot cross track identity")
	Road.configure(another,{"crown":0.1})
	var updated:=cached_height(another,-0.25,0.5,0,cache)
	check(another.project_calls==2 and updated>changed+0.04,"Reconfigured source geometry invalidates cached triangles")
	# The last-to-first segment is geometrically different; an old triangle may
	# contain the same XZ on this deliberately overlapping closing fixture.
	cache.clear()
	var seam:=cached_height(track,-0.25,3.7,3,cache)
	var across_seam:=cached_height(track,-0.25,0.15,0,cache)
	check(absf(across_seam-float(Road.sample(track,-0.25,0.15,0).y))<0.000001 and seam>across_seam,"Closing-segment movement refreshes the exact triangle")
	var rig:=fixture()
	rig.state.corners.fl.road_cache={"a":Vector3.ONE}
	Geometry.reset_visual_pose(rig.state)
	check(rig.state.corners.fl.road_cache.is_empty(),"Reset clears corner triangle history together with spring energy")
	rig.carrier.free()

func fixture(authored:bool=true,spec:Dictionary={})->Dictionary:
	if spec.is_empty():spec={"body":{"L":4.1,"W":1.8,"wheelR":0.33,"track":1.6},"phys":{"wb":2.5,"mass":1.0,"steer":49.0}}
	var wb:=float(spec.phys.wb)
	var track_width:=float(spec.body.track)
	var radius:=float(spec.body.wheelR)
	var carrier:=Node3D.new()
	root.add_child(carrier)
	var model:=Node3D.new()
	carrier.add_child(model)
	if authored:model.set_meta("extras",{"vehicle_geometry":{"schema_version":1,"wheelbase":wb,"track":track_width,"wheel_radius":radius,"wheel_width":0.258,"axles_z":[wb*0.5,-wb*0.5],"wheel_center_y":radius,"steer_limit_deg":49.0,"suspension_jounce":0.065,"suspension_rebound":0.055}})
	for tag in ["fl","fr","rl","rr"]:
		var pivot:=Node3D.new()
		pivot.name="wheel_"+tag
		pivot.position=Vector3(track_width*0.5*(1.0 if tag.ends_with("l") else -1.0),radius,wb*0.5*(1.0 if tag.begins_with("f") else -1.0))
		model.add_child(pivot)
		var spin:=Node3D.new()
		spin.name="wheel_spin_"+tag
		pivot.add_child(spin)
	return {"carrier":carrier,"model":model,"state":Geometry.bind(model,spec)}

func fleet_cases()->void:
	var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	for spec in catalog.cars:
		var rig:=fixture(false,spec)
		var road:=RoadFixture.new()
		road.grade_z=0.10
		var vehicle:={"pos":Vector3(0,0,20),"yaw":0.2,"a_long":5.0,"last_lat_accel":0.7,"setup":spec.setup}
		Geometry.ground_carrier(rig.carrier,rig.state,vehicle,road)
		for frame in 120:Geometry.apply(rig.state,vehicle,1.0/60.0,road)
		check(float(rig.state.body_pitch)<0.0 and float(rig.state.body_roll)<0.0,"Catalog dimensions and mass retain basic load response: "+str(spec.id))
		for tag in Geometry.TAGS:
			var hub:Vector3=rig.state.corners[tag].pivot.global_position
			check(absf(hub.y-float(spec.body.wheelR)-float(Road.sample(road,hub.x,hub.z).y))<0.005,"Catalog basic wheel contact stays on visible road: "+str(spec.id)+"/"+tag)
		rig.carrier.free()

func actual_track_query_cases()->void:
	var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var native_track=load("res://scripts/driving/native_track.gd")
	for source in catalog.tracks:
		if source.get("mode","")=="drag":continue
		var track=native_track.new(source)
		Road.configure(track,source)
		var exact:=0
		for fraction in [.013,.071,.137,.244,.379,.513,.627,.758,.891,.983]:
			var point:Dictionary=track.at(track.length*fraction)
			for lateral in [-track.half_width*0.7,0.0,track.half_width*0.7]:
				var sample:Dictionary=Road.sample(track,point.x+point.rx*lateral,point.z+point.rz*lateral)
				if bool(sample.get("rendered_triangle",false)):exact+=1
		check(exact==30,"Every actual-track driving-lane query finds a bounded exported triangle: "+str(source.id))
		var warm:Dictionary=track.at(track.length*0.244)
		var started:=Time.get_ticks_usec()
		for sample_index in 1000:Road.sample(track,warm.x,warm.z,warm.index)
		var full_usec:=float(Time.get_ticks_usec()-started)/1000.0
		var cache:={}
		Road.height(track,warm.x,warm.z,warm.index,cache)
		started=Time.get_ticks_usec()
		for sample_index in 1000:Road.height(track,warm.x,warm.z,warm.index,cache)
		print("RENDERED_ROAD_QUERY ",str(source.id)," full_us=",full_usec," height_cache_us=",float(Time.get_ticks_usec()-started)/1000.0)
		cache.clear()
		for arc in [track.length-0.75,track.length-0.15,0.15,0.75]:
			var seam:Dictionary=track.at(arc)
			check(absf(Road.height(track,seam.x,seam.z,seam.index,cache)-float(Road.sample(track,seam.x,seam.z,seam.index).y))<0.000001,"Height cache agrees with the exact surface across the actual route seam: "+str(source.id))

func load_cases()->void:
	for heading in [0.0,PI*0.5]:
		for side in [-1.0,1.0]:
			var road:=RoadFixture.new()
			road.crown=0.0
			var rig:=fixture()
			var vehicle:={"pos":Vector3.ZERO,"yaw":heading,"a_long":0.0,"last_lat_accel":side*0.8,"surface":{"index":0}}
			var before:=vehicle.duplicate(true)
			Geometry.ground_carrier(rig.carrier,rig.state,vehicle,road)
			for frame in 180:Geometry.apply(rig.state,vehicle,1.0/60.0,road)
			var left:Vector3=rig.model.global_transform*Vector3(0.8,1.0,0)
			var right:Vector3=rig.model.global_transform*Vector3(-0.8,1.0,0)
			check((left.y-right.y)*side<0.0,"Body rolls outward at arbitrary yaw and either steering direction")
			check((float(rig.state.corners.fl.travel)-float(rig.state.corners.fr.travel))*side>0.0,"Outside wheel compresses while inside wheel extends")
			check(vehicle==before,"Visual suspension never writes input telemetry")
			rig.carrier.free()
	for ax in [-5.0,5.0]:
		var rig:=fixture()
		for frame in 180:Geometry.apply(rig.state,{"a_long":ax,"last_lat_accel":0.0},1.0/60.0)
		check(float(rig.state.body_pitch)*ax<0.0,"Actual longitudinal force gives nose-up acceleration and nose-down braking")
		check((float(rig.state.corners.fl.travel)-float(rig.state.corners.rl.travel))*ax<0.0,"Longitudinal load transfers between the correct axles")
		var frozen:Transform3D=rig.model.transform
		var velocity:Vector3=rig.state.chassis.velocity
		for frame in 30:Geometry.apply(rig.state,{"a_long":-ax,"last_lat_accel":1.0},0.0)
		check(rig.model.transform==frozen and rig.state.chassis.velocity==velocity,"Pause freezes the complete sprung response")
		rig.carrier.free()
	var rig:=fixture()
	for frame in 180:Geometry.apply(rig.state,{"a_long":0.0,"last_lat_accel":0.0,"throttle":1.0,"body_drop":0.0198,"pitch":-0.04},1.0/60.0)
	check(absf(float(rig.state.body_drop))<0.000001 and absf(float(rig.state.body_pitch))<0.000001,"Steady throttle without acceleration cannot invent weight transfer")
	var pos:={"a_long":5.0,"last_lat_accel":0.8,"pos":Vector3.ZERO}
	for frame in 120:Geometry.apply(rig.state,pos,1.0/60.0)
	pos.pos=Vector3(100,0,0)
	Geometry.apply(rig.state,pos,0.0)
	check(rig.state.chassis.q==Vector3.ZERO and rig.state.chassis.velocity==Vector3.ZERO,"Teleport discards previous spring energy")
	rig.carrier.free()
	var normal:=fixture()
	var heavy:=fixture()
	heavy.state.chassis.spec.phys.mass=2.0
	var stiff:=fixture()
	var tuned:={"values":{"springF":140.0,"springR":140.0,"arbF":50.0,"arbR":50.0}}
	for frame in 240:
		Geometry.apply(normal.state,{"a_long":4.0,"last_lat_accel":0.5},1.0/60.0)
		Geometry.apply(heavy.state,{"a_long":4.0,"last_lat_accel":0.5},1.0/60.0)
		Geometry.apply(stiff.state,{"a_long":4.0,"last_lat_accel":0.5,"setup":tuned},1.0/60.0)
	check(absf(float(heavy.state.body_pitch)/float(normal.state.body_pitch)-2.0)<0.02,"Actual kilogram mass changes static pitch load")
	check(absf(float(stiff.state.body_roll)/float(normal.state.body_roll)-0.5)<0.02,"Doubled equivalent wheel rates halve settled roll")
	normal.carrier.free()
	heavy.carrier.free()
	stiff.carrier.free()
	var results:={}
	for fps in [30,60,120]:
		var sample:=fixture()
		for frame in fps:Geometry.apply(sample.state,{"a_long":4.0,"last_lat_accel":0.5},1.0/float(fps))
		results[fps]=sample.state.chassis.q
		sample.carrier.free()
	check(results[30].distance_to(results[120])<0.0001 and results[60].distance_to(results[120])<0.0001,"Small stable substeps preserve response across 30 60 and 120 FPS")

func road_cases()->void:
	var road:=RoadFixture.new()
	check(absf(float(Road.sample(road,0.0,4.0).y)-0.07)<0.00001,"Rendered contact includes asphalt base and crown")
	check(absf(float(Road.sample(road,9.0,4.0).y)+0.025)<0.00001,"Straight run-off has no imaginary kerb")
	road.corner_radius=100.0
	check(absf(float(Road.sample(road,9.0,4.0).y)-(0.07+0.035*sin(4.0/1.6)))<0.00001,"Slow-corner kerb uses exported raised sinusoidal rails")
	var seam:=SampledRoadFixture.new()
	seam.crown=0.0
	check(absf(float(Road.sample(seam,0.0,4.5).y)-0.22)<0.00001,"Odd-sized sampled ribbons interpolate their short closing segment to source zero")
	check(absf(float(Road.sample(seam,9.0,4.5).y)-(0.27+0.0175*sin(4.0/1.6)))<0.00001,"Closing kerb follows its actual source-zero endpoint and segment radius")
	var curved:=CurvedMeshFixture.new()
	curved.crown=0.0
	var rail_width:=curved.half_width*2.0/18.0
	var a:=Vector3(0.0,0.02,0.0)
	var b:=Vector3(-rail_width,0.02,0.0)
	var c:=Vector3(1.0-rail_width*0.9,0.22,2.0+rail_width*0.435)
	var inside:=a*0.2+b*0.3+c*0.5
	check(absf(float(Road.sample(curved,inside.x,inside.z).y)-inside.y)<0.000001,"Curved graded ribbon contact follows its actual triangle plane instead of tangent projection")
	for heading in [0.0,PI*0.5]:
		for slope in [-0.13,0.13]:
			var rig:=fixture()
			road=RoadFixture.new()
			road.grade_z=slope
			var vehicle:={"pos":Vector3(0,-0.5,20),"yaw":heading,"a_long":0.0,"last_lat_accel":0.0}
			Geometry.ground_carrier(rig.carrier,rig.state,vehicle,road)
			Geometry.apply(rig.state,vehicle,1.0/60.0,road)
			check(rig.state.body_pose_reachable,"Neutral body remains reachable on uphill downhill and cross-fall")
			for tag in Geometry.TAGS:
				var hub:Vector3=rig.state.corners[tag].pivot.global_position
				check(absf(hub.y-0.33-float(Road.sample(road,hub.x,hub.z).y))<0.005,"Ground contact survives 13 percent grade and sideways heading")
			rig.carrier.free()
	var rig:=fixture()
	road=RoadFixture.new()
	var vehicle:={"pos":Vector3.ZERO,"yaw":0.0,"a_long":0.0,"last_lat_accel":0.0}
	Geometry.ground_carrier(rig.carrier,rig.state,vehicle,road)
	Geometry.apply(rig.state,vehicle,1.0/60.0,road)
	road.height_offset=0.025
	var peak:=0.0
	for frame in 120:
		Geometry.ground_carrier(rig.carrier,rig.state,vehicle,road)
		Geometry.apply(rig.state,vehicle,1.0/60.0,road)
		peak=maxf(peak,absf(float(rig.state.body_drop)))
	check(peak>0.001 and absf(float(rig.state.body_drop))<0.0001,"A real support-height bump excites and then settles body heave")
	rig.carrier.free()
	# Native physics advances at 60Hz even when the renderer calls apply at 120Hz.
	rig=fixture()
	road=RoadFixture.new()
	road.crown=0.0
	road.grade_z=0.1
	vehicle={"pos":Vector3.ZERO,"yaw":0.0,"vx":0.0,"vz":30.0,"a_long":0.0,"last_lat_accel":0.0}
	var noise:=0.0
	for frame in 240:
		if frame%2==0:vehicle.pos.z+=0.5
		Geometry.ground_carrier(rig.carrier,rig.state,vehicle,road)
		Geometry.apply(rig.state,vehicle,1.0/120.0,road)
		if frame>120:noise=maxf(noise,absf(float(rig.state.body_drop)))
	check(noise<0.00001,"A steady grade cannot inject heave when 120Hz rendering repeats 60Hz physics poses")
	rig.carrier.free()

func run()->void:
	var road:=RoadFixture.new()
	var rig:=fixture()
	# The old adapter visibly leans inward for the existing positive driver-right g.
	Geometry.apply(rig.state,{"roll":0.03,"pitch":0.0,"body_drop":0.0},0.016)
	check(rig.model.basis.x.y<0.0,"Positive driver-right load lowers the outside left body")
	# Acceleration fields are authoritative; old pedal-derived pose must be ignored.
	for frame in 120:Geometry.apply(rig.state,{"a_long":0.0,"last_lat_accel":0.0,"pitch":0.022,"roll":0.0,"body_drop":0.0242,"brake":1.0},1.0/60.0)
	check(absf(rig.model.rotation.x)<0.00001 and absf(rig.model.position.y)<0.00001,"A held brake at rest cannot create pitch or body sink")
	var adapter=Geometry.new()
	check(adapter.has_method("ground_carrier"),"Presentation exposes rendered-road support without changing native position")
	if adapter.has_method("ground_carrier"):
		road.grade_z=0.13
		var vehicle:={"pos":Vector3(0,-0.2,20),"yaw":0.0,"a_long":0.0,"last_lat_accel":0.0,"surface":{"index":20}}
		adapter.call("ground_carrier",rig.carrier,rig.state,vehicle,road)
		Geometry.apply(rig.state,vehicle,1.0/60.0,road)
		check(vehicle.pos==Vector3(0,-0.2,20),"Grounding never changes native lagged position")
		for tag in Geometry.TAGS:
			var hub:Vector3=rig.state.corners[tag].pivot.global_position
			var expected:float=road.grade_z*hub.z+0.02+road.crown*(1.0-pow(hub.x/road.half_width,2.0))
			check(absf(hub.y-0.33-expected)<0.005,"Tyre remains on visible crowned 13 percent road: "+tag)
		rig.carrier.free()
		var legacy:=fixture(false)
		adapter.call("ground_carrier",legacy.carrier,legacy.state,vehicle,road)
		for frame in 120:Geometry.apply(legacy.state,{"a_long":5.0,"last_lat_accel":0.8},1.0/60.0,road)
		check(legacy.model.rotation.x<0.0 and legacy.model.basis.x.y<0.0,"Legacy cars also lift the nose and roll outward under actual loads")
		var largest:=0.0
		for tag in Geometry.TAGS:largest=maxf(largest,absf(float(legacy.state.corners[tag].travel)))
		check(largest>0.001,"Legacy wheel suspension follows its own body pose")
		legacy.carrier.free()
	else:rig.carrier.free()
	var empty:=Node3D.new()
	root.add_child(empty)
	var empty_state:=Geometry.bind(empty,{"body":{},"phys":{}})
	Geometry.ground_carrier(empty,empty_state,{"pos":Vector3(4,5,6),"yaw":0.4,"g_pitch":0.02,"g_roll":0.01},null)
	check(empty.global_position==Vector3(4,5,6),"Missing road or wheel probes retain basic carrier following")
	empty.free()
	load_cases()
	road_cases()
	fleet_cases()
	actual_track_query_cases()
	height_cache_cases()
	print("CHASSIS_MOTION_TEST ",checks," checks, ",failures," failures")
	quit(failures)

func _initialize()->void:call_deferred("run")
