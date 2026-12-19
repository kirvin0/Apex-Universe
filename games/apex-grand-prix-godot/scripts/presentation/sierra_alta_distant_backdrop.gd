extends RefCounted
## Azimuth runs from +Z towards +X. Each contour is in metres above the
## circuit datum. The same geometry is seen from both sides of the hairpins.
const BLACKSTONE = preload("res://scripts/presentation/sierra_alta_blackstone.gd")
const MOUNTAIN_SHADER = preload("res://scripts/presentation/sierra_alta_distant_mountain.gdshader")
const LAKE_SHADER = preload("res://scripts/presentation/sierra_alta_reservoir.gdshader")
const CENTER := Vector2(-29., 0.)
# The original valley floor reaches -2.5 m beneath the far bank.
const WATER_LEVEL := -1.
const SHORE := 428.
const NAMES := ["LakeSpurs","Timberline","NearLandscape","FarLandscape"]
# Inner apron, crest and outer foot. The farthest vertex stays within the
# 2800 m race camera even from the far side of the course.
const RADII := [Vector3(SHORE,690,850), Vector3(712,984,1220),
	Vector3(980,1425,1670), Vector3(1430,2000,2190)]
# The eastern shore falls away on the climb. The northern basin opens at
# the high hairpin. A long western buttress frames the return straight.
const CONTOURS := [
	[78,44,15,12,42,110,53,24,-26,-39,-18,29,79,35,-19,-27,-24,-26,
		-34,18,57,38,77,119,63,38,27,-24,-35,-16,48,90,67,22,44,74],
	[85,54,112,185,158,87,72,109,160,91,36,64,136,172,78,36,62,47,
		39,74,114,221,194,163,105,142,77,35,48,103,116,146,193,142,63,99],
	[153,83,117,175,236,227,280,353,283,198,212,136,77,123,238,172,139,112,
		116,163,247,373,322,211,113,147,231,128,109,221,294,243,127,113,158,204],
	# Five-degree summit knots. Unequal ridge lengths instead of repeated cones.
	[318,284,229,205,172,215,299,331,356,331,419,505,581,529,486,443,396,372,
		314,291,248,281,423,566,681,613,574,499,357,296,235,215,304,472,618,581,
		542,459,396,415,469,385,333,268,274,311,287,245,208,226,274,301,407,460,
		499,449,353,372,440,607,722,564,502,468,376,317,273,228,267,373,423,381],
]


static func attach(parent: Node3D, _track, quality: String) -> Dictionary:
	var backdrop := Node3D.new()
	backdrop.name = "SierraAltaDistantBackdrop"
	parent.add_child(backdrop)
	var skyline := Node3D.new()
	skyline.name = "ScenicHorizon"
	backdrop.add_child(skyline)
	var detailed := quality in ["high","cinematic"]
	var steps := 648 if detailed else (504 if quality == "medium" else 360)
	var rows := 20 if detailed else (16 if quality == "medium" else 12)
	var trees := 0
	var material := ShaderMaterial.new()
	material.shader = MOUNTAIN_SHADER
	material.set_shader_parameter("rock_map",BLACKSTONE.texture("rock_face_03-c"))
	material.set_shader_parameter("grain",preload("res://assets/tracks/sierra-alta-stone-grain.png"))
	for level in NAMES.size():
		var relief := _range_mesh(level,steps,rows)
		var mountain := MeshInstance3D.new()
		mountain.name = NAMES[level]
		mountain.mesh = relief.mesh
		mountain.material_override = material
		mountain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var holder := backdrop if level < 2 else skyline
		holder.add_child(mountain)
		if level < 2:
			trees += _groves(backdrop,relief.vertices,steps,rows,level,quality)
	_add_reservoir(backdrop)
	return {"massifs":NAMES.size(),"forest":trees,"center":CENTER}


static func _height(level: int, turn: float) -> float:
	var knots: Array = CONTOURS[level]
	var x := fposmod(turn,1.)*knots.size()
	var k := floori(x)%knots.size()
	var t := x-floorf(x)
	if level < 2: t = smoothstep(0.,1.,t)
	return lerpf(knots[k],knots[(k+1)%knots.size()],t)


static func _range_mesh(level: int, steps: int, rows: int) -> Dictionary:
	var rock := FastNoiseLite.new()
	rock.seed = 1763 + level*389
	rock.frequency = .0046
	rock.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	rock.fractal_octaves = 4
	rock.fractal_gain = .49
	var folds := FastNoiseLite.new()
	folds.seed = 891 + level*173
	folds.frequency = .0038
	folds.fractal_octaves = 3
	var radii: Vector3 = RADII[level]
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var stride := rows+1
	points.resize(steps*stride)
	colors.resize(points.size())
	normals.resize(points.size())
	indices.resize(steps*rows*6)
	var crest := int(rows*.8)
	for i in steps:
		var turn := float(i)/steps
		var direction := Vector2(sin(turn*TAU),cos(turn*TAU))
		var summit := direction*radii.y
		var shift := folds.get_noise_2dv(summit)*radii.y*.086
		var bend := folds.get_noise_2dv(summit*.57+Vector2(163,420))*.085
		for j in stride:
			var front := j <= crest
			var t := float(j)/crest if front else float(rows-j)/(rows-crest)
			if level == 0 and front: t = maxf(0.,float(j-2)/(crest-2))
			var r := lerpf(radii.x if front else radii.z,radii.y+shift,t)
			if level == 0 and j < 2: r = SHORE - (2-j)*43.
			var p := direction*r
			var spur := folds.get_noise_2dv(p)
			var q := turn + (1.-t)*(bend+.017*spur)
			var altitude := _height(level,q)
			# Anisotropic ridged noise carves branching gullies down the fall
			# line. All samples use world coordinates so the seam is welded.
			var ridge := rock.get_noise_2dv(direction*(radii.y*.83+r*.17)+Vector2(spur*46.,r*.31))
			var scale: float = [21.,30.,44.,63.][level]
			var rise := pow(t,1.08+level*.115) if level>0 else smoothstep(0.,1.,t)
			var y := lerpf(-42.,altitude,rise)
			if level == 0 and front:
				# Keep the inside edge of the water under a continuous bank.
				# Low saddles flood, while the spurs reach right across the basin.
				var bank := 9. + spur*8.
				var inlet := clampf(altitude*.65 + 43.*spur - 9.,-39.,24.)
				y = lerpf(lerpf(bank,inlet,smoothstep(0.,.39,t)),altitude,rise)
				if j < 2: y = lerpf(-41.,bank,float(j)*.68)
			elif level == 0:
				y = lerpf(17.+spur*13.,altitude,rise)
			y += scale*(ridge*.82 + spur*.55 - .12)*smoothstep(0.,.61,t)
			var a := i*stride+j
			points[a] = Vector3(p.x+CENTER.x,y,p.y+CENTER.y)
			colors[a] = Color(level/3.,clampf(.5+ridge*.54,0.,1.),clampf(.5+spur*.55,0.,1.))
			if j == rows: continue
			var b := ((i+1)%steps)*stride+j
			var offset := (i*rows+j)*6
			indices[offset] = a
			indices[offset+1] = b
			indices[offset+2] = a+1
			indices[offset+3] = a+1
			indices[offset+4] = b
			indices[offset+5] = b+1
	for i in steps:
		for j in stride:
			var k := i*stride+j
			var across := points[((i+1)%steps)*stride+j]-points[((i+steps-1)%steps)*stride+j]
			var radial := points[k if j == crest else mini(k+1,i*stride+rows)]-points[maxi(k-1,i*stride)]
			normals[k] = radial.cross(across).normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return {"mesh":mesh,"vertices":points}


static func _groves(parent: Node3D, points: PackedVector3Array, steps: int, rows: int, level: int, quality: String) -> int:
	var models := BLACKSTONE.models()
	if models.is_empty(): return 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 48193 + level*697
	var forest := FastNoiseLite.new()
	forest.frequency = .012
	var attempts := 12200 if quality in ["high","cinematic"] else (6600 if quality=="medium" else 3400)
	var patches := {}
	var stride := rows+1
	for n in attempts:
		var i := rng.randi_range(0,steps-1)
		var j := rng.randi_range(1,int(rows*.8)-1)
		var a := i*stride+j
		var b := ((i+1)%steps)*stride+j
		var u := rng.randf()
		var v := rng.randf()
		# Interpolate on the drawn triangle, including at the last sector.
		var p := points[a]+(points[b]-points[a])*u+(points[a+1]-points[a])*v
		if u+v>1.:
			p = points[b+1]+(points[a+1]-points[b+1])*(1.-u)+(points[b]-points[b+1])*(1.-v)
		if p.y<WATER_LEVEL+2. or p.y>149. or (level==0 and j<2): continue
		var patch := forest.get_noise_2d(p.x,p.z)
		if patch < -.21 + smoothstep(80.,160.,p.y)*.65: continue
		# Two local species per stand keep the draw count bounded.
		var cell := Vector2i(floori(p.x/300.),floori(p.z/300.))
		var species := (absi(cell.x*7+cell.y*3+level)+rng.randi_range(0,1))%4
		var key := Vector3i(cell.x,cell.y,species)
		if not patches.has(key): patches[key] = []
		var size := rng.randf_range(.62,1.14) * (1.-.33*smoothstep(73.,145.,p.y))
		var basis := Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3(1.22,1.,1.22)*size)
		patches[key].append(Transform3D(basis,p-Vector3.UP*.62))
	var total := 0
	for key: Vector3i in patches:
		var poses: Array = patches[key]
		var center := Vector3.ZERO
		for pose: Transform3D in poses: center += pose.origin
		center /= poses.size()
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = models["Skyline%d" % key.z]
		multi.instance_count = poses.size()
		for i in multi.instance_count:
			var pose: Transform3D = poses[i]
			pose.origin -= center
			multi.set_instance_transform(i,pose)
		var batch := MultiMeshInstance3D.new()
		batch.name = "DistantForest_%d_%d_%d_%d" % [level,key.x,key.y,key.z]
		batch.position = center
		batch.multimesh = multi
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(batch)
		total += multi.instance_count
	return total


static func _add_reservoir(parent: Node3D) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(2200.,2200.)
	var water := ShaderMaterial.new()
	water.shader = LAKE_SHADER
	water.set_shader_parameter("inner_radius",SHORE)
	water.set_shader_parameter("grain",preload("res://assets/tracks/sierra-alta-stone-grain.png"))
	var node := MeshInstance3D.new()
	node.name = "EmbalseAlta"
	node.position = Vector3(CENTER.x,WATER_LEVEL,CENTER.y)
	node.mesh = plane
	node.material_override = water
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
