extends RefCounted

const UI = preload("res://scripts/presentation/ui.gd")
const CareerScreen = preload("res://scripts/presentation/career_screen.gd")
const PANEL := Color("ffffff")
const EDGE := Color("c8cdd8")
const LEVELS := {"easy":"Новички","normal":"Средний","hard":"Быстрые","insane":"Эксперты"}

static func build(app) -> void:
	var event: Dictionary = app.active_event
	if event.is_empty(): return
	var venue: Dictionary = app.track(event.trackId)
	var car: Dictionary = app.car()
	var rule: Dictionary = app.catalog.regulations.get(event.regulationId,app.catalog.regulations.free)
	app.weekend.configure(event,app.selected_car,event.trackId,app.career.active_setup(app.selected_car),rule)
	var status: Dictionary = app.career.event_status(event.id,app.selected_car)
	var ready: Dictionary = app.weekend.can_start(status.inspection)
	var difficulty: String = app.career.event_difficulty(event,app.settings.get("difficulty","normal"))
	var quote: Dictionary = app.career.event_reward_preview(event,difficulty)
	var body: Control = app.body
	app.FuelStation.shortcut(app,body,Rect2(1520,103,339,54))
	var league := str(CareerScreen.LEAGUE_NAMES.get(event.leagueId,"Лига MOTERRAIN"))
	app._menu_text(body,"Карьера  /  "+league,Rect2(56,115,1430,37),22,UI.PRIMARY,560)
	var photo := Rect2(56,180,1038,465)
	app._venue_picture(body,venue.id,photo)
	app._photo_shade(body,photo)
	var format := "Драг · 402 м" if event.mode == "drag" else ("1 круг" if int(event.laps) == 1 else "%d %s" % [event.laps,"круга" if int(event.laps) in [2,3,4] else "кругов"])
	app._menu_text(body,venue.name,Rect2(86,437,650,40),25,UI.WHITE,530)
	var title: Label = app._menu_text(body,event.title,Rect2(82,487,969,83),56,UI.WHITE,700)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	app._menu_text(body,"%s   ·   Соперники: %d (%s)" % [format,event.opponents,LEVELS.get(difficulty,"Средний")],Rect2(86,581,970,41),22,UI.WHITE,540)
	UI.plate(body,Rect2(906,200,163,105),Color("ffffffef"))
	app._track_outline(body,venue,Rect2(922,217,131,72),UI.PRIMARY,2.4,true)

	_panel(body,Rect2(56,664,1038,299))
	app._picture(body,"res://assets/thumbnails/%s.png"%car.id,Rect2(75,678,213,114))
	app._menu_text(body,"МАШИНА",Rect2(310,688,382,31),17,UI.SECONDARY,660)
	app._menu_text(body,car.name,Rect2(308,725,385,66),34,UI.TEXT,680)
	var tune := UI.button("Настроить машину  →",app._open_workshop.bind("briefing"))
	tune.name = "BriefingWorkshop"
	UI.place(tune,body,Rect2(708,720,356,64))
	UI.rule(body,Rect2(84,806,981,1),EDGE)
	app._menu_text(body,"Коробка передач",Rect2(84,840,370,60),22,UI.SECONDARY,580)
	if bool(car.powertrain.get("electric",false)) or event.mode == "drag":
		var locked_text := "Электрический привод" if bool(car.powertrain.get("electric",false)) else "Механика · правило драга"
		app._menu_text(body,locked_text,Rect2(600,840,464,60),22,UI.TEXT,600).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	else:
		var group := ButtonGroup.new()
		for i in 2:
			var id := "auto" if i == 0 else "manual"
			var button := UI.button("Автомат" if i == 0 else "Механика",app._set_transmission.bind(id))
			button.name = "BriefingGearbox_"+id
			button.toggle_mode = true
			button.button_group = group
			button.button_pressed = app.transmission == id
			button.add_theme_stylebox_override("pressed",UI.box(Color("eceffd"),UI.PRIMARY,5))
			UI.place(button,body,Rect2(637+i*217,840,210,60))

	_panel(body,Rect2(1115,180,747,783))
	app._menu_text(body,"Условия и награды",Rect2(1148,212,680,59),37,UI.TEXT,680)
	app._menu_text(body,"За финиш · без отдельных бонусов",Rect2(1149,299,675,38),22,UI.SECONDARY,570)
	var base: Label = app._menu_text(body,app._finish_payout_estimate(quote),Rect2(1148,347,676,58),36,UI.PRIMARY,650)
	base.name = "BriefingPayout"
	var rating_text := "Этап не влияет на повышение"
	if quote.championship:
		rating_text = "До +%d очков к повышению за лучший финиш" % quote.rating if quote.rating > 0 else "Лучший результат на этапе уже даёт максимум очков"
	var rating: Label = app._menu_text(body,rating_text,Rect2(1149,451,675,43),20,UI.TEXT,580)
	rating.name = "BriefingRating"
	if not quote.firstWin.is_empty():
		var bonus: Label = app._menu_text(body,"Первая победа: ещё +%s и +%d XP" % [UI.money(quote.firstWin.credits),quote.firstWin.xp],Rect2(1149,507,675,42),21,UI.TEXT,550)
		bonus.name = "BriefingFirstWin"
	var detail := "Выплата зависит от места и чистоты гонки. Верхняя граница — за чистую победу."
	if event.has("driftTargetSeconds"):
		detail = "Для зачёта этапа: не менее %d с в заносе. Верхняя граница — за чистую победу с выполненной целью." % int(event.driftTargetSeconds)
	_wrap(app,detail,Rect2(1149,568,675,87),20,UI.SECONDARY)
	var mission: Dictionary = app.career.league_mission(str(event.get("id","")))
	var rule_y := 688.0
	if not mission.is_empty():
		var mission_text := "%s · %s — %s" % ["МИССИЯ ВЫПОЛНЕНА" if mission.claimed else "МИССИЯ ЭТАПА",str(mission.title),str(mission.description)]
		mission_text += "\nУже получена" if mission.claimed else "\nНаграда: %s + %d XP" % [UI.money(mission.rewardCredits),int(mission.rewardXp)]
		var mission_label: Label = app._menu_text(body,mission_text,Rect2(1149,656,675,47),16,UI.PRIMARY if not mission.claimed else CareerScreen.TEAL,540)
		mission_label.name = "BriefingLeagueMission"
		mission_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rule_y = 710.0
	UI.rule(body,Rect2(1149,rule_y,675,1),EDGE)

	var action_text := "На старт  →"
	var hint := "Допуск получен. Настройки машины применятся на старте."
	if not status.canEnter:
		action_text = "Исправить в мастерской  →"
		hint = "Машина не допущена."
		for check: Dictionary in status.inspection.checks:
			if not check.ok:
				hint += "  "+str(check.name)+" · "+str(check.get("detail",""))
				break
	elif rule.get("parc",false) and not ready.ok:
		action_text = "На квалификацию  →"
		hint = "Квалификация задаст стартовую решётку. За неё награда не начисляется."
	elif not app.weekend.state.grid.is_empty():
		hint = "Стартовая решётка готова. Часть настроек зафиксирована регламентом."
	_wrap(app,hint,Rect2(1149,721,675,89),22,UI.SECONDARY)
	var start := UI.button(action_text,app._briefing_start,true)
	start.name = "BriefingStart"
	UI.slanted(start,true)
	UI.place(start,body,Rect2(1149,825,675,79))
	var back := UI.button("←  Назад",app._leave_briefing)
	back.name = "BriefingBack"
	UI.place(back,body,Rect2(56,984,221,58))
	app._menu_text(body,"Esc · Назад",Rect2(305,992,630,44),18,UI.SECONDARY,550)

static func _panel(parent: Control, rect: Rect2) -> void:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",UI.box(PANEL,EDGE,14))
	UI.place(panel,parent,rect)

static func _wrap(app, caption: String, rect: Rect2, size: int, color: Color) -> void:
	var label: Label = app._menu_text(app.body,caption,rect,size,color,500)
	label.clip_text = false
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
