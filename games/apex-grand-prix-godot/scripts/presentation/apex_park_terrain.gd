extends RefCounted
## Grid and decoration heights share the same triangles. The original circuit
## and its road contact queries remain separate.

const ELEVATION := preload("res://assets/tracks/apex-park-elevation.png")
const LIMIT := 1792.0
const STEP := 8.0
const TILE := 64
const BASE := -64.0
const SPAN := 256.0

# The height map is immutable. Cache only the 49 bare tile meshes, never
# the per-race material, tree stamps, service masks or track shoulders.
static var _heights := PackedFloat32Array()
static var _tiles := {}
var samples := PackedFloat32Array()
var size := 0
const SHADE_SIZE := 1536
var _shade: Image
var _brushes := {}
var _service_pads: Array[Transform3D] = []

# Bake oriented service footprints into a second channel after the last
# tree stamp. The two racing verges use a separate material.
func service_pad(pose: Transform3D, size: Vector3) -> void:
	var yaw := atan2(pose.basis.z.x,pose.basis.z.z)
	var half := Vector3(size.x*.5+1.6,1.,size.z*.5+1.6)
	_service_pads.append(Transform3D(Basis(Vector3.UP,yaw).scaled_local(half),pose.origin))

# One metre per texel. Stamp the actual placements once, including trees
# outside the dynamic shadow cascades. No GPU instance readback is needed.
func shade_ground(point: Vector3, radius: float) -> void:
	var center := Vector2i(roundi(point.x),roundi(point.z))+Vector2i.ONE*(SHADE_SIZE/2)
	var r := clampi(roundi(radius),2,12)
	if center.x < r or center.y < r or center.x+r >= SHADE_SIZE or center.y+r >= SHADE_SIZE: return
	if not _shade:
		_shade = Image.create_empty(SHADE_SIZE,SHADE_SIZE,false,Image.FORMAT_RGBA8)
		_shade.fill(Color.BLACK)
	var span := r*2+1
	if not _brushes.has(r):
		var brush := Image.create_empty(span,span,false,Image.FORMAT_RGBA8)
		for z in span:
			for x in span:
				var d := Vector2(x-r,z-r).length()/r
				brush.set_pixel(x,z,Color(1,1,1,.81*(1.-smoothstep(.0,1.,d))))
		_brushes[r] = brush
	_shade.blend_rect(_brushes[r],Rect2i(0,0,span,span),center-Vector2i.ONE*r)

func finish_ground(material: ShaderMaterial) -> void:
	if not _shade: return
	for pad in _service_pads:
		var inverse := pad.affine_inverse()
		var range_m := ceili(pad.basis.x.length()+pad.basis.z.length())
		for z in range(-range_m,range_m+1):
			for x in range(-range_m,range_m+1):
				var px := roundi(pad.origin.x)+x
				var pz := roundi(pad.origin.z)+z
				var local := inverse*Vector3(px,pad.origin.y,pz)
				var edge := maxf((absf(local.x)-1.)*pad.basis.x.length(),(absf(local.z)-1.)*pad.basis.z.length())
				if edge >= 1.15: continue
				px += SHADE_SIZE/2
				pz += SHADE_SIZE/2
				if px < 0 or pz < 0 or px >= SHADE_SIZE or pz >= SHADE_SIZE: continue
				var sample := _shade.get_pixel(px,pz)
				sample.g = maxf(sample.g,clampf(.5-edge*.43,0.,1.))
				_shade.set_pixel(px,pz,sample)
	_shade.convert(Image.FORMAT_RG8)
	_shade.generate_mipmaps()
	var library := preload("res://scripts/roam/materials.gd")
	material.set_shader_parameter("service_floor",ImageTexture.create_from_image(library.layer("hangar_concrete_floor-c",512,false)))
	material.set_shader_parameter("canopy_shade",ImageTexture.create_from_image(_shade))
	material.set_shader_parameter("shade_span",float(SHADE_SIZE))
	_shade = null


func _init() -> void:
	if not _heights.is_empty():
		size = ELEVATION.get_width()
		samples = _heights
		return
	var image := ELEVATION.get_image()
	size = image.get_width()
	samples.resize(size*size)
	for z in size:
		for x in size:
			var value := image.get_pixel(x, z)
			var encoded := roundi(value.r*255)*256 + roundi(value.g*255)
			samples[z*size+x] = BASE + encoded*(SPAN/65535.0)
	_heights = samples


# Blackstone's vehicle seating samples wheel contacts in the horizontal plane.
func field_height(point: Vector2) -> float:
	return height_at(point.x,point.y)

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
	var key := Vector2i(x0,z0)
	if not _tiles.has(key):
		_tiles[key] = _tile_geometry(x0,z0)
	var tile := _add(parent, "MeadowTile_%d_%d" % [x0,z0], _tiles[key])
	tile.material_override = material


func _tile_geometry(x0: int, z0: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var triangles := PackedInt32Array()
	var columns := mini(TILE, size-1-x0)+1
	var rows := mini(TILE, size-1-z0)+1
	vertices.resize(rows*columns)
	normals.resize(rows*columns)
	triangles.resize((rows-1)*(columns-1)*6)
	for j in rows:
		for i in columns:
			var x := i+x0
			var z := j+z0
			var left := samples[z*size+maxi(0, x-1)]
			var right := samples[z*size+mini(size-1, x+1)]
			var back := samples[maxi(0, z-1)*size+x]
			var front := samples[mini(size-1, z+1)*size+x]
			var a := j*columns+i
			vertices[a] = Vector3(x*STEP-LIMIT, samples[z*size+x], z*STEP-LIMIT)
			normals[a] = Vector3(left-right, STEP*2, back-front).normalized()
			if j < rows-1 and i < columns-1:
				var offset := (j*(columns-1)+i)*6
				var b := a+1
				var c := a+columns
				var d := c+1
				triangles[offset] = a
				triangles[offset+1] = b
				triangles[offset+2] = c
				triangles[offset+3] = b
				triangles[offset+4] = d
				triangles[offset+5] = c
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = triangles
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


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


func _add(parent: Node3D, name: String, mesh: Mesh) -> MeshInstance3D:
	var surface := MeshInstance3D.new()
	surface.name = name
	surface.mesh = mesh
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(surface, true)
	return surface
