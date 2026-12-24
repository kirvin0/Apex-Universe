extends SceneTree
## Glass apertures, eye positions and optics from all ten retained player cars.
const Rig=preload("res://scripts/presentation/cockpit_presentation.gd")
const Assets=preload("res://assets/native_assets.gd")
const Glazing=preload("res://scripts/presentation/vehicle_glazing.gd")
const SAMPLE={"rpm":900,"gear":1,"speed_kmh":30,"forward_speed":8,"over_rev":false,"powertrain":{"idle":900,"redline":7200}}
var checks:=0
var failures:=0

func check(value: bool,message: String) -> void:
	checks+=1
	if not value:
		failures+=1
		push_error(message)

func _initialize() -> void:call_deferred("run")

func aim(camera: Camera3D,model: Node3D,seat: Vector3,face: MeshInstance3D) -> void:
	camera.global_position=model.to_global(seat)
	camera.look_at(face.to_global(face.mesh.get_aabb().get_center()),model.global_basis.y)

func local_uv(entry: Dictionary,model: Node3D,point: Vector3) -> Vector2:
	return entry.camera.unproject_position(model.to_global(point))/Vector2(entry.viewport.size)

func run() -> void:
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.current=true
	var venue:=load("res://assets/reflections/apex-park-sectors.jpg") as Texture2D
	var cars: Array=catalog.cars.duplicate()
	# Also exercise both installed V12 cabins. The unmodified source has its own seat.
	for quality in ["low","high"]:
		var custom: Dictionary=catalog.cars.filter(func(c):return c.id=="pinnacle").front().duplicate()
		custom["cabin_kit"]=quality
		cars.append(custom)
	var rally: Dictionary=catalog.cars.filter(func(c):return c.id=="kerbside").front().duplicate()
	rally["cabin_kit"]="rally"
	cars.append(rally)
	for spec: Dictionary in cars:
		check(Assets.PAINT_PROFILES.has(spec.id),spec.id+" has an assigned paint calibration")
		var mirror:=Glazing.mirror_finish(venue,false)
		var model: Node3D=load("res://assets/cars/%s-player.glb"%spec.id).instantiate()
		root.add_child(model)
		Assets.apply_source_visibility(model)
		if spec.get("cabin_kit","")=="rally":
			preload("res://scripts/presentation/kerbside_body.gd").install(model,false)
			check(model.find_child("KT06Tub",true,false)!=null,"Kerbside installed cabin present")
		elif spec.has("cabin_kit"):
			preload("res://scripts/presentation/pinnacle_body.gd").install(model,false,spec.cabin_kit)
			check(model.find_child("PV05Tub",true,false)!=null,"Pinnacle "+spec.cabin_kit+" kit installed")
		Glazing.apply(model,false,venue,mirror)
		var rig:=Rig.new()
		root.add_child(rig)
		rig.main_camera=camera
		rig.setup(model,spec)
		rig.isolate_player_from_mirrors()
		var e: Dictionary=spec.cockpit.eye
		var seat:=Vector3(e.x,e.y,e.z)
		if spec.get("cabin_kit","")=="rally":seat=preload("res://scripts/presentation/kerbside_trim.gd").EYE
		elif spec.has("cabin_kit"):seat=preload("res://scripts/presentation/pinnacle_trim.gd").EYE
		check(rig.mirrors.size()==(2 if spec.id=="stratos" else 3),"%s retains its installed mirror hardware"%spec.id)
		for preset in ["low","medium","high","cinematic"]:
			rig.configure_quality(preset)
			for entry: Dictionary in rig.mirrors:
				var surface: Dictionary=rig.roles[entry.role]
				var face: MeshInstance3D=surface.face
				var center:=model.to_local(face.to_global(face.mesh.get_aabb().get_center()))
				var lane:=0.0 if entry.role=="mirror_center" else 2.8*signf(center.x)
				var target:=Vector3(lane,center.y,-24)
				var label:="%s/%s/%s"%[spec.id+"-"+spec.get("cabin_kit","source"),preset,entry.role]
				for step in 2:
					# Translate, bank, pitch and turn the car; the eye stays on its seat.
					model.transform=Transform3D(Basis.from_euler(Vector3(.05,1.3,-.08)*step),Vector3(-81,6,137)*step)
					aim(camera,model,seat,face)
					rig.tick(SAMPLE,.05,false)
					check(face.material_override==surface.original_material,label+" restores the prior material override")
					check(face.get_active_material(0)==mirror,label+" reflects the venue outside the cockpit")
					var requests: int=entry.render_requests
					for i in 4:
						var previous:=rig.mirror_render_requests
						rig.tick(SAMPLE,1./60.,true)
						check(rig.mirror_render_requests-previous<=1,label+" shares the cold-start frame budget")
					check(entry.render_requests>requests and face.material_override==surface.live_mirror_material,label+" glass resumes when the cockpit returns")
					var horizon:=local_uv(entry,model,target)
					check(horizon.distance_to(Vector2(.5,.5))<.035,label+" rear-lane horizon stays centered in the moving car")
					var left:=local_uv(entry,model,target+Vector3.RIGHT*.7)
					var right:=local_uv(entry,model,target-Vector3.RIGHT*.7)
					var span:float=1.4/(left.x-right.x)
					var expected:=40. if entry.role=="mirror_center" else 48.
					check(absf(rad_to_deg(2.*atan(span/48.))-expected)<3.,label+" calibrated lane coverage at 24 metres")
					check(entry.camera.far>=camera.far-.1,label+" rear road reaches the horizon")
					check(left.x>right.x and left.x<1.0 and right.x>0.0,label+" both sides of rear traffic fit and reflect in the correct order")
				camera.global_position+=model.global_basis.x*.035
				rig._mirror_projection(entry)
				check(absf(local_uv(entry,model,target).x-.5)>.01,label+" moving the eye changes the reflection")
				check((entry.camera.cull_mask & Rig.OWNER_LAYER)==0 and (camera.cull_mask & Rig.OWNER_LAYER)!=0,label+" only the reflection excludes the player's bulkhead")
		rig.shutdown()
		rig.free()
		model.free()
	print("MIRROR_FLEET_TEST ",checks," checks, ",failures," failures")
	quit(1 if failures>0 else 0)
