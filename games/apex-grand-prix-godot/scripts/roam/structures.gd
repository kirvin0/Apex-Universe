extends Node3D
## Static sets are split by culling distance and land tile, not by painted
## line, reflector, rivet, bridge arch, window or support.
const Obstacles=preload("res://scripts/roam/obstacles.gd")
const Ground=preload("res://scripts/roam/terrain.gd")
var lights:=preload('res://scripts/roam/luminaires.gd').new()
var surfaces:Dictionary={}
var sets:Dictionary={}
var indices:=PackedInt32Array()
var triangles:=0
var blocks:=0

func create_shader(key:String,ground:Ground) -> ShaderMaterial:
	var mat:=ShaderMaterial.new()
	mat.shader=load("res://scripts/roam/"+key+".gdshader")
	for slot in ["folds","grains","colour_map","grid_uv","relief_map"]:
		mat.set_shader_parameter(slot,ground._textures[slot])
	if key=="architecture":ground.bind_bounce(mat)
	surfaces[key]=mat
	return mat

func _read(raw:PackedByteArray,cursor:int,data:Array)->int:
	var count:=raw.decode_u32(cursor)
	if count%4 or count<4 or count>(raw.size()-cursor-4)/40:return -1
	cursor+=4
	data[Mesh.ARRAY_VERTEX]=raw.slice(cursor,cursor+count*12).to_vector3_array()
	cursor+=count*12
	data[Mesh.ARRAY_NORMAL]=raw.slice(cursor,cursor+count*12).to_vector3_array()
	cursor+=count*12
	data[Mesh.ARRAY_TEX_UV]=raw.slice(cursor,cursor+count*8).to_vector2_array()
	cursor+=count*8
	data[Mesh.ARRAY_TEX_UV2]=raw.slice(cursor,cursor+count*8).to_vector2_array()
	cursor+=count*8
	while indices.size()<count*3/2:
		var b:=indices.size()/6*4
		indices.append_array(PackedInt32Array([b,b+2,b+1,b,b+3,b+2]))
	data[Mesh.ARRAY_INDEX]=indices.slice(0,count*3/2)
	triangles+=count/2
	return cursor

func load_set(label:String,material:ShaderMaterial,end:float,casts:bool) -> bool:
	var raw:=Obstacles.bytes(label)
	if raw.size()<4:return false
	var cursor:=4
	var boxes:Array[MeshInstance3D]=[]
	for i in raw.decode_u32(0):
		var data:=[]
		data.resize(Mesh.ARRAY_MAX)
		cursor=_read(raw,cursor,data)
		if cursor<0:return false
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
		var tile:=MeshInstance3D.new()
		tile.mesh=mesh
		tile.name=label+str(i)
		tile.material_override=material
		if not casts:tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		add_child(tile)
		boxes.append(tile)
		blocks+=1
	sets[label]={"boxes":boxes,"end":end}
	return cursor==raw.size()

# Range culling measures distance to a batch's centre. On a diagonal
# fence tile the driver can be 150 m from it while touching a post.
# Reserve the whole bounds plus a clear approach before either fade.
const APPROACH:=32.
const MARGIN:=36.

static func tile_range(bounds:AABB,requested:float)->float:
	if requested<=0.:return 0.
	return maxf(requested,bounds.size.length()*.5+MARGIN+APPROACH)

func configure(quality:String):
	lights.configure(quality)
	var reach:float={"low":.51,"medium":.73,"high":.91,"cinematic":1.}.get(quality,.91)
	for group:Dictionary in sets.values():
		var far:float=group.end
		for tile:MeshInstance3D in group.boxes:
			tile.visibility_range_end=tile_range(tile.mesh.get_aabb(),far*reach)
			tile.visibility_range_end_margin=MARGIN if far else 0.
			preload("res://scripts/presentation/render_profile.gd").soften_distance(tile)
	for m:ShaderMaterial in surfaces.values():m.set_shader_parameter("grade",maxi(0,["low","medium","high","cinematic"].find(quality)))

func build(ground:Ground,quality:String)->bool:
	name="Viaducts"
	var ink:=create_shader("road_paint",ground)
	var civil:=create_shader("architecture",ground)
	ground.library.bind(civil)
	ground.receivers.append_array([civil,ink])
	if "atlas" in ground.field and not ground.field.atlas.is_empty():
		if not lights.build(self,ground.field.atlas.tunnels,quality):return false
		for surface in [ground.ground,civil,ink]:lights.bind(surface)
	if not load_set("lines",ink,723.,false):return false
	if not load_set("civil",civil,0.,true):return false
	if not load_set("ledges",civil,0.,true):return false
	if not load_set("deadwood",civil,175.,true):return false
	if not load_set("rail",civil,955.,true):return false
	if not load_set("roadkit",civil,392.,true):return false
	var lettering:=create_shader("street",ground)
	var page:=Obstacles.bytes("glyphs")
	if page.size()!=2048*2048*4:return false
	var letters:=Image.create_from_data(2048,2048,false,Image.FORMAT_RGBA8,page)
	letters.generate_mipmaps()
	lettering.set_shader_parameter("letters",ImageTexture.create_from_image(letters))
	if not load_set("framework",civil,698.,true):return false
	if not load_set("fittings",civil,253.,true):return false
	if not load_set("cables",civil,896.,false):return false
	if not load_set("posters",lettering,481.,false):return false
	if not load_set("fences",lettering,197.,false):return false
	if not load_set("rootwood",civil,126.,true):return false
	if not load_set("fasteners",civil,274.,true):return false
	if not load_set("tunnel_masonry",civil,488.,true):return false
	if not load_set("aprons",ink,296.,false):return false
	var enamel:=lettering.duplicate() as ShaderMaterial
	surfaces.enamel=enamel
	var detail:=Obstacles.bytes("enamel")
	if detail.size()!=2048*1024*4:return false
	var print_sheet:=Image.create_from_data(2048,1024,false,Image.FORMAT_RGBA8,detail)
	print_sheet.generate_mipmaps()
	enamel.set_shader_parameter("letters",ImageTexture.create_from_image(print_sheet))
	if not load_set("decals",enamel,173.,false):return false
	configure(quality)
	indices.clear()
	return true
