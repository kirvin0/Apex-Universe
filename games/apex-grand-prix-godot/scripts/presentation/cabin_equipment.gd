extends RefCounted
## Model-space hardpoints, in metres. Only installed on the player's full cabin.
## The source pivots take precedence. Showroom and driving use the same hardware.
const Glazing = preload("res://scripts/presentation/vehicle_glazing.gd")
const DriverPanel = preload("res://scripts/driving/driver_panel.gd")
const AURORA_LABELS := {DriverPanel.BIAS:"БАЛАНС", DriverPanel.SPECIAL:"ВЕНТИЛЯТОР", DriverPanel.TC:"ТЯГА"}
const WHEEL_LEDS = ["65d7ff","c4f965","ffac45","cbd7ea"]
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
	"tempest": {"wipers_switch":Vector3(.037,.654,.343),"dim_switch":Vector3(.074,.654,.343)},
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
	_round(frame,p,.007 if kt_panel else .003,.003,lens)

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

# Thumb pods sit on the moving spokes. Longitudinal offsets account for the
# deeper paddles / hubs on wheels which were exported without thumb keys.
const PODS := {
	"aurora": Vector3(.112,.034,-.012),
	"veloce": Vector3(.091,-.003,-.042),
	"pinnacle": Vector3(.088,.003,-.037),
	"apex-gt": Vector3(.090,-.004,-.039),
}
var attached := []
var gt_panel := false
var rs_panel := false
var tx_panel := false
var kt_panel := false
var cn_panel := false
var ve_panel := false
var sr_panel := false
var gtr_panel := false
var pv_panel := false
var pods: Node3D
var faces := {}
var pressed := {}
var dial_faces := {}
var last_revision := -1
var extra_targets := []
var factory_mounts := {}

func _legend(parent: Node3D, p: Vector3, text: String, height: float) -> Label3D:
	var label := Label3D.new()
	label.position=p
	label.rotation.y=PI
	label.text=text
	label.layers=layers
	label.font_size=48
	label.outline_size=0
	label.pixel_size=height/48
	label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(label)
	return label

# Rounded switch mould, shared by the four switch caps. The last two
# contours roll into a flat contact face looking towards the driver's seat.
static func _thumb_mould() -> ArrayMesh:
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var triangles:=PackedInt32Array()
	var steps:=16
	for row in 3:
		for i in steps:
			var corner: int=i>>2
			var angle: float=(corner+(i%4)/3.)*PI/2.
			var radial:=Vector3(cos(angle),sin(angle),0)
			var p:=Vector3(.0076 if corner in [0,3] else -.0076,.009 if corner<2 else -.009,0)
			vertices.append(p+radial*[.0038,.0038,.0023][row]+Vector3.FORWARD*[-.003,.003,.005][row])
			normals.append(radial.lerp(Vector3.FORWARD,[.0,.25,1.][row]).normalized())
			if row==0:continue
			var a: int=(row-1)*steps+i
			var b: int=(row-1)*steps+(i+1)%steps
			triangles.append_array(PackedInt32Array([a,b,b+steps,a,b+steps,a+steps]))
	for i in range(1,steps-1):
		triangles.append_array(PackedInt32Array([2*steps,2*steps+i,2*steps+i+1]))
	var arrays: Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=triangles
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func _wheel(model: Node3D, id: String) -> void:
	var steering:=model.find_child("cockpit_steering",true,false) as Node3D
	if not steering:return
	var pad:=Node3D.new()
	pad.position=Vector3.FORWARD*.023
	pad.name="HornContact"
	pad.set_meta("interaction_size",[.075,.075,.034])
	steering.add_child(pad)
	roles.horn_switch={"node":pad,"base":pad.transform,"face":null,"value":0.0}
	pods=Node3D.new()
	pods.name="WheelPods"
	steering.add_child(pods)
	var mount: Vector3=PODS.get(id,Vector3(.095,-.008,-.014))
	var compact := id == "aurora" or gt_panel or rs_panel or tx_panel or pv_panel or sr_panel or gtr_panel or kt_panel or cn_panel or ve_panel
	var mould:=_thumb_mould() if ve_panel else null
	if ve_panel: mount=Vector3(.101,0,-.021)
	if cn_panel: mount=Vector3(.097,-.030,-.014)
	if gtr_panel: mount=Vector3(.126,.003,-.024)
	if sr_panel: mount=Vector3(.126,.012,-.007)
	if pv_panel: mount=Vector3(.095,.005,-.015)
	if kt_panel: mount=Vector3(.106,.002,-.018)
	if tx_panel: mount=Vector3(.093,-.002,-.018)
	if rs_panel: mount=Vector3(.102,0,-.015)
	if gt_panel: mount=Vector3(.103,.030,-.019)
	for side in [1,-1]:
		var center:=Vector3(mount.x*side,mount.y,mount.z)
		# The Cinder has cast thumb tabs and switch carriers on its rim.
		if compact and not gtr_panel and not sr_panel and not cn_panel and not ve_panel and not pv_panel:
			_box(pods, center+Vector3(0,-.005,.007), Vector3(.055,.023,.013), palette.grip)
		elif not compact:
			_box(pods,center+Vector3.BACK*absf(mount.z)*.48,Vector3(.062,.029,absf(mount.z)+.004),palette.grip)
		for index in 2:
			var i:=index+(0 if side==1 else 2)
			var key: String=DriverPanel.BUTTONS[i]
			var p:=center+Vector3((.012 if compact else .015)*side*(1-index*2),0,-.005)
			if tx_panel:p.x=side*(.107 if not index else .079)
			var button:=Node3D.new()
			button.name=key
			button.position=p
			var size := Vector3(.0235,.026,.016) if compact else Vector3(.029,.032,.016)
			button.set_meta("interaction_size",[size.x,size.y,size.z])
			pods.add_child(button)
			roles[key]={"node":button,"base":button.transform,"face":null,"value":0.0}
			wheel_targets.append([key,button,AABB(-size*.5,size)])
			var bezel:=_paint(key,WHEEL_LEDS[i],.23,.32,true)
			bezel.emission_energy_multiplier=.45
			if ve_panel:
				_mesh(button,mould,Vector3.ZERO,palette.grip)
				_box(button,Vector3(0,.007,-.0052),Vector3(.012,.002,.0008),bezel)
			else:
				_round(pods,p+Vector3.BACK*.002,.011 if compact else .014,.006,bezel)
				_round(button,Vector3.FORWARD*.002,.0096 if compact else .012,.008,palette.grip)
			var label_at:=Vector3(0,-.0017,-.0055) if ve_panel else Vector3.FORWARD*.0067
			faces[key]=_legend(button,label_at,["ABS","MAP","PIT","RST"][i],.0078 if compact else .0092)
			if tx_panel or cn_panel or ve_panel or pv_panel or sr_panel or gtr_panel:
				faces[key].pixel_size=(.0076 if ve_panel else .0063)/48.0
				faces[key].texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			pressed[key]=0.0

func _tempest_carrier(model: Node3D) -> void:
	# The original fascia cuts into the sloped carbon transmission tunnel.
	# Bring both rows forward as a unit, including the actual interaction pivots.
	_box(frame,Vector3(0,.633,.381),Vector3(.213,.087,.067),palette.graphite)
	_box(frame,Vector3(0,.633,.348),Vector3(.209,.084,.004),palette.grip)
	for role in DIALS+["hazard_switch","lamp_switch","lights_switch"]:
		if not roles.has(role):continue
		var node: Node3D=roles[role].node
		factory_mounts[node]=node.transform
		node.global_position+=model.global_basis*Vector3(0,.014,-.055)
		roles[role].base=node.transform

func _instruments(model: Node3D,id: String) -> void:
	if not roles.has(DriverPanel.BIAS):return
	if ve_panel or pv_panel:
		# The encoder rotates around fixed glass. Values remain level.
		for i in 3:
			var role: String=DriverPanel.DIALS[i]
			var dial: Node3D=roles[role].node
			var face: float=-.0198 if ve_panel else -.0034
			var title: String=["БАЛАНС","АНТИБУКС","РЕКУП." if ve_panel else "КРЫЛО"][i]
			var legend:=_legend(dial,Vector3(0,.006,face),title,.0065 if ve_panel else .0052)
			legend.modulate=Color("74e9df")
			dial_faces[role]=_legend(dial,Vector3(0,-.005,face),"",.010 if ve_panel else .0082)
			attached.append_array([legend,dial_faces[role]])
			if pv_panel:
				_legend(frame,Vector3(-.168-.070*i,.563,.224),["OIL","H₂O","BRK"][i],.0068)
		for i in 5:
			var name: String=["lights","wipers","hazard","dim","lamp"][i]
			var key:=name+"_switch"
			var caption: String=["ФАРЫ","ЩЁТКИ","АВАР.","ЭКРАН","САЛОН"][i]
			if pv_panel:
				_led(key,Vector3(.042*(2-i),.597,.239))
				_legend(frame,Vector3(.042*(2-i),.547,.239),caption,.0076)
				continue
			# One illuminated cap per switch. The moving mould, legend and
			# light move together. The pick volume stays on the switch base.
			var contact:=key if name=="hazard" else name+"_lever"
			var cap: Node3D=roles[contact].node
			pressed[contact]=0.0
			var lens:=_paint("pilot_"+key,"ff331e" if name=="hazard" else "41e5d7",.06,.28,true)
			indicators[key]=lens
			if name=="hazard":
				attached.append(_round(cap,Vector3(0,-.002,-.010),.002,.001,lens))
			else:
				attached.append(_box(cap,Vector3(0,.008,-.0093),Vector3(.014,.0024,.0008),lens))
				attached.append(_legend(cap,Vector3(0,-.003,-.0096),caption,.0085))
		return
	if cn_panel or kt_panel:
		for i in 3:
			var role: String=DriverPanel.DIALS[i]
			var dial: Node3D=roles[role].node
			var legend:=_legend(dial,Vector3(0,.006,-.022),["БАЛ.","ТЯГА","ГАЗ" if cn_panel else "AWD"][i],.006)
			legend.modulate=Color("ff993c" if cn_panel else "beff62")
			if cn_panel:
				attached.append(_legend(frame,Vector3(.078-.078*i,.792,.359),["OIL","H₂O","BRK"][i],.006))
			dial_faces[role]=_legend(dial,Vector3(0,-.005,-.022),"",.009)
			attached.append_array([legend,dial_faces[role]])
		for i in 4:
			var key: String=["lights","wipers","dim","lamp"][i]
			_led(key+"_switch",Vector3(.096-.048*i,.733,.375) if cn_panel else Vector3(.024-.057*i,.962,.438))
			if kt_panel:
				attached.append(_legend(frame,Vector3(.024-.057*i,.980,.441),["ФАРЫ","ЩЁТКИ","ЭКРАН","СВЕТ"][i],.0085))
		if kt_panel:
			attached.append(_legend(frame,Vector3(-.351,.995,.468),"K E R B S I D E",.018))
			var badge:=_legend(frame,Vector3(-.349,.968,.468),"T U R B O    /    4 W D",.010)
			badge.modulate=Color("c4ef61")
			attached.append(badge)
		return
	if gtr_panel:
		for i in 3:
			var role: String=DriverPanel.DIALS[i]
			var dial: Node3D=roles[role].node
			var legend:=_legend(dial,Vector3(0,.004,-.002),["БАЛ.","ТЯГА","СДВИГ"][i],.0053)
			legend.modulate=Color("f7f583")
			dial_faces[role]=_legend(dial,Vector3(0,-.005,-.002),"",.0067)
			attached.append_array([legend,dial_faces[role]])
		for key in preload("res://scripts/presentation/gtr_trim.gd").SWITCHES:
			var p:Vector3=roles[key+"_switch"].node.position
			_led(key+"_switch",p+Vector3(0,.019,.004))
		return
	if sr_panel:
		for i in 3:
			var role: String=DriverPanel.DIALS[i]
			var dial: Node3D=roles[role].node
			var legend:=_legend(dial,Vector3(0,.004,-.002),["БАЛ.","ТЯГА","СБРОС"][i],.0053)
			legend.modulate=Color("dfc9ff")
			dial_faces[role]=_legend(dial,Vector3(0,-.005,-.002),"",.0067)
			attached.append_array([legend,dial_faces[role]])
		for i in 5:
			var key: String=["lights","wipers","hazard","dim","lamp"][i]
			_led(key+"_switch",Vector3(.039*(-2-i),.640,.384))
		return
	if tx_panel:
		# Stationary dial glass inside each moving encoder. Anchor to the dial,
		# never its spindle, so text remains horizontal at the travel limits.
		for role in DriverPanel.DIALS:
			var pivot: Node3D=roles[role].node
			var title:=_legend(pivot,Vector3(0,.006,-.02265),{
				DriverPanel.BIAS:"БАЛАНС",DriverPanel.TC:"ТЯГА",DriverPanel.SPECIAL:"ТОРМ.ДВ."
			}[role],.0066)
			title.modulate=Color("f8c451")
			var value:=_legend(pivot,Vector3(0,-.0051,-.02265),"",.0105)
			for text in [title,value]:
				text.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				attached.append(text)
			dial_faces[role]=value
		for i in 5:
			var key: String=["lights","wipers","hazard","dim","lamp"][i]
			_led(key+"_switch",Vector3(.052*(2-i),.604,.363))
		return
	if rs_panel:
		for role in DriverPanel.DIALS:
			var label:=_legend(roles[role].node,Vector3(0,-.049,-.003),"",.0094)
			dial_faces[role]=label
			attached.append(label)
		for i in 5:
			var key: String=["lights","wipers","hazard","dim","lamp"][i]
			var toggle: Node3D=roles[key+"_switch"].node
			attached.append(_legend(toggle,Vector3(0,.032,.006),["LIGHT","WIPER","HAZ","DIM","CAB"][i],.008))
			_led(key+"_switch",Vector3(.052*(2-i),.738,.281))
		return
	if gt_panel:
		for i in 3:
			var role: String=DriverPanel.DIALS[i]
			var label:=_legend(roles[role].node,Vector3(0,-.046,-.003),"",.0093)
			attached.append(label)
			dial_faces[role]=label
			var gauge: Node3D=roles[["oil_gauge","water_gauge","brake_gauge"][i]].node
			attached.append(_legend(gauge,Vector3(0,-.014,-.001),["OIL","H₂O","BRK"][i],.008))
		for i in 4:
			var toggle: Node3D=roles[["lamp_switch","lights_switch","wipers_switch","dim_switch"][i]].node
			attached.append(_legend(toggle,Vector3(0,-.022,-.002),["CAB","LIGHT","WIPER","DIM"][i],.007))
		return
	if id == "aurora" and roles.has("oil_gauge"):
		# The lower shelf is tilted. Engravings sit on its stationary
		# backplate below the selector, clear of the moving pointer.
		for role in DriverPanel.DIALS:
			var anchor: Node3D = roles[role].node
			var label := _legend(anchor, Vector3(0,-.049,.016), "", .0105)
			label.modulate = Color("e5eef5")
			dial_faces[role] = label
			attached.append(label)
		return
	if id=="volt":
		# Two imported rectangular caps are pushbuttons, not rotating dials.
		# Use them as repeaters and seat the encoders on the lower carrier.
		for i in 2:
			var original: Node3D=roles[[DriverPanel.SPECIAL,DriverPanel.BIAS][i]].node
			extra_targets.append([DriverPanel.BUTTONS[i],original,AABB(Vector3(-.021,-.012,-.014),Vector3(.042,.024,.028))])
			attached.append(_box(original,Vector3.FORWARD*.0123,Vector3(.032,.015,.0016),palette.grip))
			attached.append(_legend(original,Vector3.FORWARD*.0136,["ABS","MAP"][i],.012))
		_dial(DriverPanel.BIAS,Vector3(-.051,.908,.280),.019)
		_dial(DriverPanel.SPECIAL,Vector3(-.144,.908,.277),.020)
	for i in 3:
		var role: String=DriverPanel.DIALS[i]
		if not roles.has(role):continue
		var node: Node3D=roles[role].node
		var extent=node.get_meta("interaction_size",node.get_meta("extras",{}).get("interaction_size",[.05]))
		var radius := float(extent[0])*.378
		var p := model.to_local(node.global_position)
		# Measure the real front cap once, including any nested needle.
		var front:=p.z
		for child: MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):
			if child.mesh:
				var bounds: AABB=model.global_transform.affine_inverse()*child.global_transform*child.get_aabb()
				front=minf(front,bounds.position.z)
		p.z=front-.0013
		var spindle: Node3D=roles.get(role.replace("_dial","_spindle"),roles[role]).node
		var mask:=_round(node,node.to_local(model.to_global(p)),radius,.003,palette.grip)
		mask.name="EncoderFace"
		attached.append(mask)
		# The ring and nameplate stay legible while the index rotates.
		var color:=_paint(role,["60d5ff","c4f965","ffb650"][i],.18,.34,true)
		color.emission_energy_multiplier=.68
		attached.append(_box(spindle,spindle.to_local(model.to_global(p))+Vector3(0,radius*.84,-.002),Vector3(radius*.15,radius*.25,.0015),color))
		var label:=_legend(frame,p+Vector3.FORWARD*.0025,"",radius*(.405 if id in ["stratos","pinnacle"] and role==DriverPanel.SPECIAL else .54))
		label.modulate=color.albedo_color.lightened(.22)
		dial_faces[role]=label

func press(role: String) -> void:
	if ve_panel and role not in pressed:
		role=role.replace("_switch","_lever")
	if role in pressed: pressed[role]=.14

func update_panel(panel: DriverPanel, dt: float) -> void:
	if not is_instance_valid(pods):return
	for role in pressed:
		if pressed[role]<=0: continue
		pressed[role]=maxf(0,pressed[role]-dt)
		var offset:=Vector3.BACK*.003*minf(1,pressed[role]/.07)
		roles[role].node.position=roles[role].base.origin+offset
		for entry in extra_targets:
			if entry[0]==role:
				var repeat_key: Node3D=entry[1]
				if not repeat_key.has_meta("neutral"):repeat_key.set_meta("neutral",repeat_key.position)
				repeat_key.position=repeat_key.get_meta("neutral")+offset
	if last_revision==panel.revision:return
	last_revision=panel.revision
	for role in dial_faces:
		if tx_panel or pv_panel or sr_panel or gtr_panel or kt_panel or cn_panel or ve_panel:
			var value: String=panel.reading(role).replace(" %","%")
			if role==DriverPanel.BIAS:value=("%.1f"%panel.values.brakeBias).trim_suffix(".0")+"%"
			dial_faces[role].text=value
			continue
		if gt_panel or rs_panel:
			var mark := "Баланс  %d%%"%roundi(panel.values.brakeBias)
			if role==DriverPanel.TC:mark="Тяга  %d%%"%roundi(panel.values.tc*100)
			if role==DriverPanel.SPECIAL:mark=("Блок.  %d%%"%roundi(panel.values.powerLock)) if rs_panel else "КПП  "+panel.reading(role)
			dial_faces[role].text=mark
			continue
		if roles.has("oil_gauge"):
			var value: float = panel.values.tc * 100.0
			if role == DriverPanel.BIAS: value = panel.values.brakeBias
			elif role == DriverPanel.SPECIAL: value = panel.values.fanDuty
			dial_faces[role].text = "%s  %d%%" % [AURORA_LABELS[role],roundi(value)]
			continue
		var code: String="BB" if role==DriverPanel.BIAS else ("TC" if role==DriverPanel.TC else panel.profile[5])
		dial_faces[role].text=code
	for role in faces:
		var lit: bool=(role==DriverPanel.ABS and panel.abs_mode>0) or (role==DriverPanel.PIT and panel.limited) or (role==DriverPanel.MAP and panel.map_mode>0)
		var tint: Color=palette[role].albedo_color
		if ve_panel or roles.has("oil_gauge"):
			tint = Color(WHEEL_LEDS[DriverPanel.BUTTONS.find(role)])
		if role==DriverPanel.ABS and panel.abs_mode==2:tint=Color("ff5137")
		if role==DriverPanel.MAP and panel.map_mode==2:tint=Color("62bdff")
		palette[role].emission=tint
		if ve_panel or roles.has("oil_gauge"):
			palette[role].albedo_color = Color("414349")
			palette[role].emission_energy_multiplier = .87 if lit else .025
		else:
			palette[role].emission_energy_multiplier=1.1 if lit else .18
		faces[role].modulate=tint if lit else Color("e4edf1")

func _window_controls(pos: Vector3,paired: bool) -> void:
	for s in [-1,1]:
		var suffix: String="left" if s==1 else "right"
		var p:=Vector3(s*pos.x,pos.y,pos.z)
		if rs_panel:
			p=Vector3(.646*s,.531,-.04)
		elif gt_panel:
			p=Vector3(.618,.603,.023+s*.034)
		elif ve_panel:
			p=pos+Vector3(.021*s,0,0)
		elif paired:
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

# Socket centre, pitch, driver toe-in and enamel. These are on the
# stationary dash structure, never children of the steering animation.
const IGNITION_POINTS := {
	"aurora": [Vector3(.573,.833,.477),.06,.14,"eca344"],
	"veloce": [Vector3(.624,.742,.453),.09,.15,"f0493f"],
	"nord": [Vector3(.669,.80,.246),.09,.13,"c8ef5b"],
	"tempest": [Vector3(-.322,.669,.384),.09,-.16,"ffc535"],
	"pinnacle": [Vector3(.007,.493,.260),.24,-.16,"36e0d1"],
	"kerbside": [Vector3(.107,.996,.465),.15,-.12,"f59837"],
	"cinder": [Vector3(.605,.766,.401),.12,.15,"ff6532"],
	"volt": [Vector3(.17,1.022,.259),.08,-.08,"21e6e5"],
	"stratos": [Vector3(-.071,.538,.324),.28,-.14,"7ab8ff"],
	"apex-gt": [Vector3(-.025,.425,.210),.53,-.14,"49e8ba"],
}
var barrel:Node3D
var witness:StandardMaterial3D
var key_color:Color
var last_key:=-1
var key_angle:=0.
var key_travel:=0.

func _ignition(id:String) -> void:
	var fit:Array=IGNITION_POINTS[id]
	var socket:=_pivot("ignition_switch",fit[0],Vector3(.061,.061,.041))
	socket.rotation=Vector3(fit[1],fit[2],0.)
	roles.ignition_switch.base=socket.transform
	key_color=Color(fit[3])
	var alloy:=_paint("Ignition • brushed nickel","9a9da0",.82,.29)
	var bevel:=_paint("Ignition • chamfer","e4e6e8",.86,.19)
	var rubber:=_paint("Ignition • moulding","1a1c20",.09,.51)
	var black:=_paint("Ignition • recess","0a0c10",.32,.39)
	witness=_paint("Ignition • light pipe",fit[3],.1,.27,true)
	var paint:=_paint("Ignition • enamel",fit[3],.23,.25)
	# A stepped ferrule is buried in the carrier. Millimetre offsets
	# keep the annuli and the moving tumbler clear at oblique angles.
	if id in ["apex-gt","stratos"]:
		# Folded switch-panel tab and two flush retaining screws.
		_box(socket,Vector3(0,0,.061),Vector3(.067,.064,.068),rubber)
		_box(socket,Vector3(0,.062,.1),Vector3(.055,.105,.032),rubber)
		_box(socket,Vector3(0,0,.017),Vector3(.080,.080,.032),rubber)
		_box(socket,Vector3(0,0,.002),Vector3(.076,.076,.004),palette.graphite)
		for edge in [-1,1]:
			var p:=Vector3(.029*edge,.029,-.001)
			_round(socket,p,.004,.004,alloy)
			_round(socket,p+Vector3.FORWARD*.002,.002,.001,black)
	_round(socket,Vector3(0,0,.026),.029,.064,rubber)
	_round(socket,Vector3(0,0,-.006),.0265,.003,bevel)
	_round(socket,Vector3(0,0,-.008),.0245,.002,black)
	_round(socket,Vector3(0,0,-.009),.021,.0015,witness)
	_round(socket,Vector3(0,0,-.010),.019,.0015,alloy)
	barrel=Node3D.new()
	barrel.name="IgnitionRotor"
	socket.add_child(barrel)
	if id=="volt":
		# The EV has a spring-loaded, illuminated power key.
		_round(barrel,Vector3(0,0,-.014),.018,.006,black)
		_round(barrel,Vector3(0,0,-.017),.0165,.002,rubber)
		var glyph:=_legend(barrel,Vector3(0,0,-.0185),"⏻",.021)
		glyph.modulate=key_color
		glyph.no_depth_test=false
	else:
		_round(barrel,Vector3(0,0,-.011),.013,.0025,bevel)
		_box(barrel,Vector3(0,0,-.0125),Vector3(.013,.004,.0015),black)
		_box(barrel,Vector3(0,0,-.017),Vector3(.010,.003,.010),alloy)
		# Soft-touch, flattened bow with satin spine and an enamel index.
		var width:=.76 if id in ["kerbside","cinder","aurora"] else .64
		_round(barrel,Vector3(0,0,-.026),.019,.013,rubber).scale.x=width
		_round(barrel,Vector3(0,0,-.032),.0175,.003,alloy).scale.x=width
		_round(barrel,Vector3(0,0,-.035),.017,.005,black).scale.x=width
		_box(barrel,Vector3(0,.009,-.038),Vector3(.003,.011,.0015),paint)
		_round(barrel,Vector3(0,-.004,-.038),.004,.001,bevel)
		_round(barrel,Vector3(0,-.004,-.0387),.0027,.001,black)
		for a in [-.76,.39,1.08]:
			var notch:=_box(socket,Vector3(0,.0224,-.0093).rotated(Vector3.BACK,a),Vector3(.0013,.0025,.001),palette.ink)
			notch.rotation.z=a
	# The metalwork uses the same visibility layers as the wheel pods.
	# Each moving assembly is reduced to one draw per finish.
	_batch_key(socket)
	_batch_key(barrel)

func _batch_key(parent:Node3D) -> void:
	var groups:={}
	for part in parent.get_children():
		if not part is MeshInstance3D:continue
		var finish=part.get_surface_override_material(0)
		if not groups.has(finish):groups[finish]=SurfaceTool.new()
		groups[finish].append_from(part.mesh,0,part.transform)
		part.free()
	for material in groups:
		var mesh:ArrayMesh=groups[material].commit()
		_mesh(parent,mesh,Vector3.ZERO,material)

func drive_key(running:bool,cranking:bool,electric:bool,dt:float) -> void:
	if not is_instance_valid(barrel):return
	var stage:=2 if cranking else 1 if running else 0
	if stage!=last_key:
		witness.emission=Color("ff993d") if cranking else key_color
		witness.emission_energy_multiplier=1.75 if cranking else 1.05 if running else .005
		witness.albedo_color=key_color if stage else Color("303439")
		last_key=stage
	var gain:=1.-exp(-dt*23.)
	if electric:
		key_travel=lerpf(key_travel,.003 if cranking else 0.,gain)
		barrel.position.z=key_travel
	else:
		key_angle=lerpf(key_angle,1.08 if cranking else .39 if running else -.76,gain)
		barrel.rotation.z=key_angle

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
	gt_panel = id=="veloce" and roles.has("oil_gauge")
	tx_panel = id=="tempest" and model.find_child("TX04Tub",true,false)!=null
	ve_panel = id=="volt" and roles.has("energy_graph")
	cn_panel = id=="cinder" and roles.has("oil_gauge")
	kt_panel = id=="kerbside" and model.find_child("KT06Tub",true,false)!=null
	gtr_panel = id=="apex-gt" and model.find_child("GT10Tub",true,false)!=null
	sr_panel = id=="stratos" and model.find_child("SR09Tub",true,false)!=null
	pv_panel = id=="pinnacle" and roles.has("oil_gauge")
	rs_panel = id=="nord" and roles.has("shift_boot")
	_ignition(id)
	_wheel(model,id)
	if rs_panel:
		var domes:=model.find_child("NR03Domes",true,false) as MeshInstance3D
		lamp=domes.material_override as StandardMaterial3D
	elif id=="nord": _nord_rockers()
	if id=="tempest" and not tx_panel: _tempest_carrier(model)
	if id in CARRIERS and not gtr_panel and not sr_panel and not kt_panel and not cn_panel: _panel(id)
	if id in EXTRAS and not ve_panel and not gt_panel and not tx_panel and not pv_panel:
		for role in EXTRAS[id]:
			_switch(role,EXTRAS[id][role],.022 if id=="pinnacle" else .031)
	if gtr_panel: _wipers([Vector3(.456,.649,.862),.686,.492])
	elif sr_panel: _wipers([Vector3(.462,.684,.735),.699,.492])
	elif cn_panel: _wipers([Vector3(.575,.884,.82),.633,.51])
	elif kt_panel: _wipers([Vector3(.560,1.035,.867),.665,.556])
	elif id in BLADES and not roles.has("wiper_left"): _wipers(BLADES[id])
	if ve_panel: _window_controls(Vector3(.619,.612,.084),true)
	if gtr_panel: _window_controls(Vector3(.571,.489,-.095),false)
	if sr_panel: _window_controls(Vector3(.543,.480,-.13),false)
	if cn_panel: _window_controls(Vector3(.608,.495,.085),false)
	if kt_panel:
		_window_controls(Vector3(.594,.684,.124),true)
	if pv_panel:
		_window_controls(Vector3(.485,.390,.016),false)
	if id in DOOR and not roles.has("window_left"):
		_split_glass(model,eye.z)
		if roles.has("window_left"): _window_controls(DOOR[id],id in ["kerbside","veloce"])
	if id not in ["aurora","veloce"] and not rs_panel and not tx_panel and not pv_panel and not kt_panel and not cn_panel and not ve_panel and not sr_panel and not gtr_panel: _repeaters(model)
	if not roles.has("cabin_lamp"):
		var p:=Vector3(0,eye.y+.116,eye.z+.109)
		if ve_panel:p=Vector3(0,1.410,-.089)
		if gtr_panel: p=Vector3(0,1.102,-.05)
		elif sr_panel: p=Vector3(0,1.109,-.052)
		elif id=="stratos": p=Vector3(-.12,.703,.391)
		var socket:=_pivot("cabin_lamp",p)
		_box(socket,Vector3.UP*.009,Vector3(.093,.016,.044),palette.grip)
		lamp=_paint("lamp","ffe4bd",.05,.34,true)
		_box(socket,Vector3.ZERO,Vector3(.079,.007,.034),lamp)
	_instruments(model,id)
	if id=="aurora" and roles.has("dim_switch"):
		for role in SWITCHES:
			if role=="hazard_switch": continue
			_led(role,model.to_local(roles[role].node.global_position)+Vector3(0,-.022,-.002))

func update(state: Dictionary,blink: bool) -> void:
	if not is_instance_valid(frame): return
	var indication:=int(blink) | (int(state.lights)<<1) | (int(state.lamp)<<2) | (int(state.dim)<<3) | (int(state.wipers)<<4)
	if indication==last_indication:return
	last_indication=indication
	if lamp: lamp.emission_energy_multiplier=2.3 if state.lamp else .04
	for role in indicators:
		var active: bool=blink if role=="hazard_switch" else bool(state[role.trim_suffix("_switch")])
		if (ve_panel or pv_panel) and role=="wipers_switch":
			indicators[role].emission=Color("ffb849") if state.wipers==2 else Color("42e8da")
		indicators[role].emission_energy_multiplier=2.6 if active else .01
		indicators[role].albedo_color=indicators[role].emission if active else Color("4a4b4d")

func release() -> void:
	for node in factory_mounts:
		if is_instance_valid(node):node.transform=factory_mounts[node]
	factory_mounts.clear()
	if roles.has("horn_switch") and is_instance_valid(roles.horn_switch.node): roles.horn_switch.node.free()
	if is_instance_valid(pods): pods.free()
	for entry in extra_targets:
		if entry[1].has_meta("neutral"): entry[1].position=entry[1].get_meta("neutral")
	extra_targets.clear()
	for node in attached:
		if is_instance_valid(node): node.free()
	attached.clear()
	faces.clear()
	dial_faces.clear()
	# Preview can close during the 140 ms return stroke.
	if ve_panel:
		for key in pressed:
			if roles.has(key) and is_instance_valid(roles[key].node):
				roles[key].node.transform=roles[key].base
	pressed.clear()
	headlamp_meshes.clear()
	wheel_targets.clear()
	for node in hidden:
		if is_instance_valid(node): node.show()
	if is_instance_valid(frame): frame.free()
	hidden.clear()
	indicators.clear()
	palette.clear()
