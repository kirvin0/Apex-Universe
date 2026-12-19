extends RefCounted

const ALPINE = preload("res://scripts/presentation/sierra_alta_alpine_remaster.gd")
const VERGE = preload("res://scripts/presentation/sierra_alta_verge.gdshader")
const BLADES = preload("res://scripts/presentation/sierra_alta_blades.gdshader")
const GROUP_LENGTH := 40
const BASE_Y := -.026 # Imported shoulder height relative to the track samples.


static func attach(venue: Node3D, track, quality: String) -> Mesh:
	var material := ShaderMaterial.new()
	material.shader = VERGE
	material.set_shader_parameter("turf",ALPINE.BLACKSTONE.texture("grass_ground-c"))
	var detailed := quality in ["high","cinematic"]
	material.set_shader_parameter("fine_grain",detailed)
	for id in ["Mesh_006","Mesh_007"]:
		var bank := venue.get_parent().find_child(id,true,false) as MeshInstance3D
		if bank and bank.mesh:
			bank.set_surface_override_material(0,material)
	var blades := ShaderMaterial.new()
	blades.shader = BLADES
	blades.set_shader_parameter("fade_end",48. if detailed else (35. if quality=="medium" else 23.))
	if quality != "low":
		_sow(venue,track,_patch(blades,5 if detailed else 4,1.),detailed)
	# More compact tufts are also used on Low, at the authored clump positions.
	return _patch(blades,3,.54)


static func _patch(material: Material, rows: int, width: float) -> Mesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 19823 + rows
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(material)
	tool.set_normal(Vector3.UP)
	for i in rows*rows:
		var cell := Vector2(i%rows,floori(float(i)/rows))
		var jitter := Vector2(rng.randf(),rng.randf())
		var root := ((cell+jitter)/rows-Vector2(.5,.5))*width
		var height := rng.randf_range(.078,.158)
		for blade in 4:
			var angle := TAU*(blade+rng.randf())/4.
			var axis := Vector3(cos(angle),0.,sin(angle))
			var base := Vector3(root.x,-.032,root.y)+axis*rng.randf_range(.012,.056)
			var spread := axis.cross(Vector3.UP)*rng.randf_range(.012,.024)
			var tip := base + axis*rng.randf_range(.03,.105) + Vector3.UP*height*rng.randf_range(.81,1.31)
			var shade := rng.randf()
			tool.set_color(Color(shade,0.,0.))
			tool.add_vertex(base-spread)
			tool.add_vertex(base+spread)
			tool.set_color(Color(shade,1.,0.))
			tool.add_vertex(tip)
	return tool.commit()


static func _sow(venue: Node3D, track, mesh: Mesh, detailed: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 922156
	var length := roundi(track.length)
	var lanes := 5 if detailed else 3
	var first: float = track.half_width + track.kerb_width + .38
	var step: float = (track.apron-.28-first)/lanes
	for start in range(0,length,GROUP_LENGTH):
		var poses := []
		for metre in range(start,mini(start+GROUP_LENGTH,length)):
			# Interpolate both sides of each 2 m span just like the imported
			# banks. The inner and outer arcs have different gradients.
			var station := metre - metre%2
			var a: Dictionary = track.at(station)
			var b: Dictionary = track.at(mini(length,station+2))
			var right_a := Vector3(a.rx,0.,a.rz)
			var right_b := Vector3(b.rx,0.,b.rz)
			var start_p := Vector3(a.x,a.y+BASE_Y,a.z)
			var delta := Vector3(b.x-a.x,b.y-a.y,b.z-a.z)
			var span := mini(2,length-station)
			for side: float in [-1.,1.]:
				for lane in lanes:
					var d := first+step*(lane+rng.randf_range(.31,.69))
					var along := (metre-station+rng.randf_range(.21,.79))/span
					var across := right_a.lerp(right_b,along)
					var tangent := (delta+(right_b-right_a)*(side*d))/span
					var origin := start_p+delta*along+across*(side*d)
					var height := lerpf(.44,1.42,smoothstep(7.,12.,d))*rng.randf_range(.76,1.25)
					var basis := Basis(-across,Vector3.UP,tangent)
					basis = basis.scaled_local(Vector3(step,height,1.14))
					if rng.randf() < .5: basis = basis.scaled_local(Vector3(-1.,1.,-1.))
					poses.append(Transform3D(basis,origin))
		ALPINE._instances(venue,"VergeBlades_%04d" % start,mesh,poses,0.,82. if detailed else 68.,"groundcover")
