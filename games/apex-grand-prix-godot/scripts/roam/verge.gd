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

func build(ground:Ground,needles:Texture2D,quality:String):
	name="Undergrowth"
	for i in 4:
		var mat:=ShaderMaterial.new()
		mat.shader=preload("res://scripts/roam/verge.gdshader")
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
	var tier:=maxi(0,["low","medium","high","cinematic"].find(quality))
	for i in fields.size():
		var extent:int=[[88,0,42,0],[120,66,74,60],[157,106,108,88],[189,149,136,112]][tier][i]
		fields[i].multimesh.instance_count=extent*extent
		fields[i].visible=extent>0
		paints[i].set_shader_parameter("flank",maxi(1,extent))
		paints[i].set_shader_parameter("pitch",[.46,1.205,.34,.184][i])

func follow(p:Vector2):
	position=Vector3(p.x,0.,p.y)
	for mat in paints:mat.set_shader_parameter("focus",p)
