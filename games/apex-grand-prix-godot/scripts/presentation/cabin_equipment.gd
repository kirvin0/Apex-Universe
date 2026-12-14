extends RefCounted
## Model-space hardpoints, in metres. Only installed on the player's full cabin.
## The source pivots take precedence. Showroom and driving use the same hardware.
const Glazing = preload("res://scripts/presentation/vehicle_glazing.gd")
const DIALS = ["fan_dial","distribution_dial","temperature_dial"]
const SWITCHES = ["lights_switch","wipers_switch","lamp_switch","dim_switch","hazard_switch"]
# Centre of instrument carrier, width, row nearest the windscreen, switch order.
const CARRIERS = {
	"kerbside": [Vector3(-.091,.967,.395),.275,true,[0,1,4,2,3]],
	"cinder": [Vector3(-.065,.711,.294),.246,false,[0,2,3,1,4]],
	"stratos": [Vector3(-.133,.627,.342),.228,false,[4,0,1,3,2]],
	"apex-gt": [Vector3(-.091,.615,.351),.224,false,[1,0,4,3,2]],
}
# Additional switches land next to existing groups on the individual dashboards.
const EXTRAS = {
	"veloce": {"lamp_switch":Vector3(.108,.683,.428),"dim_switch":Vector3(-.108,.683,.428)},
	"nord": {},
	"tempest": {"wipers_switch":Vector3(.037,.640,.398),"dim_switch":Vector3(.074,.640,.398)},
	"pinnacle": {"dim_switch":Vector3(.020,.607,.265)},
	"volt": {"dim_switch":Vector3(-.004,1.031,.252)},
}
# Screen lower edge, pitch from horizontal, length along glass.
const BLADES = {
	"tempest": [Vector3(.534,.740,.839),.486,.493],
	"kerbside": [Vector3(.540,.991,.843),.715,.503],
	"cinder": [Vector3(.556,.860,.717),.497,.502],
	"stratos": [Vector3(.431,.706,.584),.739,.427],
	"apex-gt": [Vector3(.489,.660,.653),.619,.457],
}
# Driver's and passenger's window switches share the same door trim.
const DOOR = {
	"veloce": Vector3(.680,.683,.032), "nord": Vector3(.699,.709,-.203),
	"tempest": Vector3(.623,.582,-.047), "pinnacle": Vector3(.484,.517,.026),
	"kerbside": Vector3(.631,.843,.043), "cinder": Vector3(.638,.691,-.177),
	"volt": Vector3(.631,.808,-.131), "apex-gt": Vector3(.584,.531,-.046),
}

var frame: Node3D
var roles: Dictionary
var hidden := []
var palette := {}
var layers := 1
var lamp: StandardMaterial3D
var airflow: StandardMaterial3D
var indicators := {}
var wheel_targets := []
var headlamp_meshes := []
var last_indication: int=-1

func _paint(id: String,hex: String,metal: float,rough: float,emissive:=false) -> StandardMaterial3D:
	var finish:=StandardMaterial3D.new()
	finish.resource_name=id
	finish.albedo_color=Color(hex)
	finish.roughness=rough
	finish.metallic=metal
	if emissive:
		finish.emission_enabled=true
		finish.emission=finish.albedo_color
		finish.emission_energy_multiplier=.01
	palette[id]=finish
	return finish

func _pivot(role: String,p: Vector3,size:=Vector3.ZERO) -> Node3D:
	var pivot:=Node3D.new()
	pivot.name=role
	pivot.position=p
	if size!=Vector3.ZERO: pivot.set_meta("interaction_size",[size.x,size.y,size.z])
	frame.add_child(pivot)
	roles[role]={"node":pivot,"base":pivot.transform,"face":null,"value":0.0}
	return pivot

func _mesh(parent: Node3D,mesh: Mesh,p: Vector3,finish: Material) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.layers=layers
	node.position=p
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_surface_override_material(0,finish)
	parent.add_child(node)
	return node

func _box(parent: Node3D,p: Vector3,size: Vector3,finish: Material) -> MeshInstance3D:
	var shape:=BoxMesh.new()
	shape.size=size
	return _mesh(parent,shape,p,finish)

func _round(parent: Node3D,p: Vector3,r: float,h: float,finish: Material) -> MeshInstance3D:
	var shape:=CylinderMesh.new()
	shape.height=h
	shape.top_radius=r*.95
	shape.bottom_radius=r
	shape.radial_segments=24
	shape.rings=1
	var node:=_mesh(parent,shape,p,finish)
	node.rotation.x=-PI/2
	return node

func _switch(role: String,p: Vector3,w: float) -> void:
	if roles.has(role): return
	var pivot:=_pivot(role,p,Vector3(w,w,.021))
	var emergency:=role=="hazard_switch"
	_round(frame,p+Vector3.BACK*.005,w*.47,.014,palette.rim)
	_round(pivot,Vector3.FORWARD*.004,w*.37,.013,palette.red if emergency else palette.grip)
	_box(pivot,Vector3(0,0,-.011),Vector3(w*.42,.002,.0015),palette.ink)
	_led(role,p+Vector3(0,w*.51,-.003))

func _led(role: String,p: Vector3) -> void:
	var lens:=_paint("pilot_"+role,"baff64" if role!="hazard_switch" else "ff4425",.24,.27,true)
	indicators[role]=lens
	_round(frame,p,.003,.003,lens)

func _dial(role: String,p: Vector3,r: float) -> void:
	var pivot:=_pivot(role,p,Vector3(r*2.35,r*2.35,.028))
	_round(frame,p+Vector3.BACK*.005,r*1.14,.017,palette.rim)
	_round(pivot,Vector3.FORWARD*.003,r,.024,palette.grip)
	_round(pivot,Vector3.FORWARD*.015,r*.73,.003,palette.graphite)
	_box(pivot,Vector3(0,r*.58,-.018),Vector3(.003,r*.71,.002),palette.ink)
	for k in range(-2,3):
		var a:=k*.84
		_round(frame,p+Vector3(sin(a)*r*1.31,cos(a)*r*1.31,-.001),.0014,.003,palette.ink)

func _panel(id: String) -> void:
	var layout: Array=CARRIERS[id]
	var p: Vector3=layout[0]
	var width: float=layout[1]
	var dy: float=.035 if layout[2] else -.035
	_box(frame,p+Vector3.BACK*.037,Vector3(width+.006,.151,.093),palette.rim)
	_box(frame,p+Vector3.BACK*.035,Vector3(width,.145,.096),palette.graphite)
	for i in 3:
		_dial(DIALS[i],p+Vector3((1-i)*width*.305,dy,-.020),width*.097)
	for i in 5:
		_switch(SWITCHES[layout[3][i]],p+Vector3((2-i)*width*.181,-dy,-.020),width*.128)

# Keep fixed quarterlights, windscreen and rear glass on the stationary mesh.
# Older exports pack them together with the operable door panes. Split only
# complete triangles on the same side of the car, once, in vehicle space.
func _split_glass(model: Node3D,eye_z: float) -> void:
	for node: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if not node.visible or not node.mesh or node.mesh.get_surface_count()!=1: continue
		var material=node.get_active_material(0)
		if not (material is ShaderMaterial and material.shader==Glazing.GLASS_SHADER) and Glazing.classify(node,material) not in ["tinted","clear"]: continue
		var arrays:=node.mesh.surface_get_arrays(0)
		var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var indices=arrays[Mesh.ARRAY_INDEX]
		var transform:=model.global_transform.affine_inverse()*node.global_transform
		var groups:=[PackedVector3Array(),PackedVector3Array(),PackedVector3Array()]
		for i in range(0,indices.size() if indices!=null else points.size(),3):
			var tri:=PackedVector3Array()
			for k in 3: tri.append(transform*points[indices[i+k] if indices!=null else i+k])
			var normal: Vector3=(tri[1]-tri[0]).cross(tri[2]-tri[0]).normalized()
			var side:=0
			if absf(normal.x)>.62 and maxf(tri[0].z,maxf(tri[1].z,tri[2].z))>eye_z:
				if minf(tri[0].x,minf(tri[1].x,tri[2].x))>.32: side=1
				elif maxf(tri[0].x,maxf(tri[1].x,tri[2].x))<-.32: side=2
			groups[side].append_array(tri)
		if groups[1].is_empty() or groups[2].is_empty(): continue
		hidden.append(node)
		node.hide()
		for j in 3:
			if groups[j].is_empty(): continue
			var tool:=SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			for vertex in groups[j]: tool.add_vertex(vertex)
			tool.generate_normals()
			var pane:=tool.commit()
			var parent:=frame
			if j:
				parent=_pivot("window_left" if j==1 else "window_right",Vector3.ZERO)
				parent.set_meta("cockpit_travel",pane.get_aabb().size.y+.01)
			_mesh(parent,pane,Vector3.ZERO,material)
		return

func _nord_rockers() -> void:
	# The old rally export retained empty nodes above the mirror. Its five
	# rocker caps were baked into an immovable cabin batch. Fit the actual row.
	var p:=Vector3(0,.680,.210)
	_box(frame,p+Vector3.BACK*.015,Vector3(.282,.073,.038),palette.graphite)
	for i in 5:
		var role: String=SWITCHES[i]
		var pos:=p+Vector3((2-i)*.055,0,-.009)
		var pivot:=_pivot(role,pos,Vector3(.046,.052,.025))
		_box(frame,pos+Vector3.BACK*.006,Vector3(.039,.042,.014),palette.grip)
		_box(pivot,Vector3.FORWARD*.004,Vector3(.028,.033,.015),palette.red if i==4 else palette.rim)
		_box(pivot,Vector3(0,.006,-.012),Vector3(.016,.004,.002),palette.ink)
		_led(role,pos+Vector3.UP*.026)

func _wheel(model: Node3D) -> void:
	var steering:=model.find_child("cockpit_steering",true,false) as Node3D
	if not steering:return
	var pad:=Node3D.new()
	pad.position=Vector3.FORWARD*.023
	pad.name="HornContact"
	pad.set_meta("interaction_size",[.075,.075,.034])
	steering.add_child(pad)
	roles.horn_switch={"node":pad,"base":pad.transform,"face":null,"value":0.0}
	# On the six four-button wheels the thumb keys move with the spokes.
	# Determine the actual offsets in the steering frame, not screen space.
	for mesh: MeshInstance3D in steering.find_children("*","MeshInstance3D",true,false):
		var parts=mesh.get_meta("source_parts",mesh.get_meta("extras",{}).get("source_parts",[]))
		if parts.size()!=4 or not parts.has("wheel-control-button"): continue
		var transform:=steering.global_transform.affine_inverse()*mesh.global_transform
		var bounds: AABB=transform*mesh.get_aabb()
		for i in 4:
			var p:=bounds.get_center()
			p.x=[.096,.076,-.076,-.096][i]
			var size:=Vector3(.019,.023,.019)
			wheel_targets.append([SWITCHES[[0,1,2,4][i]],steering,AABB(p-size*.5,size)])

func _window_controls(pos: Vector3,paired: bool) -> void:
	for s in [-1,1]:
		var suffix: String="left" if s==1 else "right"
		var p:=Vector3(s*pos.x,pos.y,pos.z)
		if paired:
			p=pos+Vector3((s-1)*.025,0,0)
			if s==1: _box(frame,p+Vector3(.026,0,0),Vector3(.159,.035,.126),palette.grip)
		else:
			_box(frame,p+Vector3(s*.056,0,0),Vector3(.124,.035,.126),palette.grip)
		_box(frame,p+Vector3(0,.018,0),Vector3(.037,.003,.062),palette.rim)
		var pivot:=_pivot("window_switch_"+suffix,p+Vector3.UP*.024,Vector3(.036,.017,.058) if paired else Vector3(.052,.031,.072))
		_box(pivot,Vector3.ZERO,Vector3(.030,.012,.053),palette.graphite)
		_box(pivot,Vector3(0,.006,.013),Vector3(.018,.002,.004),palette.ink)

func _wipers(config: Array) -> void:
	var origin: Vector3=config[0]
	var angle: float=config[1]
	var length: float=config[2]
	for i in 2:
		var p:=origin-Vector3.RIGHT*i*length
		var pivot:=_pivot("wiper_left" if i==0 else "wiper_right",p)
		pivot.set_meta("cockpit_axis",[0,-cos(angle),-sin(angle)])
		_round(pivot,Vector3.ZERO,.014,.026,palette.grip)
		_box(pivot,Vector3(-length*.22,.009,.002),Vector3(length*.45,.010,.009),palette.graphite)
		_box(pivot,Vector3(-length*.59,.01,0),Vector3(length*.81,.014,.013),palette.grip)
		_box(pivot,Vector3(-length*.59,.008,-.006),Vector3(length*.80,.006,.006),palette.graphite)

func _repeaters(model: Node3D) -> void:
	# Pair new turn indicators with the actual lamp extents. Some cars batch
	# their light bars under numbered materials alongside unrelated trim.
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if not mesh.mesh: continue
		for surface in mesh.mesh.get_surface_count():
			var material=mesh.get_active_material(surface)
			if not material is StandardMaterial3D or not material.emission_enabled: continue
			var box: AABB=(model.global_transform.affine_inverse()*mesh.global_transform)*mesh.get_aabb()
			var front: bool=box.get_center().z>1.8
			if not front and material.resource_name!="lamp_tailEmitter": continue
			if front: headlamp_meshes.append(mesh)
			var z: float=box.end.z+.004 if front else box.position.z-.004
			for s in [-1,1]:
				var p:=Vector3((box.end.x-.043)*s,box.get_center().y,z)
				_box(frame,p,Vector3(.066,.016,.010),palette["Amber indicator"])

func install(model: Node3D,spec: Dictionary,entries: Dictionary) -> void:
	var id:=str(spec.get("id",""))
	if not entries.has("pedal_throttle") or not spec.has("cockpit"): return
	if not CARRIERS.has(id) and not EXTRAS.has(id) and id!="aurora": return
	roles=entries
	frame=Node3D.new()
	frame.name="CabinEquipment"
	model.add_child(frame)
	if is_instance_valid(roles.cluster_screen.face): layers=roles.cluster_screen.face.layers
	var eye: Dictionary=spec.cockpit.eye
	_paint("rim","adb4bb",.76,.26)
	_paint("grip","17191b",.12,.53)
	_paint("graphite","303339",.3,.46)
	_paint("ink","fff4d9",.08,.40,true).emission_energy_multiplier=.4
	_paint("red","cb2714",.22,.19)
	_paint("Amber indicator","ff8a13",.08,.25,true)
	_wheel(model)
	if id=="nord": _nord_rockers()
	if id in CARRIERS: _panel(id)
	if id in EXTRAS:
		for role in EXTRAS[id]:
			_switch(role,EXTRAS[id][role],.022 if id=="pinnacle" else .031)
	if id in BLADES and not roles.has("wiper_left"): _wipers(BLADES[id])
	if id in DOOR and not roles.has("window_left"):
		_split_glass(model,eye.z)
		if roles.has("window_left"): _window_controls(DOOR[id],id in ["kerbside","veloce"])
	if id not in ["aurora","veloce"]: _repeaters(model)
	if not roles.has("cabin_lamp"):
		var p:=Vector3(0,eye.y+.116,eye.z+.109)
		if id=="stratos": p=Vector3(-.12,.703,.391)
		var socket:=_pivot("cabin_lamp",p)
		_box(socket,Vector3.UP*.009,Vector3(.093,.016,.044),palette.grip)
		lamp=_paint("lamp","ffe4bd",.05,.34,true)
		_box(socket,Vector3.ZERO,Vector3(.079,.007,.034),lamp)
	# A narrow status light immediately below the temperature control.
	if roles.has("temperature_dial"):
		var dial: Node3D=roles.temperature_dial.node
		var p:=model.to_local(dial.global_position)
		var w: float=dial.get_meta("interaction_size",dial.get_meta("extras",{}).get("interaction_size",[.05]))[0]
		airflow=_paint("airflow","b0d1ea",.24,.3,true)
		_box(frame,p+Vector3(0,-w*.53,-.006),Vector3(w*.42,.002,.003),airflow)
	if id=="aurora" and roles.has("dim_switch"):
		for role in SWITCHES:
			if role=="hazard_switch": continue
			_led(role,model.to_local(roles[role].node.global_position)+Vector3(0,-.022,-.002))

func update(state: Dictionary,blink: bool) -> void:
	if not is_instance_valid(frame): return
	var indication:=int(blink) | (int(state.lights)<<1) | (int(state.lamp)<<2) | (int(state.dim)<<3) | (int(state.wipers)<<4) | (int(state.fan)<<6) | (int(state.temperature)<<8)
	if indication==last_indication:return
	last_indication=indication
	if lamp: lamp.emission_energy_multiplier=2.3 if state.lamp else .04
	if airflow:
		airflow.emission=[Color("409aff"),Color("eae7d6"),Color("ff682e")][state.temperature]
		airflow.emission_energy_multiplier=.15+.75*state.fan
	for role in indicators:
		var active: bool=blink if role=="hazard_switch" else bool(state[role.trim_suffix("_switch")])
		indicators[role].emission_energy_multiplier=2.6 if active else .01
		indicators[role].albedo_color=indicators[role].emission if active else Color("4a4b4d")

func release() -> void:
	if roles.has("horn_switch") and is_instance_valid(roles.horn_switch.node): roles.horn_switch.node.free()
	headlamp_meshes.clear()
	wheel_targets.clear()
	for node in hidden:
		if is_instance_valid(node): node.show()
	if is_instance_valid(frame): frame.free()
	hidden.clear()
	indicators.clear()
	palette.clear()
