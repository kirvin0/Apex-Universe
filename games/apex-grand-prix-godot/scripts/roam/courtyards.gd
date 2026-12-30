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
	for row in plan.panels:
		yard.labels.append([Vector3(row[1],row[2],row[3]),-row[4],row[0],Vector2(row[5],row[6])])
	for row in plan.hard:
		yard.barrier(Vector3(row[0], row[1], row[2]), row[3], row[4], row[5], -row[6])
	for row in plan.clear:
		yard.premises.clearings.append({"at":Vector2(row[0], row[1]),
			"extent":Vector2(row[2], row[3]) * .5, "yaw":-row[4]})
	for row in plan.pave:
		_foundation(yard, row)
	for row in plan.change:
		_grade(yard,row)
	for row in plan.get("rolling",[]):
		_roll(yard, row)
	# Refit the few cambered junctions across both wheel paths after the
	# shoulders have been rolled. These are dry, surveyed approaches.
	for row in plan.get("finish",[]):
		_grade(yard,row)
	# Truck and plant kits already have authored hulls and multiple visual
	# distances. Install after the yard was levelled so tyres meet the deck.
	for row in plan.get("equipment",[]):
		yard.asset(row[0],row[1],row[2],row[3],float(row[4]) if row.size()>4 else INF)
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

# Bring a paved connector into the same colour, cover and surface maps
# as the rest of the airfield. Do this before generating their mip chains.
# Otherwise a road decal can disappear at range, revealing green meadow
# while the tyre, dust and sound simulation still report concrete.
static func _bed(grid, offset:int, bed:int, amount:int):
	const Ground=preload("res://scripts/roam/ground.gd")
	var old:int=grid.strata[offset]&15
	var old_edge:int=grid.strata[offset]>>4 if grid.strata[offset+1]>0 else old
	var dry:bool=grid.strata[offset+2]==0
	grid.strata[offset]=17*bed
	grid.strata[offset+1]=0
	grid.strata[offset+3]=amount
	if not dry or grid.colour.is_empty():return
	if old!=Ground.GRASS and old!=Ground.DEW and old_edge!=Ground.GRASS and old_edge!=Ground.DEW:return
	if bed!=Ground.CONCRETE and bed!=Ground.GRAVEL:return
	# Same sRGB / moisture convention as Landform.optics. Preserve local
	# exposure and leave the water channel untouched. The normal terrain
	# shader supplies slab joints, wear and the live tyre marks.
	var grain:=clampi((int(grid.colour[offset+1])-120)>>1,-8,7)
	var tone:=0x0d828a8b if bed==Ground.CONCRETE else 0x206c7f8c
	grid.colour.encode_u32(offset,tone+grain*0x010101)
	grid.splat[offset]=255 if bed==Ground.CONCRETE else 0
	grid.splat[offset+1]=0
	grid.splat[offset+2]=0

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
			# Service drives keep the material and grade of existing asphalt,
			# marked aprons and the original beds they join.
			if row.size()>8 and row[8]=="infill":
				# A concrete first nibble can still mean 100% turf. Only
				# keep a hard/hard blend or an unmixed old slab intact.
				var old:int=grid.strata[offset]
				if (old&15)<2 or ((old&15)==2 and ((old>>4)<=2 or grid.strata[offset+1]==0)):
					continue
			var bed := int(row[5])
			_bed(grid,offset,bed,160)

# Distance to the through road, evaluated once while building the T-01 fork.
# Preserve a metre-grid interpolation cell past both asphalt edges, then
# tie into the raised service drive in the verge. At a bend only the nearest
# segment controls the fill, so neighbouring samples cannot compound it.
static func _pass_margin(road: Dictionary, samples: Array, limit: float) -> Dictionary:
	var line: PackedVector2Array = road.path
	var keep: float = road.width * .5 + 1.5
	var reach := keep + 2.5
	var area := Rect2(Vector2(samples[0][0], samples[0][2]), Vector2.ZERO)
	for p in samples:
		area = area.expand(Vector2(p[0], p[2]))
	area = area.grow(limit)
	var mask := {}
	for i in range(1, line.size()):
		var a := line[i-1]
		var b := line[i]
		var span := Rect2(a, Vector2.ZERO).expand(b).grow(reach)
		if not area.intersects(span):
			continue
		var bounds := area.intersection(span)
		for z in range(ceili(bounds.position.y), floori(bounds.end.y)+1):
			for x in range(ceili(bounds.position.x), floori(bounds.end.x)+1):
				var point := Vector2(x, z)
				var d := point.distance_to(Geometry2D.get_closest_point_to_segment(point, a, b))
				if d >= reach:
					continue
				var k := (z + 2048) * 4096 + x + 2048
				mask[k] = minf(mask.get(k, 1.), smoothstep(keep, reach, d))
	return mask

# Author a changing cross-section on the original metre grid. A vertex at a
# switch in grade belongs to the nearest segment exactly once. Displacements
# are also consumed by visible_bed() and the terrain shader, not just tyres.
static func _grade(yard, row: Array):
	var radius:float=row[0]*.5
	var feather:float=row[1]
	var bed:int=row[2]
	var fall:float=row[3]
	var samples:Array=row[4]
	var slipway:=row.size()>5 and str(row[5])=="slipway"
	var fair:=row.size()>5 and str(row[5])=="fair"
	var ridge:=row.size()>5 and str(row[5])=="ridge"
	var limit:=radius+feather
	var grid=yard.heights
	var nearest:Dictionary={}
	var margin := _pass_margin(grid.routes["pass"], samples, limit) if ridge else {}
	for i in range(1,samples.size()):
		var p:Array=samples[i-1]
		var q:Array=samples[i]
		var a:=Vector2(p[0],p[2])
		var b:=Vector2(q[0],q[2])
		var edge:=b-a
		var reciprocal:=1./maxf(.001,edge.length_squared())
		var lo:=Vector2i((a.min(b)-Vector2.ONE*limit).floor())
		var hi:=Vector2i((a.max(b)+Vector2.ONE*limit).ceil())
		for z in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				var offset:=Vector2(x,z)-a
				var t:=clampf(offset.dot(edge)*reciprocal,0.,1.)
				var dist:float=(offset-edge*t).length()
				if dist>limit:continue
				var k:=(z+2048)*4096+x+2048
				if nearest.has(k) and nearest[k].x<=dist:continue
				var eased:=minf(1.,dist/radius)
				var y:=lerpf(p[1],q[1],t)+fall*(1.-eased*eased)
				# The road continues beyond a spur. A round, flat end cap there
				# creates a step at the toe. Return to the longitudinal grade
				# over a full span, including on the outside of a fork.
				# Optional crossfall at each survey station, in m/m in the
				# two map directions. Ease a bend into the normal plane
				# without putting a ridge on the outside wheel line.
				if p.size()==5:
					var direction:=Vector2(p[3],p[4]).lerp(Vector2(q[3],q[4]),t)
					y+=direction.dot(offset-edge*t)
				if fair:
					var f:=smoothstep(.0,1.,t)
					if i==1:y=lerpf(grid.heights[k],y,f)
					if i==samples.size()-1:y=lerpf(y,grid.heights[k],f)
				# The broad fill affects both service forks, up to the verge.
				# Finish on the existing tangent on each end and keep the
				# crossfall, ground strata and the cut below the turnout.
				if ridge:
					y=grid.heights[k]+lerpf(p[1],q[1],smoothstep(0.,1.,t))
				nearest[k]=Vector2(dist,y)
	for k:int in nearest:
		var mark:Vector2=nearest[k]
		var offset:=k*4
		var water:int=grid.strata[offset+2]
		if water>0 and not slipway:continue
		var delta:float=(grid.heights[k]-mark.y)*(1.-smoothstep(radius,limit,mark.x))
		if ridge and margin.has(k):
			# Include the tapered edge of the gravel link, graded before
			# the ridge. cut is the total drop from the road survey so far.
			delta = lerpf(-yard.cut.get(k, 0.), delta, margin[k])
		# Same 5 mm depth units as the existing raised causeway. The apron
		# ends beneath the water. A wet wheel must meet the real paved ramp.
		if slipway and water>0:
			grid.strata[offset+2]=clampi(water+roundi(delta*200.),0,255)
		grid.heights[k]-=delta
		yard.cut[k]=yard.cut.get(k,0.)+delta
		if bed<0 or mark.x>radius:continue
		_bed(grid,offset,bed,167)

# Finish adjoining grades as a continuous earthwork, with no crown at
# a change of heading. The underlying soil still deforms. Only the mobile
# depth is reduced on the compacted wheelway. Use the same height for
# rendering, collision, trees and tyres, never the transient rut buffer.
static func _roll(yard,row:Dictionary):
	var grid=yard.heights
	var field:PackedFloat32Array=grid.heights
	var bed:PackedByteArray=grid.strata
	# The stored mobile layer is a fraction of the material depth
	# in units of 1/160. Water depths and intervals stay untouched.
	var roads:Dictionary={}
	var half:float=row.width*.5
	var limit:float=half+row.verge
	for line in row.lines:
		for i in range(1,line.size()):
			var a:=Vector2(line[i-1][0],line[i-1][1])
			var b:=Vector2(line[i][0],line[i][1])
			var edge:=b-a
			var inv:=1./maxf(.001,edge.length_squared())
			var lo:=Vector2i((a.min(b)-Vector2.ONE*limit).floor())
			var hi:=Vector2i((a.max(b)+Vector2.ONE*limit).ceil())
			for z in range(lo.y,hi.y+1):
				for x in range(lo.x,hi.x+1):
					var d:=Vector2(x,z)-a
					var dist:float=(d-edge*clampf(d.dot(edge)*inv,0.,1.)).length()
					if dist>=limit:continue
					if absi(x)>2046 or absi(z)>2046:continue
					var k:=(z+2048)*4096+x+2048
					if not roads.has(k) or dist<roads[k]:roads[k]=dist
	const Ground=preload("res://scripts/roam/ground.gd")
	var idx:=PackedInt32Array()
	var weights:=PackedFloat32Array()
	for k:int in roads:
		var j:=4*k
		if bed[j+2]==0:
			idx.append(k)
			weights.append(.19*(1.-smoothstep(half,limit,roads[k])))
		var distance:float=roads[k]
		# The ends are open. Blend out the rolled surface at the sides.
		var top:int=bed[j]&15
		if (top in [Ground.GRAVEL,Ground.DIRT,Ground.LOAM]
				or (top==Ground.BEACH and row.has("beach")) or (top==Ground.SAND and row.has("sand"))):
			var amount:=1.-smoothstep(half-.5,half+.83,distance)
			var depth:float=row.loam if top==Ground.LOAM else row.gravel
			if top==Ground.BEACH:depth=row.beach
			if top==Ground.SAND:depth=row.sand
			bed[j+3]=roundi(lerpf(bed[j+3],minf(bed[j+3],depth),amount))
	var before:=PackedFloat32Array()
	for k in idx:before.append(field[k])
	var movement:=PackedFloat32Array()
	movement.resize(idx.size())
	for step in int(row.passes):
		for i in idx.size():
			var k:=idx[i]
			movement[i]=(field[k-1]+field[k+1]+field[k-4096]+field[k+4096]-4.*field[k])*weights[i]
		for i in idx.size():
			var k:=idx[i]
			field[k]+=movement[i]

	for i in idx.size():
		var k:=idx[i]
		yard.cut[k]=yard.cut.get(k,0.)+(before[i]-field[k])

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
