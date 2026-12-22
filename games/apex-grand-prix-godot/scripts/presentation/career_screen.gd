extends RefCounted

const UI = preload("res://scripts/presentation/ui.gd")
const TEAL := Color("164fa1")
const LEAGUE_NAMES := {"rookie":"Лига новичков","bronze":"Бронзовая лига","silver":"Серебряная лига","gold":"Золотая лига","apex-elite":"Бриллиантовая лига"}
const LEAGUE_ACCENTS := {"rookie":Color("057353"),"bronze":Color("9d4c02"),"silver":Color("485260"),"gold":Color("9d4c02"),"apex-elite":Color("057353")}
const LEAGUE_NUMBERS := ["I","II","III","IV","V"]
const LEAGUE_STYLE := {
	"rookie":"Стартовый уровень · заводские машины и короткие старты.",
	"bronze":"Бронзовый уровень · клубные гонки на трёх трассах.",
	"silver":"Серебряный уровень · подготовленные машины и разные трассы.",
	"gold":"Золотой уровень · длинные дистанции и техника высших классов.",
	"apex-elite":"Бриллиантовый уровень · финальный сезон против сильнейших соперников.",
}
const TABS := [
	["season","Мой сезон","Следующий заезд","Выполни цель заезда и собери очки рейтинга для перехода в следующую лигу."],
	["events","Календарь","Календарь заездов","В рейтинг идёт лучший финиш на каждом этапе. Чистый заезд может принести ещё одно очко."],
	["leagues","Лиги и призы","Лиги и награды","Выбери лигу, посмотри условия и выйди на зачётный этап."],
	["contracts","Контракты","Задания и спонсоры","Гоняйся с соперниками. Награду за каждое задание получишь автоматически один раз в день."],
	["venues","Медали трасс","Медали трасс","Гоняйся с соперниками на одной трассе. Каждая новая медаль приносит кредиты и опыт."],
	["profile","Досье пилота","Результаты пилота","Опыт открывает новые машины для покупки. Кредиты за заезды можно тратить в гараже."],
]
const ENTRY_LABELS := {"locked":"Закрыто","purchase":"К машине в гараже","briefing":"Подготовка к заезду"}
const FIELD_NAMES := {"easy":"Новички","normal":"Средний","hard":"Быстрые","insane":"Эксперты"}
const GOALS = {"finishes":"Финиши", "clean":"Чистые заезды", "podiums":"Подиумы", "tracks":"Разные трассы", "cars":"Разные машины"}

static func build(app, parent: Control) -> void:
	var active_tab: Array = TABS[0]
	for tab in TABS:
		if app.career_tab == tab[0]: active_tab = tab
	var league_id: String = app.profile.data.leagueProgress.unlockedLeague
	UI.place(UI.title("Карьера",46),parent,Rect2(54,116,331,60))
	UI.glyph(parent,"career",Rect2(57,187,25,25),LEAGUE_ACCENTS[league_id])
	UI.place(UI.label(LEAGUE_NAMES[league_id],20,UI.SECONDARY),parent,Rect2(94,182,285,35))
	var glyphs := ["races","map","career","save","locator","champion"]
	var hints := ["Ближайший этап","Все заезды и допуск","Условия повышения","Задания и спонсоры","Рекорды и награды","Цели и достижения"]
	for i in TABS.size():
		var tab: Array = TABS[i]
		var active: bool = app.career_tab == tab[0]
		var choice := UI.button("",_tab.bind(app,tab[0]))
		choice.name = "CareerTab_"+tab[0]
		choice.accessibility_name = tab[1]+" · "+hints[i]
		choice.tooltip_text = tab[3]
		choice.add_theme_stylebox_override("normal",UI.box(UI.PANEL if active else Color.TRANSPARENT,Color.TRANSPARENT,11,0))
		choice.add_theme_stylebox_override("hover",UI.box(UI.PANEL,UI.LINE,11,1))
		UI.place(choice,parent,Rect2(39,246+i*84,339,78))
		var ink := UI.PRIMARY if active else UI.TEXT
		if active: UI.plate(choice,Rect2(0,19,4,40),ink,Color.TRANSPARENT,2).mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.glyph(choice,glyphs[i],Rect2(19,23,32,32),ink).mouse_filter = Control.MOUSE_FILTER_IGNORE
		var title := UI.label(tab[1],23,ink)
		title.add_theme_font_override("font",UI.font(700))
		UI.place(title,choice,Rect2(69,8,267,32))
		UI.place(UI.label(hints[i],17,UI.SECONDARY),choice,Rect2(69,41,266,25))
	_savings(app,parent)
	UI.plate(parent,Rect2(402,125,1,878),UI.LINE,Color.TRANSPARENT,0)
	UI.place(UI.title(active_tab[2],51),parent,Rect2(439,111,1030,70))
	if app.career_tab!="season":
		var jump:=UI.button("Ближайший этап    →",_tab.bind(app,"season"))
		jump.name="JumpSeason"
		UI.place(jump,parent,Rect2(1561,118,303,55))
	UI.place(UI.label(active_tab[3],19,UI.SECONDARY),parent,Rect2(444,182,1420,36))
	var scroll := ScrollContainer.new()
	scroll.name = "CareerPages"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	UI.place(scroll,parent,Rect2(444,246,1420,770))
	var content := UI.column(scroll,22)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	match app.career_tab:
		"season": _season(app,content)
		"events": _events(app,content)
		"contracts": _contracts(app,content)
		"venues": _venues(app,content)
		"profile": _profile(app,content)
		_: _leagues(app,content)

static func _savings(app,parent: Control) -> void:
	var data: Dictionary = app.profile.data
	var id := str(data.programs.targetCarId)
	var saved: bool = not id.is_empty() and id not in data.ownedCars
	var panel := UI.plate(parent,Rect2(39,782,339,223),UI.PANEL,Color.TRANSPARENT,12)
	panel.name = "CareerGoalCard"
	UI.place(UI.label("ЦЕЛЬ ПОКУПКИ" if saved else "МОЙ ГАРАЖ",15,UI.PRIMARY),panel,Rect2(18,13,300,26))
	if saved:
		var status: Dictionary = app.career.car_status(id)
		var model := UI.label(str(app.car(id).name),23)
		model.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		UI.place(model,panel,Rect2(18,42,208,37))
		app._picture(panel,"res://assets/thumbnails/%s.png"%id,Rect2(218,22,106,58))
		var funds := UI.level_bar(panel,float(data.credits)/maxf(1,status.price))
		funds.position = Vector2(18,92)
		funds.size = Vector2(302,6)
		var needs := PackedStringArray()
		if status.missingCredits: needs.append(UI.money(status.missingCredits))
		if status.missingXp: needs.append(str(status.missingXp)+" XP")
		UI.place(UI.label("Можно купить" if status.canBuy else "Ещё  "+"  ·  ".join(needs),18,UI.SECONDARY),panel,Rect2(18,108,307,31))
		var visit := UI.button("В гараж   →",_garage_car.bind(app,id))
		visit.name = "CareerVisitTarget"
		UI.place(visit,panel,Rect2(18,154,303,51))
	else:
		var full: bool = data.ownedCars.size() >= app.catalog.cars.size()
		UI.place(UI.label("Машин   %d / %d" % [data.ownedCars.size(),app.catalog.cars.size()],26),panel,Rect2(18,42,300,37))
		var hint := _description("Коллекция собрана. Сравни машины перед заездом." if full else "Выбери машину, чтобы видеть, сколько осталось накопить.",17)
		UI.place(hint,panel,Rect2(18,85,301,59))
		var select := UI.button("Открыть гараж" if full else "Выбрать цель   →",_garage_car.bind(app,app.selected_car) if full else _choose_goal.bind(app))
		select.name = "CareerChooseGoal"
		UI.place(select,panel,Rect2(18,154,303,51))

static func _choose_goal(app) -> void:
	if app.career_tab != "profile": _tab(app,"profile")
	var selector := app.body.find_child("CareerSavingsGoal",true,false) as OptionButton
	if selector:
		selector.grab_focus()
		selector.show_popup()

static func _tab(app,id: String) -> void:
	app.career_tab = id
	app.show_screen("career")
	UI.reveal(app.body.get_node("CareerPages"),app.settings.reduced_motion,Vector2(14,0))
	var tab_button := app.body.find_child("CareerTab_"+id,true,false) as Control
	if tab_button:
		tab_button.grab_focus()

static func _card(parent: Node, emphasis: bool = false) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := UI.raised(UI.SHEET if emphasis else UI.PANEL,UI.PRIMARY.lightened(.54) if emphasis else Color("ffffff55"),15)
	if emphasis:style.border_width_left=4
	style.content_margin_left = 20
	style.content_margin_right = 20
	style.content_margin_top = 22
	style.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel",style)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	return UI.column(panel,12)

static func _description(value: String, size: int = 19) -> Label:
	var description := UI.label(value,size,UI.SECONDARY)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return description

static func _metric(parent: Node,title: String,value: String) -> void:
	var block := UI.column(parent,3)
	block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	block.add_child(UI.label(value,31))
	block.add_child(UI.label(title,16,UI.SECONDARY))

static func _divider(parent: Node) -> void:
	var rule := ColorRect.new()
	rule.color = UI.LINE
	rule.custom_minimum_size.y = 1
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rule)

static func _cell(parent: Node,value: String,width: int,color: Color = UI.TEXT,font_size: int = 22) -> Label:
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

static func _photo(app,parent: Control,track: String,height: float) -> Control:
	var stage := Control.new()
	stage.custom_minimum_size.y = height
	stage.clip_contents = true
	parent.add_child(stage)
	var picture := TextureRect.new()
	preload("res://scripts/presentation/race_photo.gd").bind(picture,app,track)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fade := GradientTexture2D.new()
	fade.fill_from = Vector2(.5,.28)
	fade.fill_to = Vector2(.5,1)
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color("09122600"),Color("091226f0")])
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
	var race := UI.column(feature,13)
	race.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	race.size_flags_stretch_ratio = 1.27
	if choice.is_empty():
		var empty := _card(race)
		empty.add_child(_description("Уровень пилота пока ниже допуска к этим этапам. В предыдущих лигах можно заработать опыт."))
		empty.add_child(UI.button("Выбрать заезд",_tab.bind(app,"events"),true))
	else:
		var event: Dictionary = choice.event
		var stage := _photo(app,race,event.trackId,360)
		var words := _caption(stage,237)
		words.add_child(UI.label(str(app.track(event.trackId).name).to_upper(),18,UI.WHITE))
		var headline:=UI.title(event.title,44)
		headline.add_theme_color_override("font_color",UI.WHITE)
		headline.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		words.add_child(headline)
		var map := UI.plate(stage,Rect2(0,0,202,148),UI.PANEL,UI.LINE,10)
		map.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		map.offset_left=-222
		map.offset_right=-20
		map.offset_top=19
		map.offset_bottom=167
		app._track_outline(map,app.track(event.trackId),Rect2(22,21,158,105),UI.PRIMARY,3.3,true)
		var entry := _card(race,true)
		entry.add_child(UI.label("ТВОЯ ЦЕЛЬ",17,UI.PRIMARY))
		UI.explanation(entry,choice.goal,29,UI.TEXT)
		if event.has("driftTargetSeconds"):
			entry.add_child(UI.label("Набери %d с в заносе за этот заезд" % event.driftTargetSeconds,22,TEAL))
		var notes := str(app.career.car(choice.carId).name)+"  ·  "+_format(app,event)
		entry.add_child(_description(notes,20))
		var actions := UI.row(entry,20)
		var status: Dictionary = app.career.event_status(event.id,choice.carId)
		var action := UI.button(ENTRY_LABELS[_event_route(app,event,status)],_event.bind(app,event,choice.carId),true)
		action.name = "SeasonStart"
		UI.slanted(action,true)
		action.custom_minimum_size = Vector2(270,56)
		actions.add_child(action)
		if not status.canEnter:
			actions.add_child(_description(_event_eligibility(app,event,status),18))
		elif int(choice.wins) == 0 and event.has("firstWinBonus"):
			actions.add_child(UI.label("Первая победа  +%s  ·  +%d XP" % [UI.money(event.firstWinBonus.credits),int(event.firstWinBonus.xp)],17,UI.PRIMARY))
	_season_progress(app,feature,progress)

static func _season_progress(app,parent: Node,progress: Dictionary) -> void:
	var league_id: String = progress.league.id
	var accent: Color = LEAGUE_ACCENTS[league_id]
	var card := _league_panel(parent,accent)
	card.get_parent().size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var row := UI.row(card,16)
	var rank := UI.label("ЛИГА   "+str(LEAGUE_NUMBERS[LEAGUE_NAMES.keys().find(league_id)]),18,accent)
	rank.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(rank)
	var detail := UI.label("ПУТЬ К ПОВЫШЕНИЮ" if league_id!="apex-elite" else "ФИНАЛ СЕЗОНА",17,UI.SECONDARY)
	row.add_child(detail)
	card.add_child(UI.label(LEAGUE_NAMES[league_id],32))
	var trophy: Dictionary = app.career.champion_trophy()
	if trophy.unlocked:
		_champion_medal(card,app.career.champion_medal(),true)
		_divider(card)
		card.add_child(UI.label("Трофей чемпиона",24,accent))
		_trophy_status(app,card,trophy)
	elif not progress.seasonComplete:
		_divider(card)
		var heading := "До титула Бриллиантовой лиги"
		if league_id != "apex-elite":
			var order: Array = app.career.Programs.LEAGUES
			heading = "Следующая: "+str(LEAGUE_NAMES[order[order.find(league_id)+1]])
		card.add_child(UI.label(heading,24))
		_league_rating(card,progress,accent,false,"Проверь оставшиеся цели сезона.")
		_objectives(app,card,progress,accent,true)
		var current := UI.button("Условия лиги  →",_league_select.bind(app,league_id))
		current.name = "SeasonLeagueDetails"
		current.custom_minimum_size.y = 49
		card.add_child(current)
		var all_events:=UI.button("Все этапы этой лиги   →",_calendar.bind(app,league_id))
		all_events.name="SeasonEvents"
		all_events.custom_minimum_size.y=50
		card.add_child(all_events)
		if league_id != "apex-elite":
			var preview := UI.button("Трофей Бриллиантовой лиги",_league_select.bind(app,"apex-elite"))
			preview.name = "SeasonViewPrize"
			preview.flat = true
			preview.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			card.add_child(preview)

static func _purchase_hint(app,offer: Dictionary) -> String:
	return "%s · ур. %d · %s" % [app.career.car(offer.id).name,int(offer.level),UI.money(offer.price)]

static func _count(value: int, one: String, few: String, many: String) -> String:
	var unit := many
	if value%100 < 11 or value%100 > 14:
		if value%10 == 1: unit = one
		elif value%10 in [2,3,4]: unit = few
	return str(value)+" "+unit

static func _format(app,event: Dictionary) -> String:
	var distance := _event_distance(event)
	var classes := "/".join(event.get("allowedClasses", []))
	var rivals := _count(event.opponents,"соперник","соперника","соперников")
	var difficulty := str(FIELD_NAMES[app.career.event_difficulty(event,app.settings.get("difficulty","normal"))])
	return "%s  ·  %s  ·  %s  ·  Класс %s" % [distance,rivals,difficulty,classes]

static func _event_distance(event: Dictionary) -> String:
	if event.get("mode","") == "drag": return "Драг · 402 м"
	var laps := int(event.get("laps",1))
	if laps == 1: return "1 круг"
	return "%d круга" % laps if laps in [2,3,4] else "%d кругов" % laps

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
	var details := UI.row(parent,22)
	details.name = "LeagueOverview"
	var story := _league_panel(details,accent,1.27)
	var phase := "ТЕКУЩАЯ ЛИГА" if selected == current else "ПРОЙДЕНА" if selected_index < current_index else "ПРЕДПРОСМОТР · ЗАКРЫТА"
	story.add_child(UI.label("ДИВИЗИОН "+LEAGUE_NUMBERS[selected_index]+" / V   ·   "+phase,16,accent))
	var title := UI.label(LEAGUE_NAMES[selected],45)
	title.name = "LeagueDetailTitle"
	story.add_child(title)
	story.add_child(_description(LEAGUE_STYLE[selected],20))
	var classes := UI.label(app.career.league_class_summary(selected),16,accent)
	classes.name = "LeagueClassSummary"
	classes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	classes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	story.add_child(classes)
	var season: Dictionary = progress.seasonReward
	var prize_row := UI.row(story,14)
	prize_row.name = "LeagueSeasonPrize"
	var prize_state := "ПРИЗ СЕЗОНА · ПОЛУЧЕН" if season.earned else "ПРИЗ СЕЗОНА"
	prize_row.add_child(UI.label(prize_state,15,accent))
	prize_row.add_child(UI.label("%s  +  %d XP" % [UI.money(season.credits),int(season.xp)],21,UI.PRIMARY))
	_divider(story)
	if selected_index < current_index:
		story.add_child(UI.label("Повышение получено",30,accent))
		story.add_child(_description("Можешь вернуться к этим заездам за кредитами и опытом. Они не повышают рейтинг твоей текущей лиги."))
	elif progress.seasonComplete:
		story.add_child(UI.label("Титул Бриллиантовой лиги завоёван",30,accent))
		story.add_child(_description("Все условия элитного сезона выполнены."))
		_champion_medal(story,app.career.champion_medal(),true)
	else:
		var caption := "До титула Бриллиантовой лиги" if selected == "apex-elite" else "Следующая: "+str(LEAGUE_NAMES[order[selected_index+1]])
		story.add_child(UI.label(caption,27,accent))
		_league_rating(story,progress,accent,selected_index > current_index)
		_objectives(app,story,progress,accent,true)
		if int(progress.get("carryoverPoints",0)) > 0:
			story.add_child(_description("В рейтинг включено %d ед. из прежнего зачёта." % int(progress.carryoverPoints),15))
	if selected == "apex-elite":
		_divider(story)
		story.add_child(UI.label("Трофей чемпиона",25,accent))
		_trophy_status(app,story,app.career.champion_trophy())
	_league_calendar_panel(app,details,selected,accent,progress)

static func _league_rating(parent: Node, progress: Dictionary, accent: Color, preview: bool, filled_hint: String = "Проверь остальные условия ниже.") -> void:
	var row := UI.row(parent,12)
	var text := UI.column(row,1)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var remaining := int(progress.remainingPoints)
	var points := _count(int(progress.league.promotionPoints) if preview else remaining,"очко","очка","очков")
	var progress_title := "Для повышения нужно "+points if preview else (
		"До повышения ещё "+points if remaining > 0 else "Порог рейтинга набран")
	var label := UI.label(progress_title,28,accent)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font",UI.font(710))
	label.name = "LeagueRatingRemaining"
	text.add_child(label)
	if not preview and remaining == 0:
		text.add_child(_description(filled_hint,16))
	var value := UI.label("%d / %d" % [int(progress.points),int(progress.league.promotionPoints)],24)
	value.name = "LeagueRatingTotal"
	value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(value)
	var bar := ProgressBar.new()
	bar.name = "LeagueRatingBar"
	bar.custom_minimum_size.y = 11
	bar.max_value = int(progress.league.promotionPoints)
	bar.value = int(progress.points)
	bar.show_percentage = false
	bar.add_theme_stylebox_override("fill",UI.rail(accent))
	parent.add_child(bar)
	var explanation := _description("В рейтинг идёт лучший финиш на этапе. За чистый заезд можно получить ещё одно очко.",17)
	explanation.name = "LeagueRatingExplanation"
	parent.add_child(explanation)

static func _league_calendar_panel(app,parent: Node,league_id: String,accent: Color,progress: Dictionary) -> void:
	var card := _league_panel(parent,accent,1.0)
	card.name = "LeagueOverviewCalendarCard"
	var events: Array = _league_calendar(app,league_id)
	card.add_child(UI.label("Календарь лиги",27,accent))
	card.add_child(_description("Все этапы · %d. Нажми «Подробнее», чтобы увидеть условия и награды." % events.size(),15))
	var scroll := ScrollContainer.new()
	scroll.name = "LeagueOverviewCalendar"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 326
	card.add_child(scroll)
	var list := UI.column(scroll,5)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var event_progress: Dictionary = {}
	for stage: Dictionary in progress.get("eventProgress",[]):
		var data: Dictionary = stage.get("event",{})
		event_progress[str(data.get("id",""))] = stage
	if events.is_empty():
		list.add_child(_description("В этой лиге пока нет этапов.",17))
		return
	for index in events.size():
		if index > 0: _divider(list)
		_league_calendar_entry(app,list,events[index],league_id,event_progress.get(str(events[index].id),{}))

static func _league_calendar_entry(app,parent: Node,event: Dictionary,league_id: String,stage: Dictionary) -> void:
	var car_id: String = app.career.entry_car_for(event,app.selected_car)
	var status: Dictionary = app.career.event_status(event.id,car_id)
	var row := UI.row(parent,9)
	row.custom_minimum_size.y = 74
	var photo := TextureRect.new()
	preload("res://scripts/presentation/race_photo.gd").bind(photo,app,event.trackId)
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	photo.custom_minimum_size = Vector2(92,52)
	photo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(photo)
	var details := UI.column(row,2)
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var title := UI.label(str(event.title),17)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	details.add_child(title)
	var venue: Dictionary = app.track(event.trackId)
	var meta := _description("%s · %s · %s" % [str(venue.name),_event_distance(event),_count(event.opponents,"соперник","соперника","соперников")],15)
	meta.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	details.add_child(meta)
	var access_text := _event_eligibility(app,event,status)
	var access := UI.label(access_text,13,UI.PRIMARY if status.canEnter else UI.SECONDARY)
	access.name = "LeagueOverviewStatus_" + str(event.id)
	access.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	access.tooltip_text = access_text
	details.add_child(access)
	var action := UI.button("К этапу   →" if status.canEnter else "Как открыть",_event_details.bind(app,event,car_id,league_id,stage))
	action.name = "LeagueOverviewStage_" + str(event.id)
	action.accessibility_name = "Подробнее: " + str(event.title)
	action.custom_minimum_size.x = 142
	action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(action)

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
	tile.custom_minimum_size = Vector2(0,106)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var base := UI.box(Color("d4dff8") if selected else UI.PANEL,accent if selected else Color("dce1ea"),6)
	base.border_width_top = 3 if selected else 1
	tile.add_theme_stylebox_override("normal",base)
	tile.add_theme_stylebox_override("hover",UI.box(Color("f0f2f7"),accent,6))
	tile.add_theme_stylebox_override("pressed",UI.box(Color("d4dff8"),accent,6))
	tile.accessibility_name = LEAGUE_NAMES[id]+" · "+("Текущая" if index == current_index else "Пройдена" if index < current_index else "Закрыта")
	tile.tooltip_text = tile.accessibility_name
	parent.add_child(tile)
	var rank := UI.label(LEAGUE_NUMBERS[index],28,accent)
	var state := UI.label("ТВОЯ ЛИГА" if index == current_index else "ПРОЙДЕНА" if index < current_index else "ЗАКРЫТА",14,accent if index == current_index else UI.SECONDARY)
	var name := UI.label(LEAGUE_NAMES[id],21)
	UI.place(rank,tile,Rect2(18,5,83,35))
	UI.place(state,tile,Rect2(18,40,227,23))
	UI.place(name,tile,Rect2(18,64,234,34))

static func _league_panel(parent: Node,accent: Color,ratio: float = 1.0) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := UI.box(UI.PANEL,Color.TRANSPARENT,8,0)
	style.border_color=accent
	style.border_width_top=4
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 18
	style.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel",style)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = ratio
	parent.add_child(panel)
	return UI.column(panel,11)

static func _objectives(app,parent: Node,progress: Dictionary,accent: Color, compact: bool = false) -> void:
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
	grid.columns = 1 if compact and app.career_tab=="season" else 2
	grid.add_theme_constant_override("h_separation",24)
	grid.add_theme_constant_override("v_separation",12 if compact else 8)
	parent.add_child(grid)
	for goal in goals:
		if compact and goal.get("key") == "rating": continue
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
		var task := _description(goal_title,20 if app.career_tab=="season" else 17)
		task.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(task)
		line.add_child(UI.label("Готово" if compact and goal.get("complete",false) else "%d / %d" % [value,target],17,accent if goal.get("complete",false) else UI.TEXT))
		var bar := ProgressBar.new()
		bar.custom_minimum_size.y = 5
		bar.max_value = target
		bar.value = value
		bar.show_percentage = false
		bar.add_theme_stylebox_override("fill",UI.rail(accent))
		card.add_child(bar)

static func _trophy_status(app,parent: Node,trophy: Dictionary) -> void:
	if trophy.claimed:
		parent.add_child(UI.label("Трофей получен",23,TEAL))
		return
	if not trophy.unlocked:
		parent.add_child(_description("Выполни все цели Бриллиантовой лиги, чтобы открыть чемпионскую медаль и трофей. MOTERRAIN GT покупается отдельно в гараже."))
		return
	parent.add_child(_description("Чемпионская медаль уже отмечает ник. Трофей забирается отдельно."))
	var claim := UI.button("Забрать трофей Бриллиантовой лиги",_claim_trophy.bind(app),true)
	claim.name = "ClaimChampionTrophy"
	parent.add_child(claim)

static func _claim_trophy(app) -> void:
	if app.profile.transact(func():return app.career.claim_champion_trophy()):
		app.show_screen("career")
		app.notify("Трофей Бриллиантовой лиги отмечен в карьере")
	else:
		app.notify("Не удалось сохранить трофей. Попробуй ещё раз.")

static func _champion_medal(parent: Node, medal: Dictionary, compact := false) -> void:
	if medal.is_empty(): return
	var size := 28 if compact else 34
	var icon := Control.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = Vector2(size,size)
	icon.tooltip_text = str(medal.tooltip)
	icon.accessibility_name = str(medal.tooltip)
	parent.add_child(icon)
	var inset := 3.0 if compact else 2.0
	UI.glyph(icon,"champion",Rect2(inset,inset,size-inset*2,size-inset*2),Color("e9c47d"))

static func _calendar(app,id: String) -> void:
	app.calendar_filter = 0
	app.calendar_available = false
	app.career_calendar_league = id
	_tab(app,"events")

static func _events(app,parent: Node) -> void:
	var heading := UI.row(parent)
	var summary := UI.line_of(heading,"",24,UI.TEXT,690)
	var filter := OptionButton.new()
	filter.name = "CalendarFilter"
	filter.accessibility_name = "Фильтр заездов"
	for label in ["Все этапы","Без победы","Без финиша","Зачётные этапы","Дрифт","Драг"]:
		filter.add_item(label)
	filter.select(app.calendar_filter)
	filter.item_selected.connect(func(index):
		app.calendar_filter = index
		app.show_screen("career")
		app._focus_body_button("CalendarFilter"))
	filter.custom_minimum_size = Vector2(260,50)
	heading.add_child(filter)
	var available:=UI.button("Только доступные",func():
		app.calendar_available=not app.calendar_available
		app.show_screen("career")
		app._focus_body_button("CalendarAvailable"))
	available.name="CalendarAvailable"
	UI.segment(available,app.calendar_available)
	available.custom_minimum_size.x=278
	heading.add_child(available)
	heading.add_child(UI.label("Показать лигу",20,UI.SECONDARY))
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
		app.show_screen("career")
		var selector := app.body.find_child("CalendarLeague",true,false) as OptionButton
		if selector:
			selector.grab_focus())
	heading.add_child(picker)
	for league in leagues:
		if league.id != selected: continue
		var table := _card(parent)
		table.add_theme_constant_override("separation",10)
		var recommended: Dictionary = app.career.next_season_event(app.selected_car)
		var featured_id := str(recommended.get("event",{}).get("id",""))
		var event_progress := {}
		var league_progress: Dictionary = app.career.promotion_progress(selected)
		for stage: Dictionary in league_progress.get("eventProgress",[]):
			var data: Dictionary = stage.get("event",{})
			event_progress[str(data.get("id",""))] = stage

		var count:=0
		var calendar := _league_calendar(app,league.id)
		for event in calendar:
			var rank := int(app.profile.data.leagueProgress.bestPositionByEvent.get(event.id,0))
			var record: Dictionary = app.profile.data.get("eventStats",{}).get(event.id,{})
			if rank == 0: rank = int(record.get("bestPosition",0))
			match app.calendar_filter:
				1:
					if rank == 1 or int(record.get("wins",0)) > 0: continue
				2:
					if rank > 0: continue
				3:
					if not app.career.championship_event(event): continue
				4:
					if not event.has("driftTargetSeconds"): continue
				5:
					if event.mode != "drag": continue
			var car_id: String = app.career.entry_car_for(event,app.selected_car)
			var status: Dictionary = app.career.event_status(event.id,car_id)
			if app.calendar_available and not status.canEnter:continue
			if count>0:_divider(table)
			count+=1
			var row := UI.row(table,20)
			row.custom_minimum_size.y = 109
			var photo := TextureRect.new()
			preload("res://scripts/presentation/race_photo.gd").bind(photo,app,event.trackId)
			photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			photo.custom_minimum_size = Vector2(172,97)
			photo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(photo)
			var description := UI.column(row,5)
			description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			description.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var stage_title := UI.line_of(description,event.title,24,UI.TEXT,680)
			stage_title.tooltip_text = event.title
			var venue: Dictionary = app.track(event.trackId)
			description.add_child(_description("%s   ·   %s" % [venue.name,_format(app,event)],17))
			var result := "Лучшее место  %d" % rank if rank else "Ещё нет финиша"
			var score := int(app.profile.data.leagueProgress.bestEventRatingPoints.get(event.id,0))
			if score: result += "   ·   Рейтинг  +%d" % score
			UI.line_of(description,result,16,TEAL if rank else UI.SECONDARY)
			var eligibility := UI.label(_event_eligibility(app,event,status),17,UI.PRIMARY if status.canEnter else UI.SECONDARY)
			eligibility.name = "LeagueStageStatus_" + str(event.id)
			eligibility.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			eligibility.tooltip_text = _event_eligibility(app,event,status)
			eligibility.custom_minimum_size.x = 247
			eligibility.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(eligibility)
			var primary: bool = event.id == featured_id and status.unlocked
			var action := UI.button("Подробнее" if status.canEnter else "Как открыть",_event_details.bind(app,event,car_id,league.id,event_progress.get(event.id,{})))
			action.name = "LeagueStage_" + str(event.id)
			action.custom_minimum_size.x = 164
			action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(action)
			if status.canEnter:
				var start := UI.button("К старту   →",_event.bind(app,event,car_id),primary)
				start.name = "CalendarPrepare_" + str(event.id)
				start.tooltip_text = "Подготовка · "+str(app.car(car_id).name)
				start.custom_minimum_size.x = 161
				start.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				row.add_child(start)
		summary.text = "Этапы   %d / %d" % [count,calendar.size()]
		if count==0:
			table.add_child(_description("Нет этапов с такими условиями. Посмотри все заезды выбранной лиги.",22))
			UI.action(table,"CalendarReset","Показать все этапы",_calendar.bind(app,selected))

static func _event_details(app,event: Dictionary,car_id: String,league_id: String,stage: Dictionary) -> void:
	var status: Dictionary = app.career.event_status(event.id,car_id)
	var venue: Dictionary = app.track(event.trackId)
	var difficulty: String = app.career.event_difficulty(event,app.settings.get("difficulty","normal"))
	var quote: Dictionary = app.career.event_reward_preview(event,difficulty)
	var best := int(stage.get("bestPosition",app.profile.data.leagueProgress.bestPositionByEvent.get(event.id,0)))
	var best_rating := int(stage.get("bestRating",app.profile.data.leagueProgress.bestEventRatingPoints.get(event.id,0)))
	var counts_for_promotion := bool(stage.get("countsForPromotion",app.career.championship_event(event)))
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",14)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hero := UI.row(content,18)
	var photo := TextureRect.new()
	preload("res://scripts/presentation/race_photo.gd").bind(photo,app,event.trackId)
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	photo.custom_minimum_size = Vector2(244,137)
	hero.add_child(photo)
	var intro := UI.column(hero,7)
	intro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intro.add_child(UI.label(LEAGUE_NAMES.get(league_id,"Лига MOTERRAIN"),17,LEAGUE_ACCENTS.get(league_id,UI.PRIMARY)))
	intro.add_child(UI.label(venue.name + "  ·  " + _format(app,event),19))
	var summary := str(event.get("description",""))
	if event.has("driftTargetSeconds"):
		summary += " Для зачёта требуется провести в заносе не менее %d с." % int(event.driftTargetSeconds)
	if not summary.is_empty(): intro.add_child(_description(summary,17))
	var metrics := GridContainer.new()
	metrics.columns = 4
	metrics.add_theme_constant_override("h_separation",18)
	metrics.add_theme_constant_override("v_separation",8)
	for pair in [["ФОРМАТ",_event_distance(event)], ["СОПЕРНИКИ","%d" % int(event.opponents)], ["СЛОЖНОСТЬ",str(FIELD_NAMES.get(difficulty,"Средний"))], ["КЛАСС","/".join(event.get("allowedClasses",[]))]]:
		var metric := UI.column(metrics,2)
		metric.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		metric.add_child(UI.label(str(pair[0]),13,UI.SECONDARY))
		metric.add_child(UI.label(str(pair[1]),18,UI.TEXT))
	content.add_child(metrics)
	_divider(content)
	var details_row := UI.row(content,14)
	var car_card := _card(details_row)
	car_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	car_card.add_theme_constant_override("separation",7)
	car_card.add_child(UI.label("Машина и допуск",21))
	var car_name := str(app.career.car(car_id).get("name","Текущая машина"))
	var access := _event_eligibility(app,event,status)
	var access_label := UI.label((car_name + "  ·  " if status.unlocked else "") + access,17,UI.PRIMARY if status.canEnter else UI.SECONDARY)
	access_label.name = "LeagueStageDetailStatus"
	access_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	car_card.add_child(access_label)
	var stock_names: Array[String] = []
	for stock_car: Dictionary in app.career.eligible_stock_cars(event):
		stock_names.append("%s (%s)" % [str(stock_car.name),str(stock_car.classId)])
	var stock_label := _description("Подходят без улучшений: " + (", ".join(stock_names) if not stock_names.is_empty() else "нет заводской машины для этого регламента"),15)
	stock_label.name = "LeagueStageCars_" + str(event.id)
	car_card.add_child(stock_label)
	var progress_card := _card(details_row)
	progress_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress_card.add_theme_constant_override("separation",7)
	progress_card.add_child(UI.label("Результат и повышение",21))
	if counts_for_promotion:
		var points_text := "Лучший финиш на этом этапе даёт очки рейтинга для повышения."
		if best_rating > 0:
			points_text = "В рейтинге за этап уже учтено "+_count(best_rating,"очко","очка","очков")+". Повторный заезд изменит зачёт только при лучшем результате."
		elif int(quote.get("rating",0)) > 0:
			points_text = "За лучший финиш можно получить до %d очков рейтинга для повышения." % int(quote.rating)
		progress_card.add_child(_description(points_text,16))
	else:
		progress_card.add_child(_description("Этот формат приносит награду за гонку, но не добавляет очки рейтинга для повышения.",16))
	progress_card.add_child(_description("Лучший финиш: %s" % ("%d место" % best if best > 0 else "пока нет результата"),16))
	var payout := UI.label("За заезд  " + app._finish_payout_estimate(quote),18,UI.PRIMARY)
	payout.tooltip_text = "Оценка выплаты: сумма зависит от места и чистоты финиша."
	progress_card.add_child(payout)
	if event.has("firstWinBonus"):
		var first_win: Dictionary = quote.get("firstWin",{})
		var bonus_text := "Бонус за первую победу уже получен"
		var bonus_color := UI.SECONDARY
		if not first_win.is_empty():
			bonus_text = "Первая победа  +%s  ·  +%d XP" % [UI.money(first_win.credits),int(first_win.xp)]
			bonus_color = UI.PRIMARY
		var award:=UI.label(bonus_text,16,bonus_color)
		award.name="LeagueStageFirstWin_"+str(event.id)
		progress_card.add_child(award)
	var mission: Dictionary = app.career.league_mission(str(event.id))
	if not mission.is_empty():
		var mission_card := _card(content)
		mission_card.add_theme_constant_override("separation",6)
		mission_card.add_child(UI.label("Испытание этапа",20))
		mission_card.add_child(UI.label(str(mission.get("title","Миссия")),17,UI.TEXT))
		mission_card.add_child(_description(str(mission.get("description","")),15))
		var mission_reward := "Выполнено · награда уже получена" if bool(mission.get("claimed",false)) else "Награда  %s  ·  %d XP" % [UI.money(int(mission.get("rewardCredits",0))),int(mission.get("rewardXp",0))]
		mission_card.add_child(UI.label(mission_reward,15,TEAL if bool(mission.get("claimed",false)) else UI.PRIMARY))
	var action_text := "Этап пока закрыт"
	if status.unlocked:
		var route := _event_route(app,event,status)
		action_text = "Подобрать машину в гараже" if route == "purchase" else "Исправить допуск" if not status.canEnter else "Подготовка к заезду"
	var action := UI.button(action_text + ("  →" if status.unlocked else ""),_event.bind(app,event,car_id),status.unlocked)
	UI.slanted(action,status.unlocked)
	action.name = "LeagueStageDetailStart_" + str(event.id)
	action.disabled = not status.unlocked
	var dialog_frame: VBoxContainer = app.dialog(event.title,content,Vector2(1122,880))
	dialog_frame.add_child(HSeparator.new())
	dialog_frame.add_child(action)
	if status.unlocked:
		var heading := dialog_frame.get_child(0) as HBoxContainer
		var close_button := heading.get_child(1) as Button
		close_button.focus_next = close_button.get_path_to(action)
		close_button.focus_previous = close_button.get_path_to(action)
		action.focus_next = action.get_path_to(close_button)
		action.focus_previous = action.get_path_to(close_button)

static func _event_eligibility(app,event: Dictionary,status: Dictionary) -> String:
	if not status.leagueUnlocked:
		return "Откроется позже · "+str(LEAGUE_NAMES[event.leagueId])
	if not status.levelUnlocked:
		return "Требуется уровень %d" % event.unlockLevel
	if not status.previousWon:
		var previous: Dictionary = app.career.event(event.get("requiresWin",""))
		var league_name := str(LEAGUE_NAMES.get(str(previous.get("leagueId","")),""))
		var league_hint := " · "+league_name if not league_name.is_empty() else ""
		return "Сначала выиграй заезд «%s»%s" % [str(previous.get("title","предыдущий этап")),league_hint]
	if not status.canEnter:
		var offer: Dictionary = app.career.entry_purchase_for(event)
		if not offer.is_empty(): return "К покупке: "+_purchase_hint(app,offer)
	for check in status.inspection.checks:
		if not check.ok:
			return str(check.name)+" · "+str(check.get("detail",""))
	return "Допуск получен"

static func _event_route(app,event: Dictionary,status: Dictionary) -> String:
	if not status.unlocked: return "locked"
	if not status.canEnter:
		return "briefing" if app.career.entry_purchase_for(event).is_empty() else "purchase"
	return "briefing"

static func _event(app,event: Dictionary,car_id: String = "") -> void:
	if car_id.is_empty(): car_id = app.selected_car
	if car_id not in app.profile.data.ownedCars: return
	var status: Dictionary = app.career.event_status(event.id,car_id)
	if not status.unlocked:
		app.notify(_event_eligibility(app,event,status))
		return
	if not status.canEnter:
		var offer: Dictionary = app.career.entry_purchase_for(event)
		if not offer.is_empty():
			_garage_car(app,offer.id,event.id)
			return
	app.open_event_briefing(event,car_id)

# Suggestions only set up the race. Keep the saved favourite track intact.
static func _contract_track(app,id:String) -> String:
	var selected:=str(app.settings.get("track_id","apex-park"))
	if id in ["drag-record","drag-finish"]:return "drag-strip"
	if id=="new-track":return "port-aurora" if selected=="port-aurora" else "sierra-alta"
	return selected if selected in ["apex-park","port-aurora","sierra-alta"] else "apex-park"

static func _contracts(app,parent: Node) -> void:
	var tasks:=UI.row(parent,18)
	for contract in app.career.daily_contracts():
		var daily:=_card(tasks)
		daily.add_theme_constant_override("separation",10)
		var heading:=UI.column(daily,6)
		var title:=UI.label(contract.title,23)
		title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		heading.add_child(title)
		var reward := "Получено" if contract.complete else "+%s   /   +%d XP" % [UI.money(contract.credits),contract.xp]
		heading.add_child(UI.label(reward,18,TEAL if contract.complete else UI.PRIMARY))
		var goal:=_description(str(contract.get("text","")),18)
		goal.custom_minimum_size=Vector2(0,51)
		daily.add_child(goal)
		var track:=_contract_track(app,contract.id)
		var venue=app.catalog.tracks.filter(func(item):return item.id==track)[0]
		var open:=UI.button("Выполнено сегодня" if contract.complete else "К заезду    ·    "+venue.name+"    →",_venue.bind(app,track))
		open.name="PrepareDaily_"+contract.id
		open.disabled=contract.complete
		open.add_theme_font_size_override("font_size",18)
		daily.add_child(open)
	parent.add_child(UI.label("Контракт со спонсором",30))
	parent.add_child(_description("Выбери одного спонсора. Для чистого финиша избегай контактов, возврата машины на трассу и выездов за пределы полотна дольше 12 секунд суммарно."))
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
		card.add_child(UI.label(sponsor.name,28,TEAL if active else UI.TEXT))
		var description := _description(sponsor.description,18)
		description.custom_minimum_size.y = 48
		card.add_child(description)
		_divider(card)
		for step in progress.steps:
			var line := UI.row(card)
			_cell(line,str(GOALS.get(step.key,step.key)),150,UI.SECONDARY,17).size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(UI.label("%d / %d" % [mini(step.current,step.target),step.target],18,UI.PRIMARY if step.done else UI.TEXT))
			UI.level_bar(card,float(step.current)/maxf(1,step.target),TEAL if step.done else UI.PRIMARY,4)
		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.add_child(spacer)
		card.add_child(UI.label("%s  +  %d опыта" % [UI.money(progress.credits),progress.xp],19,UI.PRIMARY))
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
		card.add_theme_constant_override("separation",9)
		var header := UI.row(card,20)
		var picture := TextureRect.new()
		preload("res://scripts/presentation/race_photo.gd").bind(picture,app,venue.id)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.custom_minimum_size = Vector2(205,109)
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.add_child(picture)
		var nameplate := UI.column(header,4)
		nameplate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nameplate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		nameplate.add_child(UI.label(venue.name,31))
		nameplate.add_child(UI.label(venue.theme,17,UI.SECONDARY))
		nameplate.add_child(UI.label("Медали  %d / %d" % [stored.claimed.size(),app.catalog.programs.VENUE_MEDALS.size()],18,UI.PRIMARY))
		var medals := UI.row(nameplate,5)
		for i in app.catalog.programs.VENUE_MEDALS.size():
			var line := UI.level_bar(medals,1. if i < stored.claimed.size() else 0.,TEAL,5)
			line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if progress.next != null:
			var next := UI.row(card)
			UI.line_of(next,progress.next.name,23,UI.TEXT,690)
			next.add_child(UI.label(UI.money(progress.next.credits)+"  ·  +%d XP" % progress.next.xp,18,UI.PRIMARY))
			for step in progress.steps:
				var goal := UI.row(card,10)
				_cell(goal,GOALS.get(step.key,step.key),160,UI.SECONDARY,18).size_flags_horizontal = Control.SIZE_EXPAND_FILL
				goal.add_child(UI.label("%d / %d" % [mini(step.current,step.target),step.target],19,TEAL if step.done else UI.TEXT))
		else:
			card.add_child(UI.label("Все медали получены",22,TEAL))
		_divider(card)
		var footer := UI.row(card,15)
		var record: Dictionary = stored.records.get(app.selected_car,{})
		var best := UI.format_time(record.get("bestDragMs",0) if venue.id == "drag-strip" else record.get("bestLapMs",0))
		_cell(footer,str(app.car().name)+"   ·   "+best,165,UI.PRIMARY,18).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		footer.add_child(UI.button("Выбрать трассу  →",_venue.bind(app,venue.id)))

static func _venue(app,id: String) -> void:
	app.race_options_open=false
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
	var identity := UI.row(pilot,8)
	_champion_medal(identity,app.career.champion_medal(),true)
	var pilot_name := UI.label(app.accounts.display_name(),33)
	pilot_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pilot_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	identity.add_child(pilot_name)
	var stats := UI.row(pilot,12)
	_metric(stats,"Заезды","%d" % data.races)
	_metric(stats,"Победы","%d" % data.wins)
	_metric(stats,"Подиумы","%d" % data.podiums)
	_metric(stats,"Пробег","%.1f км" % data.distanceKm)
	_divider(pilot)
	var mastery: Dictionary = data.mastery.get(app.selected_car,{"xp":0})
	pilot.add_child(UI.label("%s · мастерство %d" % [app.car().name,app.career.mastery_level(mastery.xp)],23))
	pilot.add_child(UI.label("Баланс  "+UI.money(data.credits),25,UI.PRIMARY))

	var target := _card(dossier)
	target.add_child(UI.label("Следующая машина",30))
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
	goals.add_child(UI.label("Достижения   %d / %d" % [data.programs.claimedMilestones.size(),app.catalog.programs.CAREER_MILESTONES.size()],30))
	UI.level_bar(goals,float(data.programs.claimedMilestones.size())/maxf(1,app.catalog.programs.CAREER_MILESTONES.size()))
	var milestones: Array = app.catalog.programs.CAREER_MILESTONES.duplicate()
	milestones.sort_custom(func(a,b): return a.id not in data.programs.claimedMilestones and b.id in data.programs.claimedMilestones)
	for milestone in milestones:
		var claimed: bool = milestone.id in data.programs.claimedMilestones
		_divider(goals)
		var line := UI.row(goals,18)
		var title := UI.label(milestone.name,20,UI.SECONDARY if claimed else UI.TEXT)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(title)
		var progress: Dictionary = app.career.milestone_progress(milestone)
		line.add_child(UI.label("Получено" if claimed else UI.money(app.career.Programs.milestone_reward(milestone).credits),17,TEAL if claimed else UI.PRIMARY))
		if not claimed:
			if milestone.has("league"):
				goals.add_child(_description("Дойди до лиги «%s»" % LEAGUE_NAMES[milestone.league],17))
			else:
				goals.add_child(_description("%s · %d / %d" % [GOALS.get(milestone.stat,milestone.stat),progress.current,progress.target],17))

static func funding_event(app,requested: Dictionary) -> Dictionary:
	var leagues: Array = app.catalog.career.LEAGUES
	var available_league: String = app.profile.data.leagueProgress.unlockedLeague
	var ordered: Array[String] = [available_league]
	for league: Dictionary in leagues:
		if league.id == available_league: break
		ordered.insert(1,str(league.id))
	# Prefer a new result on a full-length stage to grinding a discounted repeat.
	# Keep short drag runs behind championship repeats for this funding shortcut.
	var progress: Dictionary = app.profile.data.leagueProgress
	var stats: Dictionary = app.profile.data.eventStats
	var best_rank := 5
	var choice := {}
	for id in ordered:
		for stage: Dictionary in app.career.league_events(id):
			if stage.id == requested.id: continue
			var previous: Dictionary = stats.get(stage.id,{})
			var fresh := int(previous.get("bestPosition",0)) == 0 and int(previous.get("wins",0)) == 0
			fresh = fresh and int(progress.bestPositionByEvent.get(stage.id,0)) == 0 and int(progress.bestEventRatingPoints.get(stage.id,0)) == 0
			var championship: bool = app.career.championship_event(stage)
			var rank := 4
			if championship:
				rank = 0 if fresh else 2
			elif fresh:
				rank = 3 if stage.mode == "drag" else 1
			if rank >= best_rank: continue
			var car_id: String = app.career.entry_car_for(stage,app.selected_car)
			if car_id not in app.profile.data.ownedCars or not app.career.event_status(stage.id,car_id).canEnter: continue
			if rank == 0: return stage
			best_rank = rank
			choice = stage
	return choice

static func _garage_car(app,id: String,event_id: String = "") -> void:
	for index in app.catalog.cars.size():
		if app.catalog.cars[index].id == id:
			app.viewed_index = index
			app.garage_entry_event = event_id
			app.garage_entry_car = id if not event_id.is_empty() else ""
			if id in app.profile.data.ownedCars: app._select_owned_car(id)
			app.show_screen("garage")
			return

static func _target(app,id: String) -> void:
	if app.profile.transact(func():return app.career.set_target_car(id)):
		app.show_screen("career")
		var selector := app.body.find_child("CareerSavingsGoal",true,false) as OptionButton
		if selector: selector.grab_focus()
