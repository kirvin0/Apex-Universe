extends RefCounted
## Only active on a valley instance. Keep the underlying paint, metal and
## glass finishes; never edit a shared GLB resource.
const Grid=preload("res://scripts/roam/heightfield.gd")
const Film=preload("res://scripts/roam/coating.gd")
const Geometry=preload("res://scripts/presentation/vehicle_geometry.gd")
const BladeRig=preload('res://scripts/roam/beam.gd')
var wipers:BladeRig
var overlays:Array[ShaderMaterial]=[]
var faces:Array[MeshInstance3D]=[]
var rest_frames:Array[Transform3D]=[]
var coatings:Array[ShaderMaterial]=[]
var panes:Array=[]
var source:Texture2D
var active:=false

static func texture() -> ImageTexture:
	var im:=Image.create_from_data(1024,1024,false,Image.FORMAT_RGBA8,Grid.unpack("spray",4194304))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

func _finish(index:int,base:Vector3) -> ShaderMaterial:
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://scripts/roam/dirt.gdshader")
	mat.set_shader_parameter("casing",index)
	mat.set_shader_parameter("wheelbase",Vector3(base.x,base.z,base.y))
	mat.set_shader_parameter("spatters",source)
	# Deposit sits on the metal and tyre. Transparent water (-3), airborne
	# spray and the view through the windscreen must composite over it.
	mat.render_priority=-8
	overlays.append(mat)
	return mat

# Store the mesh-to-shell (or mesh-to-wheel) transform before the first
# animation tick. Instanced rows allow one shared finish across many parts
# without mixing a physics pose with the interpolated rendering pose.
static func _bind_frame(part:MeshInstance3D,rest:Transform3D)->void:
	var rows:=rest.basis.transposed()
	part.set_instance_shader_parameter(&"deposit_x",Vector4(rows.x.x,rows.x.y,rows.x.z,rest.origin.x))
	part.set_instance_shader_parameter(&"deposit_y",Vector4(rows.y.x,rows.y.y,rows.y.z,rest.origin.y))
	part.set_instance_shader_parameter(&"deposit_z",Vector4(rows.z.x,rows.z.y,rows.z.z,rest.origin.z))

func attach(rig:Dictionary,glazing:Array,cabin,noise:Texture2D,film:Film,id:="") -> void:
	source=noise
	var root:Node3D=rig.model
	var axle:Vector3=rig.corners.fl.model_base.origin
	var coating:=_finish(-1,axle)
	var shell:=root.find_child("Shell",true,false)
	var interior:=root.find_child("Cockpit",true,false)
	if shell:
		for m:MeshInstance3D in shell.find_children("*","MeshInstance3D",true,false):
			if not m.mesh or not m.is_visible_in_tree() or m.material_overlay:continue
			# Some players carry the complete tub under Shell. Only take paint,
			# metalwork and the exposed fascia; glass gets its own deposit mask.
			if interior and (m==interior or interior.is_ancestor_of(m)):continue
			var sealed:=false
			for surface in m.mesh.get_surface_count():
				var finish:=m.get_active_material(surface)
				if not finish:continue
				if (finish is ShaderMaterial and finish in glazing) or "fabric" in finish.resource_name:
					sealed=true
					break
			if sealed:continue
			var rest:=Geometry._relative(m,root)
			var box:AABB=rest*m.get_aabb()
			if box.position.y>.8 or box.size.length()<.52 or box.size.y<.024:continue
			if box.end.x<.69*axle.x and box.position.x>-.69*axle.x and maxf(absf(box.position.z),absf(box.end.z))<axle.z:continue
			if "glass" in str(m.get_parent().name).to_lower():continue
			faces.append(m)
			rest_frames.append(rest)
			if m==rig.get("press_panel"):
				var shaped:=_finish(-1,axle)
				rig.press_soil=shaped
				coatings.append(shaped)
			else:
				coatings.append(coating)
	for i in 4:
		var wheel:Node3D=rig.corners[Geometry.TAGS[i]].spin
		if not wheel:continue
		var splash:=_finish(i,axle)
		for m:MeshInstance3D in wheel.find_children("*","MeshInstance3D",true,false):
			if not m.mesh or not m.is_visible_in_tree() or m.material_overlay:continue
			var rest:=Geometry._relative(m,wheel)
			var box:AABB=rest*m.get_aabb()
			if maxf(box.size.z,box.size.y)<axle.y*.78:continue
			faces.append(m)
			rest_frames.append(rest)
			coatings.append(splash)
	panes=glazing
	for part:MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		if not part.mesh:continue
		for surface in part.mesh.get_surface_count():
			var finish:=part.get_active_material(surface)
			if finish is ShaderMaterial and finish in panes:
				_bind_frame(part,Geometry._relative(part,root))
				break
	if not id:id=root.scene_file_path.get_file().trim_suffix("-player.glb")
	if cabin:
		wipers=cabin.fit_wipers(id,root,glazing)
		if wipers:wipers.bind_film(film,glazing)
	elif not panes.is_empty() and id in BladeRig.SETUPS:
		wipers=BladeRig.new()
		wipers.bind_remote(id,film,panes)
	for pane in panes:pane.set_shader_parameter("valley_grime",source)

func show_coating(visible:bool) -> void:
	if visible!=active:
		active=visible
		for i in faces.size():
			faces[i].material_overlay=coatings[i] if active else null
			if active:_bind_frame(faces[i],rest_frames[i])
		for pane in panes:pane.set_shader_parameter("valley_film",active)

func apply(film:Film) -> void:
	show_coating(film.visible())
	if wipers:wipers.sweep(film,active)
	if not active:return
	for mat in overlays:
		mat.set_shader_parameter("mud",film.soil)
		mat.set_shader_parameter("damp",film.damp)
		mat.set_shader_parameter("sand",film.grit)
		mat.set_shader_parameter("rearward",film.aft)
		mat.set_shader_parameter("collar",film.lift)
	var mist:=Vector4(film.screen,film.dew,film.soil.length()*.42,film.damp.length()*.42)
	for pane in panes:
		pane.set_shader_parameter("mist",mist)
