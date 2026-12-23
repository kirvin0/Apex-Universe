extends RefCounted
## Local +Z points upstream, +X towards the lane at positive lateral offset.
## Each bank has its own red lens. No lights or collision shapes are added.
const Venue = preload("res://scripts/presentation/drag_strip_venue.gd")
const INK := Color("111923")
const CASE := Color("303943")
const RIM := Color("85929d")
const ORANGE := Color("ff7228")
const LENSES := [Color("ff9c12"), Color("ff9c12"), Color("ff9c12"), Color("21eb79"), Color("ff2234")]
const PITCH := .502
const TOP := 4.12

static func build(circuit: Node3D, track) -> Array:
	# Leave the imported scene intact for other consumers. Its detached bulbs
	# and short backing plate must never render through the replacement.
	for child: Node3D in circuit.find_children("*","Node3D",true,false):
		if str(child.get_meta("source_name",child.name)) == "drag-start-tree":
			child.hide()
			break
	var tree := Node3D.new()
	tree.name = "TimingTree"
	tree.transform = Venue._roadside(track,track.drag_start_s+13.,0.,true)
	circuit.add_child(tree)
	var metal := SurfaceTool.new()
	metal.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Flanged foot, post and reflective sleeves.
	Venue._box(metal,Vector3(0,.088,0),Vector3(.68,.19,.61),INK)
	Venue._box(metal,Vector3(0,.21,0),Vector3(.45,.085,.38),RIM)
	Venue._box(metal,Vector3(0,2.52,0),Vector3(.176,4.6,.176),CASE)
	for h in [.35,.58,.81,1.04,1.27,1.5,1.73]:
		Venue._box(metal,Vector3(0,h,0),Vector3(.183,.109,.183),ORANGE if h<1. else RIM)
	for h in [2.05,3.12,4.23,4.67]:
		Venue._box(metal,Vector3(0,h,-.025),Vector3(1.11,.107,.136),RIM)
	var lens := SphereMesh.new()
	lens.radius = .182
	lens.height = .364
	lens.radial_segments = 32
	lens.rings = 12
	var optic := _optic()
	var banks := []
	for side: int in [-1,1]:
		var x := side*.356
		var lights: Array[StandardMaterial3D] = []
		Venue._box(metal,Vector3(x,3.113,.14),Vector3(.51,2.55,.226),CASE)
		Venue._box(metal,Vector3(x,3.113,.259),Vector3(.478,2.507,.02),INK)
		Venue._box(metal,Vector3(x+.25*side,3.113,.247),Vector3(.022,2.552,.044),RIM)
		Venue._box(metal,Vector3(x,4.53,.1),Vector3(.194,.34,.123),CASE)
		Venue._box(metal,Vector3(x,4.677,.174),Vector3(.537,.373,.206),INK)
		Venue._box(metal,Vector3(x,4.897,.232),Vector3(.553,.054,.334),ORANGE)
		for i in 5:
			var centre := Vector3(x,TOP-i*PITCH,.27)
			# Narrow retaining ring, socket and open-bottom sun visor.
			_band(metal,centre,.226,.226,0.,.04,CASE)
			_band(metal,centre,.226,.205,.04,.055,RIM)
			_band(metal,centre,.205,.178,.055,.056,INK)
			_band(metal,centre,.22,.216,.054,.218,CASE,true)
			var lamp := StandardMaterial3D.new()
			lamp.emission_enabled = true
			lamp.emission = LENSES[i]
			lamp.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			lamp.emission_texture = optic
			lamp.emission_energy_multiplier = 0.
			lamp.albedo_texture = optic
			lamp.roughness = .27
			lamp.albedo_color = Color("1b2024")
			var face := MeshInstance3D.new()
			face.name = ("Left" if side<0 else "Right")+str(i)
			face.mesh = lens
			face.material_override = lamp
			face.scale.z = .29
			face.position = centre + Vector3.BACK*.045
			face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			tree.add_child(face)
			lights.append(lamp)
		# Two small pairs of white staging markers above each column.
		var ready := StandardMaterial3D.new()
		ready.emission_enabled = true
		ready.emission = Color("f6f5dd")
		ready.emission_energy_multiplier = 0.
		ready.albedo_color = Color("393f41")
		var indicators := MultiMesh.new()
		indicators.transform_format = MultiMesh.TRANSFORM_3D
		indicators.mesh = lens
		indicators.instance_count = 4
		for i in 4:
			var c := Vector3(x+(.106 if i%2 else -.106),4.595+.16*floori(i*.5),.28)
			_band(metal,c,.078,.064,0.,.026,RIM)
			indicators.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3(.346,.346,.134)),c+Vector3.BACK*.024))
		var pair := MultiMeshInstance3D.new()
		pair.name = "LeftStage" if side<0 else "RightStage"
		pair.multimesh = indicators
		pair.material_override = ready
		pair.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tree.add_child(pair)
		banks.append({"lights":lights,"stage":ready})
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.vertex_color_is_srgb = true
	finish.cull_mode = BaseMaterial3D.CULL_DISABLED
	finish.metallic = .34
	finish.roughness = .42
	metal.generate_normals()
	metal.index()
	metal.set_material(finish)
	var body := MeshInstance3D.new()
	body.name = "Frame"
	body.mesh = metal.commit()
	tree.add_child(body)
	return banks

static func _band(tool: SurfaceTool, origin: Vector3, r0: float, r1: float, z0: float, z1: float, color: Color, hood := false) -> void:
	tool.set_color(color)
	tool.set_smooth_group(0)
	var steps := 20 if hood else 32
	for i in steps:
		for corner: int in [0,2,1,1,2,3]:
			var t := float(i+corner%2)/steps
			var a := lerpf(-.18,PI+.18,t) if hood else t*TAU
			var r := r0 if corner<2 else r1
			var z := z0 if corner<2 else z1
			if hood and corner>=2:
				z = lerpf(z0+.014,z1,maxf(0.,sin(a)))
			tool.add_vertex(origin+Vector3(cos(a)*r,sin(a)*r,z))

static func _optic() -> Texture2D:
	# UVs are spherical. Mipmaps integrate the diode pattern at driving distances.
	var image := Image.create(128,64,false,Image.FORMAT_L8)
	for y in 64:
		for x in 128:
			var facing := absf(cos((x+.5)*TAU/128.))*sin((y+.5)*PI/64.)
			var diode := .74 if (x+(y>>1))%3==0 or y%3==0 else 1.
			var value := (.43+.57*facing)*diode
			image.set_pixel(x,y,Color(value,value,value))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
