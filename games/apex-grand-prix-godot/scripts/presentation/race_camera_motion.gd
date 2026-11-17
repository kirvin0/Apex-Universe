extends RefCounted
## Velocity feed-forward keeps chase framing independent of speed/frame rate.
## Speed cues are bounded FOV/look-ahead changes; no artificial speed overlay.
var anchor:=Vector3.ZERO
var heading:=Vector3.FORWARD
var fov:=64.0
var previous_mode:=""
var initialized:=false

func sample(mode: String,carrier: Transform3D,body: Transform3D,eye: Vector3,velocity: Vector3,speed: float,delta: float,reset: bool=false,length: float=4.115) -> Dictionary:
	var dt:=clampf(delta,0.0,.1)
	var origin:=carrier.origin
	var forward:=carrier.basis.z;forward.y=0
	forward=forward.normalized()if forward.length_squared()>.00001 else Vector3.BACK
	var jumped:=initialized and origin.distance_to(anchor)>20.0
	if reset or not initialized or previous_mode!=mode or jumped:
		anchor=origin;heading=forward;fov=64.0;initialized=true
	else:
		var feed:=Vector3(velocity.x,0,velocity.z)*dt
		anchor=(anchor+feed).lerp(origin,1.0-exp(-12.0*dt));anchor.y=origin.y
		heading=heading.slerp(forward,1.0-exp(-10.0*dt)).normalized()
	previous_mode=mode
	var fraction:=smoothstep(0.0,200.0,absf(speed)*3.6)
	var target_fov:=64.0+fraction*(4.0 if mode=="cockpit"else 6.0 if mode=="hood"else 8.0 if mode=="chase"else 0.0)
	fov=lerpf(fov,target_fov,1.0-exp(-5.0*dt))
	var distance:=clampf(length*1.8,6.8,8.0)+fraction*.6
	var look_ahead:=3.0+clampf(absf(speed)*.12,0.0,8.0)
	var position:=anchor-heading*distance+Vector3.UP*(2.25+fraction*.15)
	var target:=origin+heading*look_ahead+Vector3.UP*.85
	var up:=Vector3.UP
	if mode=="cockpit"or mode=="hood":
		position=body*eye
		target=position+body.basis*Vector3(0,-.015,1)*10.0
		up=body.basis.y.normalized()
	return {"position":position,"target":target,"up":up,"fov":fov,"follow_distance":distance,"look_ahead":look_ahead,"reset":reset or jumped}
