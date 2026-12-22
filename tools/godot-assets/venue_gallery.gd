extends "res://tests/apex_park_v2_capture.gd"
## Offline photography for the launcher and native menus. Run from an isolated
## imported game with --rendering-method forward_plus and --script <this path>.
## Set APEX_BENCH_TRACK to each circuit ID and APEX_RENDER_OUTPUT to a staging
## directory. Copy fleet/ to art/installer, showcase/ to the game's assets/cars/
## and venues/ to assets/ for the race loading screens.
## -- --track-only skips regenerating the launcher photos at the Park.
const Palette = preload("res://scripts/app.gd")
var venue := OS.get_environment("APEX_BENCH_TRACK")

class CaptureRace extends RaceView:
	func _build_hud() -> void: pass

func run() -> void:
	output = OS.get_environment("APEX_RENDER_OUTPUT")
	var local := OS.get_user_data_dir().replace("\\","/").to_lower()
	var isolated := OS.get_environment("APEX_ISOLATED_ROOT").replace("\\","/").to_lower()
	if isolated.is_empty() or not local.begins_with(isolated+"/") or DisplayServer.get_name()=="headless" or not DirAccess.dir_exists_absolute(output):
		quit(2)
		return
	if venue not in STATION or Palette.PAINTS.size()!=10:
		quit(2)
		return
	for folder in ["fleet","showcase/"+venue,"venues"]:
		DirAccess.make_dir_recursive_absolute(output.path_join(folder))
	Engine.max_fps = 15
	RenderingServer.render_loop_enabled = false
	root.position = Vector2i(-2000,-1900)
	viewport = SubViewport.new()
	viewport.size = Vector2i(1920,1080)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d = Viewport.MSAA_4X
	root.add_child(viewport)
	var app := ReviewApp.new()
	app.settings.quality = "cinematic"
	app.catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	app.career = NativeCareer.new(app.catalog,app.catalog.default_profile.duplicate(true))
	viewport.add_child(app)
	app.canvas = Control.new()
	app.canvas.theme = UI.theme()
	app.canvas.size = Vector2(1920,1080)
	app.canvas.visible = false
	app.add_child(app.canvas)
	# One venue and lighting setup for the whole catalogue. Give every car
	# its own player body, wheel rig, decals, interior and factory materials.
	var track: Dictionary = app.catalog.tracks.filter(func(t): return t.id == venue)[0]
	var cars: Array = app.catalog.cars
	var roster := []
	var options := {"opponents":0,"laps":2,"seed":SEED,"difficulty":"normal","skip_countdown":true,"camera":"chase"}
	view = CaptureRace.new()
	viewport.add_child(view)
	await view.start(app,cars[0],track,options)
	view.set_process(false)
	for spec in cars:
		if spec != cars[0]:
			var setup: Dictionary = app.career.active_setup(spec.id)
			var tuned: Dictionary = app.tuning.tuned_car(spec,setup.installed)
			tuned.setup = setup
			tuned.powertrain = app.tuning.drivetrain(tuned,setup)
			view.source_car = spec
			view.sim.configure(tuned,track,options)
			await view._build_cars()
			await process_frame
		roster.append({"id":spec.id,"name":spec.name,"klass":spec.klass})
		await photograph(spec)
	if venue=="apex-park" and not "--track-only" in OS.get_cmdline_user_args():
		var data := FileAccess.open(output.path_join("fleet/cars.json"),FileAccess.WRITE)
		data.store_line(JSON.stringify(roster,"  "))
		data.close()
	await photograph_course()
	print("Photographed ",cars.size()," cars and ",Palette.PAINTS.size()," finishes each.")
	RenderingServer.render_loop_enabled = true
	viewport.queue_free()
	await process_frame
	quit(1 if failed else 0)

func position_car(station: float) -> Transform3D:
	var f: Dictionary = view.sim.track.at(station)
	var lateral := -2.6 if venue == "drag-strip" else 0.0
	view.sim.player.place_at(f.x+f.rx*lateral, f.z+f.rz*lateral, atan2(-f.tx,f.tz))
	view._update_visuals(0.0)
	return view.car_nodes[view.player_index].global_transform

func frame(paint: int, spec: Dictionary) -> Image:
	var color := Color.hex(int(spec.color if paint==0 else Palette.PAINTS[paint])*256+255)
	for finish:ShaderMaterial in view.wheel_nodes[view.player_index].shell_paints:
		finish.set_shader_parameter("paint_color",color)
		if finish.next_pass: finish.next_pass.set_shader_parameter("paint_color",color)
	for i in (5 if paint==0 else 2): await draw_frame()
	var image := viewport.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image

# The top half is the 16:9 stock photo. Each additional finish occupies
# one cell in the lower half, aligned to the centre third of the original.
const STATION := {"apex-park":-62,"sierra-alta":1280,"port-aurora":160,"drag-strip":29}
const EYE := {"apex-park":Vector3(-3.3,1.31,-9.94),"sierra-alta":Vector3(-3.85,1.23,-10.0),
	"port-aurora":Vector3(3.55,1.34,-10.05),"drag-strip":Vector3(-3.15,1.51,-9.74)}
const LOCATIONS := {"aurora":1410,"veloce":551,"nord":930,"tempest":936,"pinnacle":1410,
	"kerbside":518,"cinder":554,"volt":1420,"stratos":936,"apex-gt":550}

# X = distance along the route, Y = height, Z = lateral offset, in metres.
# Loading cards have a separate composition, with open space for the route.
const SCENIC := {
	"apex-park":[Vector3(-92,14,-4),Vector3(-27,1,0),38],
	"sierra-alta":[Vector3(900,3,4),Vector3(955,1,0),38],
	"port-aurora":[Vector3(638,13,-5),Vector3(517,10,49),32],
	"drag-strip":[Vector3(-2,6.1,-6),Vector3(43,3.8,-1.7),37],
}

func station_at(distance: float) -> float:
	if venue == "drag-strip": return view.sim.track.drag_start_s + distance
	return fposmod(distance,view.sim.track.length)

func course_point(offset: Vector3) -> Vector3:
	var f: Dictionary = view.sim.track.at(station_at(offset.x))
	return Vector3(f.x+f.rx*offset.z,f.y+offset.y,f.z+f.rz*offset.z)

func photograph_course() -> void:
	viewport.size = Vector2i(1920,1080)
	var composition: Array = SCENIC[venue]
	position_car(station_at(composition[0].x))
	view.car_nodes[view.player_index].hide()
	view.camera.attributes = null
	view.camera.h_offset = 0
	view.camera.fov = composition[2]
	view.camera.look_at_from_position(course_point(composition[0]),course_point(composition[1]))
	for i in 16: await draw_frame()
	var still := viewport.get_texture().get_image()
	still.convert(Image.FORMAT_RGB8)
	if still.save_webp(output.path_join("venues/%s.webp"%venue),true,.95) != OK: failed=true

func photograph(spec: Dictionary) -> void:
	var cam := view.camera
	cam.attributes = null
	viewport.size = Vector2i(1920,1080)
	var rig := position_car(station_at(STATION[venue]))
	cam.fov = 39.5
	cam.h_offset = 0
	cam.global_position = rig * EYE[venue]
	cam.look_at(rig * Vector3(0,.70,0))
	# Wait for the track's material and shadow passes before the first exposure.
	if spec.id == "aurora":
		for i in 24: await draw_frame()
	var size := Vector2i(1536,864)
	var cell := size / 3
	var atlas := Image.create_empty(size.x,size.y*2,false,Image.FORMAT_RGB8)
	for paint in Palette.PAINTS.size():
		var picture := await frame(paint,spec)
		picture.resize(size.x,size.y,Image.INTERPOLATE_LANCZOS)
		if paint==0:
			atlas.blit_rect(picture,Rect2i(Vector2i.ZERO,size),Vector2i.ZERO)
		else:
			@warning_ignore("integer_division")
			var origin := Vector2i((paint-1)%3,3+(paint-1)/3)*cell
			atlas.blit_rect(picture,Rect2i(cell,cell),origin)
	var dest := output.path_join("showcase/%s/%s.webp"%[venue,spec.id])
	if atlas.save_webp(dest,true,.94) != OK: failed=true
	if venue=="apex-park" and not "--track-only" in OS.get_cmdline_user_args():
		viewport.size = Vector2i(1920,784)
		rig = position_car(LOCATIONS[spec.id])
		var lens := CameraAttributesPractical.new()
		lens.dof_blur_far_enabled = true
		lens.dof_blur_far_distance = 10.65
		lens.dof_blur_far_transition = 10.0
		lens.dof_blur_amount = .18
		cam.attributes = lens
		cam.fov = 21.3 * float(spec.body.L) / 4.62
		cam.global_position = rig * Vector3(4.9,1.25,6.5)
		cam.look_at(rig * Vector3(0,.59,.22))
		cam.h_offset = -1.42 * float(spec.body.L) / 4.62
		var hero := await frame(0,spec)
		if hero.save_jpg(output.path_join("fleet/%s.jpg"%spec.id),.93) != OK: failed=true
	print("Photographed ",spec.id," at ",venue)
