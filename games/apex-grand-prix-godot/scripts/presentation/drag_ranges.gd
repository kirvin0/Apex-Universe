extends RefCounted
## Eroded foothills, a sandstone escarpment and a distant divide. Ellipses
## keep the runway and the approach clear even on the lowest mesh tier.
const Scans = preload("res://scripts/roam/materials.gd")
const BASE_RADIUS := [175.,455.,865.]
const SPAN := [313.,513.,738.]
const PEAK := [52.,143.,261.]
const OFFSET := [224.,188.,172.]

static func build(stage: Node3D, mid: bool, detailed: bool) -> void:
	var shape := FastNoiseLite.new()
	shape.seed = 6453
	shape.frequency = .0028
	shape.fractal_octaves = 4
	shape.fractal_gain = .41
	var ribs := FastNoiseLite.new()
	ribs.seed = 2504
	ribs.frequency = .0105
	ribs.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ribs.fractal_octaves = 4
	ribs.fractal_gain = .53
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 832 if detailed else 608 if mid else 416
	var rings := 27 if detailed else 21 if mid else 15
	for k in 3:
		_belt(tool,shape,ribs,k,steps,rings)
	tool.generate_normals()
	var terrain := MeshInstance3D.new()
	terrain.name = "SandstoneRange"
	terrain.mesh = tool.commit()
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/presentation/drag_sandstone.gdshader")
	var size := 1024 if mid else 512
	# Reuse two native BC1 rock scans, no extra render targets or terrain sim.
	mat.set_shader_parameter("cliff",ImageTexture.create_from_image(Scans.layer("namaqualand_cliff_02-c",size,false)))
	mat.set_shader_parameter("scree",ImageTexture.create_from_image(Scans.layer("mountainside-c",size,false)))
	terrain.material_override = mat
	stage.add_child(terrain)

static func _belt(tool: SurfaceTool, shape: FastNoiseLite, ribs: FastNoiseLite, k: int, steps: int, rings: int) -> void:
	var offset := k*steps*rings
	var span: float = SPAN[k]
	var height: float = PEAK[k]
	for i in steps:
		var a := i*TAU/steps
		var axis := Vector2(cos(a),sin(a))
		var field := axis*(float(BASE_RADIUS[k])+span*.66)+Vector2(350.*k,-423.*k)
		var massif := shape.get_noise_2dv(field*.79)
		var fold := ribs.get_noise_2dv(field*.41)
		var flank := shape.get_noise_2dv(field*.32)
		var opening := smoothstep(.025,.43,absf(axis.y+.071-.069*k))
		var valley := lerpf(.23+.102*k,1.,opening)
		var relief := clampf(.92+massif*.55+fold*.116+flank*.48,.21,1.54)
		var ridge := .637+flank*.12+massif*.11
		var amplitude := height*valley*relief
		var previous := 0.
		for j in rings:
			var u := float(j)/(rings-1)
			var v := u/ridge
			var edge := smoothstep(0.,.32,u)*(1.-smoothstep(.77,1.,u))
			var rib := ribs.get_noise_2dv(field+axis*(u-.64)*span*.35)
			var eroded := ribs.get_noise_2dv(field*2.7+axis*span*u*1.25)
			var warp := (.13*massif+.057*rib+.014*eroded)*edge
			var radial := float(BASE_RADIUS[k])+span*(u+warp)
			radial = maxf(radial,previous+span*.23/rings)
			previous = radial
			var x := 244.+axis.x*(radial+float(OFFSET[k]))
			var z := axis.y*radial
			# Sloping fans of scree below the exposed rock. A warped break
			# in slope makes the strata intermittent rather than a staircase.
			var cliff := smoothstep(.63,.98,v+rib*.085)
			var rise := .74*v+.26*cliff
			if v>1.: rise = 1.-(v-1.)*1.19
			var h := amplitude*maxf(0.,rise)*(1.-smoothstep(.78,1.,u))
			var gully := (rib*.126+eroded*.05)*edge/(1.+.5*k)
			h += height*gully*(.34+.66*valley)
			h -= 24.*(1.-edge)
			var shade := clampf(.63+.61*rib+.24*eroded+.17*fold,.17,1.)
			tool.set_color(Color(shade,clampf(cliff+gully,0.,1.),float(k)*.5,1.))
			tool.add_vertex(Vector3(x,h,z))
			if j<rings-1:
				var p := offset+i*rings+j
				var next := offset+((i+1)%steps)*rings+j
				for index in [p,p+1,next,next,p+1,next+1]:
					tool.add_index(index)
