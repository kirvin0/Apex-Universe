extends SceneTree
var app
var output: String
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func expect(id: String, swatch: int) -> void:
	var display: ShaderMaterial = app.world.race_display
	var texture := display.get_shader_parameter("venue") as Texture2D
	check(app.world.current_id==id and texture != null and texture.resource_path=="res://assets/cars/showcase/apex-park/%s.webp"%id, "Display model "+id)
	check(texture and texture.get_size()==Vector2(1536,1728),"Complete atlas "+id)
	check(display.get_shader_parameter("swatch")==swatch,"Display paint "+id+" "+str(swatch))
	check(not app.world.showroom_paints.is_empty(),"Car paint "+id)
	for paint: ShaderMaterial in app.world.showroom_paints:
		check(paint.get_shader_parameter("paint_color").is_equal_approx(app.paint_color(id,swatch)),"Body paint "+id+" "+str(swatch))

func shot(label: String) -> void:
	if output.is_empty(): return
	app.world.orbit=0.6 if label != 'home-volt' else -0.5
	app.world.height=1.31
	app.world._camera_pose()
	for _i in 5: await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(label+".png"))==OK,"Save "+label)
	print("Shot ",label)

func check_photos(id: String, swatch: int, minimum: int) -> void:
	var count := 0
	for picture: TextureRect in app.body.find_children("*","TextureRect",true,false):
		if not picture.texture is AtlasTexture: continue
		var path: String = picture.texture.atlas.resource_path
		if not path.begins_with("res://assets/cars/showcase/"): continue
		check(path.ends_with("/"+id+".webp"),"Preview model "+path)
		check(picture.material.get_shader_parameter("swatch")==swatch,"Preview finish "+path)
		count+=1
	check(count>=minimum,"Expected venue photos on "+app.screen)

func check_race_previews(id: String, swatch: int) -> void:
	# The current selector has one large photograph and a row of route outlines.
	# Exercise the actual selector for every track, including the drag strip.
	var original: String = app.track_id
	for i in app.catalog.tracks.size():
		var tile := app.body.get_node("Venue%d"%i) as Button
		tile.pressed.emit()
		var venue: String = app.catalog.tracks[i].id
		check(app.track_id == venue,"Course selection "+venue)
		check_photos(id,swatch,1)
		var matches := 0
		for picture: TextureRect in app.body.find_children("*","TextureRect",true,false):
			if picture.texture is AtlasTexture and picture.texture.atlas.resource_path == "res://assets/cars/showcase/%s/%s.webp"%[venue,id]:
				matches+=1
		check(matches == 1,"Exactly one matching course photograph on "+venue)
	app._select_track(original)

func check_loading_photos() -> void:
	var race := preload("res://scripts/presentation/race_view.gd").new()
	race.app = app
	for track in app.catalog.tracks:
		race._loading_screen(track,app.car().name,402.336)
		var still := race.loading_card.get_node_or_null("VenuePhoto") as TextureRect
		check(still != null and still.texture.resource_path == "res://assets/venues/%s.webp" % track.id,"Loading photo "+track.id)
		check(still != null and still.texture.get_size() == Vector2(1920,1080),"Full HD "+track.id)
		check(race.loading_bar != null and race.loading_stage != null,"Loading progress "+track.id)
		race.loading_card.free()
	race.free()
	app.show_screen("valley")
	var drive := preload("res://scripts/roam/free_drive_view.gd").new()
	# This test only builds the card, so start() never parents the atmosphere to a camera.
	drive.add_child(drive.atmosphere)
	drive.app = app
	drive.guide = app.valley_nav
	for site in drive.guide.sites:
		drive.guide.select(site)
		drive._loading_screen({},app.car().name,0.0)
		var still := drive.loading_card.get_node_or_null("VenuePhoto") as TextureRect
		check(still != null and still.texture.get_size() == Vector2(1920,1080),"Valley loading photo "+site)
		drive.loading_card.free()
	drive.free()

func _run() -> void:
	var isolated := OS.get_environment("APEX_ISOLATED_ROOT").replace("\\","/").to_lower()
	if isolated.is_empty() or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(isolated+"/"):
		push_error("Use an isolated test profile.")
		quit(2)
		return
	output = OS.get_environment("APEX_CAPTURE")
	if not output.is_empty():
		root.mode=Window.MODE_WINDOWED
		root.unfocusable=true
		root.position=Vector2i(-2000,-1900)
		RenderingServer.render_loop_enabled=false
		process_frame.connect(func(): RenderingServer.force_draw(false,1.0/60))
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	root.mode=Window.MODE_WINDOWED
	root.size=Vector2i(1920,1080)
	root.position=Vector2i(-2000,-1900)
	app.settings.reduced_motion=true
	app.settings.ui=0
	app.settings.quality="high" if not output.is_empty() else "low"
	app.profile.path="user://showcase-profile.json"
	app.settings_path="user://showcase-settings.json"
	app.profile.import_legacy(app.catalog.default_profile.duplicate(true))
	app.settings.paints={}
	app.profile.data.ownedCars=["aurora","tempest","volt"]
	app.selected_car="aurora"
	app.viewed_index=0
	app.show_screen("garage")
	var stage = app.world.garage_root
	check(stage.get_node("RaceWindow").material_override==stage.get_node("RaceMonitor").material_override,"Both screens use one atlas")
	expect("aurora",0)
	await shot("aurora")
	app.catalog_rows.get_node("Car3").pressed.emit()
	expect("tempest",0)
	await shot("tempest-gold")
	var car = app.world.current_model
	var original = app.world.race_display.get_shader_parameter("venue")
	app.body.get_node("Paint9").button_pressed=true
	app.body.get_node("Paint9").pressed.emit()
	expect("tempest",9)
	check(app.world.current_model==car and app.world.race_display.get_shader_parameter("venue")==original,"Repaint without reloading model or atlas")
	await shot("tempest-orange")
	app.catalog_rows.get_node("Car7").pressed.emit()
	app.body.get_node("Paint5").button_pressed=true
	app.body.get_node("Paint5").pressed.emit()
	expect("volt",5)
	await shot("volt-purple")
	app.catalog_rows.get_node("Car4").pressed.emit()
	expect("pinnacle",0)
	check(app.selected_car=="volt","Locked preview does not select a car")
	await shot("pinnacle-locked")
	app.show_screen("home")
	expect("volt",5)
	check(app.body.get_node("StudioCarName").text == app.car("volt").name and app.world.current_model.is_visible_in_tree(),"Home shows the live selected Volt and matching title")
	await shot("home-volt")
	app.show_screen("races")
	check_race_previews("volt",5)
	await shot("races-volt")
	app.show_screen("career")
	check_photos("volt",5,1)
	await shot("career-volt")
	app.show_screen("workshop")
	await process_frame
	check(app.world.race_display.get_shader_parameter("swatch")==5 and app.world.current_id=="volt","Workshop keeps selected finish")
	app.show_screen("garage")
	app.catalog_rows.get_node("Car3").pressed.emit()
	expect("tempest",9)
	await shot("tempest-return")
	app.show_screen("races")
	check_race_previews("tempest",9)
	await shot("races-tempest")
	app.show_screen("garage")
	if output.is_empty():
		for i in app.catalog.cars.size():
			var id: String = app.catalog.cars[i].id
			for track in app.catalog.tracks:
				var atlas := preload("res://scripts/presentation/race_photo.gd").atlas(track.id,id)
				check(atlas != null and atlas.get_width()*9==atlas.get_height()*8,"Venue atlas "+track.id+"/"+id)
			if id not in app.profile.data.ownedCars: app.profile.data.ownedCars.append(id)
			app.catalog_rows.get_node("Car%d"%i).pressed.emit()
			for s in app.PAINTS.size():
				app.body.get_node("Paint%d"%s).pressed.emit()
				expect(id,s)
			await process_frame
	check_loading_photos()
	print("Showcase checks ",checks,", failures ",failures)
	app.show_screen("home")
	await process_frame
	app.queue_free()
	await process_frame
	await process_frame
	RenderingServer.render_loop_enabled=true
	quit(1 if failures else 0)
