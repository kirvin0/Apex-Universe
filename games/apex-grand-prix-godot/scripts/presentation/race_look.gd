extends RefCounted
## Orbit the actual chase rig. Inputs change the line of sight only, never
## heading or the motion filter used by the follow camera.
var drag:=MOUSE_BUTTON_NONE
var captured:=false
var previous:=Input.MOUSE_MODE_VISIBLE
var aim:=Vector2.ZERO
var angle:=Vector2.ZERO
var stick_view:=false
var wait_for_center:=false
const RETURN_SPEED:=.65 # m/s, ignores small movements of a parked car

static func stick(id:int)->Vector2:
	if id<0:return Vector2.ZERO
	var p:=Vector2(Input.get_joy_axis(id,JOY_AXIS_RIGHT_X),Input.get_joy_axis(id,JOY_AXIS_RIGHT_Y))
	var r:=p.length()
	if r<.17:return Vector2.ZERO
	return p.normalized()*pow(clampf((r-.17)/.83,0.,1.),1.32)

func cancel():
	release()
	stick_view=false
	wait_for_center=false
	aim=Vector2.ZERO
	angle=Vector2.ZERO

func recenter():
	aim=Vector2.ZERO
	stick_view=false
	# Clicking R3 often nudges the stick. Wait for neutral before accepting it.
	wait_for_center=true

func release():
	drag=MOUSE_BUTTON_NONE
	if captured and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:Input.mouse_mode=previous
	captured=false

func mouse(event:InputEvent,can_capture:bool)->bool:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_LEFT]:
		if drag!=MOUSE_BUTTON_NONE:return true
		drag=event.button_index
		if can_capture and DisplayServer.get_name()!="headless":
			previous=Input.mouse_mode
			captured=previous!=Input.MOUSE_MODE_CAPTURED
			if captured:Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
		return true
	if event is InputEventMouseMotion and drag!=MOUSE_BUTTON_NONE:
		move_view(event.relative*Vector2(.0056,.0044))
		return true
	return false

func move_view(offset:Vector2):
	if offset.is_zero_approx():return
	stick_view=false
	aim.x=wrapf(aim.x+offset.x,-PI,PI)
	aim.y=clampf(aim.y+offset.y,-.178,.73)

func cabin_mouse(relative:Vector2):
	if relative.is_zero_approx():return
	stick_view=false
	aim=(aim-relative*.003).clamp(Vector2(-1.4,-.95),Vector2(1.4,.6))
	angle=aim

func _update(dt:float,look:Vector2,speed:float,dragging:bool,cabin:bool,behind:bool):
	if dt<=0.:return
	dt=minf(dt,.1)
	if look.is_zero_approx():wait_for_center=false
	if not behind and not dragging and not wait_for_center and look.length_squared()>.00001:
		if cabin:
			aim=(aim-look*Vector2(2.85,1.52)*dt).clamp(Vector2(-1.4,-.95),Vector2(1.4,.6))
		else:move_view(look*Vector2(3.85,1.65)*dt)
		stick_view=true
	elif not stick_view and not dragging and absf(speed)>RETURN_SPEED:
		aim=Vector2.ZERO
	# A quick rear check temporarily overrides the lens, not the saved view.
	var target:=Vector2(PI,0.) if behind else aim
	var rate:=30. if behind or stick_view or dragging else 8.7
	var amount:=1.-exp(-rate*dt)
	angle.x=wrapf(lerp_angle(angle.x,target.x,amount),-PI,PI)
	angle.y=lerpf(angle.y,target.y,amount)
	if target==Vector2.ZERO and angle.length_squared()<.000001:angle=Vector2.ZERO

func cabin_view(dt:float,look:Vector2,speed:float,dragging:bool)->Vector2:
	_update(dt,look,speed,dragging,true,false)
	return angle

func orbit(frame:Dictionary,centre:Vector3,dt:float,look:Vector2,behind:bool,speed:float=0.):
	_update(dt,look,speed,drag!=MOUSE_BUTTON_NONE,false,behind)
	if angle==Vector2.ZERO:return
	var focus:=centre+Vector3.UP*.85
	var offset:Vector3=frame.position-focus
	var horizontal:=Vector3(offset.x,0.,offset.z)
	var radius:=maxf(horizontal.length(),3.)
	var tilt:=clampf(atan2(offset.y,radius)+angle.y,-.04,1.08)
	# The eye orbits left when the driver looks right.
	var direction:=horizontal.normalized().rotated(Vector3.UP,-angle.x)
	var length:=sqrt(radius*radius+offset.y*offset.y)
	frame.position=focus+(direction*cos(tilt)+Vector3.UP*sin(tilt))*length
	frame.target=frame.target.lerp(focus,smoothstep(.0,.69,angle.length()))
