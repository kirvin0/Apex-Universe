extends RefCounted
## Session-local sparse terrain, 10 cm/sample. Physics writes once per contact
## tick. Rendering does not advance this data (including erosion). Old pages
## are losslessly backed by a private temporary file, removed on world release.
const Ground = preload("res://scripts/roam/ground.gd")
const Wheel = preload("res://scripts/roam/contact.gd")
const STEP := .10
const INV := 10.
const SIZE := 32
const SHIFT := 5
const MASK := SIZE-1
const FIELDS := 12
const HEIGHT := 0
const RUT := 1
const PACK := 2
const LOOSE := 3
const WET := 4
const FLUX := 5
const FLOW := 6
const STAMP := 7
const AXIS := 8
const COS := 9
const SIN := 10
const PRINT := 11
const MAX_BYTES := SIZE*SIZE*FIELDS*4
const BLOCK := 512
var capacity := 480
var hot := {}
var cold := {}
var _file:FileAccess
var _holes:Dictionary={}
var _end:=0
var writes:=0
var reloads:=0
var clock:=0.
var edited:=0
# Only local physics marks outgoing cells. The renderer consumes a separate
# list of pages, including changes while the spectator's car is stationary.
var shared:=false
var outgoing:Dictionary={}
var received:Dictionary={}
var generation:=0

func queue_cell(key:Vector2i):
	if outgoing.size()<16384:outgoing[key]=true

func reset_session():
	generation+=1
	outgoing.clear()
	received.clear()
	hot.clear()
	cold.clear()
	_holes.clear()
	_read_errors.clear()
	pending.clear()
	pending_bytes=0
	_file=null
	_end=0
	_recent=null
	edited+=1

var _recent:Page
var _recent_id:=Vector2i(-20000,-20000)

class Page:
	var a:=PackedFloat32Array()
	var touched:=0.
	# Index of cells with data, reconstructed from the same packed page
	# after eviction. Updating the GPU never consumes or clears this state.
	var ink:=PackedInt32Array()
	var revision:=0
	var dirty:=false
	var last_write:=-10.
	var seepage:=false

static func tile(x:int,z:int) -> Vector2i:
	return Vector2i(x>>SHIFT,z>>SHIFT)

static func offset(x:int,z:int) -> int:
	return (((z&MASK)<<SHIFT)+(x&MASK))*FIELDS

static func relief(arr:PackedFloat32Array,i:int,t:float) -> float:
	var flow:=arr[i+FLOW]
	if flow==0.:return arr[i]
	# Loose walls lose material to the trough. Time is simulation time;
	# evaluating an old patch after travelling away gives identical relief.
	return arr[i]+flow*(1.-exp(-maxf(0.,t-arr[i+STAMP])*1.32))

# If Windows cannot write its temporary file, keep compressed pages locally.
# The drive pauses before one more simulation tick once this small reserve is
# full. A failing write never discards the page, invalidates the old slot,
# repeats a disk operation for every tyre sample, or grows the live LRU.
const MAX_RESERVE_BYTES:=8*1024*1024
const MAX_RESERVE_PAGES:=2048
var pending:Dictionary={}
var pending_bytes:=0
var _retry_at:=0.
var _read_errors:Dictionary={}
var _check_free_at:=0.

func blocked() -> bool:
	return pending_bytes>=MAX_RESERVE_BYTES or pending.size()>=MAX_RESERVE_PAGES or not _read_errors.is_empty()

func _store(key:Vector2i,bytes:PackedByteArray)->bool:
	if not _file:_file=FileAccess.create_temp(FileAccess.READ_WRITE,"apex-valley-","bin")
	if not _file or not _file.is_open():return false
	# Leave breathing room for profile transactions on a nearly full disk.
	if clock>=_check_free_at:
		var directory:=DirAccess.open(_file.get_path_absolute().get_base_dir())
		if directory and directory.get_space_left()<64*1024*1024:return false
		_check_free_at=clock+5.
	var count:=ceili(float(bytes.size())/BLOCK)
	var prev:Vector3i=cold.get(key,Vector3i.ZERO)
	# Copy-on-write. Do not recycle a slot or move the file boundary before
	# checking the entire new block, including errors deferred by buffering.
	var places:Array=_holes.get(count,[])
	var start:=_end if places.is_empty() else int(places.back())
	_file.seek(start)
	if _file.get_position()!=start or not _file.store_buffer(bytes):return false
	_file.seek(start)
	if _file.get_position()!=start or _file.get_buffer(bytes.size())!=bytes:return false
	if places.is_empty():_end+=count*BLOCK
	else:places.pop_back()
	if prev.z>0:
		if not _holes.has(prev.z):_holes[prev.z]=[]
		_holes[prev.z].append(prev.x*BLOCK)
	# Store a block number so a long trip can cross the signed 2 GiB offset.
	cold[key]=Vector3i(int(start/BLOCK),bytes.size(),count)
	writes+=1
	return true

func _back_up(key:Vector2i,bytes:PackedByteArray)->bool:
	if pending.has(key):
		pending_bytes-=pending[key].size()
		pending.erase(key)
	if clock>=_retry_at:
		if _store(key,bytes):return true
		_retry_at=clock+5.
	if not cold.has(key):cold[key]=Vector3i.ZERO
	pending[key]=bytes
	pending_bytes+=bytes.size()
	return false

func _load_page(key:Vector2i)->PackedFloat32Array:
	var bytes:PackedByteArray
	if pending.has(key):
		bytes=pending[key]
	else:
		var slot:Vector3i=cold[key]
		if not _file or not _file.is_open() or slot.y<=0:return PackedFloat32Array()
		var at:=slot.x*BLOCK
		_file.seek(at)
		if _file.get_position()!=at:return PackedFloat32Array()
		bytes=_file.get_buffer(slot.y)
		if bytes.size()!=slot.y:return PackedFloat32Array()
	var raw:=bytes.decompress(MAX_BYTES,FileAccess.COMPRESSION_ZSTD)
	if raw.size()!=MAX_BYTES:return PackedFloat32Array()
	return raw.to_float32_array()

func retry_storage()->bool:
	for key in _read_errors.keys():
		if _load_page(key).is_empty():return false
		_read_errors.erase(key)
		edited+=1
	_retry_at=0.
	# Restore some headroom on explicit retry. The rest drains gradually,
	# one additional compressed block per eviction, to avoid a long frame.
	var budget:=32
	while budget>0 and not pending.is_empty():
		var key:Vector2i=pending.keys().front()
		if not _back_up(key,pending[key]):return false
		budget-=1
	return not blocked()

func _evict() -> void:
	var oldest:=INF
	var key:=Vector2i.ZERO
	for id in hot:
		var page:Page=hot[id]
		if page.touched<oldest:
			oldest=page.touched
			key=id
	var page:Page=hot[key]
	if page.dirty:
		_back_up(key,page.a.to_byte_array().compress(FileAccess.COMPRESSION_ZSTD))
	if not pending.is_empty() and clock>=_retry_at:
		var first:Vector2i=pending.keys().front()
		_back_up(first,pending[first])
	hot.erase(key)
	if _recent_id==key:_recent=null

func page_at(id:Vector2i,create:=false) -> Page:
	if id==_recent_id and _recent:
		_recent.touched=clock
		return _recent
	var page:Page=hot.get(id)
	if not page:
		var stored:=cold.has(id)
		if not stored and not create:return null
		if _read_errors.has(id):return null
		page=Page.new()
		if stored:
			page.a=_load_page(id)
			if page.a.is_empty():
				_read_errors[id]=true
				return null
			for k in range(0,page.a.size(),FIELDS):
				if page.a[k+STAMP]!=0.:
					page.ink.append(k)
					page.last_write=maxf(page.last_write,page.a[k+STAMP])
					if page.a[k+WET]+.35*page.a[k+FLUX]>.51:page.seepage=true
			reloads+=1
		else:
			page.a.resize(SIZE*SIZE*FIELDS)
		if hot.size()>=capacity:_evict()
		hot[id]=page
	_recent_id=id
	_recent=page
	page.touched=clock
	return page

func delta(p:Vector2) -> float:
	if hot.is_empty():return 0.
	var x:=floori(p.x*INV)
	var z:=floori(p.y*INV)
	var fx:=p.x*INV-x
	var fz:=p.y*INV-z
	if (x&MASK)!=MASK and (z&MASK)!=MASK:
		var page:=page_at(tile(x,z))
		if not page:return 0.
		var a:=page.a
		var i:=offset(x,z)
		var j:=i+SIZE*FIELDS
		return lerpf(lerpf(relief(a,i,clock),relief(a,i+FIELDS,clock),fx),lerpf(relief(a,j,clock),relief(a,j+FIELDS,clock),fx),fz)
	var h:=0.
	for dx in 2:
		for dz in 2:
			var page:=page_at(tile(x+dx,z+dz))
			if page:h+=relief(page.a,offset(x+dx,z+dz),clock)*(fx if dx else 1.-fx)*(fz if dz else 1.-fz)
	return h

func read(hit:Ground.Patch) -> void:
	hit.dh=0.
	hit.rut=0.
	hit.packed=0.
	hit.churn=0.
	hit.pore_water=0.
	hit.displacement=0.
	if hot.is_empty():return
	var p:=hit.at
	var x:=floori(p.x*INV)
	var z:=floori(p.y*INV)
	var fx:=p.x*INV-x
	var fz:=p.y*INV-z
	for dx in 2:
		for dz in 2:
			var page:=page_at(tile(x+dx,z+dz))
			if not page:continue
			var a:=page.a
			var i:=offset(x+dx,z+dz)
			var k:=(fx if dx else 1.-fx)*(fz if dz else 1.-fz)
			var h:=relief(a,i,clock)
			hit.dh+=k*h
			hit.rut+=k*maxf(0.,a[i+RUT]-(h-a[i]))
			hit.packed+=k*a[i+PACK]
			hit.churn+=k*a[i+LOOSE]
			hit.pore_water+=k*a[i+WET]
			hit.displacement+=k*a[i+FLUX]
	hit.wet=clampf(hit.wet+hit.pore_water*.16,0.,1.)
	if hit.dh==0.:return
	# Ponded water stays at its free-surface datum. In isolated hollows,
	# shear and pore pressure bring a much smaller amount to the surface.
	# The shader uses the same law, including a continuous shoreline.
	var original:=hit.water
	var head:=maxf(0.,hit.water-hit.dh)*smoothstep(.0,.009,original)
	var expelled:=minf(.042,maxf(.0,-hit.dh)*.257)*smoothstep(.51,.89,hit.pore_water+.35*hit.displacement)
	hit.water=maxf(head,expelled)
	var immersion:=smoothstep(.001,.036,hit.water)-smoothstep(.001,.036,original)
	hit.grip*=1.-.17*immersion
	hit.wet=clampf(hit.wet+.44*immersion,0.,1.)
	hit.kind=Ground.WATER if hit.water>.012 else hit.ground

func imprint(w:Wheel,dt:float) -> void:
	var m:=w.patch
	if m.depth<.002 or w.load_n<45.:return
	var start:=w.previous
	var finish:=m.at
	var step:=finish-start
	var d2:=step.length_squared()
	if d2>12.:return # explicit placement, never draw a band across a teleport
	var travel:=sqrt(d2)
	var across:=absf(w.sideways)
	var slip:=sqrt(w.slip_speed*w.slip_speed+across*across)
	var bite:=clampf(w.load_n/3000.,.12,1.8)
	var cutting:=minf(.022,dt*slip*(.005+.012*m.clay+.009*m.sand)*bite/(1.+.063*absf(w.hub_speed)))
	var pull:=clampf(1.-exp(-dt*12.-travel*5.),0.,1.)
	# Pressure shifts onto the shoulder which actually carries the tyre.
	var contact:=maxf(w.reach+.023,clampf(w.contact_length*.49,.083,.237))
	var span:=w.footprint_y-m.height
	var bridging:=smoothstep(.0,.049,span)
	var side:=w.width*.5
	var ahead:=w.direction
	var lateral:=Vector2(ahead.y,-ahead.x)
	var berm:=clampf(.085+w.trench*.86,.10,.23)
	var reach:=maxf(contact,side)+berm+.04
	var amount:=w.trench*(.81+.16*m.clay)
	var shear:=smoothstep(.2,4.2,slip)
	var shear_sign:=signf(w.sideways)
	var upslope:=w.wedge*minf(1.,travel*22.)
	var cut_bias:=lerpf(.24,.45,m.clay)
	var pass_dist:=minf(1.,travel*3.5+dt*1.6)
	var low:=(start.min(finish)-Vector2.ONE*reach)*INV
	var high:=(start.max(finish)+Vector2.ONE*reach)*INV
	var inv_d2:=1./maxf(d2,.000001)
	# Cohesive banks tear at different points along the tyre shoulder.
	# Stable world-space texture, sampled in the simulation. The same
	# numbers go into relief, re-contact, suspension and tyre marks.
	var aggregate:=clampf(m.clay*.87+m.sand*.37+m.slump*.18,.18,1.)
	var rolling:=w.rolling_speed*dt
	w.slip_m=fposmod(w.slip_m+rolling,32.)
	for z in range(ceili(low.y),floori(high.y)+1):
		for x in range(ceili(low.x),floori(high.x)+1):
			var dp:=Vector2(x*STEP,z*STEP)-start
			var along:=clampf(dp.dot(step)*inv_d2,0.,1.)
			var offset_v:=dp-step*along
			var local:=offset_v.dot(ahead)
			var cross_t:=offset_v.dot(lateral)
			var dist:=absf(cross_t)
			var face:=absf(local)
			var longitudinal:=1.-smoothstep(contact*.43,contact+.06,face)
			if longitudinal<.001 and upslope<.0001:continue
			var hash_id:=(x*48619)^(z*69763)
			hash_id=(hash_id^(hash_id>>11))*16807
			var rough:=(((hash_id>>6)&1023)*(1./511.5)-1.)*aggregate
			var shoulder:=side+.022*rough
			var press:=longitudinal*(1.-smoothstep(shoulder*.64,shoulder+.057,dist))
			if bridging>0.:
				var bears:=smoothstep(w.reach*.14,w.reach,face)
				press*=1.-bridging*(1.-bears)*.92
			var rim:=longitudinal*(1.-smoothstep(.0,berm,absf(dist-(shoulder+.089+.028*rough))))
			var ridge:=0.
			if upslope>.0001 and local*signf(w.hub_speed)>0.:
				ridge=upslope*(1.-smoothstep(.0,.13,absf(face-contact-.067)))*(1.-smoothstep(side*.62,side+.09,dist))
			if press+rim+ridge<.003:continue
			var id:=tile(x,z)
			var page:=page_at(id,true)
			if not page:continue
			var a:=page.a
			var i:=offset(x,z)
			var h:=relief(a,i,clock)
			var old:=h
			var compaction:=a[i+PACK]
			var loose:=a[i+LOOSE]
			var tread:=1.
			if press>.01:
				# Chevron/shoulder imprint tied to actual wheel travel. It smears
				# when the tyre is locked or rotating faster than ground speed.
				var phase:=(w.slip_m+local-(1.-along)*rolling+dist*.86)*26.18
				tread+=.115*(1.-shear)*sin(phase)+rough*(.057+.063*shear)
				# Store patch coordinates, not world-aligned tyre stamps. Use
				# quadrature to interpolate continuously through phase wraps.
				if press>.095 and (travel>.0005 or slip>.1):
					var spin:=(w.slip_m+local-(1.-along)*rolling)*TAU
					a[i+AXIS]=clampf(.50+.41*cross_t/side,0.,1.)
					a[i+COS]=.5+.5*cos(spin)
					a[i+SIN]=.5+.5*sin(spin)
					a[i+PRINT]=minf(1.,press*1.62)*(1.-shear*.94)*smoothstep(.0,.018,m.depth)
				var target:=-minf(m.depth,(amount+maxf(-h,0.)*cut_bias)*tread)*press
				var settling:=minf(.0052,m.depth*.09)*minf(1.,travel*5.)*(1.-compaction)
				h=minf(h,lerpf(h,target,pull))-press*(cutting+settling)
				h=maxf(-m.depth,h)
				compaction=clampf(compaction+press*pass_dist*(.29*(1.-compaction)-.082*shear*m.clay),0.,1.)
				loose=clampf(loose+press*(dt*slip*.37*(1.-loose)-pass_dist*.21*loose),0.,1.)
			if (rim>0. or ridge>0.) and press<.28:
				var flow_side:=1.+.43*shear_sign*shear*signf(cross_t)
				var pile:=rim*amount*flow_side*(.42+m.sand*.27)*(.953+.486*rough)+ridge*.57
				var fresh:=maxf(0.,pile-maxf(0.,h))*pull+rim*cutting*.19
				if h<0.:fresh*=.14
				h+=minf(fresh,maxf(0.,minf(.108,m.depth*.62)-h))*(1.-press*3.3)
				loose=minf(1.,loose+fresh*6.)
			# Collapse only material that can still flow. Merely touching an
			# old shoulder with the edge of a tyre must not reset its whole
			# slump budget. Retain the fraction of loose soil left in situ.
			var pending:=a[i+FLOW]-(old-a[i])
			var kept:=minf(absf(old),absf(h)) if h*old>0. else .0
			var moved:=absf(h)-kept
			var fall:=.31 if h>0. else (.11+.18*(1.-press))*(1.-.68*compaction)
			a[i+FLOW]=pending*(kept/maxf(.000001,absf(old)))-signf(h)*moved*m.slump*fall
			a[i]=h
			a[i+RUT]=maxf(0.,-h)
			a[i+PACK]=compaction
			a[i+LOOSE]=loose
			a[i+WET]=maxf(a[i+WET],m.wet*clampf(press*.42+loose,.0,1.))
			a[i+FLUX]=clampf(a[i+FLUX]*.994+absf(h-old)*7.,0.,1.)
			if a[i+WET]+.35*a[i+FLUX]>.51:page.seepage=true
			if a[i+STAMP]==0.:page.ink.append(i)
			a[i+STAMP]=maxf(clock,.000001)
			page.dirty=true
			page.last_write=clock
			page.revision+=1
			edited+=1
			if shared:queue_cell(Vector2i(x,z))
