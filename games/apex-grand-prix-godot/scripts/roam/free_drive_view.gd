extends "res://scripts/presentation/race_view.gd"
## Continuous solo or invitation-based drive. Keep camera / rig / sound / raw inputs shared
## with races. There is deliberately no weekend, classification or lap logic.
const Drive=preload("res://scripts/roam/drive.gd")
const Grid=preload("res://scripts/roam/blackstone.gd")
const Guide=preload("res://scripts/roam/navigator.gd")
const Planner=preload("res://scripts/roam/planner.gd")
const Passage=preload("res://scripts/roam/journey_hud.gd")
const Landscape=preload("res://scripts/roam/terrain.gd")
const City=preload("res://scripts/roam/structures.gd")
const Districts=preload("res://scripts/roam/settlements.gd")
const Forest=preload("res://scripts/roam/forest.gd")
const Day=preload("res://scripts/roam/daylight.gd")
const Film=preload("res://scripts/roam/grime.gd")
const Shine=preload("res://scripts/roam/optics.gd")
const Lens=preload("res://scripts/roam/lens.gd")
const Paused=preload("res://scripts/roam/pause_menu.gd")
const Convoy=preload("res://scripts/roam/convoy_view.gd")
var crew
var opening:Dictionary={}
var guide:Guide
var field:Grid
var terrain:Landscape
var exposure:=Day.new()
const LightTransfer=preload("res://scripts/presentation/display_transfer.gd")
var water_gain:=Vector2.ZERO
var equipment:=preload("res://scripts/roam/work_equipment.gd").new()
var atmosphere:=preload("res://scripts/roam/air.gd").new()
var city:City
const Encounter=preload("res://scripts/roam/echo_encounter.gd")
var encounter:Encounter
var village:Districts
var civil_view:=preload("res://scripts/roam/civil_view.gd").new()
var traffic:=preload("res://scripts/roam/traffic_visuals.gd").new()
var forest:Forest
var grime:Film
var speckles:Texture2D
var display:Passage
var cabin_ready:=false
var in_atlas:=false
var stage:=""
var quality_key:=""
var _visual_revision:=-1
var _at_pump:Button
const Stops=preload("res://scripts/roam/roadside.gd")
var _last_stamp:=0.
var _auto_quit:=true
var _owns_close:=false
var _last_reset:=-1
var _loading_task:=-1

func _loading_screen(_track:Dictionary,car_name:String,_drag:float):
	loading_card=ColorRect.new()
	loading_card.name="Arriving"
	loading_card.color=Color("0c131d")
	UI.place(loading_card,app.canvas,Rect2(0,0,1920,1080))
	preload("res://scripts/presentation/race_photo.gd").loading_background(loading_card,guide.texture("photo-"+guide.chosen))
	app._car_stripes(loading_card,Vector2(88,76),24)
	Planner.label(loading_card,"СВОБОДНАЯ ЕЗДА",Rect2(142,62,860,52),23,UI.WHITE,760)
	Planner.label(loading_card,"BLACKSTONE VALLEY",Rect2(88,691,720,47),24,UI.ACCENT,740)
	var title:=Planner.label(loading_card,guide.sites[guide.chosen].name,Rect2(82,735,1570,105),80,UI.WHITE,795)
	title.add_theme_font_override("font",UI.display_font())
	var nameplate:=car_name
	if guide.job!="":nameplate+="     /     "+Planner.Jobs.TITLE[guide.job]
	Planner.label(loading_card,nameplate,Rect2(89,848,1680,55),29,UI.WHITE,550)
	loading_stage=Planner.label(loading_card,"",Rect2(89,953,886,44),20,UI.MUTED)
	Planner.label(loading_card,"M    Карта           R    На дорогу           Esc    Пауза",Rect2(1060,950,770,48),20,UI.WHITE,605,true)
	loading_bar=ProgressBar.new()
	loading_bar.show_percentage=false
	loading_bar.add_theme_stylebox_override("background",UI.rail(Color("51616b")))
	loading_bar.add_theme_stylebox_override("fill",UI.rail(UI.ACCENT))
	UI.place(loading_bar,loading_card,Rect2(90,1008,1740,6))

func _loading_step(caption:String,percent:float):
	stage=caption
	if not is_instance_valid(loading_card):return
	loading_stage.text=caption
	loading_bar.value=percent
	if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw

func _failure(reason:String):
	if crew:crew.session.leave()
	set_process(false)
	app.race_view=null
	app.show_screen("valley")
	app.notify(reason)
	queue_free()

static func _load_field(grid:Grid)->void:
	if grid.open(true):
		grid.ruts.prepare_storage()

func start(owner_app,spec:Dictionary,track_data:Dictionary,options:Dictionary)->void:
	app=owner_app
	source_car=spec
	source_track=track_data
	guide=app.valley_nav
	guide.event_line=null
	guide.event_course=PackedVector2Array()
	guide.event_marks.clear()
	guide.trip_number+=1
	race_options=options.duplicate(true)
	camera_mode=app.settings.camera
	set_process(false)
	set_process_unhandled_input(false)
	set_process_unhandled_key_input(false)
	var present:=DisplayServer.get_name()!="headless"
	if present:
		_loading_screen(track_data,spec.name,0.)
		await _loading_step("Читаем карту долины",3.)
	field=Grid.new()
	if present:
		_loading_task=WorkerThreadPool.add_task(_load_field.bind(field),false,"Blackstone survey")
		while not WorkerThreadPool.is_task_completed(_loading_task):
			loading_bar.value=minf(22.,loading_bar.value+.22)
			await get_tree().process_frame
		WorkerThreadPool.wait_for_task_completion(_loading_task)
		_loading_task=-1
	else:field.open()
	if field.road_points.is_empty() or not field.load_error.is_empty():
		_failure("Не удалось открыть карту. "+field.load_error)
		return
	sim=Drive.new()
	var meeting:Vector3=field.spawn(guide.chosen)
	if app.get("online_session") and app.online_session.valley and app.online_session.net.launched:
		crew=Convoy.new(app.online_session)
		crew.net.soil.bind(field)
		# A late arrival can receive the roster just before the first parked pose.
		var deadline:=Time.get_ticks_msec()+450
		while crew.net.you>1 and not crew.net.feeds.has(1) and Time.get_ticks_msec()<deadline:
			await get_tree().process_frame
		meeting=crew.meeting(field,meeting)
	sim.civil=preload("res://scripts/roam/civil_traffic.gd").new()
	var traffic_seed:int=options.get("traffic_seed",Time.get_ticks_usec() ^ guide.trip_number)
	if OS.has_feature("editor") or OS.has_feature("moterrain_local"):
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--traffic-seed="):traffic_seed=int(arg.get_slice("=",1))
			if arg=="--traffic-report":sim.civil.diagnostic=preload("res://scripts/roam/civil_metrics.gd").new()
	sim.civil.prepare(field,int(app.settings.get("traffic",2)),traffic_seed,not crew or crew.net.role=="host")
	if crew and not sim.civil.authoritative:crew.net.civil.seed_guest(sim.civil)
	if spec.id=="traccia" and crew and app.get("traccia") and app.traccia.available():
		sim.journey=preload("res://scripts/roam/journey.gd").new(app.profile,app.career,field)
		sim.open(field,spec,meeting,options)
		sim.player.set_meta("traccia_seat",app.traccia.seat)
	elif not sim.start_profile(field,app.profile,app.career,spec.id,meeting,options):
		_failure("Проверь, есть ли машина в гараже активного профиля")
		return
	var tone:=str(app.settings.quality)
	sim.journey.tour.enabled=true
	sim.journey.tour.online=crew!=null
	sim.civil.begin(sim.player)
	quality_key=tone
	terrain=Landscape.new()
	add_child(terrain)
	terrain.prime_tiles(render_timing)
	await _loading_step("Настраиваем свет и небо",24.)
	sun_light=DirectionalLight3D.new()
	Day.sun(sun_light,tone)
	add_child(sun_light)
	camera=Camera3D.new()
	camera.current=true
	camera.far=11500.
	camera.environment=Day.environment(terrain.library,tone)
	add_child(camera)
	camera.add_child(atmosphere)
	atmosphere.configure(tone)
	await _loading_step("Готовим покрытия и воду",32.)
	camera.cull_mask&= ~Landscape.MIRROR_MASK
	terrain.internal_views=true
	for attempt in 4:
		if not terrain.rd_tiles or terrain.rd_tiles.ready or not terrain.rd_tiles.failure.is_empty():break
		await get_tree().process_frame
	terrain.build(field,RenderProfile.tier("surfaces",tone))
	terrain.follow(sim.player)
	await _loading_step("Открываем дороги и тоннели",52.)
	city=City.new()
	add_child(city)
	field.yards.build(city,0 if crew else guide.trip_number+sim.journey.tour.data.attempts,traffic.parked)
	if not city.build(terrain,tone):
		_failure("Не удалось загрузить дорожную сеть")
		return
	await _loading_step("Готовим промзону и аэродром",64.)
	village=Districts.new()
	add_child(village)
	if not village.build(terrain,tone):
		_failure("Не удалось загрузить здания")
		return
	await _loading_step("Загружаем лес и берега",72.)
	village.add_child(village.courts)
	if not village.courts.build(terrain,tone,sim.player.pos):
		_failure("Не удалось загрузить дворы долины")
		return
	city.lights.site_lighting(city,village,tone)
	encounter=Encounter.new()
	add_child(encounter)
	forest=Forest.new()
	add_child(forest)
	if not forest.build(terrain,RenderProfile.tier("forest",tone)):
		_failure("Не удалось загрузить лес")
		return
	forest.wind_targets.append(village.paint) # Airfield windsocks share the foliage clock.
	forest.follow(sim.player.pos)
	spray=preload("res://scripts/roam/spray.gd").new(field,sun_light)
	add_child(spray)
	tyre_marks=ParkTyreMarks.new(field)
	add_child(tyre_marks)
	spray.configure(RenderProfile.tier("particles",tone))
	spray.sky(atmosphere)
	tyre_marks.configure(RenderProfile.tier("marks",tone))
	_visual_revision=RenderProfile.generation
	speckles=Film.texture()
	terrain_lens=Lens.new()
	await _prepare_car()
	add_child(equipment)
	if not equipment.build(self):
		_failure("Не удалось загрузить оборудование долины")
		return
	if present:
		await traffic.prepare(self)
		civil_view.prepare(self)
	if crew:await crew.models.prepare(self)
	_build_hud()
	apply_settings()
	await _loading_step("Проверяем обзор и приборы",94.)
	if present:
		app.canvas.move_child(loading_card,-1)
		await _prime()
	if guide.job!="":sim.request_job(guide.job,guide.pro)
	if not guide.ticket.is_empty() and not crew:
		var ticket=guide.ticket
		guide.ticket={}
		if ticket.route:sim.journey.tour.guide_to(ticket.id,ticket.alt,ticket.cup)
		elif not sim.journey.tour.enter(sim,ticket.id,ticket.alt,ticket.cup):
			sim.journey.push("Заезд не начат","Проверь машину и запас энергии")
	guide.ticket={}
	guide.follow(sim.player,sim.journey)
	_update_visuals(0.)
	_update_hud()
	_auto_quit=get_tree().auto_accept_quit
	_owns_close=true
	get_tree().auto_accept_quit=false
	await _loading_step("Долина открыта",100.)
	_release()

func _release():
	if is_instance_valid(loading_card):
		loading_card.hide()
		loading_card.queue_free()
		loading_card=null
	stage=""
	_last_stamp=sim.clock
	cabin_ready=true
	if app.radio.station and app.settings.radio>0.:app.radio_notice()
	set_process_unhandled_input(true)
	set_process_unhandled_key_input(true)
	set_process(true)

func _prepare_car():
	# Clear the secondary material on each old draw surface before
	# releasing its owning car. Keep the actual film in the simulation.
	_release_coatings()
	sim.player.paint_index=app.paint_index(sim.player.spec.id)
	if crew:
		sim.player.online_driver=true
		sim.player.style_index=Livery.read(app.settings,sim.player.spec.id)
	await _build_cars()
	Shine.bind(wheel_nodes[player_index].landscape_finishes,terrain,camera.environment,quality_key)
	for finish in wheel_nodes[player_index].landscape_finishes:
		if finish and Shine.FINISHES.values().has(finish.shader):city.lights.bind(finish)
	Panels.configure(wheel_nodes[player_index],quality_key,camera.environment)
	grime=Film.new()
	grime.attach(wheel_nodes[player_index],player_glazing,cockpit_presentation,speckles,sim.player.film,str(sim.player.spec.id))
	if is_instance_valid(native_audio):
		if sim.player_contact.is_connected(native_audio.contact_event):
			sim.player_contact.disconnect(native_audio.contact_event)
		native_audio.stop_all()
		remove_child(native_audio)
		native_audio.queue_free()
	await _loading_step("Готовим звук мотора и шин",88.)
	_audio()
	native_audio.prepare_ambience(field.theme)
	native_audio.apply_camera(camera_mode)
	camera_motion=CameraMotion.new()
	did_position_camera=false

var _portal_primed:=false

func _prime_compatibility() -> void:
	# Toggling a SpotLight at the spawn doesn't compile the concrete,
	# tunnel and painted glass variants on GL. Warm them behind the
	# loading card; don't touch the driver, physics or streaming centre.
	if _portal_primed or RenderProfile.forward() or field.atlas.tunnels.is_empty():return
	var data:Array=field.atlas.tunnels[0].guide
	if data.size()<19:return
	_portal_primed=true
	camera_mode="chase"
	did_position_camera=false
	_update_camera_hud()
	_update_visuals(0.)
	grime.show_coating(true)
	spray.prime(camera)
	await RenderingServer.frame_post_draw
	grime.show_coating(sim.player.film.visible())
	spray.reset_session()
	var start_transform=camera.global_transform
	var front=Vector3(data[0],data[1],data[2])
	var inside=Vector3(data[16],data[17],data[18])
	var heading=(inside-front).normalized()
	for pos in [front-45.*heading,front-18.*heading,inside]:
		var origin:Vector3=pos+Vector3.UP*1.25
		camera.look_at_from_position(origin,origin+heading)
		city.lights.follow(origin)
		await RenderingServer.frame_post_draw
	camera.global_transform=start_transform
	city.lights.follow(camera.global_position)
	var fill:=SpotLight3D.new()
	fill.rotation.x=-PI*.5
	fill.spot_range=48.
	fill.spot_angle=73.
	fill.light_energy=.018
	fill.position=sim.player.pos+Vector3.UP*12.
	add_child(fill)
	await RenderingServer.frame_post_draw
	remove_child(fill)
	fill.free()

func _prime():
	# Prime both GL lighting variants while the existing loading card is up.
	# Include a shadowed spot even at dry spawns miles from the first tunnel.
	var lamp:=SpotLight3D.new()
	lamp.rotation.x=-PI*.5
	lamp.spot_range=23.
	lamp.spot_angle=67.
	lamp.light_energy=.018
	lamp.position=sim.player.pos+Vector3.UP*7.
	add_child(lamp)
	var chosen:=camera_mode
	for mode in ["chase","hood","tv","cockpit"]:
		camera_mode=mode
		did_position_camera=false
		_update_visuals(0.)
		# The GL driver compiles variants lazily. Draw the actual MultiMeshes,
		# glass and coating pass under the loading card without running the
		# simulation, changing the film or clearing old tracks on a car swap.
		if mode=="chase":
			terrain.prime_pass()
			grime.show_coating(true)
			spray.prime(camera)
			if tyre_marks.cells.is_empty() and tyre_marks.contacts.is_empty():
				await tyre_marks.warm_up(camera)
			else:
				await RenderingServer.frame_post_draw
			spray.reset_session()
			if quality_key!="low":
				lamp.shadow_enabled=true
				await RenderingServer.frame_post_draw
			grime.show_coating(sim.player.film.visible())
		else:
			if mode=="cockpit":terrain.prime_pass()
			await RenderingServer.frame_post_draw
			if mode=="cockpit" and is_instance_valid(cockpit_presentation):
				# Warm both instrument framebuffers and the reverse view.
				# At dt=0 the auxiliary clock normally never becomes due.
				# Time only the secondary views; the drive stays stationary.
				var cabin=cockpit_presentation
				for i in maxi(6,cabin.mirrors.size()*2):
					_update_visuals(0.)
					if is_instance_valid(cabin.dashboard_view):
						cabin.dashboard_view.render_target_update_mode=SubViewport.UPDATE_ONCE
					if is_instance_valid(cabin.auxiliary_view):
						cabin.auxiliary_view.render_target_update_mode=SubViewport.UPDATE_ONCE
					cabin._update_mirrors(1./30.)
					await RenderingServer.frame_post_draw
	remove_child(lamp)
	lamp.free()
	civil_view.prime(self)
	await RenderingServer.frame_post_draw
	civil_view.unprime()
	await traffic.prime(self)
	await _prime_compatibility()
	camera_mode=chosen
	did_position_camera=false

func _process(delta:float):
	if not opening.is_empty():_poll_invite(delta)
	if crew and cabin_ready:
		crew.tick(self,delta)
		sim.civil_event=crew.events.mine() and crew.events.race.phase() in ["grid","run"]
		sim.bays.lane.remote_event=crew.events.race.phase() in crew.events.race.LIVE
	super(delta)

func _release_coatings():
	if grime:grime.show_coating(false)
	for rig in wheel_nodes:
		if rig.has("convoy_grime"):rig.convoy_grime.show_coating(false)

func _exit_tree():
	if sim and sim.get("civil") and sim.civil.diagnostic and sim.civil.authoritative:
		var record:=FileAccess.open("user://valley-traffic.json",FileAccess.WRITE)
		if record:
			record.store_string(JSON.stringify(sim.civil.diagnostic.result(sim.civil),"  "))
			record.close()
	civil_view.dispose()
	_cancel_invite()
	_release_coatings()
	if crew and crew.session.valley:
		crew.session.leave()
		guide.friends.clear()
	if _loading_task!=-1:
		WorkerThreadPool.wait_for_task_completion(_loading_task)
		_loading_task=-1
	if _owns_close:
		get_tree().auto_accept_quit=_auto_quit
		_owns_close=false
	super()

func _notification(what:int):
	if what==NOTIFICATION_WM_CLOSE_REQUEST and _owns_close:
		if crew:app.request_room_exit(_quit_drive)
		else:_quit_drive()

func _quit_drive():
	if not _save_service():
		_pause()
		return
	if crew:crew.session.leave()
	get_tree().quit()

func _save_service()->bool:
	return sim==null or sim.save_drive()

var ripple_travel:=Vector2.ZERO
var ripple_velocity:=Vector2(.014,.019)
var ripple_stamp:=0.

func _wind_materials()->Array:
	return forest.wind_targets

func _update_visuals(delta:float)->void:
	var player=sim.player
	meet_visuals()
	if sim.resets!=_last_reset:
		_last_reset=sim.resets
		did_position_camera=false
		tyre_marks.contacts.clear()
		# Break the source segment, keep detached particles in world space.
		spray.sources.erase(player.get_instance_id())
	var span := Time.get_ticks_usec() if render_timing else 0
	terrain.trace_frame=render_timing
	village.courts.prepare(player.pos)
	terrain.follow(player)
	if render_timing:
		render_spans[3]=Time.get_ticks_usec()-span
		span=Time.get_ticks_usec()
	var canopy_focus:Vector3=player.pos
	forest.follow(canopy_focus,absf(player.speed),true)
	village.courts.follow(player.pos)
	if equipment.is_inside_tree():equipment.tick(self,delta)
	if render_timing:
		render_spans[4]=Time.get_ticks_usec()-span
		span=Time.get_ticks_usec()
	spray.meadow.present(player,spray.air,forest.wind_targets,forest.bend_targets)
	forest.brush.present(spray.air)
	if render_timing:render_spans[5]=Time.get_ticks_usec()-span
	# Carry the surface texture along the existing fetch. A change of wind
	# changes its derivative, never the UV location of an existing ripple.
	var seconds:=clampf(spray.air.time-ripple_stamp,0.,.16)
	ripple_stamp=spray.air.time
	ripple_velocity=ripple_velocity.lerp(Vector2(spray.air.background.x,spray.air.background.z)*.01788,1.-exp(-seconds*1.6))
	ripple_travel+=ripple_velocity*seconds
	terrain.water.set_shader_parameter("ripple_travel",ripple_travel)
	super(delta)
	forest.cull_driver(canopy_focus,camera)
	if RenderProfile.forward():forest.verge.cull_driver(camera)
	if crew:crew.project(self)
	grime.apply(player.film)
	exposure.meter(camera,player,delta)
	var transfer:=LightTransfer.gain(camera.environment)
	if not water_gain.is_equal_approx(transfer):
		terrain.water.set_shader_parameter("display_gain",transfer)
		for paint:ShaderMaterial in wheel_nodes[player_index].shell_paints:
			if paint.next_pass:paint.next_pass.set_shader_parameter("display_gain",transfer)
		if is_instance_valid(cockpit_presentation):cockpit_presentation.sync_displays(camera.environment)
		water_gain=transfer
	city.lights.follow(camera.global_position)
	encounter.present(self)
	if sim.civil:
		civil_view.pressure=sim.civil.feedback(delta)
		civil_view.trial=sim.civil.exempt
		var phase:=clampf(sim.accumulator,0.,NativeRace.FIXED_STEP)
		civil_view.update(self,sim.civil.fleet,delta,phase-NativeRace.FIXED_STEP)

func _build_hud():
	overlay=Control.new()
	overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
	UI.place(overlay,app.canvas,Rect2(0,0,1920,1080))
	hud=Control.new()
	hud.mouse_filter=Control.MOUSE_FILTER_IGNORE
	UI.place(hud,overlay,Rect2(0,0,1920,1080))
	instruments=RaceInstruments.new()
	instruments.name="Tachometer"
	UI.place(instruments,hud,Rect2(Vector2(1920,HUD_BOTTOM)-RaceInstruments.SIZE,RaceInstruments.SIZE))
	display=Passage.new()
	hud.add_child(display)
	display.setup(guide)
	driving_notices = DrivingNotices.new()
	hud.add_child(driving_notices)
	if crew:crew.build(self)
	minimap=display.radar
	pause_button=Planner.button(hud,app,"PauseDrive","Пауза",_pause,Rect2(1654,393,221,62))
	RaceInstruments.action(pause_button)

	_at_pump=Planner.button(hud,app,"AtPump","",_serve,Rect2(40,0,560,60),false,21)
	RaceInstruments.action(_at_pump,true)
	_at_pump.hide()
	event_signs=preload("res://scripts/roam/tour_signs.gd").new()
	hud.add_child(event_signs)
	event_signs.setup(self)

func roadside_key()->String:
	if sim.journey.overdue or field.ruts.blocked():return ""
	return sim.journey.stop_key(sim.player)

func _serve():
	if not cabin_ready or is_instance_valid(pause_panel) or is_instance_valid(app.popup):return
	if roadside_key()=="":
		if sim.bays.parked(sim):
			pause_front()
			if not sim.journey.overdue and sim.bays.parked(sim):
				preload("res://scripts/roam/tyre_card.gd").new().open(self)
			return
		if not sim.journey.overdue and sim.bays.command(sim):
			_show_pump()
		return
	pause_front()
	if not sim.journey.overdue:pause_panel.counter()

func nearest_station():
	var id:=Stops.nearest(Vector2(sim.player.pos.x,sim.player.pos.z))
	guide.navigate(Stops.SITES[id].at,Vector2(sim.player.pos.x,sim.player.pos.z),sim.player.ride_y)
	sim.journey.push(Stops.SITES[id].name,"Маршрут   ·   "+Guide.units(guide.distance))
	_resume()

func tow_to_station():
	if not _depleted() or not _save_service():return
	if crew and crew.events.mine():crew.events.leave(sim)
	if not sim.tow_to_fuel():
		pause_front()
		return
	guide.select(guide.chosen)
	guide.navigate(Vector2.INF,Vector2(sim.player.pos.x,sim.player.pos.z))
	pause_front()
	if roadside_key()!="":pause_panel.pump()

func interaction_hint()->String:
	var device:=_primary_gamepad()
	if device<0 or device not in Input.get_connected_joypads():return "Enter"
	var sony:=int(Input.get_joy_info(device).get("vendor_id",0))==0x054c
	return "Enter / ×" if sony else "Enter / A"

func _show_pump():
	var id:=roadside_key() if not display.monitor.visible and not is_instance_valid(pause_panel) else ""
	var bay:bool=id=="" and sim.bays.prompt!="" and not display.monitor.visible and not is_instance_valid(pause_panel) and not sim.journey.overdue
	_at_pump.visible=id!="" or bay
	if bay:
		_at_pump.disabled=not sim.bays.offered
		var verb:=" · Отмена" if sim.bays.lane.state=="count" else ""
		_at_pump.text=(interaction_hint()+verb+"   ·   " if sim.bays.offered and not display.touch else "")+sim.bays.prompt
		return
	if id=="":return
	var key:=interaction_hint()+"   ·   " if not display.touch else ""
	_at_pump.disabled=false
	match Stops.SITES[id].kind:
		Stops.FUEL:
			var energy=sim.journey.energy
			var verb:="Зарядить" if energy.electric else "Заправиться"
			if energy.capacity-energy.left<=energy.EMPTY:
				verb="Батарея заряжена" if energy.electric else "Бак полон"
				key=""
				_at_pump.disabled=true
			_at_pump.text=key+verb+"   ·   "+energy.station_price(id,Energy.Market.slot())+"   ·   "+energy.display()
		Stops.WASH:
			var cost:=Stops.wash_price(sim.player.film)
			_at_pump.disabled=cost==0
			_at_pump.text=key+"Мойка   ·   "+UI.money(cost) if cost else "Машина чистая"
		Stops.SHOP:
			_at_pump.text=key+"Сервис   ·   Состояние деталей"

func _update_hud():
	if not is_instance_valid(display):return
	var active:=not is_instance_valid(pause_panel)
	hud.visible=active
	if is_instance_valid(touch_panel):touch_panel.visible=active
	if not active:return
	if event_signs:
		event_signs.update_signs(self)
		if not sim.journey.tour.online and not sim.journey.tour.result.is_empty() and cabin_ready and not sim.journey.overdue:
			events()
			return
	if instruments.visible:instruments.show_readings(sim.player)
	display.render(sim,maxf(0.,sim.clock-_last_stamp))
	var bottom:float=display.left_limit(623. if display.touch else HUD_BOTTOM,16.)
	if display.feedback.visible:bottom=minf(bottom,display.feedback.position.y-10.)
	driving_notices.visible=not display.monitor.visible
	driving_notices.arrange(app.settings,bottom,display.cockpit)
	driving_notices.observe(sim.player,app.settings.get("notices",true),_depleted(),sim.clock,true,false)
	_last_stamp=sim.clock
	_show_pump()
	# Match keyboard precedence and never stack two prompts on the same spot.
	var online_invite:bool=crew!=null and crew.events.prompt.visible
	var fuel:Button=_at_pump if _at_pump.visible else null
	if online_invite or fuel:event_signs.invite.hide()
	if online_invite:driving_notices.actions(crew.events.prompt,fuel)
	elif event_signs.invite.visible:driving_notices.actions(event_signs.invite)
	else:driving_notices.actions(fuel)
	if sim.journey.overdue or field.ruts.blocked():_pause()

func _update_camera_hud():
	if not is_instance_valid(display):return
	display.arrange(camera_mode,app.settings)
	if not display.cockpit:driving_notices.hint.hide()
	var radio := hud.get_node_or_null("RadioDial")
	if radio:radio.place_for_camera(display.cockpit,display.touch)
	instruments.arrange(camera_mode=="cockpit",display.touch,float(app.settings.hud_scale))
	pause_button.visible=display.touch
	if is_instance_valid(event_signs):
		event_signs.arrange(display.cockpit,display.scale_ui)
	if crew:
		crew.arrange(display.cockpit,display.touch,display.scale_ui,display.pulse)


func _apply_shadow_budget(quality:String):
	if not sun_light:return
	Day.sun(sun_light,RenderProfile.tier("shadow-tier",quality))
	if not RenderProfile.option("shadow-tier").is_empty():return
	sun_light.directional_shadow_max_distance*=FrameBudget.DISTANCE[frame_budget.level]
	if frame_budget.level>=2:
		sun_light.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun_light.directional_shadow_split_1=.32

func apply_settings()->void:
	if not app or not sim or not camera or not display:return
	frame_budget.configure_pacing(app.settings)
	var grade:=str(app.settings.quality)
	if grade!=quality_key or _visual_revision!=RenderProfile.generation:
		_visual_revision=RenderProfile.generation
		quality_key=grade
		camera.environment.sky.radiance_size=Sky.RADIANCE_SIZE_256 if grade=="cinematic" else Sky.RADIANCE_SIZE_128
		RenderProfile.environment(camera.environment,grade,true)
		terrain.configure(RenderProfile.tier("surfaces",grade))
		atmosphere.configure(grade)
		terrain.follow(sim.player)
		city.configure(grade)
		village.configure(grade)
		forest.configure(RenderProfile.tier("forest",grade))
		forest.follow(sim.player.pos)
		for binding:Dictionary in wheel_nodes:
			if not binding.has("landscape_finishes"):continue
			Shine.bind(binding.landscape_finishes,terrain,camera.environment,grade)
			for paint:ShaderMaterial in binding.shell_paints:
				paint.set_shader_parameter("detailed",grade in ["high","cinematic"])
		Panels.configure(wheel_nodes[player_index],grade,camera.environment)
		spray.configure(RenderProfile.tier("particles",grade))
		spray.sky(atmosphere)
		tyre_marks.configure(RenderProfile.tier("marks",grade))
	_apply_shadow_budget(grade)
	if is_instance_valid(cockpit_presentation):
		cockpit_presentation.configure_quality(grade)
		# The garage releases its environment when hidden and the valley
		# camera owns its own sky. A mirror is a separate frustum: give it
		# that same environment and enough range to reach the mountains.
		cockpit_presentation.set_mirror_sky(camera.environment)
		for entry in cockpit_presentation.mirrors:
			entry.camera.cull_mask&= ~Landscape.DRIVER_MASK
			entry.far_plane=camera.far
	camera_mode=str(app.settings.camera)
	did_position_camera=false
	sim.player.manual=not sim.player.powertrain.electric and app.settings.transmission=="manual"
	sim.settings.transmission="manual" if sim.player.manual else "auto"
	_build_touch()
	_update_camera_hud()
	if native_audio:native_audio.apply_settings(app.settings)

func _unhandled_key_input(input:InputEvent):
	if not cabin_ready or is_instance_valid(app.popup) or not input is InputEventKey or not input.pressed or input.echo:return
	var code:=CockpitPresentation.Keys.physical(input)
	if crew and not is_instance_valid(pause_panel) and code in [KEY_ENTER,KEY_KP_ENTER] and crew.events.prompt.visible:
		get_viewport().set_input_as_handled()
		events()
		return
	if code==KEY_H and not is_instance_valid(pause_panel) and event_signs and sim.journey.tour.id=="photo":
		event_signs.hint=not event_signs.hint
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(pause_panel) and pause_panel.has_node("ValleyEvents"):
		if code==KEY_ESCAPE:pause_panel.get_node("ValleyEvents").close()
		get_viewport().set_input_as_handled()
		return
	if code in [KEY_ENTER,KEY_KP_ENTER] and not is_instance_valid(pause_panel) and event_signs and event_signs.invite.visible:
		get_viewport().set_input_as_handled()
		events(sim.journey.tour.offer,true)
		return
	if code in [KEY_ENTER,KEY_KP_ENTER] and _at_pump.is_visible_in_tree() and not _at_pump.disabled:
		if code not in CockpitPresentation.Keys.bindings(app.settings).values():
			get_viewport().set_input_as_handled()
			_serve()
			return
	var dedicated:bool=(code in [KEY_M,KEY_F7]) and (input.ctrl_pressed or code not in CockpitPresentation.Keys.bindings(app.settings).values())
	if code==KEY_M and dedicated:
		if in_atlas:_resume()
		else:open_atlas()
		get_viewport().set_input_as_handled()
		return
	if code==KEY_F7 and dedicated:
		display.monitor.visible=not display.monitor.visible
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(pause_panel):
		if code==KEY_C and not in_atlas:
			_cycle_camera()
			get_viewport().set_input_as_handled()
		if code==KEY_ESCAPE:
			if in_atlas:pause_front()
			else:_resume()
			get_viewport().set_input_as_handled()
		return
	super(input)
	if code==KEY_C:
		_update_camera_hud()
		get_viewport().set_input_as_handled()

func _unhandled_input(e:InputEvent):
	if not cabin_ready or is_instance_valid(app.popup):return
	if e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_START,JOY_BUTTON_BACK,JOY_BUTTON_TOUCHPAD]:
		if e.button_index!=JOY_BUTTON_START and not in_atlas:open_atlas()
		elif is_instance_valid(pause_panel):_resume()
		else:_pause()
		get_viewport().set_input_as_handled()
		return
	if e is InputEventJoypadButton and e.pressed:
		if e.button_index==JOY_BUTTON_Y and is_instance_valid(pause_panel) and not in_atlas:
			_cycle_camera()
			get_viewport().set_input_as_handled()
			return
		if e.button_index==JOY_BUTTON_B and is_instance_valid(pause_panel):
			if in_atlas:pause_front()
			else:_resume()
			get_viewport().set_input_as_handled()
			return
		if e.button_index==JOY_BUTTON_A and not is_instance_valid(pause_panel):
			if crew and crew.events.prompt.visible:events()
			elif event_signs and event_signs.invite.visible:events(sim.journey.tour.offer,true)
			elif _at_pump.is_visible_in_tree() and not _at_pump.disabled:_serve()
			else:
				super(e)
				return
			get_viewport().set_input_as_handled()
			return
	if not is_instance_valid(pause_panel):super(e)

func _interrupt()->void:
	if is_instance_valid(driving_notices):
		driving_notices.hint.hide()
		driving_notices.hide()
	_hide_radio()
	triggers.close()
	orbit.release()
	reset_hold=-1.
	in_atlas=false
	glance_key=0
	cockpit_looking=false
	if is_instance_valid(app.toast):app.toast.hide()
	sim.pause()
	civil_view.set_paused(true)
	native_audio.set_paused(true)
	equipment.set_quiet(true)
	pulses.clear()
	sim.pending_pulses.clear()
	if is_instance_valid(pause_panel):
		pause_panel.hide()
		pause_panel.queue_free()
	pause_panel=Paused.new()
	pause_panel.name="ValleyPause"
	UI.place(pause_panel,app.canvas,Rect2(0,0,1920,1080))
	_update_hud()

var event_signs
var visual_peer

func events(key:="",invite:=false):
	if not _save_service():return
	_interrupt()
	preload("res://scripts/roam/tour_board.gd").new().open(app,guide,self,key,invite)

func meet_visuals():
	var other=sim.journey.tour.peer
	if visual_peer==other:return
	var index:int=sim.cars.find(visual_peer) if visual_peer else -1
	if index>0:
		traffic.leave(self,index,visual_peer.spec.id)
		sim.cars.remove_at(index)
	visual_peer=other
	if other:
		traffic.join(self,other)
		sim.cars.append(other)

func _pause():
	if not cabin_ready or is_instance_valid(pause_panel):return
	pause_front()

func pause_front():
	_interrupt()
	_save_service()
	pause_panel.build(self)
	if crew:crew.panel(self,pause_panel)

# Do not advertise a room or touch the live simulation until the relay has
# admitted us. Backing out during connection leaves a purely solo drive.
func invite_friend(person:Dictionary):
	if crew or not opening.is_empty() or not cabin_ready or not is_instance_valid(pause_panel):return
	if not is_instance_valid(app.popup) or not app.popup.has_meta("friends_screen"):return
	if not app.social.registered() or not app.social.connected_slot():return
	if app.online_session and not app.online_session.role.is_empty():return
	var channel=preload("res://scripts/network/native_online_session.gd").new(app.catalog)
	if app.online_session:channel.relays=app.online_session.relays.duplicate()
	var id:String=sim.player.spec.id
	opening={"channel":channel,"dialog":app.popup,"pilot":app.social.pilot,"target":person.id,"until":Time.get_ticks_msec()+25000}
	if not channel.host({"name":str(app.social.info.self.name).left(14),"mode":"roam","site":guide.chosen,
			"track_id":"blackstone-valley","car_id":id,"paint":app.paint_index(id),"style":app.style_index(id)}):
		_cancel_invite(true)
		return
	app.social.changed.emit()

func _cancel_invite(failed:=false):
	if opening.is_empty():return
	opening.channel.leave()
	opening={}
	if failed:
		app.social.message="Нет связи с сервером поездок. Попробуй пригласить ещё раз."
		app.social.changed.emit()

func _poll_invite(delta:float):
	if not is_instance_valid(app.popup) or app.popup!=opening.dialog or not is_instance_valid(pause_panel) or not cabin_ready:
		_cancel_invite()
		return
	var social=app.social
	var channel=opening.channel
	if social.pilot!=opening.pilot or not social.connected_slot() or not social.registered() or (app.online_session and not app.online_session.role.is_empty()):
		_cancel_invite(true)
		return
	channel.step(delta)
	if Time.get_ticks_msec()>opening.until or channel.status in ["closed","refused","invalid-room","bad-url","wrong-version"]:
		_cancel_invite(true)
		return
	if not channel.connected:return
	channel.start()
	if not channel.net.launched:return
	if app.online_session:app.online_session.leave()
	app.online_session=channel
	app.radio.enter(true,app.settings,channel.link)
	channel.leader_changed.connect(app._show_leader)
	crew=Convoy.new(channel)
	crew.net.soil.adopt_drive(field)
	sim.player.online_driver=true
	sim.player.paint_index=channel.config.paint
	sim.player.style_index=channel.config.style
	crew.build(self)
	_update_camera_hud()
	var card=pause_panel.get_node_or_null("SoloInvite")
	if card:
		card.hide()
		card.queue_free()
		crew.panel(self,pause_panel)
		app.dialog_opener=pause_panel.find_child("ConvoyFriends",true,false)
	social.schedule_invite(channel,{"id":opening.target})
	opening={}
	social.changed.emit()

func open_atlas():
	if field.ruts.blocked() or not _save_service():
		pause_front()
		return
	_interrupt()
	in_atlas=true
	guide.follow(sim.player,sim.journey)
	pause_panel.atlas(self)

func _resume():
	if not is_instance_valid(pause_panel):return
	if not _save_service() or (field.ruts.blocked() and not field.ruts.retry_storage()) or _depleted():
		pause_front()
		return
	in_atlas=false
	pause_panel.hide()
	pause_panel.queue_free()
	pause_panel=null
	touch_input={"throttle":0.,"brake":0.,"steer":0.,"handbrake":false}
	sim.resume()
	civil_view.set_paused(false)
	native_audio.set_paused(false)
	equipment.set_quiet(false)
	_last_stamp=sim.clock
	_update_hud()

func cancel_job():
	sim.journey.cancel()
	guide.job=""
	_resume()

func accept_here(id:String,advanced:bool):
	if sim.request_job(id,advanced):
		guide.mission(id)
		guide.pro=advanced
		_resume()

func travel(site:String,id:String="",advanced:=false):
	if not sim.travel(field.spawn(site)):
		pause_front()
		return
	guide.select(site)
	if guide.pin.is_finite() and guide.pin.distance_to(guide.start_point())<20.:
		guide.navigate(Vector2.INF,guide.start_point())
	if id!="":accept_here(id,advanced)
	else:_resume()
	if guide.pin.is_finite():guide.navigate(guide.pin,guide.start_point())

func restart_trip():
	sim.restart()
	if sim.journey.overdue:pause_front()
	else:_resume()

func recover():
	sim.respawn()
	_resume()

func change_car(id:String):
	if id==str(sim.player.spec.id):
		_resume()
		return
	if id not in app.profile.data.ownedCars:return
	if crew:crew.forget(self)
	if not sim.swap(id):
		pause_front()
		return
	# swap() already replaced sim.cars. The old solo AI rig is still in
	# the view until _build_cars() frees the old player hierarchy.
	if visual_peer and car_nodes.size()==2:
		traffic.leave(self,1,visual_peer.spec.id)
		visual_peer=null
	app._select_owned_car(id)
	app.viewed_index=app.catalog.cars.find(app.car())
	source_car=app.car()
	orbit.cancel()
	cabin_ready=false
	set_process(false)
	set_process_unhandled_input(false)
	set_process_unhandled_key_input(false)
	if DisplayServer.get_name()!="headless":
		_loading_screen(source_track,source_car.name,0.)
		await _loading_step("Меняем машину",32.)
	await _prepare_car()
	civil_view.set_paused(true)
	native_audio.set_paused(true)
	equipment.set_quiet(true)
	apply_settings()
	spray.reset_session()
	tyre_marks.contacts.clear()
	glance_weight=0.
	cockpit_look=Vector2.ZERO
	if is_instance_valid(loading_card):
		await _loading_step("Готовим камеры",96.)
		await _prime()
	_update_visuals(0.)
	_release()
	_resume()

func leave(destination:String)->void:
	if crew:app.request_room_exit(_leave_drive.bind(destination))
	else:_leave_drive(destination)

func _leave_drive(destination:String)->void:
	if not _save_service():
		pause_front()
		return
	cabin_ready=false
	_cancel_invite()
	if crew:
		guide.friends.clear()
		crew.session.leave()
		crew=null
	_release_coatings()
	guide.select(guide.chosen)
	if destination=="workshop":
		app.workshop_return="valley"
		app.viewed_index=app.catalog.cars.find(app.car())
	super.leave(destination)
