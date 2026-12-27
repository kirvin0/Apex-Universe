extends "res://tests/valley_gpu_benchmark.gd"
## Run with the isolated GPU bench guest. Exercise the real loading card,
## encounter attach/detach path and car swap without spawning test traffic.
const NPC=preload("res://scripts/roam/valley_vehicle.gd")

func _cycle()->bool:
	var pool=view.traffic.ready
	var player=view.car_nodes.front()
	var paints:int=view.car_paints.size()
	var ids:Dictionary={}
	for spec in app.catalog.cars:
		if spec.id=="traccia":continue
		if not pool.has(spec.id) or pool[spec.id][0].visible:return false
		ids[spec.id]=pool[spec.id][0].get_instance_id()
	if view.sim.cars.size()!=1 or pool.size()!=ids.size():return false
	for color in [6,0]:
		for spec in app.catalog.cars:
			if not ids.has(spec.id):continue
			var other=NPC.new(spec,view.field)
			other.paint_index=color
			view.sim.journey.tour.peer=other
			view.meet_visuals()
			view.meet_visuals()
			if view.car_nodes.size()!=2 or view.car_nodes.front()!=player:return false
			if not view.car_nodes.back().visible or view.car_nodes.back().get_instance_id()!=ids[spec.id]:return false
			var rig:Dictionary=view.wheel_nodes.back()
			if pool.has(spec.id) or rig.display_paint!=color or rig.wear.count!=0:return false
			for shell in rig.shell_paints:
				if not shell.get_shader_parameter("paint_color").is_equal_approx(app.paint_color(spec.id,color)):return false
			rig.wear.count=1
			rig.placement_revision=7
			view.sim.journey.tour.peer=null
			view.meet_visuals()
			if view.car_paints.size()!=paints or view.sim.cars.size()!=1 or view.car_nodes.size()!=1:return false
			if pool[spec.id][0].visible or rig.wear.count or rig.has("placement_revision"):return false
	print("REUSED ",ids.size()," models, two colours, no stale contacts")
	return true

func _start()->void:
	fixed=true
	if not await set_up():quit(2);return
	view.sim.journey.tour.peer=null
	view.meet_visuals()
	var ok:=_cycle()
	if ok:
		var other:=NPC.new(view.sim.player.spec,view.field)
		view.sim.journey.tour.peer=other
		view.meet_visuals()
		var id:="volt" if other.spec.id!="volt" else "aurora"
		if id not in app.profile.data.ownedCars:app.profile.data.ownedCars.append(id)
		await view.change_car(id)
		view.set_process(false)
		ok=view.sim.player.spec.id==id and view.traffic.ready.has(other.spec.id) and view.car_nodes.size()==1
		if ok:ok=_cycle()
	print("TRAFFIC SWAP ",ok)
	view.leave("valley")
	await process_frame
	app.queue_free()
	for i in 12:await process_frame
	quit(0 if ok else 1)
