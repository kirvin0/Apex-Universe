extends "res://scripts/driving/native_track.gd"
## Shared contract for the driving rig, contacts and world renderer. There are
## deliberately zero centreline samples. All authoritative queries are in metres.
const Ground = preload("res://scripts/roam/ground.gd")
const RutField = preload("res://scripts/roam/ruts.gd")
var ruts:=RutField.new()
var water_field

func advance_water(car,dt:float)->void:
	if water_field:water_field.advance(self,car,dt)

var seconds := 0.0:
	set(value):
		seconds=value
		ruts.clock=value
var extent := 2000.0
var launch_sites: Array[Dictionary] = []

func _init() -> void:
	super({"id":"blackstone-valley","mode":"roam","theme":"valley","name":"Blackstone Valley"})
	gates=0

func prepare(_y:float) -> void:
	pass

func base_height(_p: Vector2) -> float:
	return 0.0

func base_material(_p: Vector2, patch: Ground.Patch) -> void:
	patch.material(Ground.ROAD,Ground.ROAD,0,0,1,0)

func exposure(_p:Vector2)->float:
	return .0

func static_water_bed(_p:Vector2)->bool:
	return false

func height(p: Vector2) -> float:
	var extra:=exposure(p)
	var cut:=ruts.delta(p)
	return base_height(p)+(maxf(extra,cut) if extra>0. else cut)

func sample(p: Vector2, out: Ground.Patch) -> void:
	out.at=p
	out.height=base_height(p)
	out.datum=out.height
	base_material(p,out)
	ruts.read(out)
	var solid:=exposure(p)
	if solid>0. and out.dh<solid:
		var rigid:=smoothstep(.0,.017,solid-out.dh)
		out.depth*=1.-rigid
		out.yielding*=1.-rigid
		out.rut*=1.-rigid
		out.density=lerpf(out.density,970.,rigid)
		out.grip*=1.-out.wet*.163*rigid
		out.water=maxf(.0,out.water+out.dh-solid)
		out.kind=Ground.WATER if out.water>.012 else out.ground
		out.dh=solid
	out.foundation=out.datum-out.depth
	out.height+=out.dh
	if water_field:water_field.sample(out)
	var dx := Vector2(.125,0)
	var dz := Vector2(0,.125)
	out.normal=Vector3(height(p-dx)-height(p+dx),.25,height(p-dz)-height(p+dz)).normalized()

# Only the common vehicle pose API uses project(). There is no nearest road,
# progress or off-course penalty in this space.
func project(x: float,z: float,_hint: int = -1) -> Dictionary:
	return {"y":height(Vector2(x,z)), "index":-1, "s":0., "lateral":0.}

func project_height(x: float,z: float,_hint: int = -1) -> float:
	return height(Vector2(x,z))

func recovery(p: Vector2) -> Vector3:
	var shortest := INF
	var safe := Vector3.ZERO
	for site in launch_sites:
		var d := p.distance_squared_to(site.point)
		if d<shortest:
			shortest=d
			safe=Vector3(site.point.x,site.yaw,site.point.y)
	return safe

func collide(car, _dt: float) -> void:
	# The limit is a physical edge, not a respawn trigger.
	car.wall_impact=0.0
	var limit:=extent-2.6
	var p:=Vector2(car.pos.x,car.pos.z)
	var inside:=p.clamp(Vector2.ONE*-limit,Vector2.ONE*limit)
	if inside!=p:
		push_out(car,inside-p)

static func push_out(car, correction: Vector2) -> void:
	var normal := correction.normalized()
	car.pos.x+=correction.x
	car.pos.z+=correction.y
	var velocity:=Vector2(car.vx,car.vz)
	var incoming := -velocity.dot(normal)
	if incoming<=0.:return
	velocity+=normal*incoming*1.14
	velocity*=1.-minf(.30,incoming*.015)
	car.vx=velocity.x
	car.vz=velocity.y
	car.omega*=.78
	car.wall_impact=maxf(car.wall_impact,incoming)
	car.impact=maxf(car.impact,clampf(incoming/16.,0.,1.))
	car.wall_contact=car.pos-Vector3(normal.x,-.4,normal.y)

func rendered_surface(p:Vector2,point:Dictionary) -> Dictionary:
	var hit:=Ground.Patch.new()
	base_material(p,hit)
	point.surface_kind=&"asphalt" if hit.ground<=Ground.CONCRETE and hit.water<.01 else &"soil"
	point.rendered_triangle=true
	return point
