extends RefCounted
## Resolve mountain cuts, columns, hangars and tunnel roofs in world space.
## Anchor the broadcast camera to an overlook, change view when passed.
const Grid=preload("res://scripts/roam/blackstone.gd")
var pole:=Vector3.ZERO
var anchor:=Vector3.ZERO
var lateral:=1.
var shoulder:=1.
var history:=Vector3.ZERO
var previous:=""
var previous_arm:=Vector2.ZERO
var swing_clearance:=0.

static func _floor(grid:Grid,p:Vector2,body:float)->float:
	var bed:=grid.field_height(p)
	var deck:=grid.structures.elevation(grid.structures.bridges,p)
	return maxf(bed,deck) if deck<body+2.55 else bed

static func _ceiling(grid:Grid,p:Vector2,body:float)->float:
	var tunnel:=grid.structures.overhead(p)
	var deck:=grid.structures.elevation(grid.structures.bridges,p)
	return minf(tunnel,deck-1.6) if deck>body+3. else tunnel

static func _blocked(grid:Grid,point:Vector3,body:float,terrain:bool,radius:float)->bool:
	var xz:=Vector2(point.x,point.z)
	return (terrain and point.y<_floor(grid,xz,body)+radius) or point.y>_ceiling(grid,xz,body)-radius or grid.obstacles.correction(xz,Vector2.ZERO,0.,radius+.055,point.y-radius,point.y+radius)!=Vector2.ZERO

static func _cut(grid:Grid,subject:Vector3,wanted:Vector3,body:float,terrain:bool,radius:=.345,refine:=false,lead:=.0)->float:
	var length:=wanted.distance_to(subject)
	var divisions:=maxi(2,ceili(length/(.58 if length<14. else 1.24)))
	# A boom may start within the chassis. The vertical clearance pass
	# starts at the boom tip itself, often right below a lintel. For that
	# pass the very first interval must be tested before bisection.
	var close:=minf(.65,1.3/maxf(.01,length)) if terrain else 0.
	var nearest:=1.
	for k in range(1,divisions+1):
		var fraction:=k/float(divisions)
		if fraction<close:continue
		var point:=subject.lerp(wanted,fraction)
		# During an orbit, estimate proximity before a pillar crosses the
		# centre ray. Use the same single spatial query as the hard cut.
		# The real lens radius is still a strict limit.
		if lead>.01 and terrain:
			var p:=Vector2(point.x,point.z)
			var zone:=lead*(.68+.32*fraction)
			var overlap:float=grid.obstacles.correction(p,Vector2.ZERO,0.,radius+.055+zone,point.y-radius,point.y+radius).length()
			var space:=minf(point.y-_floor(grid,p,body),_ceiling(grid,p,body)-point.y)-radius
			if overlap<zone and space>=.0:
				if overlap>0. or space<.48:
					var alpha:=clampf(minf(1.-overlap/zone,space/minf(.48,zone*.42)),.0,1.)
					nearest=minf(nearest,lerpf((k-.5)/float(divisions),1.,alpha))
				continue
		elif not _blocked(grid,point,body,terrain,radius):continue
		var safe:=(k-1)/float(divisions)
		if refine:
			# Track a slowly moving wall contact to within 1 cm. Quantising
			# the boom in half-metre steps makes the elevated pose jerk as
			# the driver pulls away from a wall. Stay on the near side.
			for _iteration in 6:
				var test:=(safe+fraction)*.5
				if _blocked(grid,subject.lerp(wanted,test),body,terrain,radius):
					fraction=test
				else:safe=test
		return minf(nearest,safe)
	return nearest

func _broadcast(grid:Grid,car,subject:Vector3,reset:bool)->Vector3:
	var d:=subject.distance_to(pole)
	var passed:=subject.distance_squared_to(anchor)>31.*31. and (pole-subject).dot(car.forward)<-5.
	if reset or passed or d>55. or _cut(grid,subject,pole,car.ride_y,true)<.993:
		var low:bool=_ceiling(grid,Vector2(car.pos.x,car.pos.z),car.ride_y)<car.ride_y+9.
		var best:=-1.
		anchor=subject
		for delta in [Vector3(10.,6.,22.),Vector3(-10.,5.,20.),Vector3(5.,3.,15.),Vector3(-5.,3.,13.),Vector3(-2.,2.,9.),Vector3(2.,2.,7.)]:
			var choice:Vector3=subject+car.forward*delta.z+car.right*delta.x*lateral
			var xz:=Vector2(choice.x,choice.z)
			choice.y=_floor(grid,xz,car.ride_y)+(2.4 if low else delta.y)
			var part:=_cut(grid,subject,choice,car.ride_y,true)
			var score:=part*minf(20.,subject.distance_to(choice))
			if score>best:
				best=score
				pole=subject.lerp(choice,part)
			if part>=1.:break
		lateral*=-1.
	if pole.distance_squared_to(subject)<9.:return subject+Vector3.UP*2.+car.forward*3.
	return pole

func adjust(frame:Dictionary,mode:String,car,delta:float,reset:bool):
	reset=reset or previous!=mode
	previous=mode
	if mode=="hood" or mode=="cockpit":return
	var grid:Grid=car.track
	var centre:Vector3=frame.get("pivot",car.pos) if mode=="chase" else car.pos
	reset=reset or frame.get("reset",false)
	var body:float=car.ride_y
	var subject:=centre+Vector3.UP*clampf(float(car.spec.body.get("H",.52))+.65,1.05,1.37)
	if mode=="tv":
		frame.position=_broadcast(grid,car,subject,reset)
		frame.fov=clampf(rad_to_deg(2.*atan(3.92/maxf(1.,subject.distance_to(frame.position)))),13.,61.)
		frame.target=centre+Vector3.UP*.78
		return
	var rear:Vector3=frame.position
	var look:Vector3=frame.target
	var advance:=minf(4.2,centre.distance_to(look))
	var projected:Vector3=centre+car.forward*advance
	var change:=_floor(grid,Vector2(projected.x,projected.z),body)-body
	var up:=_floor(grid,Vector2(rear.x,rear.z),body)-body
	var shift:=Vector3(0.,clampf(up,-1.79,3.8),clampf(change,-1.19,1.6))
	if reset:history=shift
	else:history=history.lerp(shift,1.-exp(-8.*delta))
	var margin:=maxf(.48,float(frame.get("radius",.48)))
	rear.y=maxf(body+up+maxf(.52,margin+.015),rear.y+history.y*.67)
	rear.y=minf(body+6.,rear.y)
	look.y+=history.z*.70
	# Speed of the arm relative to the chassis, in m/s. Driving fast
	# down a straight should not pull the camera towards the car. Let the
	# extra clearance fall away gradually after the player stops panning.
	var reach:=Vector2(rear.x-centre.x,rear.z-centre.z)
	var change_rate:=.0 if reset or delta<=0. else (reach-previous_arm).length()/maxf(delta,.001)
	previous_arm=reach
	if reset:swing_clearance=.0
	elif delta>0.:
		swing_clearance=maxf(swing_clearance*exp(-7.5*delta),clampf((change_rate-2.7)*.239,.0,3.4))
	var limit:=_cut(grid,subject,rear,body,true,margin,true,swing_clearance)
	if reset:shoulder=1.
	shoulder=minf(limit,lerpf(shoulder,1.,1.-exp(-3.9*delta)))
	var partial:=subject.lerp(rear,shoulder)
	# Ease between the normal angle and the overhead clearance pose.
	# Switching abruptly at a single distance shook the view beside walls.
	var tight:=1.-smoothstep(.40,.81,shoulder)
	if tight>0.:
		var space:=_ceiling(grid,Vector2(partial.x,partial.z),body)-maxf(.67,margin+.035)
		var raised:=partial
		raised.y=minf(space,lerpf(partial.y,maxf(body+3.15,partial.y),tight))
		# Lifting the camera can introduce a new obstruction at the portal.
		if raised.y>partial.y:
			partial.y=lerpf(partial.y,raised.y,_cut(grid,partial,raised,body,false,margin,true))
		else:partial=raised
		# Keep framing the vehicle in a side/rear glance. The nominal
		# forward axis may be pointing back towards the lens.
		var focus:=look-centre
		focus.y=0.
		look=look.lerp(centre+focus.limit_length(1.35)+Vector3.UP*.54,tight)
	frame.position=partial
	frame.target=look
