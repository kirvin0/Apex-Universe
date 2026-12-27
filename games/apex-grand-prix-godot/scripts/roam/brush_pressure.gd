extends RefCounted
## Each local crown has eight angular sectors at two heights. Spring state
## survives releases and cell swaps. No sampling readback and no net state.
const Wake=preload("res://scripts/presentation/wake_field.gd")
const SLOTS:=128
const FLEX:=[.95,.71,.88,1.,.72,.8]
var sheet:=Image.create(16,SLOTS,false,Image.FORMAT_RGBAH)
var texture:=ImageTexture.create_from_image(sheet)
var plants:Dictionary={}
var available:=PackedInt32Array()
var frame:=0
var stamp:=-1.
var previous:Dictionary={}
var uploads:=0
var peak:=0.
var axes:=PackedVector2Array()

class Root:
	var p:Vector2
	var h:float
	var y:float
	var slot:int
	var generation:int
	var flex:float
	var quiet:=true
	var angles:=PackedVector2Array()
	var speeds:=PackedVector2Array()

func _init():
	for i in SLOTS:available.append(SLOTS-1-i)
	for i in 8:axes.append(Vector2.from_angle(float(i)*TAU/8.))

func begin(_p:Vector2,jump:bool):
	frame+=1
	if jump:
		previous.clear()
		stamp=-1.
		for plant:Root in plants.values():available.append(plant.slot)
		plants.clear()
		sheet.fill(Color(0.,0.,0.,0.))
		texture.update(sheet)

func retain(key:int,p:Vector2,h:float,y:float,species:int)->int:
	var plant:Root=plants.get(key)
	if not plant:
		if available.is_empty():return -1
		plant=Root.new()
		plant.slot=available[available.size()-1]
		available.resize(available.size()-1)
		plant.angles.resize(16)
		plant.speeds.resize(16)
		plant.p=p
		plant.y=y
		plant.h=h
		plant.flex=FLEX[species]
		plants[key]=plant
	plant.generation=frame
	return plant.slot

func finish():
	var dirty:=false
	for key in plants.keys():
		var plant:Root=plants[key]
		if plant.generation==frame:continue
		if not plant.quiet:
			dirty=true
			sheet.fill_rect(Rect2i(0,plant.slot,16,1),Color(0.,0.,0.,0.))
		available.append(plant.slot)
		plants.erase(key)
	if dirty:texture.update(sheet)

func _obstacle(point:Vector2,y:float,b:Wake.Body,sweep:Vector2)->Vector2:
	if y<b.pos.y-.06 or y>b.pos.y+maxf(b.height,b.roof)+.16:return Vector2.ZERO
	var axis:=Vector2(b.nose.x,b.nose.z).normalized()
	var side:=Vector2(axis.y,-axis.x)
	var delta:=point-Vector2(b.pos.x,b.pos.z)
	# Closest pose along the swept bumper, with a clamped visual correction.
	var u:=clampf(-delta.dot(sweep)/maxf(.00001,sweep.length_squared()),0.,1.)
	delta+=sweep*u
	var x:=delta.dot(side)
	var z:=delta.dot(axis)
	# Keep the roof response between the pillars. Branches above the
	# bonnet pass over it, even when the same sector touches a window.
	var cabin:=1.-smoothstep(b.cabin_half*.67,b.cabin_half+.33,absf(z+.11))
	var top:=lerpf(maxf(b.bonnet,b.height),maxf(b.roof,b.height),cabin)
	var contact:=1.-smoothstep(top+.06,top+.16,y-b.pos.y)
	if contact<=0.:return Vector2.ZERO
	var dx:=absf(x)-b.width
	var dz:=absf(z)-b.length
	var amount:=1.-smoothstep(-.21,.19,maxf(dx,dz))
	if amount<=0.:return Vector2.ZERO
	var along:=clampf(sweep.dot(axis)*3.,-.27,.27)
	var flank:=smoothstep(-.38,.29,dx-dz)
	var nose:=signf(z)*(.97-.87*flank)+along
	var across:=signf(x+.00001)*(.29+.88*flank)
	return (side*across+axis*nose).normalized()*amount*contact

func step(air:Wake):
	if air.time==stamp:return
	var dt:=clampf(air.time-stamp,0.,.10) if stamp>=0. else .01667
	stamp=air.time
	if dt<=0.:return
	var sweeps:=PackedVector2Array()
	var now:Dictionary={}
	for b:Wake.Body in air.live:
		var p:=Vector2(b.pos.x,b.pos.z)
		var prev:Vector2=previous.get(b,p)
		var d:=p-prev
		if d.length_squared()>16.:d=Vector2.ZERO
		sweeps.append(d)
		now[b]=p
	previous=now
	var dirty:=false
	var near:=PackedInt32Array()
	for plant:Root in plants.values():
		near.clear()
		for i in sweeps.size():
			var b:Wake.Body=air.live[i]
			if plant.p.distance_squared_to(now[b])<pow(b.length+plant.h+1.+sweeps[i].length(),2.):near.append(i)
		if near.is_empty() and plant.quiet:continue
		var active:=false
		for sector in 16:
			var upper:=sector>=8
			var h:=plant.h*(.77 if upper else .32)
			var point:=plant.p+axes[sector%8]*plant.h*(.43 if upper else .27)
			var goal:=Vector2.ZERO
			for i in near:
				var push:=_obstacle(point,plant.y+h,air.live[i],sweeps[i])
				if push.length_squared()>goal.length_squared():goal=push
			var displacement:=plant.angles[sector]
			var velocity:=plant.speeds[sector]
			if goal==Vector2.ZERO and displacement==Vector2.ZERO and velocity==Vector2.ZERO:continue
			goal*=plant.flex
			# Analytic critical damping: a prompt attack and slower return.
			var rate:float=32. if goal!=Vector2.ZERO else (4.8 if upper else 3.45)
			var damping:=exp(-rate*dt)
			var offset:=displacement-goal
			var c:=velocity+rate*offset
			displacement=goal+(offset+c*dt)*damping
			velocity=(velocity-rate*c*dt)*damping
			if displacement.length_squared()+velocity.length_squared()*.04<.000001 and goal==Vector2.ZERO:
				displacement=Vector2.ZERO
				velocity=Vector2.ZERO
			else:active=true
			if not displacement.is_equal_approx(plant.angles[sector]):
				dirty=true
				sheet.set_pixel(sector,plant.slot,Color(displacement.x,displacement.y,0.,0.))
			peak=maxf(peak,displacement.length())
			plant.angles[sector]=displacement
			plant.speeds[sector]=velocity
		plant.quiet=not active
	if dirty:
		texture.update(sheet)
		uploads+=1
