extends SceneTree
## Two repeatable scenarios per production car and surface. Run standalone
## or append -- <zero-based shard> <count> to distribute the long test.
## beta/tail in degrees, path in m, speed in km/h, forces per unit mass.
## Fresh tyres and a fresh deformable field for each run. No pose corrections.
const Rig = preload("res://tests/physics_06a/rig.gd")
const Ground = Rig.Ground
const DT := Rig.DT
var lab := Rig.new()

func _initialize() -> void:
	call_deferred("run")

func measure(id:String, material:int, mode:String) -> Dictionary:
	var road = Rig.Yard.new()
	road.surface = material
	if material==Ground.WATER:
		road.surface=Ground.BEACH
		road.water=0.075
	var c = lab.create(id,road,16.0 if mode=="exit" else 20.0)
	c.is_player=true
	c.enable_driver_panel()
	c.begin_service({})
	var elapsed:=0
	var path:=0.
	var peak:=0.
	var spin:=0.
	var grip:=0.
	var yaw:=0.
	var locked:=0
	var max_use:=0.
	var least:=1e6
	var max_rear:=0.
	var stopped:=false
	var last_beta:=0.
	var straight:=0.
	var drift:=0.
	var ticks:=210 if mode=="exit" else 420
	for i in ticks:
		var action:Dictionary
		if mode=="exit":
			action={"steer":.31 if i>=12 and i<76 else 0.,"throttle":.18 if i<32 or i>=76 else 1.}
		else:
			action={"brake":1.0}
		var prev:Vector3=c.pos
		var heading:float=c.yaw
		c.step(DT,action)
		elapsed+=1
		path+=c.pos.distance_to(prev)
		yaw+=angle_difference(heading,c.yaw)
		var beta:=rad_to_deg(atan2(absf(c.lateral_speed),maxf(2.5,absf(c.forward_speed))))
		last_beta=beta
		if i>=128:straight=maxf(straight,beta)
		if c.speed>4.0:peak=maxf(peak,beta)
		if i>=24 and i<76:
			grip+=absf(c.last_lat_accel)/52.
		var skid:=false
		for w in c.wheels:
			if w.normal<.02:continue
			if absf(w.hub_speed)>5. and w.kappa<-.72:skid=true
			if c.speed>4.0:
				spin=maxf(spin,absf(w.kappa))
				if not w.front:max_rear=maxf(max_rear,absf(w.kappa))
			var use:=Vector2(w.fx/maxf(.00001,w.normal*w.mu.x),w.fy/maxf(.00001,w.normal*w.mu.y))
			max_use=maxf(max_use,use.length())
			least=minf(least,w.mu.y)
		if skid:locked+=1
		drift=maxf(drift,absf(c.pos.x))
		if mode=="brake" and c.speed<0.25:
			stopped=true
			break
	lab.expect(c.is_finite_state() and max_use<=1.0001,id+" "+mode+" "+str(material)+" bounded forces")
	if mode=="brake":
		lab.expect(stopped and path>10. and path<65.,id+" full stop "+str(material))
		lab.expect(locked<6,id+" ABS release above 5 m/s "+str(material))
	elif material<=Ground.GRAVEL:
		lab.expect(peak<12. and last_beta<1.,id+" settle "+str(material))
		lab.expect(c.speed>12. and absf(yaw)>.2,id+" keep driving and turning "+str(material))
	return {"beta":peak,"tail":straight,"last":last_beta,"yaw":rad_to_deg(yaw),"path":path,"speed":c.speed*3.6,"locked":locked,"stopped":stopped,"ticks":elapsed,"spin":spin,"rear":max_rear,"g":grip,"mu":least,"across":drift}

func run() -> void:
	var keys=lab.fleet.keys()
	var args=OS.get_cmdline_user_args()
	var start:=int(args[0]) if args.size()>=2 else 0
	var stride:=int(args[1]) if args.size()>=2 else 1
	if stride<1 or start<0 or start>=mini(stride,keys.size()):
		quit(2)
		return
	var count:=0
	for j in range(start,keys.size(),stride):
		count+=1
		var id:String=keys[j]
		for material in range(Ground.WATER+1):
			for mode in ["exit","brake"]:
				var row=measure(id,material,mode)
				lab.rows[id+"/"+str(material)+"/"+mode]=row
		print("CAR ",id)
		var stop:float=lab.rows[id+"/0/brake"].path
		for surface in [Ground.WET,Ground.GRAVEL,Ground.DEW]:
			lab.expect(lab.rows[id+"/"+str(surface)+"/brake"].path>stop,id+" distinguish road and "+str(surface))
	lab.expect(count>0 and lab.rows.size()==count*(Ground.WATER+1)*2,"complete measurement grid")
	lab.finish(self)
