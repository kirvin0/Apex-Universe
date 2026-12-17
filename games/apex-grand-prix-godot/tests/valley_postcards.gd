extends SceneTree
## Card photography for the atlas, rendered from the playable landscape.
## Run with the Godot editor --path games/apex-grand-prix-godot --script
## res://tests/valley_postcards.gd --audio-driver Dummy (requires a display).
const Grid=preload("res://scripts/roam/blackstone.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const Terrain=preload("res://scripts/roam/terrain.gd")
var lens:=Camera3D.new()
var terrain:=Terrain.new()
var light:=DirectionalLight3D.new()
var g:=Grid.new()
var sim:=Drive.new()
var forest

func _initialize():
	call_deferred("begin")

func present():
	terrain.follow(sim.player)
	forest.follow(sim.player.pos)

func shot(id:String,pos:Vector3,target:Vector3,angle:float):
	lens.fov=angle
	lens.look_at_from_position(pos,target)
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw
	var pic:=root.get_texture().get_image()
	var file:=FileAccess.open("res://assets/blackstone/photo-"+id+".bsv",FileAccess.WRITE)
	if not file:
		push_error("Cannot export "+id)
		quit(1)
		return
	file.store_buffer(pic.save_webp_to_buffer(true,.93))
	file.close()
	print(id," ",pic.get_size())

func begin():
	root.unfocusable=true
	root.size=Vector2i(1920,1080)
	root.msaa_3d=Viewport.MSAA_4X
	root.position=Vector2i(-2000,-1900)
	RenderingServer.render_loop_enabled=false
	process_frame.connect(func(): RenderingServer.force_draw(false,1./60.))
	root.add_child(lens)
	var air=preload("res://scripts/roam/air.gd").new()
	lens.add_child(air)
	air.configure("cinematic")
	lens.near=.04
	lens.far=11500.
	var Day=preload("res://scripts/roam/daylight.gd")
	var env=Day.environment(terrain.library,"cinematic")
	lens.environment=env
	Day.sun(light,"cinematic")
	root.add_child(light)

	if not g.open():quit(1);return
	print(g.routes.size()," routes ",g.launch_sites.size()," spawns")
	root.add_child(terrain)
	terrain.build(g,"cinematic")
	var city=preload("res://scripts/roam/structures.gd").new()
	root.add_child(city)
	print("structures ",city.build(terrain,"cinematic")," ",city.triangles,"t, ",city.blocks)
	var village=preload("res://scripts/roam/settlements.gd").new()
	root.add_child(village)
	print("buildings ",village.build(terrain,"cinematic")," ",village.instances," placements")
	forest=preload('res://scripts/roam/forest.gd').new()
	root.add_child(forest)
	print('Forest ',forest.build(terrain,'cinematic'),' ',forest.instances)
	var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	sim.open(g,catalog.cars[0],Vector3(5,0,-12))
	await process_frame
	var views:=[
			["factory",-513,59,296,-673,29,123,45],
			["skid",-227,126,1337,-362,27,1054,49],
			["strip",618,24,859,605,27,809,41],
			["pass",-989,311,-971,-926,239,-1234,35],
			["pit",-1101,72,-84,-1206,20,-282,43],
			["grove",2,3,68],
			["fen",985,103,-1030,1331,21,-1399,40],
			["lake",658,22,-244,835,15,-615,47],
			["works",-1755,49,1051,-1707,56,979,48],
			["highway",1712,164,1592,1563,29,1309,42],
			["summit",-303,433,-1800,-1289,96,-936,48],
			["fuel","Charge",0,45,5.1,54]]
	for v in views:
		var eye:=Vector3.ZERO
		var goal:=Vector3.ZERO
		if v[1] is String:
			var pose=village.stamp(village.lots[v[1]][v[2]])
			eye=pose.origin+pose.basis.z*v[3]+Vector3.UP*v[4]+pose.basis.x*v[3]*.27
			goal=pose.origin+Vector3.UP*3.
		elif v.size()==4:
			sim.place(g.spawn(v[0]))
			var car=sim.player
			eye=car.pos-car.forward*float(v[1])+Vector3.UP*float(v[2])
			goal=car.pos+car.forward*24.+Vector3.UP*2.7
		else:
			eye=Vector3(v[1],v[2],v[3])
			goal=Vector3(v[4],v[5],v[6])
		sim.place(Vector3(eye.x,0,eye.z))
		terrain.receivers.clear()
		present()
		city.lights.follow(eye)
		await shot(v[0],eye,goal,v[-1])
	print("POSTCARDS COMPLETE")
	quit()
