extends RefCounted

const FINISH = preload("res://scripts/presentation/cabin_finish.gdshader")
# sRGB, metallic, roughness, normal amplitude, yarn contrast, clearcoat.
const TRIM = {
	"Aurora cabin leather": ["29282a",.0,.49,.47,.86,.036],
	"Aurora cabin satin black": ["252830",.12,.41,.0,.0,.024],
	"Aurora cabin ivory stripe": ["efe9df",.07,.42,.0,.0,.07],
	"Aurora cabin textile": ["2a292c",.0,.86,.81,.99,.0],
	"Harness orange": ["ff741c",.0,.82,.59,.78,.0],
	"Aurora blue stitching": ["579bc7",.0,.66,.05,.07,.0],
	"Aurora cabin blue fascia": ["4279a1",.29,.34,.06,.12,.19],
	"Brushed aluminium": ["c9c7c6",.78,.32,.073,.38,.045],
	"Machined metal": ["d6d5d4",.84,.22,.038,.16,.12],
}

static func apply(model: Node3D,modified: Array) -> void:
	var cockpit:=model.find_child("Cockpit",true,false)
	if not cockpit: return
	var finishes:={}
	var model_space := model.global_transform.affine_inverse()
	for mesh: MeshInstance3D in cockpit.find_children("*","MeshInstance3D",true,false):
		if not mesh.mesh: continue
		var rest: Transform3D = model_space * mesh.global_transform
		if not finishes.has(rest): finishes[rest]={}
		var slot: Dictionary = finishes[rest]
		for surface in mesh.mesh.get_surface_count():
			var source=mesh.get_active_material(surface)
			if not source is StandardMaterial3D or source.resource_name not in TRIM: continue
			var key: String=source.resource_name
			var spec: Array=TRIM[key]
			if not slot.has(key):
				var m:=ShaderMaterial.new()
				m.shader=FINISH
				m.set_shader_parameter("rest_to_car",rest)
				m.set_shader_parameter("cavity",preload("res://assets/cars/aurora-cavity.png"))
				m.resource_name=key
				var brushed: bool=spec[1]>.6
				m.set_shader_parameter("brushed",brushed)
				m.set_shader_parameter("grain",preload("res://assets/cars/aurora-player_cast_metal-normal.png") if brushed else source.normal_texture)
				m.set_shader_parameter("tint",Color(spec[0]))
				for i in 5: m.set_shader_parameter(["metal","rough","relief","weave","coat"][i],spec[i+1])
				slot[key]=m
			modified.append({"mesh":mesh,"surface":surface,"original":mesh.get_surface_override_material(surface)})
			mesh.set_surface_override_material(surface,slot[key])
