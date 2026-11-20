extends RefCounted
## Grid and decoration heights share the same triangles. The original circuit
## and its road contact queries remain separate.

const ELEVATION := preload("res://assets/tracks/apex-park-elevation.png")
const LIMIT := 1792.0
const STEP := 8.0
const TILE := 64
const BASE := -64.0
const SPAN := 256.0

var samples := PackedFloat32Array()
var size := 0


func _init() -> void:
	var image := ELEVATION.get_image()
	size = image.get_width()
	samples.resize(size*size)
	for z in size:
		for x in size:
			var value := image.get_pixel(x, z)
			var encoded := roundi(value.r*255)*256 + roundi(value.g*255)
			samples[z*size+x] = BASE + encoded*(SPAN/65535.0)


func height_at(x: float, z: float) -> float:
	var u := clampf((x+LIMIT)/STEP, 0, size-1.0001)
	var v := clampf((z+LIMIT)/STEP, 0, size-1.0001)
	var i := floori(u)
	var j := floori(v)
	var fx := u-i
	var fz := v-j
	var a := samples[j*size+i]
	var b := samples[j*size+i+1]
	var c := samples[(j+1)*size+i]
	var d := samples[(j+1)*size+i+1]
	if fx+fz <= 1.0:
		return a+(b-a)*fx+(c-a)*fz
	return d+(c-d)*(1.0-fx)+(b-d)*(1.0-fz)


func mount(parent: Node3D, track, material: Material) -> Node3D:
	var terrain := Node3D.new()
	terrain.name = "APEXParkTerrain"
	parent.add_child(terrain)
	for z in range(0, size-1, TILE):
		for x in range(0, size-1, TILE):
			_mount_tile(terrain, material, x, z)
	_mount_shoulders(terrain, track, material)
	return terrain


func _mount_tile(parent: Node3D, material: Material, x0: int, z0: int) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var triangles := PackedInt32Array()
	var columns := mini(TILE, size-1-x0)+1
	var rows := mini(TILE, size-1-z0)+1
	for j in rows:
		for i in columns:
			var x := i+x0
			var z := j+z0
			var left := samples[z*size+maxi(0, x-1)]
			var right := samples[z*size+mini(size-1, x+1)]
			var back := samples[maxi(0, z-1)*size+x]
			var front := samples[mini(size-1, z+1)*size+x]
			vertices.append(Vector3(x*STEP-LIMIT, samples[z*size+x], z*STEP-LIMIT))
			normals.append(Vector3(left-right, STEP*2, back-front).normalized())
			if j < rows-1 and i < columns-1:
				var a := j*columns+i
				var b := a+1
				var c := a+columns
				var d := c+1
				triangles.append_array([a,b,c,b,d,c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = triangles
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	_add(parent, "MeadowTile_%d_%d" % [x0,z0], mesh)


func _mount_shoulders(parent: Node3D, track, material: Material) -> void:
	for side: float in [-1.0, 1.0]:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_material(material)
		var frames: Array[Vector3] = []
		var normals := [0.0, .32, .68, 1.0]
		for i in range(0, track.n, 2):
			var frame: Dictionary = track.at(i*track.ds)
			for ratio: float in normals:
				var offset: float = (track.apron-.02 + 10.6*ratio)*side
				var x: float = frame.x+frame.rx*offset
				var z: float = frame.z+frame.rz*offset
				var y := lerpf(frame.y-.029, height_at(x,z)-.045, ratio)
				frames.append(Vector3(x,y,z))
		var rows := frames.size()/4
		for row in rows:
			var start := row*4
			var next := ((row+1)%rows)*4
			for rail in 3:
				for index in [start+rail, start+rail+1, next+rail+1, start+rail, next+rail+1, next+rail]:
					tool.set_normal(Vector3.UP)
					tool.add_vertex(frames[index])
		_add(parent, "MeadowShoulder", tool.commit())


func _add(parent: Node3D, name: String, mesh: Mesh) -> void:
	var surface := MeshInstance3D.new()
	surface.name = name
	surface.mesh = mesh
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(surface, true)
