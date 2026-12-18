extends RefCounted
## A kit is kept for one open workshop. It contains shared mesh resources,
## never live nodes or material overrides from the previous test.
const Geometry = preload("res://scripts/presentation/vehicle_geometry.gd")
const Motion = preload("res://scripts/presentation/assembly_motion.gd")
const WHEELBASE := {
	"aurora": [2.50,1.545,1.545,.330],
	"veloce": [2.70,1.580,1.560,.350],
	"apex-gt": [2.68,1.76,1.76,.360],
	"stratos": [2.48,1.42,1.43,.340],
	"volt": [2.78,1.64,1.64,.350],
	"cinder": [2.84,1.58,1.56,.370],
	"kerbside": [2.46,1.520,1.540,.380],
	"nord": [2.72,1.580,1.580,.340],
	"pinnacle": [2.62,1.680,1.670,.370],
	"tempest": [2.55,1.760,1.780,.360],
}
var slots := {}
var loaded_car := ""

func _load_kit(car: String) -> void:
	if car == loaded_car: return
	slots.clear()
	var packed := load("res://assets/assemblies/%s/bench-detail.glb" % car) as PackedScene
	if not packed: return
	var source := packed.instantiate() as Node3D
	for piece: MeshInstance3D in source.find_children("*","MeshInstance3D",true,false):
		var data: Dictionary = piece.get_meta("extras",{})
		if not data.has("bench_slot"): continue
		var slot: String = data.bench_slot
		if not slots.has(slot): slots[slot] = []
		slots[slot].append({"mesh":piece.mesh, "name":piece.name, "data":data,
			"base":Geometry._relative(piece,source)})
	source.free()
	loaded_car = car

func _mount(slot: String, parent: Node3D, components: Dictionary, right := false) -> void:
	for part in slots.get(slot,[]):
		var data: Dictionary = part.data.duplicate(true)
		if data.has("shop_tier") and int(data.shop_tier) != clampi(int(components.get(data.componentCategory,0)),0,2):
			continue
		if data.has("package_tier") and int(data.package_tier) != clampi(int(components.get(data.componentCategory,0)),0,3):
			continue
		var piece := MeshInstance3D.new()
		piece.name = part.name
		piece.mesh = part.mesh
		piece.transform = part.base
		if slot=="Piston": piece.rotate_z(float(parent.get_meta("extras",{}).get("bank",0)))
		piece.layers = 2
		if right:
			# Turn the complete corner outwards without reflecting its winding.
			piece.rotate_z(PI)
			if data.has("side"): data.side = -data.side
			if data.has("explosion"):
				data.explosion[0] *= -1
				data.explosion[1] *= -1
		piece.set_meta("extras",data)
		parent.add_child(piece)

func build(car: String, section: String, components: Dictionary, sample := "") -> Node3D:
	if car not in WHEELBASE: return null
	if section=="vehicle" and sample in ["tyres","aero"]:
		_load_kit(car)
		var exhibit := Node3D.new()
		exhibit.name="Package"
		_mount("Tyre" if sample=="tyres" else "Wing",exhibit,components)
		return exhibit
	if section not in ["engine","gearing","suspension","chassis","brakes"]: return null
	_load_kit(car)
	if slots.is_empty(): return null
	var supplement := (section in ["engine","suspension","chassis"] and car not in ["nord","tempest","pinnacle","kerbside","cinder","volt","stratos","apex-gt"]) or (section=="gearing" and car=="aurora")
	var model: Node3D
	if supplement:
		var original := load("res://assets/assemblies/%s/%s.glb" % [car,section]) as PackedScene
		model = original.instantiate()
		Motion.install_components(model,car,section,components)
		if car=="veloce" and section=="engine":
			# The new split-pin crank and paired cams replace the schematic
			# train. Remove the old covers' bolts together with their coils.
			for pattern in ["V6-bank-*-internals","V6-cutaway-train","Cover-bolt*","Ignition-coil*"]:
				for old in model.find_children(pattern,"Node3D",true,false): old.free()
			for part in model.find_children("Intake-plenum*","MeshInstance3D",true,false):
				var data: Dictionary=part.get_meta("extras",{}).duplicate(true)
				data.cutawayOpacity=.14
				part.set_meta("extras",data)
	else:
		model=Node3D.new()
		model.name=section
	var datum := Node3D.new()
	datum.name = "BenchDatum"
	model.add_child(datum)
	if section=="engine":
		_mount("Motor",model,components)
		for piston in model.find_children("*","MeshInstance3D",true,false):
			if piston.get_meta("extras",{}).get("motion")=="piston":
				_mount("Piston",piston,components)
	elif section=="gearing":
		_mount("Box",model,components)
		for hub in model.find_children("DogRing*","MeshInstance3D",true,false):
			if hub.get_meta("extras",{}).get("driven",false):
				_mount("DriveCone",hub,components)
	else:
		if section!="brakes": _mount("Ride",model,components)
		if section=="chassis": _mount("Frame",model,components)
		if not supplement: model.set_meta("vehicle_geometry",_fixture(car))
		var centers := Geometry.expected_centers(Geometry.resolve(model,{}))
		for tag in Geometry.TAGS:
			var corner := model.find_child("wheel_"+tag,true,false) as Node3D
			if not corner:
				corner=Node3D.new()
				corner.name="wheel_"+tag
				corner.position=centers[tag]
				model.add_child(corner)
			else:
				# Links live under the sprung frame. Replace only the old hub,
				# brake and rotor meshes; keep their original steering pivot.
				for child in corner.get_children(): child.free()
			var spin := Node3D.new()
			spin.name = "wheel_spin_"+tag
			corner.add_child(spin)
			var axle := "F" if tag.begins_with("f") else "R"
			_mount("Hub"+tag,corner,components)
			_mount("Rotor"+axle,spin,components,tag.ends_with("r"))
			_mount("Clamp"+axle,corner,components,tag.ends_with("r"))
	return model

static func _fixture(car: String) -> Dictionary:
	var d: Array = WHEELBASE[car]
	var rig := {"wheelbase":d[0],"track":d[1],"rear_track":d[2],"wheel_center_y":d[3],"wheel_radius":d[3],"axles_z":[d[0]*.5,-d[0]*.5]}
	if car in ["tempest","pinnacle","cinder","volt","apex-gt"]:
		# Match bench_art.wishbone_axle, including unequal front/rear track.
		rig.corners={}
		rig.steering_hardpoints={}
		for tag in Geometry.TAGS:
			var s:=1.0 if tag.ends_with("l") else -1.0
			var z:float=d[0]*(.5 if tag.begins_with("f") else -.5)
			var x:float=(float(d[1 if z>0 else 2])*.5-.094)*s
			rig.corners[tag]={"ball_joint":[x,.27,z],"arm_front_mount":[.38*s,.27,z+.16],"arm_rear_mount":[.38*s,.27,z-.16]}
			if z>0:
				rig.steering_hardpoints[tag]={"hub":[d[1]*.5*s,d[3],z],"inner":[.353*s,d[3]+.004,z-.119],"outer":[x,d[3]+.004,z-.119],"length":absf(x)-.353}
		return rig
	if car not in ["nord","kerbside","stratos"]: return rig
	# Coordinates in metres, matching the pickups in bench_art.strut_axle.
	rig.corners={}
	rig.steering_hardpoints={}
	for tag in Geometry.TAGS:
		var s := 1.0 if tag.ends_with("l") else -1.0
		var z:float=d[0]*(.5 if tag.begins_with("f") else -.5)
		var x:float=d[1 if z>0 else 2]*.5-.094
		var h:float=d[3]-.08
		rig.corners[tag]={"ball_joint":[x*s,h,z],"arm_front_mount":[.36*s,h,z+.16],"arm_rear_mount":[.36*s,h,z-.16]}
		if z>0:
			rig.steering_hardpoints[tag]={"hub":[d[1]*.5*s,d[3],z],"inner":[.332*s,h+.084,z-.116],"outer":[x*s,h+.084,z-.116],"length":x-.332}
	return rig

static func details(car: String,section: String,original: Dictionary) -> Array:
	if car not in WHEELBASE: return []
	if section=="brakes":
		var k:float={"aurora":.153,"veloce":.167,"nord":.156,"volt":.161,"cinder":.161,"kerbside":.136,"stratos":.147,"apex-gt":.158,"tempest":.18,"pinnacle":.181}[car]
		return [
			["Передний суппорт","wheel_fl",Vector3(.028,.006,-k),Vector3(.95,.43,-.64),.59,false],
			["Диск и ступица","wheel_fl",Vector3(.03,0,0),Vector3(1,.27,.54),1.18,false],
			["Задний тормоз","wheel_rl",Vector3(0,0,-.045),Vector3(.93,.43,-.45),.97,false],
			["Воздуховод","wheel_fl",Vector3(-.06,.02,.127),Vector3(-.51,.49,1),.68,false]]
	if car=="volt":
		if section=="engine":
			return [
				["Ротор и статор","BenchDatum",Vector3(0,.35,.209),Vector3(.46,.79,.53),1.18,true],
				["Задний электромотор","BenchDatum",Vector3(0,.35,-.209),Vector3(-1,.68,-.18),1.30,false,true],
				["Силовые ключи инвертора","BenchDatum",Vector3(0,.59,.19),Vector3(.26,1,.29),.98,false],
				["Фазные кабели","BenchDatum",Vector3(-.23,.46,.19),Vector3(-1,.43,.58),.89,false,true],
				["Контур охлаждения","BenchDatum",Vector3(0,.36,-.46),Vector3(.25,.36,-1),1.34,false]]
		if section=="gearing":
			return [
				["Редуктор","BenchDatum",Vector3(.048,.37,0),Vector3(.28,.65,-1),1.24,false],
				["Промежуточный вал","BenchDatum",Vector3(0,.39,0),Vector3(.28,1,.43),.91,false],
				["Выходной вал","BenchDatum",Vector3(.150,.38,.102),Vector3(.44,.48,1),.83,false]]
	if car=="aurora":return original.get(section,[])
	if section=="engine":
		if car=="apex-gt":
			return [
				["Поршни и коленвал V8","BenchDatum",Vector3(0,.485,0),Vector3(-.84,.64,-.32),1.55,true],
				["Две турбины","BenchDatum",Vector3(0,.424,-.48),Vector3(-.15,.66,-1),2.18,false,true],
				["Крыльчатка компрессора","BenchDatum",Vector3(.488,.365,-.445),Vector3(.34,-.16,1),.54,false,true],
				["Охлаждение наддува","BenchDatum",Vector3(.35,.642,-.23),Vector3(1,.71,.12),1.28,false],
				["Распредвалы и клапаны","BenchDatum",Vector3(.19,.616,0),Vector3(.59,.8,.23),1.1,true],
				["Радиатор","BenchDatum",Vector3(0,.44,.47),Vector3(.24,.22,1),1.41,false]]
		if car=="cinder":
			return [
				["Коленвал и поршни V8","BenchDatum",Vector3(0,.485,0),Vector3(-.9,.68,-.34),1.58,true],
				["Четыре дроссельные заслонки","BenchDatum",Vector3(0,.78,0),Vector3(-.18,1.,-.12),.86,false],
				["Распредвалы и клапаны","BenchDatum",Vector3(.191,.616,0),Vector3(.56,.82,.22),1.1,true],
				["Выпускной коллектор","BenchDatum",Vector3(.34,.418,-.08),Vector3(1,.4,-.54),1.31,false],
				["Радиатор","BenchDatum",Vector3(0,.44,.47),Vector3(.24,.22,1),1.41,false]]
		if car=="stratos":
			return [
				["Оппозитная шестёрка","BenchDatum",Vector3(0,.415,0),Vector3(-.2,1,-.38),1.52,true],
				["Шесть впускных раструбов","BenchDatum",Vector3(0,.596,0),Vector3(.32,.94,-.4),1.10,false,true],
				["Распредвалы и клапаны","BenchDatum",Vector3(.228,.415,0),Vector3(1,.51,.25),.94,true],
				["Выпускные коллекторы","BenchDatum",Vector3(.076,.240,-.054),Vector3(.23,-.76,-.55),1.28,false],
				["Радиатор","BenchDatum",Vector3(0,.44,.47),Vector3(.24,.22,1),1.41,false]]
		if car=="kerbside":
			return [
				["Оппозитные поршни","BenchDatum",Vector3(0,.415,0),Vector3(-.2,1,-.38),1.46,true],
				["Турбина","BenchDatum",Vector3(.28,.62,.20),Vector3(.42,.48,1),.68,false,true],
				["Распредвалы и клапаны","BenchDatum",Vector3(.228,.415,0),Vector3(1,.51,.25),.94,true],
				["Интеркулер","BenchDatum",Vector3(0,.67,0),Vector3(.35,.8,.42),1.24,false,true],
				["Радиатор","BenchDatum",Vector3(0,.44,.47),Vector3(.24,.22,1),1.41,false]]
		if car=="pinnacle":
			return [
				["Коленвал и поршни","BenchDatum",Vector3(0,.485,0),Vector3(-1,.35,-.32),1.83,true],
				["12 дросселей","BenchDatum",Vector3(0,.735,0),Vector3(-.69,1.24,-.31),1.43,false],
				["Распредвалы и клапаны","BenchDatum",Vector3(.145,.65,0),Vector3(.46,.93,.28),1.33,true],
				["Выпускной коллектор","BenchDatum",Vector3(.354,.47,-.16),Vector3(1,.51,-.63),1.54,false],
				["Радиатор","BenchDatum",Vector3(0,.44,.47),Vector3(.24,.22,1),1.41,false]]
		if car=="tempest":
			return [
				["Коленвал и поршни","BenchDatum",Vector3(0,.485,0),Vector3(-1,.34,-.38),1.69,true],
				["Впуск V10","BenchDatum",Vector3(0,.71,0),Vector3(-.69,.99,-.35),1.24,false],
				["Распредвалы","BenchDatum",Vector3(.158,.64,0),Vector3(.42,.91,.46),1.17,true],
				["Радиатор","BenchDatum",Vector3(0,.44,.47),Vector3(.24,.22,1),1.41,false]]
		if car=="nord":
			return [
				["Поршни и коленвал","BenchDatum",Vector3(0,.468,0),Vector3(-1,.19,-.36),1.58,true],
				["Турбина","BenchDatum",Vector3(.267,.462,.152),Vector3(.72,.49,1),.67,false],
				["Привод ГРМ","BenchDatum",Vector3(0,.524,.31),Vector3(.24,.22,1),1.34,true]]
		return [
			["Ряды цилиндров","V6-30TT",Vector3(0,.498,1.36),Vector3(.48,.6,-1),1.61,true],
			["Правая турбина","V6-30TT",Vector3(-.4,.47,1.435),Vector3(-1,.35,.32),.58,false],
			["Привод ГРМ","V6-30TT",Vector3(0,.553,1.635),Vector3(.46,.51,1),1.41,true]]
	if section=="gearing":
		if car in ["stratos","apex-gt"]:
			return [
				["Шестерни","BenchDatum",Vector3(0,.37,-.07),Vector3(-.42,1,-.28),1.32,true],
				["Сцепление","BenchDatum",Vector3(-.052,.37,.271),Vector3(.81,.51,.51),.94,false],
				["Барабан и вилки","BenchDatum",Vector3(-.016,.456,-.09),Vector3(-.31,.91,-.22),.93,true]]
		return [
			["Шестерни","BenchDatum",Vector3(0,.37,-.07),Vector3(-.42,1,-.28),1.32,false],
			["Сцепление" if car in ["pinnacle","kerbside","cinder"] else "Двойное сцепление","BenchDatum",Vector3(-.052,.37,.271),Vector3(.81,.51,.51),.94,false],
			["Вилки переключения","BenchDatum",Vector3(.053,.413,-.07),Vector3(.81,.52,-.22),.78,false]]
	if section in ["suspension","chassis"]:
		var views := [
			["Передняя стойка","wheel_fl",Vector3(-.19,.158,0),Vector3(.32,.43,-1),1.77,false],
			["Задние рычаги","wheel_rl",Vector3(-.22,.065,0),Vector3(-.42,.66,1),1.51,false]]
		if car in ["tempest","pinnacle","kerbside","cinder","volt","stratos","apex-gt"]: views.append(["Задние полуоси","wheel_rl",Vector3(-.69,0,0),Vector3(.39,.52,-1),1.78,false])
		if car=="volt":
			views.append(["Передний привод","wheel_fl",Vector3(-.65,.042,0),Vector3(.33,.80,1),1.8,false])
			if section=="chassis":views.append(["Батарея и шины питания","BenchDatum",Vector3(0,.28,0),Vector3(-.16,1,.22),3.12,false])
		if car=="apex-gt":
			views[0]=["Передний толкатель","wheel_fl",Vector3(-.374,.129,0),Vector3(-.14,.48,1),1.57,false]
			views[1]=["Задняя тяга","wheel_rl",Vector3(-.414,-.077,.082),Vector3(-.33,-.46,1),1.57,false]
			views.append(["Амортизаторы","wheel_fl",Vector3(-.88,.251,0),Vector3(-.13,1,.42),2.16,false])
		if car in ["stratos","apex-gt"]: views.append(["Рулевая рейка","wheel_fl",Vector3(-.52,0,-.116),Vector3(-.09,.64,-1),1.65,false])
		if car in ["nord","kerbside"]: views.append(["Привод и рейка","wheel_fl",Vector3(-.52,0,-.06),Vector3(-.09,.64,-1),1.72,false])
		return views
	return []
