extends "res://scripts/roam/heightfield.gd"
## Runtime world. The atlas and mission anchors share the baked survey.
const Corridors=preload("res://scripts/roam/corridors.gd")
const SURVEY="res://data/blackstone.json"
var atlas:Dictionary={}
var routes:Dictionary={}
var obstacles:=preload("res://scripts/roam/obstacles.gd").new()
var structures:=Corridors.new()
var level:=INF
var road_points:=PackedVector3Array()
var areas:Array[Dictionary]=[]
var yards:=preload("res://scripts/roam/yards.gd").new()
var load_error:=""

# Static, solid wood remains load-bearing under an eroded trail. Unoccupied
# 6.4 m blocks point to the shared zero tile. The same 10 cm lattice is used
# by the transient track layer. Pages are immutable on all quality tiers.
const ROOT_SIZE:=640
const ROOT_INDEX:=ROOT_SIZE*ROOT_SIZE*2
var roots:=PackedByteArray()

func _read_roots()->bool:
	roots=obstacles.bytes("rootbeds")
	if roots.size()<ROOT_INDEX+4096 or (roots.size()-ROOT_INDEX)%4096:return false
	var count:=(roots.size()-ROOT_INDEX)>>12
	for slot in ROOT_SIZE*ROOT_SIZE:
		if roots.decode_u16(slot*2)>=count:return false
	return true

func _arc(i:int,j:int)->float:
	var id:=roots.decode_u16((((j>>6)*ROOT_SIZE)+(i>>6))<<1)
	return roots[ROOT_INDEX+(id<<12)+((j&63)<<6)+(i&63)]

func exposure(p:Vector2)->float:
	var x:=(p.x+2048.)*10.
	var z:=(p.y+2048.)*10.
	if minf(x,z)<0. or maxf(x,z)>=40959. or roots.is_empty():return .0
	var i:=int(x)
	var j:=int(z)
	var a:=roots.decode_u16((((j>>6)*ROOT_SIZE)+(i>>6))<<1)
	var b:=ROOT_INDEX+(a<<12)+((j&63)<<6)+(i&63)
	if (i&63)==63 or (j&63)==63:
		return .001*lerpf(lerpf(roots[b],_arc(i+1,j),x-i),lerpf(_arc(i,j+1),_arc(i+1,j+1),x-i),z-j)
	if not a:return .0
	return .001*lerpf(lerpf(roots[b],roots[b+1],x-i),lerpf(roots[b+64],roots[b+65],x-i),z-j)

static func survey() -> Dictionary:
	var parsed=JSON.parse_string(FileAccess.get_file_as_string(SURVEY))
	return parsed if parsed is Dictionary else {}

# The renderer draws the textured rock scans on their unmodified support.
# Wheels use the upper envelope of those same triangles, including at the
# lowest visual setting and while no graphics device is present.
func visible_bed() -> PackedByteArray:
	var visible:=unpack("altitude",size*size*4).to_float32_array()
	_drift(visible)
	for i in yards.cut:visible[i]-=yards.cut[i]
	return visible.to_byte_array()

func _drift(bed:PackedFloat32Array)->bool:
	# The same sparse mm increments go into the rendered and load-bearing
	# surfaces. Stone cuts are applied only after the two bases agree.
	var packed:=FileAccess.get_file_as_bytes(ASSETS+"drift.bsv")
	if packed.size()<5:return false
	var length:=packed.decode_u32(0)
	if length<4 or length>size*size*4:return false
	var deltas:=packed.slice(4).decompress(length,FileAccess.COMPRESSION_ZSTD).to_int32_array()
	if deltas.is_empty():return false
	for encoded in deltas:
		bed[encoded>>8]+=float((encoded&255)-128)*.001
	return _apply_cuts(bed,"gullies")

func _apply_cuts(bed:PackedFloat32Array,id:String)->bool:
	var samples:=obstacles.bytes(id).to_int32_array()
	if samples.is_empty() or samples.size()%2:return false
	for i in range(0,samples.size(),2):
		var pos:=samples[i]
		if pos<0 or pos>=bed.size():return false
		bed[pos]+=samples[i+1]*.01
	return true

func open(load_art:=true) -> bool:
	atlas=survey()
	if atlas.get("size",0)!=4096:
		load_error="Не удалось прочитать карту долины"
		return false
	set_grid(atlas.size,atlas.spacing)
	var length_bytes:=size*size*4
	heights=unpack("altitude",length_bytes).to_float32_array()
	strata=unpack("soil",length_bytes)
	if load_art:
		colour=unpack("ground",length_bytes)
		splat=unpack("weights",length_bytes)
	if heights.size()!=size*size or strata.size()!=length_bytes or (load_art and (colour.size()!=length_bytes or splat.size()!=length_bytes)):
		load_error="Не удалось прочитать рельеф долины"
		return false
	obstacles.landscape=preload("res://scripts/roam/obstacles.gd").new()
	if not _drift(heights) or not obstacles.load_data() or not obstacles.landscape.load_data("natural") or not _apply_cuts(heights,"escarpment") or not _read_roots():
		load_error="Не удалось загрузить границы сооружений"
		return false
	water_field=preload("res://scripts/roam/shallow_water.gd").new()
	launch_sites.clear()
	routes.clear()
	structures=Corridors.new()
	areas.clear()
	road_points.clear()
	for site in atlas.launch:
		var s:=site as Dictionary
		s.point=Vector2(s.at[0],s.at[2])
		s.yaw=s.at[1]
		launch_sites.append(s)
	for info in atlas.labels:
		var border:=PackedVector2Array()
		for i in range(0,info[4].size(),2):
			border.append(Vector2(info[4][i],info[4][i+1]))
		areas.append({"id":info[0],"point":Vector2(info[1],info[2]),"name":info[3],"border":border})
	for deck in atlas.decks:structures.add(deck)
	for bore in atlas.tunnels:structures.add(bore,true)
	for line in atlas.roads:
		var route:=PackedVector2Array()
		for i in range(0,line.points.size(),2):
			route.append(Vector2(line.points[i],line.points[i+1]))
		line.path=route
		routes[line.id]=line
	yards=preload("res://scripts/roam/yards.gd").new()
	if not yards.install(self):
		load_error="Не удалось загрузить застройку долины"
		return false
	for line in atlas.roads:
		var route:PackedVector2Array=line.path
		if line.bed>Ground.CONCRETE or not line.visible:continue
		for i in range(2,route.size()-1,4):
			var dir:=(route[i+1]-route[i-1]).normalized()
			if not clear_pad(route[i]):continue
			road_points.append(Vector3(route[i].x,atan2(-dir.x,dir.y),route[i].y))
	return not road_points.is_empty()

func collide(car,dt:float)->void:
	car.wall_impact=0.
	obstacles.solve(car,dt)
	var collision:float=car.wall_impact
	super(car,dt)
	car.wall_impact=maxf(collision,car.wall_impact)

func spawn(key:String) -> Vector3:
	for site in launch_sites:
		if site.id==key:return Vector3(site.point.x,site.yaw,site.point.y)
	var fallback:=launch_sites[0]
	return Vector3(fallback.point.x,fallback.yaw,fallback.point.y)

func location(p:Vector2) -> Dictionary:
	var closest:=INF
	var here:Dictionary={}
	for site in launch_sites:
		if site.point.distance_squared_to(p)<4900.:return site
	for zone in areas:
		if Geometry2D.is_point_in_polygon(p,zone.border):return zone
		var d:=p.distance_squared_to(zone.point)
		if d<closest:
			here=zone
			closest=d
	return here

func prepare(y:float) -> void:
	level=y

func _deck(p:Vector2) -> float:
	var y:=Corridors.elevation(structures.bridges,p)
	return y if y<level+2.35 else Corridors.EMPTY

func static_water_bed(p:Vector2)->bool:
	return not structures.bridges.has(Corridors.cell(p))

func base_height(p:Vector2) -> float:
	var y:=_deck(p)
	return y if y>Corridors.EMPTY else super(p)

func base_material(p:Vector2,patch:Ground.Patch) -> void:
	if _deck(p)>Corridors.EMPTY:patch.material(Ground.ROAD,Ground.ROAD,0,0,1,0)
	else:super(p,patch)

# Validate the complete landing area, not just the centre. Placement initially
# samples the highest deck. A wheel over an upper span would lift one corner
# several metres above the rest of the car on the very first physics tick.
func clear_pad(p:Vector2)->bool:
	if maxf(absf(p.x),absf(p.y))>extent-4.:return false
	var y:=field_height(p)
	if not obstacles.available(p,y,2.95):return false
	var patch:=Ground.Patch.new()
	for offset:Vector2 in [Vector2.ZERO,Vector2(2.5,0),Vector2(-2.5,0),Vector2(0,2.5),Vector2(0,-2.5),
			Vector2(1.8,1.8),Vector2(-1.8,1.8),Vector2(1.8,-1.8),Vector2(-1.8,-1.8)]:
		var q:=p+offset
		if Corridors.elevation(structures.bridges,q)>Corridors.EMPTY:return false
		if absf(field_height(q)-y)>.86:return false
		super.base_material(q,patch)
		if patch.water>.06:return false
	return true

# Old meeting pins can end up inside a moved building. Stay in the same
# yard when a clear level patch is nearby. An explicit reset still uses
# the road anchors and never drops the car into an obstacle's courtyard.
func vacant_near(p:Vector2,heading:float)->Vector3:
	var road:=recovery(p)
	var to_road:=p.distance_to(Vector2(road.x,road.z))
	var h:=field_height(p)
	for reach in [3.,5.,8.,12.]:
		if reach>=to_road:break
		for i in 12:
			var spot:=p+Vector2.DOWN.rotated(heading+i*TAU/12.)*float(reach)
			if clear_pad(spot) and absf(field_height(spot)-h)<1.2:
				return Vector3(spot.x,heading,spot.y)
	return road

func recovery(p:Vector2,avoid:=PackedVector2Array()) -> Vector3:
	var shortest:=INF
	var safe:=super(p)
	for anchor in road_points:
		var point:=Vector2(anchor.x,anchor.z)
		var d:=p.distance_squared_to(point)
		if d>=shortest:continue
		if not avoid.is_empty() and not separated(point,avoid):continue
		shortest=d
		safe=anchor
	return safe

static func separated(p:Vector2,occupied:PackedVector2Array)->bool:
	for other in occupied:
		if p.distance_squared_to(other)<5.65*5.65:return false
	return true
