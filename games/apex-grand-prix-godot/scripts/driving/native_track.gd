class_name NativeTrack
extends RefCounted

# Sampled TrackData from the original game. All distances are metres; coordinates
# keep Three's +Z nose convention rather than silently flipping the simulation.
var id := "custom"
var name := "Трасса"
var mode := "circuit"
var theme := "park"
var kerb_width := 1.6
var n := 0
var ds := 1.0
var length := 0.0
var half_width := 7.4
var apron := 12.6
var gates := 10
var drag_start_s := 0.0
var px := PackedFloat64Array()
var py := PackedFloat64Array()
var pz := PackedFloat64Array()
var tx := PackedFloat64Array()
var tz := PackedFloat64Array()
var rx := PackedFloat64Array()
var rz := PackedFloat64Array()
var curv := PackedFloat64Array()
var radius := PackedFloat64Array()
var line_offset := PackedFloat64Array()
var line_curv := PackedFloat64Array()
var speed_limit := PackedFloat64Array()
var driver_offset := PackedFloat64Array()
var driver_curvature := PackedFloat64Array()

func _init(raw: Dictionary = {}) -> void:
	id = str(raw.get("id",id))
	name = str(raw.get("name",name))
	mode = str(raw.get("mode",mode))
	theme = str(raw.get("theme",theme))
	kerb_width = maxf(0.0,float(raw.get("kerbWidth",kerb_width)))
	ds = maxf(0.01,float(raw.get("ds",ds)))
	half_width = maxf(0.5,float(raw.get("halfWidth",half_width)))
	apron = maxf(half_width+0.1,float(raw.get("apron",apron)))
	gates = maxi(2,int(raw.get("gates",gates)))
	drag_start_s = maxf(0.0,float(raw.get("dragStartS",0.0)))
	px = PackedFloat64Array(raw.get("px",[]))
	py = PackedFloat64Array(raw.get("py",[]))
	pz = PackedFloat64Array(raw.get("pz",[]))
	n = mini(px.size(),pz.size())
	_build_projection_bounds()
	_build_projection_cells()
	length = n*ds
	for key in ["tx","tz","rx","rz","curv","radius"]:
		set(key,PackedFloat64Array(raw.get(key,[])))
	line_offset = PackedFloat64Array(raw.get("lineOffset",[]))
	line_curv = PackedFloat64Array(raw.get("lineCurv",[]))
	speed_limit = PackedFloat64Array(raw.get("speedLimit",[]))
	# JSON encodes infinite straight radii as null. Radius is derived from the
	# finite curvature rather than relying on a platform's null-to-float coercion.
	if mode=="roam": return # Cartesian terrain has no centreline or checkpoints.
	if n<4:
		push_error("NativeTrack requires at least four exported centreline samples")
		return
	for key in ["py","tx","tz","rx","rz","curv","radius","line_offset","line_curv","speed_limit"]:
		var values: PackedFloat64Array = get(key)
		var original_size := values.size()
		values.resize(n)
		for i in range(n):
			if i>=original_size or not is_finite(values[i]):
				values[i] = 72.0 if key=="speed_limit" else 0.0
		set(key,values)
	for i in range(n):
		if absf(tx[i])+absf(tz[i])<0.0001:
			var before := posmod(i-4,n)
			var after := (i+4)%n
			var tangent := Vector2(px[after]-px[before],pz[after]-pz[before]).normalized()
			tx[i]=tangent.x
			tz[i]=tangent.y
		rx[i]=-tz[i]
		rz[i]=tx[i]
		radius[i]=1.0/absf(curv[i]) if absf(curv[i])>0.00001 else INF


# Wide circuits leave room to carry a later apex. Narrow ones need an earlier turn-in.
func driver_line_room() -> float:
	return clampf((half_width-5.8)/1.6,0.0,1.0)

# Fit a smooth closed line on sparse knots to see across linked corners.
func prepare_driver_line() -> void:
	if not driver_offset.is_empty(): return
	var count := maxi(8, roundi(length / 8.0))
	var centers := PackedVector2Array()
	var normals := PackedVector2Array()
	var points := PackedVector2Array()
	var margin := maxf(0.0, half_width - 1.8)
	for k in count:
		var i := idx(length * k / count)
		centers.append(Vector2(px[i],pz[i]))
		normals.append(Vector2(rx[i],rz[i]).normalized())
		points.append(centers[k])
	# Coordinate descent on squared second differences, at three corner scales.
	for stride: int in [4,2,1]:
		for iteration in 96:
			for k in count:
				var prev := posmod(k-stride,count)
				var next := (k+stride)%count
				var target := ((points[prev]+points[next])*4.0-points[posmod(k-2*stride,count)]-points[(k+2*stride)%count])/6.0
				var offset := clampf((target-centers[k]).dot(normals[k]),-margin,margin)
				points[k]=centers[k]+normals[k]*offset
	driver_offset.resize(n)
	driver_curvature.resize(n)
	var path := PackedVector2Array()
	var apex_delay := 5.0 * driver_line_room()
	for i in n:
		var f := fposmod(float(i)-apex_delay/ds, n)*count/n
		var k := floori(f)
		var offsets := Vector4.ZERO
		for j in 4:
			var h := posmod(k+j-1,count)
			offsets[j]=(points[h]-centers[h]).dot(normals[h])
		var offset := clampf(cubic_interpolate(offsets.y,offsets.z,offsets.x,offsets.w,f-k),-margin,margin)
		driver_offset[i]=offset
		path.append(Vector2(px[i]+rx[i]*offset,pz[i]+rz[i]*offset))
	var span := clampi(roundi(lerpf(9.0,16.0,driver_line_room())/ds),1,maxi(1,n/4))
	for i in n:
		var entry := path[i]-path[posmod(i-span,n)]
		var outgoing := path[(i+span)%n]-path[i]
		driver_curvature[i]=2.0*absf(entry.cross(outgoing))/maxf(.001,entry.length()*outgoing.length()*(entry+outgoing).length())

func idx(s: float) -> int:
	return posmod(int(floor(s/ds+0.5)),n) if n else 0

func at(s: float) -> Dictionary:
	if n<4:
		return {"x":0.0,"y":0.0,"z":0.0,"tx":0.0,"tz":1.0,"rx":-1.0,"rz":0.0,"speed":0.0,"radius":INF,"index":0}
	var f := fposmod(s/ds,n)
	var i := int(floor(f))%n
	var j := (i+1)%n
	var u: float = f-floor(f)
	return {"x":lerpf(px[i],px[j],u),"y":lerpf(py[i],py[j],u),"z":lerpf(pz[i],pz[j],u),
		"tx":lerpf(tx[i],tx[j],u),"tz":lerpf(tz[i],tz[j],u),"rx":lerpf(rx[i],rx[j],u),"rz":lerpf(rz[i],rz[j],u),
		"speed":lerpf(speed_limit[i],speed_limit[j],u),"radius":minf(radius[i],radius[j]),"index":i}

func line_at(s: float) -> Dictionary:
	var frame := at(s)
	frame.x += frame.rx*line_offset[frame.index]
	frame.z += frame.rz*line_offset[frame.index]
	return frame

# Static track samples used for scenery clearance queries during grid loading.
const CELL_METRES := 32.0
var clearance_cells: Dictionary = {}

func clear_of_samples(x: float, z: float, clearance: float) -> bool:
	if clearance_cells.is_empty():
		for i in n:
			var cell := Vector2i(floori(px[i]/CELL_METRES), floori(pz[i]/CELL_METRES))
			if not clearance_cells.has(cell): clearance_cells[cell] = []
			clearance_cells[cell].append(i)
	var limit := clearance * clearance
	for cx in range(floori((x-clearance)/CELL_METRES), floori((x+clearance)/CELL_METRES)+1):
		for cz in range(floori((z-clearance)/CELL_METRES), floori((z+clearance)/CELL_METRES)+1):
			for i: int in clearance_cells.get(Vector2i(cx,cz),[]):
				var dx := x-px[i]
				var dz := z-pz[i]
				if dx*dx+dz*dz <= limit: return false
	return true

# Exact nearest-neighbour queries in the same scan order as the original.
# A block may be skipped only when even the closest corner of its bounds
# is strictly farther than a known candidate. Keep full precision and ties.
const PROJECTION_BLOCK := 8
var projection_bounds := PackedFloat64Array()

func _build_projection_bounds() -> void:
	for from in range(0,n,PROJECTION_BLOCK):
		var min_x := INF
		var max_x := -INF
		var min_z := INF
		var max_z := -INF
		for i in range(from,mini(from+PROJECTION_BLOCK,n)):
			min_x=minf(min_x,px[i])
			max_x=maxf(max_x,px[i])
			min_z=minf(min_z,pz[i])
			max_z=maxf(max_z,pz[i])
		projection_bounds.append(min_x)
		projection_bounds.append(max_x)
		projection_bounds.append(min_z)
		projection_bounds.append(max_z)

# Index the nearest centreline samples around the drivable ribbon, where wheel
# contact and AI make repeated queries. Farther queries retain the block scan.
const CONTACT_CELL := 6.0
const CONTACT_RADIUS := 15.0
var projection_cells := {}

func _build_projection_cells() -> void:
	if n <= 81: return
	for i in n:
		var x := px[i]
		var z := pz[i]
		var previous := posmod(i-1,n)
		var next := (i+1)%n
		var prev_x := px[previous]-x
		var prev_z := pz[previous]-z
		var next_x := px[next]-x
		var next_z := pz[next]-z
		# The difference of squared distances to two samples is affine. If
		# even the most favourable corner loses to a neighbour, the whole
		# cell can omit this sample. Keep borderline candidates for ties.
		var prev_limit := prev_x*prev_x+prev_z*prev_z + CONTACT_CELL*(absf(prev_x)+absf(prev_z)) + 1e-8
		var next_limit := next_x*next_x+next_z*next_z + CONTACT_CELL*(absf(next_x)+absf(next_z)) + 1e-8
		for cx in range(floori((x-CONTACT_RADIUS)/CONTACT_CELL),floori((x+CONTACT_RADIUS)/CONTACT_CELL)+1):
			var dx := (cx+.5)*CONTACT_CELL-x
			for cz in range(floori((z-CONTACT_RADIUS)/CONTACT_CELL),floori((z+CONTACT_RADIUS)/CONTACT_CELL)+1):
				var dz := (cz+.5)*CONTACT_CELL-z
				if 2.0*(dx*prev_x+dz*prev_z)>prev_limit or 2.0*(dx*next_x+dz*next_z)>next_limit: continue
				var key := Vector2i(cx,cz)
				if not projection_cells.has(key): projection_cells[key]=[]
				projection_cells[key].append(i)

func _nearest_in_cell(candidates: Array, x: float, z: float, first: int, hinted: bool) -> int:
	var distance := INF
	var rank := n
	var nearest_index := -1
	for i: int in candidates:
		var dx := px[i]-x
		var dz := pz[i]-z
		var d := dx*dx+dz*dz
		if d > distance: continue
		# Equal distances use the same scan order, including across index 0.
		var order := posmod(i-first,n) if hinted else i
		if d < distance or order < rank:
			distance=d
			rank=order
			nearest_index=i
	if distance <= CONTACT_RADIUS*CONTACT_RADIUS and (not hinted or rank < 81):
		return nearest_index
	return -1

func nearest(x: float,z: float,hint: int = -1) -> int:
	if n == 0 or not is_finite(x) or not is_finite(z):
		return maxi(0,hint)
	var best_i := maxi(0,hint)
	var best_d := INF
	var first := 0 if hint < 0 else posmod(hint-40,n)
	var candidates = projection_cells.get(Vector2i(floori(x/CONTACT_CELL),floori(z/CONTACT_CELL)))
	if candidates != null:
		var index := _nearest_in_cell(candidates,x,z,first,hint>=0)
		if index >= 0: return index
	var remaining := n if hint < 0 else 81
	if hint >= 0:
		var seed := posmod(hint,n)
		var dx := px[seed]-x
		var dz := pz[seed]-z
		best_d=dx*dx+dz*dz
	var found := false
	var i := first
	while remaining > 0:
		var block := i/PROJECTION_BLOCK
		var end := mini(i+remaining,mini(n,(block+1)*PROJECTION_BLOCK))
		var b := block*4
		var x_edge := maxf(0.0,maxf(projection_bounds[b]-x,x-projection_bounds[b+1]))
		var z_edge := maxf(0.0,maxf(projection_bounds[b+2]-z,z-projection_bounds[b+3]))
		if x_edge*x_edge+z_edge*z_edge <= best_d:
			for k in range(i,end):
				var dx := px[k]-x
				var dz := pz[k]-z
				var d := dx*dx+dz*dz
				if d < best_d or (not found and d == best_d and d < INF):
					best_d=d
					best_i=k
					found=true
		remaining -= end-i
		i=0 if end==n else end
	return best_i

func project(x: float,z: float,hint: int = -1) -> Dictionary:
	if n<4:
		return {"index":0,"s":0.0,"lateral":0.0,"y":0.0,"radius":INF,"curv":0.0,"speedLimit":0.0}
	var i := nearest(x,z,hint)
	var dx := x-px[i]
	var dz := z-pz[i]
	var lateral := dx*rx[i]+dz*rz[i]
	var along := dx*tx[i]+dz*tz[i]
	var back := along<0.0
	var i0 := posmod(i-1,n) if back else i
	var fraction := clampf((along+(ds if back else 0.0))/ds,0.0,1.0)
	return {"index":i,"s":fposmod(i*ds+along,length),"lateral":lateral,
		"y":lerpf(py[i0],py[(i0+1)%n],fraction),"radius":radius[i],"curv":curv[i],"speedLimit":speed_limit[i]}

# Wheel attitude needs only the physical height, never the temporary project dictionary.
func project_height(x: float,z: float,hint: int = -1) -> float:
	if n<4: return 0.0
	var i:=nearest(x,z,hint)
	var along: float=(x-px[i])*tx[i]+(z-pz[i])*tz[i]
	var back := along<0.0
	var i0 := posmod(i-1,n) if back else i
	var fraction := clampf((along+(ds if back else 0.0))/ds,0.0,1.0)
	return lerpf(py[i0],py[(i0+1)%n],fraction)

func height_at(s: float) -> float:
	if n<4: return 0.0
	var f := fposmod(s/ds,n)
	var i := int(floor(f))%n
	return lerpf(py[i],py[(i+1)%n],f-floor(f))

static func tangent_to_yaw(tangent_x: float,tangent_z: float) -> float:
	return atan2(-tangent_x,tangent_z)
