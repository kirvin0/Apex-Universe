extends SceneTree
## Renderer-independent fleet contract. The dummy backend validates the
## shaders and geometry. Pixel / mirror checks still require a game capture.
const View=preload("res://scripts/roam/civil_view.gd")
const Driver=preload("res://scripts/roam/civil_driver.gd")
const Art=preload("res://scripts/roam/civil_art.gd")
const Mixer=preload("res://scripts/audio/native_audio.gd")
const DT:=1./60.
var tests:=0
var failures:=0

class Stage extends Node3D:
	var camera:=Camera3D.new()
	var native_audio:=Mixer.new()
	var camera_mode:="chase"

func expect(ok:bool,what:String)->void:
	tests+=1
	if not ok:
		push_error(what)
		failures+=1

func _initialize()->void:
	call_deferred("_test")

func _geometry(civil:View)->void:
	var livery:Dictionary={}
	for k in 8:
		var old:=100000
		var lights:Dictionary={}
		for i in 3:
			var mesh:=civil.bank[k*3+i]
			var data:=mesh.surface_get_arrays(0)
			var uv:PackedVector2Array=data[Mesh.ARRAY_TEX_UV]
			var vertices:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
			var index:PackedInt32Array=data[Mesh.ARRAY_INDEX]
			var normals:PackedVector3Array=data[Mesh.ARRAY_NORMAL]
			var spec:Array=Driver.CARS[k]
			var at:=mesh.get_aabb()
			expect(absf(at.size.z-spec[0])<.51 and absf(at.size.x-spec[1])<.52 and absf(at.size.y-spec[2])<.13,"Envelope %s / %s"%[k,i])
			expect(mesh.get_surface_count()==(2 if i==0 else 1),"Shared opaque surface, near glass only")
			expect(index.size()<old,"Descending triangle budget")
			old=index.size()
			var ids:Dictionary={}
			var pivots:Dictionary={}
			var normals_ok:=true
			var stations:PackedVector3Array=[]
			for j in range(0,uv.size(),4):
				var tag:=int(uv[j].x)
				ids[tag]=true
				if uv[j].y>0.:pivots[data[Mesh.ARRAY_TEX_UV2][j]]=true
				if tag in [Art.HEAD,Art.STOP,Art.HIGH_STOP,Art.REVERSE]:stations.append(vertices[j])
				var a:=vertices[j]
				var cross:=(vertices[j+1]-a).cross(vertices[j+3]-a)
				var first:=j/4*6
				if (index[first+1]==j+2)!=(cross.dot(normals[j])>0.):normals_ok=false
			expect(normals_ok,"Faces and outward normals agree")
			expect(pivots.size()==(6 if k==7 else 4),"Each wheel has its own physical centre")
			expect(ids.has_all([Art.PAINT,Art.STOP,Art.HEAD,Art.TURN,Art.HIGH_STOP,Art.REVERSE]),"Signal set present even at distance")
			if i==0:
				lights.points=stations
				expect(ids.has(Art.CLOTH) and ids.has(Art.PLATE),"Close driver and registration")
				if k>=6:expect(ids.has(Art.BADGE),"Commercial identity")
				expect(civil.sound.loops[k] and civil.sound.loops[k].loop_end>2000,"Warm engine loop")
				livery[View.finish(k,878+k)]=true
			else:expect(lights.points==stations,"Brake, reverse and forward lamps remain in place")
	expect(livery.size()==8,"Stable identity variation")

func _motion(stage:Stage,civil:View)->void:
	# Compare the actual mesh with the player's fixed-step presentation
	# clock. An NPC at identical velocity must not surge back and forth.
	for period in [1,3,9]:
		var car:=Driver.make(1200+period,1,77,0,0.)
		car.speed=24.
		car.dir=Vector2.RIGHT
		car.vel=car.dir*car.speed
		var previous:=.0
		var worst:=.0
		var repeated:=0
		for i in range(240):
			var step:=i/2
			car.age=step*DT
			car.update=(step/period)*period*DT
			car.pos=Vector3(car.update*car.speed,0.,-27.*period)
			var source:Vector3=car.pos
			var phase:float=(i%2)*DT*.5
			civil.update(stage,[car],DT*.5,phase-DT)
			var x:float=civil.active[car.id].node.global_position.x
			if i>1:
				worst=maxf(worst,absf(x-previous-car.speed*DT*.5))
				if x==previous:repeated+=1
			previous=x
			if car.pos!=source:
				expect(false,"Collision pose is read-only")
				break
		print("Civil 120 Hz / ",period," ticks, repeated ",repeated,", max stride error m ",worst)
		expect(worst<.0001 and not repeated,"Continuous fixed-step mesh motion, cadence "+str(period))
		expect(absf(previous-car.speed*(car.age+DT*.5-DT))<.0001,"Player and traffic share a presentation clock")
		car.erase("update")
		car._at=car.age
		civil.update(stage,[car],DT*.5,-DT)
		expect(civil.active[car.id].node.global_position==car.pos,"Do not extrapolate a guest pose twice")

func _bend(stage:Stage,civil:View)->void:
	# Include a crossing of the heading angle wrap on a sparse bend.
	var car:=Driver.make(1222,1,77,0,0.)
	car.speed=18.
	var turn:=.27
	var radius:float=car.speed/turn
	var error:=0.
	var facing:=0.
	for i in 240:
		car.age=(i/2)*DT
		car.update=(i/18)*.15
		var angle:float=2.9+turn*car.update
		car.dir=Vector2.from_angle(angle)
		car.pos=Vector3(car.dir.y*radius,0.,-250.-car.dir.x*radius)
		car.vel=car.dir.rotated(-turn*.075)*car.speed
		var offset:float=(i%2)*DT*.5-DT
		civil.update(stage,[car],DT*.5,offset)
		if i<36:continue
		var expected:=Vector2.from_angle(2.9+turn*(car.age+offset))
		var pose:Transform3D=civil.active[car.id].node.global_transform
		var target:=Vector3(expected.y*radius,0.,-250.-expected.x*radius)
		error=maxf(error,pose.origin.distance_to(target))
		facing=maxf(facing,absf(expected.angle_to(Vector2(-pose.basis.z.x,-pose.basis.z.z))))
	print("Civil bend, max position error m ",error,", yaw error rad ",facing)
	expect(error<.012 and facing<.0001,"Sparse bend coasts continuously through heading wrap")

func _test()->void:
	var stage:=Stage.new()
	root.add_child(stage)
	stage.add_child(stage.camera)
	stage.add_child(stage.native_audio)
	stage.camera.current=true
	stage.camera.position.y=1.5
	stage.camera.far=5000.
	var audio:=stage.native_audio
	var cars:Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars
	audio.configure(cars[0],{"camera":"chase","rivalVolume":1.,"roadVolume":1.,"audioQuality":"high"})
	audio.prepare_ambience("valley")
	audio.race_active=true
	audio._listener_right=Vector3.RIGHT
	var civil:=View.new()
	var buses:=AudioServer.bus_count
	var starting_nodes:=stage.get_child_count()
	var begin:=Time.get_ticks_usec()
	civil.prepare(stage)
	civil.prepare(stage)
	print("Fleet prepare ms ",(Time.get_ticks_usec()-begin)/1000.)
	expect(civil.bank.size()==24,"One cache per view")
	civil.prime(stage)
	expect(civil.warm.size()==3,"All LODs can warm on the actual viewport")
	civil.unprime()
	_geometry(civil)
	_motion(stage,civil)
	_bend(stage,civil)
	var car:=Driver.make(1001,6,1234567,0,0.)
	car.pos=Vector3(0,0,-8)
	car.dir=Vector2.DOWN
	car.speed=17.
	car.steer=.022
	car.pitch=.051
	car.roll=.018
	car.accel=-3.
	car.lamps=1|2|4|8|16|32
	car.age=.1
	civil.update(stage,[car],DT)
	var rig:View.Slot=civil.active[car.id]
	var node:=rig.node
	var voice=civil.sound.pool.back()
	var basis:=node.global_basis
	expect(civil.shown==1 and civil.voices==1,"Nearest source and forward frustum")
	expect(-basis.z.y>0. and basis.x.y>0.,"Uphill and banking orientation")
	expect(rig.lean.x<0. and rig.lean.y>0.,"Braking dive and outward lean independent of wheels")
	expect(voice.horn_held and voice.rate>1.,"Authoritative horn and approaching Doppler")
	expect(voice.engine.bus==audio.bus_names.rivalVolume and voice.tread.stream==audio.terrain_sound.bank[0],"Native tunnel bus and tyre source")
	expect(View.lamps(63,.1)==63 and View.lamps(63,.43)==57 and View.lamps(63,.814)==63,"Simultaneous hazards preserve steady lights")
	var phase:=rig.phase
	civil.update(stage,[car],DT)
	expect(is_equal_approx(rig.phase,fposmod(phase+car.speed*DT/Art.RADIUS[car.kind],TAU)),"Physical rolling angle")
	car.dir=Vector2.UP
	car.lamps=8
	for i in 30:civil.update(stage,[car],DT)
	expect(voice.rate<1. and not voice.horn_held,"Receding Doppler and horn release")
	var outside:float=voice.engine.volume_db
	var hiss:float=voice.tread.volume_db
	stage.camera_mode="cockpit"
	for i in 40:civil.update(stage,[car],DT)
	expect(voice.engine.volume_db<outside-3. and voice.tread.volume_db<hiss-6. and voice.tread.attenuation_filter_cutoff_hz<2600.,"Cabin filtering")
	var identity:=View.finish(car.kind,car.seed)
	for z in [-39.,-51.,-130.,-146.,-122.,-105.,-30.,40.]:
		car.pos.z=z
		civil.update(stage,[car],DT)
		expect(rig.node==node and View.finish(rig.kind,rig.seed)==identity,"Stable model through LOD / camera changes")
		if z==-39.:expect(rig.level==0,"Near hysteresis")
		if z==-122.:expect(rig.level==2,"Far hysteresis")
	expect(civil.shown==0 and node.visible,"A car behind remains renderable in mirrors")
	car.pos.z=-12.
	var fleet:Array=[car]
	for i in 139:
		var other:=Driver.make(1010+i,i%8,993+i,0,0.)
		other.pos=Vector3(i%4*3.,0.,-9.-(i/4)*12.)
		other.dir=Vector2.UP
		other.speed=24.
		fleet.append(other)
	civil.update(stage,fleet,DT)
	expect(civil.active.size()==140 and civil.voices==4,"Dense fleet and fixed source budget")
	var slots:=civil.root.get_child_count()
	# The limiter is per active emitter. Check the actual layer settings on
	# one of the loudest passes instead of relying on the source counter.
	for active in civil.sound.pool:
		expect(active.id>0 and active.engine.volume_db< -10. and active.gearbox.volume_db< -16.,"Mix headroom at the source")
	expect(AudioServer.bus_count==buses,"No parallel or persistent audio buses")
	fleet.reverse()
	begin=Time.get_ticks_usec()
	for i in 240:civil.update(stage,fleet,DT)
	print("140-car presentation, headless CPU mean ms ",(Time.get_ticks_usec()-begin)/240000.)
	expect(civil.root.get_child_count()==slots and node==civil.active[car.id].node,"No allocation or identity shuffle on roster reorder")
	# Disperse the same cars over the valley, then bring them all back.
	for i in fleet.size():fleet[i].pos.z=i*24.-1630.
	begin=Time.get_ticks_usec()
	for i in 180:civil.update(stage,fleet,DT)
	print("Spread fleet headless CPU mean ms ",(Time.get_ticks_usec()-begin)/180000.,
		", active ",civil.active.size(),", frustum ",civil.shown)
	expect(civil.active.size()<120 and civil.shown>12,"Distant traffic projected size cull")
	for i in fleet.size():fleet[i].pos.z=-9.-(i/4)*12.
	for cycle in 12:
		civil.update(stage,[],DT)
		expect(civil.spare.size()==140 and civil.voices==0,"All leases returned")
		for active in civil.sound.pool:
			for layer in active.layers:expect(not layer.playing,"No looping or pending source after event")
		civil.update(stage,fleet,DT)
		expect(civil.root.get_child_count()==slots,"No retained nodes after dissolve and repopulation")
	audio.apply_settings({"audioQuality":"low"})
	civil.update(stage,fleet,DT)
	expect(civil.voices==1,"Low quality uses one source")
	civil.set_paused(true)
	civil.update(stage,fleet,DT)
	expect(civil.voices==0,"Pause cancels sources")
	civil.set_paused(false)
	civil.update(stage,fleet,DT)
	expect(civil.voices==1,"Resume")
	audio.apply_settings({"rivalVolume":0.})
	civil.update(stage,fleet,DT)
	expect(civil.voices==0,"Rival slider mute")
	civil.update(stage,[],DT)
	expect(civil.active.is_empty() and civil.shown==0 and civil.voices==0,"Exempt event leaves no visible traffic or voices")
	var old_root:WeakRef=weakref(civil.root)
	civil.dispose()
	civil.dispose()
	await process_frame
	expect(old_root.get_ref()==null and stage.get_child_count()==starting_nodes and civil.sound.pool.is_empty(),"View disposal releases nodes")
	expect(AudioServer.bus_count==buses,"Existing bus graph intact after disposal")
	stage.queue_free()
	await process_frame
	await process_frame
	print("Civil view: ",tests," checks, ",failures," failures")
	quit(1 if failures>0 else 0)
