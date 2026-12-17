extends SceneTree
## Exercise imported wheel rigs under load. Compare the rendered pose with
## the actual support patch. At speed the pose is after integration and
## the suspension forces belong to the beginning of the 1/60 s step.
const Drive=preload("res://scripts/roam/drive.gd")
const Rig=preload("res://tests/valley_range.gd")
const Soil=preload("res://scripts/roam/ground.gd")
const Rigging=preload("res://scripts/presentation/vehicle_geometry.gd")
const Native=preload("res://assets/native_assets.gd")
const DT:=1./60.
var checks:=0
var failed:=0

func check(ok:bool,msg:String):
	checks+=1
	if not ok:
		failed+=1
		push_error(msg)

func _initialize():
	call_deferred("begin")

func begin():
	var cars:Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars
	for spec in cars:
		var id:String=spec.id
		var pivot:=Node3D.new()
		root.add_child(pivot)
		var body=load("res://assets/cars/%s-player.glb"%id).instantiate()
		pivot.add_child(body)
		Native.apply_source_visibility(body)
		if id in ["nord","veloce","tempest"]:
			load("res://scripts/presentation/"+id+"_body.gd").install(body,false)
		var rig=Rigging.bind(body,spec)
		var radius:float=rig.geometry.wheel_radius
		var course:=Rig.new()
		course.lane=Soil.BOG
		var sim:=Drive.new()
		sim.open(course,spec,Vector3(0,0,5))
		var car=sim.player
		for k in 4:
			var tag:String=Rigging.TAGS[k]
			var spin=body.find_child("wheel_spin_"+tag,true,false)
			var width:=Rigging.bounds(body,spin).size.x
			var w=car.wheels[k]
			check(absf(width-w.width)<.004,"%s/%s imported width %.4f physical %.4f"%[id,tag,width,w.width])
			check(absf(w.radius-radius)<.0001,"%s/%s wheel radius"%[id,tag])
		var worst:=0.
		var total:=0.
		var n:=0
		for i in 200:
			sim.step(DT,{"throttle":1.} if i else {})
			Rigging.ground_carrier(pivot,rig,car,sim.track)
			Rigging.apply(rig,car,DT,sim.track,false)
			for k in 4:
				var pos:Vector3=rig.corners[Rigging.TAGS[k]].pivot.global_position
				var w=car.wheels[k]
				if i==0:
					check(Vector2(pos.x,pos.z).distance_to(w.patch.at)<.001,
						"%s/%s footprint centred"%[id,Rigging.TAGS[k]])
				if w.normal>.25:
					var margin:=absf(pos.y-radius-w.footprint_y)
					worst=maxf(worst,margin)
					total+=margin
					n+=1
		check(n>400 and total/n<.012,"%s mean vertical error on loaded wheels"%id)
		check(worst<.038,"%s peak vertical error on loaded wheels"%id)
		print("%s / %d loaded tyre measurements, %.2f mean, %.2f peak mm"%[id,n,total*1000./maxi(n,1),worst*1000.])
		pivot.free()
	print("Valley contact geometry: %d checks, %d failed"%[checks,failed])
	quit(1 if failed>0 else 0)
