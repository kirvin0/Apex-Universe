extends RefCounted
## One horizontal field per bank of seats. X = how far along the stand to
## look, Y = applause, Z = quick reaction to the closest pass. Values live
## in this race only. The mirrors and main camera consume the same field.
const CELLS := 16
const STEP := 1.0/30.0
const SHADER = preload("res://scripts/presentation/drag_spectators.gdshader")

class Bank:
	var start: Vector2
	var axis: Vector2
	var pitch: float
	var material := ShaderMaterial.new()
	var wave := PackedVector4Array()
	var active := false
	var targets := PackedVector4Array()

	func _init(a: Vector3, b: Vector3, quality: String) -> void:
		start = Vector2(a.x,a.z)
		var span := Vector2(b.x,b.z)-start
		pitch = span.length()/(CELLS-1)
		axis = span.normalized()
		wave.resize(CELLS)
		targets.resize(CELLS)
		material.shader = SHADER
		material.set_shader_parameter("rows",Vector4(axis.x,axis.y,-axis.dot(start),1./pitch))
		material.set_shader_parameter("reach",65. if quality=="low" else 92. if quality=="medium" else 126.)
		clear()

	func clear() -> void:
		active = false
		wave.fill(Vector4.ZERO)
		material.set_shader_parameter("fans",wave)
		material.set_shader_parameter("clock",0.)

	func sample(cars: Array, eye: Vector2, dt: float) -> void:
		var length := pitch*(CELLS-1)
		var near := start+axis*clampf((eye-start).dot(axis),0.,length)
		if near.distance_squared_to(eye)>175.*175.:
			if active: clear()
			return
		active = true
		targets.fill(Vector4.ZERO)
		for car in cars:
			if car.get("ghost"): continue
			var offset := Vector2(car.pos.x,car.pos.z)-start
			var across := absf(axis.cross(offset))
			var along := axis.dot(offset)
			if across>54. or along< -70. or along>length+70.: continue
			var motion := smoothstep(.7,9.,car.speed)
			if motion<=0.: continue
			var interest := motion*(1.-smoothstep(27.,54.,across))
			var pace := .32+.68*smoothstep(5.,40.,car.speed)
			var direction := axis.dot(Vector2(car.vx,car.vz))
			for j in CELLS:
				var gap := along-pitch*j
				var ahead := gap*direction<0.
				var attention := interest*(1.-smoothstep(9.,64. if ahead else 45.,absf(gap)))
				if attention<=0.: continue
				var shout := interest*pace*(1.-smoothstep(3.,28. if ahead else 22.,absf(gap)))
				# A pack excites the crowd without multiplying the gesture amplitude.
				var t := targets[j]
				t.x += clampf(gap*.052,-1.,1.)*attention
				t.w += attention
				t.y = maxf(t.y,shout)
				t.z = maxf(t.z,interest*pace*(1.-smoothstep(2.,16.,absf(gap))))
				targets[j] = t
		var turn := 1.-exp(-dt*8.)
		var rise := 1.-exp(-dt*6.8)
		var fall := 1.-exp(-dt*1.25)
		for j in CELLS:
			var t := targets[j]
			var v := wave[j]
			v.x = lerpf(v.x,t.x/maxf(1.,t.w),turn if t.w>0. else fall*1.7)
			v.y = lerpf(v.y,t.y,rise if t.y>v.y else fall)
			v.z = lerpf(v.z,t.z,turn if t.z>v.z else fall*3.2)
			wave[j] = v
		material.set_shader_parameter("fans",wave)

var banks: Array[Bank] = []
var clock := 0.
var pending := STEP
var elapsed := 0.

func add(a: Vector3,b: Vector3,quality: String) -> ShaderMaterial:
	var bank := Bank.new(a,b,quality)
	banks.append(bank)
	return bank.material

func reset() -> void:
	pending = STEP
	elapsed = 0.
	clock = 0.
	for bank in banks: bank.clear()

func advance(delta: float, cars: Array, camera: Vector3, reduced: bool) -> void:
	if delta<=0.: return
	var dt := minf(delta,.1)
	clock += dt
	pending += dt
	elapsed += dt
	var sample := pending>=STEP
	for bank in banks:
		if sample:
			bank.sample(cars,Vector2(camera.x,camera.z),minf(elapsed,.1))
		if bank.active:
			bank.material.set_shader_parameter("clock",clock)
			bank.material.set_shader_parameter("amount",.28 if reduced else 1.)
	if sample:
		pending = fmod(pending,STEP)
		elapsed = 0.
