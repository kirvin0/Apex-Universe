extends SceneTree
## Validate imported player scenes and per-instance finishes. No save,
## equipment unlock or online service is required for this graphics check.
const Models=preload("res://scripts/roam/convoy_models.gd")
const View=preload("res://scripts/presentation/race_view.gd")
const Race=preload("res://scripts/driving/native_race.gd")
const Car=preload("res://scripts/driving/native_vehicle.gd")
const ExtraRims={"nord":"NR03RimL","veloce":"GT02RimL","tempest":"TX04RimL","pinnacle":"PV05RimL","kerbside":"KT06RimL","cinder":"CN07RimL","volt":"VE08RimL","stratos":"SR09RimL","apex-gt":"GT10RimL"}

var checks:=0
var failures:=0
func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func _initialize():
	call_deferred("_run")

func _run():
	var app=load("res://scripts/app.gd").new()
	# The fixture never enters App._ready(). Still release both offline helpers
	# with the stub instead of leaving their Node and Thread refs unparented.
	app.add_child(app.updates)
	app.add_child(app.pilot_cloud)
	app.add_child(app.social)
	app.catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	app.settings={"quality":"medium","paints":{"nord":7}}
	var view=View.new()
	view.app=app
	view.set_process(false)
	root.add_child(view)
	view.sim=Race.create(app.catalog.cars[0],app.catalog.tracks[0],{"opponents":0})
	var models:=Models.new()
	# The catalogue is prepared while the loading card is visible in the
	# actual free-drive view. A headless test has no frames to present.
	var valley=load("res://scripts/roam/free_drive_view.gd").new()
	valley.add_child(valley.atmosphere)
	valley.app=app
	await models.prepare(valley)
	valley.free()
	check(models.held.size()>=app.catalog.cars.size(),"Cached online catalogue")
	for spec in app.catalog.cars:
		var human=Car.new(spec,view.sim.track)
		human.remote=true
		human.online_driver=true
		human.paint_index=1
		var ai=Car.new(spec,view.sim.track)
		check(view._car_scene(ai).ends_with("-race.glb"),"AI still has the compact body "+spec.id)
		var i:int=view.car_nodes.size()
		view._append_car(human,i)
		var part=view.car_nodes[i].get_child(0)
		var rig=view.wheel_nodes[i]
		check(part.scene_file_path.ends_with(spec.id+"-player.glb"),"Real remote driver mesh "+spec.id)
		check(not rig.shell_paints.is_empty(),"Repaintable body "+spec.id)
		check(rig.render_batch.is_empty(),"No synchronous rig merging on join "+spec.id)
		var studio=preload("res://scripts/presentation/livery.gd")
		var film:=studio.unpack(0) as Dictionary
		film.merge({"side":36,"hood":21,"number":83,"bands":3,"brand":1,"plate":1,"faces":2},true)
		human.style_index=studio.pack(Vector4i(13,5,2,2),film)
		view._update_paint(human,rig,1)
		check(rig.film_state.groups.size()>=2,"Split authored batches on "+spec.id)
		check(rig.shell_paints[0].get_shader_parameter("film_number").w==81.,"Remote number "+spec.id)
		for pair in rig.film_state.groups:
			check(not pair[0].visible,"No stock duplicate on "+spec.id)
			for role in pair[1]:
				if role not in ["Metal","Base"]:check(not pair[1][role].visible,"Hide "+role+" "+spec.id)
		human.style_index=0
		view._update_paint(human,rig,1)
		for pair in rig.film_state.groups:
			check(pair[0].visible==pair[2],"Restore stock visibility "+spec.id)
			for layer in pair[1].values():check(not layer.visible,"No extra geometry after restore")
		if ExtraRims.has(spec.id):
			check(part.find_child(ExtraRims[spec.id],true,false)!=null,"Model-specific exterior "+spec.id)
		for index in [1,7,0]:
			view._update_paint(human,rig,index)
			for material in rig.shell_paints:
				var actual:Color=material.get_shader_parameter("paint_color")
				check(actual.is_equal_approx(app.paint_color(spec.id,index)),"Remote palette %s %d"%[spec.id,index])
		if spec.id=="cinder":
			view._append_car(ai,i+1)
			var rival=view.car_nodes[i+1].get_child(0)
			check(rival.find_child("CN07Harness",true,false)!=null and rival.find_child("CN07Tub",true,false)==null,"Compact Cinder in the AI grid")
			check(part.find_child("CN07Tub",true,false)!=null and part.find_child("CN07Harness",true,false)==null,"Peer Cinder keeps the full interior")
			check(not view.wheel_nodes[i+1].shell_paints.is_empty(),"Repaintable AI Cinder")
		if spec.id=="pinnacle":
			view._append_car(ai,i+1)
			var rival=view.car_nodes[i+1].get_child(0)
			check(rival.find_child("PV05Harness",true,false)!=null and rival.find_child("PV05Tub",true,false)==null,"Compact V12 in the AI grid")
			check(part.find_child("PV05Tub",true,false)!=null and part.find_child("PV05Harness",true,false)==null,"Peer V12 keeps the full interior")
			check(not view.wheel_nodes[i+1].shell_paints.is_empty(),"Repaintable AI V12")
		if spec.id=="stratos":
			view._append_car(ai,i+1)
			var rival=view.car_nodes[i+1].get_child(0)
			check(rival.find_child("SR09Harness",true,false)!=null and rival.find_child("SR09Tub",true,false)==null,"Compact Stratos in the AI grid")
			check(part.find_child("SR09Tub",true,false)!=null and part.find_child("SR09Harness",true,false)==null,"Peer Stratos has the player interior")
			check(not view.wheel_nodes[i+1].shell_paints.is_empty(),"Repaintable AI Stratos")
		if spec.id=="apex-gt":
			view._append_car(ai,i+1)
			var rival=view.car_nodes[i+1].get_child(0)
			check(rival.find_child("GT10Harness",true,false)!=null and rival.find_child("GT10Tub",true,false)==null,"Compact GT-R in the AI grid")
			check(part.find_child("GT10Tub",true,false)!=null and part.find_child("GT10Harness",true,false)==null,"Peer GT-R has the player interior")
			check(not view.wheel_nodes[i+1].shell_paints.is_empty(),"Repaintable AI GT-R")
		if spec.id=="volt":
			view._append_car(ai,i+1)
			var rival=view.car_nodes[i+1].get_child(0)
			check(rival.find_child("VE08Harness",true,false)!=null and rival.find_child("VE08Tub",true,false)==null,"Compact Volt in the AI grid")
			check(part.find_child("VE08Tub",true,false)!=null and part.find_child("VE08Harness",true,false)==null,"Peer Volt keeps the full interior")
			check(not view.wheel_nodes[i+1].shell_paints.is_empty(),"Repaintable AI Volt")
		if spec.id=="nord":
			var peer=Car.new(spec,view.sim.track)
			peer.online_driver=true
			peer.paint_index=7
			view._append_car(peer,i+1)
			view._update_paint(human,rig,1)
			var other:Color=view.wheel_nodes[i+1].shell_paints[0].get_shader_parameter("paint_color")
			check(other.is_equal_approx(app.paint_color("nord",7)),"Two Nord RS never share their personal paint")
			check(part.find_child("NR03Tub",true,false)!=null and part.find_child("NR03Pearl",true,false)!=null,"Nord RS cockpit and body panels")
	view.free()
	app.free()
	print("Online fleet: %d checks, %d failures"%[checks,failures])
	quit(int(failures!=0))
