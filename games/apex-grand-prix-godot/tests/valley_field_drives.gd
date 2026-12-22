extends SceneTree
# Drive the sites through ordinary commands. No position, velocity, gate,
# wallet or result changes. A separate test exercises the judge in isolation.
const World=preload("res://scripts/roam/blackstone.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const Pilot=preload("res://scripts/roam/line_driver.gd")
const Profile=preload("res://scripts/domain/native_profile.gd")
const Career=preload("res://scripts/domain/native_career.gd")
var w=World.new()
var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
var profile=Profile.new(catalog)
var sim=Drive.new()
var pilot
var tour
var errors:=0
var pulses:=0
var frames:=0
var last_pulse:=-500

func _initialize():
	profile.path="user://drives-%d.json"%Time.get_ticks_usec()
	if not w.open(false):quit(1);return
	var car_id:="aurora"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--car="):car_id=a.get_slice("=",1)
	if car_id!="aurora":
		# QA garage only, ownership explicitly provided, no purchase or reward.
		profile.data.ownedCars.append(car_id)
	if not sim.start_profile(w,profile,Career.new(catalog,profile.data),car_id,w.spawn("works")):quit(1);return
	tour=sim.journey.tour
	tour.enabled=true
	var jobs=["shunt","hoist"]
	for a in OS.get_cmdline_user_args():
		if a=="--all":jobs=tour.book.FIELD.duplicate()
		if a.begins_with("--runs="):jobs=Array(a.get_slice("=",1).split(","))
	for k in jobs:
		drive(k,false)
		if k=="hoist" and OS.get_cmdline_user_args().has("--mastery"):drive(k,true)
	print("LANE DRIVES ",car_id," errors ",errors)
	quit(1 if errors else 0)

func commands(car)->Dictionary:
	var action:Dictionary=pilot.controls(car)
	var g:Dictionary=tour.gates[tour.current]
	var dist:float=tour.pos(car).distance_to(g.at)
	var v:float=car.speed
	if tour.id in ["switchback","release"] and tour.current>0:
		var s:Dictionary=tour._state
		var dist_along:float=pilot.along
		if tour.id=="release" and tour.current==1 and s.style<.62 and v>12. and frames-last_pulse>132 and dist_along<178.:
			last_pulse=frames
			pulses+=1
		elif tour.id=="switchback" and s.hits==0 and v>12. and frames-last_pulse>154 and dist_along<422.:
			last_pulse=frames
			pulses+=1
		if frames-last_pulse<34:
			action.throttle=.84
			action.steer=.64 if pulses%2==0 else -.64
			action.handbrake=true
			action.brake=0.
		frames+=1
	if tour.id=="lift" and tour.current>0 and v>7.:
		action.throttle=0.
		if v<15.:action.brake=0.
	if tour.id=="ranger":
		var target:=6. if tour.current<2 else 11.
		action.throttle=clampf(.20+(target-v)*.4,0.,.84)
		action.brake=clampf((v-target-.23)*.5,0.,1.)
	if tour.id=="draft":
		var ahead:float=tour.pilot.along+20.-pilot.along
		if tour.current<2 and tour._state.form<2.1:
			var target:float=tour.peer.speed+clampf((ahead-16.)*.38,-3.,6.)
			action.throttle=clampf(.19+(target-v)*.27,0.,1.)
			action.brake=clampf((v-target-.35)*.27,0.,1.)
		else:
			pilot.lane_offset=-4.5
	if tour.id=="radar":
		var goal:=float(tour.book.Runs.radar(tour.current,false))/3.6
		action.throttle=clampf(.17+(goal-v)*.38,0.,1.)
		action.brake=clampf((v-goal-1.)*.36,0.,1.)
	if tour.id=="runup":
		pilot.lane_offset=12. if tour.current==3 else 0.
		action.throttle=1. if tour.current<3 else 0.
		action.brake=1. if tour.current==3 and v>15. else 0.
	if tour.id=="shunt" and tour.current>=2:
		if tour.current==2 or dist>2.65:
			return preload("res://tests/valley_manoeuvres.gd").back_into_bay(car)
		return {"handbrake":true}
	# Approach the return bay on both driven axles without carrying the
	# head of steam from the long ramp into the final hairpin.
	var decel:=4.0 if tour.id=="hoist" and tour.current==tour.gates.size()-1 else 7.
	if g.stop and dist<g.r+16. and car.speed*car.speed>maxf(.0,dist-1.6)*decel:
		action.throttle=0.
		action.brake=.72
	if g.stop and dist<g.r*.73:return {"brake":.43 if tour.id=="hoist" else 1.,"handbrake":true}
	return action

func drive(id:String,alt:bool):
	tour.clear()
	if not tour.enter(sim,id,alt):push_error("Cannot drive "+id);errors+=1;return
	var pace:float={"shunt":7.,"piles":7.,"channel":7.,"crossdock":8.,"climb":15.,"runup":35.,"cruise":13.,"lift":18.,"radar":24.,"draft":38.,"apexes":14.}.get(id,11.)
	frames=0
	pulses=0
	last_pulse=-500
	if id in ["release","switchback"]:pace=18.
	pilot=Pilot.new().lay(tour.course.line,pace,3.4)
	if id=="weave":
		var path:=PackedVector2Array([tour.course.line[0]])
		for g in tour.gates:path.append(g.at)
		path.append(tour.course.line[-1])
		pilot.lay(tour.book.dense(path),25.,5.)
	if id=="buoys":
		var path:PackedVector2Array=tour.course.line.slice(0,59)
		var heading:=path[57].direction_to(path[58])
		var centre:=path[-1]-heading.orthogonal()*11.
		for j in range(1,13):
			path.append(centre+heading.orthogonal().rotated(PI*j/12.)*11.)
		path.append(path[54]-heading.orthogonal()*16.)
		path.append(path[51]-heading.orthogonal()*6.)
		for j in range(49,-1,-1):path.append(tour.course.line[j])
		pilot.lay(path,13.,3.2)
	if id in ["apexes","dispatch"]:
		var path:PackedVector2Array=tour.course.line.duplicate()
		for gate in tour.gates:
			var j:int=gate.station
			var off:Vector2=gate.at-path[j]
			for k in range(-3,4):
				if j+k<path.size():path[j+k]+=off*(1.-absf(float(k))*.25)
		pilot.lay(path,pace,3.4)
	var last:=0
	var change:=0
	for i in 9000:
		var hits:int=tour.bumps
		var command:=commands(sim.player)
		sim.step(1./60.,command)
		if tour.current==0 and sim.player.parking and not command.get("handbrake",false):
			push_error("Grid hold latched the driver's handbrake")
			errors+=1
			break
		if tour.bumps>hits:print("IMPACT ",id," ",sim.player.pos)
		if tour.id=="":break
		if tour.current>last:
			last=tour.current
			change=i
			print("GATE ",id," ",last," ",sim.player.pos," ",sim.player.forward_speed)
		if i-change>2240:break
	print("SLIDE ",tour._state.hits," ",tour._state.style," ",tour._state.side," input ",pulses)
	print("DRIVE ",id," ",alt," ",tour.current," ",tour.result," pos ",sim.player.pos," speed ",sim.player.forward_speed," hits ",tour.bumps)
	if not tour.result.get("won",false) or not sim.save_drive():errors+=1
