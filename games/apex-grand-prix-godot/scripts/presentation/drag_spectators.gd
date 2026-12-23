extends RefCounted
## One mesh per pose, reused across stands. +Z faces the runway. Coordinates
## are in metres relative to the spectator's tread, not the top of the bench.
const FABRIC := Color(1,0,0)
const SKIN := Color(0,1,0)
const JEANS := Color(0,0,1)
const HAIR := Color(0,0,0)
const POSES := 6
var templates: Array[ArrayMesh] = []
var buckets: Array = []
var random := RandomNumberGenerator.new()
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colours := PackedColorArray()
var indices := PackedInt32Array()
var distant := PackedInt32Array()

func _init() -> void:
	random.seed = 238921
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/presentation/drag_spectators.gdshader")
	for pose in POSES:
		buckets.append([])
		var mesh := _person(pose)
		mesh.surface_set_material(0,mat)
		templates.append(mesh)

func seat(pos: Vector3, side: float, shirt: Color, standing: bool) -> void:
	var pose := random.randi_range(4,5) if standing else (3 if random.randf()<.12 else random.randi_range(0,2))
	var height := random.randf_range(.89,1.08)
	var size := Vector3(random.randf_range(.86,1.14),height,1.)
	var yaw := (0. if side<0. else PI)+random.randf_range(-.42,.42)
	# Scale from the seat cushion for seated poses. Keep the standing feet
	# on the concrete in front of the bench.
	if standing: pos.z -= side*.32
	else: pos.y += (1.-height)*.4
	var b := Basis(Vector3.UP,yaw)*Basis.from_scale(size)
	var c := shirt.srgb_to_linear()
	buckets[pose].append_array([b.x.x,b.y.x,b.z.x,pos.x,b.x.y,b.y.y,b.z.y,pos.y,b.x.z,b.y.z,b.z.z,pos.z,c.r,c.g,c.b,random.randf()])

func flush(stage: Node3D, section: String) -> void:
	for pose in POSES:
		if buckets[pose].is_empty(): continue
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.use_custom_data = true
		m.mesh = templates[pose]
		m.instance_count = buckets[pose].size() >> 4
		m.buffer = PackedFloat32Array(buckets[pose])
		var group := MultiMeshInstance3D.new()
		group.name = "Fans"+section+str(pose)
		group.multimesh = m
		group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stage.add_child(group)
		buckets[pose].clear()

# A loft of elliptical rings. The second index stream uses alternate
# meridians, dropping accessories that occupy less than a pixel at distance.
func _loft(origin: Vector3, basis: Basis, rings: Array, cloth: Color, sides := 6, detail := false) -> void:
	var base := vertices.size()
	for j in rings.size():
		var ring: Vector4 = rings[j] # elevation, half width, depth, forward offset
		var ao := .68 if j==0 else .92 if j==1 else 1.
		for i in sides:
			var a := i*TAU/sides
			var axis := Vector3(cos(a),0,sin(a))
			var cap := -.76 if j==0 else .76 if j==rings.size()-1 else 0.
			vertices.append(origin+basis*Vector3(axis.x*ring.y,ring.x,axis.z*ring.z+ring.w))
			normals.append(basis*(axis+Vector3.UP*cap).normalized())
			colours.append(Color(cloth,ao))
			if j==0: continue
			var v := base+(j-1)*sides
			var a0 := v+i
			var a1 := v+(i+1)%sides
			indices.append_array(PackedInt32Array([a0,a1,a0+sides,a1,a1+sides,a0+sides]))
			if not detail and i%2==0:
				var a2 := v+(i+2)%sides
				distant.append_array(PackedInt32Array([a0,a2,a0+sides,a2,a2+sides,a0+sides]))
	# End caps are recessed at joints. Close the top for overhead views.
	var last := vertices.size()-sides
	for i in range(1,sides-1):
		indices.append_array(PackedInt32Array([last,last+i,last+i+1,base,base+i+1,base+i]))
	if not detail:
		for i in range(2,sides-2,2):
			distant.append_array(PackedInt32Array([last,last+i,last+i+2,base,base+i+2,base+i]))

func _limb(a: Vector3,b: Vector3,r: float,end: float,tint: Color,detail := false) -> void:
	var axis := (b-a).normalized()
	var orientation := Basis(Quaternion(Vector3.UP,axis))
	_loft(a,orientation,[Vector4(-r*.36,r,r,0),Vector4(a.distance_to(b)+end*.38,end,end,0)],tint,6,detail)

func _person(pose: int) -> ArrayMesh:
	vertices.clear()
	normals.clear()
	colours.clear()
	indices.clear()
	distant.clear()
	var standing := pose>=4
	var lean: float = [.065,.16,.03,.09,.015,.04][pose]
	var hip := Vector3(0,.927 if standing else .487,0)
	_loft(hip,Basis.IDENTITY,[
		Vector4(-.067,.164,.123,0),Vector4(-.018,.176,.126,0),
		Vector4(.088,.152,.108,lean*.2),Vector4(.269,.166,.11,lean*.63),
		Vector4(.397,.195,.119,lean*.83),Vector4(.469,.205,.106,lean),
		Vector4(.502,.181,.092,lean),Vector4(.539,.077,.081,lean)],FABRIC,10)
	_loft(hip,Basis.IDENTITY,[Vector4(.526,.089,.092,lean),Vector4(.55,.078,.079,lean)],JEANS,8,true)
	# Separate jaw, forehead, neck, hairline and cap brim.
	var head := hip+Vector3(0,.673,lean+.051)
	var turn := Basis(Vector3.UP,(pose-2.5)*.136)
	_limb(head+Vector3(0,-.2,-.04),head+Vector3(0,-.06,0),.071,.061,SKIN)
	_loft(head,turn,[Vector4(-.128,.045,.061,.032),Vector4(-.06,.091,.101,.012),
		Vector4(.045,.097,.109,0),Vector4(.11,.069,.079,-.008)],SKIN,10)
	# Recessed eyes and a short nose help a profile read above the guardrail.
	for s: int in [-1,1]:
		var brow := head+turn*Vector3(s*.039,.013,.105)
		_limb(brow,brow+turn*Vector3(s*.014,.002,-.006),.012,.01,HAIR,true)
	_limb(head+turn*Vector3(0,.01,.101),head+turn*Vector3(0,-.038,.128),.012,.018,SKIN,true)
	var cap := pose in [1,4]
	_loft(head,turn,[Vector4(.038,.106,.12,-.009),Vector4(.108,.093,.104,-.01),
		Vector4(.149,.044,.061,-.013)],FABRIC if cap else HAIR,10)
	if cap:
		_loft(head,turn,[Vector4(.026,.108,.103,.08),Vector4(.05,.107,.099,.08)],FABRIC,8,true)
	if pose==2:
		_limb(head+Vector3(0,-.18,-.116),head+Vector3(0,.064,-.051),.084,.108,HAIR)
	if pose in [0,1,5]:
		_loft(head,turn,[Vector4(-.019,.098,.053,.065),Vector4(.022,.101,.061,.06)],HAIR,8,true)
	for side: int in [-1,1]:
		var knee := Vector3(.131*side,.475,.034 if standing else .345)
		var shoe := Vector3(side*.137,.068,.018*side if standing else .357)
		_limb(hip+Vector3(.087*side,0,0),knee,.099,.074,JEANS)
		_limb(knee,shoe,.077,.05,JEANS)
		_limb(shoe+Vector3(0,0,-.038),shoe+Vector3(0,-.018,.142),.066,.049,HAIR,true)
		var shoulder := hip+Vector3(side*.189,.446,lean)
		var elbow := shoulder+Vector3(side*.05,-.27,.101)
		var wrist := hip+Vector3(side*.113,.11,.342)
		match pose:
			1: # Leaning over the knees
				elbow += Vector3(0,-.058,.09)
				wrist = hip+Vector3(.039*side,.128,.471)
			2: # Clapping
				wrist = hip+Vector3(.052*side,.42,.365)
			3: # Filming with both hands
				elbow += Vector3(0,.101,.099)
				wrist = hip+Vector3(.09*side,.58,.406)
			4: # One arm up
				if side==1:
					elbow = shoulder+Vector3(.17,.214,.057)
					wrist = elbow+Vector3(.025,.227,.098)
				else: wrist = elbow+Vector3(0,-.24,.049)
			5: # Applauding above the head
				elbow = shoulder+Vector3(.112*side,.232,.064)
				wrist = elbow+Vector3(-.175*side,.211,.072)
		var hem := shoulder.lerp(elbow,.63)
		_loft(shoulder,Basis.IDENTITY,[Vector4(-.052,.075,.08,0),Vector4(.013,.079,.081,0),Vector4(.054,.041,.046,0)],FABRIC,8,true)
		_limb(shoulder,hem,.081,.072,FABRIC)
		_limb(hem,elbow,.061,.051,SKIN)
		_limb(elbow,wrist,.058,.039,SKIN)
		var finger := wrist+(wrist-elbow).normalized()*.092
		_limb(wrist,finger,.048,.035,SKIN,true)
	if pose==3:
		_limb(hip+Vector3(-.082,.625,.424),hip+Vector3(.082,.625,.424),.043,.043,HAIR,true)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{.037:distant})
	return mesh
