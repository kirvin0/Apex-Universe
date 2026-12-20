extends RefCounted
## Lens coordinates are in metres. The pivot is the interpolated chassis,
## not a second filtered copy of its world position.
var anchor:=Vector3.ZERO
var heading:=Vector3.FORWARD
var fov:=64.0
var framing_speed:=0.
var previous_mode:=""
var initialized:=false
var settings:Dictionary={}
var motion
var pull:=0.
var heave:=0.
var lead:=0.
var stabilized_roll:=0.
var head:=Vector3.ZERO
# Half travel per axis in metres around the authored eye. Low canopies have
# shorter bump stops so the camera stays inside even during a large impact.
const TRAVEL:={
	"pinnacle":Vector3(.028,.019,.035),"stratos":Vector3(.032,.023,.042),
	"tempest":Vector3(.034,.024,.044),"apex-gt":Vector3(.032,.022,.041),
	"veloce":Vector3(.037,.025,.046),"cinder":Vector3(.040,.026,.046),
	"nord":Vector3(.041,.027,.049),"aurora":Vector3(.043,.027,.049),
	"kerbside":Vector3(.039,.027,.043),"volt":Vector3(.041,.027,.047)
}
var head_room:=Vector3(.043,.027,.049)
var vibration:=0.
var aspect:=1.778
var compression:=1.
var impulse:=Vector3.ZERO
var spring_rate:=Vector3.ZERO
var twist:=0.
var twist_rate:=0.

func impact(axis:Vector3,corner:float):
	spring_rate=(spring_rate+axis*.217).limit_length(2.55)
	twist_rate=clampf(twist_rate+corner*1.07,-1.34,1.34)

func _spring(dt:float):
	# Exact critical damping. Integrated once per rendered frame, irrespective
	# of how many contact samples arrived before it.
	var x:=spring_rate+impulse*18.
	var z:=twist_rate+twist*18.
	var decay:=exp(-18.*dt)
	impulse=(impulse+x*dt)*decay
	spring_rate=(spring_rate-x*18.*dt)*decay
	twist=(twist+z*dt)*decay
	twist_rate=(twist_rate-z*18.*dt)*decay

func sample(mode:String,carrier:Transform3D,body:Transform3D,eye:Vector3,velocity:Vector3,speed:float,delta:float,reset:bool=false,length:float=4.115)->Dictionary:
	var dt:=clampf(delta,0.,.20)
	var inertia:=clampf(settings.get("camera_inertia",1.),0.,1.)
	var dynamic:=clampf(settings.get("camera_fov",1.),0.,1.)
	var shake:=clampf(settings.get("camera_shake",1.),0.,1.)
	var stable:=clampf(settings.get("camera_horizon",1.),0.,1.)
	var origin:=carrier.origin
	var forward:=carrier.basis.z
	forward.y=0.
	if motion:forward=Vector3(-sin(motion.yaw),0.,cos(motion.yaw))
	forward=forward.normalized() if forward.length_squared()>.002 else (heading if initialized else Vector3.BACK)
	var side:=forward.cross(Vector3.UP)
	var jumped:=initialized and origin.distance_squared_to(anchor)>400.
	var hard:=reset or not initialized or previous_mode!=mode or jumped
	var along:=velocity.dot(forward)
	# Suppress look-through when the car rotates beyond sideways or reverses.
	var slip:=clampf(atan2(velocity.dot(side),maxf(2.,along)),-.92,.92)
	var path:=slip*smoothstep(-1.,8.,along)*smoothstep(2.,14.,speed)
	var accel:Vector3=motion.acceleration if motion else Vector3.ZERO
	if hard:
		anchor=origin
		heading=forward
		framing_speed=absf(speed)
		initialized=true
		heave=origin.y
		fov=64.
		head=Vector3.ZERO
		vibration=0.
		lead=0.
		stabilized_roll=0.
		pull=0.
		if reset or jumped:
			impulse=Vector3.ZERO
			spring_rate=Vector3.ZERO
			twist=0.
			twist_rate=0.
	else:
		var y:=lerpf(heave,origin.y,1.-exp(-14.*dt))
		heave=clampf(y,origin.y-.29,origin.y+.29)
		framing_speed=lerpf(framing_speed,absf(speed),1.-exp(-9.*dt))
		lead=lerpf(lead,path,1.-exp(-6.8*dt))
		var direction:=forward.rotated(Vector3.UP,-lead*.44)
		var turn:=heading.signed_angle_to(direction,Vector3.UP)
		heading=heading.rotated(Vector3.UP,turn*(1.-exp(-dt*13.))).normalized()
		pull=lerpf(pull,clampf(accel.z*.19+along*.004,-.18,.27),1.-exp(-7.3*dt))
		head=head.lerp(accel*Vector3(.028,-.010,-.034),1.-exp(-11.*dt))
		vibration=lerpf(vibration,clampf(motion.road,-1.,1.) if motion else 0.,1.-exp(-29.*dt))
		var roll:=asin(clampf(body.basis.x.y,-.35,.35))
		stabilized_roll=lerpf(stabilized_roll,roll,1.-exp(-8.*dt))
		_spring(dt)
	anchor=origin
	anchor.y=lerpf(origin.y,heave,inertia)
	previous_mode=mode
	var fraction:=smoothstep(0.,200.,framing_speed*3.6)
	var lens:=0. if mode=="tv" else 5. if mode=="chase" else 1.15 if mode=="cockpit" else 2.8
	var target_fov:=64.+fraction*lens*dynamic
	fov=target_fov if hard or dynamic==0. else lerpf(fov,target_fov,1.-exp(-5.*dt))
	var distance:=clampf(length*1.8,6.8,8.)+fraction*.52+pull*inertia
	var look_ahead:=3.+clampf(framing_speed*.12,0.,8.)
	var sight:=forward.rotated(Vector3.UP,forward.signed_angle_to(heading,Vector3.UP)*inertia)
	var kick:Vector3=impulse*shake
	var position:=anchor-sight*distance+Vector3.UP*(2.25+fraction*.15)
	position+=(forward*kick.z-side*kick.x+Vector3.UP*(kick.y+.003*vibration*shake))*1.65
	var target:=anchor+sight*look_ahead+Vector3.UP*.85+side*(lead*inertia*.85)
	var up:=Vector3.UP.rotated(sight,clampf(-stabilized_roll*.19*(1.-stable)+twist*shake,-.07,.07))
	if mode=="cockpit" or mode=="hood":
		var h:=Vector3.ZERO
		if mode=="cockpit":
			h=(head*inertia+kick*.68+Vector3.UP*(vibration*.0038*shake)).clamp(-head_room-Vector3(0.,.006,.003),head_room)
		position=body*(eye+h)
		target=position+body.basis*Vector3(twist*shake*.51,-.015+h.y*.12,1.)*10.
		var compensate:=clampf(stabilized_roll*.41,-.09,.09)*stable if mode=="cockpit" else 0.
		up=body.basis.y.rotated(body.basis.z.normalized(),-compensate+twist*shake*.45).normalized()
	aspect=clampf(aspect,1.,3.7)
	var radius:=.32*tan(deg_to_rad(fov*.5))*sqrt(1.+aspect*aspect)+.068
	return {"position":position,"target":target,"up":up,"fov":fov,"follow_distance":distance,"look_ahead":look_ahead,"reset":hard,"pivot":anchor,"radius":radius}

func circuit(frame:Dictionary,track,car,dt:float):
	# Track barriers are analytic strips, not PhysicsServer bodies.
	var wanted:Vector3=frame.position
	var subject:=anchor+Vector3.UP*1.12
	var limit:=1.
	var near_plane:float=frame.radius
	var hint:=int(car.surface.index)
	var span:=subject.distance_to(wanted)
	var steps:=maxi(2,ceili(span/.61))
	for i in range(2,steps+1):
		var offset:=float(i)/steps
		var point:=subject.lerp(wanted,offset)
		var lane:Dictionary=track.project(point.x,point.z,hint)
		var wall:bool=absf(float(lane.lateral))>track.apron-near_plane and point.y<float(lane.y)+1.55+near_plane
		if wall or point.y<lane.y+near_plane:
			limit=maxf(0.,offset-.60/maxf(span,.1))
			break
	if frame.reset:compression=1.
	compression=minf(limit,lerpf(compression,1.,1.-exp(-dt*4.5)))
	if compression>=.999:return
	var p:=subject.lerp(wanted,compression)
	var tight:=1.-smoothstep(.28,.65,compression)
	p.y=lerpf(p.y,subject.y+2.55,tight)
	frame.position=p
	frame.target=frame.target.lerp(anchor+heading*1.35+Vector3.UP*.64,maxf(tight,1.-compression))
