extends RefCounted
## Short-lived stem deformation, separate from the mass-conserving rut field.
## x,z are metres, times in seconds from WakeField, no timers on render frames.
const Ground=preload("res://scripts/roam/ground.gd")
const Wheel=preload("res://scripts/roam/contact.gd")
const Wake=preload("res://scripts/presentation/wake_field.gd")
const SIDE:=32
const PITCH:=.1
const WINDOW:=8
const CAP:=192
const RECOVER:=19.
const FLOW:=12
const STEP:=1.5
const MAX_CARS:=8
var pages:Dictionary={}
var contacts:Dictionary={}
var atlas:Image
var atlas_gpu:ImageTexture
var flow:Image
var flow_gpu:ImageTexture
var origin:=Vector2i(99999,99999)
var nodes:=PackedVector3Array()
var row:=0
var row_credit:=0.
var dirty:=true
var published:=-1.
var last_frame:=-1
var last_time:=-1.
var poses:=PackedVector4Array()
var sizes:=PackedVector4Array()
var enabled:=true

class Page:
	var values:=Image.create(SIDE,SIDE,false,Image.FORMAT_RGBAF)
	var touched:=-100.

class Track:
	var at:=Vector2.INF
	var generation:=-1
	var stamp:=-10.

func clear():
	pages.clear()
	contacts.clear()
	dirty=true
	published=-1.
	last_frame=-1
	last_time=-1.
	row=0
	row_credit=0.
	nodes.clear()

func _page(id:Vector2i,t:float)->Page:
	var tile:Page=pages.get(id)
	if not tile:
		if pages.size()>=CAP:
			var first:=t+1.
			var victim:=id
			for key:Vector2i in pages:
				if pages[key].touched<first:
					first=pages[key].touched
					victim=key
			pages.erase(victim)
		tile=Page.new()
		pages[id]=tile
	tile.touched=t
	return tile

static func recovery(age:float)->float:
	return 1.-smoothstep(.72,RECOVER,age)

func query(p:Vector2,t:float)->Color:
	var ix:=Vector2i((p/PITCH).floor())
	var tile:Page=pages.get(Vector2i(ix.x>>5,ix.y>>5))
	if not tile:return Color(0,0,0,0)
	var a:=tile.values.get_pixel(ix.x&31,ix.y&31)
	if a.a>0.:a.b/=a.a
	a.a*=recovery(t-a.b)
	return a

func _lay(a:Vector2,b:Vector2,dir:Vector2,radius:float,weight:float,t:float):
	var ab:=b-a
	var length2:=ab.length_squared()
	var reach:=Vector2.ONE*(radius+.061)
	var lo:=Vector2i(((a.min(b)-reach)/PITCH).floor())
	var hi:=Vector2i(((a.max(b)+reach)/PITCH).floor())
	var id:=Vector2i(99999,99999)
	var page:Page
	for z in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			var q:=(Vector2(x,z)+Vector2(.5,.5))*PITCH-a
			var r:=(q-ab*clampf(q.dot(ab)/maxf(.00001,length2),0.,1.)).length()
			var fill:=weight*(1.-smoothstep(radius-.045,radius+.058,r))
			if fill<.01:continue
			var key:=Vector2i(x>>5,z>>5)
			if id!=key:
				id=key
				page=_page(id,t)
			var old:=page.values.get_pixel(x&31,z&31)
			if old.a>0.:old.b/=old.a
			var old_weight:=old.a*recovery(t-old.b) if old.a>0. else 0.
			# Consecutive samples of the same patch refresh the hold.
			# Only a separate pass adds another dose.
			var add:=old_weight*.59*fill if t-old.b>.28 else .0
			var amount:=clampf(maxf(old_weight,fill)+add,0.,1.)
			var vector:=dir
			if old_weight>fill and t-old.b<.28:vector=Vector2(old.r,old.g)
			page.values.set_pixel(x&31,z&31,Color(vector.x,vector.y,t*amount,amount))
	dirty=true

func stamp(car:NativeVehicle,t:float):
	if not enabled:return
	var serial:=int(car.get_meta("visual_placement",0))
	var uid:=car.get_instance_id()
	var heading:=Vector2(car.forward.x,car.forward.z)
	for w:Wheel in car.wheels:
		var patch:=w.patch
		var token:=Vector2i(uid&0x7fffffff,w.index)
		var prev:Track=contacts.get(token)
		if not prev:
			prev=Track.new()
			contacts[token]=prev
		# Decks and tunnel liners are hard beds at a different elevation.
		if w.normal<.06 or w.load_n<48. or patch.kind<=Ground.CONCRETE or patch.kind==Ground.SAND or patch.kind==Ground.GRAVEL or patch.water>.35:
			prev.at=Vector2.INF
			continue
		var pt:=patch.at
		var start:=prev.at
		var gap:=t-prev.stamp
		if prev.generation!=serial or gap<0. or gap>.235 or start.distance_squared_to(pt)>6.25:start=pt
		elif gap<.115 and start.distance_squared_to(pt)<.000529:continue
		var travel:=pt-start
		var dir:=travel.normalized() if travel.length_squared()>.00001 else heading*(-1. if car.forward_speed<-.01 else 1.)
		var slip:=w.direction*w.slip_speed+w.direction.orthogonal()*w.sideways
		dir=(dir+slip.limit_length(8.)*.076).normalized()
		var weight:=clampf(.78*sqrt(w.normal/maxf(.1,w.rest))+.014*slip.length(),.1,.97)
		_lay(start,pt,dir,w.width*.5,weight,t)
		prev.at=pt
		prev.generation=serial
		prev.stamp=t
	if contacts.size()>64:
		for key in contacts.keys():
			if t-contacts[key].stamp>2.:contacts.erase(key)

func _publish(center:Vector2,t:float):
	var corner:=Vector2i((center/(SIDE*PITCH)).floor())-Vector2i.ONE*(WINDOW>>1)
	if corner==origin and (not dirty or t-published<.029):return
	origin=corner
	published=t
	atlas.fill(Color(0,0,0,0))
	for key:Vector2i in pages.keys():
		var tile:Page=pages[key]
		if t-tile.touched>RECOVER:
			pages.erase(key)
			continue
		var p:=key-origin
		if p.x<0 or p.y<0 or p.x>=WINDOW or p.y>=WINDOW:continue
		atlas.blit_rect(tile.values,Rect2i(0,0,SIDE,SIDE),p*SIDE)
	atlas_gpu.update(atlas)
	dirty=false

func _flow(center:Vector2,air:Wake):
	# A rotating slice of a world-locked circular texture. On reassignment
	# ignore stale taps instead of dragging the whole field along with the car.
	if nodes.is_empty():
		nodes.resize(FLOW*FLOW)
		nodes.fill(Vector3(INF,INF,-1.))
		flow.fill(Color(0,0,0,0))
	var box:=Vector2i((center/STEP).floor())-Vector2i.ONE*(FLOW>>1)
	var age:=maxf(0.,air.time-last_time)
	# 60 rows/s, amortised across both high and low render rates.
	# Skip invisible corners outside the shader blending radius.
	row_credit=minf(FLOW,row_credit+age*60.)
	var count:=FLOW if last_time<0. else int(row_credit+.0001)
	if not count:return
	row_credit=maxf(0.,row_credit-count)
	for i in count:
		var z:=box.y+posmod(row-box.y,FLOW)
		for j in FLOW:
			var x:=box.x+j
			var col:=posmod(x,FLOW)
			var ix:=row*FLOW+col
			var location:=Vector2(x,z)*STEP
			if location.distance_squared_to(center)>90.25:continue
			var p:=Vector3(location.x,air.terrain.field_height(location)+.52,location.y)
			var speed:=air.velocity(p)
			var node:=nodes[ix]
			if node.x==x and node.y==z:
				var prior:=flow.get_pixel(col,row)
				speed=Vector3(prior.r,0.,prior.g).lerp(speed,1.-exp(-10.*(air.time-node.z)))
			nodes[ix]=Vector3(x,z,air.time)
			flow.set_pixel(col,row,Color(speed.x,speed.z,x,z))
		row=(row+1)%FLOW
	flow_gpu.update(flow)

func present(car:NativeVehicle,air:Wake,leaves:Array[ShaderMaterial],stems:Array[ShaderMaterial]):
	if not enabled or not air or not air.terrain or air.frame==last_frame:return
	if air.time<last_time:clear()
	if not atlas:
		atlas=Image.create(SIDE*WINDOW,SIDE*WINDOW,false,Image.FORMAT_RGBAF)
		atlas_gpu=ImageTexture.create_from_image(atlas)
		flow=Image.create(FLOW,FLOW,false,Image.FORMAT_RGBAH)
		flow_gpu=ImageTexture.create_from_image(flow)
		poses.resize(MAX_CARS)
		sizes.resize(MAX_CARS)
	var center:=Vector2(car.pos.x,car.pos.z)
	_publish(center,air.time)
	_flow(center,air)
	last_time=air.time
	last_frame=air.frame
	var n:=0
	for b:Wake.Body in air.live:
		if n>=MAX_CARS:break
		if b.pos.distance_squared_to(car.pos)>484.:continue
		poses[n]=Vector4(b.pos.x,b.pos.z,b.nose.x,b.nose.z)
		sizes[n]=Vector4(b.width,b.length,b.pos.y,1. if b.dir.dot(b.nose)>=0. else -1.)
		n+=1
	var sky:=Vector4(air.background.x,air.background.z,air.time,float(air.fixed))
	for m in leaves:m.set_shader_parameter("breeze_frame",sky)
	for m in stems:
		m.set_shader_parameter("downwash",flow_gpu)
		m.set_shader_parameter("press_field",atlas_gpu)
		m.set_shader_parameter("press_rect",Vector3(origin.x*SIDE*PITCH,origin.y*SIDE*PITCH,1./(SIDE*WINDOW*PITCH)))
		m.set_shader_parameter("bends",poses)
		m.set_shader_parameter("bounds_m",sizes)
		m.set_shader_parameter("bend_count",n)
		m.set_shader_parameter("bonnet",Vector4(car.spec.body.W*.5,car.spec.body.L*.5,car.ride_y,1.))
