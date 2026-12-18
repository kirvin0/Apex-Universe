extends RefCounted
## Schematic animation follows exported mechanism roles and stable local pivots.
const VehicleGeometry = preload("res://scripts/presentation/vehicle_geometry.gd")
var root: Node3D
var spec: Dictionary
# All entries remain available to workshop isolation. During animation update
# only the moving pivots, covers and temperature-sensitive materials.
var entries: Array = []
var animated: Array = []
var belt_drives: Array = []
var core_only := false
var _last_core_only := false
var turbo_phase := 0.0
var phase := 0.0
var output_phase := 0.0
var wheel_phase := 0.0
var road_phase := 0.0
var fan_phase := 0.0
var native_binding: Dictionary = {}
var source_gear_ratios: Array = []
const Gearset = preload("res://scripts/presentation/aurora_gearset.gd")
var fitted := false
var clutch_phase := 0.0

# Dual-clutch layout. Input shaft 0 carries 1/3/5 and shaft 1 carries 2/4/6.
# Integrate both angles so changing gear never snaps a meshed pair to a new phase.
var dct_ratios: Array[float] = []
var lane_phase := Vector2.ZERO

func _fit_dct(model: Node3D,car: Dictionary,setup: Dictionary) -> void:
	dct_ratios.clear()
	lane_phase = Vector2.ZERO
	if not model.find_child("MeshG1Input",true,false): return
	var stock: Array = car.get("hardware",{}).get("ratios",[])
	if stock.size() not in [6,7]: return
	for i in stock.size():
		if not model.find_child("MeshG%dDriven"%(i+1),true,false) or not model.find_child("MeshG%dInput"%(i+1),true,false): return
	for i in stock.size():
		var ratio: float = float(setup.get("values",{}).get("gear%d"%(i+1),stock[i]))
		if not is_finite(ratio) or ratio<=0: ratio = stock[i]
		dct_ratios.append(ratio)
		source_gear_ratios.append(1.0/ratio)
		if is_equal_approx(stock[i],ratio): continue
		var teeth := Gearset._counts(ratio)
		for driven in [false,true]:
			var wheel := model.find_child("MeshG%d%s"%[i+1,"Driven" if driven else "Input"],true,false) as MeshInstance3D
			var count: int = teeth.y if driven else teeth.x
			var radius := Gearset.OFFSET*(ratio if driven else 1.0)/(1.0+ratio)
			var material := wheel.get_active_material(0)
			wheel.mesh = Gearset._helical(count,radius,Gearset.OFFSET/(teeth.x+teeth.y),driven)
			wheel.mesh.surface_set_material(0,material)
			var meta: Dictionary = wheel.get_meta("extras").duplicate(true)
			meta.tooth_count = count
			wheel.set_meta("extras",meta)
	fitted=true

func _step_dual_clutch(frame: Dictionary,gear: int,output_step: float) -> void:
	var last:=dct_ratios.size()
	var active := clampi(gear,1,last)
	var standby := clampi(int(frame.get("targetGear",active+1)),1,last)
	if (standby-active)%2==0:
		standby = active+1 if active<last else last-1
	lane_phase[(active-1)%2] += output_step*dct_ratios[active-1]
	lane_phase[(standby-1)%2] += output_step*dct_ratios[standby-1]

func _dual_clutch_pose(entry: Dictionary,gear: int,frame: Dictionary) -> void:
	if dct_ratios.is_empty(): return
	var data: Dictionary=entry.data
	var lane := int(data.dct_lane)
	var angle := lane_phase[lane]
	var node: Node3D = entry.node
	if data.get("driven",false):
		angle /= -dct_ratios[int(data.get("gear",data.get("gear_number",1)))-1]
	if data.get("compress",false):
		var pressure := 1.0 if (gear-1)%2==lane and gear>0 else 0.0
		if frame.get("shifting",false):
			var t := smoothstep(.16,.84,float(frame.get("shiftProgress",.5)))
			pressure = lerpf(float((int(frame.get("shiftFrom",gear))-1)%2==lane),float((int(frame.get("targetGear",gear))-1)%2==lane),t)
		node.position.z -= pressure*.004
	_spin(node,entry.base,Vector3.BACK,angle)

static func install_components(model: Node3D, car_id: String, section: String, components: Dictionary) -> void:
	if section=="vehicle": return
	var categories: Array = ["induction","internals","cooling"] if section=="engine" else ["transmission","clutch"] if section=="gearing" else ["brakeCooling"] if section=="brakes" else ["dampers","brakeCooling"]
	for category in categories:
		var tier := clampi(int(components.get(category,0)),0,2)
		if tier==0: continue
		var path := "res://assets/assemblies/%s/%s-tier%d.glb" % [car_id,section,tier]
		if not ResourceLoader.exists(path): continue
		var packed := load(path) as PackedScene
		if packed==null: continue
		var variant := packed.instantiate()
		var originals := model.find_children("*","Node3D",true,false)
		for node in originals:
			if not is_instance_valid(node): continue
			var data: Dictionary=node.get_meta("extras",{})
			if data.get("componentCategory")==category:
				node.get_parent().remove_child(node)
				node.free()
		for node in variant.find_children("*","Node3D",true,false):
			var data: Dictionary=node.get_meta("extras",{})
			if data.get("componentCategory")!=category or _inside_component(node,variant,category): continue
			var parent := model.find_child(String(node.get_parent().name),true,false)
			if parent==null and node.get_parent()==variant: parent=model
			if parent:
				parent.add_child(node.duplicate())
		# The source induction also enlarges the original plenum/compressor;
		# forged internals change piston surface finish in addition to new parts.
		for node in originals:
			if not is_instance_valid(node): continue
			var data: Dictionary=node.get_meta("extras",{})
			var source_name := str(data.get("source_name",node.name))
			if category=="induction" and source_name in ["plenum","compressor-volute"]:
				var reference := variant.find_child(String(node.name),true,false)
				if reference: node.transform=reference.transform
			if category=="internals" and source_name=="piston" and node is MeshInstance3D:
				for surface in node.mesh.get_surface_count():
					var material=node.get_active_material(surface)
					if material is StandardMaterial3D:
						material=material.duplicate()
						material.roughness=0.28
						node.set_surface_override_material(surface,material)
		variant.free()

static func _inside_component(node: Node, variant: Node, category: String) -> bool:
	var parent := node.get_parent()
	while parent != variant:
		var data: Dictionary = parent.get_meta("extras",{})
		if data.get("componentCategory") == category:
			return true
		parent = parent.get_parent()
	return false

func set_wing(values: Dictionary) -> void:
	if native_binding.has("active_wing"):
		native_binding.active_wing.rotation.x=deg_to_rad(clampf(float(values.get("wing",10.0)),0.,20.))

func configure(model: Node3D, car: Dictionary = {}, configuration: Dictionary = {}) -> void:
	root = model
	spec = car
	entries.clear()
	animated.clear()
	belt_drives.clear()
	core_only = false
	_last_core_only = false
	fan_phase = 0.0
	turbo_phase = 0.0
	phase = 0.0
	output_phase = 0.0
	wheel_phase = 0.0
	road_phase = 0.0
	native_binding.clear()
	source_gear_ratios.clear()
	fitted = false
	clutch_phase = 0.0
	_fit_dct(model,car,configuration)
	if car.get("id")=="aurora" and car.get("hardware",{}).get("ratios",[]).size()==6:
		fitted = Gearset.new().fit(model,{"stock":car.hardware.ratios,"values":configuration.get("values",{})})
	var engine := model.find_child("Engine",true,false)
	for node in [root] + root.find_children("*", "Node3D", true, false):
		var data: Dictionary = node.get_meta("extras", {}).duplicate(true)
		for key in data:
			node.set_meta(key, data[key])
		if car.get("id") == "aurora" and (node.name.begins_with("Gearbox casing bolt") or node.name.begins_with("Inspection cap fastener")):
			data.cutawayOpacity = .18
		if car.get("id") == "aurora" and node is MeshInstance3D and node.get_parent() == engine:
			if node.name in ["Timing serpentine belt","Accessory serpentine belt"]:
				_bind_belt(node, .011 if node.name.begins_with("Timing") else .065)
		# The three transmission exports identify gear pairs in different ways.
		# Keep this mapping local to the preview, never edit shared mesh materials.
		if node.name.begins_with("DCT-ratio-"):
			data.gear = int(String(node.name).get_slice("-",2))
		if data.has("tooth_count") or data.has("gear"): data.sensor = "gearbox"
		var materials: Array = []
		if node is MeshInstance3D and data.has("sensor"):
			for surface in node.mesh.get_surface_count():
				var material = node.get_active_material(surface)
				if material is StandardMaterial3D:
					var own = material.duplicate()
					node.set_surface_override_material(surface, own)
					materials.append([own, own.albedo_color])
		var entry := {"node":node,"base":node.transform,"data":data,"materials":materials}
		entry.accessory = engine != null and node.get_parent() == engine and not data.get("s1_core",false)
		if node is MeshInstance3D and car.get("id") in ["nord","veloce","tempest","pinnacle","kerbside","cinder","volt","stratos","apex-gt"] and model.has_node("BenchDatum") and model.name=="engine":
			entry.accessory = data.get("componentCategory")!="internals" and data.get("motion")!="shaft"
			if car.id=="volt" and data.get("sensor")=="inverter":entry.accessory=true
		entries.append(entry)
		if data.has("motion") or data.has("sensor") or data.has("explosion") or data.has("revealAt") or data.has("cutawayOpacity"):
			animated.append(entry)
		elif data.has("source_visible"):
			node.visible = bool(data.source_visible)
	var binding := VehicleGeometry.bind(model,car)
	if binding.geometry.authored or binding.has("active_wing"): native_binding=binding
	set_wing(configuration.get("values",{}))
	for shaft in 2:
		var gears: Array=entries.filter(func(entry):return entry.data.has("tooth_count") and int(entry.data.get("gear_shaft_index",-1))==shaft)
		gears.sort_custom(func(a,b):return VehicleGeometry._relative(a.node,model).origin.z<VehicleGeometry._relative(b.node,model).origin.z)
		for i in gears.size():
			gears[i].data.gear = i+1
			if shaft==1: source_gear_ratios.append(float(gears[i].data.get("ratio",1.0)))

func apply(delta: float, telemetry: Dictionary = {}, running: bool = false, exploded: bool = false, heat: bool = false, reduced_motion: bool = false, working_view: bool = false, auto_cutaway: bool = true) -> void:
	if not is_instance_valid(root):
		return
	var rpm := clampf(float(telemetry.get("rpm", 0)), 0, 24000)
	var throttle := clampf(float(telemetry.get("throttle", 0)), 0, 1)
	var brake := clampf(float(telemetry.get("brake", 0)), 0, 1)
	var speed := absf(float(telemetry.get("speedKmh", 0)))
	var gear := int(telemetry.get("gear", 1))
	var manual := bool(telemetry.get("manual",false))
	var engaged := gear if (manual or (fitted and running)) and not telemetry.get("shifting",false) else 0
	var selector := float(telemetry.get("selectorGear",gear))
	var load_value := clampf(float(telemetry.get("roadLoad", 0)), 0, 2)
	if running and not reduced_motion:
		var step := clampf(delta, 0, 0.05)
		# Inspection speed. A wrap on the input shaft would make every
		# non-integer gear and accessory ratio jump on the same frame.
		var crank_step := step * clampf(rpm / 950, 0, 9)
		clutch_phase += crank_step
		# A stationary or slipping clutch does not force the engaged pair to
		# rotate with the flywheel. The output follows the measured rollers.
		if fitted and manual and not telemetry.get("shifting",false) and telemetry.has("outputRpm"):
			var reduction: float = source_gear_ratios[clampi(gear-1,0,source_gear_ratios.size()-1)]
			phase += step*float(telemetry.outputRpm)/950.0/reduction
		else:
			phase += crank_step
		var previous_output := output_phase
		if fitted and (not manual or (not dct_ratios.is_empty() and not telemetry.has("outputRpm"))):
			output_phase += crank_step * float(source_gear_ratios[clampi(gear-1,0,source_gear_ratios.size()-1)])
		else:
			output_phase += step * float(telemetry.get("outputRpm",0.0)) / 950.0
		if not dct_ratios.is_empty(): _step_dual_clutch(telemetry,gear,output_phase-previous_output)
		turbo_phase = fmod(turbo_phase + crank_step * (1.4 + throttle), TAU)
		wheel_phase = fmod(wheel_phase + step * clampf(speed / 18, 0, 9), TAU)
		road_phase = float(telemetry.get("suspensionPhase", road_phase + step * (2 + speed / 40)))
		var coolant := float(telemetry.get("thermal",telemetry).get("coolant",25.0))
		var duty := clampf(float(telemetry.get("fanDuty",70.0)) / 70.0,0.0,1.5)
		fan_phase = fmod(fan_phase + step * duty * (2 + clampf((coolant - 70) / 10, 0, 5)), TAU)
	var expose := working_view or (auto_cutaway and running) or core_only
	var refresh := not running or _last_core_only != core_only
	_last_core_only = core_only
	for entry in (entries if refresh else animated):
		var node: Node3D = entry.node
		if not is_instance_valid(node):
			continue
		var data: Dictionary = entry.data
		node.transform = entry.base
		if exploded and data.get("explosion") is Array:
			node.position += _vector(data.explosion)
		var reveal = data.get("revealAt")
		node.visible = bool(data.get("source_visible", true)) if reveal == null else expose or exploded
		# Compatibility ignores instance transparency. Hide the authored covers
		# for the cutaway and keep them visible as separate parts in exploded view.
		if node is GeometryInstance3D and data.has("cutawayOpacity") and expose and not exploded:
			node.visible = false
		if (core_only and entry.accessory) or (data.get("s1_section",false) and (not expose or exploded)):
			node.visible = false
		var role := str(data.get("motion", ""))
		var p := phase + float(data.get("phase", 0))
		var axis := Vector3.BACK if data.get("axis", "z") == "z" else Vector3.RIGHT if data.get("axis") == "x" else Vector3.UP
		if data.get("axis_vector") is Array:
			var authored_axis := _vector(data.axis_vector)
			if authored_axis.length_squared()>0.00000001: axis=authored_axis.normalized()
		if data.has("crank_radius") and data.has("rod_length"):
			_slider_crank(node, entry.base, data, phase - float(data.phase))
			role = ""
		if data.has("cam_event"):
			# Signed angle between the nose of this lobe and the follower.
			var angle := wrapf(phase * 0.5 - float(data.cam_event), -PI, PI)
			var weight := maxf(0.0, cos(angle * 1.5))
			var lift := float(data.max_lift) * weight * weight
			if role == "returnSpring":
				node.scale.y *= 1.0 - lift / float(data.free_height)
			else:
				node.position -= (_vector(data.lift_axis) if data.has("lift_axis") else Vector3.UP)*lift
			role = ""
		match role:
			"shaft": _spin(node, entry.base, axis, p * float(data.get("ratio", 1)))
			"fan": _spin(node, entry.base, Vector3.BACK, fan_phase)
			"turbo": _spin(node, entry.base, Vector3.BACK, turbo_phase)
			"piston":
				var lateral := sin(p) * 0.055
				node.position.y += cos(p) * 0.055 + sqrt(0.23 * 0.23 - lateral * lateral) - 0.23
			"connectingRod":
				var lateral := -sin(p) * 0.055
				node.position.x += lateral / 2
				_spin(node, entry.base, Vector3.BACK, asin(lateral / 0.23))
			"valve": node.position.y -= maxf(0, sin(p * 0.5)) * 0.035
			"throttle": _spin(node, entry.base, Vector3.UP, throttle * PI * 0.47)
			"sleeve","fork":
				node.position.z += Gearset.stroke(data.pair,telemetry)
				if role=="sleeve": _spin(node,entry.base,Vector3.BACK,-output_phase)
			"butterfly":
				_spin(node,entry.base,Vector3.BACK,throttle*PI*.485)
			"ratchet":
				var slot:=float(gear)
				if telemetry.get("shifting",false):
					slot=lerpf(float(telemetry.get("shiftFrom",gear)),float(telemetry.get("targetGear",gear)),smoothstep(.15,.83,float(telemetry.get("shiftProgress",.5))))
				_spin(node,entry.base,Vector3.BACK,-(slot-1.0)*TAU/float(data.get("selector_steps",6)))
			"manual_pair":
				# Single input shaft. Free wheels remain meshed at their own
				# ratios. Only the locked dog transmits torque to the output.
				var spin:=phase
				if data.get("driven",false):
					var number:=int(data.get("gear",data.get("gear_number",1)))
					spin=-phase*source_gear_ratios[number-1]
				_spin(node,entry.base,axis,spin)
			"manual_disc":
				_spin(node,entry.base,axis,phase)
			"manual_pressure","manual_flywheel":
				_spin(node,entry.base,axis,clutch_phase)
				if role=="manual_pressure" and telemetry.get("shifting",false):
					node.position.z-=.006*sin(PI*float(telemetry.get("shiftProgress",.5)))
			"dct": _dual_clutch_pose(entry,gear,telemetry)
			"dct_output": _spin(node,entry.base,axis,-output_phase)
			"gearshaft":
				if data.has("tooth_count"):
					_spin(node,entry.base,axis,phase*float(data.get("direction",1.0))*float(data.get("ratio",1.0)))
				elif data.has("gear_shaft_index"):
					var ratios: Array=data.get("stock_gear_ratios",source_gear_ratios)
					var ratio := -float(ratios[clampi(gear-1,0,ratios.size()-1)]) if int(data.gear_shaft_index)==1 and not ratios.is_empty() else 1.0
					_spin(node,entry.base,axis,-output_phase if (manual or fitted) and int(data.gear_shaft_index)==1 else phase*ratio)
				else:
					var output := output_phase if manual else phase * (0.38 + gear * 0.085)
					_spin(node, entry.base, Vector3.BACK, -phase if float(data.get("direction", 1)) < 0 else output)
			"clutch":
				var clutch_angle := clutch_phase if fitted else phase
				_spin(node,entry.base,axis,clutch_angle if bool(data.get("coupled_to_input",false)) else -phase)
				if fitted and telemetry.get("shifting",false):
					node.position.z += .004*sin(PI*float(telemetry.get("shiftProgress",.5)))
			"differential": _spin(node, entry.base, Vector3.RIGHT, wheel_phase if manual else phase * 0.35)
			"engagement": node.position.z += (selector - (float(telemetry.get("gearCount",6))+1)*.5) * 0.17
			"selector": _spin(node, entry.base, Vector3.BACK, (selector - 1) * 0.45)
			"suspension":
				var travel := sin(road_phase + float(data.get("phase", 0))) * 0.065 * load_value
				node.position.y += travel
				node.set_meta("native_travel", travel)
			"fixedMount": node.position.y -= float(node.get_parent().get_meta("native_travel", 0))
			"bellows":
				var travel := float(node.get_parent().get_meta("native_travel", 0))
				node.scale.y *= 1 - travel / 0.5
				node.position.y -= travel * 0.5
			"bellowsFold": node.position.y -= float(node.get_parent().get_meta("native_travel", 0)) * (entry.base.origin.y - 0.18) / 0.3
			"rocker":
				var travel := float(node.get_parent().get_meta("native_travel", 0))
				node.position.y -= travel
				_spin(node, entry.base, Vector3.BACK, travel * float(data.get("side", 1)) * 3)
			"axleBeam":
				var corners: Array=[]
				for child in node.get_parent().get_children():
					if child.has_meta("native_travel"): corners.append(child)
				if corners.size()>=2:
					var left:=float(corners[0].get_meta("native_travel",0))
					var right:=float(corners[1].get_meta("native_travel",0))
					node.position.y+=(left+right)/2
					_spin(node,entry.base,Vector3.BACK,atan2(right-left,float(data.get("track",1.5))))
			"link", "damperRod": _link(node, data, entry.base)
			"steering":
				if data.get("front", false): _spin(node, entry.base, Vector3.UP, sin(road_phase * 0.35) * 0.06 * minf(1, speed / 8))
			"wheel": _spin(node, entry.base, Vector3.RIGHT, wheel_phase)
			"dynoRoller": _spin(node, entry.base, Vector3.RIGHT, -wheel_phase * 0.34 / 0.135)
			"dynoBody": _spin(node, entry.base, Vector3.BACK, sin(phase * 2) * minf(1, rpm / 6000) * throttle * 0.0015)
			"brake": node.position.x += float(data.get("side", 1)) * brake * float(data.get("stroke", 0.012))
			"rack": node.position.x += sin(road_phase * 0.35) * 0.025 * minf(1, speed / 8)
		if not entry.materials.is_empty():
			var sensor := str(data.get("sensor", ""))
			var temperatures: Dictionary = telemetry.get("thermal", telemetry)
			var thresholds: Dictionary = spec.get("engineering", {}).get("thermal", {})
			var warm := float(thresholds.get("warm", {}).get(sensor, 10000))
			var hot := float(thresholds.get("hot", {}).get(sensor, 10001))
			var amount := clampf((float(temperatures.get(sensor, 25)) - warm) / maxf(1, hot - warm), 0, 1) if heat else 0.0
			var selected := engaged>0 and int(data.get("gear",0))==engaged
			var warming := 0.0
			if manual and heat and warm<10000:
				var air := float(telemetry.get("ambient",25))
				warming = .48*smoothstep(air,warm,float(temperatures.get(sensor,air)))
			for pair in entry.materials:
				var color: Color = pair[1]
				if warming>0: color=color.lerp(Color("ff9030"),warming)
				if selected: color=color.lerp(Color("beff44"),.88)
				pair[0].albedo_color = color.lerp(Color(1, 0.12, 0.025), amount * 0.87)
	for belt in belt_drives:
		if belt.node.is_visible_in_tree() and belt.phase != phase:
			_drive_belt(belt,phase)
	if not native_binding.is_empty():
		VehicleGeometry.fixture_pose(native_binding,telemetry,delta,road_phase,running,reduced_motion)
		# The corner solver restores pad transforms before applying their stroke.
		# Apply the separation afterwards, relative to the measured pad position.
		if exploded:
			for pad in native_binding.pads:
				if pad.node.has_meta("bench_slot") and pad.node.has_meta("explosion"):
					pad.node.position += _vector(pad.node.get_meta("explosion"))
		for entry in animated:
			if entry.data.get("motion","")=="dynoRoller":
				_spin(entry.node,entry.base,Vector3.RIGHT,-float(native_binding.corners.fl.phase)*float(native_binding.geometry.wheel_radius)/maxf(0.01,float(entry.data.get("rollerRadius",0.135))))

# Sample the actual outer edge in belt-local space once. The two S1
# drives use convex wraps with no idler inside a span. Painted index
# lines on the rubber then follow crank travel with no per-link nodes.
func _bind_belt(mesh: MeshInstance3D, radius: float) -> void:
	var marks := mesh.get_node_or_null("BeltIndices") as MultiMeshInstance3D
	if not marks:
		marks = MultiMeshInstance3D.new()
		marks.name = "BeltIndices"
		marks.layers = mesh.layers
		marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.add_child(marks)
	var points := PackedVector2Array()
	for vertex in mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		points.append(Vector2(vertex.x,vertex.y))
	var path := Curve2D.new()
	path.bake_interval = .001
	var hull := Geometry2D.convex_hull(points)
	if hull.size() < 4: return
	if Geometry2D.is_polygon_clockwise(hull): hull.reverse()
	for point in hull: path.add_point(point)
	var ink := StandardMaterial3D.new()
	ink.vertex_color_use_as_albedo = true
	ink.roughness = .74
	var stripe := BoxMesh.new()
	stripe.size = Vector3(.0026,.0047,mesh.get_aabb().size.z+.0005)
	stripe.material = ink
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = stripe
	batch.instance_count = 16
	for i in batch.instance_count:
		batch.set_instance_color(i,Color("d6b35d") if i % 4 == 0 else Color("555962"))
	marks.multimesh = batch
	belt_drives.append({"node":marks,"path":path,"radius":radius,"phase":-1.0})

static func _drive_belt(belt: Dictionary, angle: float) -> void:
	var path: Curve2D = belt.path
	var batch: MultiMesh = belt.node.multimesh
	belt.phase = angle
	for i in batch.instance_count:
		var distance := angle * float(belt.radius) + path.get_baked_length() * i / batch.instance_count
		batch.set_instance_transform(i,_belt_mark(path,distance))

static func _belt_mark(path: Curve2D, distance: float) -> Transform3D:
	var length := path.get_baked_length()
	var a := path.sample_baked(fposmod(distance - .001,length))
	var b := path.sample_baked(fposmod(distance + .001,length))
	var tangent := (b - a).normalized()
	var xy := (a + b) * .5 + Vector2(-tangent.y,tangent.x) * .002
	return Transform3D(Basis(Vector3.BACK,tangent.angle()),Vector3(xy.x,xy.y,0))

# Solve wrist-pin height from the fixed length of the conrod. Its forged
# eyes sit at ±length/2 on the local Y axis. The crank rotates about +Z.
static func _slider_crank(node: Node3D, base: Transform3D, data: Dictionary, angle: float) -> void:
	var radius := float(data.crank_radius)
	var length_m := float(data.rod_length)
	var x := -radius * sin(angle)
	var y := radius * cos(angle)
	var rise := y + sqrt(maxf(0.0, length_m * length_m - x * x)) - length_m
	var bank := float(data.get("bank",0.0))
	if data.motion == "connectingRod":
		node.position += Vector3(x, y + rise, 0).rotated(Vector3.BACK,bank) * 0.5
		_spin(node, base, Vector3.BACK, asin(x / length_m))
	else:
		node.position += Vector3.UP.rotated(Vector3.BACK,bank) * rise

static func _vector(value: Array) -> Vector3:
	return Vector3(value[0], value[1], value[2]) if value.size() >= 3 else Vector3.ZERO

static func _spin(node: Node3D, base: Transform3D, axis: Vector3, angle: float) -> void:
	node.basis = Basis(Quaternion(axis, angle)) * base.basis

static func _link(node: Node3D, data: Dictionary, base: Transform3D) -> void:
	var first = data.get("linkStart", data.get("damperLower"))
	var second = data.get("linkEnd", data.get("damperUpper"))
	if not first is Array or not second is Array:
		return
	var a := _vector(first)
	var b := _vector(second)
	b.y -= float(node.get_parent().get_meta("native_travel", 0))
	var direction := b - a
	var length_value := maxf(0.001, direction.length())
	node.basis = Basis(Quaternion(Vector3.UP, direction / length_value)) * Basis.from_scale(base.basis.get_scale())
	node.position = a if data.get("linkAtStart", false) else (a + b) / 2
	if not data.get("linkRigid", false): node.scale.y *= length_value / maxf(0.001, float(data.get("linkLength", length_value)))
