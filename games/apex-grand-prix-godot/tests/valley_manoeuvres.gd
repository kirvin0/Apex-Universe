extends RefCounted
## Reproducible, input-only manoeuvres on the production Blackstone field.
## Reused in the physics assertions and in footage captured with the game rig.
const Driver=preload("res://tests/valley_driver.gd")

class Marsh:
	const EDGE=Vector2(1466,-1259)
	const YAW=-1.5171323333407911
	const AXIS=Vector2(-sin(YAW),cos(YAW))
	var ticks:=0
	var laden:=-1
	var phase:=0
	var rock:=true

	func departure()->Vector3:
		var start:=EDGE-3.85*AXIS
		return Vector3(start.x,YAW,start.y)

	func along(car)->float:
		return (Vector2(car.pos.x,car.pos.z)-EDGE).dot(AXIS)

	func controls(car)->Dictionary:
		var i:=ticks
		ticks+=1
		if i<83:return {"throttle":1.}
		if laden<0:
			phase=1
			if car.speed>=.085:return {}
			laden=i
		var age:=i-laden
		if age<145 or not rock:phase=2
		elif age<188:phase=3
		elif age<238:phase=4
		else:phase=5
		if phase==3 or phase==5:
			return {"brake":1.,"reverse":car.speed_kmh<2.}
		return {"throttle":1.}

class ReturnLoop extends Driver:
	const FLOOR=Vector2(-1191.,-1.)
	const RADIUS=8.5
	const HALF=14
	var repeat_index:=0
	func _init():
		var path:=PackedVector2Array()
		for lap in 2:
			for way in [1,-1]:
				for i in HALF*2:
					path.append(FLOOR+Vector2(i-HALF,-RADIUS)*way)
				var n:=ceili(RADIUS*PI)
				for i in n:
					var offset:=Vector2(HALF,0)+Vector2(0,-RADIUS).rotated(i*PI/n)
					path.append(FLOOR+offset*way)
			if lap==0:repeat_index=path.size()
		lay(path,11.,2.8)
