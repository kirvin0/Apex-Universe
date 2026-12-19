extends SceneTree
# Headless runs of the game's race clock and actual catalog/AI, without
# the frontend, account, network or graphics. Input boundaries align at 30 Hz.
const Rig=preload("res://tests/physics_06a/rig.gd")
const Codec=preload("res://scripts/network/native_net_codec.gd")
var lab:=Rig.new()
var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))

func _initialize():
	call_deferred("run")

func laps(hz:int) -> Dictionary:
	var r=Rig.Race.create(lab.fleet.aurora,data.tracks[0],{"mode":"practice","skip_countdown":true,"seed":721})
	var c=r.player
	var hot:=0.
	var envelope:=0.
	for i in 6*hz:
		var f:=floori(30.*i/hz)
		r.step(1./hz,{"throttle":.90 if f<95 else .4,"handbrake":f>=101 and f<107,
			"steer":0. if f<88 else .3 if f<108 else -.28 if f<124 else 0.})
		hot=maxf(hot,c.wheel_tyre_temp[2])
		envelope=maxf(envelope,absf(c.slip))
	var out:={"xyz":[c.pos.x,c.pos.y,c.pos.z],"speed":c.speed,"yaw":c.yaw,"temp":c.wheel_tyre_temp[2],"seconds":r.race_clock,
		"peak_c":hot,"peak_slip":envelope,"rear_wear":c.wheel_tyre_wear[2]}
	r.pause()
	var fixed:Vector3=c.pos
	r.step(.1,{"throttle":1.})
	lab.expect(c.pos==fixed,"pause")
	r.resume()
	r.respawn()
	lab.expect(c.lap_invalid and c.is_finite_state() and c.speed<=12.001,"track return")
	if not lab.baseline:lab.expect(c.dynamics.tick==0 and c.dynamics.begins.is_empty(),"return clears pending hits")
	return out

func field():
	var r=Rig.Race.create(lab.fleet.aurora,data.tracks[0],{"mode":"circuit","opponents":7,"opponent_specs":data.cars.slice(1,8),
		"skip_countdown":true,"difficulty":"insane","seed":721})
	var starts:=[]
	var counts:={}
	if not lab.baseline:
		r.body_contact.connect(func(e):
			if e.phase=="begin":starts.append([e.tick,e.a,e.b,e.side,e.closing_mps]))
	var peak:=0.
	var invalid:=0
	var motion:={}
	var finite:=true
	var yaw:=0.
	for c in r.cars:
		motion[c.nid]=0.
		counts[c.nid]=0
	for i in (120 if lab.quick else 600):
		r.step(Rig.DT,{"throttle":1. if i<250 else 0.,"brake":1. if i>=250 else 0.})
		for c in r.cars:
			finite=finite and c.is_finite_state()
			motion[c.nid]+=c.speed*Rig.DT
			if not Codec.valid_contact(Codec.encode_contact(c)):invalid+=1
			peak=maxf(peak,c.speed_kmh)
			yaw=maxf(yaw,absf(c.omega))
			if not lab.baseline:counts[c.nid]=c.dynamics.tick
	lab.rows.grid={"travel_m":motion,"max_kmh":peak,"max_yaw":yaw,"events":starts,"wire_reject":invalid,"ticks":counts}
	lab.expect(finite and r.cars.size()==8 and motion.values().min()>2.,"eight launch")
	if not lab.baseline:lab.expect(invalid==0,"native contact range")

func run():
	var sixty:=laps(60)
	lab.rows["60"]=sixty
	for hz in [30,120]:
		var value:=laps(hz)
		lab.rows[str(hz)]=value
		lab.expect(value.xyz==sixty.xyz and value.yaw==sixty.yaw and value.temp==sixty.temp and value.rear_wear==sixty.rear_wear,"same fixed steps at "+str(hz))
	field()
	lab.finish(self)
