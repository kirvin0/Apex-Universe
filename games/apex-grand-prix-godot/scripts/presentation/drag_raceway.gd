extends RefCounted
## Local X is surveyed distance from staging, Z is offset to the driver's right.
## No collision, timing or driving data is modified by this venue.
const Instruments = preload("res://scripts/presentation/race_instruments.gd")
const Profile = preload("res://scripts/presentation/render_profile.gd")
const Grain = preload("res://assets/tracks/apex-park-v3-aggregate.png")
const STEEL := Color("637382")
const CLOUD := Color("e4e6df")
const BLUE := Color("154888")
const FLAG := Color("fa5922")
const DARK := Color("172438")
const INK := Color("101922")
const ALLOY := Color("a8b4bc")
const WINDOW := Color("345772")
const SAFFRON := Color("f6ae33")
const CONCRETE := Color("85878a")
const PALE := Color("c7d0cd")
const OXIDE := Color("9d432e")

var stage := Node3D.new()
var rng := RandomNumberGenerator.new()
var detailed := false
var mid := false
var boxes := BoxMesh.new()
var tubes := CylinderMesh.new()
var glass := BoxMesh.new()
var gear := CylinderMesh.new()
var batches := {}

func build(circuit: Node3D, track, quality: String) -> void:
	var start: Dictionary = track.at(track.drag_start_s)
	_surface(circuit, start, track)
	rng.seed = 91367
	detailed = quality in ["high", "cinematic"]
	mid = quality != "low"
	stage.name = "RunwayNine"
	stage.transform = Transform3D(Basis(Vector3(start.tx,0,start.tz), Vector3.UP, Vector3(start.rx,0,start.rz)), Vector3(start.x,start.y,start.z))
	circuit.add_child(stage)
	boxes.material = _finish(.69, .08)
	glass.material = _finish(.21, .53)
	tubes.top_radius = .5
	tubes.bottom_radius = .5
	tubes.height = 1.
	tubes.radial_segments = 12 if mid else 8
	tubes.rings = 0
	tubes.material = _finish(.5, .28)
	gear.top_radius = .5
	gear.bottom_radius = .5
	gear.height = 1.
	gear.radial_segments = 8
	gear.rings = 0
	gear.material = _finish(.92, .0)
	_control()
	_pits()
	_bridge()
	_flush("RaceControl")
	_stand(20.,-1.,4,true)
	_stand(114.,-1.,4,true)
	_stand(127.,1.,3,false)
	_flush("LaunchTerraces")
	_airside()
	_flush("Apron")
	_stand(336.,-1.,4,true)
	_stand(367.,1.,2,false)
	_shutdown()
	_flush("SpeedTrap")
	_track_furniture()
	_landscape()

func _surface(circuit: Node3D, grid: Dictionary, track) -> void:
	var road := circuit.find_child("Mesh",true,false) as MeshInstance3D
	var asphalt := ShaderMaterial.new()
	asphalt.shader = preload("res://scripts/presentation/drag_launch_pad.gdshader")
	asphalt.set_shader_parameter("launch_station", track.drag_start_s)
	asphalt.set_shader_parameter("half_width", track.half_width)
	asphalt.set_shader_parameter("road_grain", Grain)
	road.set_surface_override_material(0, asphalt)
	var finish: Dictionary = track.at(track.drag_start_s+402.336)
	var length := Vector2(finish.x-grid.x,finish.z-grid.z).length()
	var groups := [["Mesh_004","Mesh_005"], ["Mesh_008","Mesh_009","Mesh_010","Mesh_011"],
			["drag-stage-line"],["drag-quarter-mile-finish"],["drag-two-lane-markings"]]
	for i in groups.size():
		var surf := ShaderMaterial.new()
		surf.shader = preload("res://scripts/presentation/drag_trackside.gdshader")
		surf.set_shader_parameter("surface",i)
		surf.set_shader_parameter("finish_offset",length)
		surf.set_shader_parameter("aggregate",Grain)
		surf.set_shader_parameter("grid",Vector2(grid.x,grid.z))
		surf.set_shader_parameter("heading",Vector2(grid.tx,grid.tz))
		for key in groups[i]:
			var part := circuit.find_child(key,true,false) as MeshInstance3D
			if part: part.set_surface_override_material(0,surf)
	# Replace floating legacy billboards with a supported identical pair at the traps.
	for key in ["Mesh_022","Mesh_023","Mesh_024","Mesh_025"]:
		var board := circuit.find_child(key,true,false) as MeshInstance3D
		if board: board.hide()

func _finish(rough: float, metal: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = rough
	mat.metallic = metal
	return mat

# Upload each spatial group in a single buffer per material. Keep large
# silhouettes at every distance, cull whole groups behind the chase camera.
func _part(mesh: Mesh, p: Vector3, size: Vector3, c: Color, rotation := Basis.IDENTITY) -> void:
	if not batches.has(mesh): batches[mesh] = []
	var buf: Array = batches[mesh]
	var b := rotation * Basis.from_scale(size)
	buf.append_array([b.x.x,b.y.x,b.z.x,p.x,b.x.y,b.y.y,b.z.y,p.y,b.x.z,b.y.z,b.z.z,p.z,c.r,c.g,c.b,1.])

func _flush(zone: String) -> void:
	var index := 0
	for mesh: Mesh in batches:
		var data := PackedFloat32Array(batches[mesh])
		var group := MultiMesh.new()
		group.transform_format = MultiMesh.TRANSFORM_3D
		group.use_colors = true
		group.mesh = mesh
		group.instance_count = data.size() >> 4
		group.buffer = data
		var node := MultiMeshInstance3D.new()
		node.name = zone + str(index)
		node.multimesh = group
		if mesh == gear or mesh == glass or mesh is ArrayMesh:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stage.add_child(node)
		index += 1
	batches.clear()

func _box(x: float, y: float, z: float, w: float, h: float, d: float, c: Color, rotation := Basis.IDENTITY) -> void:
	_part(boxes,Vector3(x,y,z),Vector3(w,h,d),c,rotation)

func _strut(a: Vector3, b: Vector3, w: float, c: Color, round_post := false) -> void:
	var length := a.distance_to(b)
	var orientation := Basis(Quaternion(Vector3.UP,(b-a)/length))
	_part(tubes if round_post else boxes,(a+b)*.5,Vector3(w,length,w),c,orientation)

func _sign(p: Vector3, yaw: float, caption: String, height: float, color := CLOUD) -> void:
	var label := Label3D.new()
	label.text = caption
	label.name = caption.to_pascal_case()
	label.font = Instruments.italic(770)
	label.font_size = 100
	label.pixel_size = height*.01
	label.outline_size = 0
	label.modulate = color
	label.double_sided = false
	label.position = p
	label.rotation.y = yaw
	label.visibility_range_end = 370. if height >= .85 else 205.
	Profile.soften_scenery(label)
	stage.add_child(label)

func _ribbon(x: float, y: float, z: float, length: float, h: float, side: float) -> void:
	var n := ceili(length/2.5)
	for i in n:
		var at := x + ((i+.5)/n-.5)*length
		_part(glass,Vector3(at,y,z),Vector3(length/n-.07,h,.12),WINDOW.lerp(STEEL,rng.randf_range(.04,.44)))
		_box(at-length/(2*n),y,z-side*.06,.102,h,.19,DARK)
	_box(x,y+.27*h,z-.083*side,length,.094,.1,INK)

func _rail(x: float, y: float, z: float, length: float) -> void:
	_box(x,y+1.02,z,length,.076,.064,ALLOY)
	_box(x,y+.53,z,length,.046,.048,STEEL)
	var n := ceili(length/2.45)
	for j in n+1:
		_box(x-length*.5+j*length/n,y+.5,z,.063,1.06,.062,STEEL)

func _control() -> void:
	# Communications deck and cantilevered timing gallery above the old office.
	_box(62,8,-30,10.6,10.1,8.,DARK)
	_box(66.5,9.1,-34,3.8,18.75,4.7,CLOUD)
	for i in 6:
		_box(66.5,1.1+i*3.,-34,3.92,.94,4.85,FLAG)
	for i in 3:
		var y := 5.2+3.46*i
		_box(61.5,y,-26.4,18.+i*1.6,.53,10.6,DARK)
		_box(61.5,y+.37,-26.25,18.1+i*1.6,.22,10.85,FLAG if i==2 else CLOUD)
		_ribbon(61.5,y+1.89,-22.6,16.+i*1.6,2.52,-1.)
		for end in [-1,1]:
			var a: float = 61.5+(8.+.8*i)*end
			_part(glass,Vector3(a,y+1.84,-27),Vector3(.16,2.7,8.9),WINDOW)
			for j in 5:_box(a,y+1.8,-22.65-2.*j,.24,2.6,.12,STEEL)
		_rail(61.5,y+.36,-21.15,17.+i)
	_box(61.5,15.75,-26.5,23.,.58,12.7,CLOUD)
	_box(61.5,16.12,-26.5,21.,.19,11.3,DARK)
	_box(61.5,17.41,-29,14.,2.55,3.,BLUE)
	_sign(Vector3(61.5,17.38,-27.45),0.,"RACE CONTROL",1.33)
	_box(50.36,10.45,-26.5,.4,5.86,5.88,FLAG)
	_sign(Vector3(50.11,10.43,-26.5),-PI*.5,"09",3.42)
	for a in [54.,65.,67.]:
		var h := rng.randf_range(3.,7.6)
		_strut(Vector3(a,16,-30),Vector3(a,16+h,-30),.14,STEEL,true)
		_box(a,16+h,-30,.17,.37,.17,CLOUD)
		for j in 3:_box(a,15.6+h-j*.56,-30,1.51,.06,.076,DARK)
	for a in [52.,71.]:
		_box(a,2.66,-24.5,.76,5.32,.86,CONCRETE)

func _pits() -> void:
	# The original four garage doors remain visible under a glazed club deck.
	_box(40,8.13,32.75,39.,.62,14.4,DARK)
	_box(40,9.89,34.,37.,3.18,13.,STEEL)
	_ribbon(40,9.92,27.28,37.,2.73,1.)
	_box(40,11.73,33,40.,.57,15.65,CLOUD)
	_box(40,12.03,33,39.6,.17,15.35,BLUE)
	_box(40,7.94,25.24,39.1,1.38,.75,BLUE)
	_sign(Vector3(40,7.95,24.8),PI,"RUNWAY    /    MOTOR CLUB",1.06)
	_rail(40,8.65,25.36,38.)
	for j in 5:
		var a := 20.6+j*9.68
		_box(a,4.,25.7,.69,8.18,.79,ALLOY)
		_box(a,1.2,25.7,.76,2.42,.89,FLAG)
		if j<4:
			_box(a+3.,5.73,26.9,2.04,1.55,.18,INK)
			_sign(Vector3(a+3.,5.73,26.78), PI, "0"+str(j+1),1.01)
			_box(a+4.6,4.76,25.15,7.56,.16,3.51,CLOUD)
	for a in [6.,15.,78.,87.,96.]:
		_tent(a,21.,BLUE if a<15 or a==87 else FLAG)
	for j in 6:_box(27+j*5.,12.61,35.,3.,1.,4.,ALLOY)
	_box(71,4.5,27,6.,9.,10.,STEEL)
	_box(71,8.9,27,6.35,.32,10.38,FLAG)

func _tent(x: float,z: float,c: Color) -> void:
	for end in [-1.,1.]:
		_box(x+1.94*end,3.89,z,4.22,.14,6.18,c,Basis(Vector3.BACK,-.34*end))
		_box(x+3.91*end,3.06,z,.13,.43,6.13,c)
		for side in [-1.,1.]:
			_box(x+3.72*end,1.46,z+2.86*side,.089,3.38,.089,ALLOY)
		_box(x,3.06,z+3.04*end,7.82,.38,.1,CLOUD)
	_box(x,1.28,z+2.85,7.4,2.86,.11,DARK)
	_box(x,.58,z,4.9,1.14,1.22,STEEL)

func _bridge() -> void:
	# Open lower chord at 8.6 metres. The original timing tree is 57 m nearer.
	for side in [-1.,1.]:
		var z: float = side*18.1
		_box(69,4.62,z,2.1,9.42,1.72,STEEL)
		_box(67.92,4.96,z,.19,7.8,1.19,BLUE)
		_box(69,.81,z,2.77,1.85,2.15,CONCRETE)
		_strut(Vector3(69,6.1,z),Vector3(69,9.,z*.855),.4,ALLOY)
	_box(69,8.94,0,3.8,.46,40.,INK)
	_box(69,10.89,0,2.97,3.53,39.,WINDOW)
	_box(69,12.76,0,4.3,.28,40.,PALE)
	_box(66.94,10.96,0,.26,3.74,18.,BLUE)
	_box(66.94,9.15,0,.32,.18,18.,FLAG)
	_sign(Vector3(66.74,11.02,0),-PI*.5,"RUNWAY   /   09",1.62)
	for side in [-1.,1.]:
		for j in 6:
			var z: float = side*(9.5+1.93*j)
			_box(67.35,10.86,z,.24,3.55,.14,ALLOY)
			if j<5:_strut(Vector3(67.35,9.2,z),Vector3(67.35,12.63,z+side*1.93),.119,ALLOY)
		for j in 3:
			_box(66.77,11.,side*(7.45+j*.54),.07,2.5,.38,FLAG if j==2 else CLOUD,Basis(Vector3.RIGHT,side*.33))
	for j in 7:_box(69,8.68,-15.+j*5.,3.77,.16,.12,STEEL)

func _stand(x: float, side: float, sections: int, covered: bool) -> void:
	var length := 16.*sections
	var rows := 13 if covered else 9
	var base := 18.2
	var far := base+rows*.91
	var top := 1.53+rows*.48
	_box(x,top*.5-.4,side*far,length,top+.8,.57,STEEL)
	_box(x,.66,side*base,length,1.85,.56,CONCRETE)
	for row in rows:
		var y := 1.35+row*.48
		var z := (base+row*.91)*side
		_box(x,y,z,length,.54,1.,CONCRETE)
		for i in sections:
			var bx := x-length*.5+8.+i*16.
			var seats := BLUE if (i+floori(row/4.))%3 else FLAG
			_box(bx,y+.39,z,14.4,.29,.45,seats)
			_box(bx,y+.64,z+.24*side,14.4,.47,.12,seats)
			for k in 19:
				var take := rng.randf()
				var px := bx-6.72+k*.747+rng.randf_range(-.08,.08)
				var h := rng.randf_range(.62,.95)
				var shirt: Color = [DARK,INK,BLUE,CLOUD,OXIDE,FLAG,SAFFRON,STEEL,PALE][rng.randi_range(0,8)]
				var skin: Color = [Color("c4916e"),Color("825540"),Color("edbf94")][rng.randi_range(0,2)]
				if take > (.79 if covered else .62) or (not mid and k%2): continue
				_part(gear,Vector3(px,y+.77,z-.15*side),Vector3(.51,h,.4),shirt)
				_part(gear,Vector3(px,y+.862+h*.5,z-.23*side),Vector3(.247,.29,.252),skin)
				if detailed:
					_part(gear,Vector3(px,y+.993+h*.5,z-.23*side),Vector3(.29,.145,.288),DARK if k%4 else shirt)
	_box(x,2.,side*(base-.55),length,1.44,.15,BLUE)
	_box(x,2.67,side*(base-.55),length,.12,.19,FLAG)
	_rail(x,2.72,side*(base-.6),length)
	for i in sections+1:
		var bx := x-length*.5+i*16.
		_strut(Vector3(bx,1.4,base*side),Vector3(bx,top,far*side),.31,ALLOY)
		_box(bx,top*.54,far*side,.61,top*1.26,.62,ALLOY)
		if covered:
			_box(bx,6.5,(far+.9)*side,.48,14.,.52,ALLOY)
			_strut(Vector3(bx,9.75,(far+.94)*side),Vector3(bx,12.24,(base+.2)*side),.25,DARK)
			_strut(Vector3(bx,15.4,(far+.94)*side),Vector3(bx,12.68,(base-.18)*side),.13,ALLOY)
			_box(bx,14.37,(far+.94)*side,.26,2.35,.27,STEEL)
			_strut(Vector3(bx,7.33,(far+.94)*side),Vector3(bx,11.9,(far-5.3)*side),.39,STEEL)
	if covered:
		var centre := side*(base+far)*.5
		_box(x,12.22,centre,length+1.2,.36,far-base+3.,CLOUD,Basis(Vector3.RIGHT,side*.049))
		_box(x,12.36,(base-1.47)*side,length+1.22,.96,.29,DARK)
		_box(x,12.79,(base-1.47)*side,length+1.28,.19,.35,FLAG)
		for j in sections*4:
			_box(x-length*.5+j*4.,11.87,centre,.18,.52,far-base+2.9,STEEL,Basis(Vector3.RIGHT,side*.049))
	for i in sections:
		var bx := x-length*.5+8.+16.*i
		for j in 3:_box(bx+j*.48,1.98,(base-.66)*side,.29,1.19,.07,CLOUD,Basis(Vector3.BACK,-.39))

func _track_furniture() -> void:
	# Masts, fence panels and survey boards clear the whole 30 m apron.
	for side in [-1.,1.]:
		for i in 12:
			var x := 1.+i*43.+(11. if side>0. else 0.)
			var h := 14.8 if i<4 or i in [8,9] else 11.6
			var z: float = 16.83*side
			_strut(Vector3(x,-.3,z),Vector3(x,h,z),.22,STEEL,true)
			_box(x,1.26,z,.49,2.63,.49,INK)
			_box(x,h,z,3.55,1.28,.32,DARK)
			_box(x,h,z-side*.24,3.24,.993,.17,PALE)
			for k in 5:_box(x-1.27+.63*k,h,z-side*.37,.51,.79,.14,CLOUD)
			_strut(Vector3(x,h-2.,z),Vector3(x+1.5,h,z),.095,STEEL)
			_strut(Vector3(x,h-2.,z),Vector3(x-1.5,h,z),.095,STEEL)
		for span in [Vector2(-6,150),Vector2(300,392)]:
			var z:float=15.53*side
			for i in range(int(span.x),int(span.y)+1,4):
				_box(i,1.89,z,.092,4.18,.094,STEEL)
				_strut(Vector3(i,3.97,z),Vector3(i,4.56,z-.46*side),.084,STEEL)
			for j in [1.32,2.78,3.96,4.55]:
				_box((span.x+span.y)*.5,j,z-(.46*side if j>4. else 0.),span.y-span.x,.054,.054,STEEL)
		for s in [18.288,100.584,201.168,304.8,446.]:
			var z:float = side*17.11
			_box(s,3.1,z,.23,6.42,.34,STEEL)
			_box(s,5.87,z,.27,1.89,2.77,BLUE if s<400 else FLAG)
			_box(s-.17,4.98,z,.1,.18,2.81,FLAG if s<400 else CLOUD)
			var mark := "60 FT" if s<20 else ("330" if s<120 else ("1/8" if s<220 else ("1000" if s<400 else "OUT")))
			_sign(Vector3(s-.23,5.87,z),-PI*.5,mark,.86)
		_flush("LeftBank" if side<0. else "RightBank")

func _airside() -> void:
	# Concrete hardstands cover the slopes beyond the two crash walls.
	for side in [-1.,1.]:
		_box(255,-2.61,side*46.,530.,5.,61.,CONCRETE)
		_box(255,-.071,side*22.2,529.,.106,12.,STEEL)
		_box(259,-.011,side*24.,520.,.014,.18,SAFFRON)
		for a in [170.,184.,198.,212.,226.,240.,254.,268.,282.]:
			_box(a,-.009,side*20.,.15,.016,5.,PALE)
	_hangar(179.,1.,42.,BLUE,"02")
	_hangar(265.,1.,46.,FLAG,"03")
	_hangar(269.,-1.,31.,BLUE,"05")
	_hangar(427.,1.,34.,DARK,"06")
	_tower(208.,-1.)
	_plane(224.,1.)
	_plane(159.,-1.)
	_plane(304.,1.)
	for a in [228.,237.,246.]:
		_part(tubes,Vector3(a,3.42,-42.),Vector3(8.1,7.36,8.1),PALE)
		_part(tubes,Vector3(a,5.6,-42.),Vector3(8.16,.83,8.16),OXIDE)
		_part(tubes,Vector3(a,7.17,-42.),Vector3(8.23,.29,8.23),STEEL)
		_box(a,3.59,-37.9,.45,7.7,.19,STEEL)
	for j in 9:
		_truck(163+j*8.6, -1. if j>3 else 1.,j)
	for j in 5:_truck(243.+j*9.,1.,j+2)
	for j in 3:_truck(487.+j*9.,-1.,j+1)
	for a in [149.,241.,289.,392.,482.]:
		_sock(a, -1. if a in [241.,392.] else 1.)
	# Crew paddock, trailer service bay and asphalt marshal refuge.
	for a in [314.,324.,334.]:_tent(a,22.,CLOUD if a<330 else FLAG)
	for a in [57.,153.,282.,388.,453.]:
		_box(a,1.57,18.42,3.2,3.6,3.06,BLUE)
		_part(glass,Vector3(a,2.43,18.42),Vector3(3.35,1.39,3.2),WINDOW)
		_box(a,3.35,18.42,4.,.22,3.9,CLOUD)
		_box(a,1.68,18.42,3.35,.17,3.23,FLAG)

func _hangar(x: float,side: float,w: float,accent: Color,number: String) -> void:
	var z: float = side*48.
	_box(x,4.87,z,w,10.36,25.,STEEL)
	_box(x,9.43,z,w+.45,1.2,25.55,accent)
	_box(x,7.72,z,w+.1,1.06,25.13,WINDOW)
	_box(x,4.27,z-side*12.69,w*.76,8.36,.41,INK)
	for i in 6:
		var px := x+(i-2.5)*w*.121
		_box(px,4.14,z-side*12.94,w*.117,8.28,.21,ALLOY)
		_part(glass,Vector3(px,6.42,z-side*13.08),Vector3(w*.11,.93,.12),WINDOW)
		if mid:
			for k in 5:_box(px,1.03+k*.81,z-side*13.05,w*.117,.062,.1,CONCRETE)
	for end in [-1.,1.]:
		_box(x+end*w*.25,11.31,z,w*.52,.44,26.36,PALE,Basis(Vector3.BACK,-end*.128))
		for j in 6:
			_box(x+end*w*.501,5.,z-11.65*side+j*4.68*side,.36,10.12,.28,DARK)
		_part(glass,Vector3(x+end*w*.504,6.91,z),Vector3(.32,1.62,24.6),WINDOW)
		_box(x+end*w*.505,10.63,z,.39,1.5,24.78,STEEL)
	_box(x,10.61,z,w*.54,2.32,25.38,STEEL)
	_box(x-w*.5-.34,5.43,z-6.57*side,.32,6.65,7.41,accent)
	_sign(Vector3(x-w*.5-.55,5.43,z-6.57*side),-PI*.5,number,4.43)

func _tower(x: float,side: float) -> void:
	var z: float = side*37.
	_box(x,2.76,z,17.,6.4,15.,ALLOY)
	_box(x,11.12,z,6.,20.,6.,CLOUD)
	_box(x,11.12,z-side*2.99,2.01,19.5,.25,BLUE)
	_box(x,5.75,z,17.4,.59,15.55,FLAG)
	for j in 5:_box(x-3.04,7.48+j*2.62,z,.18,1.,2.7,DARK)
	for y in [19.25,22.26,26.63]:
		_box(x,y,z,11.5,.57,11.5,DARK)
		_box(x,y+.31,z,11.57,.14,11.57,CLOUD)
	_box(x,21,z,8.,2.8,8.,ALLOY)
	_part(glass,Vector3(x,24.55,z),Vector3(10.,3.72,10.),WINDOW)
	for i in 5:
		for end in [-1.,1.]:
			_box(x-5.+2.5*i,24.55,z+end*5.,.13,4.,.21,DARK)
			_box(x+end*5.,24.55,z-5.+2.5*i,.21,4.,.13,DARK)
	_strut(Vector3(x,26,z),Vector3(x,34,z),.19,CLOUD,true)
	_box(x,30.52,z,5.61,.64,.84,FLAG,Basis(Vector3.UP,.48))
	for end in [-1.,1.]:_rail(x,22.45,z+end*5.58,11.)

func _plane(x: float,side: float) -> void:
	# Small twin turboprops on the static flight line. Nose points upstream.
	var z := side*(53. if x==224. else 35.1)
	var axis := Basis(Vector3.BACK,PI*.5)
	_part(tubes,Vector3(x,2.61,z),Vector3(2.42,14.,2.42),CLOUD,axis)
	for j in 6:
		var u := float(j)
		_part(tubes,Vector3(x-7.22-.35*u,2.51-.039*u,z),Vector3(2.21-.31*u,.44,2.21-.31*u),WINDOW if j<2 else CLOUD,axis)
		_part(tubes,Vector3(x+7.25+.51*u,2.62+.16*u,z),Vector3(2.37-.27*u,.54,2.37-.27*u),CLOUD,axis)
	for end in [-1.,1.]:
		_box(x-1.,3.55,z+end*5.32,2.55,.29,10.58,CLOUD,Basis(Vector3.RIGHT,-.041*end))
		_box(x-1.,3.99,z+end*10.54,2.51,.39,.39,FLAG)
		_box(x+8.64,3.94,z+end*1.77,1.6,.24,3.57,PALE)
		_part(tubes,Vector3(x-1.57,3.17,z+end*3.51),Vector3(1.11,4.1,1.11),BLUE,axis)
		for i in 3:
			_box(x-3.74,3.15,z+end*3.51,.13,.17,3.32,INK,Basis(Vector3.RIGHT,i*PI/3.+.24))
		for j in 9:_box(x-5.31+1.12*j,2.91,z+end*1.15,.58,.54,.11,DARK)
		_box(x,2.32,z+end*1.18,13.8,.31,.13,BLUE)
		_strut(Vector3(x,2.,z),Vector3(x,.46,z+end*2.04),.19,STEEL)
		_part(tubes,Vector3(x,.45,z+end*2.04),Vector3(.92,.44,.92),INK,Basis(Vector3.RIGHT,PI*.5))
	_box(x+9.1,5.07,z,2.34,4.12,.28,BLUE,Basis(Vector3.BACK,-.39))
	_box(x+9.84,6.87,z,2.54,.56,.34,FLAG)
	_box(x-7.,.98,z,.15,1.37,.15,STEEL)
	_part(tubes,Vector3(x-7.,.3,z),Vector3(.73,.44,.73),INK,Basis(Vector3.RIGHT,PI*.5))

func _truck(x: float,side: float,id: int) -> void:
	var z := side*27.5
	var tint: Color = [CLOUD,BLUE,OXIDE,SAFFRON,FLAG][id%5]
	_box(x,2.48,z,2.75,3.02,9.1,tint)
	_box(x,1.07,z,2.56,.63,13.3,DARK)
	_box(x,2.12,z-side*6.04,2.8,2.7,2.95,PALE)
	_part(glass,Vector3(x,2.66,z-side*6.16),Vector3(2.85,1.02,2.96),INK)
	_box(x,1.28,z-side*7.58,2.04,.63,.24,INK)
	_box(x,3.56,z-side*6.15,2.84,.26,2.87,tint)
	for end in [-1.,1.]:
		_box(x+end*1.05,1.2,z-side*7.58,.44,.24,.14,CLOUD)
		for axle in [-5.64,2.83,4.01]:
			_part(tubes,Vector3(x+end*1.27,.53,z+axle*side),Vector3(1.22,.47,1.22),INK,Basis(Vector3.BACK,PI*.5))

func _sock(x: float,side: float) -> void:
	var z := 22.7*side
	_strut(Vector3(x,-.3,z),Vector3(x,10.,z),.153,PALE,true)
	var axis := Vector3(.73,-.17,.67).normalized()
	for i in 7:
		var d := 1.31-.138*i
		_part(tubes,Vector3(x,9.6,z)+axis*(.39+i*.74),Vector3(d,.76,d),FLAG if i%2==0 else CLOUD,Basis(Quaternion(Vector3.UP,axis)))

func _shutdown() -> void:
	for side in [-1.,1.]:
		var z: float = side*21.35
		for t in [-1.,1.]:
			_box(414.,3.55,z+3.46*t,.39,7.35,.47,STEEL)
			_box(414.,.57,z+3.46*t,1.44,1.59,1.27,CONCRETE)
		_box(414,6.41,z,.84,4.87,10.18,DARK)
		_box(413.54,8.52,z,.154,.35,10.21,FLAG)
		_box(413.51,5.63,z,.14,2.4,9.78,INK)
		_sign(Vector3(413.42,7.62,z),-PI*.5,"SPEED   TRAP",1.17)
		_sign(Vector3(413.4,5.7,z),-PI*.5,"402.34 M",1.78,SAFFRON)
		for j in 8:
			var x := 467.+j*6.6
			_box(x,1.33,side*16.23,.31,2.64,.34,STEEL)
			_box(x,2.2,side*16.23,.34,1.6,1.81,DARK)
			for k in [-1.,1.]:
				_box(x-.23,2.2+k*.32,side*16.23,.087,.23,1.05,FLAG,Basis(Vector3.RIGHT,side*k*.53))
		# The authored driving mesh ends 115 m after the traps. Carry
		# the two sight lines into the airport without altering the route.
		_box(620.,-.52,side*29.,210.,.87,58.,CONCRETE)
		_box(673.,-.074,side*7.5,312.,.089,15.,STEEL)
		_box(673.,-.021,side*6.11,312.,.012,.23,CLOUD)
		for i in 12:
			_box(534.+i*17.,.02,side*10.,7.14,.029,.33,SAFFRON,Basis(Vector3.UP,side*.44))
			_box(534.+i*17.,.41,side*15.51,.34,1.28,.34,FLAG)
		for j in 5:
			_box(556.,.007,side*(.91+j*1.14),12.,.034,.61,PALE)
	_hangar(571.,-1.,49.,OXIDE,"07")
	_hangar(622.,1.,62.,BLUE,"08")
	_tower(671.,1.)
	for j in 6:_tent(525.+j*8.6,26.,CLOUD if j%2 else BLUE)
	for j in 12:_box(589.+j*15.,0.,0.,6.2,.024,.22,CLOUD)

func _landscape() -> void:
	# Two independent ridges. Variation is continuous around the azimuth,
	# and the profile dips at the runway end to keep the direction legible.
	var noise := FastNoiseLite.new()
	noise.seed = 6387
	noise.frequency = .003
	noise.fractal_octaves = 4
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 576 if mid else 288
	var rings := 22 if mid else 14
	var idx := 0
	for k in 2:
		for j in rings:
			var t := j/float(rings-1)
			var r := lerpf(433.,868.,t)+k*497.
			for i in steps:
				var a := i*TAU/steps
				var x := cos(a)*(r+176.)
				var z := sin(a)*r
				var peak := noise.get_noise_2d(x*.84,z*1.23)
				var rib := noise.get_noise_2d(x*.36-510.,z*.48)
				var crest := 1.-smoothstep(.72,.958,t)
				var valley := .46+.54*smoothstep(.03,.65,absf(sin(a+.048)))
				var h := (74.+85.*k+peak*43.+rib*71.)*valley
				var y := (smoothstep(.0,.62,t)*crest)*(maxf(h,42.)+33.)-29.
				mesh.add_vertex(Vector3(248.+x,y,z))
				if j<rings-1:
					var v := idx+j*steps+i
					var next := idx+j*steps+(i+1)%steps
					for id in [v,v+steps,next,next,v+steps,next+steps]:mesh.add_index(id)
		idx+=rings*steps
	mesh.generate_normals()
	var terrain := MeshInstance3D.new()
	terrain.name = "SandstoneRange"
	terrain.mesh = mesh.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/presentation/drag_sandstone.gdshader")
	mat.set_shader_parameter("stone",preload("res://assets/tracks/sierra-alta-stone-grain.png"))
	terrain.material_override = mat
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(terrain)
	# Outlying hangars, ridge-side groves and skyline break up the service road.
	for j in 17:
		var x := -54.+j*47.
		var side := -1. if j%2 else 1.
		var h := rng.randf_range(4.,12.)
		var z := side*rng.randf_range(88.,120.)
		_box(x,h*.5-5.,z,46.,h+10.,31.,CONCRETE)
		_box(x,h,z,47.,.71,32.,ALLOY)
		_box(x,h-1.6,z,46.6,1.27,31.6,STEEL)
	_flush("FarApron")
	var trees := preload("res://scripts/presentation/sierra_alta_alpine_remaster.gd")._meshes("trees")
	for j in (116 if mid else 61):
		var x := rng.randf_range(-74.,827.)
		var z := rng.randf_range(70.,82.)*(-1. if j%2 else 1.)
		var species := "RidgePineFar" if j%3 else "AlpineSpruceFar"
		var tree: Mesh = trees.get(species)
		if tree:
			var scale := rng.randf_range(.62,1.32)
			_part(tree,Vector3(x,-.56,z),Vector3.ONE*scale,Color("eed49d"),Basis(Vector3.UP,rng.randf()*TAU))
	_flush("TreeLine")
