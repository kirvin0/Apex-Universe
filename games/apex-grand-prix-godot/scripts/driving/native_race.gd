class_name NativeRace
extends RefCounted

const Track = preload("res://scripts/driving/native_track.gd")
const Vehicle = preload("res://scripts/driving/native_vehicle.gd")
const Driver = preload("res://scripts/driving/native_ai.gd")
const Telemetry = preload("res://scripts/engineering/native_telemetry.gd")
const FIXED_STEP := 1.0/60.0
const PARKED := {"throttle":0.0,"brake":1.0,"steer":0.0,"handbrake":false,"reverse":false}
signal state_changed(new_state: String)
signal lap_completed(car_index: int,lap_ms: float,valid: bool)
signal race_finished(final_results: Array)
signal body_contact(sample: Dictionary)
signal remote_contact(sample: Dictionary)
signal player_contact(strength: float, contact_position: Vector3)
var track
var cars: Array = []
var ai: Array = []
var player
var settings: Dictionary = {}
var state := "idle"
var previous_state := "racing"
var clock := 0.0
var race_clock := 0.0
var lap_clock := 0.0
var laps := 3
var lights := 0
var lights_out := false
var light_timer := 0.0
var go_delay := 0.8
var drag_go_at := 0.0
var drag_distance_m := 402.336
var accumulator := 0.0
var seed_value := 1
var rng_state := 1
var network_role := ""
# Only a host advertising this capability owns car-to-car impulses.
# Walls and road contacts always stay on the local physics step.
var host_contacts:=false
var confirmed_contacts:Array[Dictionary]=[]
var pending_pulses := {}
var session_stats := {}
var telemetry: Array = []
var telemetry_clock := 0.0
var thermal_frames: Array = []
var _source_spec := {}
var _source_track := {}

static func create(car_spec: Dictionary,track_data: Dictionary,race_settings: Dictionary = {}):
	var race = new()
	race.configure(car_spec,track_data,race_settings)
	return race

func configure(car_spec: Dictionary,track_data: Dictionary,race_settings: Dictionary = {}) -> void:
	_source_spec=car_spec.duplicate(true)
	_source_track=track_data
	settings=race_settings.duplicate(true)
	if not settings.has("mode"): settings.mode=track_data.get("mode","circuit")
	track=Track.new(track_data)
	laps=clampi(int(settings.get("laps",3)),1,100)
	drag_distance_m=maxf(1.0,float(settings.get("dragDistanceM",settings.get("drag_distance_m",402.336))))
	seed_value=int(settings.get("seed",1))
	rng_state=seed_value&0xffffffff
	go_delay=0.55+_random()*0.8
	clock=0.0
	race_clock=0.0
	accumulator=0.0
	telemetry_clock=0.0
	lights=0
	lights_out=false
	light_timer=0.0
	cars.clear()
	ai.clear()
	telemetry.clear()
	thermal_frames.clear()
	pending_pulses.clear()
	session_stats={"distance_meters":0.0,"off_track_seconds":0.0,"drift_seconds":0.0,"top_speed_kmh":0.0,"resets":0,"collisions":0,"last_collision_clock":-10.0}
	var difficulty := str(settings.get("difficulty","normal"))
	var event: Dictionary = settings.get("event",{})
	var league := str(event.get("leagueId",""))
	if not league.is_empty() and Driver.DIFFICULTY.has(event.get("difficulty")):
		difficulty = event.difficulty
		settings.difficulty = difficulty
	var opponents := clampi(int(settings.get("opponents",settings.get("ai_count",settings.get("aiCount",7)))),0,31)
	if settings.mode=="drag": opponents=mini(opponents,1)
	if settings.mode=="practice" and not race_settings.has("opponents"): opponents=0
	var rival_specs: Array=settings.get("opponent_specs",[])
	var copies := {car_spec.id:1}
	var pilot_paint := clampi(int(settings.get("pilot_paint",0)),0,9)
	for i in range(opponents+1):
		var selected: Dictionary=car_spec if i==0 or rival_specs.is_empty() else rival_specs[(i-1)%rival_specs.size()]
		var car=Vehicle.new(selected,track)
		car.num=i+1
		car.nid=1 if i==0 else 99+i
		car.is_player=i==0
		car.driver_name=str(settings.get("player_name",selected.get("name","Driver"))) if i==0 else "Пилот %d"%(i+1)
		car.manual=i==0 and not car.powertrain.electric and settings.get("transmission","auto")=="manual"
		cars.append(car)
		if i>0:
			# Repeated models keep distinct liveries, also sent in the normal network grid.
			var copy := int(copies.get(selected.id,0))
			if copy>0:
				var skip := pilot_paint if selected.id==car_spec.id else 0
				car.paint_index = posmod(copy*5+seed_value,9)
				if car.paint_index>=skip: car.paint_index+=1
			copies[selected.id]=copy+1
			var pace_jitter := 0.006 if difficulty=="insane" else 0.028
			var driver=Driver.new(car,track,{"tier":difficulty,"league":league,"jitter":(i%3)*pace_jitter,"seed":i+1+seed_value-1,"strict_limits":str(settings.get("sessionKind",settings.get("session_kind","")))=="qualifying"})
			ai.append(driver)
			car.driver=driver
			if settings.mode=="drag":
				car.drag_reaction=float({"easy":0.58,"normal":0.4,"hard":0.27,"insane":0.17}.get(difficulty,0.4))+((i*37)%7)*(0.012 if difficulty=="insane" else 0.035)
				# The driver reads the same normalised tachometer as the player.
				var shift_rpm: float = car.powertrain.get("shiftRpm",car.powertrain.redline)
				var target := clampf(inverse_lerp(car.powertrain.idle,car.powertrain.redline,shift_rpm),.865,.957)
				var miss: float = (1.-driver.precision)*(.06+.012*posmod(i*13,5))
				car.drag_shift_point=clampf(target-miss,.75,.96)
				if league=="gold": car.drag_reaction-=.045
				car.manual=not car.powertrain.electric
	player=cars[0] if not cars.is_empty() else null
	place_on_grid()
	_set_state("countdown")
	if bool(settings.get("skip_countdown",false)): begin_racing()

func _random() -> float:
	rng_state=(rng_state*1664525+1013904223)&0xffffffff
	return rng_state/4294967296.0

func _set_state(new_state: String) -> void:
	if state==new_state: return
	state=new_state
	state_changed.emit(state)

func is_engineering_session() -> bool:
	return settings.get("mode","")=="practice" or not str(settings.get("sessionKind",settings.get("session_kind",""))).is_empty()

func grid_cars() -> Array:
	var grid_order := cars.duplicate()
	if network_role=="client": return grid_order
	for car in cars:
		if car.is_player:
			grid_order.erase(car)
			if bool(settings.get("playerLast",settings.get("player_last",true))): grid_order.append(car)
			else: grid_order.push_front(car)
			break
	var qualifying_grid: Array=settings.get("qualifying_grid",settings.get("qualifyingGrid",[])) if settings.get("qualifying_grid",settings.get("qualifyingGrid",[])) is Array else []
	if settings.mode!="drag" and not is_engineering_session() and not qualifying_grid.is_empty():
		var qualified: Array=[]
		for entry in qualifying_grid:
			var entry_nid: int=int(entry.get("nid",entry.get("i",0))) if entry is Dictionary else int(entry)
			for car in grid_order:
				if car.nid==entry_nid and not qualified.has(car): qualified.append(car)
		for car in grid_order:
			if not qualified.has(car): qualified.append(car)
		grid_order=qualified
	return grid_order

func place_on_grid() -> void:
	var grid_order := grid_cars()
	for i in range(cars.size()):
		var car=cars[i]
		var slot_index := grid_order.find(car)
		var frame: Dictionary
		var lateral: float
		if settings.mode=="drag":
			frame=track.at(track.drag_start_s-floor(slot_index/2.0)*8.0)
			lateral=-2.6 if slot_index%2==0 else 2.6
		else:
			frame=track.at(track.length-36.0-slot_index*15.0)
			lateral=-3.4 if slot_index%2==0 else 3.4
		car.reset_energy()
		car.thermal=Vehicle.Thermal.create()
		car.place_at(frame.x+frame.rx*lateral,frame.z+frame.rz*lateral,atan2(-frame.tx,frame.tz))
		car.progress=car.surface.s-track.length
		car.lap=1
		car.laps_done=0
		car.started=false
		car.gate_count=0
		car.lap_times.clear()
		car.best_lap=0.0
		car.valid_best=0.0
		car.lap_invalid=false
		car.reset_tyres()
		car.finished=false
		car.finish_time=0
		car.drag_distance_m=0.0
		car.drag_raw_time_ms=0
		car.drag_time_ms=0
		car.drag_trap_speed_kmh=0.0
		car.false_start=false
		car.drag_penalty_ms=0
		car.drag_launched=false
	resort_standings()

func restart() -> void:
	configure(_source_spec,_source_track,settings)

func begin_racing() -> void:
	lights_out=true
	lights=4 if settings.mode=="drag" else 5
	if settings.mode=="drag":
		drag_go_at=race_clock
		for car in cars:
			car.drag_distance_m=0.0
			car.drag_last_s=car.surface.s
			car.started=true
			car.lap_start=drag_go_at
			car.progress=0.0
	_set_state("racing")

func pause() -> void:
	if state!="racing" and state!="countdown": return
	previous_state=state
	accumulator=0.0
	_set_state("paused")

func resume() -> void:
	if state=="paused": _set_state(previous_state)

func finish_session() -> void:
	if state=="finished": return
	_set_state("finished")
	resort_standings()
	race_finished.emit(results())

# A manual reset would let a driver skip a corner or recover from a spin.
# Keep internal respawn available for explicit simulation transitions.
func allows_manual_recovery() -> bool:
	return settings.get("mode")=="roam" or (network_role.is_empty() and is_engineering_session())

func respawn(car = null) -> void:
	if car==null: car=player
	if car==null: return
	var index: int=track.idx(car.surface.s+4.0)
	var offset: float=track.line_offset[index]
	var old_speed := minf(car.speed,12.0)
	car.place_at(track.px[index]+track.rx[index]*offset,track.pz[index]+track.rz[index]*offset,atan2(-track.tx[index],track.tz[index]))
	car.vx=track.tx[index]*old_speed
	car.vz=track.tz[index]*old_speed
	if car.is_player and state=="racing":
		session_stats.resets+=1
		car.lap_invalid=true

func shift(up: bool) -> bool:
	if player==null: return false
	return player.driver_shift(up)

func apply_setup(new_setup: Dictionary,new_powertrain: Dictionary) -> void:
	if player==null: return
	player.configure_setup(new_setup,new_powertrain)
	_source_spec.setup=new_setup.duplicate(true)
	_source_spec.powertrain=new_powertrain.duplicate(true)

signal contacts_sampled(dt:float)

func step(dt: float,controls: Dictionary = {}) -> void:
	if state=="paused" or state=="idle" or not is_finite(dt) or dt<=0.0: return
	if controls.get("reset",false) and allows_manual_recovery():
		pending_pulses.reset=true
	for pulse in ["shift_up","shift_down","ignition","neutral","lever_press"]:
		if bool(controls.get(pulse,false)): pending_pulses[pulse]=true
	# Match game.js: cap a long render frame at six 60 Hz simulation ticks.
	accumulator=minf(accumulator+minf(dt,0.1),FIXED_STEP*6.0)
	var count := 0
	while accumulator+0.000000001>=FIXED_STEP and count<6:
		var running:=state=="racing"
		_fixed_step(FIXED_STEP,controls)
		if running and state=="racing":contacts_sampled.emit(FIXED_STEP)
		accumulator-=FIXED_STEP
		count+=1

func _apply_driver_actions() -> void:
	if not player or not player.is_player or player.finished:return
	if pending_pulses.get("ignition",false):player.toggle_ignition()
	if pending_pulses.get("neutral",false):player.select_range(0)
	elif pending_pulses.get("shift_up",false):shift(true)
	elif pending_pulses.get("shift_down",false):shift(false)
	if pending_pulses.get("lever_press",false):player.lever_tap=true

func _fixed_step(dt: float,controls: Dictionary) -> void:
	clock+=dt
	if state=="countdown" and network_role!="client":
		if settings.mode=="drag" and float(controls.get("throttle",0.0))>0.18 and not player.false_start:
			player.false_start=true
			player.drag_penalty_ms=1000
		light_timer+=dt
		var final_amber := 3 if settings.mode=="drag" else 5
		var hold := go_delay if lights>=final_amber else 0.8
		if light_timer>hold:
			light_timer=0.0
			if lights<final_amber:
				lights+=1
				if lights>=final_amber: go_delay=0.55+_random()*0.8
			else: begin_racing()
	if bool(pending_pulses.get("reset",false)): respawn()
	_apply_driver_actions()
	pending_pulses.clear()
	var driving_context: Dictionary = {}
	for i in range(cars.size()):
		var car=cars[i]
		if car.ghost: continue
		var input: Dictionary=PARKED
		# Keep a finished AI rolling on an in-lap instead of parking it on
		# the live finish straight. Timing below freezes at the chequered flag.
		var in_lap: bool = car.finished and state=="racing" and settings.mode!="drag" and car.driver!=null and not car.remote and not car.is_player
		if not car.finished or in_lap:
			if car.is_player:
				if state=="racing": input=controls
			elif car.remote:
				if state=="racing": input=car.remote_input
			elif settings.mode=="drag": input=drag_ai_input(car)
			elif car.driver!=null:
				if driving_context.is_empty(): driving_context={"state":state,"lights_out":lights_out,"clock":clock}
				input=car.driver.update(dt,cars,driving_context)
		if car.service: car.consuming = state=="racing" and not car.finished
		car.step(dt,input)
		if car.online_charge and car==player and car.is_player and state=="racing" and not car.finished:
			car.online_charge.step(car,dt,car.speed,true)
	resolve_collisions()
	if state=="racing":
		if player!=null and player.is_player and not player.finished:
			session_stats.distance_meters+=player.speed*dt
			if player.off_track>0.15: session_stats.off_track_seconds+=dt
			if player.speed>10.0 and player.drifting>0.5: session_stats.drift_seconds+=dt
			session_stats.top_speed_kmh=maxf(session_stats.top_speed_kmh,player.speed_kmh)
			_record_telemetry(dt)
	if state=="racing" and network_role!="client":
		race_clock+=dt
		update_timing()
		lap_clock=maxf(0.0,(race_clock-(drag_go_at if settings.mode=="drag" else player.lap_start))*1000.0)
		var session_seconds := float(settings.get("sessionSeconds",settings.get("session_seconds",0.0)))
		var qualifying := str(settings.get("sessionKind",settings.get("session_kind","")))=="qualifying"
		if is_engineering_session() and not qualifying and session_seconds>0.0 and race_clock>=session_seconds: finish_session()

func drag_ai_input(car) -> Dictionary:
	if state!="racing" or race_clock-drag_go_at<car.drag_reaction: return PARKED
	car.drag_launched=true
	if car.rpm>=car.drag_shift_point and car.gear<car.powertrain.gears: car.shift_up()
	return {"throttle":1.0,"brake":0.0,"steer":0.0,"handbrake":false,"reverse":false}

func update_timing() -> void:
	if state!="racing": return
	if settings.mode=="drag":
		for car in cars:
			var arc: float=car.surface.s
			var delta: float=arc-car.drag_last_s
			if delta>track.length*0.5: delta-=track.length
			elif delta< -track.length*0.5: delta+=track.length
			car.drag_last_s=arc
			if not car.finished and delta>0.0: car.drag_distance_m+=delta
			car.progress=car.drag_distance_m
			car.started=true
			if not car.finished and car.drag_distance_m>=drag_distance_m:
				car.finished=true
				car.drag_raw_time_ms=maxi(1,int(round((race_clock-drag_go_at)*1000.0)))
				car.drag_penalty_ms=1000 if car.false_start else 0
				car.drag_time_ms=car.drag_raw_time_ms+car.drag_penalty_ms
				car.drag_trap_speed_kmh=car.speed_kmh
				car.finish_time=car.drag_time_ms
	else:
		for car in cars:
			if car.finished: continue
			var arc: float=car.surface.s
			var previous: float=car.last_s
			car.last_s=arc
			if is_engineering_session() and car.off_track>0.15 and car.started: car.lap_invalid=true
			if car.started:
				var expect: int=car.gate_count+1
				if expect<track.gates:
					var gate_index := int(floor(float(expect*track.n)/track.gates))
					if posmod(car.surface.index-gate_index,track.n)<=10: car.gate_count=expect
			if previous>track.length*0.9 and arc<track.length*0.1:
				if not car.started:
					car.started=true
					car.lap=1
					car.lap_start=race_clock
					car.gate_count=0
					car.lap_invalid=false
				else:
					var session_kind := str(settings.get("sessionKind",settings.get("session_kind","")))
					var qualifying := session_kind=="qualifying"
					var missed_gates: bool = car.gate_count<track.gates-1
					if qualifying and missed_gates: car.lap_invalid=true
					if missed_gates and not qualifying:
						car.gate_count=0
					else:
						var lap_ms := maxf(0.0,(race_clock-car.lap_start)*1000.0)
						var valid: bool=not car.lap_invalid
						if qualifying or not missed_gates: car.lap_times.append(lap_ms)
						if valid and (car.best_lap<=0.0 or lap_ms<car.best_lap): car.best_lap=lap_ms
						if valid and (car.valid_best<=0.0 or lap_ms<car.valid_best): car.valid_best=lap_ms
						car.lap_invalid=false
						car.lap_start=race_clock
						car.laps_done+=1
						car.lap=car.laps_done+1
						car.gate_count=0
						lap_completed.emit(car.num-1,lap_ms,valid)
						var attempt_limit := maxi(1,int(settings.get("sessionAttempts",settings.get("session_attempts",settings.get("attempts",2)))))
						var reached_limit: bool=car.laps_done>=attempt_limit if not session_kind.is_empty() else car.laps_done>=laps and not is_engineering_session()
						if reached_limit and not car.finished:
							car.finished=true
							car.finish_time=int(round(race_clock*1000.0))
			car.progress=car.laps_done*track.length+arc-(0.0 if car.started else track.length)
	resort_standings()
	if is_engineering_session():
		var qualifying := str(settings.get("sessionKind",settings.get("session_kind","")))=="qualifying"
		var local_finish: bool = qualifying and network_role.is_empty() and player!=null and player.is_player and player.finished
		if local_finish or cars.all(func(car):return car.finished):
			finish_session()
		return
	if network_role=="host":
		var all_humans_finished := true
		var human_count := 0
		for car in cars:
			if car.is_player or car.remote:
				human_count+=1
				if not finish_ready(car): all_humans_finished=false
		if human_count==0: all_humans_finished=not cars.is_empty() and cars.all(func(car):return car.finished)
		if all_humans_finished: finish_session()
	elif finish_ready(player): finish_session()

func finish_ready(car) -> bool:
	if car==null or not car.finished: return false
	if settings.mode=="drag" and car.false_start:
		for other in cars:
			if other!=car and not other.finished: return (race_clock-drag_go_at)*1000.0>=car.finish_time
	return true

func _standing_before(a,b) -> bool:
	if is_engineering_session():
		if a.valid_best>0.0 and b.valid_best>0.0: return a.valid_best<b.valid_best
		if a.valid_best>0.0: return true
		if b.valid_best>0.0: return false
	if a.finished and b.finished: return a.finish_time<b.finish_time
	if a.finished: return true
	if b.finished: return false
	if a.progress==b.progress: return a.num<b.num
	return a.progress>b.progress

func resort_standings() -> void:
	var ordered := cars.duplicate()
	ordered.sort_custom(_standing_before)
	for i in range(ordered.size()): ordered[i].position=i+1

func _emit_body_contact(car,event:Dictionary)->void:
	# Two dynamic bodies retain opposite local telemetry. Presentation gets
	# one event for the pair, preferably in the player's reference frame.
	if event.b!=0 and car!=player:
		for other in cars:
			if other.nid==event.b and not other.ghost:
				if other==player or other.nid<car.nid:return
				break
	body_contact.emit(event)

func _publish_contacts(car)->void:
	var d=car.dynamics
	d.finish(car)
	for e in d.begins:
		_emit_body_contact(car,e)
		if e.b!=0 and car.remote and network_role=="host":remote_contact.emit(e)
		if car!=player or e.b==0:continue
		var strength:=minf(1.,e.closing_mps/13.)
		player_contact.emit(strength,e.world)
		if player.is_player and strength>.3 and state=="racing" and not player.finished and clock-session_stats.last_collision_clock>.8:
			session_stats.collisions+=1
			session_stats.last_collision_clock=clock
	for e in d.sliding:_emit_body_contact(car,e)
	for e in d.ends:_emit_body_contact(car,e)

func resolve_collisions() -> void:
	if not cars.is_empty() and not cars[0].network_stock:
		if network_role=="client" and host_contacts:
			# Ghosts are in the past. Solving against them as infinitely
			# heavy obstacles applies a second, often opposite, impulse.
			# Replay feedback on the fixed step for service, camera, audio
			# and damage. Only prediction reconciles the velocity change.
			for hit in confirmed_contacts:
				var pos:Vector3=player.pos+player.right*hit.local.x+player.forward*hit.local.z
				player.dynamics.record(player,"car:"+str(hit.b),hit.b,hit.surface,
					Vector2(pos.x,pos.z),player.pos.y+hit.local.y,hit.n,hit.before,hit.after,hit.j)
			confirmed_contacts.clear()
		else:
			Vehicle.Sweeps.group(cars,FIXED_STEP)
		for car in cars:
			if not car.ghost:_publish_contacts(car)
		return
	# Legacy network stock follows its original peer contract.
	var count:=cars.size()
	for i in range(count):
		var a=cars[i]
		for j in range(i+1,count):
			var b=cars[j]
			if a.ghost and b.ghost: continue
			var dx: float=b.pos.x-a.pos.x
			var dz: float=b.pos.z-a.pos.z
			var d2 := dx*dx+dz*dz
			var half_l: float=(a.spec.body.L+b.spec.body.L)*0.42
			var half_w: float=(a.spec.body.W+b.spec.body.W)*0.5+0.12
			if d2>pow(half_l+half_w,2.0) or d2<0.000001: continue
			var distance := sqrt(d2)
			var span_a := Vector2((dx*a.forward.x+dz*a.forward.z)/half_l,(dx*a.right.x+dz*a.right.z)/half_w).length()
			var span_b := Vector2((dx*b.forward.x+dz*b.forward.z)/half_l,(dx*b.right.x+dz*b.right.z)/half_w).length()
			var envelope := minf(span_a,span_b)
			if envelope>1.0: continue
			var nx := dx/distance
			var nz := dz/distance
			var overlap := minf(1.1,distance*(1.0-envelope)/maxf(0.2,envelope))
			var ma: float=a.phys.mass
			var mb: float=b.phys.mass
			var wa := 0.0 if a.ghost else 1.0
			var wb := 0.0 if b.ghost else 1.0
			var push := wa*mb+wb*ma
			a.pos.x-=nx*overlap*wb*mb/push
			a.pos.z-=nz*overlap*wb*mb/push
			b.pos.x+=nx*overlap*wa*ma/push
			b.pos.z+=nz*overlap*wa*ma/push
			var relative_normal: float=(b.vx-a.vx)*nx+(b.vz-a.vz)*nz
			if relative_normal<0.0:
				var impulse := -(1.0+0.28)*relative_normal/push
				a.vx-=nx*impulse*mb*wa
				a.vz-=nz*impulse*mb*wa
				b.vx+=nx*impulse*ma*wb
				b.vz+=nz*impulse*ma*wb
				var strength := minf(1.0,absf(relative_normal)/13.0)
				a.impact=maxf(a.impact,strength)
				b.impact=maxf(b.impact,strength)
				if a==player or b==player:
					if player.service and player.consuming:
						var side := 1.0 if a==player else -1.0
						player.service.contact(strength,side*(nx*player.forward.x+nz*player.forward.z),side*(nx*player.right.x+nz*player.right.z))
					var surface: Vector3 = a.pos.lerp(b.pos, .5)
					player_contact.emit(strength, surface+Vector3.UP*.38)
				if player!=null and player.is_player and (a==player or b==player) and strength>0.3 and state=="racing" and not player.finished and clock-session_stats.last_collision_clock>0.8:
					session_stats.collisions+=1
					session_stats.last_collision_clock=clock

func _record_telemetry(dt: float) -> void:
	thermal_frames.append({"dt":dt,"input":player.thermal_input.duplicate(true)})
	telemetry_clock+=dt
	if telemetry_clock<0.1: return
	telemetry_clock=fmod(telemetry_clock,0.1)
	var sample := {"time":race_clock,"s":player.surface.s,"speed":player.speed_kmh,"rpm":player.rpm,"gear":player.gear,
		"throttle":player.throttle,"brake":player.brake,"steer":player.steer,"slip":absf(player.slip),"yaw":player.omega,
		"offTrack":player.off_track,"thermal":player.thermal.duplicate(true),"thermalInput":player.thermal_input.duplicate(true),"thermal_input":player.thermal_input.duplicate(true),"thermalFrames":thermal_frames.duplicate(true),"soc":player.electric.get("soc",1.0),"packC":player.electric.get("packC",25.0)}
	Telemetry.write_tyre_sample(sample,player)
	telemetry.append(sample)
	thermal_frames.clear()
	if telemetry.size()>12000: telemetry.pop_front()

func snapshot() -> Dictionary:
	var snapshots: Array=[]
	for car in cars: snapshots.append(car.snapshot())
	return {"state":state,"clock":clock,"race_clock":race_clock,"lap_clock":lap_clock,"laps":laps,"lights":lights,"lights_out":lights_out,
		"mode":settings.get("mode","circuit"),"track_id":track.id,"drag_distance_m":drag_distance_m,"cars":snapshots,"player":player.snapshot(),"stats":session_stats.duplicate(true)}

func results() -> Array:
	var ordered := cars.duplicate()
	ordered.sort_custom(_standing_before)
	var output: Array=[]
	for car in ordered:
		var row: Dictionary=car.snapshot()
		row.race_time_ms=int(round(race_clock*1000.0))
		row.carId=car.spec.get("id","")
		row.trackId=track.id
		row.bestLapMs=car.best_lap
		row.lapsDone=car.laps_done
		row.finishTimeMs=car.finish_time
		row.timeMs=car.finish_time
		row.dragTimeMs=car.drag_time_ms
		row.dragTrapSpeedKmh=car.drag_trap_speed_kmh
		row.falseStart=car.false_start
		output.append(row)
	return output

func car_by_nid(id_value: int):
	for car in cars:
		if car.nid==id_value: return car
	return null
