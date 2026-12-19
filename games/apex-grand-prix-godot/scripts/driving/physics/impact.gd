extends RefCounted
## Planar contact at a known height above the road. World XZ, n from B to A.
## Roll/pitch enter the contact Jacobian too. Velocities are at CG, never at
## the model pivot. A ghost is kinematic (prescribed velocity, infinite mass).
# residual normal speed at low/moderate compression, at high speed, sliding mu.
const MATERIALS := {
	"concrete":[.14,.055,.34],"metal":[.17,.07,.23],"rail":[.22,.11,.18],
	"tyres":[.24,.13,.58],"wood":[.12,.06,.42],"soil":[.05,.015,.54],
	"car":[.16,.06,.31],"rubber":[.21,.09,.63]
}

static func centre(c)->Vector2:
	return Vector2(c.pos.x,c.pos.z)+Vector2(c.forward.x,c.forward.z)*c.dynamics.shell.offset

static func point_velocity(c,arm:Vector2,h:float)->Vector2:
	var d=c.dynamics
	return Vector2(c.vx-arm.y*c.omega,c.vz+arm.x*c.omega)+h*Vector2(
		c.forward.x*d.pitch_rate+c.right.x*d.roll_rate,
		c.forward.z*d.pitch_rate+c.right.z*d.roll_rate)

static func effective(c,arm:Vector2,h:float,n:Vector2)->float:
	if c.ghost:return 0.
	var d=c.dynamics
	var f:float=h*(n.x*c.forward.x+n.y*c.forward.z)
	var s:float=h*(n.x*c.right.x+n.y*c.right.z)
	var y:=arm.cross(n)
	return 1./d.mass+y*y/d.yaw_inertia+f*f/d.pitch_inertia+s*s/d.roll_inertia

static func apply(c,arm:Vector2,h:float,j:Vector2)->void:
	if c.ghost:return
	var d=c.dynamics
	c.vx+=j.x/d.mass
	c.vz+=j.y/d.mass
	c.omega+=arm.cross(j)/d.yaw_inertia
	d.pitch_rate+=h*(j.x*c.forward.x+j.y*c.forward.z)/d.pitch_inertia
	d.roll_rate+=h*(j.x*c.right.x+j.y*c.right.z)/d.roll_inertia

static func translate(c,n:Vector2,s:float)->void:
	c.pos.x+=n.x*s
	c.pos.z+=n.y*s

static func solve(a,b,hit:Dictionary,mat:String,y:float,key:String)->void:
	var n:Vector2=hit.n
	if n.is_zero_approx():return
	n=n.normalized()
	var p:Vector2=hit.p
	var tangent:=Vector2(-n.y,n.x)
	var params:Array=MATERIALS[mat]
	if b==null and hit.get("hi",0.)-hit.get("lo",0.)>.05:
		# Distributed pressure on a flat face can counter the friction
		# moment. Intersect the resultant through the CG with that face,
		# clamped to the actual supporting segment. Corners keep their arm.
		var mass_centre:=centre(a)
		var rel_arm:=p-mass_centre
		var slip:=point_velocity(a,rel_arm,y-a.dynamics.height-a.dynamics.shell.cg)
		var vt:=slip.dot(tangent)
		var ratio:=clampf(-vt/maxf(.001,-slip.dot(n)), -float(params[2]),float(params[2]))
		var cop:=clampf(mass_centre.dot(tangent)+ratio*rel_arm.dot(n),hit.lo,hit.hi)
		p+=tangent*(cop-p.dot(tangent))
	var ra:=p-centre(a)
	var rb:=p-centre(b) if b else Vector2.ZERO
	var ha:float=y-a.dynamics.height-a.dynamics.shell.cg
	var hb:float=y-b.dynamics.height-b.dynamics.shell.cg if b else 0.
	var rel:=point_velocity(a,ra,ha)
	if b:rel-=point_velocity(b,rb,hb)
	var vn:=rel.dot(n)
	var owner:String=("car:"+str(b.nid)) if b else key
	var fresh:bool=not (b.dynamics.touching("car:"+str(a.nid),-n) if a.ghost and b else a.dynamics.touching(owner,n))
	var j:=Vector2.ZERO
	if vn<-.00001:
		var inv:=effective(a,ra,ha,n)+(effective(b,rb,hb,n) if b else 0.)
		if inv<=0.:return
		# Hysteresis applies to restitution, never to the non-penetration impulse.
		var e:=lerpf(params[0],params[1],smoothstep(3.,21.,-vn))*smoothstep(.65,3.,-vn) if fresh else 0.
		var normal_impulse:=-(1.+e)*vn/inv
		j=n*normal_impulse
		apply(a,ra,ha,j)
		if b:apply(b,rb,hb,-j)
		# Recompute slip after the normal impulse. Oblique/off-centre
		# contacts couple these axes, using old slip can add energy.
		var now:=point_velocity(a,ra,ha)
		if b:now-=point_velocity(b,rb,hb)
		var inverse_t:=effective(a,ra,ha,tangent)+(effective(b,rb,hb,tangent) if b else 0.)
		var cap:float=params[2]*normal_impulse
		var jt:=tangent*clampf(-now.dot(tangent)/inverse_t,-cap,cap)
		apply(a,ra,ha,jt)
		if b:apply(b,rb,hb,-jt)
		j+=jt
	var after:=point_velocity(a,ra,ha)
	if b:after-=point_velocity(b,rb,hb)
	# Split position correction cannot feed spring energy or change velocity.
	var ia:float=0. if a.ghost else 1./a.dynamics.mass
	var ib:float=1./b.dynamics.mass if b and not b.ghost else 0.
	if ia+ib<=0.:return
	var separation:float=(hit.depth+.00015)/(ia+ib) if hit.depth>0. else 0.
	if ia>0.:
		a.dynamics.record(a,owner,(b.nid if b else 0),mat,p,y,n,rel,after,j)
		translate(a,n,ia*separation)
	if ib>0.:
		b.dynamics.record(b,"car:"+str(a.nid),a.nid,mat,p,y,-n,-rel,-after,-j)
		translate(b,n,-ib*separation)
