extends SceneTree

const ROOT = "res://assets/assemblies"
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _counts(root: Node3D) -> Dictionary:
	var counts := {}
	for node in root.find_children("*","Node3D",true,false):
		var extras: Dictionary = node.get_meta("extras",{})
		if extras.has("componentCategory"):
			var key := "%s/%d" % [extras.componentCategory,int(extras.get("componentTier",0))]
			counts[key] = int(counts.get(key,0)) + 1
	return counts

func _check_component(car: String, section: String, category: String, tier: int) -> void:
	var path := "%s/%s/%s" % [ROOT,car,section]
	var stock: Node3D = (load(path+".glb") as PackedScene).instantiate()
	var variant: Node3D = (load(path+"-tier%d.glb" % tier) as PackedScene).instantiate()
	var expected := _counts(stock)
	var upgraded := _counts(variant)
	var key := "%s/%d" % [category,tier]
	expected.erase(category+"/0")
	for variant_key in upgraded:
		if variant_key.begins_with(category+"/"):
			expected[variant_key] = upgraded[variant_key]
	var motion := load("res://scripts/presentation/assembly_motion.gd")
	motion.install_components(stock,car,section,{category:tier})
	var installed := _counts(stock)
	if installed != expected or expected.get(key,0) == 0:
		failures += 1
		push_error("%s %s %s: expected %s, got %s" % [car,section,category,expected,installed])
	root.add_child(stock)
	var animator = motion.new()
	animator.configure(stock)
	animator.apply(0.04,{"rpm":4000,"throttle":0.8},true)
	animator.apply(0.0,{},false,true)
	stock.free()
	variant.free()

func _run() -> void:
	for car in ["aurora","veloce"]:
		_check_component(car,"engine","cooling",2)
		_check_component(car,"engine","induction",1)
		_check_component(car,"engine","internals",2)
		_check_component(car,"gearing","clutch",1)
		_check_component(car,"suspension","dampers",1)
		_check_component(car,"brakes","brakeCooling",2)
	print("APEX_MIXED_COMPONENTS: 12 cases, ",failures," failures")
	quit(failures)
