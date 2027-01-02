extends RefCounted
## The room leader alone drives NPCs. Clients interpolate immutable samples
## and keep a separate checkpoint ready for the relay's existing election.
const Codec=preload("res://scripts/roam/civil_codec.gd")
const Hull=preload("res://scripts/driving/physics/shell.gd")
const CHANNEL:="valley-civil"
const CONTACT:="valley-civil-hit"
const INFO:="valley-civil-car"
const PERIOD:=1./15.
var latest:Dictionary={}
var _cars:Dictionary={}
var _previous:Dictionary={}
var _visible:Dictionary={}
var _pilots:Dictionary={}
var _details:Dictionary={}
var _contacts:Array=[]
var _promoted:=false
var _seq:=0
var _key:=0
var _ticket:=0
var _last_hit:=0
var _stamp:=0
var _due:=0.
var _next_full:=0.
var _distant:=0.
var _info_due:=0.
var _prior_info:=[]
var _population:Dictionary={}
var _last_density:=-1
var _jitter:=.0
var _sample_at:=-1.
var _last_arrival:=-1.
var _lengths:=PackedFloat64Array()
var _recent:Dictionary={}

func _bind(traffic):
	if not _lengths.is_empty():return
	for route in traffic.roads.routes:_lengths.append(route.length)
	# A roster can arrive before world loading. Check provisional rows
	# against the actual installed map before placing or adopting a car.
	for c in _cars.values():
		if c.route>=_lengths.size() or c.s>_lengths[c.route]+.01:
			_cars.clear()
			_previous.clear()
			_visible.clear()
			latest={}
			_key=0
			_last_arrival=-1.
			break

func seed_guest(traffic):
	# Initial placement can run before the first presentation frame.
	traffic.authoritative=false
	_bind(traffic)
	if latest.is_empty():return
	traffic.fleet=latest.fleet.duplicate()
	traffic.density=latest.density
	traffic.time=latest.time

func change_leader(promoted:bool):
	_promoted=promoted
	_seq=0
	_key=0
	_next_full=0.
	_due=0.
	_ticket=0
	_last_hit=0
	_info_due=0.
	_prior_info.clear()
	_pilots.clear()
	_details.clear()
	_contacts.clear()
	_last_arrival=-1.
	_jitter=0.
	_sample_at=-1.

static func _integer(value,lo:int,hi:int=2147483647)->bool:
	return (value is int or value is float) and is_finite(value) and value>=lo and value<=hi and floorf(value)==value

static func _now(net)->int:
	return net.link.server_time.at(Time.get_ticks_msec())

static func valid_hit(data:Dictionary)->bool:
	if not _integer(data.get("other"),1001,1999) or not _integer(data.get("offset"),0,550):return false
	if not _integer(data.get("placement"),0) or not data.get("c") is String or not Hull.HULLS.has(data.c):return false
	var v=data.get("v")
	if not v is Array or v.size()!=10:return false
	for n in v:
		if not _integer(n,-62000000,62000000):return false
	var normal:=Vector2(v[2],v[3])
	var impulse:=Vector2(v[8],v[9])
	return (Vector2(v[0],v[1]).length()<=3500. and absf(normal.length()-1000.)<=5.
		and Vector2(v[4],v[5]).length()<=350000. and Vector2(v[6],v[7]).length()<=350000.
		and normal.dot(impulse)>=0. and impulse.length()<=62000000.)

func receive(net,data:Dictionary,source:int):
	if net.role=="host":
		# Older relays have no body metadata alongside their player poses.
		# Only accept the guest's own mass, yaw rate and personal-event flag.
		if data.k!=INFO or net.link.welcome.get("civil")==1 or not net.sources.has(source):return
		if not _integer(data.get("kg"),650,2200) or not _integer(data.get("w"),-9000,9000):return
		_details[source]=[int(data.kg),0,int(data.w),1,int(data.get("trial")==true)]
		return
	if source!=0:return
	if data.k==CONTACT:
		if net.link.welcome.get("civil")==1 or _contacts.size()>=8:return
		if data.get("uid")!=net.link.id or not _integer(data.get("ticket"),_last_hit+1):return
		if not _integer(data.get("q"),maxi(1,net._sequence-10),net._sequence):return
		if not valid_hit(data) or net.now<_recent.get(int(data.other),0.):return
		_recent[int(data.other)]=net.now+.36
		_last_hit=int(data.ticket)
		_contacts.append(data)
		return
	if data.k!=CHANNEL or not data.get("full") is bool:return
	if not _integer(data.get("seq"),_seq+1) or not _integer(data.get("key"),1,int(data.seq)):return
	if data.full and data.key!=data.seq or not data.full and data.key!=_key:return
	if not _integer(data.get("mode"),0,3) or not _integer(data.get("seed"),1):return
	if not _integer(data.get("next"),1001,1999) or not _integer(data.get("ms"),0):return
	if not _integer(data.get("utc"),0,4102444800000):return
	var stamp:=int(data.ms)*.001
	if _key and stamp<latest.time:return
	var decoded:=Codec.decode(data.get("data"),data.full,_cars,stamp,_lengths)
	if decoded.is_empty():return
	var incoming:Dictionary=decoded.cars
	if data.mode==0 and not incoming.is_empty():return
	if _last_arrival>=0.:
		_jitter=lerpf(_jitter,minf(.18,absf(net.now-_last_arrival-(stamp-latest.time))),.14)
	_last_arrival=net.now
	_stamp=int(data.utc)
	_seq=int(data.seq)
	if data.full:
		_key=_seq
		for id in _cars.keys():
			if incoming.has(id) and incoming[id].seed==_cars[id].seed:continue
			_cars.erase(id)
			_previous.erase(id)
			_visible.erase(id)
	for id in incoming:
		if _cars.has(id):_previous[id]=_cars[id]
		_cars[id]=incoming[id]
	latest={"time":stamp,"density":int(data.mode),"seed":int(data.seed),"next_id":int(data.next),"fleet":_cars.values()}

static func _snapshot(rows:Array,traffic,full:bool)->String:
	# All rows carry the same simulation timestamp. A distant driver's
	# position may be up to eight ticks older. Advance the transmitted
	# copy only, including its route station for a future host election.
	var samples:Array=[]
	for car:Dictionary in rows:
		var lag:=clampf(car.age-car.update,0.,.15)
		if lag<=.00001 or car.parked>0.:
			samples.append(car)
			continue
		var row:=car.duplicate()
		row.pos+=Vector3(car.vel.x,car.speed*sin(car.pitch),car.vel.y)*lag
		row.s=fposmod(car.s+car.speed*lag,traffic.roads.routes[car.route].length)
		samples.append(row)
	return Codec.encode(samples,full)

func _send(net,traffic,player):
	if net.sources.is_empty() or (net.now<_due and net.now<_next_full and traffic.density==_last_density):return
	if net.link.socket and net.link.socket.get_current_outbound_buffered_amount()>3500:return
	var full:bool=net.now>=_next_full or traffic.density!=_last_density or traffic.fleet.size()!=_population.size()
	var wide:bool=net.now>=_distant
	var rows:=[]
	for car:Dictionary in traffic.fleet:
		if _population.get(car.id)!=car.seed:
			full=true
			break
		if full:break
		if (wide and car.parked<=0.) or car.pos.distance_squared_to(player.pos)<22500.:
			rows.append(car)
			continue
		for peer:Dictionary in traffic.peers:
			if car.pos.distance_squared_to(peer.pos)<22500.:
				rows.append(car)
				break
	_due=maxf(_due+PERIOD,net.now+PERIOD*.5)
	if full:rows=traffic.fleet
	if rows.is_empty() and not full:return
	var packet:={"k":CHANNEL,"seq":_seq+1,"full":full,"key":_seq+1 if full else _key,"mode":traffic.density,
		"seed":traffic.seed,"next":traffic.next_id,"ms":roundi(traffic.time*1000.),"utc":_now(net),
		"data":_snapshot(rows,traffic,full)}
	if not net.link.send(packet):return
	_seq+=1
	if wide or full:_distant=net.now+.22
	if full:
		_last_density=traffic.density
		_key=_seq
		_next_full=net.now+1.
		_population.clear()
		for car:Dictionary in rows:_population[car.id]=car.seed

func _present(net,traffic,dt:float):
	if latest.is_empty():
		traffic.fleet.clear()
		return
	# Both endpoints use relay UTC. Retain the host's simulation intervals
	# when a single WebSocket read brings several updates after a stall.
	var delay:=clampf(.035+_jitter,.035,.15)
	var target:float=latest.time+clampf((_now(net)-_stamp)*.001,0.,.42)-delay
	if _sample_at<0. or absf(target-_sample_at)>.4:_sample_at=target
	else:
		# Follow the simulation clock at frame cadence. Packet timestamps
		# are rounded to ticks, so snapping to each target repeats a frame
		# even on a perfect link. Slew gradually and still stop on outage.
		var next:=move_toward(_sample_at+dt,target,dt*.06)
		_sample_at=clampf(next,_sample_at,maxf(_sample_at,latest.time+.42-delay))
	traffic.time=maxf(0.,_sample_at)
	traffic.density=latest.density
	traffic.seed=latest.seed
	traffic.next_id=latest.next_id
	traffic.fleet.clear()
	for id in _cars:
		var b:Dictionary=_cars[id]
		var a:Dictionary=_previous.get(id,b)
		var out:Dictionary=_visible.get(id,{})
		if out.is_empty() or out._at!=b._at:
			out=b.duplicate()
			_visible[id]=out
		var span:float=b._at-a._at
		var turn:=wrapf(b.dir.angle()-a.dir.angle(),-PI,PI)
		var elapsed:=_sample_at-float(b._at)
		if elapsed<0. and span>.001:
			var f:=clampf(1.+elapsed/span,0.,1.)
			out.pos=a.pos.lerp(b.pos,f)
			out.dir=a.dir.rotated(turn*f)
			out.speed=lerpf(a.speed,b.speed,f)
			out.roll=lerpf(a.roll,b.roll,f)
			out.pitch=lerpf(a.pitch,b.pitch,f)
			out.steer=lerpf(a.steer,b.steer,f)
		else:
			# Short, bounded continuation. Never run lane decisions locally.
			var lead:=clampf(elapsed,0.,.18 if span<.18 else .30)
			var yaw:=clampf(turn/maxf(.012,span),-1.6,1.6)*lead
			var speed:float=b.speed
			var step:Vector2=(b.dir.rotated(yaw*.5)*speed+b.kick)*lead
			var climb:=clampf((b.pos.y-a.pos.y)/maxf(.012,span),-12.,12.)*lead
			out.pos=b.pos+Vector3(step.x,climb,step.y)
			out.dir=b.dir.rotated(yaw)
			out.speed=speed if elapsed<.36 else 0.
			out.steer=b.steer
			out.roll=b.roll
			out.pitch=b.pitch
		out.age=b.age+clampf(elapsed,-.15,.30)
		out.vel=out.dir*out.speed+b.kick
		traffic.fleet.append(out)

# Call only on a validated room row, independent of the 900 m visual rig
# cutoff. A trial/parked driver still prevents a spawn on their position.
func observe(net,row:Array,info):
	if net.role!="host":return
	if not _integer(row[1],1) or not _integer(row[3],1):return
	var slot:=int(row[0])
	var uid:=int(row[1])
	if net.sources.get(uid)!=slot:return
	var p:Array=row[4]
	var dims:Array=Hull.HULLS.get(row[2],[])
	if dims.is_empty():return
	if not info is Array or info.size()!=5:info=_details.get(uid,[1200,0,0,1,0])
	for n in info:
		if not _integer(n,-20000,20000):return
	var mass:=clampf(info[0],650.,2200.)
	var inertia:=clampf(info[1],650.,10000.) if info[1] else mass*2.15
	var forward:=Vector2(-sin(p[3]*.0001),cos(p[3]*.0001))
	var shift:Vector2=forward*((dims[1]-dims[0])*.5)
	_pilots[slot]={"id":slot,"uid":uid,"q":int(row[3]),"placement":int(p[20]),"tick":net.server_tick,
		"pos":Vector3(p[0],p[1],p[2])*.01+Vector3(shift.x,0.,shift.y),"shift":shift,"dir":forward,
		"vel":Vector2(p[4],p[5])*.01,"width":dims[2]*2.,"length":dims[0]+dims[1],"height":dims[3],
		"omega":info[2]*.001,"mass":mass,"inertia":inertia,"solid":bool(info[3]) and not p[21] and not info[4],
		"trial":bool(info[4]),"at":net.now,"c":row[2]}

func _drivers(net,traffic):
	traffic.peers.clear()
	for slot in _pilots.keys():
		var p:Dictionary=_pilots[slot]
		var age:float=net.now-p.at
		if net.sources.get(p.uid)!=slot or age>2. or not net.pilots.has(slot) or net.pilots[slot].c!=p.c:
			_pilots.erase(slot)
			continue
		var peer:=p.duplicate()
		var lead:=clampf(age+net.link.rtt*.0005,0.,.12)
		peer.pos+=Vector3(p.vel.x,0.,p.vel.y)*lead
		peer.dir=p.dir.rotated(p.omega*lead)
		if age>.16:
			peer.solid=false
			peer.vel=Vector2.ZERO
		traffic.peers.append(peer)

func _confirm(net,traffic):
	for hit:Dictionary in traffic.hits:
		var slot:int=hit.id
		if not _pilots.has(slot):continue
		var p:Dictionary=_pilots[slot]
		if net.sources.get(p.uid)!=slot or hit.get("uid")!=p.uid or hit.get("placement")!=p.placement:continue
		_ticket+=1
		hit.ticket=_ticket
		hit.c=p.c
		hit.tick=p.tick
		if net.link.welcome.get("civil")==1:
			hit.t="civil-contact"
			net.link.raw(hit)
		else:
			hit.k=CONTACT
			net.link.send(hit,p.uid)
	traffic.hits.clear()

func tick(net,traffic,player,parked:bool,trial:bool,dt:float):
	if not net.link.online or net._awaiting or not net.you:
		traffic.authoritative=false
		traffic.peers.clear()
		traffic.hits.clear()
		return
	_bind(traffic)
	if net.role=="host":
		if _promoted:
			_promoted=false
			if latest.is_empty() or not traffic.restore(latest):
				# Never feed an uninitialised display row to driver physics.
				traffic.fleet.clear()
		traffic.authoritative=true
		_drivers(net,traffic)
		if parked:traffic.idle(player,dt)
		_confirm(net,traffic)
		_send(net,traffic,player)
		return
	traffic.authoritative=false
	traffic.hits.clear()
	traffic.peers.clear()
	for hit in _contacts:
		if not parked and not trial and hit.get("c")==player.spec.id and hit.get("placement")==player.get_meta("visual_placement",0):
			if player.accept_contact(hit):net.contacts+=1
	_contacts.clear()
	if net.link.welcome.get("civil")!=1:
		var info:=[roundi(player.dynamics.mass),trial]
		if info!=_prior_info or net.now>=_info_due:
			net.link.send({"k":INFO,"kg":info[0],"w":roundi(player.omega*1000.),"trial":trial},"host")
			_prior_info=info
			_info_due=net.now+.25
	_present(net,traffic,dt)
