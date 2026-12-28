extends RefCounted
## Voluntary 0–100–0. Records a private, per-car comparison. No rewards,
## checkpoints, spawn, barriers or changes to the drivetrain. Times come
## from the same clock, throttle threshold and physics as NativeTelemetry.
const Telemetry=preload("res://scripts/engineering/native_telemetry.gd")
const Plan=preload("res://scripts/roam/courtyards.gd")
const TARGET:=100.
const LENGTH:=300.
const SETTLE:=.37
const COUNT:=2.4
var remote_event:=false
var state:=""
var time:=0.
var stopped:=0.
var elapsed:=0.
var anchor:=Vector2.ZERO
var last:=Vector2.ZERO
var last_kmh:=0.
var braking:=0.
var distance:=0.
var clock:Telemetry
var status:=""
var lamp:=0
var cue:=0
var verdict:=""
var peak:=0.

func clear():
	state=""
	status=""
	clock=null
	lamp=0

static func point(c)->Vector2:
	return Vector2(c.pos.x,c.pos.z)

func clear_path(d,row:Array)->bool:
	# Leave the secondary crossing open at all times. Reject an occupied
	# lane, and a moving car about to enter it, including an online peer
	# arriving after the starter has gone green.
	if remote_event:return false
	for peer in d.cars:
		if peer==d.player:continue
		var p:=Plan.local_xz(row,point(peer))
		if p.x*p.x>160.*160. or p.y < -100. or p.y>LENGTH+139.:continue
		var v:=Vector2(peer.vx,peer.vz).rotated(-row[4])
		var safety:=Rect2(-11.,-8.,22.,LENGTH+26.)
		if safety.has_point(p) or safety.intersects(Rect2(p,v*1.55).abs().grow(.31)):return false
	return true

static func facing(c,row:Array)->bool:
	return Vector2(c.forward.x,c.forward.z).rotated(-row[4]).y>.996

func align(d,row:Array,inside:bool)->String:
	if not inside or not facing(d.player,row):return "Ангар 03   ·   Встаньте в рамку по стрелке"
	if not clear_path(d,row):return "Ангар 03   ·   Полоса занята"
	return ""

func begin(d):
	time=0.
	elapsed=0.
	stopped=0.
	last_kmh=0.
	braking=0.
	distance=0.
	peak=0.
	last=point(d.player)
	anchor=last
	state="count"
	status="Старт по зелёному   ·   3\nОставайтесь на месте"
	lamp=1
	verdict=""

func finish(reason:String,label:String):
	verdict=reason
	status=label
	state="end"
	time=0.
	lamp=-1 if reason!="clean" else 4
	clock=null

func result(d):
	var r:={"ms":clock.record.accelerationMs,"metres":braking}
	d.bays.receipt=r
	d.bays.remember(d,"strip",r)
	var prior:Dictionary=d.bays.last_test
	var t:="0 – 100   %.2f с"%(r.ms*.001)
	var dist:="100 – 0   %.1f м"%r.metres
	if not prior.is_empty():
		var tenths:=roundi(r.metres*10.)-roundi(prior.metres*10.)
		var hundredths:=roundi(r.ms*.1)-roundi(prior.ms*.1)
		t+="    (%+.2f с)"%(hundredths*.01) if hundredths else "    (как раньше)"
		dist+="    (%+.1f м)"%(tenths*.1) if tenths else "    (как раньше)"
	finish("clean",t+"\n"+dist)

func step(d,row:Array,dt:float):
	var c=d.player
	time+=dt
	elapsed+=dt
	if state=="end":
		if time>2.25:lamp=0
		if time>8. or (c.speed>4. and time>3.1):clear()
		return
	var current:=point(c)
	var speed:float=c.speed_kmh
	var p:=Plan.local_xz(row,current)
	var ds:=last.distance_to(current)
	if ds>maxf((speed+4.)*dt*.4,1.8) or absf(p.x)>6.7 or p.y < -5. or c.wall_impact>.25 or c.airborne:
		finish("invalid","Замер отменён   ·   Вне полосы")
		return
	if not clear_path(d,row):
		finish("busy","Замер отменён   ·   Полоса занята")
		return
	if state=="count":
		if current.distance_to(anchor)>.137 or speed>1. or c.throttle>.85:
			finish("false","Фальстарт   ·   Дождитесь зелёного")
			return
		lamp=1+mini(2,int(time/.8))
		status="Старт по зелёному   ·   %d\nОставайтесь на месте"%(4-lamp)
		if time>=COUNT:
			time=0.
			state="green"
			lamp=4
			cue+=1
			status="Старт   ·   Газ до упора"
			clock=Telemetry.new(c.spec.id,"blackstone",{})
		last=current
		return

	if elapsed>40. or p.y>=LENGTH or c.forward_speed<-.45:
		finish("short" if peak<TARGET else "overrun","Не набрано 100 км/ч" if peak<TARGET else "Остановитесь в пределах 300 м")
		return
	clock.update(dt,c)
	peak=maxf(peak,speed)
	if state=="green":
		if clock.launch!=null:
			state="run"
			time=0.
		elif speed>=3. or current.distance_to(anchor)>.53 or time>12.:
			finish("slow","Замер отменён   ·   Старт с полным газом")
			return
	if state=="run":
		if time>1.:lamp=0
		if clock.record.accelerationMs<=0.:
			status="Разгон до 100 км/ч   ·   %.0f м осталось"%(LENGTH-p.y)
			if (time>.55 and c.brake>.28 and speed<peak-.5) or (time>2. and speed<.5):
				finish("short","Не набрано 100 км/ч   ·   %.0f км/ч"%peak)
				return
		else:
			status="Тормозите до полной остановки"
			if last_kmh>=TARGET and speed<TARGET:
				if c.brake<.08:
					finish("coast","Повторите с торможением от 100 км/ч")
					return
				# Interpolate the descending crossing within this physical
				# step. Count distance along the car's path, not displacement.
				braking=ds*clampf((TARGET-speed)/(last_kmh-speed),0.,1.)
				state="brake"
	elif state=="brake":
		braking+=ds
		status="Торможение   ·   %.1f м"%braking
		if speed>TARGET+1. or c.throttle>.45:
			finish("power","Замер отменён   ·   Повторный разгон")
			return
		stopped=stopped+dt if speed<.24 and not c.airborne else 0.
		if stopped>=SETTLE:
			result(d)
			return
	last=current
	last_kmh=speed
	distance+=ds
