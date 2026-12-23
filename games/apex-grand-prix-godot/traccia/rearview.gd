extends Node
var mirrors=[]
var counter=0
var was_active=false
func build(car):
	for sign4 in [1.,-1.,0.]:
		var center=sign4==0.
		var vp=SubViewport.new()
		vp.size=Vector2i(448,112) if center else Vector2i(320,160)
		vp.render_target_update_mode=SubViewport.UPDATE_DISABLED
		vp.positional_shadow_atlas_size=0
		add_child(vp)
		var rear=Camera3D.new()
		vp.add_child(rear)
		rear.fov=17. if center else 31.
		rear.far=650.
		rear.near=.086
		rear.current=true
		var m=StandardMaterial3D.new()
		m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_texture=vp.get_texture()
		# The reflective face is viewed along +Z: increasing local X already
		# runs from screen-right to screen-left. A second UV flip swaps lanes.
		m.albedo_color=Color(.92,.958,.97)
		m.texture_repeat=false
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
			coords.append(Vector3(x*.0775,y*.0206,0) if center else Vector3(x*.0825,y*.042,0))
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
		pane.transform=car.mirror_pose(sign4)
		pane.translate_object_local(Vector3.FORWARD*.0016)
		car.add_child(pane)
		pane.visible=false
		mirrors.append([pane,vp,rear,sign4])
func tick(active,env):
	var refresh=active and not was_active
	was_active=active
	counter+=1
	for entry in mirrors:
		var pane=entry[0]
		pane.visible=active
		if not active:continue
		var side=entry[3]
		# Fill all three on camera entry, then alternate centre / driver /
		# centre / passenger. Use the vehicle axes, not the tilted housing.
		var due=counter%2==0 if side==0. else counter%4==(1 if side>0. else 3)
		if not refresh and not due:continue
		var rear=entry[2]
		rear.environment=env
		var origin=Vector3(0,1.018,-1.91) if side==0. else pane.position+Vector3(.028*side,0,-.045)
		var heading=Vector3(.351*side,-.052 if side==0. else -.086,-1.)
		rear.global_transform=pane.get_parent().global_transform*Transform3D(Basis.looking_at(heading),origin)
		entry[1].render_target_update_mode=SubViewport.UPDATE_ONCE
