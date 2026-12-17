extends RefCounted
## BC1 albedo and packed masks, BC5 tangent normals. Pick the native mip at
## load time so the lower tiers save VRAM without changing the physics data.
const WorldMap=preload("res://scripts/roam/heightfield.gd")
const LIBRARY=["asphalt_track","hangar_concrete_floor","gravel_ground_01","forest_ground_04","grass_ground","sand_03","brown_mud_02","rock_face_03","pine_bark","rock_face_01","mountainside","namaqualand_cliff_01","namaqualand_cliff_02","rock_moss_set_01","concrete_layers","wood_textured_concrete","metal_plate_02","box_profile_metal_sheet","weathered_planks","forest_leaves_02","gravelly_sand"]
var base:=Texture2DArray.new()
var normals:=Texture2DArray.new()
var masks:=Texture2DArray.new()
var sky:ImageTexture
var resident:=0
var detail:=0

static func layer(file:String,tier:int,normal:bool)->Image:
	var handle:=FileAccess.open(WorldMap.ASSETS+file+".bsv",FileAccess.READ)
	if not handle:return null
	var size:=handle.get_32()
	var raw:=handle.get_buffer(handle.get_length()-4).decompress(size,FileAccess.COMPRESSION_ZSTD)
	var format:=Image.FORMAT_RGTC_RG if normal else Image.FORMAT_DXT1
	var pixels:=2048
	while pixels>tier:
		raw=raw.slice(pixels*pixels/(1 if normal else 2))
		pixels/=2
	return Image.create_from_data(pixels,pixels,true,format,raw)

func library(quality:String) -> bool:
	var pixels:int=512 if quality=="low" else 1024 if quality=="medium" else 2048
	if pixels==detail:return true
	resident=0
	for slot in ["c","n","m"]:
		var planes:Array[Image]=[]
		for label in LIBRARY:
			var map:=layer(label+"-"+slot,pixels,slot=="n")
			if not map:return false
			planes.append(map)
			resident+=map.get_data_size()
		var target:Texture2DArray=base if slot=="c" else normals if slot=="n" else masks
		if target.create_from_images(planes)!=OK:return false
	detail=pixels
	return true

func daylight() -> ImageTexture:
	if sky:return sky
	var raw:=WorldMap.unpack("daylight",44739244)
	var hdr:=Image.create_from_data(4096,2048,true,Image.FORMAT_RGBE9995,raw)
	sky=ImageTexture.create_from_image(hdr)
	return sky

func bind(material:ShaderMaterial) -> void:
	material.set_shader_parameter("pigment",base)
	material.set_shader_parameter("micron",normals)
	material.set_shader_parameter("occlusion",masks)
