extends RefCounted
## The chase pivot, lens and aim share one time-sampled carrier position.
## Speed cues are bounded FOV/look-ahead changes; no artificial speed overlay.
var anchor:=Vector3.ZERO
var heading:=Vector3.FORWARD
var fov:=64.0
var framing_speed:=0.0
var previous_mode:=""
var initialized:=false

func sample(mode: String,carrier: Transform3D,body: Transform3D,eye: Vector3,_velocity: Vector3,speed: float,delta: float,reset: bool=false,length: float=4.115) -> Dictionary:
	var dt:=clampf(delta,0.0,.1)
	var origin:=carrier.origin
	var forward:=carrier.basis.z;forward.y=0
	forward=forward.normalized()if forward.length_squared()>.00001 else Vector3.BACK
	var jumped:=initialized and origin.distance_to(anchor)>20.0
	if reset or not initialized or previous_mode!=mode or jumped:
		anchor=origin;heading=forward;fov=64.0;initialized=true
		framing_speed=absf(speed)
	elif dt>0.0:
		# Follow the rendered car exactly in the road plane. Absorb short
		# vertical bumps, but keep the lens close on steep crests and jumps.
		var height:=lerpf(anchor.y,origin.y,1.0-exp(-16.0*dt))
		anchor=Vector3(origin.x,clampf(height,origin.y-.35,origin.y+.35),origin.z)
		var turn:=heading.signed_angle_to(forward,Vector3.UP)
		heading=heading.rotated(Vector3.UP,turn*(1.0-exp(-10.0*dt))).normalized()
		framing_speed=lerpf(framing_speed,absf(speed),1.0-exp(-9.0*dt))
	previous_mode=mode
	var fraction:=smoothstep(0.0,200.0,(framing_speed if mode=="chase" else absf(speed))*3.6)
	var target_fov:=64.0+fraction*(4.0 if mode=="cockpit"else 6.0 if mode=="hood"else 8.0 if mode=="chase"else 0.0)
	fov=lerpf(fov,target_fov,1.0-exp(-5.0*dt))
	var distance:=clampf(length*1.8,6.8,8.0)+fraction*.6
	var look_ahead:=3.0+clampf(framing_speed*.12,0.0,8.0)
	var position:=anchor-heading*distance+Vector3.UP*(2.25+fraction*.15)
	var target:=anchor+heading*look_ahead+Vector3.UP*.85
	var up:=Vector3.UP
	if mode=="cockpit"or mode=="hood":
		position=body*eye
		target=position+body.basis*Vector3(0,-.015,1)*10.0
		up=body.basis.y.normalized()
	return {"position":position,"target":target,"up":up,"fov":fov,"follow_distance":distance,"look_ahead":look_ahead,"reset":reset or jumped,"pivot":anchor}
