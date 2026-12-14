extends RefCounted

const FINISH = preload("res://scripts/presentation/cabin_finish.gdshader")
# sRGB, metallic, roughness, normal amplitude, yarn contrast, clearcoat.
const TRIM = {
	"Aurora cabin leather": ["232325",.0,.56,.52,.79,.055],
	"Aurora cabin textile": ["252528",.0,.84,.71,.85,.0],
	"Harness orange": ["ff7926",.0,.73,.60,.77,.0],
	"Aurora cabin blue fascia": ["4484b4",.23,.38,.09,.26,.23],
	"Brushed aluminium": ["d8d5d1",.71,.31,.095,.33,.06],
	"Machined metal": ["faf9f7",.83,.19,.055,.18,.13],
}

static func apply(model: Node3D,modified: Array) -> void:
	var cockpit:=model.find_child("Cockpit",true,false)
	if not cockpit: return
	var finishes:={}
	for mesh: MeshInstance3D in cockpit.find_children("*","MeshInstance3D",true,false):
		if not mesh.mesh: continue
		for surface in mesh.mesh.get_surface_count():
			var source=mesh.get_active_material(surface)
			if not source is StandardMaterial3D or source.resource_name not in TRIM: continue
			var key: String=source.resource_name
			var spec: Array=TRIM[key]
			if not finishes.has(key):
				var m:=ShaderMaterial.new()
				m.shader=FINISH
				m.resource_name=key
				var brushed: bool=spec[1]>.6
				m.set_shader_parameter("brushed",brushed)
				m.set_shader_parameter("grain",preload("res://assets/cars/aurora-player_cast_metal-normal.png") if brushed else source.normal_texture)
				m.set_shader_parameter("tint",Color(spec[0]))
				for i in 5: m.set_shader_parameter(["metal","rough","relief","weave","coat"][i],spec[i+1])
				finishes[key]=m
			modified.append({"mesh":mesh,"surface":surface,"original":mesh.get_surface_override_material(surface)})
			mesh.set_surface_override_material(surface,finishes[key])
