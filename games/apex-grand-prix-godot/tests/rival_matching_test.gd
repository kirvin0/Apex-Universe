extends SceneTree

const Race = preload("res://scripts/driving/native_race.gd")
const Field = preload("res://scripts/driving/rival_field.gd")
const Career = preload("res://scripts/domain/native_career.gd")
const Tune = preload("res://scripts/domain/native_tuning.gd")

var checked := 0
var failures := 0
var catalog: Dictionary
var fleet := {}
var tracks := {}

func check(test: bool, label: String) -> void:
	checked+=1
	if not test:
		failures+=1
		push_error(label)

func _initialize() -> void:
	catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var before := JSON.stringify(catalog.cars)
	for car in catalog.cars: fleet[car.id]=car
	for track in catalog.tracks: tracks[track.id]=track
	for car in catalog.cars:
		_free_race(car)
		_free_race(_upgrade(car))
	check(before==JSON.stringify(catalog.cars),"A selection must never modify the catalog")
	_calendar()
	_traffic()
	print("RIVAL MATCHING: ",checked," checks, ",failures," failures")
	quit(1 if failures else 0)

func _upgrade(factory: Dictionary) -> Dictionary:
	var setup := Tune.factory_setup(factory)
	for k in setup.installed:setup.installed[k]=3
	for k in setup.components:
		if not factory.powertrain.electric or k not in ["induction","clutch"]:setup.components[k]=2
	var tuned := Tune.tuned_car(factory,setup.installed)
	tuned.setup=setup
	tuned.powertrain=Tune.drivetrain(tuned,setup)
	return tuned

func _free_race(player: Dictionary) -> void:
	var ref := Field._inspect(player,{},catalog.regulations)
	for road in catalog.tracks:
		var cars := Field.roster(catalog,player,road)
		var ids := cars.map(func(c):return c.id)
		check(ids.has(player.id),"%s needs an equal car at %s"%[player.id,road.id])
		if player.id=="pinnacle" or player.id=="apex-gt":
			check(not ids.has("aurora") and not ids.has("kerbside") and not ids.has("veloce"),"Hypercar drew a club entry")
		for c in cars:
			var entry := Field._inspect(c,{},catalog.regulations)
			check(entry.ok and absi(ref.rating-entry.rating)<=72,"Outside the technical window: "+c.id)
			if ref.classId in ["S","X"]:check(entry.classId in ["S","X"],"Top classes have a floor")
			check(c.phys==Tune.tuned_car(fleet[c.id],c.setup.installed).phys,"Non-catalog vehicle physics")
			check(c.powertrain==Tune.drivetrain(c,c.setup),"Unobtainable gearbox or engine")
			check(c.setup.installed==player.setup.installed,"Unequal package budget")
	if not player.has("stockPhys"):
		var stock := Field.roster(catalog,player,catalog.tracks[0],{},true)
		check(not stock.is_empty() and stock.all(func(c):return c==fleet[c.id]),"Online AI must use catalog hardware")

func _calendar() -> void:
	var stages := Career.career_events(catalog)
	for stage in stages:
		check(Career.event_difficulty(stage,"insane")==stage.difficulty and Career.event_difficulty(stage,"easy")==stage.difficulty,stage.id+" must use its league")
		var eligible := {}
		for c in fleet.values():
			if Field._inspect(c,stage,catalog.regulations).ok:
				eligible=c
				break
		check(not eligible.is_empty(),"No stock entrant for "+stage.id)
		if eligible.is_empty():continue
		var grid := Field.roster(catalog,eligible,tracks[stage.trackId],stage)
		check(not grid.is_empty(),stage.id+" empty grid")
		for c in grid:
			if stage.has("rivalCar"):
				check(c.id==stage.rivalCar,stage.id+" scripted rival")
			else:
				check(Field._inspect(c,stage,catalog.regulations).ok,stage.id+" illegal rival")
			if stage.has("monocupCar"):check(c.id==stage.monocupCar,"Mixed one-make field")
	var player: Dictionary=fleet.pinnacle
	var roster := Field.roster(catalog,player,catalog.tracks[0])
	var cup=Race.create(player,catalog.tracks[0],{"opponents":7,"pilot_paint":4})
	var paints: Array=[4]
	for c in cup.cars.slice(1):
		check(not paints.has(c.paint_index),"Duplicate livery in a one-make field")
		paints.append(c.paint_index)
	var seen: Array=[]
	var last := 0.
	for league in ["rookie","bronze","silver","gold","apex-elite"]:
		var stage: Dictionary=stages.filter(func(s):return s.leagueId==league)[0]
		var race=Race.create(player,catalog.tracks[0],{"opponents":2,"difficulty":"insane","event":stage,"opponent_specs":roster})
		var ai=race.ai[0]
		check(ai.tier==stage.difficulty and ai.corner*ai.pace_commitment>last,league+" did not raise driving skill")
		last=ai.corner*ai.pace_commitment
		var models=race.cars.map(func(c):return c.spec.id)
		if seen.is_empty():seen=models
		check(models==seen and race.cars[1].phys==roster[0].phys,"Difficulty modified the car")
		race.restart()
		check(models==race.cars.map(func(c):return c.spec.id),"Restart changed the field")

func _place(race,car,station: float,offset: float,speed: float) -> void:
	var p: Dictionary=race.track.at(station)
	car.place_at(p.x+p.rx*offset,p.z+p.rz*offset,race.track.tangent_to_yaw(p.tx,p.tz))
	car.vx=p.tx*speed
	car.vz=p.tz*speed
	car.started=true
	car.refresh_frames()

func _traffic() -> void:
	var race=Race.create(fleet.tempest,tracks["port-aurora"],{"opponents":3,"difficulty":"insane","skip_countdown":true})
	var me=race.cars[1]
	var ai=me.driver
	_place(race,me,250.,0.,34.)
	_place(race,race.player,265.,0.,28.)
	_place(race,race.cars[2],242.,-3.5,44.)
	_place(race,race.cars[3],240.,3.5,45.)
	ai.pass_plan(.016,ai.read_traffic(race.cars),34.)
	check(ai.pass_side==0.,"Dived into a closing gap")
	_place(race,race.cars[3],135.,3.5,45.)
	ai.pass_plan(.016,ai.read_traffic(race.cars),34.)
	check(ai.pass_side==1.,"Failed to see an open lane beside faster traffic")
	_place(race,race.player,251.,-3.2,32.)
	ai.pass_plan(.016,ai.read_traffic(race.cars),34.)
	check(ai.pass_side==1. and ai.lane_min> -1.,"Cut back across a car before clearing it")
	_place(race,race.player,226.,0.,27.)
	ai.pass_plan(.016,ai.read_traffic(race.cars),34.)
	check(ai.pass_side==0.,"Overtake stayed active after the pass")
	_place(race,me,race.track.length-7.,0.,25.)
	_place(race,race.player,6.,0.,22.)
	check(ai.read_traffic(race.cars).blocker==race.player,"Missed a slower car beyond the finish seam")
	_place(race,me,2450.,3.4,39.)
	_place(race,race.player,2515.,3.4,0.)
	ai.pass_plan(.016,ai.read_traffic(race.cars),39.)
	check(ai.pass_side==-1.,"Tried to squeeze between a stationary car and the track edge")
	_place(race,me,2450.,0.,39.)
	ai._end_attack()
	var before: float=ai._learn_section(me,39.)
	me.off_track=.3
	ai._learn_section(me,39.)
	me.off_track=0.
	check(ai._learn_section(me,39.)<before,"Driver failed to remember a missed corner")
	me.finished=true
	me.finish_time=60421
	me.laps_done=2
	me.last_s=race.track.length-1.
	me.gate_count=race.track.gates-1
	_place(race,me,5.,0.,18.)
	me.last_s=race.track.length-1.
	race.update_timing()
	check(me.finish_time==60421 and me.laps_done==2 and me.lap_times.is_empty(),"In-lap mutated the result")
