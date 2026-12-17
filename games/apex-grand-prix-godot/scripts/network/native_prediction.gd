extends RefCounted
## Local controls are always simulated on the next physics tick. Compare a
## host pose with our pose when its input was sent, not the live driver's
## position. A late packet is not a request to rewind the car. Account for
## corrections already applied while more messages were in flight.
const KEEP:=100
var history:Dictionary={}
var serial:=0
var confirmed:=0
var supported:=false
var position_delta:=Vector2.ZERO
var velocity_delta:=Vector2.ZERO
var yaw_delta:=0.
var moved:=Vector2.ZERO
var accelerated:=Vector2.ZERO
var turned:=0.
var placement:=-1
var accepted:=0

func reset():
	history.clear()
	confirmed=serial
	supported=false
	clear_errors()
	moved=Vector2.ZERO
	accelerated=Vector2.ZERO
	turned=0.
	placement=-1

func clear_errors():
	position_delta=Vector2.ZERO
	velocity_delta=Vector2.ZERO
	yaw_delta=0.

func record(car)->int:
	var current:=int(car.get_meta("visual_placement",0))
	if current!=placement:
		clear_errors()
		history.clear()
		placement=current
	serial+=1
	history[serial]=[Vector2(car.pos.x,car.pos.z)-moved,Vector2(car.vx,car.vz)-accelerated,car.yaw-turned]
	if history.size()>KEEP:history.erase(serial-KEEP)
	return serial

func acknowledge(car,id:int,packet:Array):
	if id<=confirmed or id>serial or not history.has(id):return
	confirmed=id
	supported=true
	accepted+=1
	var old:Array=history[id]
	position_delta=Vector2(packet[1],packet[2])*.01-old[0]-moved
	velocity_delta=Vector2(packet[4],packet[5])*.01-old[1]-accelerated
	yaw_delta=wrapf(packet[3]*.001-old[2]-turned,-PI,PI)
	# Reset, collision followed by a stop, or joining mid-race. We still
	# take authority from the host, including gear and pit placement.
	if position_delta.length()>31.:
		car.place_at(packet[1]*.01,packet[2]*.01,packet[3]*.001)
		car.vx=packet[4]*.01
		car.vz=packet[5]*.01
		car.gear=clampi(int(packet[10]),1,car.powertrain.gears)
		car.gear_sel=car.gear
		clear_errors()
		history.clear()
	elif int(packet[10])!=car.gear and car.shift_flash<=0 and not car.manual and absf(velocity_delta.length())>4.:
		car.gear=clampi(int(packet[10]),1,car.powertrain.gears)
		car.gear_sel=car.gear

func correct(car,dt:float):
	if placement!=int(car.get_meta("visual_placement",0)):
		clear_errors()
		return
	dt=clampf(dt,0.,.1)
	var dp:Vector2=(position_delta*(1.-exp(-4.3*dt))).limit_length(11.*dt)
	var dv:Vector2=(velocity_delta*(1.-exp(-5.4*dt))).limit_length(20.*dt)
	var turn:=clampf(yaw_delta*(1.-exp(-5.4*dt)),-1.7*dt,1.7*dt)
	if dp.length_squared()<.00000004 and dv.length_squared()<.00000004 and absf(turn)<.00001:return
	moved+=dp
	accelerated+=dv
	turned+=turn
	position_delta-=dp
	velocity_delta-=dv
	yaw_delta-=turn
	car.pos.x+=dp.x
	car.pos.z+=dp.y
	car.yaw+=turn
	car.vx+=dv.x
	car.vz+=dv.y
	car.refresh_frames()
	car.surface=car.track.project(car.pos.x,car.pos.z,car.surface.index)
	car.pos.y=car.surface.y
