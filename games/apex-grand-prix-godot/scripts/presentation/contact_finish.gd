extends RefCounted
## One pool per vehicle instance. Coordinates in the rigid shell, in metres.
## No material shared with another car is mutated. No physics writes.
const MAX_MARKS:=6
const Hull=preload("res://scripts/driving/physics/shell.gd")
var spots:=PackedVector4Array()
# A scrape never turns into a dent by waiting. Keep the four strongest
# impact regions even if the six scratch slots wrap on a long guardrail.
const MAX_PRESS:=4
var pressed:=PackedVector4Array()
var press_count:=0
var spans:=PackedVector4Array()
var cursor:=0
var count:=0
var changed:=false
var owner:=0
var revision:=-1
var scrape:=0.
var tone:=0.
var side:=0.
var sparks:=0.
var hits:=0
var effects:=0
var material:=""

func _init():
	spots.resize(MAX_MARKS)
	pressed.resize(MAX_MARKS)
	spans.resize(MAX_MARKS)

func clear():
	spots.fill(Vector4.ZERO)
	spans.fill(Vector4.ZERO)
	changed=changed or count!=0 or press_count!=0
	press_count=0
	pressed.fill(Vector4.ZERO)
	count=0
	cursor=0
	sparks=0.
	scrape=0.
	hits=0
	effects=0

static func pair(e:Dictionary)->String:
	if e.local.y>.91:return "glass"
	if e.surface in ["wood","rubber","gravel"]:return e.surface
	if e.b!=0:return "panel"
	if e.local.y<.24 or e.closing_mps>2.65 or absf(e.tangent_mps)>7.:
		return "steel" if e.surface in ["rail","metal"] else "concrete"
	return "trim"

static func friction(e:Dictionary)->float:
	var slide:=absf(e.tangent_mps)
	return smoothstep(.40,12.,slide)*smoothstep(.15,36.,e.impulse_ns)

func collect(c,pair_state,dt:float,sound,particles,local:bool,nearby:bool):
	var d=c.dynamics
	if revision!=pair_state.revision or owner!=pair_state.owner:
		clear()
		owner=pair_state.owner
		revision=pair_state.revision
		if sound:sound.contact_reset()
	if not nearby and not local:return
	var strongest:=0.
	var contact:Dictionary={}
	for e in d.begins:
		var strength:float=e.impulse_ns/maxf(1.,d.mass)
		if strength>strongest:
			strongest=strength
			contact=e
		hits+=1
		if strength>.25:_mark(c,e,smoothstep(.15,10.,strength),0.)
	if sound:
		sound.contact_step(dt)
		if strongest>.06:
			sound.contact_start(contact,strongest,pair(contact))
		elif pair_state.bump>1.3:sound.touch_down(pair_state.bump,c.pos)
	var force:=0.
	for e in d.sliding:
		var amount:=friction(e)
		if amount<=.002:continue
		if amount>force:
			force=amount
			material=pair(e)
			side=signf(e.local.x)
			tone=absf(e.tangent_mps)
			contact=e
		if amount>.055:_mark(c,e,amount,dt)
	if force>.02 and particles and material in ["steel","concrete"] and absf(contact.tangent_mps)>8. and contact.impulse_ns*absf(contact.tangent_mps)>96. and contact.local.y<.71:
		sparks=minf(4.,sparks+force*dt*(61. if material=="steel" else 24.))
		if sparks>=1.:
			var n:=floori(sparks)
			particles.contact_chips(c,contact,n,local)
			sparks-=n
			effects+=n
	if not d.ends.is_empty() and force==0.:sparks=0.
	if sound and force>0.:sound._slide_position=contact.world
	if sound and (force>0. or scrape>0.):sound.contact_drag(force,tone,side,material,dt)
	scrape=force

func _mark(c,e:Dictionary,strength:float,dt:float):
	if pair(e) in ["glass","rubber"] or strength<.001:return
	var shape:Array=Hull.HULLS[c.spec.id]
	var pos:=Vector3(-e.local.x,clampf(e.local.y,.18,.81),e.local.z)
	var flank:bool=absf(pos.x)/shape[2]>absf(pos.z)/maxf(1.,float(shape[1]))-.02
	if flank:pos.x=signf(pos.x)*(shape[2]-.035)
	else:pos.z=(float(shape[1])-.065) if pos.z>0. else (-float(shape[0])+.065)
	if dt==0. and strength>.16 and e.closing_mps>2.65 and pair(e) in ["panel","concrete","steel"]:
		_indent(pos,flank,strength)
	var axis:=Vector3.BACK if flank else Vector3.RIGHT
	var found:=-1
	for i in count:
		var previous:=Vector3(spots[i].x,spots[i].y,spots[i].z)
		if previous.distance_squared_to(pos)<.0625 and absf(spans[i].x-axis.x)<.01:
			found=i
			break
	if found<0:
		found=cursor
		count=mini(MAX_MARKS,count+1)
		cursor=(cursor+1)%MAX_MARKS
		spots[found]=Vector4(pos.x,pos.y,pos.z,0.)
		spans[found]=Vector4(axis.x,axis.z,.125,.061)
	var mark:=spots[found]
	var extent:=spans[found]
	if dt>0.:
		mark.w=minf(1.,mark.w+dt*(.24+strength*2.7))
		extent.z=minf(.87,extent.z+minf(24.,absf(e.tangent_mps))*dt*.21)
		extent.w=maxf(extent.w,.064+strength*.044)
	else:
		mark.w=maxf(mark.w,.12+.88*strength)
		extent.z=maxf(extent.z,.14+.28*strength)
		extent.w=maxf(extent.w,.08+.14*strength)
	spots[found]=mark
	spans[found]=extent
	changed=true

func _indent(pos:Vector3,flank:bool,strength:float):
	var magnitude:=.031*smoothstep(.15,.96,strength)
	if magnitude<.001:return
	var target:=-1
	var weakest:=0
	for i in press_count:
		var old:=pressed[i]
		if absf(old.w)<absf(pressed[weakest].w):weakest=i
		if (old.w>0.)==flank and Vector3(old.x,old.y,old.z).distance_squared_to(pos)<.12:
			if absf(old.w)>=magnitude:return
			target=i
			break
	if target<0:
		if press_count<MAX_PRESS:
			target=press_count
			press_count+=1
		else:
			if magnitude<=absf(pressed[weakest].w):return
			target=weakest
	pressed[target]=Vector4(pos.x,pos.y,pos.z,magnitude if flank else -magnitude)
	changed=true

func draw(rig:Dictionary):
	if count==0 and not changed and rig.shell_paints.is_empty():return
	var inv:Transform3D=rig.model.global_transform.affine_inverse()
	for shader:ShaderMaterial in rig.shell_paints:
		if changed:
			shader.set_shader_parameter("mark_count",count)
			shader.set_shader_parameter("strike",spots)
			shader.set_shader_parameter("mark_span",spans)
		shader.set_shader_parameter("body_from_world",inv)
	if changed and rig.get("press_material"):
		if rig.get("rest_mesh"):
			var panel:MeshInstance3D=rig.press_panel
			var desired:Mesh=rig.dent_mesh if press_count>0 else rig.rest_mesh
			if panel.mesh!=desired:
				panel.mesh=desired
				panel.set_surface_override_material(0,rig.press_material)
				rig.press_material.set_shader_parameter("sheet",press_count>0)
		for layer in [rig.press_material,rig.get("press_soil")]:
			if layer:
				layer.set_shader_parameter("impressions",pressed)
				layer.set_shader_parameter("press_count",press_count)
	changed=false
