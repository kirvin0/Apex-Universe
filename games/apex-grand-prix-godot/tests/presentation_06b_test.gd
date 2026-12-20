extends SceneTree
# Contact and presentation regression. No browser, accounts or real save paths.
const Pair=preload("res://scripts/presentation/vehicle_samples.gd")
const Lens=preload("res://scripts/presentation/race_camera_motion.gd")
const Marks=preload("res://scripts/presentation/contact_finish.gd")
const Race=preload("res://scripts/driving/native_race.gd")
var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
var checks:=0
var failures:=0
func expect(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func _initialize():
	call_deferred("_test")

func _test():
	for spec in catalog.cars:
		var r=Race.create(spec,catalog.tracks[0],{"mode":"practice","skip_countdown":true,"seed":721})
		var c=r.player
		var pair:=Pair.new()
		var dt:=1./60.
		r.step(dt,{})
		expect(pair.capture(c,dt),"new rig")
		expect(not pair.capture(c,dt),"duplicate frame")
		r.step(dt,{})
		var before:Vector3=c.pos
		for i in 4:c.dynamics.wheels[i].rolling_speed=[0.,-15.,14.,356.][i]
		pair.capture(c,dt)
		var sample=pair.at_phase(c,dt*.5)
		expect(sample.angular[0]==0. and sample.angular[1]>0. and sample.angular[2]<0.,"lock / reverse / drive")
		expect(sample.angular[3]<-TAU and c.pos==before,"no turn alias or feedback")
		var inv:float=sample.angular[3]
		expect(pair.at_phase(c,dt).angular[3]<inv,"angle monotonic")
		c.place_at(before.x,before.z,c.yaw)
		expect(pair.at_phase(c,0.)==null,"invalidated on placement")
		r.step(dt,{})
		expect(pair.capture(c,dt) and pair.b.angular[3]==0.,"restart")
		# First load may come back while a progressive damper is still
		# moving down. Only the transition should fire a landing cue.
		for tick in 5:
			r.step(dt,{})
			c.dynamics.vertical=-5.0
			c.dynamics.ground=0.
			c.dynamics.airborne=tick<3
			pair.capture(c,dt)
			if tick==3:expect(pair.bump>4.0,"relative landing speed")
			else:expect(pair.bump==0.,"no duplicate landing")
		var lens:=Lens.new()
		var t:=Transform3D.IDENTITY
		var eye:=Vector3(.34,1.08,-.2)
		lens.settings={"camera_inertia":0.,"camera_fov":0.,"camera_shake":0.,"camera_horizon":0.}
		lens.motion=pair.b
		pair.b.acceleration=Vector3(1.,-.3,1.)
		lens.sample("cockpit",t,t,eye,Vector3.BACK*65.,65.,dt,true)
		lens.impact(Vector3(4.,0.,5.),1.)
		var inside:=lens.sample("cockpit",t,t,eye,Vector3.BACK*65.,65.,dt)
		expect(inside.position==eye and inside.fov==64. and inside.up==Vector3.UP,"fixed cockpit")
		lens.settings={}
		var moving:=lens.sample("cockpit",t,t,eye,Vector3.BACK*65.,65.,dt)
		for j in 35:moving=lens.sample("cockpit",t,t,eye,Vector3.BACK*65.,65.,dt)
		expect(moving.position.x>eye.x and moving.position.z<eye.z and moving.position.distance_to(eye)<.08,"driver acceleration")
		var stopped:=lens.sample("cockpit",t,t,eye,Vector3.ZERO,0.,0.)
		expect(stopped.position==moving.position and stopped.fov==moving.fov,"pause")
		var cut:=lens.sample("chase",t,t,eye,Vector3.FORWARD*.2,.2,dt)
		expect(cut.position.z<0.,"brief rollback")
		var scars:=Marks.new()
		for i in 75:
			var hit:={"local":Vector3(.88,.4,.32*i-1.6),"surface":"rail","closing_mps":5.,"tangent_mps":14.,"b":0}
			scars._mark(c,hit,.75,.016)
		expect(scars.count==6 and Marks.new().count==0,"bounded per-instance wear")
		scars.clear()
		expect(scars.count==0,"repair")
	for rate in [30,60,120]:
		var lens:=Lens.new()
		var t:=Transform3D.IDENTITY
		lens.sample("chase",t,t,Vector3.ZERO,Vector3.BACK*62.,62.,0.,true)
		lens.impact(Vector3(10.,0.,-5.),1.)
		var peak:=0.
		var recovery:=0.
		var fov:=0.
		for i in rate:
			var x:=lens.sample("chase",t,t,Vector3.ZERO,Vector3.BACK*62.,62.,1./rate)
			fov=x.fov
			peak=maxf(peak,lens.impulse.length())
			if lens.impulse.length()>.002:recovery=float(i+1)/rate
		expect(peak<.06 and recovery>.24 and recovery<.38 and fov<=69.,"bounded impulse")
		print("RESPONSE ",rate," Hz peak_m=",peak," settle_s=",recovery," fov=",fov)
	print("MOTION 06B ",checks," checks, ",failures," failures")
	quit(1 if failures>0 else 0)
