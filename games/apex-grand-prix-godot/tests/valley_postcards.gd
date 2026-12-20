extends SceneTree
## Card photography for the atlas, rendered from the playable landscape.
## Run with the Godot editor --path games/apex-grand-prix-godot --script
## res://tests/valley_postcards.gd --audio-driver Dummy (requires a display).
## Set APEX_RENDER_OUTPUT to an existing staging folder to preview before replacing.
const Grid=preload("res://scripts/roam/blackstone.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const Terrain=preload("res://scripts/roam/terrain.gd")
var lens:=Camera3D.new()
var terrain:=Terrain.new()
var light:=DirectionalLight3D.new()
var g:=Grid.new()
var sim:=Drive.new()
var forest
var meter:=preload("res://scripts/roam/daylight.gd").new()
var output:=OS.get_environment("APEX_RENDER_OUTPUT")

func _initialize():
	call_deferred("begin")

func present():
	terrain.follow(sim.player)
	forest.follow(sim.player.pos)

func shot(id:String,pos:Vector3,target:Vector3,angle:float):
	lens.fov=angle
	lens.look_at_from_position(pos,target)
	forest.verge.cull_driver(lens)
	meter.meter(lens,sim.player,.15)
	terrain.water.set_shader_parameter("display_gain",preload("res://scripts/presentation/display_transfer.gd").gain(lens.environment))
	for i in (27 if id=="factory" else 10):await process_frame
	await RenderingServer.frame_post_draw
	var pic:=root.get_texture().get_image()
	if pic.get_size()!=Vector2i(1920,1080):
		push_error("Expected a Full HD viewport for "+id)
		quit(1)
		return
	pic.convert(Image.FORMAT_RGB8)
	var file:=FileAccess.open(output.path_join("photo-"+id+".bsv"),FileAccess.WRITE)
	if not file:
		push_error("Cannot export "+id)
		quit(1)
		return
	file.store_buffer(pic.save_webp_to_buffer(true,.93))
	file.close()
	print(id," ",pic.get_size())

func begin():
	if output.is_empty():output="res://assets/blackstone"
	if DisplayServer.get_name()=="headless" or not DirAccess.dir_exists_absolute(output):
		push_error("Use a display and an existing capture directory")
		quit(2)
		return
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
	terrain.internal_views=true
	lens.cull_mask&= ~Terrain.MIRROR_MASK
	terrain.build(g,"cinematic")
	var city=preload("res://scripts/roam/structures.gd").new()
	root.add_child(city)
	print("structures ",city.build(terrain,"cinematic")," ",city.triangles,"t, ",city.blocks)
	var village=preload("res://scripts/roam/settlements.gd").new()
	root.add_child(village)
	print("buildings ",village.build(terrain,"cinematic")," ",village.instances," placements")
	city.lights.site_lighting(city,village,"cinematic")
	forest=preload('res://scripts/roam/forest.gd').new()
	root.add_child(forest)
	print('Forest ',forest.build(terrain,'cinematic'),' ',forest.instances)
	var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	sim.open(g,catalog.cars[0],Vector3(5,0,-12))
	await process_frame
	var views:=[
			["factory",-495,75,225,-709,31,116,43],
			["skid",-318,95,1277,-418,23,1054,42],
			["strip",633,26,857,602,29,813,47],
			["pass",-1095,291,-981,-968,238,-1204,43],
			["pit",-1060,56,-142,-1236,19,-237,40],
			["grove",-12,2.1,52],
			["fen",1045,56,-1120,1304,29,-1377,38],
			["lake",730,20,-204,982,12,-641,38],
			["works",-1804,69,1016,-1707,58,979,37],
			["highway",1600,103,1580,1536,23,1316,33],
			["summit",-530,378,-1620,-1380,177,-1280,48],
			["fuel","Charge",0,32,2.5,47]]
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
