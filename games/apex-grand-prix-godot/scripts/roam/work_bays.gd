extends RefCounted
## Measuring equipment runs on Free Drive's physical clock. No path, grip,
## mass or scoring overrides. Readers observe the existing car and bank.
const Plan=preload("res://scripts/roam/courtyards.gd")
const Hull=preload("res://scripts/driving/physics/shell.gd")
const G:=9.81
const STILL:=.115
var stops:Dictionary={}
var memory:Dictionary={}
var active:=""
var prompt:=""
var offered:=false
var last_test:Dictionary={}
var stable:=0.
var receipt:Dictionary={}
var display:=""
var chime:=0
var cooldown:=0.
var available:=false

func install(track,trip):
	if "yards" in track and track.yards and track.yards.courts:
		stops=track.yards.courts.stops
	memory=trip.records.instruments if trip else {}

func reset():
	active=""
	prompt=""
	display=""
	offered=false
	receipt={}
	last_test={}
	stable=0.
	available=false
	cooldown=0.

func _release():
	if active!="":reset()

static func at(car)->Vector2:
	return Vector2(car.pos.x,car.pos.z)

static func still(car)->bool:
	return car.speed<=STILL and absf(car.omega)<.046 and absf(car.ride_velocity)<.095 and not car.airborne

static func compatible(drive)->bool:
	var trip=drive.journey
	return (not trip or (trip.jobs.id=="" and trip.tour.id=="" and trip.tour.result.is_empty() and not trip.overdue)) and not drive.track.ruts.blocked()

static func intersects(row:Array,car,inside:=false)->bool:
	# Separating axes for the scale and the actual body envelope. Include
	# nose and tail, also on the remote car. A bumper across the end counts.
	var world:=at(car)
	if absf(car.pos.y-float(row[5]))>1.75:return false
	var centre:=Plan.local_xz(row,world)
	var half:=Vector2(row[2],row[3])*.5
	if absf(centre.x)>half.x+4. or absf(centre.y)>half.y+4.:return false
	var body:Dictionary=car.spec.body
	var sizes:Array=Hull.HULLS.get(car.spec.id,[body.L*.5,body.L*.5,body.W*.5])
	var nose:=Vector2(car.forward.x,car.forward.z).rotated(-row[4]).normalized()
	var side:=nose.orthogonal()
	centre+=nose*((sizes[1]-sizes[0])*.5)
	var longitudinal:float=(sizes[0]+sizes[1])*.5
	var lateral:float=sizes[2]
	var extent:=nose.abs()*longitudinal+side.abs()*lateral
	if inside:
		return absf(centre.x)+extent.x<=half.x-.08 and absf(centre.y)+extent.y<=half.y-.08
	if absf(centre.x)>half.x+extent.x or absf(centre.y)>half.y+extent.y:return false
	return absf(centre.dot(nose))<=longitudinal+half.dot(nose.abs()) and absf(centre.dot(side))<=lateral+half.dot(side.abs())

static func occupied(row:Array,drive)->bool:
	for other in drive.cars:
		if other!=drive.player and intersects(row,other):return true
	return false

static func balance(car)->Dictionary:
	# w.rest is vertical acceleration, per kg of the whole car. On a
	# horizontal deck, static equilibrium is defined by the exact suspension
	# lever arms. Validate against *vertical* live support, not its projection
	# on a sloping tyre normal. No residual downforce or acceleration here.
	if not still(car) or car.wheels.size()!=4 or car.belly>.002 or car.dynamics.floor_load>.01:return {}
	var f:=0.
	var r:=0.
	var vertical:=0.
	var nose:=0.
	var spread:=Vector2(INF,-INF)
	for w in car.wheels:
		if w.weight<.2 or w.patch.normal.y<.999 or w.patch.water>.001:return {}
		spread.x=minf(spread.x,w.footprint_y)
		spread.y=maxf(spread.y,w.footprint_y)
		vertical+=w.weight
		if w.front:
			f+=w.rest
			nose+=w.weight
		else:r+=w.rest
	if spread.y-spread.x>.018 or absf(vertical-G)>.112 or absf(nose-f)>.102 or absf(f+r-G)>.019:return {}
	var kg:float=car.dynamics.mass
	if not is_finite(kg) or kg<=0.:return {}
	return {"kg":kg,"front":kg*f/(f+r),"rear":kg*r/(f+r)}

func previous(car,kind:String)->Dictionary:
	return memory.get(car.spec.id,{}).get(kind,{})

func remember(drive,kind:String,record:Dictionary):
	var id:String=drive.player.spec.id
	last_test=previous(drive.player,kind)
	if not memory.has(id):memory[id]={}
	memory[id][kind]=record
	if drive.journey:drive.journey.measurement_changed()

static func scale_reason(drive,row:Array)->String:
	var car=drive.player
	if occupied(row,drive):return "На весах должна быть одна машина"
	if not intersects(row,car,true):return "Поставьте машину целиком на весы"
	if balance(car).is_empty():return "Остановитесь на платформе"
	return ""

func _scale(drive,row:Array,dt:float):
	var car=drive.player
	if active!="scale":
		reset()
		active="scale"
	var cause:=scale_reason(drive,row)
	if not cause.is_empty():
		stable=0.
		offered=false
		prompt=cause if car.speed<.41 else ""
		display="ЗАНЯТО" if cause.begins_with("На ") else "СТОП"
		receipt={}
		return
	stable+=dt
	offered=false
	if stable<.64:
		prompt="Весовая   ·   Стабилизация"
		display="•••"
	elif receipt.is_empty():
		offered=true
		prompt="Взвесить машину"
		display="ГОТОВО"
	else:
		var kg:float=receipt.kg
		var share:float=receipt.front*100./kg
		display="%d КГ"%roundi(kg)
		var prev:=""
		if not last_test.is_empty():
			var delta:=roundi(kg)-roundi(last_test.kg)
			prev="   ·   Без изменений" if delta==0 else "   ·   %+.0f кг к прошлому"%delta
		prompt="%.0f кг%s\nПеред  %.0f кг  %.1f%%     Зад  %.0f кг  %.1f%%"%[roundi(kg),prev,roundi(receipt.front),share,roundi(kg)-roundi(receipt.front),100.-share]

func command(drive)->bool:
	if not offered or not compatible(drive) or not still(drive.player):return false
	if active=="scale":
		if stable<.64 or scale_reason(drive,stops.scale)!="" or not receipt.is_empty():return false
		receipt=balance(drive.player)
		if receipt.is_empty():return false
		remember(drive,"scale",receipt)
		chime+=1
		_scale(drive,stops.scale,0.)
		return true
	return false

func tick(drive,dt:float):
	cooldown-=dt
	if cooldown>0.:return
	var p:=at(drive.player)
	for key in stops:
		var row:Array=stops[key]
		if absf(p.x-row[0])>row[2]+row[3]+8. or absf(p.y-row[1])>row[2]+row[3]+8.:continue
		if not compatible(drive):break
		if key=="scale" and intersects(row,drive.player):
			_scale(drive,row,dt)
			return
	_release()
	# Stopping requires about a second. Only close cars need all 120 ticks.
	cooldown=.086
