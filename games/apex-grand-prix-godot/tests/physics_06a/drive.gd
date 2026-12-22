extends SceneTree
const Rig=preload("res://tests/physics_06a/rig.gd")
const DT=Rig.DT
var lab:=Rig.new()

func _initialize():
	call_deferred("run")

func command(name:String,i:int)->Dictionary:
	match name:
		"launch","split":return {"throttle":1.}
		"stop","lock":return {"brake":1.}
		"turn_stop":return {"brake":1.,"steer":.22}
		"circle":return {"throttle":.08,"steer":1.}
		"grade":return {"brake":1. if i<100 else 0.}
		"reverse":return {"brake":1.,"reverse":true,"steer":.26 if i>75 else 0.}
		"lane":return {"throttle":.33,"steer":.49 if i<25 else -.51 if i<70 else .33 if i<96 else 0.}
		"link":
			var turn:=.51 if i<32 else -.19 if i<77 else -.5 if i<104 else .16 if i<152 else 0.
			return {"steer":turn,"handbrake":(i>=9 and i<27) or (i>=82 and i<98),"throttle":.42}
	return {}

func drive(id:String,name:String,valley:bool)->Dictionary:
	var road=Rig.Yard.new() if valley else Rig.Strip.new()
	if name=="split":road.split=true
	if name=="grade":road.grade=-.06
	var initial:=float({"circle":6.,"lane":24.,"link":21.,"stop":100./3.6,"turn_stop":100./3.6,"lock":100./3.6}.get(name,0.))
	var c=lab.create(id,road,initial)
	if name=="reverse" and not lab.baseline:
		c.is_player=true
		c.select_range(0)
		c.select_range(-1)
	if name=="lock":
		c.is_player=true
		c.enable_driver_panel()
		c.driver_panel.abs_mode=2
	var trace:=not lab.baseline and id=="aurora" and name=="link" and not valley
	if trace:c.dynamics.trace.enable(210)
	var path:=0.
	var angle:=0.
	var slip:=0.
	var min_rear:=1.
	var min_front:=1.
	var max_transfer:=0.
	var peak_turn:=0.
	var first_reverse:=-1
	var parked:=0.
	var locked:=0
	var control_sum:=0.
	var ticks:=0
	var steady_yaw:=0.
	var steady_m:=0.
	var slide_ticks:=0
	for i in (780 if name=="launch" else 330 if "stop" in name or name=="lock" else 200):
		var pos:Vector3=c.pos
		var yaw:float=c.yaw
		var action:=command(name,i)
		if name=="reverse" and not lab.baseline:action={"throttle":1.,"steer":action.steer}
		c.step(DT,action)
		if trace:c.dynamics.finish(c)
		ticks+=1
		path+=c.pos.distance_to(pos)
		angle+=wrapf(c.yaw-yaw,-PI,PI)
		if i>=70:
			steady_m+=c.pos.distance_to(pos)
			steady_yaw+=absf(wrapf(c.yaw-yaw,-PI,PI))
		if i==99:parked=path
		if i>=32 and c.steer<0. and first_reverse<0:first_reverse=i-32
		if absf(c.slip)>.145:slide_ticks+=1
		slip=maxf(slip,absf(c.slip))
		peak_turn=maxf(peak_turn,absf(c.omega))
		control_sum+=c.steer*(i+1)
		var loads:Array=c.wheel_load_ratio
		min_rear=minf(min_rear,.5*(loads[2]+loads[3]))
		min_front=minf(min_front,.5*(loads[0]+loads[1]))
		max_transfer=maxf(max_transfer,loads[0]-loads[1])
		if c.speed>4. and (c.kap_f<-.8 or c.kap_r<-.8):locked+=1
		if not c.is_finite_state():
			lab.expect(false,id+name+" finite")
			break
		if name=="launch" and c.speed_kmh>=100.:break
		if ("stop" in name or name=="lock") and c.speed_kmh<.5:break
	if trace and not OS.get_environment("PHYSICS_PROFILE").is_empty():
		# Save once after stepping, inside the verified scratch profile.
		var folder:=ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
		if folder!=OS.get_environment("PHYSICS_PROFILE").simplify_path().trim_suffix("/"):
			lab.expect(false,"profile mismatch")
			return {}
		var file:=FileAccess.open("user://aurora-link.json",FileAccess.WRITE)
		if file:
			file.store_string(JSON.stringify(c.dynamics.trace.rows()))
			file.close()
		else:lab.expect(false,"trace output")
	var tag:=id+" "+name
	if not lab.baseline:
		if name=="launch":lab.expect(c.speed_kmh>=100. and min_front<.99,tag+" front unload")
		if name=="stop":lab.expect(c.speed_kmh<.5 and min_rear<.95 and absf(c.pos.x)<.02,tag+" stop")
		if name=="grade":lab.expect(parked<.03 and c.pos.z>.13,tag+" grade hold/release")
		if name=="split":lab.expect(c.speed>5. and slip<.20,tag+" split-friction launch")
		if name=="lock":lab.expect(locked>0,tag+" ABS off")
		if name=="stop":lab.expect(locked==0,tag+" ABS on")
		if name=="reverse":lab.expect(c.forward_speed<-.2 and c.yaw<0.,tag+" backwards")
		if name=="link":
			lab.expect(slip>.145 and absf(c.slip)<.12 and c.forward_speed>5.,tag+" slide exit")
			lab.expect(first_reverse>=0 and first_reverse<=7,tag+" countersteer")
		if name=="circle":lab.expect(max_transfer>.01 and steady_yaw>.2,tag+" outside load")
	return {"t":ticks*DT,"distance":path,"x":c.pos.x,"z":c.pos.z,"vf":c.forward_speed,"turn":angle,
		"radius":steady_m/maxf(.0001,steady_yaw),"slip_peak":slip,"slip_out":c.slip,"slide_ticks":slide_ticks,
		"yaw_rate_peak":peak_turn,"change_ticks":first_reverse,"min_rear":min_rear,"min_front":min_front,
		"left_minus_right":max_transfer,"locked":locked,"at100":parked,"steer_sum":control_sum}

func run():
	for id in lab.fleet:
		var s:Dictionary=lab.fleet[id]
		lab.rows[id+"/dimensions"]=[s.powertrain.mass,s.powertrain.drive,s.phys.wb,s.body.track,s.body.wheelR,s.phys.top*3.6]
	for id in (["aurora"] if lab.quick else ["aurora","cinder","pinnacle","nord","volt"]):
		for name in (["launch","stop","link"] if lab.quick else ["launch","stop","turn_stop","circle","lane","link","reverse","grade","lock"]):
			lab.rows[id+"/"+name]=drive(id,name,false)
		if not lab.quick:
			for name in ["split","link","grade","reverse"]:lab.rows[id+"/valley/"+name]=drive(id,name,true)
	for name in ["stop","link"]:
		lab.expect(lab.rows["aurora/"+name]==drive("aurora",name,false),"repeat "+name)
	lab.finish(self)
