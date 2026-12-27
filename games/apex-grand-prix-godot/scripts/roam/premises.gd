extends RefCounted
## Stable, world-space addresses for future activities. Visual instances,
## collision shapes and activity markers all derive from the same placement.
## No activity, UI marker or reward is created by registering an address.
const FILE := "res://data/blackstone_premises.json"
const ORIGINAL := "res://data/blackstone_sites.json"
const ORIGINAL_NAMES := {
	"ColdStore": "Холодильный склад", "BlueHall": "Проездной склад", "JetBay": "Ангар",
	"Northlight": "Северный цех", "Dispatch": "Диспетчерская", "Strip": "Авиабаза",
	"Transfer": "Перевалочный цех", "Shack": "Домик", "Club": "Клуб",
	"Tower": "Вышка", "Skeleton": "Стройплощадка", "Charge": "АЗС · Центральная"
}
const CARGO := {
	"Drums": Vector2(2.42, 1.81), "Pallet": Vector2(2.85, 2.43),
	"Forklift": Vector2(1.76, 4.98), "Marshal": Vector2(2.46, 5.26),
	"Bundle": Vector2(1.52, 1.52),
}
const INDUSTRY := ["Transit", "Millhouse", "Crush", "Turbine", "Machine", "Depot", "Aero", "Stores"]
const PARKING := ["DispatchLab", "Office", "Weigh", "Inn", "Clubhouse"]
var lots: Dictionary = {}
var by_id: Dictionary = {}
var _blocks: Dictionary = {}
var clearings: Array[Dictionary] = []
var equipment: Dictionary = {}
var authored: Dictionary = {}
var _retrofit: Dictionary

func _register(id: String, kind: String, title: String, street: String, door: Vector3,
		normal: Vector3, bay: Vector3, existing: bool):
	assert(not by_id.has(id))
	by_id[id] = {"id": id, "type": kind, "title": title, "street": street,
		"door": door, "outward": normal, "approach": bay, "existing": existing}
	var cell := Vector2i(floori(bay.x / 48.), floori(bay.z / 48.))
	if not _blocks.has(cell):
		_blocks[cell] = []
	_blocks[cell].append(id)

func nearest(point: Vector3, radius := 6.) -> Dictionary:
	var cell := Vector2i(floori(point.x / 48.), floori(point.z / 48.))
	var span := ceili(radius / 48.)
	var distance := radius * radius
	var found := {}
	for z in range(-span, span + 1):
		for x in range(-span, span + 1):
			for id in _blocks.get(cell + Vector2i(x, z), []):
				var bay: Vector3 = by_id[id].approach
				var d := point.distance_squared_to(bay)
				if d <= distance:
					distance = d
					found = by_id[id]
	return found

func _record(key: String, v: Array):
	if not lots.has(key):
		lots[key] = []
	lots[key].append(v)

func _furnish(yard, kind: String, front: Vector3, axis: Basis, width: float, yaw: float, variant: int):
	# Mount equipment to the sides. The central 6.4 m approach stays clear.
	var items: Array = []
	if kind in INDUSTRY:
		items = [["Pallet"], ["Drums", "Pallet"], ["Bundle"], ["Forklift"],
			["Forklift", "Pallet"], ["Pallet", "Drums"], ["Bundle", "Pallet"], ["Drums"]][variant]
	elif kind == "Tyre":
		items = ["Bundle"]
	elif kind in PARKING and variant % 4 == 1:
		items = ["Marshal"]
	elif kind == "Chalet" or kind == "Ranger":
		var cradle := front + axis.x * (width * .37) + axis.z * .64
		yard.barrier(cradle + Vector3.UP * .32, 1.98, 1.33, 1.22, -yaw)
	for i in items.size():
		var cargo: String = items[i]
		var size: Vector2 = CARGO[cargo]
		var side := 1. if (variant + i) % 2 == 0 else -1.
		var edge := maxf(width * .36, 3.45 + size.x * .5)
		var p := front + axis.x * side * edge + axis.z * (1.19 + size.y * .5)
		yard.asset(cargo, p.x, p.z, yaw + (PI if variant % 3 == 2 else 0.))

func _assemble(unit: Dictionary, dims: Array, axis: Basis, p: Vector3, apron: float):
	# A verge prop has a solid plinth, not a parking space or an activity marker.
	var record := [unit.x, unit.y, unit.z, unit.yaw, .55 + unit.variant * .118]
	_record("Block" + unit.type, record)
	_record("Trim" + unit.type, record)
	var centre := p + axis.z * apron * .5
	clearings.append({"at": Vector2(centre.x, centre.z), "yaw": -unit.yaw,
		"extent": Vector2(dims[0] * .5 + 1.4, dims[1] * .5 + 1.7 + apron * .5)})

func _driveway(s: Dictionary, front: Vector3, road: PackedVector2Array, width: float):
	# A mown access follows the actual frontage-to-road vector, including
	# corners. The airfield crew needs the full span of all four exits.
	var face := Vector2(front.x, front.z)
	var delta := Vector2.ZERO
	for i in range(1, road.size()):
		var d := Geometry2D.get_closest_point_to_segment(face, road[i - 1], road[i]) - face
		if i == 1 or d.length_squared() < delta.length_squared():
			delta = d
	var radius := 3.8
	if s.type == "AirRescue":
		radius = width * .5 + .8
	elif s.type in ["Saw", "Winter", "TyreLab", "Quarry", "Plant", "Patrol", "Launch", "Rescue"]:
		radius = width * .5
	elif s.type in ["Watch", "Hide", "Ranger", "Chalet", "WaterLab"]:
		radius = 2.45
	if delta.length_squared() > 36.:
		clearings.append({"at": face + delta * .5, "yaw": Vector2.DOWN.angle() - delta.angle(),
			"extent": Vector2(radius, delta.length() * .5)})

func install(yard):
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	_retrofit = plan.retrofit
	# Keep the functional colours of rescue services, control huts and signs.
	for kind: String in plan.fascia + plan.features.keys():
		authored["Block" + kind] = true
		authored["Trim" + kind] = true
	for s: Dictionary in plan.sites:
		var shape: Array = plan.models[s.type]
		var axis := Basis(Vector3.UP, -s.yaw)
		var p := Vector3(s.x, s.y, s.z)
		var front: Vector3 = p + axis.z * (shape[1] * .5)
		var bay := front + axis.z * 4.4
		bay.y = yard.height(bay.x, bay.z)
		_register(s.id, s.type, s.title, s.street, front, axis.z, bay, false)
		_assemble(s, shape, axis, p, 5.2)
		_driveway(s, front, yard.heights.routes[s.street].path, shape[0])
		var high: float = shape[2]
		yard.barrier(p + Vector3.UP * ((high - 1.6) * .5), shape[0] + .42,
			high + 1.6, shape[1] + .58, -s.yaw)
		var house: bool = s.type in ["Ranger", "Chalet"]
		var flush: bool = s.type in plan.fascia
		var forward := 1.449 if flush else (.405 if house else 2.485)
		var sign := front + axis.z * forward + Vector3.UP * (3.57 if flush else 3.56)
		var scale := minf(.0105, minf(shape[0] * .55, 7.8) / (s.title.length() * 66.))
		yard.labels.append([sign, -s.yaw, s.title, scale])
		_furnish(yard, s.type, front, axis, shape[0], s.yaw, int(s.variant))
	for s: Dictionary in plan.equipment:
		var shape: Array = plan.features[s.type]
		var p := Vector3(s.x, s.y, s.z)
		var axis := Basis(Vector3.UP, -s.yaw)
		_assemble(s, shape, axis, p, 0.)
		equipment[s.id] = s
		yard.barrier(p + Vector3.UP * ((shape[2] - .67) * .5), shape[0],
			shape[2] + .67, shape[1], -s.yaw)
	var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ORIGINAL))
	for kind: String in plan.retrofit:
		for v: Array in original[kind]:
			_record("TrimOld" + kind, v)

func index_original(world):
	# Old GLB bays can open on either end. Pick an unobstructed apron only
	# after all old and new roadside barriers have been added to the grid.
	for kind: String in _retrofit:
		var sizes: Array = _retrofit[kind]
		for v: Array in lots["TrimOld" + kind]:
			var p := Vector3(v[0], v[1], v[2])
			var axis := Basis(Vector3.UP, -v[3])
			var xs := [0.]
			if kind == "Skeleton":
				xs = [-4.5, 4.5, 13.5, -13.5]
			if kind == "Shack":
				xs = [0., -2.6, 2.6, -4.5, 4.5]
			if kind in ["Northlight", "ColdStore", "Strip"]:
				xs = [-sizes[0] * .25, sizes[0] * .25]
			elif kind == "Club":
				xs = [-5., 5., -15., 15.]
			var id := "yard-%s-%d-%d" % [kind.to_lower(), roundi(p.x), roundi(p.z)]
			for side in [1., -1.]:
				var normal: Vector3 = axis.z * side
				for x in xs:
					var door: Vector3 = p + normal * (sizes[1] * .5)
					var bay: Vector3 = door + normal * 4.4 + axis.x * x
					if kind != "Shack":
						door += axis.x * x
					bay.y = world.field_height(Vector2(bay.x, bay.z))
					if not world.obstacles.available(Vector2(bay.x, bay.z), bay.y, 2.1):
						continue
					_register(id, kind, ORIGINAL_NAMES[kind], "", door, normal, bay, true)
					break
				if by_id.has(id):
					break
