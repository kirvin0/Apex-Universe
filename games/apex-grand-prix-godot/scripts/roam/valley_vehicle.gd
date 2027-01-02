extends "res://scripts/driving/native_vehicle.gd"
## Same engine, setup, gearbox, tyre temperatures, fuel, wear, controls and
## driver panel as NativeVehicle. Independent wheel forces and Cartesian terrain.
const Wheel = preload("res://scripts/roam/contact.gd")
const Ground=preload("res://scripts/roam/ground.gd")
var wheels:Array[Wheel]=[]
var film:=preload("res://scripts/roam/coating.gd").new()
var ride_y:=0.
var ride_velocity:=0.
var pitch_rate:=0.
var roll_rate:=0.
var clearance:=.10
var belly:=0.
var plate_drag:=.48
var intrusion_force:=.0
var plate_point:=Vector2.ZERO
var _undertray:=Ground.Patch.new()
var immersion:=0.
var displacement_kg:=0.
var airborne:=false
var _ready_wheels:=false
var _roughness:=0.
var _separation:=Vector2.ZERO
var _before_contact:=Vector2.ZERO
var _before_yaw:=0.
var _contacts:Array[Dictionary]=[]
var _traffic_wait:Dictionary={}
var _traffic_planes:Array[Vector3]=[]

# A crash impulse is a one-off event. The unilateral constraint remains
# active while pushing into the bumper, even with no new damage or sound.
func hold_traffic(n:Vector2,depth:float,surface_speed:float,dt:float,guest_id:=0):
	if guest_id:
		# Keep reporting the actual approach speed during the round trip.
		# A matching host packet ends this window. A lost packet must not
		# leave a guest driving indefinitely against a stationary obstacle.
		var now:float=dynamics.seconds
		var wait:Vector2=_traffic_wait.get(guest_id,Vector2(now+.18,now))
		if now-wait.y>.3:wait.x=now+.18
		wait.y=now
		_traffic_wait[guest_id]=wait
		if now<wait.x:
			_traffic_planes.append(Vector3(n.x,n.y,n.dot(Vector2(pos.x,pos.z))+depth))
			return
	var closing:=surface_speed-n.dot(Vector2(vx,vz))
	if closing>0.:
		vx+=n.x*closing
		vz+=n.y*closing
	# Advance to the point of impact, allowing for the normal travel
	# that will still be integrated with the post-impact velocity.
	var travel:=n.dot(Vector2(vx,vz))*dt
	if depth<0.:
		depth=maxf(.0,-depth+minf(.0,travel))
		n=-n
	else:
		depth=maxf(.0,depth-maxf(.0,travel))
	_move_traffic(n,depth)

func _move_traffic(n:Vector2,depth:float):
	# Don't let a correction against traffic cross a wall. Stay on the
	# original side of the solid if the full displacement is unavailable.
	var axis:=Vector2(forward.x,forward.z)
	while depth>.001:
		var p:=Vector2(pos.x,pos.z)+n*minf(depth,.35)
		if overlap_depth(p,axis)>.001:break
		pos.x=p.x
		pos.z=p.y
		depth-=.35

func accept_contact(hit:Dictionary)->bool:
	var v:Array=hit.v
	var arm:=Vector2(v[0],v[1])*.001
	var normal:=Vector2(v[2],v[3])*.001
	var impulse:=Vector2(v[8],v[9])*.001
	if absf(normal.length()-1.)>.005 or arm.length()>3.5 or impulse.length()>62000.:return false
	if not (hit.get("offset") is float or hit.get("offset") is int) or absf(hit.offset)>550.:return false
	if hit.other>=1001 and hit.has("q"):
		_traffic_wait[int(hit.other)]=Vector2(0.,dynamics.seconds)
	var delta_v:=impulse/maxf(650.,dynamics.mass)
	vx+=delta_v.x
	vz+=delta_v.y
	omega=clampf(omega+arm.cross(impulse)/maxf(650.,dynamics.yaw_inertia),-4.5,4.5)
	_separation=(_separation+normal*float(hit.offset)*.001).limit_length(.65)
	if _contacts.size()<8:
		_contacts.append({"other":int(hit.other),"arm":arm,"n":normal,"j":impulse,
			"before":Vector2(v[4],v[5])*.001,"after":Vector2(v[6],v[7])*.001})
	return true

func place_at(x:float,z:float,heading:float) -> void:
	_contacts.clear()
	_traffic_wait.clear()
	_traffic_planes.clear()
	_separation=Vector2.ZERO
	track.prepare(INF)
	clearance=Wheel.tray_height(spec.id,setup.values)
	super(x,z,heading)
	wheels.clear()
	for i in 4:
		var w:=Wheel.new(i,self)
		w.locate(self,0.)
		wheels.append(w)
	ride_y=(wheels[0].footprint_y+wheels[1].footprint_y+wheels[2].footprint_y+wheels[3].footprint_y)*.25
	g_pitch=clampf((wheels[2].footprint_y+wheels[3].footprint_y-wheels[0].footprint_y-wheels[1].footprint_y)*.5/phys.wb,-.8,.8)
	g_roll=clampf((wheels[0].footprint_y+wheels[2].footprint_y-wheels[1].footprint_y-wheels[3].footprint_y)*.5/spec.body.track,-.8,.8)
	pos.y=ride_y
	ride_velocity=0.
	pitch_rate=0.
	roll_rate=0.
	belly=0.
	plate_drag=.48
	immersion=0.
	displacement_kg=0.
	airborne=false
	_ready_wheels=false

func step(dt:float,input:Dictionary) -> void:
	if dt<=0 or not is_finite(dt) or wheels.is_empty():return
	_before_contact=Vector2(pos.x,pos.z)
	_before_yaw=yaw
	if not _separation.is_zero_approx():
		# The impulse changes velocity once. Resolve residual overlap over
		# several physics ticks without injecting energy or a camera snap.
		var portion:=(_separation*(1.-exp(-22.*dt))).limit_length(4.*dt)
		_separation-=portion
		pos.x+=portion.x
		pos.z+=portion.y
	track.prepare(ride_y)
	for w in wheels:
		w.locate(self,dt)
		if not _ready_wheels:w.rolling_speed=forward_speed
	_ready_wheels=true
	clearance=Wheel.tray_height(spec.id,setup.values)
	super(dt,input)
	for plane:Vector3 in _traffic_planes:
		var n:=Vector2(plane.x,plane.y)
		_move_traffic(n,plane.z-n.dot(Vector2(pos.x,pos.z)))
	_traffic_planes.clear()
	for hit in _contacts:
		dynamics.record(self,"car:"+str(hit.other),hit.other,"car",Vector2(pos.x,pos.z)+hit.arm,
			ride_y+dynamics.shell.cg,hit.n,hit.before,hit.after,hit.j)
	_contacts.clear()
	track.ruts.pass_wheels(wheels,dt,track)
	if intrusion_force>.05 and _undertray.depth>.005:
		track.ruts.skid(plate_point,intrusion_force,dt,_undertray)
	track.advance_water(self,dt)
	film.advance(wheels,speed,clearance,dt)
	pos.y=ride_y

# Use the actual car hull at the current floor, including the narrower
# roof section under a canopy. The clearance disc alone misses corners.
func overlap_depth(p:Vector2,axis:Vector2)->float:
	if not dynamics.solids:return 0.
	var grid=track.obstacles
	var depth:=float(Sweeps.obstacle(self,grid,p,axis).get("depth",0.))
	if grid.landscape:
		depth=maxf(depth,Sweeps.obstacle(self,grid.landscape,p,axis).get("depth",0.))
	return depth

func _resolve_wall(_dt:float)->void:
	Sweeps.world(self)
	# Opposing faces in a narrow gap can undo one another's separation.
	# Keep the solved impulses, but reject an unresolved step back into a
	# solid. Only roll back to a clear pose from this very tick, including
	# any position correction from a remote contact. No rescue for mud,
	# reaching a standstill, normal side scrapes or a distant last position.
	if dynamics.solids and not ghost and (not dynamics.begins.is_empty() or not dynamics.sliding.is_empty()):
		if overlap_depth(Sweeps.position(self),Sweeps.facing(self))>.012:
			var prior_axis:=Vector2(-sin(_before_yaw),cos(_before_yaw))
			if overlap_depth(_before_contact,prior_axis)<=.001:
				Sweeps.move(self,_before_contact,_before_yaw)
	surface=track.project(pos.x,pos.z)

func _update_road_pose() -> void:
	# Kept for the rig's look-ahead, gauges, dust and thermal history.
	off_track=0.
	for w in wheels:
		off_track+=.25*smoothstep(.002,.06,w.patch.depth)

func diagnostics() -> Array:
	var result:=[]
	for w in wheels:result.append(w.diagnostics())
	return result

func rolling_height(index:int,point:Vector2)->float:
	# Presentation evaluates the just-finished pose, potentially a metre
	# ahead of the point sampled at the beginning of a fast physics tick.
	var h:float=track.height(point)
	if wheels[index].patch.depth<.002:return h
	var cut:float=track.ruts.delta(point)
	return h+wheels[index].envelope(track.ruts,point,cut).x

func patch_slip(i:int) -> Vector2:
	# Convoy ghosts receive individual patch samples without local stepping.
	return Vector2(wheels[i].kappa,wheels[i].alpha)

func rolling_at(i:int) -> float:
	return wheels[i].rolling_speed
