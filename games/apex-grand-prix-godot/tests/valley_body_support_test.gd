extends SceneTree
## Landings in free drive. Measure the visible transform, not just ride_y.
const Rig=preload("res://tests/physics_06a/rig.gd")
const Valley=preload("res://scripts/roam/blackstone.gd")
const Motion=preload("res://scripts/network/valley_motion.gd")
const Geometry=preload("res://scripts/presentation/vehicle_geometry.gd")
const DT:=1./60.
const SHORE:=Vector3(424.6,-1.07,-709.8)
var lab:=Rig.new()
var carrier:=Node3D.new()
var failed:=0
var checks:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failed+=1
		push_error(label)

func _initialize():
	call_deferred("run")

func clearance(c,phase:=0.)->float:
	Geometry.ground_carrier(carrier,{"chassis":{}},c,c.track,phase)
	var pose:=carrier.global_transform
	var s=c.dynamics.shell
	var min_gap:=INF
	for side:float in [-1.,1.]:
		for z:float in [-s.tail,s.nose]:
			var x:float=side*(s.width-s.cut)
			for vertex:Vector3 in [Vector3(x,c.clearance,z),Vector3(x,s.roof*.45,z),
					Vector3(side*s.top,s.roof,s.back if z<0. else s.brow),
					Vector3(side*s.width,s.roof*.5,z-signf(z)*s.cut)]:
				var p:=pose*vertex
				min_gap=minf(min_gap,p.y-c.track.height(Vector2(p.x,p.z)))
	return min_gap

func fall(c,tilt:float,lean:float,height:float,rate:float,vy:float):
	c.g_pitch=tilt
	c.g_roll=lean
	c.ride_y=height
	c.pos.y=height
	c.pitch_rate=rate
	c.ride_velocity=vy

func fleet():
	var yard:=Rig.Yard.new()
	for id in lab.fleet:
		for pose:Vector3 in [Vector3(1.245,PI-.018,.57),Vector3(-1.245,PI,.55),
				Vector3(0.,PI,1.),Vector3(0.,1.54,.7),Vector3(.3,.03,2.)]:
			var car=lab.create(id,yard,3.)
			fall(car,pose.x,pose.y,pose.z,2.*signf(pose.x) if absf(pose.x)>1. else 0.,-12. if pose.z>1. else -3.)
			var worst:=INF
			for i in 100:
				car.step(DT,{})
				worst=minf(worst,clearance(car))
			check(car.is_finite_state() and worst>-.005,"%s %s gap %.4f m"%[id,pose,worst])

func shore():
	var map:=Valley.new()
	if not map.open(false):
		check(false,"Load Blackstone Valley")
		return
	var c=lab.create("volt",map)
	c.place_at(SHORE.x,SHORE.z,SHORE.y)
	var ground:=map.height(Vector2(SHORE.x,SHORE.z))
	fall(c,1.245,PI-.018,ground+.57,2.,-3.)
	var worst:=INF
	for i in 300:
		c.step(DT,{})
		worst=minf(worst,clearance(c,DT*.8))
	check(worst>-.005,"Volt at forest shore, worst signed clearance %.5f m"%worst)
	check(absf(c.g_pitch)<.7 and absf(c.pitch_rate)<.1 and not c.airborne,"No vertical lock or sustained bounce")
	c.place_at(SHORE.x,SHORE.z,SHORE.y)
	for i in 60:c.step(DT,{})
	check(absf(c.g_roll)<.1 and absf(c.g_pitch)<.1 and absf(c.pos.y-ground)<.08,"Recovery restores tyre support")

func convoy():
	var yard:=Rig.Yard.new()
	var local=lab.create("volt",yard)
	var peer=lab.create("volt",yard)
	peer.remote=true
	var feed:=Motion.new()
	fall(local,1.24,PI-.02,.55,0.,0.)
	var a:=Motion.pack(local,false)
	check(Motion.valid(a),"Valid inverted snapshot")
	feed.push(1,1.,a,1000)
	feed.pose(peer,a,DT)
	check(absf(peer.g_pitch-1.24)<.01 and absf(peer.g_roll-PI+.02)<.002,"Peer keeps full attitude")
	peer.vx=20.
	check(clearance(peer,DT)>-.005,"Old peer with buried nose")
	var base:=carrier.global_position
	clearance(peer)
	check(base.is_equal_approx(carrier.global_position),"No second extrapolation after network playback")
	local.g_roll=-PI+.02
	feed.push(2,1.04,Motion.pack(local,false),1040)
	var halfway:=feed.sample(1.085)
	check(absf(absf(halfway[7]*.001)-PI)<.002,"Shortest path across the inverted roll seam")
	feed.pose(peer,halfway,DT)
	check(absf(peer.g_roll)>3.1 and clearance(peer)>-.005,"Remote roof does not flip through the ground")
	local.place_at(0.,0.,0.)
	feed.push(3,1.08,Motion.pack(local,false),1080)
	feed.pose(peer,feed.sample(1.15),DT)
	check(absf(peer.g_roll)<.01 and absf(peer.pos.y)<.01,"Remote recovery snaps to the new placement")

func run():
	root.add_child(carrier)
	fleet()
	shore()
	convoy()
	carrier.free()
	print("Valley body support: %d checks, %d failures"%[checks,failed])
	quit(1 if failed else 0)
