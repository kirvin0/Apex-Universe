extends RefCounted
## Contact phases live for one fixed tick. Never retain a reference to a car.
## local is (driver-right, up from datum, forward). normal_xz points into
## this car. Positive closing_mps means approach. Impulses are solver values.
var begins:Array[Dictionary]=[]
var sliding:Array[Dictionary]=[]
var ends:Array[Dictionary]=[]
var _last:Array[Dictionary]=[]
var _active:Array[Dictionary]=[]
var tick:=0
var seconds:=0.
var free_drive:=false

func reset_history()->void:
	begins.clear()
	sliding.clear()
	ends.clear()
	_last.clear()
	_active.clear()
	tick=0
	seconds=0.

func next_frame(dt:float)->void:
	tick+=1
	seconds+=dt
	begins.clear()
	sliding.clear()
	ends.clear()
	var swap:=_last
	_last=_active
	_active=swap
	_active.clear()

static func find_group(rows:Array[Dictionary],key:String,n:Vector2)->Dictionary:
	# Normals identify independent walls in a corner. Consecutive sections
	# of the same guardrail deliberately share a key across mesh seams.
	for item in rows:
		if item.key==key and item.normal_xz.dot(n)>.94:return item
	return {}

func touching(key:String,n:Vector2)->bool:
	return not find_group(_last,key,n).is_empty() or not find_group(_active,key,n).is_empty()

func record(c,key:String,other:int,mat:String,p:Vector2,y:float,n:Vector2,before:Vector2,after:Vector2,j:Vector2)->void:
	var seen:=find_group(_active,key,n)
	if not seen.is_empty():
		seen.impulse_xz+=j
		seen.impulse_ns=seen.impulse_xz.length()
		seen.after_xz=after
		return
	var world:=Vector3(p.x,y,p.y)
	var origin:Vector3=world-c.pos
	var local:=Vector3(origin.dot(c.right),origin.y,origin.dot(c.forward))
	var closing:=maxf(0.,-before.dot(n))
	var fresh:=find_group(_last,key,n).is_empty() and closing>.08
	var side:="right" if local.x>0. else "left"
	if absf(local.z)>float(c.phys.wb)*.38:
		var end:="front" if local.z>0. else "rear"
		side=end if absf(local.x)<.12 else end+"_"+side
	var e:={"key":key,"tick":tick,"seconds":seconds,"a":c.nid,"b":other,"surface":mat,
		"phase":"begin" if fresh else "slide","world":world,"local":local,"side":side,
		"normal_xz":n,"before_xz":before,"after_xz":after,"closing_mps":closing,
		"tangent_mps":n.cross(before),"impulse_xz":j,"impulse_ns":j.length(),"estimated":false}
	_active.append(e)
	if not fresh:
		sliding.append(e)
		return
	begins.append(e)
	var strength:=minf(1.,closing/(13. if other!=0 else 18.))
	c.impact=maxf(c.impact,strength)
	if other==0:
		var level:=closing if free_drive else strength
		if level>=c.wall_impact:c.wall_contact=world
		c.wall_impact=maxf(c.wall_impact,level)
	if c.service and c.consuming and closing>.25:
		c.service.contact(strength,-n.dot(Vector2(c.forward.x,c.forward.z)),-n.dot(Vector2(c.right.x,c.right.z)))

func finish_contacts()->void:
	for item in _last:
		if not find_group(_active,item.key,item.normal_xz).is_empty():continue
		var e:=item.duplicate()
		e.phase="end"
		e.tick=tick
		e.seconds=seconds
		e.impulse_xz=Vector2.ZERO
		e.impulse_ns=0.
		ends.append(e)
