extends SceneTree
# Offline GPU packing. Colour is sRGB BC1, tangent normal BC5 and
# AO/roughness/displacement BC1. Preserve all 2048px mip chains for PC.
const DEST="res://assets/blackstone/"
const SURFACES=["asphalt_track","hangar_concrete_floor","gravel_ground_01","forest_ground_04","grass_ground","sand_03","brown_mud_02","rock_face_03","pine_bark","concrete_layers","wood_textured_concrete","metal_plate_02","box_profile_metal_sheet","weathered_planks","forest_leaves_02","gravelly_sand"]
var root_path:String

func encode(img:Image,fname:String,mode:Image.CompressMode,format:Image.Format) -> bool:
	img.generate_mipmaps()
	var status:=img.compress(mode)
	if status!=OK or img.get_format()!=format:
		push_error("%s compress %s, format %s expected %s"%[fname,status,img.get_format(),format])
		return false
	var raw:=img.get_data()
	var handle:=FileAccess.open(DEST+fname+".bsv",FileAccess.WRITE)
	if not handle:return false
	handle.store_32(raw.size())
	handle.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD))
	handle.close()
	return true

func read(label:String,key:String,format:Image.Format) -> Image:
	var source:=Image.load_from_file(root_path.path_join(label+"-"+key+".jpg"))
	if not source or source.get_size()!=Vector2i(2048,2048):
		push_error(label+" "+key)
		return null
	source.convert(format)
	return source

func pack_surface(label:String) -> bool:
	var start:=Time.get_ticks_msec()
	var col:=read(label,"Diffuse",Image.FORMAT_RGB8)
	var normal:=read(label,"nor_gl",Image.FORMAT_RG8)
	var moss:=read(label,"AO",Image.FORMAT_L8).get_data()
	var rough:=read(label,"Rough",Image.FORMAT_L8).get_data()
	var height:=read(label,"Displacement",Image.FORMAT_L8).get_data()
	var mixed:=PackedByteArray()
	mixed.resize(moss.size()*3)
	for i in moss.size():
		mixed[3*i]=moss[i]
		mixed[3*i+1]=rough[i]
		mixed[3*i+2]=height[i]
	var mask:=Image.create_from_data(2048,2048,false,Image.FORMAT_RGB8,mixed)
	var sample:Image=col.duplicate()
	sample.generate_mipmaps()
	var bytes:=sample.get_data()
	print(label," ",Color8(bytes[-3],bytes[-2],bytes[-1]))
	if not encode(col,label+"-c",Image.COMPRESS_S3TC,Image.FORMAT_DXT1):return false
	if not encode(normal,label+"-n",Image.COMPRESS_S3TC,Image.FORMAT_RGTC_RG):return false
	if not encode(mask,label+"-m",Image.COMPRESS_S3TC,Image.FORMAT_DXT1):return false
	print("packed ",label," ",Time.get_ticks_msec()-start,"ms")
	return true

const STONE=["rock_face_01","mountainside","namaqualand_cliff_01","namaqualand_cliff_02","rock_moss_set_01"]
func pack_scan(label:String) -> bool:
	var stem:=root_path.path_join(label+"/textures/"+label+"_")
	for slot in ["diff","nor_gl","arm"]:
		var mono:bool=label=="rock_moss_set_01" and slot=="arm"
		var img:=Image.load_from_file(stem+("rough" if mono else slot)+"_2k.jpg")
		if not img or img.get_size()!=Vector2i(2048,2048):return false
		var nm:bool=slot=="nor_gl"
		img.convert(Image.FORMAT_RG8 if nm else Image.FORMAT_RGB8)
		if mono:
			var bits:=img.get_data()
			for i in range(0,bits.size(),3):
				bits[i]=255
				bits[i+2]=128
			img=Image.create_from_data(2048,2048,false,Image.FORMAT_RGB8,bits)
		var dest:=label+("-c" if slot=="diff" else "-n" if nm else "-m")
		if not encode(img,dest,Image.COMPRESS_S3TC,Image.FORMAT_RGTC_RG if nm else Image.FORMAT_DXT1):return false
	print("packed ",label)
	return true

func _initialize():
	var args:=OS.get_cmdline_user_args()
	root_path=args[0]
	for label in SURFACES:
		if args.size()>1 and label not in args:continue
		if not pack_surface(label):
			quit(1)
			return
	for label in STONE:
		if args.size()>1 and label not in args and "stone" not in args:continue
		if not pack_scan(label):
			quit(1)
			return
	if args.size()>1 and "sky" not in args:
		quit(0)
		return
	# One shared sampler for two linear HDR domes. The elevations of the
	# two photographed solar discs are registered in sunlight.gdshaderinc.
	var sky:=Image.create_empty(4096,2048,false,Image.FORMAT_RGBF)
	for i in 2:
		var name:=["qwantani_late_afternoon_puresky","sunflowers_puresky"][i] as String
		var hdr:=Image.load_from_file(root_path.path_join(name+"-sky.hdr"))
		if not hdr or hdr.get_size()!=Vector2i(4096,2048):
			quit(1)
			return
		hdr.convert(Image.FORMAT_RGBF)
		sky.blit_rect(hdr,Rect2i(0,0,4096,1024),Vector2i(0,1024*i))
	# Protect lower mips from a clipped, sky-sized sun. The direct analytical
	# disc is evaluated separately at the same solid angle for all materials.
	for i in 2:
		var peak:=[Vector2i(2458,806),Vector2i(2458,1558)][i] as Vector2i
		for y in range(peak.y-90,peak.y+90):
			for x in range(peak.x-132,peak.x+132):
				var c:=sky.get_pixel(x,y)
				var high:=maxf(maxf(c.r,c.g),c.b)
				if high>9.:sky.set_pixel(x,y,Color(c.r*9./high,c.g*9./high,c.b*9./high))
	sky.generate_mipmaps()
	sky.convert(Image.FORMAT_RGBE9995)
	print("Sky ",sky.get_format()," ",sky.get_data_size()," bytes; ",sky.get_mipmap_count()," mips")
	var handle:=FileAccess.open(DEST+"daylight.bsv",FileAccess.WRITE)
	handle.store_buffer(sky.get_data().compress(FileAccess.COMPRESSION_ZSTD))
	handle.close()
	quit(0)
