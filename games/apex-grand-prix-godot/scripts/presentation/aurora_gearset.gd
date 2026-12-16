extends RefCounted

# Gearbox local coordinates in metres. The driving shaft is concentric with
# the pressure plate. The loose wheels and all three hubs share the output.
const OFFSET = .105
const Y = .44
const RAIL = .345
var steel := _metal("8495a8",.28)
var machined := _metal("c0cad1",.22)
var graphite := _metal("344253",.39)
var bronze := _metal("c89047",.31)
var brass := _metal("ffce76",.24)

static func _metal(color: String, rough: float) -> StandardMaterial3D:
	var finish := StandardMaterial3D.new()
	finish.albedo_color=Color(color)
	finish.roughness=rough
	finish.metallic=.67
	return finish

func _piece(parent: Node3D, title: String, mesh: Mesh, pos: Vector3, finish: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name=title
	part.mesh=mesh
	part.material_override=finish
	part.position=pos
	parent.add_child(part,true)
	return part

func _drum(parent: Node3D, title: String, pos: Vector3, radius: float, length: float, finish: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius=radius
	mesh.bottom_radius=radius
	mesh.height=length
	mesh.radial_segments=36
	var part := _piece(parent,title,mesh,pos,finish)
	part.rotation.x=PI*.5
	return part

func _strut(parent: Node3D, pos: Vector3, size: Vector3, finish: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size=size
	_piece(parent,"Support",mesh,pos,finish)

func _joint(parent: Node3D, title: String, pos: Vector3, role: String = "", index: int = 0) -> Node3D:
	var pivot := Node3D.new()
	pivot.name=title
	pivot.position=pos
	var data := {"source_visible":false,"revealAt":"working","pair":index}
	if role!="": data.motion=role
	pivot.set_meta("extras",data)
	parent.add_child(pivot,true)
	return pivot

func fit(model: Node3D, config: Dictionary) -> bool:
	var box := model.find_child("Gearbox",true,false) as Node3D
	if not box: return false
	var shaft := box.find_child("Transmission counter shaft",true,false) as Node3D
	if not shaft: return false
	if box.has_meta("fitted"): return true
	var wheels := box.find_children("Helical gear wheel*","MeshInstance3D",true,false)
	if wheels.size()!=12: return false
	box.set_meta("fitted",true)
	var linkage := box.find_child("Selector linkage",true,false)
	if linkage: linkage.set_meta("extras",{"source_visible":false})
	# Stop at the rear bearing, before the clutch housing.
	shaft.position.z=.26
	shaft.scale.z=.66/.77
	for gear: MeshInstance3D in wheels:
		var data: Dictionary=gear.get_meta("extras").duplicate(true)
		var n := roundi((gear.position.z-.05)/.08)+1
		var output := int(data.gear_shaft_index)==0
		var factory: float = config.stock[n-1]
		var ratio: float = config.get("values",{}).get("gear%d"%n,factory)
		# Reverse the imported overdrive pair as one rigid body so tooth phase
		# and the opposed helices are preserved across the pitch point.
		gear.position.x=OFFSET if output else 0
		gear.basis=Basis(Vector3.UP,PI)*gear.basis
		data.gear_shaft_index=1 if output else 0
		data.direction=-1 if output else 1
		data.ratio=1/ratio if output else 1.0
		var radius := OFFSET*(ratio if output else 1.0)/(1+ratio)
		if not is_equal_approx(factory,ratio):
			var pair := _counts(ratio)
			data.tooth_count = pair.y if output else pair.x
			data.pitch_radius = radius
			data.gear_module = OFFSET/(pair.x+pair.y)
			gear.basis=Basis.IDENTITY
			gear.mesh=_helical(data.tooth_count,radius,data.gear_module,output)
			gear.set_surface_override_material(0,machined)
		gear.set_meta("extras",data)
		_drum(gear,"Splined hub",Vector3.ZERO,.014,.026,steel)
		for side in [-1,1]:
			_drum(gear,"Recessed web",Vector3(0,0,side*.0102),radius*.78,.0014,graphite)
			_drum(gear,"Turned shoulder",Vector3(0,0,side*.011),maxf(.014,radius*.46),.0014,steel)
		if output:
			# One friction cone faces the selector in each 80 mm bay.
			var toward := 1 if n%2 else -1
			if not is_equal_approx(factory,ratio): toward *= -1
			_drum(gear,"Friction cone",Vector3(0,0,-toward*.016),.021,.008,bronze)
			_drum(gear,"Baulk ring",Vector3(0,0,-toward*.021),.023,.003,brass)
	# Bearing carriers support both shafts and the fork guide.
	var cradle := _joint(box,"Bearing carriers",Vector3.ZERO)
	_drum(cradle,"Selector guide",Vector3(OFFSET,RAIL,.26),.0075,.65,machined)
	for z in [-.035,.565]:
		for x in [0.0,OFFSET]:
			_drum(cradle,"Bearing seat",Vector3(x,Y,z),.033,.021,graphite)
			_drum(cradle,"Bearing race",Vector3(x,Y,z),.025,.024,steel)
			_drum(cradle,"Oil seal",Vector3(x,Y,z),.017,.026,graphite)
		_strut(cradle,Vector3(OFFSET*.5,Y,z),Vector3(OFFSET,.033,.014),graphite)
		_strut(cradle,Vector3(OFFSET,(RAIL+Y)*.5,z),Vector3(.026,Y-RAIL,.013),graphite)
		_drum(cradle,"Rail bush",Vector3(OFFSET,RAIL,z),.016,.031,bronze)
	_drum(cradle,"Release bearing",Vector3(0,Y,.603),.048,.052,graphite)
	_drum(cradle,"Release ring",Vector3(0,Y,.625),.052,.009,machined)
	for i in 3:
		var center := Vector3(OFFSET,Y,.09+i*.16)
		_drum(cradle,"Splines",center,.016,.047,graphite)
		var sleeve := _joint(box,"Sliding dog "+str(i),center,"sleeve",i)
		_drum(sleeve,"Sleeve",Vector3.ZERO,.03,.021,steel)
		for side in [-1,1]:
			_drum(sleeve,"Dog rim",Vector3(0,0,side*.008),.034,.005,machined)
		_strut(sleeve,Vector3(.031,0,0),Vector3(.003,.004,.009),bronze)
		var fork := _joint(box,"Selector fork "+str(i),center,"fork",i)
		_drum(fork,"Sliding bush",Vector3(0,RAIL-Y,0),.014,.028,bronze)
		_strut(fork,Vector3(0,-.066,0),Vector3(.017,.058,.009),bronze)
		# C-shaped fork sits in the groove, clear of the rotating shaft.
		for j in 10:
			var a := PI*(j+.5)/10
			var block := BoxMesh.new()
			block.size = Vector3(.009,.0118,.008)
			var link := _piece(fork,"Fork pad",block,Vector3(cos(a),-sin(a),0)*.0358,bronze)
			link.rotation.z = -a
	return true

# Find an integer tooth pair for a custom ratio. The stock six pairs retain
# the authored meshes. Custom pairs share module, pitch point and helix lead.
static func _counts(ratio: float) -> Vector2i:
	var result := Vector2i(1,1)
	var best := INF
	for tooth in range(16,101):
		var other := roundi(tooth*ratio)
		if other<16: continue
		var error := absf(float(other)/tooth-ratio)
		if error<best:
			result=Vector2i(tooth,other)
			best=error
			if error<.000001: break
	return result

static func _quad(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	for v in [a,b,c,a,c,d]: st.add_vertex(v)

static func _helical(count: int, radius: float, module: float, output: bool) -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var tooth := TAU/count
	var offset := PI+tooth*.5 if output else 0.0
	var twist := tooth*.13*(-1 if output else 1)
	var previous: Array[Vector3]=[]
	for i in count*4+1:
		var ring := i%4
		var r := radius+module*(.84 if ring in [1,2] else -1.02)
		var angle: float = offset+tooth*(floori(i/4.0)+[-.31,-.15,.15,.31][ring])
		var points: Array[Vector3]=[]
		for side in [-1,1]:
			var normal := Vector3(cos(angle+side*twist),sin(angle+side*twist),0)
			points.append(normal*.012+Vector3.BACK*side*.01)
			points.append(normal*r+Vector3.BACK*side*.01)
		if i>0:
			_quad(st,previous[0],previous[1],points[1],points[0])
			_quad(st,previous[1],previous[3],points[3],points[1])
			_quad(st,previous[3],previous[2],points[2],points[3])
			_quad(st,previous[2],previous[0],points[0],points[2])
		previous=points
	st.generate_normals()
	st.index()
	return st.commit()

static func stroke(pair, frame: Dictionary) -> float:
	var gear := int(frame.get("gear",1))
	if not frame.get("shifting",false):
		return _detent(pair,gear)
	var progress := float(frame.get("shiftProgress",.5))
	return _detent(pair,frame.get("shiftFrom",gear))*(1-smoothstep(.04,.38,progress))+_detent(pair,frame.get("targetGear",gear))*smoothstep(.45,.78,progress)

static func _detent(pair, gear: int) -> float:
	# A manual sleeve bridges adjacent gears. A DCT sleeve stores the actual
	# gear numbers that flank it on the shared output shaft.
	var first := int(pair[0]) if pair is Array else int(pair)*2+1
	var second := int(pair[1]) if pair is Array else first+1
	if gear==first: return -.014
	if gear==second: return .014
	return 0
