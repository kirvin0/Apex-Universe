extends RefCounted
## Detail passes are local to the showroom. Geometry follows its authored
## parent through disassembly, cutaways and test stand animations.
const SILVER = Color("c3cfda")
const GRAPHITE = Color("28323e")
const RUBBER = Color("111419")

static func apply(model: Node3D, section: String, paint: Color) -> void:
	if section=="vehicle": return
	# Touring has machined rotors and damper collars in the moving assembly.
	# Avoid laying a second, static pattern over the real bores and threads.
	var machined := model.find_child("Opposed piston casing *", true, false) != null
	var threaded := model.find_child("Threaded shock sleeve *", true, false) != null
	var finishes := {}
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if not mesh.mesh: continue
		var tag := str(mesh.get_meta("extras",{}).get("source_name",mesh.name)).to_lower().replace(" ","-")
		var accent := tag.contains("caliper") or tag.contains("cover") or tag.contains("spring") or tag.contains("damper-body")
		for index in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(index) as StandardMaterial3D
			if not source or source.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or source.shading_mode==BaseMaterial3D.SHADING_MODE_UNSHADED: continue
			var key := source.get_instance_id()*2+int(accent)
			if not finishes.has(key):
				var mat := source.duplicate() as StandardMaterial3D
				mat.roughness=clampf(mat.roughness,.21,.56)
				if accent and mat.albedo_color.s<.45:
					mat.albedo_color=paint
					mat.metallic=.55
				elif mat.albedo_color.s<.28 and mat.albedo_color.v>.24:
					mat.metallic=maxf(.58,mat.metallic)
				finishes[key]=mat
			mesh.set_surface_override_material(index,finishes[key])
		if tag.contains("cam-cover") or tag in ["power-electronics","intake-plenum","plenum","six-speed-transmission-casing","12-volt-battery"]:
			_case_hardware(mesh,tag)
		elif (tag.contains("brake-disc") and not machined) or tag in ["clutch-pressure-plate","clutch-disc"]:
			_disc_faces(mesh)
		elif not threaded and (tag.contains("damper-body") or tag.begins_with("damper-tube")):
			_strut_collars(mesh,paint)
	# Surface overrides share a material across several children. Keep it
	# alive until the last instance has unregistered from the renderer.
	model.set_meta("workshop_finishes",finishes.values())

static func _repeat(parent: MeshInstance3D, shape: PrimitiveMesh, color: Color, points: PackedVector3Array, basis: Basis = Basis.IDENTITY) -> void:
	if points.is_empty(): return
	var finish := StandardMaterial3D.new()
	finish.albedo_color=color
	finish.metallic=.14 if color==RUBBER else .68
	finish.roughness=.47 if color==RUBBER else .29
	shape.material=finish
	var instances:=MultiMesh.new()
	instances.transform_format=MultiMesh.TRANSFORM_3D
	instances.mesh=shape
	instances.instance_count=points.size()
	for i in points.size():
		instances.set_instance_transform(i,Transform3D(basis,points[i]))
	var batch:=MultiMeshInstance3D.new()
	batch.name="WorkshopHardware"
	batch.layers=2
	batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.multimesh=instances
	parent.add_child(batch)

static func _pin(radius: float, height: float, sides: int) -> CylinderMesh:
	var pin:=CylinderMesh.new()
	pin.radial_segments=sides
	pin.rings=1
	pin.top_radius=radius
	pin.bottom_radius=radius
	pin.height=height
	return pin

static func _case_hardware(mesh: MeshInstance3D, tag: String) -> void:
	var box:=mesh.get_aabb()
	if box.size.x<.11 or box.size.z<.15 or box.size.y<.03: return
	var top:=box.get_center()+Vector3.UP*box.size.y*.5
	var mount:=PackedVector3Array()
	var grooves:=PackedVector3Array()
	for side in [-1,1]:
		for end in [-1,1]:
			mount.append(top+Vector3(side*box.size.x*.37,.001,end*box.size.z*.39))
		if tag.contains("cam-cover"): grooves.append(top+Vector3(side*box.size.x*.31,0,0))
	_repeat(mesh,_pin(.013,.005,16),GRAPHITE,mount)
	_repeat(mesh,_pin(.008,.013,6),SILVER,mount)
	if tag in ["plenum","intake-plenum","power-electronics","12-volt-battery","six-speed-transmission-casing"]:
		for index in 6:
			grooves.append(top+Vector3((index-2.5)*box.size.x*.098,.001,0))
	var fin:=BoxMesh.new()
	fin.size=Vector3(.007,.009,box.size.z*.63)
	_repeat(mesh,fin,GRAPHITE if tag=="12-volt-battery" else SILVER,grooves)

static func _disc_faces(mesh: MeshInstance3D) -> void:
	var box:=mesh.get_aabb()
	var axis:=box.size.min_axis_index()
	var radius:=box.size[box.size.max_axis_index()]*.5
	if radius<.09 or box.size[axis]>.08: return
	var normal:=Vector3.ZERO
	normal[axis]=1
	var basis:=Basis(Quaternion(Vector3.UP,normal))
	var bores:=PackedVector3Array()
	var bolts:=PackedVector3Array()
	for face in [-1,1]:
		var origin: Vector3=box.get_center()+normal*face*box.size[axis]*.5
		for i in 28:
			for ring in 2:
				var angle: float=TAU*(i+.33*ring)/28
				bores.append(origin+basis*Vector3(cos(angle),0,sin(angle))*radius*(.76+ring*.115))
		for i in 8:
			var angle:=TAU*i/8
			bolts.append(origin+basis*Vector3(cos(angle),0,sin(angle))*radius*.52)
	_repeat(mesh,_pin(.0036,.0018,9),RUBBER,bores,basis)
	_repeat(mesh,_pin(.007,.008,6),SILVER,bolts,basis)

static func _strut_collars(mesh: MeshInstance3D, paint: Color) -> void:
	var box:=mesh.get_aabb()
	var axis:=box.size.max_axis_index()
	var radius:=box.size[box.size.min_axis_index()]*.52
	if radius<.013 or radius>.081 or box.size[axis]<.12: return
	var normal:=Vector3.ZERO
	normal[axis]=1
	var basis:=Basis(Quaternion(Vector3.UP,normal))
	var offset:=normal*box.size[axis]*.34
	var center:=box.get_center()
	_repeat(mesh,_pin(radius,.022,20),paint,PackedVector3Array([center+offset,center-offset]),basis)
	_repeat(mesh,_pin(radius*1.04,.006,20),SILVER,PackedVector3Array([center+offset-normal*.012,center-offset+normal*.012]),basis)
