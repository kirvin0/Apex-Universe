extends RefCounted

const UI = preload("res://scripts/presentation/ui.gd")
const Weekend = preload("res://scripts/engineering/native_weekend.gd")
const TABS = [
	["season", "Мой сезон"],
	["leagues", "Лиги"],
	["events", "События"],
	["contracts", "Контракты"],
	["venues", "Мастерство трасс"],
	["profile", "Статистика пилота"],
]
const ENTRY_LABELS := {"locked":"Закрыто","workshop":"В мастерскую","qualifying":"На квалификацию","race":"На старт"}
const FIELD_NAMES := {"easy":"Новички","normal":"Средний","hard":"Быстрые","insane":"Эксперты"}
const GOALS = {"finishes":"Финиши", "clean":"Чистые заезды", "podiums":"Подиумы", "tracks":"Разные трассы", "cars":"Разные машины"}

static func build(app, parent: Control) -> void:
	var data: Dictionary = app.profile.data
	UI.place(UI.label("Карьера",53),parent,Rect2(70,112,840,87))
	var badge := UI.label("УРОВЕНЬ %d     ·     %d XP" % [app.career.level(data.xp),data.xp],22,UI.GOLD)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.place(badge,parent,Rect2(1420,133,430,52))
	UI.rule(parent,Rect2(70,223,1780,1))

	var sidebar := VBoxContainer.new()
	sidebar.add_theme_constant_override("separation",9)
	UI.place(sidebar,parent,Rect2(70,258,317,540))
	for tab in TABS:
		var active: bool = app.career_tab == tab[0]
		var choice := UI.button(tab[1],_tab.bind(app,tab[0]))
		UI.slanted(choice,active)
		choice.name = "CareerTab_"+tab[0]
		choice.alignment = HORIZONTAL_ALIGNMENT_LEFT
		choice.get_theme_stylebox("normal").content_margin_left = 30
		choice.custom_minimum_size.y = 52
		sidebar.add_child(choice)
	UI.rule(parent,Rect2(413,258,1,744))

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	UI.place(scroll,parent,Rect2(455,258,1395,744))
	var content := UI.column(scroll,20)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	match app.career_tab:
		"season": _season(app,content)
		"events": _events(app,content)
		"contracts": _contracts(app,content)
		"venues": _venues(app,content)
		"profile": _profile(app,content)
		_: _leagues(app,content)

static func _tab(app,id: String) -> void:
	app.career_tab = id
	app.show_screen("career")
	var tab_button := app.body.find_child("CareerTab_"+id,true,false) as Control
	if tab_button:
		tab_button.grab_focus()

static func _card(parent: Node, emphasis: bool = false) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := UI.box(Color("24425c65") if emphasis else Color("1a304544"),UI.GOLD if emphasis else UI.LINE,5)
	style.set_border_width_all(0)
	style.border_width_top = 1
	style.content_margin_left = 26
	style.content_margin_right = 26
	style.content_margin_top = 22
	style.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel",style)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	return UI.column(panel,14)

static func _description(value: String, size: int = 19) -> Label:
	var description := UI.label(value,size,UI.MUTED)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return description

static func _metric(parent: Node,title: String,value: String) -> void:
	var block := UI.column(parent,3)
	block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	block.add_child(UI.label(value,31))
	block.add_child(UI.label(title,16,UI.MUTED))

static func _divider(parent: Node) -> void:
	var rule := ColorRect.new()
	rule.color = UI.LINE
	rule.custom_minimum_size.y = 1
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rule)

static func _cell(parent: Node,value: String,width: int,color: Color = UI.WHITE,font_size: int = 22) -> Label:
	var label := UI.label(value,font_size,color)
	label.custom_minimum_size.x = width
	parent.add_child(label)
	return label

static func _progress(parent: Node,value: float,maximum: float) -> void:
	var bar := ProgressBar.new()
	bar.custom_minimum_size.y = 8
	bar.max_value = maxf(1,maximum)
	bar.value = value
	bar.show_percentage = false
	parent.add_child(bar)

static func _season(app,parent: Node) -> void:
	var progress: Dictionary = app.career.promotion_progress()
	var league: Dictionary = progress.league
	var choice: Dictionary = app.career.next_season_event(app.selected_car)
	var hero := _card(parent,true)
	hero.add_child(UI.label(str(league.name).to_upper()+"   /   СЛЕДУЮЩИЙ ЗАЕЗД",18,UI.GOLD))
	if choice.is_empty():
		hero.add_child(_description("В этой лиге пока нет открытых этапов. В календаре указаны требования к каждому заезду."))
		hero.add_child(UI.button("Открыть календарь",_tab.bind(app,"events"),true))
	else:
		var event: Dictionary = choice.event
		var status: Dictionary = app.career.event_status(event.id,choice.carId)
		var venue: Dictionary = app.track(event.trackId)
		var row := UI.row(hero,32)
		var photo := TextureRect.new()
		photo.texture = load("res://assets/venues/%s.webp" % venue.id)
		photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		photo.custom_minimum_size = Vector2(384,220)
		row.add_child(photo)
		var info := UI.column(row,9)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(UI.label(event.title,43))
		info.add_child(_description(str(venue.name)+"   ·   "+_format(event),21))
		info.add_child(UI.label(choice.goal,25,UI.GOLD))
		if event.has("driftTargetSeconds"):
			info.add_child(_description("Для зачёта проведи в заносе %d с." % event.driftTargetSeconds))
		if not status.canEnter:
			info.add_child(_description(_event_eligibility(app,event,status)))
		var action_name := str(ENTRY_LABELS[_event_route(app,event,status,choice.carId)])
		if choice.carId != app.selected_car:
			action_name += " · "+str(app.career.car(choice.carId).name)
		var start := UI.button(action_name,_event.bind(app,event,choice.carId),true)
		start.name = "SeasonStart"
		start.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		info.add_child(start)
		var details := UI.row(hero,24)
		_metric(details,"Личный результат","%d место" % choice.best if choice.best else "Первый старт" if not app.profile.data.eventStats.get(event.id,{}).get("starts",0) else "Без зачёта")
		if not choice.wins and event.has("firstWinBonus"):
			_metric(details,"Бонус за первую победу",UI.money(event.firstWinBonus.credits)+"  +  %d XP" % event.firstWinBonus.xp)
	var promotion := _card(parent)
	if league.promotionPoints > 0:
		promotion.add_child(UI.label("Для перехода в следующую лигу",30))
		var stats := UI.row(promotion,32)
		_metric(stats,"Рейтинг","%d / %d" % [progress.points,league.promotionPoints])
		_metric(stats,"Этапы с подиумом","%d / %d" % [progress.podiums,league.promotionPodiums])
		var trial: Dictionary = app.career.event(league.promotionEvent)
		_metric(stats,trial.get("title","Контрольный этап"),"Победа есть" if progress.trialWon else "Нужна победа")
		_progress(promotion,progress.points,league.promotionPoints)
		promotion.add_child(_description("В рейтинг идёт лучший результат каждого этапа. Подиум засчитывается один раз за этап."))
	else:
		promotion.add_child(UI.label("Высшая лига",32))
		promotion.add_child(_description("Все лиги открыты. В календаре можно выбрать этап и улучшить свой результат."))

static func _format(event: Dictionary) -> String:
	var distance := "Драг · 402 м" if event.mode == "drag" else "Круги: %d   ·   Соперники: %d" % [event.laps,event.opponents]
	return distance+"   ·   "+str(FIELD_NAMES.get(event.difficulty,event.difficulty))

static func _leagues(app,parent: Node) -> void:
	var progress: Dictionary = app.career.promotion_progress()
	var current: Dictionary = progress.league
	var summary := _card(parent,true)
	var intro := UI.row(summary,28)
	var identity := UI.column(intro,3)
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.add_child(UI.label("ТЕКУЩАЯ ЛИГА",16,UI.GOLD))
	identity.add_child(UI.label(str(current.name),58))
	identity.add_child(UI.label(str(current.title),20,UI.MUTED))
	var action := UI.button("К календарю  →",_tab.bind(app,"events"),true)
	action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	intro.add_child(action)
	_divider(summary)
	var stats := UI.row(summary,24)
	_metric(stats,"Рейтинг лиги","%d" % progress.points)
	_metric(stats,"Очки чемпионата","%d" % progress.championshipPoints)
	_metric(stats,"Разные подиумы","%d" % progress.podiums)

	var bottom := UI.row(parent,20)
	var promotion := _card(bottom)
	promotion.custom_minimum_size.x = 505
	promotion.add_child(UI.label("Повышение",32))
	if current.promotionPoints > 0:
		promotion.add_child(UI.label("Рейтинг  %d / %d" % [progress.points,current.promotionPoints],22))
		_progress(promotion,progress.points,current.promotionPoints)
		promotion.add_child(UI.label("Разные подиумы  %d / %d" % [progress.podiums,current.promotionPodiums],22))
		_progress(promotion,progress.podiums,current.promotionPodiums)
		var trial: Dictionary = app.career.event(current.promotionEvent)
		var trial_title := str(trial.get("title","Контрольный этап"))
		promotion.add_child(_description(("Победа получена · " if progress.trialWon else "Нужна победа · ")+trial_title))
	else:
		promotion.add_child(_description("Ты выступаешь в высшей лиге чемпионата."))

	var table := _card(bottom)
	table.add_child(UI.label("Таблица лиг",32))
	var head := UI.row(table,16)
	_cell(head,"Лига",188,UI.MUTED,17).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cell(head,"Рейтинг",107,UI.MUTED,17)
	_cell(head,"Очки",78,UI.MUTED,17)
	for league in app.catalog.career.LEAGUES:
		_divider(table)
		var line := UI.row(table,16)
		var current_league: bool = league.id == current.id
		_cell(line,str(league.name),188,UI.GOLD if current_league else UI.WHITE).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_cell(line,"%d" % app.profile.data.leagueProgress.ratingByLeague.get(league.id,0),107)
		_cell(line,"%d" % app.profile.data.leagueProgress.championshipPointsByLeague.get(league.id,0),78)

static func _events(app,parent: Node) -> void:
	var heading := UI.row(parent)
	_cell(heading,"Календарь событий",420,UI.WHITE,39).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(UI.label("Допуск для "+str(app.car().name),20,UI.MUTED))
	var picker := OptionButton.new()
	picker.name = "CalendarLeague"
	var leagues: Array = app.catalog.career.LEAGUES
	var selected: String = app.career_calendar_league if not app.career_calendar_league.is_empty() else app.profile.data.leagueProgress.unlockedLeague
	for league in leagues:
		picker.add_item(str(league.name))
		if league.id == selected:
			picker.select(picker.item_count-1)
	picker.item_selected.connect(func(index):
		app.career_calendar_league = str(leagues[index].id)
		_tab(app,"events"))
	heading.add_child(picker)
	for league in leagues:
		if league.id != selected: continue
		var table := _card(parent,league.id == app.profile.data.leagueProgress.unlockedLeague)
		table.add_child(UI.label(str(league.name),29,UI.GOLD))
		for event in app.catalog.career.CAREER_EVENTS:
			if event.leagueId != league.id:
				continue
			_divider(table)
			var status: Dictionary = app.career.event_status(event.id,app.selected_car)
			var row := UI.row(table,26)
			var description := UI.column(row,5)
			description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			description.add_child(UI.label(event.title,26))
			var venue: Dictionary = app.track(event.trackId)
			var mode := _format(event)
			description.add_child(_description("%s   ·   %s" % [venue.name,mode],17))
			var best := int(app.profile.data.leagueProgress.bestPositionByEvent.get(event.id,0))
			if best: description.add_child(_description("Лучшее место · %d" % best,17))
			var eligibility := _description(_event_eligibility(app,event,status),18)
			eligibility.custom_minimum_size.x = 340
			eligibility.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			if status.canEnter:
				eligibility.add_theme_color_override("font_color",UI.GOLD)
			row.add_child(eligibility)
			var action := UI.button(ENTRY_LABELS[_event_route(app,event,status,app.selected_car)],_event.bind(app,event,app.selected_car),status.canEnter)
			action.custom_minimum_size.x = 205
			action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			action.disabled = not status.unlocked
			row.add_child(action)

static func _event_eligibility(app,event: Dictionary,status: Dictionary) -> String:
	if not status.leagueUnlocked:
		return "Требуется лига "+str(app.career.league(event.leagueId).name)
	if not status.levelUnlocked:
		return "Требуется уровень %d" % event.unlockLevel
	if not status.previousWon:
		var previous: Dictionary = app.career.event(event.get("requiresWin",""))
		return "Нужна победа · "+str(previous.get("title","предыдущий этап"))
	for check in status.inspection.checks:
		if not check.ok:
			return str(check.name)+" · "+str(check.get("detail",""))
	return "Допуск получен"

static func _event_route(app,event: Dictionary,status: Dictionary,car_id: String) -> String:
	if not status.unlocked: return "locked"
	if not status.canEnter: return "workshop"
	var rule: Dictionary = app.catalog.regulations[event.regulationId]
	if rule.get("parc",false):
		# Preview eligibility without disturbing the active qualifying grid.
		var preview := Weekend.new()
		preview.state = app.weekend.state.duplicate(true)
		preview.configure(event,car_id,event.trackId,app.career.active_setup(car_id),rule)
		if not preview.can_start(status.inspection).ok: return "qualifying"
	return "race"

static func _event(app,event: Dictionary,car_id: String = "") -> void:
	if car_id.is_empty(): car_id = app.selected_car
	if car_id not in app.profile.data.ownedCars: return
	var status: Dictionary = app.career.event_status(event.id,car_id)
	if not status.unlocked:
		app.notify(_event_eligibility(app,event,status))
		return
	app._select_owned_car(car_id)
	app.active_event = event
	app.track_id = str(event.trackId)
	app.laps = int(event.laps)
	app.opponents = int(event.opponents)
	app.difficulty = str(event.difficulty)
	if not status.canEnter:
		app.show_screen("workshop")
		app.notify(_event_eligibility(app,event,status))
	elif _event_route(app,event,status,car_id) == "qualifying":
		app.start_engineering("qualifying")
	else:
		app._start_race()

static func _contracts(app,parent: Node) -> void:
	var daily := _card(parent)
	daily.add_theme_constant_override("separation",10)
	daily.add_child(UI.label("Ежедневные задания",34))
	for contract in app.career.daily_contracts():
		_divider(daily)
		var row := UI.row(daily,20)
		var details := UI.column(row,3)
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		details.add_child(UI.label(contract.title,23))
		details.add_child(_description(str(contract.get("text","")),17))
		var reward := "Получено" if contract.complete else "%s  +  %d XP" % [UI.money(contract.credits),contract.xp]
		row.add_child(UI.label(reward,19,UI.GOLD if contract.complete else UI.MUTED))

	parent.add_child(UI.label("Спонсоры",34))
	var sponsors := UI.row(parent,18)
	for sponsor in app.catalog.programs.SPONSORS:
		var active: bool = app.profile.data.programs.activeSponsor == sponsor.id
		var card := _card(sponsors,active)
		card.add_theme_constant_override("separation",10)
		card.custom_minimum_size.x = 362
		var progress: Dictionary = app.career.sponsor_progress(sponsor.id)
		card.add_child(UI.label(sponsor.name,26))
		var description := _description(sponsor.description,18)
		description.custom_minimum_size.y = 48
		card.add_child(description)
		_divider(card)
		for step in progress.steps:
			var line := UI.row(card)
			_cell(line,str(GOALS.get(step.key,step.key)),150,UI.MUTED,17).size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(UI.label("%d / %d" % [step.current,step.target],18,UI.GOLD if step.done else UI.WHITE))
		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.add_child(spacer)
		card.add_child(UI.label("%s  +  %d XP" % [UI.money(progress.credits),progress.xp],19,UI.GOLD))
		var finished: bool = progress.state.finished
		var action := UI.button("Продлить" if finished else "Активный контракт" if active else "Выбрать контракт",_sponsor.bind(app,sponsor.id,finished),finished)
		action.disabled = active and not finished
		card.add_child(action)

static func _sponsor(app,id: String,renew: bool) -> void:
	var success: bool = app.profile.transact(func():return app.career.renew_sponsor(id) if renew else app.career.select_sponsor(id))
	if success:
		app.show_screen("career")

static func _venues(app,parent: Node) -> void:
	parent.add_child(UI.label("Мастерство трасс",39))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation",20)
	grid.add_theme_constant_override("v_separation",20)
	parent.add_child(grid)
	for venue in app.catalog.programs.PROGRAM_VENUES:
		var progress: Dictionary = app.career.venue_progress(venue.id)
		var stored: Dictionary = progress.state
		var card := _card(grid)
		var header := UI.row(card,20)
		var picture := TextureRect.new()
		picture.texture = load("res://assets/venues/%s.webp" % venue.id)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.custom_minimum_size = Vector2(176,108)
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.add_child(picture)
		var nameplate := UI.column(header,4)
		nameplate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nameplate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		nameplate.add_child(UI.label(venue.name,31))
		nameplate.add_child(UI.label(venue.theme,17,UI.MUTED))
		nameplate.add_child(UI.label("Медали  %d / %d" % [stored.claimed.size(),app.catalog.programs.VENUE_MEDALS.size()],18,UI.GOLD))
		var totals := UI.row(card,16)
		_metric(totals,"Финиши","%d" % stored.finishes)
		_metric(totals,"Чистые заезды","%d" % stored.clean)
		_metric(totals,"Подиумы","%d" % stored.podiums)
		_metric(totals,"Машины",str(stored.cars.size()))
		_divider(card)
		var footer := UI.row(card,15)
		var record: Dictionary = stored.records.get(app.selected_car,{})
		var best := UI.format_time(record.get("bestDragMs",0) if venue.id == "drag-strip" else record.get("bestLapMs",0))
		_cell(footer,"Рекорд  "+best,165,UI.GOLD,20).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		footer.add_child(UI.button("Выбрать трассу  →",_venue.bind(app,venue.id)))

static func _venue(app,id: String) -> void:
	app.track_id = id
	app.active_event = {}
	app.show_screen("races")

static func _profile(app,parent: Node) -> void:
	var data: Dictionary = app.profile.data
	var columns := UI.row(parent,20)
	var dossier := UI.column(columns,20)
	dossier.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dossier.custom_minimum_size.x = 620
	var pilot := _card(dossier,true)
	pilot.add_child(UI.label("Статистика пилота",37))
	var stats := UI.row(pilot,12)
	_metric(stats,"Заезды","%d" % data.races)
	_metric(stats,"Победы","%d" % data.wins)
	_metric(stats,"Подиумы","%d" % data.podiums)
	_metric(stats,"Пробег","%.1f км" % data.distanceKm)
	_divider(pilot)
	var mastery: Dictionary = data.mastery.get(app.selected_car,{"xp":0})
	pilot.add_child(UI.label("%s · мастерство %d" % [app.car().name,app.career.mastery_level(mastery.xp)],23))
	pilot.add_child(UI.label("Баланс  "+UI.money(data.credits),25,UI.GOLD))

	var target := _card(dossier)
	target.add_child(UI.label("Следующая машина",30))
	var selector := OptionButton.new()
	selector.custom_minimum_size.y = 52
	selector.accessibility_name = "Цель покупки в гараже"
	selector.add_item("Выбери цель покупки")
	selector.set_item_disabled(0,true)
	for item in app.catalog.cars:
		if item.id in data.ownedCars:
			continue
		selector.add_item(item.name+" · "+UI.money(app._catalog_car_price(item.id)))
		selector.set_item_metadata(selector.item_count-1,item.id)
		if data.programs.targetCarId == item.id:
			selector.select(selector.item_count-1)
	if selector.item_count == 1:
		target.add_child(_description("Все машины уже в гараже."))
		selector.free()
	else:
		target.add_child(selector)
		selector.item_selected.connect(func(index: int):_target(app,str(selector.get_item_metadata(index))))

	var goals := _card(columns)
	goals.add_child(UI.label("Достижения",30))
	for milestone in app.catalog.programs.CAREER_MILESTONES:
		var claimed: bool = milestone.id in data.programs.claimedMilestones
		_divider(goals)
		var line := UI.row(goals,18)
		var title := UI.label(milestone.name,20,UI.GOLD if claimed else UI.WHITE)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(title)
		line.add_child(UI.label("Получено" if claimed else UI.money(milestone.credits),17,UI.MUTED))

static func _target(app,id: String) -> void:
	if app.profile.transact(func():return app.career.set_target_car(id)):
		app.show_screen("career")
