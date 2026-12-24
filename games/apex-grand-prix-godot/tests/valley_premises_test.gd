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

func _initialize():
	var world := World.new()
	if not world.open(false):
		quit(1)
		return
	var registry = world.yards.premises
	var template: PackedScene = load("res://assets/blackstone/precinct.glb")
	if not template:
		quit(1)
		return
	var modules := template.instantiate()
	var used := {}
	for mesh: MeshInstance3D in modules.find_children("*", "MeshInstance3D"):
		used[String(mesh.name)] = true
		verify(mesh.mesh.get_surface_count() == 1, "Unbatched mesh " + str(mesh.name))
	modules.free()
	for label: String in registry.lots:
		verify(used.has(label), "Missing exported building mesh " + label)
	var mask := preload("res://scripts/roam/verge.gd").apron_mask(registry.clearings)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Premises.FILE))
	var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Premises.ORIGINAL))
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
		if id.begins_with("port-"):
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
