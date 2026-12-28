extends SceneTree
## Exercise the same static grid as play, recovery and fast travel.
const World := preload("res://scripts/roam/blackstone.gd")
const Premises := preload("res://scripts/roam/premises.gd")
var fails := 0
var checks := 0

func verify(ok: bool, why: String):
	checks += 1
	if not ok:
		fails += 1
		push_error(why)

func check_signs(panels: Array):
	var lettering := preload("res://scripts/roam/facade_type.gd").new()
	verify(panels.size() >= 289, "Missing exterior signs")
	for spec in panels:
		var sign := lettering.make(spec)
		var panel: Vector2 = spec[3]
		var face: Font = sign.font
		var span := face.get_string_size(sign.text, HORIZONTAL_ALIGNMENT_LEFT, -1, sign.font_size).x * sign.pixel_size
		var covered := true
		for i in sign.text.length():
			covered = covered and face.has_char(sign.text.unicode_at(i))
		verify(covered and sign.text == spec[2], "Missing sign glyphs for " + sign.text)
		verify(span > 0. and span <= panel.x * .9 and sign.pixel_size * sign.font_size * .69 <= panel.y * .6,
				"Lettering outside fascia " + sign.text)
		verify(sign.position == spec[0] and is_equal_approx(cos(sign.rotation.y - spec[1]), 1.0)
				and not sign.double_sided and sign.outline_size == 0, "Sign mounting or style " + sign.text)
		sign.free()

func check_drainage(world):
	var plan:Dictionary=world.yards.courts.plan
	var discharge:=0
	for batch in plan.cells:
		if int(batch.kind)==8:
			discharge+=1
			verify(batch.tag=="sump","Discharge must stay at the sump")
	verify(discharge==1,"Missing or duplicated discharge")
	# The contact hull stops just short of the five teeth on the Digger
	# asset. Check the visible tips too, against the inside of the guard.
	var inside:=-INF
	for wall in plan.hard:
		if absf(wall[0]+1377.84)<.2 and absf(wall[2]-1192.186)<.2:
			inside=wall[2]-.5*wall[5]
	var nearby:=0
	for rig in world.yards.props["Digger"]:
		var pivot:=Vector2(rig[0],rig[2])
		if pivot.distance_to(Vector2(-1376,1189))>12.:continue
		nearby+=1
		var gap:=INF
		for j in 5:
			for x in [-.125,.125]:
				var tooth:=pivot+Vector2(j*.43-.44+x,6.16-.55).rotated(rig[3])
				gap=minf(gap,inside-tooth.y)
		print("SUMP tooth to guard ",gap," m")
		verify(gap>.14,"Bucket overlaps the sump rail")
	verify(nearby==1,"Keep one excavator at the cutoff")

func check_repeaters(world):
	const Lens=preload("res://scripts/roam/lens.gd")
	var plan:Dictionary=world.yards.courts.plan
	var line:Array=plan.stops.scale
	var origin:=Vector2(line[0],line[1])
	var directions:={}
	var sounders:=0
	var face:=preload("res://assets/fonts/GolosText.ttf")
	for item in plan.works:
		var point:=Vector2(item[1],item[3])
		if item[0]=="weigh_bell":
			sounders+=1
			verify(point.distance_to(origin)<9.,"Confirmation tone outside the weighbridge")
		if item[0]!="repeat":continue
		var offset:=(point-origin).rotated(-line[4])
		var distance:=absf(offset.y)
		var heading:=Vector2(0,1).rotated(item[4])
		directions[signf(offset.y)]=true
		verify(heading.dot(point.direction_to(origin))>.996,"Readout faces away from the deck")
		# The receiver has to be legible beyond the A-pillar but under the
		# mirror in the low coupes. Check both edges of the six-digit field,
		# including +/- 0.5 m of lateral and 3.1 m of longitudinal offset.
		var panel:Array=item
		var size:=float(panel[5]) if panel.size()>5 else .005
		var width:=face.get_string_size("ЗАНЯТО",HORIZONTAL_ALIGNMENT_LEFT,-1,75).x*size
		var worst:=maxf(.1,distance-3.1)
		var reach:=absf(offset.x)+.5+.5*width
		verify(reach/worst<.25 and (item[2]-line[5]-.88+.28)/worst<.106,"A-pillar or mirror can hide mass")
		verify(width<2.96 and width/(distance+3.1)>.081,"Readout too small or beyond the housing")
		# A chase camera lifting under an overhang starts from the actual
		# lens position. It cannot skip the first metre like a car pivot.
		var eye:=Vector3(point.x,item[2]-1.18,point.y)-Vector3(heading.x,0,heading.y)*.244
		var up:=Vector3.UP*1.41
		var lift:=Lens._cut(world,eye,eye+up,line[5],false,.48,true)
		verify(lift>.07 and lift<.112,"Lens crossed the suspended weighbridge head")
		verify(not Lens._blocked(world,eye+up*lift,line[5],false,.48),"Lens inside the housing")
		eye+=Vector3(heading.x,0,heading.y)*2.
		verify(is_equal_approx(Lens._cut(world,eye,eye+up,line[5],false,.48,true),1.),"Camera stuck outside the overhang")
	verify(directions.size()==2,"Each end of the scale needs a facing display")
	verify(sounders==1,"Missing or doubled weighbridge sounder")

func _initialize():
	var world := World.new()
	if not world.open(false):
		quit(1)
		return
	check_signs(world.yards.labels)
	check_drainage(world)
	check_repeaters(world)
	var registry = world.yards.premises
	var template: PackedScene = load("res://assets/blackstone/precinct.glb")
	if not template:
		quit(1)
		return
	var modules := template.instantiate()
	var used := {}
	for mesh: MeshInstance3D in modules.find_children("*", "MeshInstance3D"):
		used[String(mesh.name)] = mesh.mesh.get_aabb().size
		verify(mesh.mesh.get_surface_count() == 1, "Unbatched mesh " + str(mesh.name))
	modules.free()
	for label: String in registry.lots:
		verify(used.has(label), "Missing exported building mesh " + label)
	var mask := preload("res://scripts/roam/verge.gd").apron_mask(registry.clearings)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Premises.FILE))
	var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Premises.ORIGINAL))
	# Vacated plots must not leave the old cafe walls in the collision grid.
	for pt in [Vector2(84.56, 689.566), Vector2(-341.341, 604.189), Vector2(-978.746, 340.736),
			Vector2(-872.387, 703.175), Vector2(35.729, 477.195), Vector2(-477.983, -42.7),
			Vector2(-903.365, 455.828), Vector2(-601.588, 399.852)]:
		verify(world.obstacles.available(pt, world.field_height(pt), 1.65), "Retired cafe wall at " + str(pt))
	verify(not data.models.has("Cafe") and not used.has("BlockCafe"), "Obsolete storefront")
	verify(registry.equipment.size() == data.equipment.size(), "Missing or duplicate roadside kit")
	var fixtures := {}
	for item: Dictionary in data.equipment:
		var id: String = item.id
		var point := Vector2(item.x, item.z)
		var heading := Vector2(-sin(item.yaw), cos(item.yaw))
		var dims: Array = data.features[item.type]
		var ahead: Vector2 = point + heading * (dims[1] * .5 + 2.0)
		var shape: Vector3 = used.get("Block" + item.type, Vector3.ZERO)
		verify(registry.equipment.has(id) and not registry.by_id.has(id), "Equipment address " + id)
		verify(registry.lots.has("Trim" + item.type), "Missing detail batch " + id)
		verify(absf(shape.x - dims[0]) < .3 and absf(shape.z - dims[1]) < .3, "Plinth footprint " + id)
		verify(not world.obstacles.available(point, item.y, .15), "Missing equipment contact " + id)
		verify(world.obstacles.available(ahead, world.field_height(ahead), 1.1), "Obstructed verge " + id)
		fixtures[item.type] = true
	verify(fixtures.size() == data.features.size(), "Unused equipment type")
	var industrial := 0
	var prior := 0
	var zones := {}
	var types := {}
	for kind in data.retrofit:
		prior += original[kind].size()
		verify(registry.lots["TrimOld" + kind].size() == original[kind].size(), "Missing service kits " + kind)
	for s in data.sites:
		var id: String = s.id
		verify(registry.by_id.has(id), "Missing address " + id)
		if not registry.by_id.has(id):
			continue
		var record: Dictionary = registry.by_id[id]
		var normal: Vector3 = record.outward
		var entry: Vector3 = record.door
		var width: float = data.models[s.type][0]
		var route: PackedVector2Array = world.routes[s.street].path
		var face := Vector2(entry.x, entry.z)
		var heading := Vector2(normal.x, normal.z)
		var texel := Vector2i((face + heading * 1.5) * .5 + Vector2.ONE * 1024.)
		verify(mask.get_pixelv(texel).r > .5, "Brush at door " + id)
		var nearest := INF
		var toward := Vector2.ZERO
		for i in range(1, route.size()):
			var q := Geometry2D.get_closest_point_to_segment(face, route[i-1], route[i])
			if q.distance_squared_to(face) < nearest:
				nearest = q.distance_squared_to(face)
				toward = q - face
		var mid := Vector2i((face + toward * .5) * .5 + Vector2.ONE * 1024.)
		verify(mask.get_pixelv(mid).r > .5, "Brush on driveway " + id)
		verify(toward.normalized().dot(heading) > .72, "Back to road " + id)
		verify(not world.obstacles.available(face - heading, entry.y, .25), "No wall " + id)
		var clear := true
		for step in range(4, ceili(sqrt(nearest))):
			var a := face + heading * step
			if not world.obstacles.available(a, world.field_height(a), 1.65):
				clear = false
				break
		verify(clear, "Obstructed access " + id)
		verify(width > 8. and record.title == s.title, "Incorrect tenant " + id)
		for label in ["Block", "Trim"]:
			verify(registry.lots.has(label + s.type), "Missing mesh group " + id)
		if id.begins_with("pit-"):
			verify(s.type not in ["Ranger", "Cottage", "Inn"], "Misplaced quarry site " + id)
		if id.begins_with("port-"):
			verify(s.type not in ["Chalet", "Cottage", "Inn", "Ranger"], "Misplaced port site " + id)
			industrial += 1
		zones[id.get_slice("-", 0)] = true
		types[s.type] = true
	verify(types.size() == data.models.size(), "Unused building type")
	verify(industrial >= 110 and zones.size() >= 9, "District coverage")
	for record in registry.by_id.values():
		var bay: Vector3 = record.approach
		verify(registry.nearest(bay, 1.).get("id") == record.id, "Ambiguous entrance " + record.id)
		verify(world.obstacles.available(Vector2(bay.x, bay.z), bay.y, 2.1), "No stopping space " + record.id)
	verify(registry.nearest(Vector3(0,2000,0)).is_empty(), "Spurious proximity")
	verify(registry.by_id.size() == prior + data.sites.size(), "Unaddressed units")
	print("Valley buildings ", registry.by_id.size(), " / ", data.sites.size(), " new, ", prior, " existing, ", industrial, " industrial, ", zones.size(), " districts")
	print("VALLEY PREMISES ", checks, " checks, ", fails, " failures")
	quit(1 if fails else 0)
