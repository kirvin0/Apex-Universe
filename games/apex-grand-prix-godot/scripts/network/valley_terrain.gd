extends RefCounted
## Room-authoritative Blackstone ground. Wheels predict locally without waiting
## for a round trip. A received sample is never submitted as a new wheel pass.
const Ruts=preload("res://scripts/roam/ruts.gd")
const ROW:=18
const MAX_IN:=3072
const MAX_OUT:=1792
# Deepest 410 mm bog at the map's maximum layer multiplier (255/160).
const MIN_HEIGHT:=-6535
var grid:Ruts
var token:=""
var revision:=0
var sequence:=0
var received:=0
var due:=0.
var _sent_at:=-1.
var _positions:Array[Vector2i]=[]
var _pending:Dictionary={}
var _latest:Dictionary={}
var _trip:=""
var _owned:Dictionary={}
var _restore:Dictionary={}

# One bit per 10 cm cell, only for this driver's writes. A received sample
# clears that bit, so a migration cannot echo another driver's measurements.
class Footprint:
	var bits:=PackedByteArray()
	func _init():bits.resize(Ruts.SIZE*Ruts.SIZE/8)
	func mark(cell:int):bits[cell>>3]|=1<<(cell&7)
	func forget(cell:int):bits[cell>>3]&=~(1<<(cell&7))
	func has(cell:int)->bool:return (bits[cell>>3]&(1<<(cell&7)))!=0

func _remember(key:Vector2i):
	var id:=Ruts.tile(key.x,key.y)
	var mask:Footprint=_owned.get(id)
	if not mask:
		# Bound recovery metadata separately from the paged simulation.
		if _owned.size()>=2048:
			var oldest=_owned.keys()[0]
			_owned.erase(oldest)
			_restore.erase(oldest)
		mask=Footprint.new()
		_owned[id]=mask
	mask.mark(Ruts.offset(key.x,key.y)/Ruts.FIELDS)

func _restore_nearby():
	if _restore.is_empty() or grid.outgoing.size()>MAX_OUT-Ruts.SIZE*Ruts.SIZE:return
	var p:Vector2i=_positions.back()
	var centre:=Ruts.tile(p.x,p.y)
	# At most one nearby page per normal packet. Keep fresh wheel data first.
	for radius in range(6):
		for x in range(-radius,radius+1):
			for z in range(-radius,radius+1):
				if maxi(absi(x),absi(z))!=radius:continue
				var id:=centre+Vector2i(x,z)
				var mask:Footprint=_restore.get(id)
				if not mask:continue
				var page:=grid.page_at(id)
				if not page:return
				_restore.erase(id)
				for i in page.ink:
					var cell:int=i/Ruts.FIELDS
					if mask.has(cell):
						grid.queue_cell(id*Ruts.SIZE+Vector2i(cell&Ruts.MASK,cell>>Ruts.SHIFT))
				return

func bind(field):
	if grid==field.ruts:return
	_owned.clear()
	_restore.clear()
	grid=field.ruts
	grid.shared=not token.is_empty()
	due=0.

# When a solo driver opens a fresh room, the resident tyre marks are
# theirs. Use the existing paced, proximity-limited replay. Never load the
# full map or treat a guest's received samples as new wheel passes.
func adopt_drive(field):
	if grid or field.ruts.shared:return
	bind(field)
	if not grid.shared:return
	for id in grid.hot:
		var page=grid.hot[id]
		if page.ink.is_empty():continue
		var mask:=Footprint.new()
		for i in page.ink:mask.mark(i/Ruts.FIELDS)
		_owned[id]=mask
	_restore=_owned.duplicate()

func welcome(data:Dictionary,trip:=""):
	var next:=str(data.get("terrain",""))
	if next.length()!=16 or not next.is_valid_hex_number(false):next=""
	if grid:
		if token!=next:
			if not token.is_empty() and not next.is_empty() and not trip.is_empty() and trip==_trip:
				# Keep the cache, but re-publish only our own absolute measurements.
				_restore=_owned.duplicate()
			else:
				_owned.clear()
				_restore.clear()
				grid.reset_session()
		grid.shared=not next.is_empty()
	_trip=trip
	token=next
	revision=0
	sequence=0
	received=0
	due=0.
	_positions.clear()
	_pending.clear()
	_latest.clear()

func disconnected():
	# Retry the latest local wheel state if the same room accepts us again.
	if grid:
		for key in _latest:grid.queue_cell(key)
	_positions.clear()
	_pending.clear()
	_latest.clear()

func anchor(p:Array):
	var point:=Vector2i(floori(p[0]*.1),floori(p[2]*.1))
	if _positions.is_empty() or point!=_positions.back():
		_positions.append(point)
		if _positions.size()>12:_positions.pop_front()

func _can_send(key:Vector2i)->bool:
	for i in range(_positions.size()-1,-1,-1):
		var d:=key-_positions[i]
		if absi(d.x)<=240 and absi(d.y)<=240:return true
	return false

func flush(link,now:float,leaving:=false):
	if not grid or not grid.shared or _positions.is_empty() or grid.blocked():return
	if not leaving and (now<due or _pending.size()>=8 or link.socket.get_current_outbound_buffered_amount()>3500):return
	if not leaving:_restore_nearby()
	var keys:Array[Vector2i]=[]
	var stale:Array[Vector2i]=[]
	var data:=PackedByteArray()
	data.resize(ROW*mini(MAX_OUT,grid.outgoing.size()))
	for key:Vector2i in grid.outgoing:
		# A long outage can leave old, out-of-range predictions in the queue.
		# Never present a distant old tyre pass as one at the new location.
		if not _can_send(key):
			stale.append(key)
			continue
		var page:=grid.page_at(Ruts.tile(key.x,key.y))
		if not page:continue
		var a:=page.a
		var i:=Ruts.offset(key.x,key.y)
		var b:=keys.size()*ROW
		data.encode_s16(b,key.x)
		data.encode_s16(b+2,key.y)
		data.encode_s16(b+4,clampi(roundi(a[i]*10000.),MIN_HEIGHT,1080))
		data.encode_s16(b+6,clampi(roundi(a[i+Ruts.FLOW]*10000.),-2050,2050))
		# ABGR as a little-endian word stores four normalized bytes in RGBA order.
		data.encode_u32(b+8,Color(a[i+Ruts.PACK],a[i+Ruts.LOOSE],a[i+Ruts.WET],a[i+Ruts.FLUX]).to_abgr32())
		data.encode_u32(b+12,Color(a[i+Ruts.AXIS],a[i+Ruts.COS],a[i+Ruts.SIN],a[i+Ruts.PRINT]).to_abgr32())
		data.encode_u16(b+16,clampi(roundi((grid.clock-a[i+Ruts.STAMP])*1000.),0,65535))
		keys.append(key)
		if keys.size()>=MAX_OUT:break
	for key in stale:grid.outgoing.erase(key)
	if keys.is_empty() and leaving:return
	data.resize(keys.size()*ROW)
	var compressed:="" if keys.is_empty() else Marshalls.raw_to_base64(data.compress(FileAccess.COMPRESSION_DEFLATE))
	var frame:={"t":"terrain","q":sequence+1,"base":revision,"n":data.size(),"d":compressed}
	if not link.raw(frame):return
	sequence+=1
	for key in keys:
		grid.outgoing.erase(key)
		_latest[key]=sequence
		_remember(key)
	_pending[sequence]=keys
	_sent_at=now
	due=now+(.14 if keys.is_empty() else .08)

func receive(message:Dictionary):
	if not grid or not grid.shared:return
	var q:=int(message.get("q",0))
	if not _pending.has(q):return
	# WebSocket delivery is ordered. An absent acknowledgement indicates
	# backpressure on the relay. Retry only still-current predictions.
	for older in _pending.keys():
		if older<q:_finish(older,true)
	var n:=int(message.get("n",-1))
	var rev:=int(message.get("rev",-1))
	var body=message.get("d")
	if n<0 or n>ROW*MAX_IN or n%ROW!=0 or rev<revision or not body is String or body.length()>75000:
		_finish(q,true)
		return
	var raw:=PackedByteArray()
	if n:
		raw=Marshalls.base64_to_raw(body).decompress(n,FileAccess.COMPRESSION_DEFLATE)
		if raw.size()!=n:
			_finish(q,true)
			return
	_finish(q,false)
	revision=rev
	# Catch up on a dense path without making the polling rate depend on FPS.
	if message.get("more",false):due=minf(due,_sent_at+.065)
	for b in range(0,n,ROW):
		var key:=Vector2i(raw.decode_s16(b),raw.decode_s16(b+2))
		if absi(key.x)>21000 or absi(key.y)>21000:continue
		# A reply to an earlier packet must not push the local wheel back
		# to the depth of its previous tick.
		if grid.outgoing.has(key) or _latest.has(key):continue
		var id:=Ruts.tile(key.x,key.y)
		var page:=grid.page_at(id,true)
		if not page:continue
		var i:=Ruts.offset(key.x,key.y)
		var a:=page.a
		if _owned.has(id):_owned[id].forget(i/Ruts.FIELDS)
		if a[i+Ruts.STAMP]==0.:page.ink.append(i)
		a[i]=clampi(raw.decode_s16(b+4),MIN_HEIGHT,1080)*.0001
		a[i+Ruts.RUT]=maxf(0.,-a[i])
		a[i+Ruts.FLOW]=clampi(raw.decode_s16(b+6),-2050,2050)*.0001
		a[i+Ruts.PACK]=raw[b+8]*(1./255.)
		a[i+Ruts.LOOSE]=raw[b+9]*(1./255.)
		a[i+Ruts.WET]=raw[b+10]*(1./255.)
		a[i+Ruts.FLUX]=raw[b+11]*(1./255.)
		a[i+Ruts.AXIS]=raw[b+12]*(1./255.)
		a[i+Ruts.COS]=raw[b+13]*(1./255.)
		a[i+Ruts.SIN]=raw[b+14]*(1./255.)
		a[i+Ruts.PRINT]=raw[b+15]*(1./255.)
		# Zero is reserved for untouched cells. Negative times represent
		# tracks made before a late joiner's local simulation began.
		var stamp:=grid.clock-raw.decode_u16(b+16)*.001
		a[i+Ruts.STAMP]=stamp if absf(stamp)>.000001 else -.000001
		if a[i+Ruts.WET]+.35*a[i+Ruts.FLUX]>.51:page.seepage=true
		page.dirty=true
		page.revision+=1
		page.last_write=maxf(stamp,page.last_write)
		grid.received[id]=true
		grid.edited+=1
		received+=1

func _finish(q:int,retry:bool):
	for key in _pending[q]:
		if _latest.get(key)!=q:continue
		_latest.erase(key)
		if retry:grid.queue_cell(key)
	_pending.erase(q)
