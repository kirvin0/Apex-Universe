extends SceneTree
# Driver feedback on a flat pad. Only the same inputs as a driver, no pose,
# force or velocity writes after initial placement. Production step is 60 Hz.
const Rig=preload("res://tests/physics_06a/rig.gd")
const DT=Rig.DT
var lab:=Rig.new()

func _initialize():
	call_deferred("run")

func slide(id:String):
	var c=lab.create(id,Rig.Strip.new(),21.)
	c.is_player=true
	var panel=c.enable_driver_panel()
	for i in 8:panel.adjust(panel.TC,-1)
	var consecutive:=0
	var best:=0
	var series:=[]
	var peak:=0.
	var lowest:=21.
	for i in 420:
		var beta:float=-c.slip
		var yaw_rate:float=c.omega
		var target:=.25 if i<272 else .25*(1.-smoothstep(272.,332.,float(i)))
		var velocity:float=c.forward_speed
		var arc:float=clampf(2.0*c.phys.grip/maxf(velocity,9.),.32,.93)*target/.25
		var steering:float=.105*target/.25-beta+1.3*yaw_rate/maxf(velocity,8.)+.32*(arc-yaw_rate)+.28*(target-beta)
		var available:float=c.phys.grip/c.phys.base
		var throttle:=clampf(available*1.12+.016*(18.-velocity)+1.2*(target-beta)+.21*(arc-yaw_rate),.075,1.)
		var demand:float=clampf(steering/c.max_steer_angle(c.phys,c.speed),-1.,1.)
		var cmd:={"throttle":.42 if i<30 else throttle if i<272 else .20,"handbrake":i>=9 and i<27,"steer":.51 if i<25 else demand}
		c.step(DT,cmd)
		if i%20==0:series.append([i,c.forward_speed,c.slip,c.omega,cmd.steer,cmd.throttle])
		if c.forward_speed>8. and c.slip<-.145 and c.slip>-.62:consecutive+=1
		else:consecutive=0
		best=maxi(best,consecutive)
		peak=maxf(peak,absf(c.slip))
		lowest=minf(lowest,c.forward_speed)
	lab.rows[id]={"longest_s":best*DT,"min_v":lowest,"exit":c.slip,"peak":peak,"series":series,"tc":panel.values.tc}
	lab.expect(c.is_finite_state(),id+" finite")
	if not lab.baseline:
		lab.expect(lowest>8. and peak>.145 and absf(c.slip)<.08,id+" controlled exit")
		lab.expect(best*DT>=(.75 if id=="aurora" else 2.),id+" sustained slide")

func refinement():
	for rate:int in [60,120,240]:
		var a=lab.create("aurora",Rig.Strip.new(),0.)
		var b=lab.create("aurora",Rig.Strip.new(),100./3.6)
		for i in rate:
			a.step(1./rate,{"throttle":.7})
			b.step(1./rate,{"brake":.8})
		lab.rows[str(rate)]=[a.forward_speed,b.forward_speed,a.pos.z,b.pos.z]
	if not lab.baseline:
		for k in 4:
			var tolerance:=.10 if k<2 else .15
			var error:float=absf(lab.rows["60"][k]-lab.rows["240"][k])
			lab.expect(error<tolerance and absf(lab.rows["120"][k]-lab.rows["240"][k])<error,"refinement "+str(k))

func run():
	refinement()
	for id in ["aurora","cinder","pinnacle"]:slide(id)
	lab.finish(self)
