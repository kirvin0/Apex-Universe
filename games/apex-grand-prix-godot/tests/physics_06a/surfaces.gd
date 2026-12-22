extends SceneTree
# Same inputs, support data, deformable terrain and fluid drag as the native
# drive. No profile, career, tasks, renderer, props, weather or map import.
const Lab=preload("res://tests/physics_06a/rig.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const Course=preload("res://tests/valley_range.gd")
const Soil=preload("res://scripts/roam/ground.gd")
const DT=Lab.DT
var lab:=Lab.new()

func _initialize():
	call_deferred("run")

func departure(lane:int,z:float,speed:float,id:="aurora"):
	var sim=Drive.new()
	var course=Course.new()
	course.lane=lane
	sim.open(course,lab.fleet[id],Vector3(0.,0.,z))
	sim.player.vz=speed
	return sim

func capture(sim,frames:int,mode:String)->Dictionary:
	var c=sim.player
	var last:=0
	var changes:=0
	var sink:=0.
	var belly:=0.
	var max_wet:=0.
	var min_grip:=INF
	var speed_at:=[]
	var peak_load:=0.
	var probe:=Soil.Patch.new()
	var first_length:=0.
	for i in frames:
		var rev:=mode=="rock" and i>=22 and (i<60 or i>86)
		var gas:=.31 if mode=="rock" and i<22 else 1.
		if lab.baseline:
			sim.step(DT,{"brake":1. if rev else 0.,"reverse":rev and c.speed_kmh<2.,"throttle":0. if rev else gas})
		else:
			if c.reverse!=rev and c.speed_kmh<2.:
				c.select_range(0)
				c.select_range(-1 if rev else 1)
			sim.step(DT,{"brake":1.} if c.reverse!=rev else {"throttle":gas})
		var dir:=int(signf(c.forward_speed))
		if absf(c.forward_speed)>.11 and dir!=last:
			changes+=1
			last=dir
		var support:float=c.intrusion_force
		for w in c.wheels:
			sink=maxf(sink,w.sunk)
			max_wet=maxf(max_wet,w.water_film)
			min_grip=minf(min_grip,w.mu.x)
			support+=w.normal
		if i==0:first_length=c.wheels[2].contact_length
		if i%30==0:speed_at.append(c.forward_speed)
		peak_load=maxf(peak_load,support)
		belly=maxf(belly,c.belly)
		lab.expect(c.is_finite_state(),mode+" finite")
	sim.track.sample(Vector2(.77,8.),probe)
	return {"vf":c.forward_speed,"z":c.pos.z,"changes":changes,"max_sunk":sink,"belly":belly,
		"wet":max_wet,"min_grip":min_grip,"vf_half_s":speed_at,"peak_support":peak_load,
		"rut_at_8":probe.rut,"packed_at_8":probe.packed,"rear_patch_length":first_length,
		"reset_count":sim.resets}

func run():
	for mode in ["gas","rock"]:
		lab.rows[mode]=capture(departure(Soil.BOG,1.10,0.),260,mode)
	if not lab.baseline:
		lab.expect(lab.rows.gas.vf<.6 and lab.rows.gas.belly>.05,"stuck under power")
		lab.expect(lab.rows.rock.z< -1.6 and lab.rows.rock.changes>=4 and lab.rows.rock.reset_count==0,"rock free")
	if not lab.quick:
		for id in ["aurora","volt","cinder","pinnacle"]:
			for lane in [Soil.BEACH,Soil.WATER]:
				lab.rows[id+str(lane)]=capture(departure(lane,-4.,14.,id),140,"ford")
			var dry:Dictionary=lab.rows[id+str(Soil.BEACH)]
			var wet:Dictionary=lab.rows[id+str(Soil.WATER)]
			lab.expect(wet.wet>.7 and wet.vf<dry.vf,id+" water drag")
		for psi in [20,27,36]:
			var sim=departure(Soil.SAND,5.,9.)
			var setup:Dictionary=sim.player.setup.duplicate(true)
			setup.values.pressureR=psi
			setup.values.pressureF=psi
			sim.player.configure_setup(setup,sim.player.powertrain)
			var first:=capture(sim,150,"sand")
			sim.place(Vector3(0.,0.,5.))
			sim.player.vz=9.
			var second:=capture(sim,150,"sand")
			lab.rows[str(psi)]=[first,second]
			lab.expect(second.packed_at_8>first.packed_at_8 and first.rut_at_8>0.,"second pass compaction "+str(psi))
		lab.expect(lab.rows["20"][0].rear_patch_length>lab.rows["36"][0].rear_patch_length,"pressure vs footprint")
	lab.finish(self)
