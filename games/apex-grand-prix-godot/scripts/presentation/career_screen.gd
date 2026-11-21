extends RefCounted
const UI = preload("res://scripts/presentation/ui.gd")

static func build(app, parent: Control) -> void:
	UI.place(UI.label("ЧЕМПИОНАТ",20,UI.GOLD),parent,Rect2(70,117,1000,34))
	UI.place(UI.label("Карьера пилота",58),parent,Rect2(67,153,1250,80))
	var xp := UI.label("Уровень %d" % app.career.level(app.profile.data.xp),29)
	xp.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.place(xp,parent,Rect2(1470,170,378,52))
	var tabs := [["leagues","Лиги"],["events","События"],["contracts","Контракты"],["venues","Мастерство трасс"],["profile","Профиль"]]
	for index in tabs.size():
		var tab: Array = tabs[index]
		var button := UI.button(tab[1],_tab.bind(app,tab[0]))
		if app.career_tab == tab[0]:
			button.add_theme_stylebox_override("normal",UI.selected_box())
		UI.place(button,parent,Rect2(70+index*358,259,344,57))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(scroll,parent,Rect2(70,343,1780,682))
	var content := UI.column(scroll,18)
	content.custom_minimum_size.x = 1750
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
	panel.add_theme_stylebox_override("panel",UI.box(UI.PANEL,UI.LINE,4))
	parent.add_child(panel)
	return UI.column(panel,12)

static func _leagues(app,parent: Node) -> void:
	var progress: Dictionary = app.career.promotion_progress()
	var current: Dictionary = progress.league
	var card := _card(parent)
	card.add_child(UI.label(str(current.get("name",current.id)),40,UI.GOLD))
	card.add_child(UI.label("%d / %d рейтинга · %d / %d разных подиумов" % [progress.points,current.promotionPoints,progress.podiums,current.promotionPodiums],26))
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(1200,12)
	bar.max_value = current.promotionPoints
	bar.value = progress.points
	bar.show_percentage = false
	card.add_child(bar)
	card.add_child(UI.label("Контрольный этап: " + ("победа есть" if progress.trialWon else "нужно выиграть"),22,UI.MUTED))
	card.add_child(UI.button("Выбрать событие",_tab.bind(app,"events"),true))
	var row := UI.row(parent,16)
	for league in app.catalog.career.LEAGUES:
		var block := _card(row)
		block.custom_minimum_size = Vector2(290,164)
		block.add_child(UI.label(str(league.get("name",league.id)),27))
		block.add_child(UI.label("Рейтинг: %d" % app.profile.data.leagueProgress.ratingByLeague.get(league.id,0),21,UI.MUTED))
		block.add_child(UI.label("Очки: %d" % app.profile.data.leagueProgress.championshipPointsByLeague.get(league.id,0),21,UI.MUTED))

static func _events(app,parent: Node) -> void:
	for event in app.catalog.career.CAREER_EVENTS:
		var status: Dictionary = app.career.event_status(event.id,app.selected_car)
		var row := UI.row(_card(parent),22)
		var description := UI.column(row,7)
		description.custom_minimum_size.x = 1000
		description.add_child(UI.label(event.title,29))
		var venue: Dictionary = app.track(event.trackId)
		var mode := "Драг · 402 м" if event.mode=="drag" else "%d круга · %d соперника" % [event.laps,event.opponents]
		description.add_child(UI.label("%s · %s · ур. %d" % [venue.name,mode,event.unlockLevel],21,UI.MUTED))
		var reason := "Можно стартовать" if status.canEnter else "Нужна подготовка машины" if status.unlocked else "Откроется по ходу карьеры"
		var status_label := UI.label(reason,20,UI.GOLD if status.canEnter else UI.MUTED)
		status_label.custom_minimum_size.x = 400
		row.add_child(status_label)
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
		card.custom_minimum_size = Vector2(515,235)
		var progress: Dictionary = app.career.sponsor_progress(sponsor.id)
		card.add_child(UI.label(sponsor.name,29))
		var description := UI.label(sponsor.description,20,UI.MUTED)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.custom_minimum_size.x = 475
		card.add_child(description)
		var active: bool = app.profile.data.programs.activeSponsor == sponsor.id
		card.add_child(UI.label("Активный контракт" if active else "Контракт спонсора",20,UI.GOLD if active else UI.MUTED))
		card.add_child(UI.button("Продлить" if progress.get("finished",false) else "Выбрать",_sponsor.bind(app,sponsor.id,bool(progress.get("finished",false))),active))

static func _sponsor(app,id: String,renew: bool) -> void:
	var success: bool = app.profile.transact(func():return app.career.renew_sponsor(id) if renew else app.career.select_sponsor(id))
	if success:
		app.show_screen("career")

static func _venues(app,parent: Node) -> void:
	for venue in app.catalog.programs.PROGRAM_VENUES:
		var progress: Dictionary = app.career.venue_progress(venue.id)
		var stored: Dictionary = app.profile.data.programs.venues.get(venue.id,{})
		var card := _card(parent)
		card.add_child(UI.label(venue.name,32))
		card.add_child(UI.label("Финиши: %d · чистые заезды: %d · подиумы: %d · машин: %d" % [stored.get("finishes",0),stored.get("clean",0),stored.get("podiums",0),stored.get("cars",[]).size()],23,UI.MUTED))
		var records: Dictionary = stored.get("records",{})
		if records.has(app.selected_car):
			var record: Dictionary = records[app.selected_car]
			card.add_child(UI.label("Твой рекорд: "+UI.format_time(record.get("bestDragMs",0) if venue.id=="drag-strip" else record.get("bestLapMs",0)),24,UI.GOLD))
		card.add_child(UI.button("Выбрать трассу",_venue.bind(app,venue.id)))

static func _venue(app,id: String) -> void:
	app.track_id = id
	app.active_event = {}
	app.show_screen("races")

static func _profile(app,parent: Node) -> void:
	var data: Dictionary = app.profile.data
	var pilot := _card(parent)
	pilot.add_child(UI.label("Пилот · уровень %d" % app.career.level(data.xp),38))
	pilot.add_child(UI.label("%d XP · %d заездов · %d побед · %d подиумов · %.1f км" % [data.xp,data.races,data.wins,data.podiums,data.distanceKm],26,UI.MUTED))
	var mastery: Dictionary = data.mastery.get(app.selected_car,{"xp":0})
	pilot.add_child(UI.label("%s · мастерство %d" % [app.car().name,app.career.mastery_level(mastery.xp)],25))
	pilot.add_child(UI.label("Баланс: "+UI.money(data.credits),27,UI.GOLD))
	var target := _card(parent)
	target.add_child(UI.label("Следующая машина",30))
	var row := UI.row(target,14)
	var selector := OptionButton.new()
	selector.custom_minimum_size = Vector2(700,56)
	row.add_child(selector)
	for item in app.catalog.cars:
		if item.id in data.ownedCars:
			continue
		selector.add_item(item.name+" · "+UI.money(app._catalog_car_price(item.id)))
		selector.set_item_metadata(selector.item_count-1,item.id)
		if data.programs.targetCarId == item.id:
			selector.select(selector.item_count-1)
	selector.item_selected.connect(func(index: int):_target(app,str(selector.get_item_metadata(index))))
	var goals := _card(parent)
	goals.add_child(UI.label("Достижения",30))
	for milestone in app.catalog.programs.CAREER_MILESTONES:
		var claimed: bool = milestone.id in data.programs.claimedMilestones
		goals.add_child(UI.label(("✓  " if claimed else "•  ")+milestone.name+"  ·  "+UI.money(milestone.credits),22,UI.GOLD if claimed else UI.MUTED))

static func _target(app,id: String) -> void:
	if app.profile.transact(func():return app.career.set_target_car(id)):
		app.show_screen("career")
