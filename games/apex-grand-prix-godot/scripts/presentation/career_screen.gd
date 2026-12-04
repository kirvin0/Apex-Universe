extends RefCounted

const UI = preload("res://scripts/presentation/ui.gd")
const Weekend = preload("res://scripts/engineering/native_weekend.gd")
const TEAL := Color("85dfcf")
const LEAGUE_NAMES := {"rookie":"Школа пилотов","bronze":"Бронзовая лига","silver":"Серебряная лига","gold":"Золотая лига","apex-elite":"Элита APEX"}
const LEAGUE_ACCENTS := {"rookie":Color("a8ceb9"),"bronze":Color("ce9b78"),"silver":Color("c3d0de"),"gold":Color("eac481"),"apex-elite":Color("acf0d6")}
const LEAGUE_NUMBERS := ["I","II","III","IV","V"]
const LEAGUE_STYLE := {
	"rookie":"Освой старт, торможение и борьбу в группе.",
	"bronze":"Докажи, что быстрый финиш можно повторить.",
	"silver":"Держи темп на разных трассах против быстрых соперников.",
	"gold":"Соедини скорость, стабильность и контроль на длинной дистанции.",
	"apex-elite":"Гоняйся против сильнейших и закрой финальные цели сезона.",
}
const TABS := [
	["season","Следующий заезд","Твой чемпионат","Выбери заезд, выполни цель и забери машину за повышение."],
	["events","Все заезды","Заезды чемпионата","На зачётных этапах в рейтинг идёт лучший результат. Незачётные заезды приносят кредиты и опыт."],
	["leagues","Лиги и призы","Лиги APEX","Пять ступеней карьеры. Открой следующую результатами на трассе."],
	["contracts","Задания","Заработать кредиты","Задания и спонсоры дают кредиты и опыт во время обычных гонок."],
	["venues","Медали трасс","Медали трасс","Гоняйся с соперниками на одной трассе. Каждая новая медаль приносит кредиты и опыт."],
	["profile","Мой гараж и результаты","Пилот и гараж","Опыт открывает новые машины для покупки. Кредиты за заезды можно тратить в гараже."],
]
const ENTRY_LABELS := {"locked":"Закрыто","workshop":"В мастерскую","qualifying":"На квалификацию","race":"На старт"}
const FIELD_NAMES := {"easy":"Новички","normal":"Средний","hard":"Быстрые","insane":"Эксперты"}
const GOALS = {"finishes":"Финиши", "clean":"Чистые заезды", "podiums":"Подиумы", "tracks":"Разные трассы", "cars":"Разные машины"}

static func build(app, parent: Control) -> void:
	var active_tab: Array = TABS[0]
	for tab in TABS:
		if app.career_tab == tab[0]: active_tab = tab
	UI.place(UI.label(active_tab[2],52),parent,Rect2(66,104,1280,72))
	UI.place(UI.label(active_tab[3],21,UI.MUTED),parent,Rect2(69,181,1590,34))
	var rank := UI.label("%s   /   Уровень %d" % [LEAGUE_NAMES[app.profile.data.leagueProgress.unlockedLeague],app.career.level(app.profile.data.xp)],22,TEAL)
	rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.place(rank,parent,Rect2(1320,123,532,43))
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation",16)
	UI.place(nav,parent,Rect2(66,237,1788,62))
	for tab in TABS:
		var active: bool = app.career_tab == tab[0]
		var box := UI.column(nav,0)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var choice := UI.button(tab[1],_tab.bind(app,tab[0]))
		choice.name = "CareerTab_"+tab[0]
		choice.flat = true
		choice.custom_minimum_size.y = 52
		choice.add_theme_color_override("font_color",UI.WHITE if active else UI.MUTED)
		box.add_child(choice)
		var line := ColorRect.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.custom_minimum_size.y = 3
		line.color = TEAL if active else UI.LINE
		box.add_child(line)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	UI.place(scroll,parent,Rect2(66,323,1788,708))
	var content := UI.column(scroll,22)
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
	var style := UI.box(Color("233849") if emphasis else Color("192a37"),TEAL if emphasis else UI.LINE,5)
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

static func _photo(parent: Control,path: String,height: float) -> Control:
	var stage := Control.new()
	stage.custom_minimum_size.y = height
	stage.clip_contents = true
	parent.add_child(stage)
	var picture := TextureRect.new()
	picture.texture = load(path)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fade := GradientTexture2D.new()
	fade.fill_from = Vector2(.5,.18)
	fade.fill_to = Vector2(.5,1)
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color("0710170d"),Color("09131df8")])
	var shade := TextureRect.new()
	shade.texture = fade
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return stage

static func _caption(stage: Control,top: int) -> VBoxContainer:
	var words := VBoxContainer.new()
	stage.add_child(words)
	words.anchor_right = 1
	words.offset_left = 28
	words.offset_right = -24
	words.offset_top = top
	words.add_theme_constant_override("separation",4)
	return words

static func _season(app,parent: Node) -> void:
	var progress: Dictionary = app.career.promotion_progress()
	var choice: Dictionary = app.career.next_season_event(app.selected_car)
	var feature := UI.row(parent,22)
	var race := UI.column(feature,0)
	race.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	race.size_flags_stretch_ratio = 1.5
	if choice.is_empty():
		var empty := _card(race)
		empty.add_child(_description("Уровень пилота пока ниже допуска к этим этапам. В предыдущих лигах можно заработать опыт."))
		empty.add_child(UI.button("Выбрать заезд",_tab.bind(app,"events"),true))
	else:
		var event: Dictionary = choice.event
		var stage := _photo(race,"res://assets/venues/%s.webp" % event.trackId,230)
		var words := _caption(stage,116)
		words.add_child(UI.label(str(app.track(event.trackId).name).to_upper(),18,TEAL))
		words.add_child(UI.label(event.title,41))
		var entry := _card(race,true)
		entry.add_child(UI.label(choice.goal,32))
		if event.has("driftTargetSeconds"):
			entry.add_child(UI.label("Набери %d с в заносе за этот заезд" % event.driftTargetSeconds,22,TEAL))
		var notes := _format(app,event)
		entry.add_child(_description(notes,20))
		var actions := UI.row(entry,20)
		var status: Dictionary = app.career.event_status(event.id,choice.carId)
		var action := UI.button(ENTRY_LABELS[_event_route(app,event,status,choice.carId)],_event.bind(app,event,choice.carId),true)
		if app.selected_car != choice.carId: action.text += " · "+str(app.career.car(choice.carId).name)
		action.name = "SeasonStart"
		action.custom_minimum_size = Vector2(220,55)
		actions.add_child(action)
		if not status.canEnter:
			actions.add_child(_description(_event_eligibility(app,event,status),18))
		elif int(choice.wins) == 0 and event.has("firstWinBonus"):
			actions.add_child(UI.label("За первую победу  +"+UI.money(event.firstWinBonus.credits),19,UI.GOLD))
	var reward := UI.column(feature,0)
	reward.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var prize: Dictionary = app.career.featured_prize()
	if not prize.is_empty():
		var model: String = prize.available[0] if not prize.available.is_empty() else prize.cars[0]
		var stage := _photo(reward,"res://assets/thumbnails/%s.png" % model,230)
		var words := _caption(stage,140)
		words.add_child(UI.label("ПРИЗ ЗА ПОВЫШЕНИЕ",16,TEAL))
		words.add_child(UI.label(app.career.car(model).name if not prize.available.is_empty() else UI.money(prize.credits),34))
		var card := _card(reward)
		card.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.add_child(UI.label("Можешь забрать приз" if prize.unlocked else str(LEAGUE_NAMES[prize.league]),28))
		card.add_child(_description(_prize_text(app,prize),19))
		if prize.unlocked:
			_prize_buttons(app,card,prize)
		else:
			var show := UI.button("Посмотреть призы",_league_select.bind(app,prize.league))
			show.name = "SeasonViewPrize"
			show.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			card.add_child(show)
	else:
		var collection := _card(reward)
		collection.add_child(UI.label("Все призы получены",32))
		collection.add_child(UI.button("Открыть гараж",app.show_screen.bind("garage")))
	var league: Dictionary = progress.league
	var panel := _card(parent)
	var heading := "Цели элитного сезона"
	if league.id != "apex-elite":
		var next_id: String = app.career.Programs.LEAGUES[app.career.Programs.LEAGUES.find(league.id)+1]
		heading = "До повышения  ·  "+str(LEAGUE_NAMES[next_id])
	panel.add_child(UI.label(heading,26))
	_objectives(app,panel,progress,LEAGUE_ACCENTS[league.id])

static func _prize_text(app,prize: Dictionary) -> String:
	var names := PackedStringArray()
	for id in prize.available: names.append(str(app.career.car(id).name))
	if names.is_empty(): return "Обе машины уже в гараже. Приз · "+UI.money(prize.credits)
	if names.size()==1: return "Эта машина станет твоей при переходе в лигу." if not prize.unlocked else "Можно забрать в гараж бесплатно."
	return "Одна машина на выбор · "+" или ".join(names)

static func _format(app,event: Dictionary) -> String:
	var distance := "Драг · 402 м" if event.mode == "drag" else "Круги: %d   ·   Соперники: %d" % [event.laps,event.opponents]
	return distance+"   ·   "+str(FIELD_NAMES[app.career.event_difficulty(event,app.settings.get("difficulty","normal"))])

static func _leagues(app,parent: Node) -> void:
	var current: String = app.profile.data.leagueProgress.unlockedLeague
	var order: Array = app.career.Programs.LEAGUES
	var selected: String = app.career_detail_league if app.career_detail_league in order else current
	var current_index := order.find(current)
	var selected_index := order.find(selected)
	var ladder := UI.row(parent,14)
	ladder.name = "LeagueLadder"
	for index in order.size():
		var id: String = order[index]
		_league_tile(app,ladder,id,index,selected == id,current_index)
	var accent: Color = LEAGUE_ACCENTS[selected]
	var progress: Dictionary = app.career.promotion_progress(selected)
	var details := UI.row(parent,18)
	details.name = "LeagueOverview"
	var story := _league_panel(details,accent,1.56)
	story.add_child(UI.label("ДИВИЗИОН "+LEAGUE_NUMBERS[selected_index]+" / V",17,accent))
	var top := UI.row(story,16)
	var title := UI.label(LEAGUE_NAMES[selected],45)
	title.name = "LeagueDetailTitle"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	story.add_child(_description(LEAGUE_STYLE[selected],20))
	var metrics := UI.row(story,16)
	_metric(metrics,"Минимум сложности",str(FIELD_NAMES[progress.league.ai]))
	_metric(metrics,"Этапы в календаре",str(_league_calendar(app,selected).size()))
	_metric(metrics,"Очки чемпионата",str(int(progress.championshipPoints)))
	_divider(story)
	if selected_index > current_index:
		story.add_child(UI.label("Допуск закрыт",27,accent))
		story.add_child(_description("Сначала пройди «%s». Ниже цели, которые откроются после допуска." % LEAGUE_NAMES[order[selected_index-1]]))
		_objectives(app,story,progress,accent)
	else:
		var caption := "Цели сезона" if selected == "apex-elite" else "Повышение в «%s»" % LEAGUE_NAMES[order[selected_index+1]]
		story.add_child(UI.label(caption,26,accent))
		if selected_index < current_index:
			story.add_child(_description("Повышение уже получено. Старые этапы остаются доступны."))
		else:
			_objectives(app,story,progress,accent)
			if int(progress.get("carryoverPoints",0)) > 0:
				story.add_child(_description("Из прежнего зачёта: +%d к рейтингу. Допуск и победы проверяются отдельно." % int(progress.carryoverPoints),16))
	var actions := UI.row(story,12)
	var calendar := UI.button("Календарь лиги",_calendar.bind(app,selected),true)
	calendar.name = "LeagueCalendar"
	actions.add_child(calendar)
	if selected == current:
		actions.add_child(UI.button("Следующий заезд",_tab.bind(app,"season")))
	_league_reward(app,details,selected,selected_index,current_index,accent,progress)

static func _league_calendar(app,id: String) -> Array:
	if app.career.has_method("league_events"):
		return app.career.league_events(id)
	return app.catalog.career.CAREER_EVENTS.filter(func(event):return event.leagueId == id)

static func _league_select(app,id: String) -> void:
	app.career_tab = "leagues"
	app.career_detail_league = id
	app.show_screen("career")
	var tile := app.body.find_child("LeagueTile_"+id,true,false) as Control
	if tile: tile.grab_focus()

static func _league_tile(app,parent: Node,id: String,index: int,selected: bool,current_index: int) -> void:
	var accent: Color = LEAGUE_ACCENTS[id]
	var tile := UI.button("",_league_select.bind(app,id))
	tile.name = "LeagueTile_"+id
	tile.custom_minimum_size = Vector2(0,125)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var base := UI.box(Color("1d272e") if selected else Color("151e25"),accent if selected else Color("35434d"),6)
	base.border_width_top = 3 if selected else 1
	tile.add_theme_stylebox_override("normal",base)
	tile.add_theme_stylebox_override("hover",UI.box(Color("26343d"),accent,6))
	tile.add_theme_stylebox_override("pressed",UI.box(Color("27373f"),accent,6))
	tile.tooltip_text = LEAGUE_NAMES[id]
	parent.add_child(tile)
	var rank := UI.label(LEAGUE_NUMBERS[index],28,accent)
	var state := UI.label("ТВОЯ ЛИГА" if index == current_index else "ОТКРЫТА" if index < current_index else "ЗАКРЫТА",14,accent if index == current_index else UI.MUTED)
	var name := UI.label(LEAGUE_NAMES[id],25)
	UI.place(rank,tile,Rect2(18,9,83,40))
	UI.place(state,tile,Rect2(18,50,266,25))
	UI.place(name,tile,Rect2(18,77,290,39))

static func _league_panel(parent: Node,accent: Color,ratio: float = 1.0) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := UI.box(Color("151f26"),Color("35444d"),7)
	style.border_width_top = 2
	style.border_color = Color(accent,0.50)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 18
	style.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel",style)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = ratio
	parent.add_child(panel)
	return UI.column(panel,11)

static func _objectives(app,parent: Node,progress: Dictionary,accent: Color) -> void:
	var goals: Array = progress.get("objectives",[])
	if goals.is_empty() and not progress.league.promotionEvent.is_empty():
		goals = [
			{"label":"Рейтинг","current":progress.points,"target":progress.league.promotionPoints},
			{"label":"Подиумы на разных этапах","current":progress.podiums,"target":progress.league.promotionPodiums},
			{"label":"Победа: "+str(app.career.event(progress.league.promotionEvent).title),"current":int(progress.trialWon),"target":1},
		]
	if goals.is_empty():
		parent.add_child(_description("Улучшай результаты на трассах и собери оставшиеся медали."))
		return
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation",24)
	grid.add_theme_constant_override("v_separation",8)
	parent.add_child(grid)
	for goal in goals:
		var card := UI.column(grid,2)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var target := maxi(1,int(goal.target))
		var value := clampi(int(goal.current),0,target)
		var line := UI.row(card,8)
		var goal_title: String = str(goal.label)
		if goal.get("key") == "trial":
			var trial: Dictionary = app.career.event(progress.league.promotionEvent)
			if not trial.is_empty():
				goal_title = "Победа: "+str(trial.title)
		var task := _description(goal_title,17)
		task.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(task)
		line.add_child(UI.label("%d / %d" % [value,target],16,accent if value >= target else UI.WHITE))
		var bar := ProgressBar.new()
		bar.custom_minimum_size.y = 5
		bar.max_value = target
		bar.value = value
		bar.show_percentage = false
		bar.add_theme_stylebox_override("fill",UI.rail(accent))
		card.add_child(bar)

static func _league_reward(app,parent: Node,id: String,index: int,current: int,accent: Color,progress: Dictionary) -> void:
	var card := _league_panel(parent,accent,1.0)
	var prize: Dictionary = app.career.league_prize(id)
	var image_path := "res://assets/venues/apex-park.webp"
	if not prize.is_empty():
		var model: String = str(prize.available[0] if not prize.available.is_empty() else prize.cars[0])
		var car_photo := "res://assets/thumbnails/%s.png" % model
		if ResourceLoader.exists(car_photo):
			image_path = car_photo
	var stage := _photo(card,image_path,185)
	var words := _caption(stage,124)
	words.add_child(UI.label("ПРИЗОВЫЕ МАШИНЫ" if not prize.is_empty() else "ЛИЦЕНЗИЯ ПИЛОТА",21,accent))
	if prize.is_empty():
		card.add_child(_description("Стартовая машина уже в гараже. За первую новую лигу можно выбрать призовой автомобиль."))
	elif prize.claimed != "":
		var reward: String = UI.money(prize.credits) if prize.claimed == "credits" else app.career.car(prize.claimed).name
		card.add_child(UI.label("Получено: "+reward,23,accent))
	else:
		card.add_child(_description(_prize_text(app,prize)))
		if index <= current and prize.unlocked:
			_prize_buttons(app,card,prize)
		else:
			card.add_child(UI.label("Приз откроется после повышения",17,accent))
	var season: Dictionary = progress.get("seasonReward",{})
	if int(season.get("credits",0)) > 0:
		_divider(card)
		var earned := bool(season.get("earned",false))
		card.add_child(UI.label(("Бонус получен  ·  " if earned else "Бонус за сезон  ·  ")+UI.money(season.credits),20,accent))
		if not earned:
			var detail := "Повышение уже было получено до нового регламента." if bool(progress.get("promoted",false)) else "Единовременно за выполнение целей лиги."
			card.add_child(_description(detail,16))

static func _prize_buttons(app,parent: Node,prize: Dictionary) -> void:
	var buttons := HFlowContainer.new()
	parent.add_child(buttons)
	for id in prize.available:
		buttons.add_child(UI.button("Забрать "+str(app.career.car(id).name),_claim.bind(app,prize.league,id),true))
	if prize.available.is_empty():
		buttons.add_child(UI.button("Забрать "+UI.money(prize.credits),_claim.bind(app,prize.league,"credits"),true))

static func _claim(app,id: String,selection: String) -> void:
	if app.profile.transact(func():return app.career.claim_league_prize(id,selection)):
		if selection == "credits":
			app.show_screen("career")
			app.notify("Зачислено "+UI.money(app.career.league_prize(id).credits))
		else:
			_garage_car(app,selection)
			app.notify(str(app.career.car(selection).name)+" теперь в твоём гараже")
	else:
		app.notify("Не удалось сохранить приз. Проверь свободное место и попробуй ещё раз.")

static func _calendar(app,id: String) -> void:
	app.career_calendar_league = id
	_tab(app,"events")

static func _events(app,parent: Node) -> void:
	var heading := UI.row(parent)
	_cell(heading,"Выбор этапа",420,UI.WHITE,30).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(UI.label("Показать лигу",20,UI.MUTED))
	var picker := OptionButton.new()
	picker.name = "CalendarLeague"
	var leagues: Array = app.catalog.career.LEAGUES
	var selected: String = app.career_calendar_league if not app.career_calendar_league.is_empty() else app.profile.data.leagueProgress.unlockedLeague
	for league in leagues:
		picker.add_item(LEAGUE_NAMES[league.id])
		if league.id == selected:
			picker.select(picker.item_count-1)
	picker.item_selected.connect(func(index):
		app.career_calendar_league = str(leagues[index].id)
		_tab(app,"events"))
	heading.add_child(picker)
	for league in leagues:
		if league.id != selected: continue
		var table := _card(parent,league.id == app.profile.data.leagueProgress.unlockedLeague)
		var event_progress := {}
		var league_progress: Dictionary = app.career.promotion_progress(selected)
		for stage: Dictionary in league_progress.get("eventProgress",[]):
			var data: Dictionary = stage.get("event",{})
			event_progress[str(data.get("id",""))] = stage

		for event in _league_calendar(app,league.id):
			_divider(table)
			var car_id: String = app.career.entry_car_for(event,app.selected_car)
			var status: Dictionary = app.career.event_status(event.id,car_id)
			var row := UI.row(table,26)
			var photo := TextureRect.new()
			photo.texture = load("res://assets/venues/%s.webp" % event.trackId)
			photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			photo.custom_minimum_size = Vector2(184,99)
			row.add_child(photo)
			var description := UI.column(row,5)
			description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			description.add_child(UI.label(event.title,26))
			var venue: Dictionary = app.track(event.trackId)
			var mode := _format(app,event)
			description.add_child(_description("%s   ·   %s" % [venue.name,mode],17))
			var stage: Dictionary = event_progress.get(event.id,{})
			if not stage.is_empty():
				var scoring := bool(stage.get("countsForPromotion",true))
				var tag := "ЗАЧЁТ · %d очков рейтинга" % int(stage.get("bestRating",0)) if scoring else "ВНЕ ЗАЧЁТА · КРЕДИТЫ И ОПЫТ"
				description.add_child(UI.label(tag,15,TEAL if scoring else UI.MUTED))
			var best := int(app.profile.data.leagueProgress.bestPositionByEvent.get(event.id,0))
			if best: description.add_child(_description("Лучшее место · %d" % best,17))
			if event.has("driftTargetSeconds"):
				description.add_child(_description("Для зачёта · в заносе от %d с" % event.driftTargetSeconds,17))
			var eligibility := _description(str(app.career.car(car_id).name)+"   ·   "+_event_eligibility(app,event,status) if status.unlocked else _event_eligibility(app,event,status),18)
			eligibility.custom_minimum_size.x = 340
			eligibility.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			if status.canEnter:
				eligibility.add_theme_color_override("font_color",UI.GOLD)
			row.add_child(eligibility)
			var action := UI.button(ENTRY_LABELS[_event_route(app,event,status,car_id)],_event.bind(app,event,car_id),status.canEnter)
			action.name = "LeagueStage_"+str(event.id)
			action.custom_minimum_size.x = 205
			action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			action.disabled = not status.unlocked
			row.add_child(action)

static func _event_eligibility(app,event: Dictionary,status: Dictionary) -> String:
	if not status.leagueUnlocked:
		return "Откроется позже · "+str(LEAGUE_NAMES[event.leagueId])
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
	app.difficulty = app.career.event_difficulty(event,app.settings.get("difficulty","normal"))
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
	daily.add_child(UI.label("Сегодня на трассе",31))
	daily.add_child(_description("Выезжай с соперниками. Награда за каждое задание начисляется автоматически один раз за день."))
	for contract in app.career.daily_contracts():
		_divider(daily)
		var row := UI.row(daily,20)
		var details := UI.column(row,3)
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		details.add_child(UI.label(contract.title,23))
		details.add_child(_description(str(contract.get("text","")),17))
		var reward := "Получено" if contract.complete else "%s  +  %d XP" % [UI.money(contract.credits),contract.xp]
		row.add_child(UI.label(reward,19,UI.GOLD if contract.complete else UI.MUTED))

	parent.add_child(UI.label("Выбери одного спонсора",30))
	parent.add_child(_description("Заезды идут в зачёт выбранного контракта. Для чистого финиша избегай контактов, возврата машины на трассу и выездов за пределы полотна дольше 12 секунд суммарно."))
	var sponsors := UI.row(parent,18)
	var offers: Array = app.catalog.programs.SPONSORS.duplicate()
	for offer in app.catalog.programs.SPONSORS:
		if offer.id == app.profile.data.programs.activeSponsor:
			offers.erase(offer)
			offers.push_front(offer)
	for sponsor in offers:
		var active: bool = app.profile.data.programs.activeSponsor == sponsor.id
		var card := _card(sponsors,active)
		card.add_theme_constant_override("separation",10)
		card.custom_minimum_size.x = 362
		var progress: Dictionary = app.career.sponsor_progress(sponsor.id)
		card.add_child(UI.label(sponsor.name,28,TEAL if active else UI.WHITE))
		var description := _description(sponsor.description,18)
		description.custom_minimum_size.y = 48
		card.add_child(description)
		_divider(card)
		for step in progress.steps:
			var line := UI.row(card)
			_cell(line,str(GOALS.get(step.key,step.key)),150,UI.MUTED,17).size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(UI.label("%d / %d" % [mini(step.current,step.target),step.target],18,UI.GOLD if step.done else UI.WHITE))
		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.add_child(spacer)
		card.add_child(UI.label("%s  +  %d опыта" % [UI.money(progress.credits),progress.xp],19,UI.GOLD))
		var finished: bool = progress.state.finished
		var action := UI.button("Продлить" if finished else "Активный контракт" if active else "Выбрать контракт",_sponsor.bind(app,sponsor.id,finished),finished)
		action.disabled = active and not finished
		card.add_child(action)

static func _sponsor(app,id: String,renew: bool) -> void:
	var success: bool = app.profile.transact(func():return app.career.renew_sponsor(id) if renew else app.career.select_sponsor(id))
	if success:
		app.show_screen("career")

static func _venues(app,parent: Node) -> void:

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
		if progress.next != null:
			card.add_child(UI.label("Следующая медаль · "+str(progress.next.name),23))
			for step in progress.steps:
				var goal := UI.row(card,10)
				_cell(goal,GOALS.get(step.key,step.key),160,UI.MUTED,18).size_flags_horizontal = Control.SIZE_EXPAND_FILL
				goal.add_child(UI.label("%d / %d" % [mini(step.current,step.target),step.target],19,TEAL if step.done else UI.WHITE))
			card.add_child(UI.label(UI.money(progress.next.credits)+"   +   %d опыта" % progress.next.xp,19,UI.GOLD))
		else:
			card.add_child(UI.label("Все медали получены",22,TEAL))
		_divider(card)
		var footer := UI.row(card,15)
		var record: Dictionary = stored.records.get(app.selected_car,{})
		var best := UI.format_time(record.get("bestDragMs",0) if venue.id == "drag-strip" else record.get("bestLapMs",0))
		_cell(footer,"Рекорд  "+best,165,UI.GOLD,20).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		footer.add_child(UI.button("Выбрать трассу  →",_venue.bind(app,venue.id)))

static func _venue(app,id: String) -> void:
	app.track_id = id
	app.opponents = maxi(1,int(app.settings.get("opponents",7)))
	app.laps = int(app.settings.get("laps",3))
	app.difficulty = str(app.settings.get("difficulty","normal"))
	app.active_event = {}
	app.show_screen("races")

static func _profile(app,parent: Node) -> void:
	var data: Dictionary = app.profile.data
	var columns := UI.row(parent,20)
	var dossier := UI.column(columns,20)
	dossier.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dossier.custom_minimum_size.x = 620
	var pilot := _card(dossier,true)
	pilot.add_child(UI.label("Твои результаты",31))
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
	target.add_child(UI.label("На какую машину копим?",30))
	var selector := OptionButton.new()
	selector.name = "CareerSavingsGoal"
	selector.custom_minimum_size.y = 52
	selector.accessibility_name = "Цель покупки в гараже"
	selector.add_item("Без цели")
	selector.set_item_metadata(0,"")
	var stored_index := 0
	var suggestion := ""
	var cheapest := INF
	for item in app.catalog.cars:
		if item.id in data.ownedCars:
			continue
		var price: float = app._catalog_car_price(item.id)
		selector.add_item(item.name+" · "+UI.money(price))
		var option_index := selector.item_count-1
		selector.set_item_metadata(option_index,item.id)
		if data.programs.targetCarId == item.id:
			stored_index = option_index
		if price < cheapest:
			cheapest = price
			suggestion = item.id
	if selector.item_count == 1:
		target.add_child(_description("Все машины уже в гараже."))
		selector.free()
	else:
		selector.select(stored_index)
		target.add_child(selector)
		var id := str(selector.get_item_metadata(stored_index)) if stored_index > 0 else suggestion
		if stored_index == 0:
			target.add_child(_description("Следующая по цене: "+str(app.car(id).name)))
		var status: Dictionary = app.career.car_status(id)
		var funds := UI.row(target)
		_metric(funds,"Цена",UI.money(status.price))
		_metric(funds,"Не хватает",UI.money(status.missingCredits))
		_progress(target,mini(data.credits,status.price),status.price)
		target.add_child(_description("Можно купить сейчас" if status.canBuy else ("До уровня %d осталось %d опыта" % [status.level,status.missingXp] if status.missingXp else "Уровень допуска получен")))
		var actions := UI.row(target,14)
		if stored_index == 0:
			var choose := UI.button("Копить на "+str(app.car(id).name),_target.bind(app,id),true)
			choose.name = "CareerSetSuggestedGoal"
			actions.add_child(choose)
		actions.add_child(UI.button("Посмотреть в гараже",_garage_car.bind(app,id),status.canBuy and stored_index > 0))
		selector.item_selected.connect(func(index: int):_target(app,str(selector.get_item_metadata(index))))


	var goals := _card(columns)
	goals.add_child(UI.label("Достижения",30))
	var milestones: Array = app.catalog.programs.CAREER_MILESTONES.duplicate()
	milestones.sort_custom(func(a,b): return a.id not in data.programs.claimedMilestones and b.id in data.programs.claimedMilestones)
	for milestone in milestones:
		var claimed: bool = milestone.id in data.programs.claimedMilestones
		_divider(goals)
		var line := UI.row(goals,18)
		var title := UI.label(milestone.name,20,UI.MUTED if claimed else UI.WHITE)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(title)
		var progress: Dictionary = app.career.milestone_progress(milestone)
		line.add_child(UI.label("Получено" if claimed else UI.money(milestone.credits),17,TEAL if claimed else UI.GOLD))
		if not claimed:
			if milestone.has("league"):
				goals.add_child(_description("Дойди до лиги «%s»" % LEAGUE_NAMES[milestone.league],17))
			else:
				goals.add_child(_description("%s · %d / %d" % [GOALS.get(milestone.stat,milestone.stat),progress.current,progress.target],17))

static func _garage_car(app,id: String) -> void:
	for index in app.catalog.cars.size():
		if app.catalog.cars[index].id == id:
			app.viewed_index = index
			if id in app.profile.data.ownedCars: app._select_owned_car(id)
			app.show_screen("garage")
			return

static func _target(app,id: String) -> void:
	if app.profile.transact(func():return app.career.set_target_car(id)):
		app.show_screen("career")
		var selector := app.body.find_child("CareerSavingsGoal",true,false) as OptionButton
		if selector: selector.grab_focus()
