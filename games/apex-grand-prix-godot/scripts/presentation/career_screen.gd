extends RefCounted
const UI = preload("res://scripts/presentation/ui.gd")

static func build(app, parent: Control) -> void:
	var data: Dictionary = app.profile.data
	UI.place(UI.label("ЧЕМПИОНАТ",19,UI.GOLD),parent,Rect2(70,122,560,28))
	UI.place(UI.label("Карьера пилота",60),parent,Rect2(68,151,1100,78))
	var level := UI.label("Уровень %d   ·   %d XP" % [app.career.level(data.xp),data.xp],23)
	level.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.place(level,parent,Rect2(1320,168,528,48))
	UI.rule(parent,Rect2(70,247,1780,1))
	var tabs := [["leagues","Лиги"],["events","События"],["contracts","Контракты"],["venues","Мастерство трасс"],["profile","Профиль"]]
	for index in tabs.size():
		var tab: Array = tabs[index]
		var active: bool = app.career_tab == tab[0]
		var button := UI.button(tab[1],_tab.bind(app,tab[0]))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_stylebox_override("normal",UI.box(Color("292c27") if active else Color.TRANSPARENT))
		button.add_theme_color_override("font_color",UI.WHITE if active else UI.MUTED)
		UI.place(button,parent,Rect2(70,278+index*67,282,59))
		if active: UI.rule(parent,Rect2(70,278+index*67,3,59),UI.GOLD)
	UI.rule(parent,Rect2(381,276,1,736))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(scroll,parent,Rect2(416,272,1434,744))
	var content := UI.column(scroll,20)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	match app.career_tab:
		"events": _events(app,content)
		"contracts": _contracts(app,content)
		"venues": _venues(app,content)
		"profile": _profile(app,content)
		_: _leagues(app,content)

static func _tab(app,id: String) -> void:
	app.career_tab = id
	app.show_screen("career")

static func _card(parent: Node) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := UI.box(UI.PANEL,UI.LINE,2)
	style.set_border_width_all(0)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 20
	style.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel",style)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	return UI.column(panel,14)

static func _metric(parent: Node,title: String,value: String) -> void:
	var block := UI.column(parent,2)
	block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	block.add_child(UI.label(value,32))
	block.add_child(UI.label(title,17,UI.MUTED))

static func _divider(parent: Node) -> void:
	var rule := ColorRect.new()
	rule.color = UI.LINE
	rule.custom_minimum_size.y = 1
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rule)

static func _cell(parent: Node,value: String,width: int,color: Color=UI.WHITE,font_size: int=22) -> Label:
	var label := UI.label(value,font_size,color)
	label.custom_minimum_size.x = width
	parent.add_child(label)
	return label

static func _leagues(app,parent: Node) -> void:
	var progress: Dictionary = app.career.promotion_progress()
	var current: Dictionary = progress.league
	var row := UI.row(parent,20)
	var card := _card(row)
	card.custom_minimum_size.x = 520
	card.add_child(UI.label("ТЕКУЩАЯ ЛИГА",17,UI.GOLD))
	card.add_child(UI.label(str(current.get("name",current.id)),58))
	_divider(card)
	var stats := UI.row(card)
	_metric(stats,"Рейтинг","%d / %d" % [progress.points,current.promotionPoints])
	_metric(stats,"Разные подиумы","%d / %d" % [progress.podiums,current.promotionPodiums])
	var bar := ProgressBar.new()
	bar.custom_minimum_size.y = 8
	bar.max_value = current.promotionPoints
	bar.value = progress.points
	bar.show_percentage = false
	card.add_child(bar)
	card.add_child(UI.label("Контрольный этап · " + ("победа есть" if progress.trialWon else "нужна победа"),21,UI.MUTED))
	card.add_child(UI.button("Выбрать событие",_tab.bind(app,"events"),true))
	var table := _card(row)
	table.add_child(UI.label("Лиги чемпионата",31))
	var head := UI.row(table,12)
	var title := _cell(head,"Лига",190,UI.MUTED,17)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cell(head,"Рейтинг",104,UI.MUTED,17)
	_cell(head,"Очки",76,UI.MUTED,17)
	for league in app.catalog.career.LEAGUES:
		_divider(table)
		var line := UI.row(table,12)
		var name_cell := _cell(line,str(league.get("name",league.id)),190,UI.GOLD if league.id == current.id else UI.WHITE)
		name_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_cell(line,"%d" % app.profile.data.leagueProgress.ratingByLeague.get(league.id,0),104)
		_cell(line,"%d" % app.profile.data.leagueProgress.championshipPointsByLeague.get(league.id,0),76)

static func _events(app,parent: Node) -> void:
	var table := _card(parent)
	table.add_child(UI.label("Календарь событий",32))
	for event in app.catalog.career.CAREER_EVENTS:
		_divider(table)
		var status: Dictionary = app.career.event_status(event.id,app.selected_car)
		var row := UI.row(table,22)
		var description := UI.column(row,4)
		description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		description.add_child(UI.label(event.title,25))
		var venue: Dictionary = app.track(event.trackId)
		var mode := "Драг · 402 м" if event.mode=="drag" else "%d круга · %d соперника" % [event.laps,event.opponents]
		description.add_child(UI.label("%s · %s · ур. %d" % [venue.name,mode,event.unlockLevel],18,UI.MUTED))
		var reason := "Допуск получен" if status.canEnter else "Нужна подготовка" if status.unlocked else "Закрыто"
		_cell(row,reason,210,UI.GOLD if status.canEnter else UI.MUTED,19)
		row.add_child(UI.button("Подготовиться",_event.bind(app,event),status.canEnter))
static func _event(app,event: Dictionary) -> void:
	var status: Dictionary = app.career.event_status(event.id,app.selected_car)
	if not status.unlocked:
		app.notify("Для события нужны нужная лига, уровень пилота и победы в предыдущих этапах")
		return
	app.active_event = event
	app.track_id = str(event.trackId)
	app.laps = int(event.laps)
	app.opponents = int(event.opponents)
	app.difficulty = str(event.difficulty)
	app.show_screen("workshop")

static func _contracts(app,parent: Node) -> void:
	app.career.ensure_daily()
	var daily := _card(parent)
	daily.add_child(UI.label("Сегодня на трассе",34))
	for contract in app.career.daily_contracts():
		var title := str(contract.get("title",contract.get("name",contract.get("id","Контракт"))))
		var complete: bool = bool(contract.get("complete",false))
		daily.add_child(UI.label(("✓  " if complete else "•  ")+title,25,UI.GOLD if complete else UI.WHITE))
		var text := str(contract.get("description",""))
		if not text.is_empty():
			daily.add_child(UI.label(text,20,UI.MUTED))
	var sponsors := UI.row(parent,18)
	for sponsor in app.catalog.programs.SPONSORS:
		var card := _card(sponsors)
		card.custom_minimum_size = Vector2(368,235)
		var progress: Dictionary = app.career.sponsor_progress(sponsor.id)
		card.add_child(UI.label(sponsor.name,29))
		var description := UI.label(sponsor.description,20,UI.MUTED)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.custom_minimum_size = Vector2(350,65)
		card.add_child(description)
		var active: bool = app.profile.data.programs.activeSponsor == sponsor.id
		card.add_child(UI.label("Активный контракт" if active else "Контракт спонсора",20,UI.GOLD if active else UI.MUTED))
		card.add_child(UI.button("Продлить" if progress.get("finished",false) else "Выбрать",_sponsor.bind(app,sponsor.id,bool(progress.get("finished",false))),active))

static func _sponsor(app,id: String,renew: bool) -> void:
	var success: bool = app.profile.transact(func():return app.career.renew_sponsor(id) if renew else app.career.select_sponsor(id))
	if success:
		app.show_screen("career")

static func _venues(app,parent: Node) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation",18)
	grid.add_theme_constant_override("v_separation",18)
	parent.add_child(grid)
	for venue in app.catalog.programs.PROGRAM_VENUES:
		var stored: Dictionary = app.profile.data.programs.venues.get(venue.id,{})
		var card := _card(grid)
		card.add_child(UI.label(venue.name,32))
		_divider(card)
		var totals := UI.row(card,16)
		_metric(totals,"Финиши","%d" % stored.get("finishes",0))
		_metric(totals,"Чистые заезды","%d" % stored.get("clean",0))
		_metric(totals,"Подиумы","%d" % stored.get("podiums",0))
		_metric(totals,"Машины",str(stored.get("cars",[]).size()))
		var record: Dictionary = stored.get("records",{}).get(app.selected_car,{})
		card.add_child(UI.label("Личный рекорд   " + UI.format_time(record.get("bestDragMs",0) if venue.id=="drag-strip" else record.get("bestLapMs",0)),20,UI.MUTED))
		card.add_child(UI.button("Выбрать трассу",_venue.bind(app,venue.id)))
static func _venue(app,id: String) -> void:
	app.track_id = id
	app.active_event = {}
	app.show_screen("races")

static func _profile(app,parent: Node) -> void:
	var data: Dictionary = app.profile.data
	var columns := UI.row(parent,18)
	var dossier := UI.column(columns,18)
	dossier.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pilot := _card(dossier)
	pilot.add_child(UI.label("Пилот · уровень %d" % app.career.level(data.xp),38))
	var stats := UI.row(pilot,12)
	_metric(stats,"Заезды","%d" % data.races)
	_metric(stats,"Победы","%d" % data.wins)
	_metric(stats,"Подиумы","%d" % data.podiums)
	_metric(stats,"Пробег","%.1f км" % data.distanceKm)
	_divider(pilot)
	var mastery: Dictionary = data.mastery.get(app.selected_car,{"xp":0})
	pilot.add_child(UI.label("%s · мастерство %d" % [app.car().name,app.career.mastery_level(mastery.xp)],25))
	pilot.add_child(UI.label("Баланс: "+UI.money(data.credits),27,UI.GOLD))
	var target := _card(dossier)
	target.add_child(UI.label("Следующая машина",30))
	var row := UI.row(target,14)
	var selector := OptionButton.new()
	selector.custom_minimum_size = Vector2(540,52)
	row.add_child(selector)
	for item in app.catalog.cars:
		if item.id in data.ownedCars:
			continue
		selector.add_item(item.name+" · "+UI.money(app._catalog_car_price(item.id)))
		selector.set_item_metadata(selector.item_count-1,item.id)
		if data.programs.targetCarId == item.id:
			selector.select(selector.item_count-1)
	selector.item_selected.connect(func(index: int):_target(app,str(selector.get_item_metadata(index))))
	var goals := _card(columns)
	goals.add_child(UI.label("Достижения",30))
	for milestone in app.catalog.programs.CAREER_MILESTONES:
		var claimed: bool = milestone.id in data.programs.claimedMilestones
		_divider(goals)
		var line := UI.row(goals,18)
		var title := UI.label(("✓  " if claimed else "")+milestone.name,20,UI.GOLD if claimed else UI.WHITE)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(title)
		line.add_child(UI.label(UI.money(milestone.credits),18,UI.MUTED))

static func _target(app,id: String) -> void:
	if app.profile.transact(func():return app.career.set_target_car(id)):
		app.show_screen("career")
