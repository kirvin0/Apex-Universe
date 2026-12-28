extends RefCounted
## Permanent X/Z footprints. Loaded by the simulation even on a headless
## server. Changing the viewing distance never changes a support or gate.
const FILE := "res://data/blackstone_courts.json"
const BLOCKS := "res://assets/blackstone/courts.bsv"
var plan: Dictionary = {}
var stops: Dictionary = {}
var roofs: Dictionary = {}

func install(yard) -> bool:
	plan = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if plan.get("revision") != 2:
		return false
	stops = plan.stops
	for row in plan.hard:
		yard.barrier(Vector3(row[0], row[1], row[2]), row[3], row[4], row[5], -row[6])
	for row in plan.clear:
		yard.premises.clearings.append({"at":Vector2(row[0], row[1]),
			"extent":Vector2(row[2], row[3]) * .5, "yaw":-row[4]})
	for row in plan.pave:
		_foundation(yard, row)
	for row in plan.acoustic:
		var centre := Vector2(row[0], row[1])
		var extents := Vector2(row[2], row[3]) * .5
		var cell := Vector2i((centre / 48.).floor())
		var r := ceili((extents.length() + 6.) / 48.)
		for i in range(-r, r+1):
			for j in range(-r, r+1):
				var bin_id := cell + Vector2i(i,j)
				if not roofs.has(bin_id):
					roofs[bin_id] = []
				roofs[bin_id].append(row)
	return true

static func _foundation(yard, row: Array):
	var centre := Vector2(row[0], row[1])
	var half := Vector2(row[2], row[3]) * .5
	var crosswise := Vector2.from_angle(row[4])
	var inward := -crosswise.orthogonal()
	var lip: float = row[7]
	var ext := half.x * crosswise.abs() + half.y * inward.abs() + Vector2.ONE * (lip + 1.)
	var start := Vector2i((centre-ext).floor())
	var end := Vector2i((centre+ext).ceil())
	var grid = yard.heights
	for z in range(start.y, end.y+1):
		for x in range(start.x, end.x+1):
			var diff := Vector2(x, z) - centre
			var edge := maxf(absf(diff.dot(crosswise))-half.x, absf(diff.dot(inward))-half.y)
			if edge > lip:
				continue
			var index := (z + 2048) * 4096 + x + 2048
			var offset := 4 * index
			if grid.strata[offset+2] != 0:
				continue # Preserve shallows, causeways and actual ford depth.
			if row[6] != null:
				var fall: float = (grid.heights[index] - row[6]) * (1.-smoothstep(0., lip, edge))
				grid.heights[index] -= fall
				yard.cut[index] = yard.cut.get(index, 0.) + fall
			if edge > .0 or row[5] < 0:
				continue
			var bed := int(row[5])
			grid.strata[offset] = bed * 17
			grid.strata[offset+1] = 0
			grid.strata[offset+3] = 160

func rebuilt(label: String, placement: Array) -> bool:
	for item in plan.replace:
		if item[0] == label and absf(placement[0]-item[1]) < .02 and absf(placement[2]-item[2]) < .02:
			return true
	return false

static func local_xz(row: Array, p: Vector2) -> Vector2:
	return (p - Vector2(row[0], row[1])).rotated(-row[4])

func enclosure(where: Vector3) -> float:
	var p := Vector2(where.x, where.z)
	var key := Vector2i((p / 48.).floor())
	if not roofs.has(key):
		return 0.
	var wet := 0.
	for row in roofs[key]:
		if where.y < row[5]-1.5 or where.y > row[5]+row[6]:
			continue
		var d := local_xz(row, p).abs() - Vector2(row[2], row[3]) * .5
		wet = maxf(wet, 1.-smoothstep(-2., 2.8, maxf(d.x,d.y)))
	return wet
