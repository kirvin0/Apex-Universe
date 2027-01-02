extends SceneTree
## Byte boundaries, provisional late joins and impact validation. No socket,
## user profile or authority-side objects required.
const Codec=preload("res://scripts/roam/civil_codec.gd")
const Sync=preload("res://scripts/roam/civil_net.gd")
const Driver=preload("res://scripts/roam/civil_driver.gd")
var checks:=0
var failures:=0

class Clock:
	var ms:=0
	func at(_time:int):return ms

class Link:
	var socket
	var server_time:=Clock.new()
	var sent:Dictionary={}
	func send(packet:Dictionary):
		sent=packet
		return true

func _motion():
	# Host renders at 120 Hz. Far cars refresh their route every ninth
	# physics step and share the same packet timestamp as the near car.
	var link:=Link.new()
	var net:={"role":"client","link":link,"sources":{1:1},"now":0.}
	var sender:=Sync.new()
	var receiver:=Sync.new()
	var car:=Driver.make(1012,1,77,0,0.)
	car.speed=24.
	car.dir=Vector2.RIGHT
	car.vel=car.dir*car.speed
	var far:=car.duplicate()
	far.id+=1
	var host:={"fleet":[car,far],"peers":[],"density":2,"seed":3,"time":0.,"next_id":1100,
		"roads":{"routes":[{"length":1000.}]}}
	var guest:={"fleet":[]}
	var worst:=[0.,0.]
	var previous:=[0.,0.]
	for i in 480:
		net.now=i/120.
		link.server_time.ms=roundi(net.now*1000.)
		host.time=(i/2)/60.
		car.age=host.time
		car.update=car.age
		car.s=car.speed*car.update
		car.pos=Vector3(car.s,0,0)
		far.age=host.time
		far.update=(i/18)*.15
		far.s=far.speed*far.update
		far.pos=Vector3(far.s,0,-300.)
		sender._send(net,host,{"pos":Vector3.ZERO})
		if not link.sent.is_empty():
			receiver.receive(net,link.sent,0)
			link.sent={}
		receiver._present(net,guest,1./120.)
		for j in 2:
			var x:float=guest.fleet[j].pos.x
			if i>36:worst[j]=maxf(worst[j],absf(x-previous[j]-.2))
			previous[j]=x
	print("Client 120 Hz, max stride error m, near / distant ",worst)
	check(worst[0]<.05 and worst[1]<.05,"Near and distant cars coast on a single clock")
	check(absf(far.pos.x-far.s)<.001 and far.update<far.age,"Sending leaves physics rows unchanged")

func check(result:bool,label:String):
	checks+=1
	if not result:
		failures+=1
		push_error(label)

func _initialize():
	_motion()
	var car:=Driver.make(1041,6,1819916,0,391.72)
	car.pos=Vector3(-612.451,301.73,1234.56)
	car.dir=Vector2.from_angle(2.42)
	car.speed=17.33
	car.lamps=11
	car.damage=.21
	car.age=685.52
	car.target=1
	car.phase=.38
	car.lateral=.31
	car.kick=Vector2(-2.51,.82)
	car.spin=-.34
	car.omega=.81
	var lengths:=PackedFloat64Array([500.,900.])
	var frame:=Codec.encode([car],true)
	var first:=Codec.decode(frame,true,{},1.,lengths)
	check(first.has("cars"),"Valid key")
	if first.is_empty():
		quit(1)
		return
	var c:Dictionary=first.cars[car.id]
	for key in ["id","kind","seed","lane","target","lamps","route"]:
		check(c[key]==car[key],"Stable "+key)
	check(c.pos.distance_to(car.pos)<.022 and c.dir.distance_to(car.dir)<.0001,"Road pose")
	check(c.kick.distance_to(car.kick)<.011 and absf(c.omega-car.omega)<.001,"Impact continuation")
	check(absf(c.phase-car.phase)<.001 and absf(c.lateral-car.lateral)<.004,"Manoeuvre")
	for bad in [{"id":0},{"id":1},{"id":2000},{"kind":8},{"seed":0},{"seed":-1},{"route":-1},
		{"route":64},{"route":2},{"s":-.5},{"s":501.},{"phase":4.},{"pos":Vector3(2500.,0.,0.)},
		{"speed":269.},{"width":.04},{"length":31.},{"height":-.3},{"kick":Vector2(50.,0.)},
		{"omega":4.},{"lamps":127},{"target":2}]:
		var broken:=car.duplicate()
		broken.merge(bad,true)
		check(Codec.decode(Codec.encode([broken],true),true,{},1.,lengths).is_empty(),"Reject "+str(bad))
	var bytes:=Marshalls.base64_to_raw(frame)
	for size in [1,Codec.MOTION-1,Codec.MOTION,Codec.MOTION+Codec.STATIC-1,bytes.size()-1]:
		check(Codec.decode(Marshalls.raw_to_base64(bytes.slice(0,size)),true,{},1.,lengths).is_empty(),"Truncated "+str(size))
	check(Codec.decode("A".repeat(16000),true,{},1.).is_empty(),"Payload limit")
	bytes.encode_u16(0,0xffff)
	check(Codec.decode(Marshalls.raw_to_base64(bytes),true,{},1.).is_empty(),"Decompression limit")
	check(Codec.decode(Codec.encode([car,car],true),true,{},1.).is_empty(),"Duplicate ID")
	var fleet:=[]
	for i in Codec.LIMIT:
		var row:=car.duplicate()
		row.id=1001+i
		row.seed+=i
		fleet.append(row)
	var large:=Codec.encode(fleet,true)
	check(Codec.decode(large,true,{},2.,lengths).cars.size()==Codec.LIMIT,"Full compressed fleet")
	var delta:=Codec.encode([car],false)
	check(Codec.decode(delta,false,{},2.).is_empty(),"No orphan updates")
	check(Codec.decode(delta,false,first.cars,2.).cars[car.id].seed==car.seed,"Delta preserves identity")
	var net:={"role":"client","link":{"welcome":{},"id":2},"_sequence":137,"now":3.}
	var packet:={"k":Sync.CHANNEL,"mode":3,"seed":75,"next":1101,"utc":1800000000000,"ms":1000,
		"full":true,"key":1,"seq":1,"data":frame}
	var sync:=Sync.new()
	sync.receive(net,packet,4)
	check(sync.latest.is_empty(),"Only leader may publish")
	for bad in [{"mode":-1},{"seed":0},{"seed":2147483648},{"next":2},{"next":1041.5},{"ms":-1},{"key":0},{"seq":1.5}]:
		var broken:=packet.duplicate()
		broken.merge(bad,true)
		sync.receive(net,broken,0)
		check(sync.latest.is_empty(),"Reject envelope "+str(bad))
	sync.receive(net,packet,0)
	check(sync.latest.fleet.size()==1,"Provisional join")
	var traffic:={"roads":{"routes":[{"length":300.}]},"authoritative":true}
	sync.seed_guest(traffic)
	check(sync.latest.is_empty() and not traffic.authoritative,"Reject provisional station beyond installed path")
	var hit:={"k":Sync.CONTACT,"c":"aurora","placement":1,"uid":2,"q":130,"ticket":1,
		"other":1041,"offset":45,"v":[0,2000,0,-1000,0,9000,0,2300,0,-7350000]}
	check(Sync.valid_hit(hit),"Valid provisional contact")
	for bad in [{"c":"unknown"},{"placement":-1},{"offset":551},{"v":[0,0,0,0,0,0,0,0,0,0]},
		{"v":[0,0,0,-1000,0,0,0,0,0,9999]},{"v":[0,0,0,1000,0,0,0,0,61000000,61000000]},{"other":2}]:
		var broken:=hit.duplicate()
		broken.merge(bad,true)
		check(not Sync.valid_hit(broken),"Reject provisional contact "+str(bad))
	for bad in [{"q":101},{"uid":1},{"q":138},{"ticket":0}]:
		var broken:=hit.duplicate()
		broken.merge(bad,true)
		sync.receive(net,broken,0)
	check(sync._contacts.is_empty(),"Reject stale or misdirected impulse")
	sync.receive(net,hit,0)
	sync.receive(net,hit,0)
	hit.ticket=2
	sync.receive(net,hit,0)
	check(sync._contacts.size()==1,"No duplicate impulse after correction")
	print("CIVIL CODEC ",checks," checks, ",failures," failures")
	quit(int(failures>0))
