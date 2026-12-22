extends RefCounted

# A single upload per finish per scene. No per-frame work, readback or
# separate lights. Texture channels are linear data, not colour images.
const FINISH=preload("res://scripts/roam/yard_finish.gdshader")
const PACKS=[["cast",3.,.0,.83],["alloy",1.5,.57,.45],["wood",2.4,.0,.78]]

static func materials()->Array:
	var set_out:=[]
	for row in PACKS:
		var bytes:=FileAccess.get_file_as_bytes("res://assets/blackstone/yard_"+row[0]+".bsv")
		if bytes.size()!=512*512*4:
			push_error("Missing surface data "+row[0])
			return []
		var image:=Image.create_from_data(512,512,false,Image.FORMAT_RGBA8,bytes)
		image.generate_mipmaps()
		var surface:=ShaderMaterial.new()
		surface.shader=FINISH
		surface.set_shader_parameter("finish_map",ImageTexture.create_from_image(image))
		surface.set_shader_parameter("span",row[1])
		surface.set_shader_parameter("metal",row[2])
		surface.set_shader_parameter("matte",row[3])
		surface.set_shader_parameter("concrete",1. if row[0]=="cast" else .0)
		set_out.append(surface)
	return set_out

static func grade(index:int)->int:
	if index in [0,8]:return 0
	if index==7:return 2
	if index==6:return 3
	return 1

static func build(root:Node3D,blocks:Dictionary,palette:Array):
	var surfaces:=materials()
	if surfaces.is_empty():return
	var light:=StandardMaterial3D.new()
	light.vertex_color_use_as_albedo=true
	light.emission_enabled=true
	light.emission=Color("f1fffb")
	light.emission_energy_multiplier=2.3
	surfaces.append(light)
	var mesh:=BoxMesh.new()
	var groups:={}
	for cell in blocks:
		var kind:=grade(cell.y)
		for xf in blocks[cell]:
			var small:bool=xf.basis.get_scale().length_squared()<5.
			var code:=Vector3i(cell.x,kind+(4 if small else 0),cell.z)
			if not groups.has(code):groups[code]=[]
			groups[code].append([xf,cell.y])
	var colors:=[]
	for color in palette:colors.append(Color(color).srgb_to_linear())
	for code in groups:
		var node:=MultiMeshInstance3D.new()
		var instances:=MultiMesh.new()
		instances.transform_format=MultiMesh.TRANSFORM_3D
		instances.use_colors=true
		instances.mesh=mesh
		instances.instance_count=groups[code].size()
		for i in instances.instance_count:
			var row:Array=groups[code][i]
			instances.set_instance_transform(i,row[0])
			instances.set_instance_color(i,colors[row[1]])
		node.multimesh=instances
		node.material_override=surfaces[code.y%4]
		node.visibility_range_end=155. if code.y>=4 else 580. if code.y%4==0 else 410.
		node.visibility_range_end_margin=22. if code.y>=4 else 48.
		if code.y>=4 or code.y%4==3:node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		preload("res://scripts/presentation/render_profile.gd").soften_distance(node)
		root.add_child(node)
