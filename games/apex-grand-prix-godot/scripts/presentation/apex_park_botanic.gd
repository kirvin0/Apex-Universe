extends RefCounted
## Adapt Blackstone's plant bank to the park's existing planting footprints.
const FOREST = preload("res://scripts/roam/forest.gd")
const LIBRARY = preload("res://scripts/roam/materials.gd")
const WIND = preload("res://scripts/presentation/apex_park_wind.gd")
const PACK := "res://assets/tracks/apex-park-highlands.glb"
# Species, crown width and root-to-tip height in metres.
const TREES := {
	"Fir":[0,4.2,9.3], "FirBlue":[1,3.8,10.1], "DwarfFir":[3,3.1,5.1],
	"PineTall":[2,7.3,16.0], "SpruceTall":[1,5.8,15.2],
	"Oak":[6,9.1,8.5], "OakAmber":[5,9.0,9.8], "Aspen":[4,7.3,12.9],
	"Birch":[4,5.9,10.9], "BlueSpruce":[0,7.1,16.8], "RidgePine":[2,7.8,17.1],
	"SilverFir":[1,6.8,19.5], "SunAspen":[4,8.4,12.4],
	"WoodlandOldFir":[0,7.6,17.7], "RidgeWindPine":[2,7.5,15.9],
	"FirShelf":[3,6.1,10.7], "SpruceShelf":[0,6.4,12.5],
	"PineBelt":[2,6.7,14.4], "WoodlandCanopy":[3,6.8,14.2],
}
const TINT := [
	Color(.243,.38,.162), Color(.21,.344,.169), Color(.285,.401,.163), Color(.305,.398,.157),
	Color(.47,.557,.182), Color(.342,.455,.157), Color(.311,.392,.159), Color(.434,.448,.231)
]
static var _atlas: Dictionary = {}

static func replace_trees(prototypes: Dictionary, quality: String) -> void:
	if _atlas.is_empty(): _build()
	for id: String in prototypes:
		var key := id
		if quality == "low" and TREES.has(id): key += "Far"
		if _atlas.has(key): prototypes[id] = _atlas[key]
	if prototypes.has("Banner"):
		for id in ["ClubSail","RacePennants","ParkWheel"]:
			prototypes[id] = _atlas[id]

static func _page(label: String, width: int) -> ImageTexture:
	var data := FOREST.Grid.unpack(label,width*2048*4)
	var page := Image.create_from_data(width,2048,false,Image.FORMAT_RGBA8,data)
	page.generate_mipmaps()
	return ImageTexture.create_from_image(page)

static func _build() -> void:
	# Keep the park's wheel and race banners. Never edit the shared valley meshes.
	var graph := (load(PACK) as PackedScene).instantiate()
	var canvas := StandardMaterial3D.new()
	canvas.vertex_color_use_as_albedo = true
	canvas.vertex_color_is_srgb = false
	canvas.roughness = .96
	canvas.cull_mode = BaseMaterial3D.CULL_DISABLED
	for item: MeshInstance3D in graph.find_children("*","MeshInstance3D",true,false):
		if str(item.name) in ["ClubSail","RacePennants","ParkWheel"]:
			item.mesh.surface_set_material(0,canvas)
			_atlas[str(item.name)] = item.mesh
	graph.free()
	var plants := FOREST.read_models(FOREST.Bounds.bytes("plants"),33)
	var scans := FOREST.read_models(FOREST.Bounds.bytes("schist"),24)
	if plants.is_empty() or scans.is_empty():
		push_error("Missing Blackstone vegetation or rock models")
		return
	var leaves := WIND.tree()
	leaves.set_shader_parameter("needles",_page("needles",3072))
	leaves.set_shader_parameter("profile",_page("copse",2048))
	leaves.set_shader_parameter("bark",ImageTexture.create_from_image(LIBRARY.layer("pine_bark-c",1024,false)))
	for id: String in TREES:
		var spec: Array = TREES[id]
		var species: int = spec[0]
		var tint: Color = TINT[species]
		if id == "OakAmber": tint += Color(.16,-.024,-.015,0)
		var bounds := _bounds(plants[species][Mesh.ARRAY_VERTEX])
		var scale := Vector3(spec[1],spec[2],spec[1])/Vector3(bounds.size.x,bounds.end.y,bounds.size.x)
		_atlas[id+"Far"] = _profile(plants[8],species,bounds,scale,tint)
		if id in ["WoodlandCanopy","PineBelt"]:
			_atlas[id] = _atlas[id+"Far"]
		else:
			var detailed := id in ["WoodlandOldFir","RidgeWindPine","FirShelf","SpruceShelf"]
			_atlas[id] = _model(plants[species if detailed else 25+species],scale,tint,leaves)
	var understory := {"JuniperBed":15,"HeatherBed":14,"Shrub":16,"WoodlandFloor":15}
	for id: String in understory:
		var index: int = understory[id]
		_atlas[id] = _model(plants[index],Vector3(1.05,.86,1.05),Color(.32,.44,.17),leaves)
	_atlas.ShrubFar = _atlas.Shrub
	var stone := ShaderMaterial.new()
	stone.shader = preload("res://scripts/presentation/apex_park_schist.gdshader")
	stone.set_shader_parameter("rock",ImageTexture.create_from_image(LIBRARY.layer("rock_face_03-c",1024,false)))
	stone.set_shader_parameter("moss",ImageTexture.create_from_image(LIBRARY.layer("rock_moss_set_01-c",1024,false)))
	_atlas.SlateCut = _model(scans[10],Vector3(9,35,25),Color.WHITE,stone)
	_atlas.GraniteTor = _model(scans[9],Vector3(8,27,13),Color.WHITE,stone)
	_atlas.GlacialErratic = _model(scans[13],Vector3(2.4,4.6,4.3),Color.WHITE,stone)
	_atlas.WoodlandEscarpment = _model(scans[8],Vector3(23,39,10),Color.WHITE,stone)
	_atlas.Limestone = _model(scans[14],Vector3(3.2,3.4,4.6),Color.WHITE,stone)
	_atlas.Rock = _model(plants[17],Vector3(.88,.7,.98),Color.WHITE,stone)
	_atlas.RockFar = _model(scans[20],Vector3(.88,1.,.98),Color.WHITE,stone)

static func _bounds(points: PackedVector3Array) -> AABB:
	var box := AABB(points[0],Vector3.ZERO)
	for point in points: box = box.expand(point)
	return box

static func _model(source: Array, scale: Vector3, tint: Color, material: Material) -> ArrayMesh:
	var arrays := source.duplicate()
	var points: PackedVector3Array = source[Mesh.ARRAY_VERTEX].duplicate()
	var normals: PackedVector3Array = source[Mesh.ARRAY_NORMAL].duplicate()
	var colors := PackedColorArray()
	colors.resize(points.size())
	colors.fill(tint)
	for i in points.size():
		points[i] *= scale
		normals[i] = (normals[i]/scale).normalized()
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	result.surface_set_material(0,material)
	return result

# Bake the two orthogonal views and top view with Blackstone's original
# capture bounds. Physical vertices give Godot true culling bounds per grove.
static func _profile(source: Array, species: int, box: AABB, scale: Vector3, tint: Color) -> ArrayMesh:
	var arrays := source.duplicate()
	var points: PackedVector3Array = source[Mesh.ARRAY_VERTEX].duplicate()
	var uv: PackedVector2Array = source[Mesh.ARRAY_TEX_UV].duplicate()
	var slots: PackedVector2Array = source[Mesh.ARRAY_TEX_UV2].duplicate()
	var radius := maxf(maxf(absf(box.position.x),absf(box.position.z)),maxf(box.end.x,box.end.z))+.248
	var height := box.end.y+.19
	for i in points.size():
		var side := roundi(slots[i].x)
		var top := side == 2
		points[i] *= Vector3(radius,height,radius)
		if not top:
			points[i].y -= .77*(1.-uv[i].y)
			# Keep the trunk centred through the swap, like the valley shader.
			if side == 0: points[i].z *= .12
			else: points[i].x *= .12
		var cell := Vector2(species*256,1024) if top else Vector2((species%4)*512+side*256,(species/4)*512)
		uv[i] = (cell+Vector2(4,4)+uv[i]*Vector2(248,248 if top else 504))/2048.
		slots[i] = Vector2(-2 if top else -1,1)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = slots
	return _model(arrays,scale,tint,WIND.tree())
