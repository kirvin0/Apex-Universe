extends RefCounted
## Opt in with vehicle.dynamics.trace.enable(600); call rows() after the run.
## A circular buffer, no calls into FileAccess or the renderer at tick time.
var _slots:Array[Dictionary]=[]
var _next:=0
var _count:=0

func enable(capacity:int)->void:
	_slots.clear()
	_slots.resize(clampi(capacity,0,1800))
	_next=0
	_count=0

func reset()->void:
	if not _slots.is_empty():enable(_slots.size())

func rows()->Array[Dictionary]:
	var out:Array[Dictionary]=[]
	for i in _count:
		out.append(_slots[posmod(_next-_count+i,_slots.size())].duplicate(true))
	return out

func capture(c,d)->void:
	if _slots.is_empty():return
	var points:Array=[]
	for w in d.wheels:
		points.append({"corner":w.index,"point":Vector3(w.patch.at.x,w.footprint_y,w.patch.at.y),
			"normal":w.patch.normal,"support_mps":d.support_velocity[w.index],"material":w.patch.kind,
			"wheel_rad_s":w.rolling_speed/w.radius,"radius_m":w.radius,"stroke_m":w.deflection,
			"rate_mps":d.stroke_rate[w.index],"load_n":w.normal*d.mass,"kappa":w.kappa,
			"alpha_rad":w.alpha,"slip_mps":w.slip_speed,"side_mps":w.sideways,
			"fx_n":w.fx*d.mass,"fy_n":w.fy*d.mass,"pressure_psi":w.pressure,
			"wear":c.wheel_tyre_wear[w.index],"temperature_c":c.wheel_tyre_temp[w.index]})
	_slots[_next]={"tick":d.tick,"seconds":d.seconds,"origin":c.pos,
		"pitch_yaw_roll":Vector3(d.tilt,c.yaw,d.lean),"velocity":Vector3(c.vx,d.vertical,c.vz),
		"angular_local":Vector3(d.pitch_rate,c.omega,d.roll_rate),"steer":c.steer_input,
		"wheel_angle":c.steer,"gas":c.throttle,"brake":c.brake,"handbrake":c.handbrake,
		"reverse":c.reverse,"gear":c.gear,"rpm":c.rev_frac*c.powertrain.redline,"patches":points,"floor_n":d.floor_load*d.mass,
		"begin":d.begins.duplicate(true),"slide":d.sliding.duplicate(true),"end":d.ends.duplicate(true)}
	_next=(_next+1)%_slots.size()
	_count=mini(_count+1,_slots.size())
