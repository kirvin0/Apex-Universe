extends RefCounted
## Schematic animation follows exported mechanism roles and stable local pivots.
const VehicleGeometry = preload("res://scripts/presentation/vehicle_geometry.gd")
var root: Node3D
var spec: Dictionary
var entries: Array = []
var phase := 0.0
var wheel_phase := 0.0
var road_phase := 0.0
var fan_phase := 0.0
var native_binding: Dictionary = {}
var source_gear_ratios: Array = []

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

func configure(model: Node3D, car: Dictionary = {}) -> void:
	root = model
	spec = car
	entries.clear()
	phase = 0.0
	wheel_phase = 0.0
	road_phase = 0.0
	native_binding.clear()
	source_gear_ratios.clear()
	for node in [root] + root.find_children("*", "Node3D", true, false):
		var data: Dictionary = node.get_meta("extras", {}).duplicate(true)
		for key in data:
			node.set_meta(key, data[key])
		var materials: Array = []
		if node is MeshInstance3D and data.has("sensor"):
			for surface in node.mesh.get_surface_count():
				var material = node.get_active_material(surface)
				if material is StandardMaterial3D:
					var own = material.duplicate()
					node.set_surface_override_material(surface, own)
					materials.append([own, own.albedo_color])
		entries.append({"node":node,"base":node.transform,"data":data,"materials":materials})
	var binding := VehicleGeometry.bind(model,car)
	if binding.geometry.authored: native_binding=binding
	var gears: Array=entries.filter(func(entry):return entry.data.has("tooth_count") and int(entry.data.get("gear_shaft_index",0))==1)
	gears.sort_custom(func(a,b):return VehicleGeometry._relative(a.node,model).origin.z<VehicleGeometry._relative(b.node,model).origin.z)
	for gear in gears: source_gear_ratios.append(float(gear.data.get("ratio",1.0)))

func apply(delta: float, telemetry: Dictionary = {}, running: bool = false, exploded: bool = false, heat: bool = false, reduced_motion: bool = false, working_view: bool = false) -> void:
	if not is_instance_valid(root):
		return
	var rpm := clampf(float(telemetry.get("rpm", 0)), 0, 24000)
	var throttle := clampf(float(telemetry.get("throttle", 0)), 0, 1)
	var brake := clampf(float(telemetry.get("brake", 0)), 0, 1)
	var speed := absf(float(telemetry.get("speedKmh", 0)))
	var gear := int(telemetry.get("gear", 1))
	var load_value := clampf(float(telemetry.get("roadLoad", 0)), 0, 2)
	if running and not reduced_motion:
		var step := clampf(delta, 0, 0.05)
		phase = fmod(phase + step * clampf(rpm / 950, 0, 9), TAU * 2)
		wheel_phase = fmod(wheel_phase + step * clampf(speed / 18, 0, 9), TAU)
		road_phase = float(telemetry.get("suspensionPhase", road_phase + step * (2 + speed / 40)))
		fan_phase = fmod(fan_phase + step * (2 + clampf((float(telemetry.get("coolant", 25)) - 70) / 10, 0, 5)), TAU)
	for entry in entries:
		var node: Node3D = entry.node
		if not is_instance_valid(node):
			continue
		var data: Dictionary = entry.data
		node.transform = entry.base
		if exploded and data.get("explosion") is Array:
			node.position += _vector(data.explosion)
		var reveal = data.get("revealAt")
		node.visible = bool(data.get("source_visible", true)) if reveal == null else running or working_view or exploded
		# Compatibility ignores instance transparency. Hide the authored covers
		# for the cutaway and keep them visible as separate parts in exploded view.
		if node is GeometryInstance3D and data.has("cutawayOpacity") and (running or working_view) and not exploded:
			node.visible = false
		var role := str(data.get("motion", ""))
		var p := phase + float(data.get("phase", 0))
		var axis := Vector3.BACK if data.get("axis", "z") == "z" else Vector3.RIGHT if data.get("axis") == "x" else Vector3.UP
		if data.get("axis_vector") is Array:
			var authored_axis := _vector(data.axis_vector)
			if authored_axis.length_squared()>0.00000001: axis=authored_axis.normalized()
		match role:
			"shaft": _spin(node, entry.base, axis, p * float(data.get("ratio", 1)))
			"fan": _spin(node, entry.base, Vector3.BACK, fan_phase)
			"turbo": _spin(node, entry.base, Vector3.BACK, p * (1.4 + throttle))
			"piston":
				var lateral := sin(p) * 0.055
				node.position.y += cos(p) * 0.055 + sqrt(0.23 * 0.23 - lateral * lateral) - 0.23
			"connectingRod":
				var lateral := -sin(p) * 0.055
				node.position.x += lateral / 2
				_spin(node, entry.base, Vector3.BACK, asin(lateral / 0.23))
			"valve": node.position.y -= maxf(0, sin(p * 0.5)) * 0.035
			"throttle": _spin(node, entry.base, Vector3.UP, throttle * PI * 0.47)
			"gearshaft":
				if data.has("tooth_count"):
					_spin(node,entry.base,axis,phase*float(data.get("direction",1.0))*float(data.get("ratio",1.0)))
				elif data.has("gear_shaft_index"):
					var ratios: Array=data.get("stock_gear_ratios",source_gear_ratios)
					var ratio := -float(ratios[clampi(gear-1,0,ratios.size()-1)]) if int(data.gear_shaft_index)==1 and not ratios.is_empty() else 1.0
					_spin(node,entry.base,axis,phase*ratio)
				else:
					_spin(node, entry.base, Vector3.BACK, -phase if float(data.get("direction", 1)) < 0 else phase * (0.38 + gear * 0.085))
			"clutch": _spin(node, entry.base, axis, phase if bool(data.get("coupled_to_input",false)) else -phase)
			"differential": _spin(node, entry.base, Vector3.RIGHT, phase * 0.35)
			"engagement": node.position.z += (gear - 3.5) * 0.17
			"selector": _spin(node, entry.base, Vector3.BACK, (gear - 1) * 0.45)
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
			for pair in entry.materials:
				pair[0].albedo_color = pair[1].lerp(Color(1, 0.12, 0.025), amount * 0.87)
	if not native_binding.is_empty():
		VehicleGeometry.fixture_pose(native_binding,telemetry,delta,road_phase,running,reduced_motion)
		for entry in entries:
			if entry.data.get("motion","")=="dynoRoller":
				_spin(entry.node,entry.base,Vector3.RIGHT,-float(native_binding.corners.fl.phase)*float(native_binding.geometry.wheel_radius)/maxf(0.01,float(entry.data.get("rollerRadius",0.135))))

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
