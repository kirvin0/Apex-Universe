extends Node3D
## A fixed number of tufts and stones is recycled at the edge of vision.
## The vertex shader reads the physical cell, surface blend and packed rut.
const Ground=preload("res://scripts/roam/terrain.gd")
var fields:Array[MultiMeshInstance3D]=[]
var paints:Array[ShaderMaterial]=[]

func _leaf_mesh(rock:bool)->ArrayMesh:
	var result:=ArrayMesh.new()
	var a:=[]
	a.resize(Mesh.ARRAY_MAX)
	var pos:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var uv:=PackedVector2Array()
	var indices:=PackedInt32Array()
	if rock:
		var rim:=[Vector3(-1.,-.08,-.68),Vector3(-.69,.06,.81),Vector3(.746,.17,.63),Vector3(1.,-.13,-.65)]
		for i in 4:
			var p:Vector3=rim[i]
			var q:Vector3=rim[(i+1)%4]
			var tip:=Vector3(.21,.861,-.248)
			var n:Vector3=(q-p).cross(tip-p).normalized()
			pos.append_array(PackedVector3Array([p,tip,q]))
			normals.append_array(PackedVector3Array([n+p.normalized()*.58,n+Vector3.UP*.78,n+q.normalized()*.58]))
			indices.append_array(PackedInt32Array([3*i,3*i+1,3*i+2]))
			uv.append_array(PackedVector2Array([Vector2.ZERO,Vector2.ONE,Vector2.DOWN]))
	else:
		for i in 2:
			var axis:=Vector3.RIGHT if i==0 else Vector3.BACK
			var side:=axis*.589
			var tip:=Vector3.UP+axis.cross(Vector3.UP)*.24
			var base:=-Vector3.UP*.13
			var j:=4*i
			pos.append_array(PackedVector3Array([base-side,base+side,tip+side,tip-side]))
			normals.append_array(PackedVector3Array([-axis,axis,axis,-axis]))
			indices.append_array(PackedInt32Array([j,j+1,j+2,j,j+2,j+3]))
			uv.append_array(PackedVector2Array([Vector2.DOWN,Vector2.ONE,Vector2.RIGHT,Vector2.ZERO]))
	a[Mesh.ARRAY_VERTEX]=pos
	a[Mesh.ARRAY_NORMAL]=normals
	a[Mesh.ARRAY_TEX_UV]=uv
	a[Mesh.ARRAY_INDEX]=indices
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	return result

# Nearest shoots are tapered geometry. Individual feet sample wheel
# pressure independently even when their neighbours share an atlas fan.
func _shoots()->ArrayMesh:
	var points:=PackedVector3Array()
	var faces:=PackedInt32Array()
	var normals:=PackedVector3Array()
	var uv:=PackedVector2Array()
	for i in 4:
		var side:=Vector3(cos(i*2.39),0.,sin(i*2.39))
		var front:=side.cross(Vector3.UP)
		var root:=front*(.13+.057*i)-Vector3.UP*.093
		var knee:=root+Vector3.UP*(.46+.039*i)+front*.092
		var tip:=root+Vector3.UP*(1.-.086*i)+front*(.36+.11*i)
		var w:=side*(.041-.006*i)
		var j:=points.size()
		points.append_array(PackedVector3Array([root-w,root+w,knee-w*.71,knee+w*.71,tip]))
		for p in range(j,j+5):
			normals.append((front+Vector3.UP*.4).normalized())
			uv.append(Vector2(float(p%2),1.-maxf(0.,points[p].y)))
		faces.append_array(PackedInt32Array([j,j+1,j+2,j+2,j+1,j+3,j+2,j+3,j+4]))
	var attrs:=[]
	attrs.resize(Mesh.ARRAY_MAX)
	attrs[Mesh.ARRAY_VERTEX]=points
	attrs[Mesh.ARRAY_NORMAL]=normals
	attrs[Mesh.ARRAY_TEX_UV]=uv
	attrs[Mesh.ARRAY_INDEX]=faces
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,attrs)
	return mesh

# Rasterise the same footprints as the baked shrub pass. This cuts dynamic
# vegetation only. The sediment, ground contact and water maps remain intact.
static func apron_mask(plots:Array)->Image:
	var mask:=Image.create(2048,2048,false,Image.FORMAT_R8)
	for plot:Dictionary in plots:
		var centre:=Vector2(plot.at)*.5+Vector2.ONE*1024.
		var half_size:=Vector2(plot.extent)*.5
		var radius:=ceili(half_size.length())
		var axis:=Vector2.RIGHT.rotated(-plot.yaw)
		var other:=Vector2(-axis.y,axis.x)
		for y in range(maxi(0,floori(centre.y)-radius),mini(2048,ceili(centre.y)+radius)):
			for x in range(maxi(0,floori(centre.x)-radius),mini(2048,ceili(centre.x)+radius)):
				var offset:=Vector2(x+.5,y+.5)-centre
				if absf(offset.dot(axis))<half_size.x and absf(offset.dot(other))<half_size.y:
					mask.set_pixel(x,y,Color.WHITE)
	return mask

func build(ground:Ground,needles:Texture2D,quality:String):
	var mask:=ImageTexture.create_from_image(apron_mask(preload("res://scripts/roam/roadside.gd").clearings(ground.field.yards.premises.clearings)))
	ground.ground.set_shader_parameter("yard_clearings",mask)
	var pixels:=preload("res://scripts/roam/obstacles.gd").bytes("brush_cover")
	var cover:=ImageTexture.create_from_image(Image.create_from_data(4096,4096,false,Image.FORMAT_R8,pixels))
	name="Undergrowth"
	for i in 4:
		var mat:=ShaderMaterial.new()
		mat.shader=preload("res://scripts/roam/verge.gdshader")
		mat.set_shader_parameter("brush_cover",cover)
		mat.set_shader_parameter("clearings",mask)
		mat.set_shader_parameter("sediment",ground.ground.get_shader_parameter("sediment"))
		mat.set_shader_parameter("passage",ground.ground.get_shader_parameter("passage"))
		mat.set_shader_parameter("needles",needles)
		mat.set_shader_parameter("pebble",i==2)
		for key in ["habitat","relief_map","colour_map","cover_map","history_map","folds","grid_uv","rut_width"]:
			mat.set_shader_parameter(key,ground._textures[key])
		ground.bind_tracks(mat)
		var item:=MultiMeshInstance3D.new()
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=_shoots() if i==3 else _leaf_mesh(i==2)
		item.multimesh=mm
		item.custom_aabb=AABB(Vector3(-127.,-447.,-127.),Vector3(254.,1011.,254.))
		item.material_override=mat
		item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(item)
		fields.append(item)
		paints.append(mat)
	configure(quality)

func configure(quality:String):
	_complete_fields()
	_flanks.clear()
	var tier:=maxi(0,["low","medium","high","cinematic"].find(quality))
	for i in fields.size():
		var extent:int=[[88,0,42,0],[120,66,74,60],[157,106,108,88],[189,149,136,112]][tier][i]
		_flanks.append(extent)
		fields[i].multimesh.instance_count=extent*extent
		fields[i].visible=extent>0
		paints[i].set_shader_parameter("flank",maxi(1,extent))
		paints[i].set_shader_parameter("pitch",PITCH[i])


# Only the driver sees these layers. Submit rectangles of the existing
# integer lattice rather than a square of mostly invisible instances.
# The shared medium grass remains available to every mirror.
const BLOCK:=12
const PITCH:=[.46,1.205,.34,.184]
var _flanks:=PackedInt32Array()
var _last_axis:=Vector2.ZERO
var _eye:=Vector2.INF
var _cone:=-1.

func _complete_fields()->void:
	if _cone<0.:return
	for i in [0,2,3]:
		fields[i].multimesh.visible_instance_count=-1
		paints[i].set_shader_parameter("tiled",false)
	_cone=-1.

func cull_driver(camera:Camera3D)->void:
	var vp:=camera.get_viewport()
	if _flanks.is_empty() or not camera.is_current() or camera.projection!=Camera3D.PROJECTION_PERSPECTIVE or preload("res://scripts/presentation/render_profile.gd").temporal(vp):
		_complete_fields()
		return
	var tr:=camera.get_camera_transform()
	var axis:=-Vector2(tr.basis.z.x,tr.basis.z.z).normalized()
	var side:=axis.orthogonal()
	var offset:=Vector2(tr.origin.x-position.x,tr.origin.z-position.z)
	var size:=vp.get_visible_rect().size
	var tangent:=0.
	# Projection onto XZ contains all heights, even across a cliff.
	# If any corner points behind the eye, keep the full disc.
	for corner:Vector2 in [Vector2.ZERO,Vector2(size.x,0.),size,Vector2(0.,size.y)]:
		var ray:=camera.project_ray_normal(corner)
		var flat:=Vector2(ray.x,ray.z)
		var along:=flat.dot(axis)
		if along<=.01:
			_complete_fields()
			return
		tangent=maxf(tangent,absf(side.dot(flat))/along)
	if _last_axis.distance_squared_to(axis)<.0004 and _eye.distance_squared_to(offset)<.25 and absf(_cone-tangent)<.01:return
	_last_axis=axis
	_eye=offset
	_cone=tangent
	var left:=(axis*tangent+side).normalized()
	var right:=(axis*tangent-side).normalized()
	for i in [0,2,3]:
		var n:=_flanks[i]
		if n<=0:continue
		var pitch:float=PITCH[i]
		var radius:=n*pitch*.49
		# Half a block diagonal plus one snapped cell, maximum wind
		# deflection, cached camera travel and angular error.
		var extent:=(BLOCK*.708+1.415)*pitch
		var guard:=extent+(.9 if i==2 else 3.5)+.6+.032*(radius+offset.length()+extent)
		var tiles:=PackedVector2Array()
		tiles.resize(256)
		var count:=0
		for z in range(0,n,BLOCK):
			for x in range(0,n,BLOCK):
				var center:=(Vector2(x,z)+Vector2.ONE*float(BLOCK/2-n/2))*pitch
				if center.length_squared()> (radius+extent)*(radius+extent):continue
				var delta:=center-offset
				if minf(left.dot(delta),right.dot(delta)) < -guard:continue
				tiles[count]=Vector2(x,z)
				count+=1
		var compact:=count*BLOCK*BLOCK<n*n
		var mm:=fields[i].multimesh
		mm.visible_instance_count=count*BLOCK*BLOCK if compact else -1
		paints[i].set_shader_parameter("tiled",compact)
		if compact:paints[i].set_shader_parameter("origins",tiles)

func follow(p:Vector2):
	position=Vector3(p.x,0.,p.y)
	for mat in paints:mat.set_shader_parameter("focus",p)
