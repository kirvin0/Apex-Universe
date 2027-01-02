extends RefCounted
## Planar swept separating axes. Unit vectors in metres, road y is the floor
## (not the bridge above), impulse in Ns, positive normal toward the first car.
const Hull=preload("res://scripts/driving/physics/shell.gd")

static func player(car,solid:bool)->Dictionary:
	var f:=Vector2(car.forward.x,car.forward.z).normalized()
	var h:Array=Hull.HULLS.get(car.spec.id,[car.spec.body.L*.5,car.spec.body.L*.5,car.spec.body.W*.5,1.5])
	var shift:Vector2=f*((h[1]-h[0])*.5)
	return {"id":1,"pos":car.pos+Vector3(shift.x,0,shift.y),"dir":f,"width":2.*h[2],"length":h[0]+h[1],
		"height":h[3],"vel":Vector2(car.vx,car.vz),"omega":car.omega,"mass":car.dynamics.mass,
		"inertia":car.dynamics.yaw_inertia,"solid":solid,"shift":shift,"trial":not solid}

static func flat(p:Vector3)->Vector2:
	return Vector2(p.x,p.z)

static func support(a:Dictionary,n:Vector2)->float:
	var f:Vector2=a.dir
	return .5*(absf(f.dot(n))*a.length+absf(f.cross(n))*a.width)

# Hysteresis for damage only. A small bounce while locked bumper to
# bumper must not create another collision event or expand either hull.
static func still_close(a:Dictionary,b:Dictionary,dt:float)->bool:
	var p:Vector2=flat(a.pos-b.pos)+a.vel*dt
	for n:Vector2 in [a.dir,a.dir.orthogonal(),b.dir,b.dir.orthogonal()]:
		if absf(p.dot(n))>support(a,n)+support(b,n)+.12:return false
	return true

# Guests have only a display pose and no mass/inertia. They can enforce
# the same swept boundary without manufacturing a second crash impulse.
static func boundary(a:Dictionary,b:Dictionary,dt:float,lead:=.0)->Dictionary:
	var p:Vector2=flat(a.pos-b.pos)
	if p.length_squared()>121. or a.pos.y-b.pos.y>b.height-.12 or b.pos.y-a.pos.y>a.get("height",1.5)-.12:return {}
	# Traffic is already at the end of the fixed tick, the local vehicle
	# has yet to integrate. Sweep both over the same time interval.
	p+=a.vel*lead
	var v:Vector2=a.vel-b.get("vel",Vector2.ZERO)
	var entry:=-dt
	var exit:=0.
	var smallest:=-INF
	var normal:=Vector2.ZERO
	var axis:=Vector2.ZERO
	for n:Vector2 in [a.dir,a.dir.orthogonal(),b.dir,b.dir.orthogonal()]:
		var radius:=support(a,n)+support(b,n)
		var d:=p.dot(n)
		var gap:=absf(d)-radius
		if gap>smallest:
			smallest=gap
			axis=n*signf(d)
		var rate:=v.dot(n)
		if absf(rate)<.00001:
			if gap>0.:return {}
			continue
		var t:=-d/rate
		var w:=radius/absf(rate)
		if t-w>entry:
			entry=t-w
			normal=-signf(rate)*n
		exit=minf(exit,t+w)
		if exit<entry:return {}
	if normal.is_zero_approx():normal=axis
	if normal.is_zero_approx():normal=a.dir
	var depth:=support(a,normal)+support(b,normal)-p.dot(normal)
	if lead>0. and depth<0. and normal.dot(v)>=0.:return {}
	return {"n":normal,"delta":p+v*entry,"depth":maxf(.0,depth),"current":depth+a.vel.dot(normal)*lead}

static func sweep(a:Dictionary,b:Dictionary,dt:float,lead:=.0)->Dictionary:
	var face:=boundary(a,b,dt,lead)
	if face.is_empty():return {}
	var normal:Vector2=face.n
	var tangent:=normal.orthogonal()
	var delta:Vector2=face.delta
	var mid:=-support(a,normal)
	var edge:=support(a,tangent)
	var x:=-delta.dot(tangent)
	var r:=support(b,tangent)
	var contact:Vector2=normal*mid+tangent*((maxf(-edge,x-r)+minf(edge,x+r))*.5)
	var ra:=contact+Vector2(a.get("shift",Vector2.ZERO))
	var rb:=contact+delta
	var va:Vector2=a.vel-ra.orthogonal()*a.omega
	var vb:Vector2=b.vel-rb.orthogonal()*b.omega
	var rel:=va-vb
	var closing:=-normal.dot(rel)
	var mass:float=1./maxf(650.,a.mass)+1./b.mass
	var k:float=mass+pow(ra.cross(normal),2)/maxf(650.,a.inertia)+pow(rb.cross(normal),2)/b.inertia
	var j:=minf(59400.,maxf(.0,closing)*1.105/k)
	var friction:=clampf(-rel.dot(tangent)/(mass+pow(ra.cross(tangent),2)/maxf(a.inertia,650.)+pow(rb.cross(tangent),2)/b.inertia),-.24*j,.24*j)
	# Native history uses the relative velocity of the two contacting
	# points. A stopped car can be hit, while a nose-to-tail queue can have
	# high world velocity but almost no closing speed.
	return {"j":normal*j+tangent*friction,"n":normal,"ra":ra,"rb":rb,"before":rel,"speed":closing,
		"depth":minf(face.depth,1.4),"overlap":face.current}

static func packet(a:Dictionary,b:Dictionary,c:Dictionary)->Dictionary:
	var after:Vector2=c.before+c.j*(1./maxf(650.,a.mass)+1./b.mass)
	after-=c.ra.orthogonal()*(c.ra.cross(c.j)/maxf(a.inertia,650.))
	after-=c.rb.orthogonal()*(c.rb.cross(c.j)/b.inertia)
	var v:=[]
	for vector:Vector2 in [c.ra.limit_length(3.49),c.n,c.before,after,c.j]:
		v.append(roundi(vector.x*1000.))
		v.append(roundi(vector.y*1000.))
	var row:={"id":a.id,"other":b.id,"v":v,"offset":mini(540,roundi(c.depth*1000.*b.mass/(a.mass+b.mass)))}
	for key in ["q","placement","uid"]:
		if key in a:row[key]=a[key]
	return row

static func knock(b:Dictionary,j:Vector2,arm:Vector2,n:Vector2,depth:float):
	b.kick=(b.kick+j/b.mass).limit_length(36.)
	b.omega=clampf(b.omega+arm.cross(j)/b.inertia,-3.6,3.6)
	b.drift+=n*minf(depth,.26)
	b.damage=clampf(b.damage+maxf(.0,j.length()/b.mass-1.6)*.024,0.,1.)
	b.recover=maxf(b.recover,clampf(j.length()/b.mass*.15,.35,3.8))
	b.target=-1
	b.lane=roundi(b.lateral)
	b.brake_until=b.age+.36
