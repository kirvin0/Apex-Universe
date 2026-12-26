extends RefCounted
## Only the room leader sequences rounds. Drivers opt in on their own machines.
## Packets contain standings, never profile deltas, transforms or prize amounts.
const Book=preload("res://scripts/roam/trials.gd")
const CHANNEL:="valley-round-1"
const FINISHED:=["ok","out","left"]
const LIVE:=["invite","grid","run"]
const MAX_SLOTS:=4
const MAX_ROUND_MS:=3300000 # 900 s × 3.6 plus grid and reporting time
var state:Dictionary={}
var serial:=0
var changed:=0
var deadline:=0.
var start_at:=0.
var _next:=0.
var _dirty:=false
var _received:=0.
var _last_packet:Dictionary={}
var _closed:Dictionary={}

func phase()->String:
	return state.get("phase","")

func token()->String:
	return state.get("token","")

func row(slot:int)->Dictionary:
	return state.get("rows",{}).get(str(slot),{})

func team_win()->bool:
	if phase()!="done" or state.rows.size()<2:return false
	for r in state.rows.values():
		if r.status!="ok":return false
	return true

func ranked()->Array:
	var rows:Array=[]
	for slot in range(1,MAX_SLOTS+1):
		if not row(slot).is_empty():rows.append(row(slot))
	rows.sort_custom(func(a,b):
		if a.status=="ok" and b.status=="ok":return a.score<b.score
		if a.status=="ok" or b.status=="ok":return a.status=="ok"
		if a.status in FINISHED and b.status not in FINISHED:return false
		if b.status in FINISHED and a.status not in FINISHED:return true
		return a.gates>b.gates)
	return rows

func reset():
	state={}
	serial=0
	changed+=1
	deadline=0.
	start_at=0.
	_dirty=false
	_last_packet.clear()
	_closed.clear()

static func valid_id(v)->bool:
	return v is String and v.length()==24 and v.is_valid_hex_number(false)

static func number(v,cap:int)->bool:
	return (v is float or v is int) and is_finite(v) and v>=0 and v<=cap and floorf(v)==v

static func valid_event(d:Dictionary)->bool:
	if not valid_id(d.get("token")) or not Book.EVENTS.has(d.get("key")):return false
	if d.get("mode") not in ["team","versus"] or not d.get("alt") is bool:return false
	if d.get("level","normal") not in ["easy","normal","hard","insane"]:return false
	var cup=d.get("cup")
	return cup=="" or (Book.SERIES.has(cup) and d.key in Book.SERIES[cup])

func request(net,action:String,data:Dictionary={})->bool:
	if not net.you or not net.launched or not net.link.online:return false
	var msg:=data.duplicate()
	msg.k=CHANNEL
	msg.op=action
	if action!="offer":msg.token=token()
	if net.role=="host":return command(net,net.you,msg)
	return net.link.send(msg,"host")

func _add(net,slot:int):
	state.rows[str(slot)]={"name":net.pilots[slot].n,"car":net.pilots[slot].get("c",""),"status":"ready","gates":0,"total":0,"score":0,"time":0}

func _phase(net,value:String,seconds:float):
	state.phase=value
	deadline=net.now+seconds
	if value=="run":start_at=net.now+4.
	if value=="done":_closed[token()]=net.now+180.
	_dirty=true

func command(net,slot:int,msg:Dictionary)->bool:
	if not net.launched or not net.pilots.has(slot):return false
	var op=msg.get("op")
	if op=="offer":
		if phase() in LIVE or not valid_event(msg) or _closed.has(msg.token):return false
		if phase()=="done" and deadline-net.now>56.:return false
		state={"token":msg.token,"key":msg.key,"level":msg.get("level","normal"),"mode":msg.mode,"alt":msg.alt,"cup":msg.cup,"owner":slot,"rows":{}}
		_add(net,slot)
		_phase(net,"invite",120.)
	elif msg.get("token")!=token() or phase() not in LIVE:return false
	else:
		var r:=row(slot)
		match op:
			"join":
				if phase()!="invite" or not r.is_empty():return false
				_add(net,slot)
			"leave":
				if r.is_empty():return false
				depart(net,slot)
				return true
			"start":
				if phase()!="invite" or slot!=state.owner or state.rows.size()<2:return false
				_phase(net,"grid",35.)
			"loaded":
				if phase()!="grid" or r.get("status")!="ready":return false
				if not number(msg.get("total"),512) or msg.total<1:return false
				for other in state.rows.values():
					if other.total>0 and other.total!=msg.total:return false
				r.total=int(msg.total)
				r.status="loaded"
				if state.rows.values().all(func(v):return v.status=="loaded"):
					for v in state.rows.values():v.status="driving"
					_phase(net,"run",Book.EVENTS[state.key][6]*3.6+45.)
			"progress","finish":
				if phase()!="run" or r.get("status")!="driving" or net.now<start_at-.25:return false
				if not number(msg.get("gates"),r.total) or msg.gates<r.gates:return false
				if op=="progress":
					if msg.gates==r.gates:return false
					r.gates=int(msg.gates)
					_dirty=true
					return true
				if not msg.get("won") is bool or not number(msg.get("score"),99999999) or not number(msg.get("time"),MAX_ROUND_MS):return false
				if msg.won and (msg.gates!=r.total or msg.time<1000 or msg.time>(net.now-start_at+2.)*1000.):return false
				r.gates=int(msg.gates)
				r.time=int(msg.time)
				r.score=int(msg.score)
				r.status="ok" if msg.won else "out"
				_check_done(net)
			_:return false
	publish(net)
	return true

func _check_done(net):
	if state.rows.values().all(func(v):return v.status in FINISHED):
		_phase(net,"done",60.)

func depart(net,slot:int):
	var r:=row(slot)
	if r.is_empty() or phase() not in LIVE:return
	if phase()=="invite" and slot!=state.owner:state.rows.erase(str(slot))
	elif phase()=="run":
		if r.status in FINISHED:return
		r.status="left"
		_check_done(net)
	else:
		_closed[token()]=net.now+180.
		state={}
	publish(net)

func publish(net):
	serial+=1
	changed+=1
	_dirty=false
	_next=net.now+2.
	if net.sources.is_empty():return
	net.link.send({"k":CHANNEL,"op":"snapshot","seq":serial,"info":state,
		"wait":clampi(roundi((start_at-net.now)*1000.),0,4000),"ttl":clampi(roundi((deadline-net.now)*1000.),0,MAX_ROUND_MS)})

func receive(net,d:Dictionary,source:int):
	if net.role=="host":
		if not net.sources.has(source):return
		if net.now-_last_packet.get(source,-1.)<.035 and d.get("op") in ["offer","join","progress"]:return
		_last_packet[source]=net.now
		command(net,net.sources[source],d)
		return
	if source!=0 or d.get("op")!="snapshot" or not number(d.get("seq"),2147483647) or d.seq<=serial:return
	var x=d.get("info")
	if not x is Dictionary or not number(d.get("wait"),4000) or not number(d.get("ttl"),MAX_ROUND_MS):return
	if not x.is_empty():
		if not valid_event(x) or x.get("phase") not in ["invite","grid","run","done"]:return
		if not x.get("rows") is Dictionary or x.rows.size()>MAX_SLOTS or not number(x.get("owner"),4) or not x.rows.has(str(int(x.owner))):return
		for i in x.rows:
			var r=x.rows[i]
			if i not in ["1","2","3","4"] or not r is Dictionary or not r.get("name") is String or r.name.length()>32:return
			if not r.get("car","") is String or r.get("car","").length()>48:return
			if r.get("status") not in ["ready","loaded","driving","ok","out","left"]:return
			if not number(r.get("total"),512) or not number(r.get("gates"),r.total) or not number(r.get("time"),MAX_ROUND_MS) or not number(r.get("score"),99999999):return
			for field in ["gates","total","time","score"]:r[field]=int(r[field])
		if x.phase=="run" and (token()!=x.token or phase()!="run"):
			start_at=net.now+maxf(0.,d.wait*.001-clampf(net.link.rtt*.0005,0.,.35))
		x.owner=int(x.owner)
	if state!=x:changed+=1
	state=x
	serial=int(d.seq)
	_received=net.now
	deadline=net.now+d.ttl*.001

func tick(net):
	if net.role!="host":
		if not state.is_empty() and net.now-_received>12.:reset()
		return
	for k in _closed.keys():
		if net.now>=_closed[k]:_closed.erase(k)
	if state.is_empty():return
	if net.now>=deadline:
		if phase()=="run":
			for r in state.rows.values():
				if r.status not in FINISHED:r.status="out"
			_check_done(net)
		else:
			if phase()!="done":_closed[token()]=net.now+180.
			state={}
		publish(net)
	elif net.now>=_next or (_dirty and net.now>=_next-1.8):
		publish(net)
