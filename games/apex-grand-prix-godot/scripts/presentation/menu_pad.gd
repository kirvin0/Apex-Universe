extends RefCounted
## The desktop port has directional UI actions but may have no joy buttons
## for accept/cancel. Let Godot handle Button, OptionButton, text and sliders.
const Look=preload("res://scripts/presentation/race_look.gd")
var device:=-1

static func bind():
	for pair in [["ui_accept",JOY_BUTTON_A],["ui_cancel",JOY_BUTTON_B]]:
		var press:=InputEventJoypadButton.new()
		press.device=-1
		press.button_index=pair[1]
		if not InputMap.action_has_event(pair[0],press):
			InputMap.action_add_event(pair[0],press)

func lost(id:int,connected:bool):
	if not connected and id==device:device=-1

static func _planner(app):
	if app.screen=="valley" and is_instance_valid(app.body) and not app.canvas.has_node("ValleyEvents"):
		return app.body.get_node_or_null("ValleyPlan")
	if app.screen=="race" and is_instance_valid(app.race_view) and is_instance_valid(app.race_view.pause_panel):
		return app.race_view.pause_panel.get_node_or_null("ValleyPlan")
	return null

static func _available(item:Control)->bool:
	return is_instance_valid(item) and item.is_visible_in_tree() and not item.is_queued_for_deletion() and item.focus_mode==Control.FOCUS_ALL and not (item is BaseButton and item.disabled)

static func _seed(app,scope:Control):
	var preferred:String=""
	if scope==app.body:
		match app.screen:
			"home":preferred="HomePrepareRace"
			"races":preferred="Venue%d"%app.catalog.tracks.find(app.track())
			"start":preferred="Continue"
			"valley":preferred="ValleyGo"
			"garage":preferred="CockpitReturn" if app.garage_angle=="cockpit" else "Car%d"%app.viewed_index
			"settings":preferred="SettingsTab_"+app.settings_page
			"career":preferred="CareerTab_"+app.career_tab
			"briefing":preferred="BriefingStart"
			"workshop":preferred="WorkshopBack"
	elif scope.has_meta("lobby_controller"):preferred="OnlineMap"
	if preferred!="":
		var candidate:=scope.find_child(preferred,true,false) as Control
		if _available(candidate):return candidate
	for candidate:Control in scope.find_children("*","Control",true,false):
		if _available(candidate):return candidate
	return null

func handle(app,event:InputEvent)->bool:
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion):return false
	if event is InputEventJoypadButton and not event.pressed:return false
	if event is InputEventJoypadMotion and absf(event.axis_value)<.17:return false
	var popup:bool=is_instance_valid(app.popup)
	var driving:bool=app.screen=="race"
	var pause:Control=app.race_view.pause_panel if driving and is_instance_valid(app.race_view) and is_instance_valid(app.race_view.pause_panel) else null
	# During driving, never turn an input into a click on a HUD button.
	if driving and not popup and not pause and not (is_instance_valid(app.race_view) and app.race_view.results_shown):return false
	device=event.device
	if event is InputEventJoypadButton:
		if event.button_index==JOY_BUTTON_B:
			if popup:
				app._menu_sound("back")
				app._close_dialog()
			elif not driving:
				app._menu_sound("back")
				app._back_from_menu()
			else:return false
			return true
		if not popup and not driving and event.button_index==JOY_BUTTON_BACK:
			app._menu_sound("open")
			app.Routes.search(app)
			return true
		if not popup:
			var page=_planner(app)
			if page:
				match event.button_index:
					JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER:
						app._menu_sound("page")
						page._cycle(1 if event.button_index==JOY_BUTTON_RIGHT_SHOULDER else -1)
						return true
					JOY_BUTTON_RIGHT_STICK:
						app._menu_sound("pick")
						page.chart.pad_select()
						return true
					JOY_BUTTON_X:
						app._menu_sound("release")
						page.chart.pin(Vector2.INF)
						return true
			if event.button_index==JOY_BUTTON_Y and app.screen in ["home","valley"]:
				app._menu_sound("open")
				app._online()
				return true
	var accept:=event.is_action_pressed("ui_accept")
	var direction:=-1
	for side in 4:
		if event.is_action_pressed(["ui_left","ui_up","ui_right","ui_down"][side]):
			direction=side
			break
	if not accept and direction<0:return false
	var scope:Control=app.popup if popup else pause if pause else app.canvas if driving else app.body
	if not is_instance_valid(scope):return false
	var owner:Control=app.get_viewport().gui_get_focus_owner()
	if not _available(owner) or ((popup or pause) and not scope.is_ancestor_of(owner)):
		var initial:Control=_seed(app,scope)
		if initial:
			initial.grab_focus()
			return not accept
		return true
	# Stop direction buttons escaping a modal and activating a control on
	# the dimmed screen beneath it. Keep native slider and text editing.
	if (popup or pause) and direction>=0 and not (owner is Slider or owner is LineEdit or owner is ItemList):
		var next:=owner.find_valid_focus_neighbor(direction)
		if next and not scope.is_ancestor_of(next):return true
	return false

func tick(app,delta:float):
	if device<0 or is_instance_valid(app.popup):return
	var page=_planner(app)
	var inspect:bool=app.screen in ["start","home","garage","workshop"]
	if not page and not inspect:return
	var aim:=Look.stick(device)
	var zoom:=Input.get_joy_axis(device,JOY_AXIS_TRIGGER_LEFT)-Input.get_joy_axis(device,JOY_AXIS_TRIGGER_RIGHT)
	if absf(zoom)<.09 or app.screen=="workshop":zoom=0.
	if aim.is_zero_approx() and is_zero_approx(zoom):return
	var dt:=minf(.06,delta)
	if page:
		page.chart.pad_motion(aim,zoom,dt)
	else:
		if app.screen=="garage" and app.garage_angle=="cockpit":app._set_garage_angle("body")
		if not aim.is_zero_approx():app.world.orbit_camera(Vector2(aim.x*430.,aim.y*169.)*dt)
		if zoom!=0.:app.world.zoom(zoom*4.*dt)
