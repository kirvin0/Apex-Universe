extends RefCounted
## Broad phase reuses the loaded Blackstone cells. This replaces (never
## follows) the old push_out, five-disc solver and centreline yaw snap.
const Hull=preload("res://scripts/driving/physics/shell.gd")
const Impulse=preload("res://scripts/driving/physics/impact.gd")
const Volumes=preload("res://scripts/roam/obstacles.gd")
const SURFACES:=["metal","wood","concrete","rail","concrete","concrete"]

static func facing(c)->Vector2:
	return Vector2(c.forward.x,c.forward.z)

static func position(c)->Vector2:
	return Vector2(c.pos.x,c.pos.z)

static func move(c,point:Vector2,heading:float)->void:
	c.pos.x=point.x
	c.pos.z=point.y
	c.yaw=heading
	c.refresh_frames()

static func advance(c,dt:float)->void:
	if c.ghost:return
	var center:=Impulse.centre(c)+Vector2(c.vx,c.vz)*dt
	c.yaw=wrapf(c.yaw+c.omega*dt,-PI,PI)
	c.refresh_frames()
	var point:Vector2=center-facing(c)*c.dynamics.shell.offset
	c.pos.x=point.x
	c.pos.z=point.y

static func travel(c)->float:
	var d=c.dynamics
	if c.ghost or not d.started:return 0.
	return position(c).distance_to(d.start)+absf(angle_difference(d.heading,c.yaw))*d.shell.radius

static func sample_time(c,p:Vector2,angle:float,t:float)->void:
	var d=c.dynamics
	if c.ghost or not d.started or d.consumed>=1.:return
	var u:=clampf((t-d.consumed)/(1.-d.consumed),0.,1.)
	move(c,d.start.lerp(p,u),lerp_angle(d.heading,angle,u))

static func pair(a,b,first:bool,dt:float)->bool:
	if a.ghost and b.ghost:return false
	var da=a.dynamics
	var db=b.dynamics
	var pa:=position(a)
	var pb:=position(b)
	var range_m:float=da.shell.radius+db.shell.radius
	var stride:=travel(a)+travel(b) if first else 0.
	if pa.distance_squared_to(pb)>pow(range_m+minf(stride,6.),2.):return false
	if a.ghost:da.height=a.pos.y
	if b.ghost:db.height=b.pos.y
	var floor_y:=maxf(da.height+da.low,db.height+db.low)
	var roof_y:=minf(da.height+da.high,db.height+db.high)
	if floor_y>=roof_y:return false
	var y:=clampf(.5*(da.height+da.shell.cg+db.height+db.shell.cg),floor_y,roof_y)
	var ha:float=a.yaw
	var hb:float=b.yaw
	# Interpolate heading too. A reset is not a sweep across the map.
	var from_t:=maxf(da.consumed,db.consumed)
	var steps:=clampi(ceili(stride/.35),1,24) if stride<6. and from_t<1. else 1
	for k in range(1,steps+1):
		var t:=lerpf(from_t,1.,float(k)/steps)
		if steps>1:
			sample_time(a,pa,ha,t)
			sample_time(b,pb,hb,t)
		var hit:=Hull.separate(da.shell.polygon(position(a),facing(a),da.lean,y-da.height),
			db.shell.polygon(position(b),facing(b),db.lean,y-db.height),Hull.SKIN if first and k==steps else 0.)
		if hit.is_empty():continue
		if hit.depth<=0. and not (da.touching("car:"+str(b.nid),hit.n) or db.touching("car:"+str(a.nid),-hit.n)):continue
		var rubber:=at_wheel(a,hit.p,hit.n) and at_wheel(b,hit.p,-hit.n)
		Impulse.solve(a,b,hit,"rubber" if rubber else "car",y,"")
		# A third car may only see the remainder of this motion, never
		# a second replay of the distance travelled before the first hit.
		for c in [a,b]:
			if c.ghost:continue
			c.dynamics.consumed=t
			c.dynamics.start=position(c)
			c.dynamics.heading=c.yaw
			if k<steps:advance(c,dt*(1.-t))
		return hit.depth>0.
	return false

static func at_wheel(c,p:Vector2,n:Vector2)->bool:
	var delta:=p-position(c)
	var axis:=facing(c)
	return absf(axis.dot(n))<.45 and absf(absf(axis.dot(delta))-c.phys.wb*.5)<c.spec.body.wheelR

static func group(cars:Array,dt:float)->void:
	# Bounded projected impulses for a pile-up. Restitution only on first
	# approach. Repeated constraints in the same tick share a single event.
	for iteration in 5:
		var changed:=false
		for i in cars.size():
			var a=cars[i]
			for j in range(i+1,cars.size()):
				var b=cars[j]
				if absf(a.pos.x-b.pos.x)>11. or absf(a.pos.z-b.pos.z)>11.:continue
				if pair(a,b,iteration==0,dt):
					changed=true
					for c in [a,b]:
						if not c.ghost and not c.dynamics.free_drive:edge(c)
		if not changed:break

static func edge(c)->void:
	var road=c.track
	c.surface=road.project(c.pos.x,c.pos.z,c.surface.index)
	var d=c.dynamics
	var s:Dictionary=c.surface
	if absf(s.lateral)+d.shell.radius<road.apron:return
	var side:=signf(s.lateral)
	var n:=-side*Vector2(road.rx[s.index],road.rz[s.index]).normalized()
	var p:=position(c)
	var pts:PackedVector2Array=d.shell.polygon(p,facing(c),d.lean)
	var face:=Hull.feature(pts,n)
	var overlap:float=absf(s.lateral)+p.dot(n)-face.x-road.apron
	if overlap<=0. and (overlap<=-Hull.SKIN or not d.touching("edge"+str(side),n)):return
	var point:=n*face.x+Vector2(-n.y,n.x)*(.5*(face.y+face.z))
	var kind:=str(road.get("material")) if "material" in road else "concrete"
	if not Impulse.MATERIALS.has(kind):kind="concrete"
	d.consumed=1.
	Impulse.solve(c,null,{"p":point,"depth":overlap,"n":n,"lo":face.y,"hi":face.z},kind,d.height+minf(.50,d.shell.cg),"edge"+str(side))
	c.surface=road.project(c.pos.x,c.pos.z,c.surface.index)

static func kerb(field,p:Vector2,h:float,tyre_r:float)->float:
	# Low props go exclusively into the tyre height. The sill solver only
	# sees a barrier above this step. No second wheel collider.
	if not ("obstacles" in field):return h
	var grid=field.obstacles
	if grid.spans.is_empty():return h
	var q:=Volumes.cell(p)
	var heights:PackedFloat32Array=grid.shapes
	var surface:=h
	for i in range(grid.spans[q],grid.spans[q+1]):
		var a:int=grid.offsets[i]
		var y:=heights[a+5]
		if y<=h or y>h+.43*tyre_r or heights[a+4]>h+.02:continue
		var delta:=p-Vector2(heights[a],heights[a+1])
		var right:=Vector2(heights[a+6],heights[a+7])
		if absf(delta.dot(right))<=heights[a+2] and absf(right.cross(delta))<=heights[a+3]:
			surface=maxf(surface,y)
	return surface

static func obstacle(c,grid,p:Vector2,f:Vector2)->Dictionary:
	if grid.spans.is_empty():return {}
	var d=c.dynamics
	var s:PackedFloat32Array=grid.shapes
	var q:=Volumes.cell(p)
	var depth:=-Hull.SKIN
	var best:Dictionary={}
	for i in range(grid.spans[q],grid.spans[q+1]):
		var a:int=grid.offsets[i]
		var lower:float=maxf(d.height+d.low,s[a+4])
		var upper:float=minf(d.height+d.high,s[a+5])
		if upper<=lower:continue
		var origin:=Vector2(s[a],s[a+1])
		var w:=s[a+2]
		var l:=s[a+3]
		var delta:=p-origin
		var bound:float=d.shell.radius
		if delta.length_squared()>pow(maxf(w,l)*1.415+bound,2):continue
		var kind:=int(s[a+8])
		var round_shape:=kind==Volumes.TREE or kind==Volumes.ROCK
		var x:=Vector2(s[a+6],s[a+7])
		if not round_shape:
			if absf(x.dot(delta))>w+bound or absf(x.cross(delta))>l+bound:continue
			if s[a+5]<=d.ground+.43*c.spec.body.wheelR and s[a+4]<=d.ground+.02:continue
		var hull:PackedVector2Array=d.shell.polygon(p,f,d.lean,lower-d.height)
		var hit:Dictionary
		if round_shape:hit=Hull.post(hull,origin,w)
		else:hit=Hull.separate(hull,Hull.box(origin,x*w,Vector2(-x.y,x.x)*l),Hull.SKIN)
		if hit.is_empty():continue
		if hit.depth<=0. and not d.touching("wall/"+SURFACES[kind],hit.n):continue
		# Join coplanar runs before choosing the lever arm. A seam between
		# two rail sections is not a new impact on a bumper corner.
		if kind==Volumes.RAIL and best.get("mat","")=="rail" and absf(hit.depth-depth)<.0006 and best.n.dot(hit.n)>.999999:
			if hit.lo<=best.hi+.025 and hit.hi>=best.lo-.025:
				best.lo=minf(best.lo,hit.lo)
				best.hi=maxf(best.hi,hit.hi)
				var tangent:=Vector2(-best.n.y,best.n.x)
				best.p+=tangent*(.5*(best.lo+best.hi)-tangent.dot(best.p))
				depth=maxf(depth,hit.depth)
				best.depth=depth
				continue
		if hit.depth<=depth:continue
		# Use the centre of the overlapping bumper band where possible.
		hit.y=clampf(d.height+minf(.50,d.shell.cg),lower,upper)
		hit.mat=SURFACES[kind]
		hit.key="post"+str(a) if round_shape else "wall/"+hit.mat
		best=hit
		depth=hit.depth
	return best

static func cliff(c,p:Vector2,f:Vector2)->Dictionary:
	var d=c.dynamics
	var road=c.track
	var best:Dictionary={}
	var depth:=0.
	var right:=Vector2(-f.y,f.x)
	# Vertical terrain cuts aren't part of the building/vegetation grids.
	for z:float in [-d.shell.tail+.06,0.,d.shell.nose-.06]:
		var base:=p+z*f
		var plane:float=d.height+d.low+.12-z*sin(d.tilt)
		for x:float in [-d.shell.width*.93,0.,d.shell.width*.93]:
			var sample:=base+right*x
			var intrusion:float=road.field_height(sample)-plane+x*sin(d.lean)
			if intrusion<=0.:continue
			var dx:=Vector2(.23,0.)
			var dz:=Vector2(0.,.23)
			var grad:=Vector2(road.field_height(sample+dx)-road.field_height(sample-dx),
				road.field_height(sample+dz)-road.field_height(sample-dz))/.46
			var steep:=grad.length()
			if steep<.88:continue
			var n:=-grad/steep
			var pen:=minf(.65,intrusion/steep)
			if pen<depth or Vector2(c.vx,c.vz).dot(n)>.06:continue
			if not best.is_empty() and absf(pen-depth)<.0002 and n.dot(best.n)>.99:
				best.p=(best.first+sample)*.5
				continue
			depth=pen
			best={"n":n,"p":sample,"first":sample,"depth":depth,"mat":"soil","y":d.height+d.shell.cg,"key":"bank"}
	return best

static func world(c)->void:
	var road=c.track
	var d=c.dynamics
	var finish:=position(c)
	var angle:float=c.yaw
	var length:=travel(c)
	var steps:=clampi(ceili(length/.32),1,18) if length<5.7 else 1
	var struck:=false
	for k in range(1,steps+1):
		if struck:advance(c,d.dt/steps)
		elif steps>1:
			var t:=float(k)/steps
			move(c,d.start.lerp(finish,t),lerp_angle(d.heading,angle,t))
		for iteration in 3:
			var p:=position(c)
			var f:=facing(c)
			var hit:Dictionary={}
			if d.solids:
				hit=obstacle(c,road.obstacles,p,f)
				if road.obstacles.landscape:
					var other:=obstacle(c,road.obstacles.landscape,p,f)
					if not other.is_empty() and (hit.is_empty() or other.depth>hit.depth):hit=other
			if hit.is_empty() and d.banks:hit=cliff(c,p,f)
			if hit.is_empty() and maxf(absf(p.x),absf(p.y))+d.shell.radius>road.extent:
				var inward:Vector2=-Vector2(signf(p.x),0.) if absf(p.x)>absf(p.y) else -Vector2(0.,signf(p.y))
				var face:=Hull.feature(d.shell.polygon(p,f,d.lean),inward)
				if -face.x>road.extent:
					hit={"n":inward,"p":inward*face.x+Vector2(-inward.y,inward.x)*(.5*(face.y+face.z)),
						"depth":-face.x-road.extent,"mat":"soil","key":"edge","y":d.height+d.shell.cg}
			if hit.is_empty():break
			Impulse.solve(c,null,hit,hit.mat,hit.y,hit.key)
			struck=true
			if hit.depth<=0.:break
