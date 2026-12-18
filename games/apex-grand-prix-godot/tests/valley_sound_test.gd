extends SceneTree
const Drive = preload("res://scripts/roam/drive.gd")
const Rig = preload("res://tests/valley_range.gd")
const Soil = preload("res://scripts/roam/ground.gd")
var cars: Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars
const GAS := {"throttle":1.0}
const DT := 1./60.
func run(car_index:=0,lane:=0,z:=-12.,speed:=0.) -> Drive:
	var sim:=Drive.new()
	var course:=Rig.new()
	course.lane=lane
	sim.open(course,cars[car_index],Vector3(0,0,z))
	sim.player.vz=speed
	return sim

const Mixer=preload("res://scripts/audio/native_audio.gd")
const Foley=preload("res://scripts/roam/undertray.gd")
var count:=0
var failures:=0
func expect(ok:bool,what:String) -> void:
	count+=1
	if not ok:
		push_error(what)
		failures+=1

func _initialize():
	call_deferred("_test")

func _test():
	var listener:=Camera3D.new()
	root.add_child(listener)
	listener.make_current()
	var audio:=Mixer.new()
	root.add_child(audio)
	audio.configure(cars[0],{"camera":"chase","roadVolume":1.})
	audio.prepare_ambience("valley")
	var fx:=audio.terrain_sound
	var road=audio.beds[0]
	expect(fx.bank.size()==32 and fx.contacts.size()==24 and fx.impacts.size()==8,"Pools and sample bank")
	var hashes:Dictionary={}
	for i in fx.bank.size():
		var wave:=fx.bank[i]
		var data:=wave.data
		hashes[data.hex_encode().sha256_text()]=1
		expect(wave.mix_rate==22050 and not wave.stereo and wave.format==AudioStreamWAV.FORMAT_16_BITS,"Correct sample format")
		if i<20:expect(wave.loop_end==wave.data.size()/2 and wave.loop_mode==AudioStreamWAV.LOOP_FORWARD,"Seamless rolling layer")
	expect(hashes.size()==32,"No shared samples across terrain profiles")
	for i in Soil.NAME.size():
		var sim:=run(0,i,6.,15.)
		audio.configure(cars[0])
		advance(audio,sim,4)
		var total:=0.
		for j in 4:
			expect(audio._contact.wheels[j].material==Soil.NAME[i],"Measured contact "+str(j)+" "+Soil.NAME[i])
			expect(fx.gains[Foley.N*j+i]>.001,"Individual moving tyre "+str(j)+" "+Soil.NAME[i])
			total+=fx.gains[Foley.N*j+i]
		print("BED ",i," ",Soil.NAME[i]," gain ",snappedf(total,.001)," rate ",snappedf(fx.rates[i],.001))
		expect(road.gravel_gain==0. and road.gains[0]==0.,"No double playback")
		var outside:=fx.gains[i]
		audio.apply_camera("cockpit")
		audio.update_vehicle(sim.player,[],DT)
		expect(fx.gains[i]<outside*.7 and AudioServer.is_bus_effect_enabled(audio.bus_indices.roadVolume,0),"Cabin roll and high cut")
		audio.apply_camera("chase")
		audio.update_vehicle(sim.player,[],DT)
		var w=sim.player.wheels[0]
		var level:=fx.gains[i]
		var rate:=fx.rates[i]
		w.normal*=.42
		audio.update_vehicle(sim.player,[],DT)
		expect(fx.gains[i]<level*.8 and fx.rates[i]!=rate,"Contact load changes both timbre and level")
		w.normal=0.
		audio.update_vehicle(sim.player,[],DT)
		expect(fx.gains[i]==0. and fx.gains[Foley.N+i]>0.,"Wheel off ground is silent")
	var split:=run(0,Soil.BOG,10.,11.)
	split.track.split=true
	advance(audio,split,6)
	expect(fx.gains[0]>.01 and fx.gains[Soil.BOG]<=.0 and fx.gains[Foley.N+Soil.BOG]>.01,"Split pavement and mire")
	var gravel:=run(0,Soil.GRAVEL,6.,24.)
	advance(audio,gravel,89)
	expect(fx.taps.x>0,"Stone-on-metal events")
	var swamp:=run(0,Soil.BOG,6.)
	advance(audio,swamp,250)
	expect(fx.taps.y>0,"Mud hitting wheel liner")
	expect(swamp.player.speed<.5 and fx.gains[Foley.N*2+15]>.01 and fx.gains[15]<.001,"Buried driven wheels churn even at standstill")
	expect(road.tyre_gains[2]==0.,"No asphalt squeal in deep mud")
	var coast:=run(0,Soil.WATER,5.,21.)
	coast.track.to_z=10.
	coast.track.water_depth=.052
	advance(audio,coast,27)
	expect(fx.gains[14]>.004 and fx.gains[Soil.WATER]==0.,"Wet rolling sound after water")
	var tail:=fx.gains[14]
	advance(audio,coast,250)
	expect(fx.gains[14]<tail*.5,"Drying tread")
	audio.set_paused(true)
	await physics_frame
	expect(fx._suspended and fx.slots.count(-1)==Foley.ARCH*4 and not fx.contacts.any(func(p):return p.playing),"Pause cancels pending 3D starts")
	audio.set_paused(false)
	audio.update_vehicle(coast.player,[],DT)
	await physics_frame
	await physics_frame
	expect(not fx._suspended and fx.contacts.any(func(p):return p.playing),"Unpause cues moving tyres")
	audio.apply_settings({"roadVolume":0.})
	audio.update_vehicle(coast.player,[],DT)
	expect(fx.slots.count(-1)==Foley.ARCH*4 and fx.gains.count(0.)==fx.gains.size(),"Road bus mute frees emitters")
	audio.stop_all()
	audio.queue_free()
	listener.queue_free()
	await process_frame
	# Let the mixer retire stopped Ogg, PCM and generator playbacks. The
	# headless driver can still own the last block after the nodes are freed.
	await create_timer(.5).timeout
	print("VALLEY SOUND %d checks, %d failures"%[count,failures])
	quit(1 if failures>0 else 0)

func advance(audio:Mixer,sim:Drive,frames:int)->void:
	for tick in frames:
		sim.step(DT,GAS)
		audio.update_vehicle(sim.player,[],DT,{"state":"racing","position":sim.player.pos-Vector3.BACK*3.})
