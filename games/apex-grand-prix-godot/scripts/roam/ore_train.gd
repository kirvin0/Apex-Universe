extends RefCounted
## A short repeating train of broken limestone per open conveyor span.
## No physics bodies or ground writes. Ore is enclosed by the two hoods.
const FLOW = preload("res://scripts/roam/ore_flow.gdshader")
var bed: ArrayMesh
var spans: Array[Dictionary] = []
var metres := 0.0

static func face(mesh: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color):
	var n := (b - a).cross(c - a).normalized()
	if n.y < 0.0:
		n = -n
	mesh.set_color(tint)
	mesh.set_normal(n)
	mesh.add_vertex(a)
	mesh.add_vertex(b)
	mesh.add_vertex(c)

static func cluster() -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 25342037
	# Local Z is the carried distance. Each rib is followed by a low bed
	# and individually fractured crowns. End faces sit behind the idlers.
	var colour := Color(.696, .555, .394)
	var foot := PackedVector3Array()
	var crest := PackedVector3Array()
	for x in [-.79, -.41, .0, .41, .79]:
		var y: float = .064 + .211 * (1.0 - absf(x))
		foot.append(Vector3(x, y, -.961))
		crest.append(Vector3(x, y, .967))
	for i in 4:
		face(mesh, foot[i], crest[i], foot[i+1], colour * .82)
		face(mesh, foot[i+1], crest[i], crest[i+1], colour * .87)
	for j in 17:
		var x := -.594 + .397 * (j % 4) + rng.randf_range(-.117, .117)
		var z := -.758 + .448 * floorf(j * .25) + rng.randf_range(-.087, .044)
		var centre := Vector3(x, .059 + .212 * (1.0 - absf(x)), z)
		var crown := centre + Vector3(rng.randf_range(-.096, .087), rng.randf_range(.078, .233), .037)
		var p := PackedVector3Array()
		for k in 6:
			var a := TAU * float(k) / 6.0 + rng.randf_range(-.18, .18)
			p.append(centre + Vector3(cos(a), -.42, sin(a)) * rng.randf_range(.151, .367))
		for k in 6:
			face(mesh, crown, p[k], p[(k+1)%6], colour * rng.randf_range(.71, 1.1))
	return mesh.commit()

func mount(owner: Node3D, ground, start: Vector3, end: Vector3, width: float):
	if not bed:
		bed = cluster()
	var length := end.distance_to(start)
	var number := maxi(2, roundi(length / 1.784))
	var forward := start.direction_to(end)
	var right := Vector3.UP.cross(forward).normalized()
	var material := ShaderMaterial.new()
	material.shader = FLOW
	material.set_shader_parameter("run", length)
	material.set_shader_parameter("grains", ground._textures.grains)
	ground.bind_bounce(material)
	var line := MultiMesh.new()
	line.transform_format = MultiMesh.TRANSFORM_3D
	line.use_custom_data = true
	line.mesh = bed
	line.instance_count = number
	var stride := length / number
	material.set_shader_parameter("carrier_length",stride / 1.86)
	var scale := Basis.from_scale(Vector3(width * .36, 1.0, 1.0))
	for i in number:
		line.set_instance_transform(i, Transform3D(scale, Vector3(.0, -.024, i * stride)))
		line.set_instance_custom_data(i, Color(float(i)/number, fposmod(.6180339*i, 1.0), fposmod(.4142135*i, 1.0), 1.0))
	var node := MultiMeshInstance3D.new()
	node.name = "AggregateFlight" + str(spans.size())
	node.multimesh = line
	node.custom_aabb = AABB(Vector3(-width*.5,-.4,-1.31), Vector3(width,1.71,length+2.72))
	node.material_override = material
	node.transform = Transform3D(Basis(right,forward.cross(right),forward),start)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 178.0 + length * .5
	node.visibility_range_end_margin = 16.0
	owner.add_child(node)
	spans.append({"midpoint": start.lerp(end,.5), "limit": pow(node.visibility_range_end+32.,2),
		"material": material, "length": length, "node": node})

func advance(position: Vector3, delta: float):
	metres += 2.67 * delta
	for item in spans:
		if position.distance_squared_to(item.midpoint) > item.limit:
			continue
		item.material.set_shader_parameter("distance_along", fposmod(metres,item.length))
