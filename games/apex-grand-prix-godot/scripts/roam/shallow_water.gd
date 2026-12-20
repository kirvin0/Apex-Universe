extends RefCounted
## Local staggered shallow-water patch. Cell centres are fixed to the world.
## A face stores swept depth per solve, not a velocity applied twice to beds.
const Ground=preload("res://scripts/roam/ground.gd")
const N:=24
const PITCH:=.375
const DT:=1./30.
const SCALE:=9.81*DT*DT/(PITCH*PITCH)
const HALF:=Vector2i(N/2,N/2)

class Cell:
	var bed:=0.
	var at:=Vector2.ZERO
	var bottom:=0.
	var depth:=0.
	var rest:=0.
	var dx:=0.
	var dz:=0.
	var delta:=0.
	var silt:=0. # sediment column in equivalent metres
	var incoming:=0.
	var foam:=0.
	var wet:=.0
	var sponge:=1.
	var head:=0.
	var correction:=0.
	var active_bed:=false
	var fixed_survey:=false
	var outcrop:=0.

var cells:Array[Cell]=[]
var _other:Array[Cell]=[]
var start:=Vector2i(-200000,-200000)
var generation:=-1
var revision:=0
var active:=false
var vacant:=0.
var _time:=0.
var _sample:=Ground.BedSample.new()
# Fixed samples only. No cached ruts, mass, deck selection or wave state.
var _survey:Dictionary[Vector2i,Cell]={}
var _survey_start:=Vector2i.ZERO
var _survey_row:=N
var _survey_until:=0.
var _events:Array[Vector4]=[]
var turns:=0
var runoff:=.0
var influx:=.0
var pixels:=PackedFloat32Array()

func _init()->void:
	cells.resize(N*N)
	_other.resize(N*N)
	pixels.resize(N*N*4)

func reset()->void:
	active=false
	start=Vector2i(-200000,-200000)
	_events.clear()
	_survey.clear()
	_survey_row=N
	_survey_until=.0
	pixels.fill(.0)
	revision+=1
	vacant=.0
	_time=.0
	influx=.0
	runoff=.0

func volume()->float:
	var amount:=.0
	for c in cells:
		if c:amount+=c.depth
	return amount*PITCH*PITCH

# At a fixed grid location the baked terrain and exposed stone are immutable.
# Only the displaced surface is evaluated every solve. A multi-level bridge
# may change which deck is active, so it always uses the complete query.
func _surface(world,c:Cell)->float:
	if not c.fixed_survey:return world.height(c.at)
	var cut:float=world.ruts.delta(c.at)
	return c.bed+(maxf(c.outcrop,cut) if c.outcrop>0. else cut)

func _bed(world,key:Vector2i)->Cell:
	var c:=Cell.new()
	c.at=Vector2(key)*PITCH
	c.bed=world.base_height(c.at)
	world.base_material(c.at,_sample)
	c.rest=_sample.water
	c.active_bed=_sample.depth>.0
	c.fixed_survey=world.static_water_bed(c.at)
	if c.fixed_survey:c.outcrop=world.exposure(c.at)
	return c

# Spread the first 576 static samples across the approach to a waterline.
# Misses (turns, teleport, variable decks) use the ordinary synchronous path.
func _approach(world,pos:Vector2,velocity:Vector2)->void:
	if _survey_row>=N:
		if world.seconds<_survey_until or velocity.length_squared()<1.:return
		_survey_until=world.seconds+.1
		var target:=pos+velocity*.38
		world.base_material(target+velocity.normalized()*1.8,_sample)
		if _sample.water<=.0005:return
		_survey_start=Vector2i((target/PITCH).round())-HALF
		_survey.clear()
		_survey_row=0
	for y in range(_survey_row,_survey_row+2):
		for x in N:
			var key:=_survey_start+Vector2i(x,y)
			var c:=_bed(world,key)
			if c.fixed_survey:_survey[key]=c
	_survey_row+=2

func shift(world,p:Vector2)->void:
	var corner:=Vector2i((p/PITCH).round())-HALF
	if start==corner:return
	var d:=corner-start
	for y in N:
		for x in N:
			var j:=x+y*N
			var u:=x+d.x
			var v:=y+d.y
			var c:Cell
			if u>=0 and v>=0 and u<N and v<N:
				c=cells[u+v*N]
			else:
				var key:=corner+Vector2i(x,y)
				c=_survey.get(key) if not _survey.is_empty() else null
				if not c:c=_bed(world,key)
				c.bottom=_surface(world,c)
				c.depth=maxf(.0,c.rest+c.bed-c.bottom) if c.rest>.0 else .0
				influx+=c.depth*PITCH*PITCH
			c.sponge=.49+.51*smoothstep(.0,3.,mini(mini(x,N-1-x),mini(y,N-1-y)))
			_other[j]=c
			if x-d.x<0 or y-d.y<0 or x-d.x>=N or y-d.y>=N:
				if cells[j]:runoff+=cells[j].depth*PITCH*PITCH
	var swap:=cells
	cells=_other
	_other=swap
	start=corner
	active=true
	if not _survey.is_empty():_survey.clear()
	_survey_row=N

# Hydrostatic reconstruction over the higher bed blocks flow over dry
# ridges. Each of four faces can remove at most 22% of its donor; no
# negative volumes. At rest an uneven bed has exactly zero head gradient.
func _face(a:Cell,b:Cell,prev:float)->float:
	var shelf:=maxf(a.bottom,b.bottom)
	var ha:=maxf(.0,a.head-shelf)
	var hb:=maxf(.0,b.head-shelf)
	if ha+hb<.000002:return .0
	var mobile:=minf(.95,(ha+hb)*.5)
	var f:=(prev*(.74+.225*smoothstep(.0,.11,mobile))+(ha-hb)*mobile*SCALE)*minf(a.sponge,b.sponge)
	f=clampf(f,-.22*hb,.22*ha)
	if absf(f)<.00000001:return .0
	var donor:=a if f>.0 else b
	var carried:=f*minf(1.,donor.silt/maxf(.000001,donor.depth))
	a.delta-=f
	b.delta+=f
	a.incoming-=carried
	b.incoming+=carried
	return f

func solve(world,centre:Vector2)->void:
	for c in cells:
		if c.active_bed and (c.at.distance_squared_to(centre)<10. or c.bottom!=c.bed):
			c.bottom=_surface(world,c)
		c.head=c.bottom+c.depth
	for y in N:
		for x in N:
			var j:=x+y*N
			var c:=cells[j]
			c.dx=_face(c,cells[j+1],c.dx) if x<N-1 else .0
			c.dz=_face(c,cells[j+N],c.dz) if y<N-1 else .0
	for j in cells.size():
		var c:=cells[j]
		c.depth=maxf(.0,c.depth+c.delta)
		c.silt=clampf((c.silt+c.incoming)*.987,.0,c.depth)
		c.wet=maxf(smoothstep(.0008,.015,c.depth),c.wet*.996)
		c.foam=maxf(c.foam*.927,smoothstep(.021,.08,absf(c.delta))*smoothstep(.0,.085,c.depth))
		c.delta=.0
		c.incoming=.0
		# Disturbance relative to the existing high-resolution hydrostatic
		# reconstruction, not another layer added on top of it.
		var head:=maxf(.0,c.rest+c.bed-c.bottom) if c.rest>.0 else .0
		c.correction=c.depth-head
		pixels[j*4]=c.correction
		pixels[j*4+1]=c.silt/maxf(.001,c.depth)
		pixels[j*4+2]=c.foam
		pixels[j*4+3]=c.wet
	revision+=1
	turns+=1

func pulse(at:Vector2,direction:Vector2,energy:float,mud:float)->void:
	var uv:=Vector2i((at/PITCH).round())-start
	if uv.x<1 or uv.y<1 or uv.x>=N-1 or uv.y>=N-1:return
	var j:=uv.x+uv.y*N
	var c:=cells[j]
	if c.depth<.0005 or energy<.0001:return
	var q:=minf(.15,c.depth*.21)*minf(1.,energy)
	# Opposing edge velocities excavate a trough. Directional bias moves
	# the high side towards the bow and outboard shoulder, including reverse.
	c.dx+=q*(.65+.54*direction.x)
	c.dz+=q*(.65+.54*direction.y)
	cells[j-1].dx-=q*(.65-.54*direction.x)
	cells[j-N].dz-=q*(.65-.54*direction.y)
	c.silt=minf(c.depth,c.silt+mud*q*1.95)
	c.foam=maxf(c.foam,minf(1.,energy*.92))

func advance(world,car,dt:float)->void:
	if generation!=world.ruts.generation:
		reset()
		generation=world.ruts.generation
	_time+=dt
	if _time+.000001<DT:return
	_time=maxf(.0,_time-DT)
	var pos:=Vector2(car.pos.x,car.pos.z)
	var near:=false
	for w in car.wheels:
		if w.patch.base_water>.0005:near=true
	if near:vacant=.0
	elif not active:
		_approach(world,pos,Vector2(car.vx,car.vz))
		return
	else:
		vacant+=DT
		if vacant>4.5 or (Vector2(start+HALF)*PITCH).distance_squared_to(pos)>60.:
			reset()
			return
	if near:shift(world,pos)
	for k in range(_events.size()-1,-1,-1):
		var spot:=_events[k]
		if spot.z<=world.seconds:
			pulse(Vector2(spot.x,spot.y),Vector2.ZERO,spot.w,.0)
			_events.remove_at(k)
	for w in car.wheels:
		var s:Ground.Patch=w.patch
		if s.water<.001 or w.load_n<45.:continue
		var lateral:=Vector2(w.direction.y,-w.direction.x)
		var v:Vector2=w.direction*w.hub_speed+lateral*w.sideways-s.flow
		var speed:=v.length()
		var outward:=lateral*signf(w.x)
		var axis:Vector2=(v+.53*speed*outward-w.direction*w.slip_speed*.28).normalized()
		var energy:=minf(1.,(speed+.33*absf(w.slip_speed))*.114)*minf(1.,w.width/PITCH*1.32)*s.coverage
		pulse(s.at,axis,energy,.035+.85*s.clay+.25*s.sand)
		if energy>.4 and (turns+w.index)%5==0 and _events.size()<32:
			var drop:Vector2=s.at+outward*(.42+.85*energy)-v*.064
			_events.append(Vector4(drop.x,drop.y,world.seconds+.21,energy*.11))
	if car.immersion>.002 and car.speed>.1:
		var axis:=Vector2(car.vx,car.vz).normalized()
		var bow:Vector2=pos+axis*(car.spec.body.L*.38)
		for j in [-1,0,1]:
			pulse(bow+Vector2(axis.y,-axis.x)*(.58*j),axis,minf(1.,car.immersion*car.speed),.0)
	solve(world,pos)

func sample(s:Ground.Patch)->void:
	if not active:return
	var u:=s.at/PITCH-Vector2(start)
	if u.x<.0 or u.y<.0 or u.x>=N-1 or u.y>=N-1:return
	var x:=int(u.x)
	var y:=int(u.y)
	var mask:=smoothstep(.0,2.,minf(minf(u.x,u.y),minf(N-1.-u.x,N-1.-u.y)))
	var correction:=.0
	for dy in 2:
		for dx in 2:
			var c:=cells[x+dx+(y+dy)*N]
			var k:=(u.x-x if dx else 1.-u.x+x)*(u.y-y if dy else 1.-u.y+y)*mask
			correction+=k*c.correction
			s.flow+=Vector2(c.dx,c.dz)*k*PITCH/(DT*maxf(.03,c.depth))
			s.suspended+=k*c.silt/maxf(.001,c.depth)
			s.wet=maxf(s.wet,c.wet*k)
	var before:=smoothstep(.001,.036,s.water)
	s.water=maxf(.0,s.water+correction)
	s.grip*=(1.-.17*smoothstep(.001,.036,s.water))/(1.-.17*before)
	s.kind=Ground.WATER if s.water>.012 else s.ground
