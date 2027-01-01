extends "res://scripts/driving/native_race.gd"
## A continuous drive, no grid, standings, finish conditions or lap counters.
## Share the race's fixed clock and queued control pulses (including at >60 Hz).
const RoadCar = preload("res://scripts/roam/valley_vehicle.gd")
const Valley = preload("res://scripts/roam/world.gd")
const Journey=preload("res://scripts/roam/journey.gd")
var journey:Journey
var civil
var civil_event:=false
var origin:=Vector3.ZERO
var last_safe:=Vector3.ZERO
var distance_m:=0.0
var session_metres:=0.0
var resets:=0
var collisions:=0
var deposits:Dictionary={}
var last_impact:=-1.0
var bays:=preload("res://scripts/roam/work_bays.gd").new()


func start_profile(world:Valley,store,career,id:String,where:Vector3,options:Dictionary={}) -> bool:
	if not is_same(career.profile,store.data):return false
	var tuned:=Journey.prepare(career,id)
	if tuned.is_empty():return false
	journey=Journey.new(store,career,world)
	open(world,tuned,where,options)
	return true

func request_job(id:String,pro:=false)->bool:
	return journey!=null and journey.request(player,id,pro)

func save_drive()->bool:
	return journey==null or journey.settle(player)

func swap(id:String) -> bool:
	if journey==null or not save_drive():return false
	var tuned:=Journey.prepare(journey.career,id)
	if tuned.is_empty():return false
	journey.cancel()
	journey.relocate()
	# Use the nearest verified space to avoid materialising a longer car
	# inside a wall or in an empty tank with its driven wheels submerged.
	change_vehicle(tuned,track.recovery(Vector2(player.pos.x,player.pos.z)))
	return true

func tow_to_fuel()->bool:
	if not journey or journey.energy.left>Journey.Energy.EMPTY:return false
	var id:=Journey.Stops.nearest(Vector2(player.pos.x,player.pos.z))
	if not travel(Journey.Stops.bay(id)):return false
	player.engine_running=false
	return true

func travel(site:Vector3)->bool:
	if not save_drive():return false
	if journey:
		journey.cancel()
		journey.relocate()
	origin=site
	resets+=1
	place(origin)
	return true

func open(world: Valley, car: Dictionary, start: Vector3, options: Dictionary={}) -> void:
	track=world
	bays.install(world,journey)
	settings=options.duplicate(true)
	settings.mode="roam"
	if journey:journey.tour.difficulty=settings.get("difficulty","normal")
	session_stats={"last_collision_clock":-10.,"collisions":0}
	laps=0
	lights_out=true
	clock=world.seconds
	race_clock=0.
	origin=start
	last_safe=start
	change_vehicle(car,start)
	_set_state("racing")

func change_vehicle(car: Dictionary, start: Vector3) -> void:
	player=RoadCar.new(car,track)
	if deposits.has(car.id):player.film=deposits[car.id]
	elif journey:
		player.film.restore(journey.records.coats.get(car.id,""))
		deposits[car.id]=player.film
	else:deposits[car.id]=player.film
	player.is_player=true
	player.num=1
	player.manual=not player.powertrain.electric and settings.get("transmission","auto")=="manual"
	player.enable_driver_panel()
	cars=[player]
	place(start)
	if journey:
		journey.mount(player)
		journey.tour.match_car(journey.career.catalog,player.spec)

func place(where: Vector3) -> void:
	if civil:where=civil.safe_start(track,where)
	bays.reset()
	player.place_at(where.x,where.z,where.y)
	# Reject a stale destination inside static scenery before its first
	# impulse. Remote interpolated poses never pass through this method.
	if player.dynamics.solids:
		var p:=Vector2(where.x,where.z)
		if player.overlap_depth(p,Vector2(-sin(where.y),cos(where.y)))>.001:
			var safe:Vector3=track.vacant_near(p,where.y) if track.has_method("vacant_near") else track.recovery(p)
			player.place_at(safe.x,safe.z,safe.y)
	pending_pulses.clear()

func respawn(_car=null) -> void:
	if not save_drive():return
	var destination:Vector3=track.recovery(Vector2(player.pos.x,player.pos.z))
	if journey:journey.recover(player,destination)
	resets+=1
	place(destination)

func restart() -> void:
	if not save_drive():return
	if journey:
		journey.cancel()
		journey.relocate()
	resets+=1
	place(origin)
	race_clock=0.0
	distance_m=0.0
	resume()

func _fixed_step(dt: float, controls: Dictionary) -> void:
	if state!="racing" or (journey and journey.overdue) or track.ruts.blocked():return
	clock+=dt
	track.seconds=clock
	race_clock+=dt
	if pending_pulses.get("reset",false):respawn()
	_apply_driver_actions()
	pending_pulses.clear()
	if journey and journey.overdue:return
	if civil:
		var timed:=civil_event or bays.lane.state!=""
		if journey:
			timed=timed or journey.jobs.id!="" or journey.tour.id!=""
		civil.step(player,dt,timed)
	player.step(dt,journey.tour.control(controls,dt) if journey else controls)
	if journey:journey.tick(player,dt)
	_publish_contacts(player)
	if not bays.stops.is_empty():bays.tick(self,dt)
	distance_m+=player.speed*dt
	session_metres+=player.speed*dt
	if player.wall_impact>.25 and clock-last_impact>.25:
		collisions+=1
		last_impact=clock
		player_contact.emit(player.wall_impact,player.wall_contact)
