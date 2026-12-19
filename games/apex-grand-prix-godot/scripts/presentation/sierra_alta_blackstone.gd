extends RefCounted
## One plant bank for the near slopes, middle distance and forest skyline.
const FOREST = preload("res://scripts/roam/forest.gd")
const LIBRARY = preload("res://scripts/roam/materials.gd")
const BOTANY = preload("res://scripts/presentation/apex_park_botanic.gd")
const WIND = preload("res://scripts/presentation/apex_park_wind.gd")
const SCHIST = preload("res://scripts/presentation/apex_park_schist.gdshader")

# Species, crown width, height above ground and summer foliage colour.
const TREES := {
	"AlpineSpruce": [0, 7.1, 16.9, Color(.28,.42,.24)],
	"SilverFir": [1, 6.2, 19.0, Color(.25,.39,.29)],
	"RidgePine": [2, 8.5, 12.2, Color(.34,.45,.22)],
	"YoungConifer": [3, 3.6, 6.4, Color(.36,.47,.23)],
	"ValleyAspen": [4, 6.7, 11.6, Color(.48,.57,.23)],
}
const SKYLINE := [
	[5.9,17.,Color(.34,.46,.32)], [5.4,15.,Color(.32,.44,.34)],
	[7.1,19.,Color(.39,.48,.34)], [4.1,11.,Color(.43,.50,.36)],
]
static var _textures := {}
static var _models := {}
static var _stone: ShaderMaterial


static func texture(label: String) -> Texture2D:
	if not _textures.has(label):
		var image := LIBRARY.layer(label,1024,false)
		if not image:
			push_error("Missing Blackstone surface: " + label)
			return null
		_textures[label] = ImageTexture.create_from_image(image)
	return _textures[label]


static func stone() -> ShaderMaterial:
	if not _stone:
		_stone = ShaderMaterial.new()
		_stone.shader = SCHIST
		_stone.set_shader_parameter("rock",texture("rock_face_03-c"))
		_stone.set_shader_parameter("moss",texture("rock_moss_set_01-c"))
	return _stone


static func models() -> Dictionary:
	if not _models.is_empty(): return _models
	var plants := FOREST.read_models(FOREST.Bounds.bytes("plants"),33)
	if plants.size() != 33:
		push_error("Missing Blackstone plant bank for Sierra Alta")
		return {}
	var leaves := WIND.tree()
	if not leaves.get_shader_parameter("profile"):
		leaves.set_shader_parameter("needles",BOTANY._page("needles",3072))
		leaves.set_shader_parameter("profile",BOTANY._page("copse",2048))
		leaves.set_shader_parameter("bark",texture("pine_bark-c"))
	for key: String in TREES:
		var spec: Array = TREES[key]
		var species: int = spec[0]
		var bounds := BOTANY._bounds(plants[species][Mesh.ARRAY_VERTEX])
		var scale := Vector3(spec[1],spec[2],spec[1])/Vector3(bounds.size.x,bounds.end.y,bounds.size.x)
		# The reduced branch mesh has the same root and tip as the full scan.
		_models[key+"Near"] = BOTANY._model(plants[25+species],scale,spec[3],leaves)
		_models[key+"Far"] = BOTANY._profile(plants[8],species,bounds,scale,spec[3])
		if species < SKYLINE.size():
			var ridge: Array = SKYLINE[species]
			var ridge_scale := Vector3(ridge[0],ridge[1],ridge[0])/Vector3(bounds.size.x,bounds.end.y,bounds.size.z)
			_models["Skyline%d" % species] = BOTANY._profile(plants[8],species,bounds,ridge_scale,ridge[2])
	_models.Shrub = BOTANY._model(plants[16],Vector3(.88,1.05,.88),Color(.33,.47,.20),leaves)
	_models.AlpineJuniper = BOTANY._model(plants[15],Vector3(.72,.64,.72),Color(.29,.42,.22),leaves)
	_models.AlpineTussock = BOTANY._model(plants[14],Vector3(1.08,1.14,1.08),Color(.42,.52,.21),leaves)
	_models.TalusBoulder = BOTANY._model(plants[17],Vector3(1.6,2.3,2.2),Color.WHITE,stone())
	return _models


# One static canopy mask for all terrace tiles. Stamp once per physical tree,
# independent of the number of near/far render instances and shadow settings.
static func shade_terraces(material: ShaderMaterial, batches: Dictionary) -> void:
	const EXTENT := 1280.0
	const PIXELS := 1024
	var mask := Image.create_empty(PIXELS,PIXELS,false,Image.FORMAT_RGBA8)
	mask.fill(Color.BLACK)
	var stamps := {}
	for batch: Dictionary in batches.values():
		if not TREES.has(batch.name): continue
		var width: float = TREES[batch.name][1]
		for pose: Transform3D in batch.poses:
			var radius := clampi(roundi(width*pose.basis.x.length()*PIXELS/EXTENT),2,8)
			if not stamps.has(radius):
				var stamp := Image.create_empty(radius*2+1,radius*2+1,false,Image.FORMAT_RGBA8)
				for y in stamp.get_height():
					for x in stamp.get_width():
						var d := Vector2(x-radius,y-radius).length()/radius
						stamp.set_pixel(x,y,Color(1.,1.,1.,1.-smoothstep(.0,1.,d)))
				stamps[radius] = stamp
			var stamp: Image = stamps[radius]
			var uv := Vector2(pose.origin.x,pose.origin.z)/EXTENT+Vector2(.5,.5)
			var corner := Vector2i((uv*PIXELS).floor())-Vector2i(radius,radius)
			mask.blend_rect(stamp,Rect2i(Vector2i.ZERO,stamp.get_size()),corner)
	mask.convert(Image.FORMAT_R8)
	mask.generate_mipmaps()
	material.set_shader_parameter("canopy_mask",ImageTexture.create_from_image(mask))
	material.set_shader_parameter("canopy_extent",EXTENT)
