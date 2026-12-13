extends SceneTree
## Read actual glTF face buffers without importing the vehicle or any images.
## This exercises source normals/UVs and the production mirror projection in <5s.
const Rig=preload("res://scripts/presentation/cockpit_presentation.gd")
var checks:=0
var failures:=0
var document: Dictionary
var binary: PackedByteArray
var parents:={}
var transforms:={}

func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures+=1;push_error(message)

func _initialize() -> void:call_deferred("run")

func node_transform(index: int) -> Transform3D:
	if transforms.has(index):return transforms[index]
	var node: Dictionary=document.nodes[index]
	var local:=Transform3D.IDENTITY
	if node.has("matrix"):
		var m: Array=node.matrix
		local=Transform3D(Basis(Vector3(m[0],m[1],m[2]),Vector3(m[4],m[5],m[6]),Vector3(m[8],m[9],m[10])),Vector3(m[12],m[13],m[14]))
	else:
		var r: Array=node.get("rotation",[0,0,0,1]);var t: Array=node.get("translation",[0,0,0]);var s: Array=node.get("scale",[1,1,1])
		local=Transform3D(Basis(Quaternion(r[0],r[1],r[2],r[3]))*Basis.from_scale(Vector3(s[0],s[1],s[2])),Vector3(t[0],t[1],t[2]))
	transforms[index]=node_transform(parents[index])*local if parents.has(index) else local
	return transforms[index]

func floats(accessor_index: int,components: int) -> Array:
	var accessor: Dictionary=document.accessors[accessor_index]
	var view: Dictionary=document.bufferViews[accessor.bufferView]
	assert(int(accessor.componentType)==5126,"Source mirror geometry must retain float accessors")
	var result: Array=[]
	var offset: int=int(view.get("byteOffset",0))+int(accessor.get("byteOffset",0))
	var stride: int=int(view.get("byteStride",components*4))
	for index in int(accessor.count):
		var start: int=offset+index*stride
		result.append(Vector3(binary.decode_float(start),binary.decode_float(start+4),binary.decode_float(start+8)) if components==3 else Vector2(binary.decode_float(start),binary.decode_float(start+4)))
	return result

func run() -> void:
	var path:="res://assets/cars/aurora-player.glb"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--assets-dir="):path=arg.trim_prefix("--assets-dir=")+"/aurora-player.glb"
	var file:=FileAccess.open(path,FileAccess.READ)
	check(file!=null,"Actual player mirror source can be read")
	if file==null:quit(1);return
	file.seek(12)
	var json_length:=file.get_32();file.get_32()
	document=JSON.parse_string(file.get_buffer(json_length).get_string_from_utf8())
	var binary_length:=file.get_32();file.get_32();binary=file.get_buffer(binary_length)
	var model:=Node3D.new();root.add_child(model)
	var role_nodes:={}
	for index in document.nodes.size():
		for child in document.nodes[index].get("children",[]):parents[int(child)]=index
	for index in document.nodes.size():
		var source: Dictionary=document.nodes[index]
		var role: String=str(source.get("extras",{}).get("native_cockpit_role",""))
		if not role.begins_with("mirror_"):continue
		var pivot:=Node3D.new();model.add_child(pivot);pivot.transform=node_transform(index)
		for key in source.extras:pivot.set_meta(key,source.extras[key])
		role_nodes[index]=pivot
	for index in document.nodes.size():
		var source: Dictionary=document.nodes[index]
		if not bool(source.get("extras",{}).get("native_display_surface",false)):continue
		var ancestor: int=int(parents.get(index,-1))
		while ancestor>=0 and not role_nodes.has(ancestor):ancestor=int(parents.get(ancestor,-1))
		if ancestor<0:continue
		var attributes: Dictionary=document.meshes[source.mesh].primitives[0].attributes
		var mesh:=ArrayMesh.new();var arrays: Array=[];arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=PackedVector3Array(floats(int(attributes.POSITION),3))
		arrays[Mesh.ARRAY_NORMAL]=PackedVector3Array(floats(int(attributes.NORMAL),3))
		arrays[Mesh.ARRAY_TEX_UV]=PackedVector2Array(floats(int(attributes.TEXCOORD_0),2))
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS,arrays)
		var face:=MeshInstance3D.new();face.mesh=mesh;role_nodes[ancestor].add_child(face)
		face.transform=node_transform(ancestor).affine_inverse()*node_transform(index);face.set_meta("native_display_surface",true)
	var cluster:=Node3D.new();model.add_child(cluster);cluster.position.y=-10;cluster.set_meta("native_cockpit_role","cluster_screen")
	var screen:=MeshInstance3D.new();screen.mesh=QuadMesh.new();screen.set_meta("native_display_surface",true);cluster.add_child(screen)
	var camera:=Camera3D.new();root.add_child(camera);camera.position=Vector3(.35,1.15,-.32);camera.look_at(Vector3(0,1.15,10))
	var rig:=Rig.new();root.add_child(rig);rig.main_camera=camera;rig.setup(model,{})
	check(rig.mirrors.size()==3,"Actual source retains three separately addressable mirror faces")
	for entry in rig.mirrors:
		var pivot: Node3D=rig.roles[entry.role].node
		var center_mirror: bool=entry.role=="mirror_center"
		check(is_zero_approx(float(Rig.data(pivot,"mirror_radius",0.0))) if center_mirror else is_equal_approx(float(Rig.data(pivot,"mirror_radius",0.0)),.8),"Actual source declares flat center and automotive convex side optics: "+entry.role)
		check(rig._mirror_projection(entry),"Actual source optical face projects from the real driver eye: "+entry.role)
		var face: MeshInstance3D=rig.roles[entry.role].face
		var center: Vector3=face.global_transform*face.mesh.get_aabb().get_center()
		var side:=1.0 if entry.role=="mirror_left" else -1.0
		var rear:=Vector3(0 if center_mirror else side*1.8,center.y,-36.62 if center_mirror else -19.62)
		var horizon: Vector2=entry.camera.unproject_position(rear)/Vector2(entry.viewport.size)
		check(horizon.x>.15 and horizon.x<.85 and horizon.y>.3 and horizon.y<.7,"Rear horizon sits inside the actual mirror aperture: "+entry.role)
		if not center_mirror:
			for lateral in [-2.0,2.0]:
				var marker: Vector2=entry.camera.unproject_position(rear+Vector3(lateral,0,0))/Vector2(entry.viewport.size)
				check(marker.x>0 and marker.x<1 and marker.y>0 and marker.y<1,"Actual convex side mirror covers both edges of a four-metre rear lane: "+entry.role)
		var arrays: Array=face.mesh.surface_get_arrays(0)
		var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX];var uv: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
		var mapping_error:=0.0
		var live:=rig.roles[entry.role].live_mirror_material as ShaderMaterial
		check(live.get_shader_parameter("rear_view")==entry.viewport.get_texture(),"Mirror samples its own live camera")
		var scale: Vector2=live.get_shader_parameter("uv_scale")
		var offset: Vector2=live.get_shader_parameter("uv_offset")
		for index in points.size():
			var projected: Vector2=entry.camera.unproject_position(face.global_transform*points[index])/Vector2(entry.viewport.size)
			var mapped:=uv[index]*scale+offset
			mapping_error=maxf(mapping_error,projected.distance_to(mapped))
		check(mapping_error<.006,"Actual imported mirror UVs preserve horizontal orientation and upright projection: "+entry.role)
		print("MIRROR_SOURCE_OPTICS ",entry.role," horizon=",horizon," uv_error=",mapping_error)
	rig.shutdown()
	print("MIRROR_SOURCE_OPTICS_TEST ",checks," checks, ",failures," failures")
	quit(failures)
