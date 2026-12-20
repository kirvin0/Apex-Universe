extends RefCounted
## Low camera details shared between lobby, race and free drive. All sizes
## are in model metres. No bleed into loose assemblies on the workshop rig.
const Hull=preload("res://scripts/driving/physics/shell.gd")
const Tags:=["fl","fr","rl","rr"]
static var templates:Dictionary={}
static var trim:StandardMaterial3D

static func tyres(rig:Dictionary):
	for tag in Tags:
		var wheel:Dictionary=rig.corners[tag]
		if not wheel.spin:continue
		var radius:float=rig.geometry.wheel_radius
		var skins:Array[ShaderMaterial]=[]
		var alloy:Dictionary={}
		for piece:MeshInstance3D in wheel.spin.find_children("*","MeshInstance3D",true,false):
			if not piece.mesh:continue
			var size:=piece.mesh.get_aabb().size
			for i in piece.mesh.get_surface_count():
				var source:=piece.get_active_material(i)
				if not source:continue
				var plain:=source as StandardMaterial3D
				var name:=source.resource_name
				var dark:bool=plain and plain.roughness>.69 and plain.metallic<.13 and plain.albedo_color.v<.46
				if source is ShaderMaterial and name in ["V12 radial","GT radial","SR radial","Tyre rubber"]:
					var casing:=source.duplicate() as ShaderMaterial
					casing.set_shader_parameter("radius",radius)
					casing.set_shader_parameter("half_width",float(rig.geometry.wheel_width)*.5)
					piece.set_surface_override_material(i,casing)
					skins.append(casing)
				elif maxf(size.z,size.y)>radius*1.82 and (dark or (plain and plain.albedo_texture and plain.metallic<.1 and plain.roughness>.69) or name in ["Tyre rubber","tread-block","Tyre grooves"]):
					var rubber:=ShaderMaterial.new()
					rubber.shader=preload("res://scripts/presentation/contact_patch.gdshader")
					rubber.resource_name=name
					if plain and plain.albedo_texture:rubber.set_shader_parameter("rubber_map",plain.albedo_texture)
					rubber.set_shader_parameter("radius",radius)
					rubber.set_shader_parameter("half_width",float(rig.geometry.wheel_width)*.5)
					rubber.set_shader_parameter("tint",plain.albedo_color if plain else Color("202229"))
					rubber.set_shader_parameter("base_roughness",.86 if "grooves" in name else .734)
					piece.set_surface_override_material(i,rubber)
					skins.append(rubber)
				elif plain and plain.metallic>.42 and plain.roughness<.49 and maxf(size.y,size.z)>radius*1.18:
					# Keep the hard leading edge of each spoke. Filter only
					# subpixel specular glints, never the fixed caliper.
					if not alloy.has(plain):
						var satin:=plain.duplicate() as StandardMaterial3D
						alloy[plain]=[satin,plain.roughness]
					piece.set_surface_override_material(i,alloy[plain][0])
		wheel.skins=skins
		wheel.alloy=alloy.values()
		wheel.spin_band=-1

static func patch(wheel:Dictionary,weight:float,rate:float):
	if not wheel.has("skins"):return
	var pivot:Node3D=wheel.pivot
	var axis:=pivot.global_basis.x.normalized()
	var hub:=pivot.global_position
	var load_value:=clampf(weight*.008,0.,.016)
	var band:=roundi(smoothstep(18.,95.,rate)*10.)
	for casing:ShaderMaterial in wheel.skins:
		casing.set_shader_parameter("hub",Vector4(hub.x,hub.y,hub.z,load_value))
		casing.set_shader_parameter("axle",axis)
		if band!=wheel.spin_band:casing.set_shader_parameter("spin_rate",float(band)*9.)
	if band!=wheel.spin_band:
		for item in wheel.alloy:
			item[0].roughness=minf(.55,item[1]+band*.011)
		wheel.spin_band=band

static func _quad(s:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,tint:Color):
	var normal:Vector3=(c-a).cross(b-a).normalized()
	s.set_normal(normal)
	s.set_color(tint)
	for p in [a,b,c,a,c,d]:s.add_vertex(p)

static func _tray(s:SurfaceTool,x:float,z:float,y:float,w:float,l:float,bevel:float,col:Color):
	var lower:=PackedVector3Array()
	var upper:=PackedVector3Array()
	for p in [Vector2(-w+bevel,-l),Vector2(w-bevel,-l),Vector2(w,-l+bevel),Vector2(w,l-bevel),Vector2(w-bevel,l),Vector2(-w+bevel,l),Vector2(-w,l-bevel),Vector2(-w,-l+bevel)]:
		lower.append(Vector3(x+p.x,y,z+p.y))
		upper.append(Vector3(x+p.x*1.008,y+.009,z+p.y*1.006))
	for i in 8:
		var j:=(i+1)%8
		_quad(s,lower[i],lower[j],upper[j],upper[i],Color("454a53"))
		s.set_normal(Vector3.DOWN)
		s.set_color(col)
		for p in [Vector3(x,y,z),lower[j],lower[i]]:s.add_vertex(p)

static func reverse_insert(model:Node3D)->StandardMaterial3D:
	var finish:=StandardMaterial3D.new()
	finish.resource_name="S1 clear reversing insert"
	finish.roughness=.21
	finish.metallic=.55
	finish.albedo_color=Color("645a57")
	finish.emission_enabled=true
	finish.emission=Color("f7faff")
	finish.emission_energy_multiplier=0.
	var strip:=BoxMesh.new()
	strip.size=Vector3(.110,.019,.009)
	strip.material=finish
	for side in [-1,1]:
		var insert:=MeshInstance3D.new()
		insert.mesh=strip
		insert.position=Vector3(side*.463,.730,-2.116)
		insert.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.add_child(insert)
	return finish

static func install(model:Node3D,id:String,studio:bool):
	if not Hull.HULLS.has(id) or model.has_node("BellyShield06"):return
	if not templates.has(id):
		var dim:Array=Hull.HULLS[id]
		var w:float=dim[2]
		var mid:=float(dim[0]+dim[1])*.201
		var pan:=.128 if id=="kerbside" else .100 if id in ["pinnacle","tempest","apex-gt","stratos"] else .116
		var tool:=SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tray(tool,0.,0.,pan,w*.54,mid,.12,Color("202329"))
		_tray(tool,0.,0.,pan-.004,w*.83,mid*.435,.07,Color("282c31"))
		for sign_x in [-1.,1.]:
			_tray(tool,sign_x*w*.70,0.,pan-.014,.045,mid*.392,.021,Color("3b4046"))
			for station in [-.67,-.29,.29,.67]:
				_tray(tool,sign_x*w*.405,mid*station,pan-.018,.076,.209,.029,Color("343840"))
				for offset in [-.14,.14]:
					_tray(tool,sign_x*w*.405,mid*station+offset,pan-.021,.011,.011,.006,Color("818487"))
		for lane in [-1.,0.,1.]:
			_tray(tool,lane*.113,0.,pan-.012,.028,mid*.927,.018,Color("43464b") if id=="volt" else Color("2a2d32"))
		tool.index()
		templates[id]=tool.commit()
	if not trim:
		trim=StandardMaterial3D.new()
		trim.vertex_color_use_as_albedo=true
		trim.vertex_color_is_srgb=true
		trim.roughness=.54
		trim.metallic=.55
		trim.cull_mode=BaseMaterial3D.CULL_DISABLED
	var plate:=MeshInstance3D.new()
	plate.name="BellyShield06"
	plate.mesh=templates[id]
	plate.material_override=trim
	plate.layers=2 if studio else 1
	plate.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(plate)
