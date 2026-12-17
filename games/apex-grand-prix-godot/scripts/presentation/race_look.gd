extends RefCounted
## Orbit the actual chase rig. Inputs change the line of sight only, never
## heading or the motion filter used by the follow camera.
var drag:=MOUSE_BUTTON_NONE
var captured:=false
var previous:=Input.MOUSE_MODE_VISIBLE
var aim:=Vector2.ZERO
var angle:=Vector2.ZERO
var hold:=0.
var rear:=false

static func stick(id:int)->Vector2:
	if id<0:return Vector2.ZERO
	var p:=Vector2(Input.get_joy_axis(id,JOY_AXIS_RIGHT_X),Input.get_joy_axis(id,JOY_AXIS_RIGHT_Y))
	var r:=p.length()
	if r<.17:return Vector2.ZERO
	return p.normalized()*pow(clampf((r-.17)/.83,0.,1.),1.32)

func cancel():
	release()
	rear=false
	hold=0.
	aim=Vector2.ZERO
	angle=Vector2.ZERO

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
	aim.x=wrapf(aim.x+offset.x,-PI,PI)
	aim.y=clampf(aim.y+offset.y,-.178,.73)
	hold=.38

func orbit(frame:Dictionary,centre:Vector3,dt:float,look:Vector2,behind:bool):
	dt=clampf(dt,0.,.1)
	if behind:
		aim=Vector2(PI,0.)
		hold=0.
	elif rear:
		aim=Vector2.ZERO
	elif look.length_squared()>.00001:
		move_view(look*Vector2(3.85,1.65)*dt)
	elif drag==MOUSE_BUTTON_NONE:
		hold=maxf(0.,hold-dt)
		if hold<=0.:aim=Vector2.ZERO
	rear=behind
	var rate:=30. if behind or hold>0. or drag!=MOUSE_BUTTON_NONE else 8.7
	var amount:=1.-exp(-rate*dt)
	angle.x=wrapf(lerp_angle(angle.x,aim.x,amount),-PI,PI)
	angle.y=lerpf(angle.y,aim.y,amount)
	if aim==Vector2.ZERO and angle.length_squared()<.000001:angle=Vector2.ZERO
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
