extends RefCounted
## Visual strips sample the same longitudinal frame as the original tarmac.
## The renderer and wheel presentation share the same four vertices in each row.

const Road = preload("res://scripts/presentation/rendered_road.gd")
const PAINT := preload("res://assets/tracks/apex-park-painted-kerb.png")
const COATING = preload("res://scripts/presentation/apex_park_v2_kerb_coating.gdshader")
const SECTION_ROWS := 96
const RAILS := [-.08, .19, 1.36, 1.59]


static func mount(parent: Node3D, track) -> void:
	var kerbs := Node3D.new()
	kerbs.name = "APEXParkPerimeterKerbs"
	parent.add_child(kerbs)
	var material := ShaderMaterial.new()
	material.shader = COATING
	material.set_shader_parameter("finish_map",PAINT)
	var rows := ceili(track.n/2.0)
	var repeats := roundf(track.n*track.ds/4.0)
	var contact_ribbons := {}
	for side: float in [-1.0, 1.0]:
		var edge := Node3D.new()
		edge.name = "Left" if side < 0.0 else "Right"
		kerbs.add_child(edge)
		var vertices := _vertices(track,side,rows)
		var rails := PackedFloat64Array()
		for offset: float in RAILS:
			rails.append(track.half_width+offset)
		var skips := PackedByteArray()
		skips.resize(rows)
		contact_ribbons["kerb_left" if side<0.0 else "kerb_right"] = {
			"vertices": vertices, "rails": rails, "width": RAILS.size(), "rows": rows,
			"skips": skips, "open": false, "from_inner_edge": true
		}
		for begin in range(0, rows, SECTION_ROWS):
			var end := mini(rows, begin+SECTION_ROWS)
			_section(edge, vertices, material, side, begin, end, rows, repeats)
	Road.set_perimeter_kerbs(track, contact_ribbons)


static func _vertices(track, side: float, rows: int) -> PackedVector3Array:
	var vertices := PackedVector3Array()
	vertices.resize(rows*RAILS.size())
	for row in rows:
		var frame: Dictionary = track.at(row*2*track.ds)
		var corner := 1.0-smoothstep(206.0, 272.0, float(frame.radius))
		var heights := [.034, .047+corner*.038, .056+corner*.039, -.019]
		for rail in RAILS.size():
			var offset: float = track.half_width+RAILS[rail]
			vertices[row*RAILS.size()+rail] = Vector3(frame.x+frame.rx*offset*side,frame.y+heights[rail],frame.z+frame.rz*offset*side)
	return vertices


static func _section(parent: Node3D, vertices: PackedVector3Array, material: Material, side: float, begin: int, end: int, rows: int, repeats: float) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(material)
	for row in range(begin, end+1):
		for rail in RAILS.size():
			tool.set_normal(Vector3.UP)
			tool.set_uv(Vector2((RAILS[rail]-RAILS[0])/(RAILS[-1]-RAILS[0]), repeats*float(row)/rows))
			tool.add_vertex(vertices[(row%rows)*RAILS.size()+rail])
	for row in range(end-begin):
		for rail in range(RAILS.size()-1):
			var a := row*RAILS.size()+rail
			var b := a+1
			var c := a+RAILS.size()
			var d := c+1
			for index: int in ([a,b,c,b,d,c] if side > 0.0 else [a,c,b,b,c,d]):
				tool.add_index(index)
	var node := MeshInstance3D.new()
	node.name = "Kerb_%04d" % begin
	node.mesh = tool.commit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
