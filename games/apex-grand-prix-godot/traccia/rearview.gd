extends Node
var mirrors=[]
var counter=0
func build(car):
	for sign4 in [1.,-1.,0.]:
		var center=sign4==0.
		var vp=SubViewport.new()
		vp.size=Vector2i(384,104) if center else Vector2i(320,160)
		vp.render_target_update_mode=SubViewport.UPDATE_DISABLED
		vp.positional_shadow_atlas_size=0
		add_child(vp)
		var rear=Camera3D.new()
		vp.add_child(rear)
		rear.fov=21. if center else 38.
		rear.far=650.
		rear.near=.086
		rear.current=true
		var m=StandardMaterial3D.new()
		m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_texture=vp.get_texture()
		m.uv1_scale=Vector3(-1,1,1)
		m.uv1_offset=Vector3(1,0,0)
		m.cull_mode=BaseMaterial3D.CULL_DISABLED
		var pane=MeshInstance3D.new()
		var data=[]
		data.resize(Mesh.ARRAY_MAX)
		var coords=PackedVector3Array([Vector3.ZERO])
		var uv=PackedVector2Array([Vector2(.5,.5)])
		var indices=PackedInt32Array()
		for i in 41:
			var a=i*TAU/40.
			var x=signf(cos(a))*pow(absf(cos(a)),.48 if center else .82)
			var y=signf(sin(a))*pow(absf(sin(a)),.48 if center else .82)
			coords.append(Vector3(x*.074,y*.019,0) if center else Vector3(x*.079,y*.04,0))
			uv.append(Vector2(.5+x*.5,.5-y*.5))
			if i>0:indices.append_array([0,i,i+1])
		data[Mesh.ARRAY_VERTEX]=coords
		data[Mesh.ARRAY_TEX_UV]=uv
		data[Mesh.ARRAY_INDEX]=indices
		pane.mesh=ArrayMesh.new()
		pane.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
		pane.layers=1<<17
		pane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pane.material_override=m
		rear.cull_mask&= ~(1<<17)
		pane.position=Vector3(-.025,1.038,-.109) if center else Vector3(sign4*.97,.871,.277)
		car.add_child(pane)
		pane.visible=false
		mirrors.append([pane,vp,rear,sign4])
func tick(active,env):
	counter+=1
	for entry in mirrors:
		var pane=entry[0]
		pane.visible=active
		if not active:continue
		if counter%4 not in ([0,2] if entry[3]==0 else ([1] if entry[3]>0 else [3])):continue
		var rear=entry[2]
		rear.environment=env
		if entry[3]==0:
			rear.global_transform=pane.get_parent().global_transform*Transform3D(Basis(Vector3.RIGHT,-.09),Vector3(0,1.034,-1.89))
		else:rear.global_transform=pane.global_transform*Transform3D(Basis.from_euler(Vector3(-.06,-.21*entry[3],0)),Vector3(.026*entry[3],0,-.04))
		entry[1].render_target_update_mode=SubViewport.UPDATE_ONCE
