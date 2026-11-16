extends SceneTree

class WorldFixture extends Node3D:
	var working := false
	var exploded := false
	var current_model: Node3D
	func show_assembly(_id: String, _section: String) -> void:
		if is_instance_valid(current_model): current_model.free()
		current_model=Node3D.new()
		add_child(current_model)
	func view(_mode: String) -> void: pass

class AppFixture extends Node:
	var catalog: Dictionary
	var profile
	var career
	var world: Node3D
	var selected_car := "aurora"
	var track_id := "apex-park"
	var active_event := {}
	var settings := {"reduced_motion":false}
	var weekend := {"locked":false}
	var workshop_section := "engine"
	var wallet := Label.new()
	var notifications: Array = []
	func car() -> Dictionary: return catalog.cars[0]
	func track() -> Dictionary: return catalog.tracks[0]
	func notify(message: String) -> void: notifications.append(message)
	func show_screen(_name: String) -> void: pass
	func _start_race() -> void: pass
	func _start_engineering_practice() -> void: pass
	func dialog(_title: String, content: Control) -> void: add_child(content)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var fixture := AppFixture.new()
	root.add_child(fixture)
	fixture.catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	fixture.profile=load("res://scripts/domain/native_profile.gd").new(fixture.catalog)
	fixture.profile.path="user://asset-validation/workshop-fixture.json"
	fixture.profile.data.credits=100000
	fixture.career=load("res://scripts/domain/native_career.gd").new(fixture.catalog,fixture.profile.data)
	fixture.world=WorldFixture.new()
	fixture.add_child(fixture.world)
	fixture.add_child(fixture.wallet)
	var workshop=load("res://scripts/presentation/workshop_screen.gd").new()
	fixture.add_child(workshop)
	workshop.build(fixture)
	assert(workshop.find_children("*","HSlider",true,false).size()>0)
	workshop._queue_value("ecu",0.9)
	workshop._flush_pending()
	assert(is_equal_approx(fixture.career.active_setup("aurora").values.ecu,0.9))
	workshop._undo()
	assert(is_equal_approx(fixture.career.active_setup("aurora").values.ecu,1.0))
	workshop._redo()
	assert(is_equal_approx(fixture.career.active_setup("aurora").values.ecu,0.9))
	var before: float=fixture.profile.data.credits
	var quote: Dictionary=fixture.career.component_status("aurora","cooling",1)
	workshop._buy_component("cooling",1)
	assert(fixture.profile.data.credits==before-quote.price)
	workshop._buy_component("cooling",1)
	assert(fixture.profile.data.credits==before-quote.price,"duplicate purchase cannot charge credits")
	workshop._install_component("cooling",1)
	assert(fixture.career.active_setup("aurora").components.cooling==1)
	assert(fixture.profile.data.credits==before-quote.price,"owned hardware installs free")
	fixture.weekend.locked=true
	var blocked: Dictionary=workshop.setup.duplicate(true)
	blocked.values.ecu=0.8
	assert(not workshop._commit(blocked),"closed park blocks power changes")
	var allowed: Dictionary=workshop.setup.duplicate(true)
	allowed.values.tc=0.5
	assert(workshop._commit(allowed),"closed park allows traction control")
	fixture.weekend.locked=false
	for section in ["engine","gearing","suspension","chassis","brakes","vehicle"]:
		workshop._select_section(section)
		for tab in ["settings","parts","saved","inspection"]: workshop._select_tab(tab)
	workshop._toggle_bench()
	for step in 120: workshop._process(1.0/60.0)
	assert(workshop.bench.elapsed>1.9 and workshop.bench.samples.size()>1)
	workshop._toggle_bench()
	var paused: float=workshop.bench.elapsed
	workshop._process(0.5)
	assert(workshop.bench.elapsed==paused,"paused bench cannot consume test time")
	print("APEX_WORKSHOP_SMOKE settings, undo/redo, one-time purchase, free install, closed park, all sections/tabs, live bench passed")
	fixture.free()
	quit(0)
