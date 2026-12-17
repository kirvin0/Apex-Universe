extends RefCounted
## One two-metre piece of meadow, instanced in short cells on each bank.
## Local X runs from the outer edge of the painted kerb to the barrier.
const SHADER := preload("res://scripts/presentation/apex_park_sward.gdshader")

static func mesh(quality: String, cluster := false) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 78331
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("end_distance", 31.0 if quality == "medium" else 46.0)
	tool.set_material(material)
	for tuft in (5 if cluster else 50 if quality == "medium" else 116):
		var x := rng.randf_range(-1.54,1.54)
		var z := rng.randf_range(-1.0,1.0)
		if cluster:
			x *= .12
			z *= .22
		var length := rng.randf_range(.103,.198) * smoothstep(-1.8,-.86,x)
		var tint := rng.randf_range(.61,1.02)
		for blade in 6:
			var root := Vector3(x+rng.randf_range(-.082,.082),-.036,z+rng.randf_range(-.105,.105))
			var angle := rng.randf_range(0.0,TAU)
			var spread := Vector3(cos(angle),0,sin(angle))
			var width := spread*rng.randf_range(.009,.019)
			var tip := root + Vector3.UP*(.033+length*rng.randf_range(.68,1.26))
			tip += Vector3(-spread.z,0,spread.x)*length*.44
			var straw := rng.randf() < .09
			var color := Color(.54,.57,.17) if straw else Color(.24,.38,.082)
			for p: Vector3 in [root-width,root+width,tip]:
				tool.set_color(color * (tint if p==tip else tint*.43))
				tool.set_normal(Vector3.UP)
				tool.add_vertex(p)
	return tool.commit()
