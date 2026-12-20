extends RefCounted
const UI = preload("res://scripts/presentation/ui.gd")
const Chart = preload("res://scripts/presentation/line_chart.gd")
const Telemetry = preload("res://scripts/engineering/native_telemetry.gd")
const RaceInstruments = preload("res://scripts/presentation/race_instruments.gd")
const TrackMap = preload("res://scripts/presentation/track_map.gd")
const CareerScreen = preload("res://scripts/presentation/career_screen.gd")
const ACCENT := UI.PRIMARY
const SURFACE := Color("ffffff")
const COLUMN_WIDTHS := [78,469,212,201]
const LEAGUE_RESULT_TEXT := {
	"wrong-field":"Рейтинг не начислен: состав соперников не соответствует регламенту.",
	"wrong-format":"Рейтинг не начислен: формат гонки не соответствует регламенту.",
	"below-difficulty":"Рейтинг не начислен: сложность ниже регламента лиги.",
	"ineligible-entry":"Рейтинг не начислен: не выполнены требования допуска.",
	"false-start":"За фальстарт начислена только часть выплаты за финиш.",
}

static func build(view,rows: Array) -> void:
	var app = view.app
	for child in view.overlay.get_children():
		view.overlay.remove_child(child)
		child.queue_free()
	var background := ColorRect.new()
	background.color = Color("faf9fbfb")
	UI.place(background,view.overlay,Rect2(0,0,1920,1080))
	if not view.session_kind.is_empty():
		_practice(view,rows)
		return
	var result: Dictionary = {}
	for row in rows:
		if row.get("is_player",false):
			result = row.duplicate(true)
	result.merge({"session_id":view.session_id,"carId":view.source_car.id,"trackId":view.source_track.id,"mode":view.sim.settings.mode,"position":view.sim.player.position,"participants":view.sim.cars.size(),"opponents":view.sim.cars.size()-1,"laps":view.sim.laps,"difficulty":view.race_options.get("difficulty","normal"),"eventId":view.event.get("id",""),"rewardScale":view.event.get("rewardScale",1.0),"bestLapMs":view.sim.player.best_lap,"dragTimeMs":view.sim.player.drag_time_ms,"falseStart":view.sim.player.false_start,"offTrackSeconds":view.sim.session_stats.off_track_seconds,"collisions":view.sim.session_stats.collisions,"resets":view.sim.session_stats.resets,"driftSeconds":view.sim.session_stats.drift_seconds,"distanceKm":view.sim.session_stats.distance_meters/1000.0,"topSpeedKmh":view.sim.session_stats.top_speed_kmh},true)
	var spectator: bool = view.network_session!=null and not view.sim.player.is_player
	var receipt: Dictionary = {"ok":true,"reward":{},"before":{},"after":{}} if spectator else load("res://scripts/domain/native_rewards.gd").new(app.profile,app.career).complete(result,"",view.sim.player.service)
	var reward: Dictionary = receipt.get("reward",{})
	var promotion := _settled_promotion(receipt)
	if app.weekend:
		app.weekend.cancel()
	var competitive_win: bool = not spectator and view.sim.cars.size() > 1 and view.sim.player.position == 1 and not view.sim.player.false_start
	_title(view,"ФИНИШ","Повышение в лиге" if not promotion.is_empty() else ("Победа" if competitive_win else "Заезд завершён"))
	var route := TrackMap.new()
	UI.place(route,view.overlay,Rect2(875,57,249,168))
	route.configure(view.source_track,[],null,view.sim.drag_distance_m)
	var drag: bool = view.sim.settings.mode == "drag"
	var trap_speed := float(result.get("dragTrapSpeedKmh",0.0))
	_metrics(view.overlay,[
		["ПОЗИЦИЯ","%d / %d" % [view.sim.player.position,view.sim.cars.size()]],
		["ВРЕМЯ ЗАЕЗДА",UI.format_time(result.get("finish_time",result.get("race_time_ms",0)))],
		["СКОРОСТЬ НА ФИНИШЕ","%.0f км/ч" % trap_speed if trap_speed > 0 else "—"] if drag else
			["ЛУЧШИЙ КРУГ",UI.format_time(result.bestLapMs)],
	])
	UI.place(UI.label("Места в заезде",32),view.overlay,Rect2(72,287,1050,50))
	var penalty_ms: int = view.sim.player.drag_penalty_ms if drag and not spectator else 0
	if penalty_ms > 0:
		var notice := UI.label("Фальстарт: +%s с к итоговому времени" % UI.penalty_seconds(penalty_ms),20,Color("9d4c02"))
		notice.name = "DragFinishPenalty"
		notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		UI.place(notice,view.overlay,Rect2(495,287,625,50))
	var heading := UI.column(view.overlay,0)
	heading.position = Vector2(72,345)
	_result_row(heading,["Поз.","Пилот","Время","На финише" if drag else "Лучший круг"],false,true)
	var scroller := ScrollContainer.new()
	scroller.name = "Classification"
	scroller.follow_focus = true
	scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(scroller,view.overlay,Rect2(72,393,1052,492))
	var table := UI.column(scroller,0)
	var classified := rows.duplicate()
	classified.sort_custom(func(a,b): return a.position < b.position)
	var has_champion_medal: bool = not app.career.champion_medal().is_empty()
	for row in classified:
		var final_column := UI.format_time(row.get("best_lap",0))
		if drag:
			var speed := float(row.get("dragTrapSpeedKmh",0.0))
			final_column = "%.0f км/ч" % speed if speed > 0.0 else "—"
		var local: bool = row.get("is_player",false) and not spectator
		var pilot_name: String = app.accounts.display_name() if local and has_champion_medal else "Ты" if local else str(row.name)
		_result_row(table,["%02d" % row.position,pilot_name,UI.format_time(row.get("finish_time",row.get("race_time_ms",0))),final_column],local,false,local and has_champion_medal)
	var panel := PanelContainer.new()
	UI.place(UI.label("Наблюдение" if spectator else "Прогресс пилота",32),view.overlay,Rect2(1174,287,674,50))
	var career_result: bool = not view.event.is_empty() and not spectator
	UI.place(panel,view.overlay,Rect2(1174,345,674,542 if career_result else 0))
	panel.name = "FinishProgress"
	var card := UI.box(Color("f0f2f7"),ACCENT,4)
	card.set_border_width_all(0)
	card.border_width_top = 2
	card.content_margin_left = 30
	card.content_margin_right = 30
	card.content_margin_top = 22
	card.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel",card)
	var content: Control = panel
	if career_result:
		var progress_scroll := ScrollContainer.new()
		progress_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		progress_scroll.follow_focus = true
		panel.add_child(progress_scroll)
		content = progress_scroll
	var column := UI.column(content,10 if career_result else 19)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if spectator:
		column.add_child(UI.label("Итоги гонки доступны всем участникам комнаты.",22,UI.SECONDARY))
		_actions(view)
		return
	if not promotion.is_empty():
		_promotion_card(column,app,promotion)
	var reward_row := UI.row(column,28)
	var credit_label := UI.label("+0 CR",42,ACCENT)
	reward_row.add_child(credit_label)
	var xp_label := UI.label("+0 XP",29)
	reward_row.add_child(xp_label)
	var pilot_xp := float(app.profile.data.xp)
	var pilot_progress := NativeCareer.xp_progress(pilot_xp)
	var level_row := UI.row(column,20)
	var level_label := UI.label("Уровень %d" % int(pilot_progress.level),25)
	level_label.name = "FinishPilotLevel"
	level_row.add_child(level_label)
	var next_level_label := UI.label(UI.pilot_level_hint(pilot_progress,pilot_xp),19,UI.SECONDARY)
	next_level_label.name = "FinishPilotNextLevel"
	next_level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	level_row.add_child(next_level_label)
	var bar := ProgressBar.new()
	bar.name = "FinishPilotXP"
	bar.custom_minimum_size.y = 10
	bar.max_value = 1
	bar.show_percentage = false
	bar.add_theme_stylebox_override("fill",UI.rail(ACCENT))
	bar.value = UI.pilot_level_fraction(pilot_progress)
	column.add_child(bar)
	# Keep the settlement summary visible. The optional block is only attached
	# once and opening it never runs the settlement or reward animation again.
	var details := VBoxContainer.new()
	details.name = "FinishDetailsBody"
	details.add_theme_constant_override("separation",10)
	if career_result and receipt.get("ok",false) and int(reward.get("bonusCredits",0)) > 0:
		var split := UI.label("За финиш %s  ·  Бонусы +%s" % [UI.money(reward.raceCredits),UI.money(reward.bonusCredits)],17,UI.SECONDARY)
		split.name = "FinishCreditBreakdown"
		details.add_child(split)
	if receipt.get("ok",false) and view.sim.player.service and view.sim.player.service.tank:
		var trip = view.sim.player.service.tank
		if trip.bonus>0:
			details.add_child(UI.label("Экономичный финиш    +%d CR   ·   Включено в бонусы"%trip.bonus,17,ACCENT))
	if reward.get("repeatCustom",false):
		details.add_child(UI.label("Выплата за частый повтор трассы снижена. Сменить трассу можно в меню гонок.",17,UI.SECONDARY))
	var feedback: Dictionary = reward.get("leagueFeedback",{})
	var rating := int(feedback.get("ratingAdded",0))
	var counts := bool(feedback.get("eligible",false)) and bool(feedback.get("countsForPromotion",false))
	if career_result and receipt.get("ok",false):
		var rating_label := "К повышению: +%d очков рейтинга" % rating if counts and rating > 0 else "Очки к повышению не изменились" if counts else "Заезд вне зачёта повышения"
		if not promotion.is_empty():
			rating_label = "Порог лиги достигнут · +%d очков рейтинга" % rating
		var reading := UI.label(rating_label,22,ACCENT if rating>0 else UI.SECONDARY)
		reading.name = "FinishLeagueRatingAward"
		reading.tooltip_text = "В зачёт идёт лучший результат этапа; чистый финиш добавляет 1 очко." if counts else "Этот формат приносит кредиты и опыт, но не очки рейтинга для повышения."
		column.add_child(reading)
		var mission_result: Dictionary = reward.get("leagueMission",{})
		if not mission_result.is_empty():
			var mission_text := "Испытание не выполнено: %s" % str(mission_result.get("title",""))
			var mission_color := UI.SECONDARY
			if mission_result.get("completed",false):
				mission_text = "Испытание выполнено: %s · +%s CR / +%d XP" % [str(mission_result.get("title","")),UI.money(mission_result.get("awardedCredits",0)),int(mission_result.get("awardedXp",0))]
				mission_color = ACCENT
			elif mission_result.get("alreadyCompleted",false):
				mission_text = "Испытание уже выполнено: %s" % str(mission_result.get("title",""))
				mission_color = UI.TEXT
			var mission_label := UI.label(mission_text,18,mission_color)
			mission_label.name = "FinishLeagueMission"
			mission_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			column.add_child(mission_label)
		var drift_target: float = float(view.event.get("driftTargetSeconds",0.0))
		if drift_target > 0.0:
			var goal_met: bool = reward.get("eventGoalMet",false)
			var status := "Цель выполнена" if goal_met else "Цель не выполнена"
			var drift_summary := UI.label("%s: %s" % [status,UI.drift_progress(result.driftSeconds,drift_target)],20,ACCENT if goal_met else UI.SECONDARY)
			drift_summary.name = "FinishDriftGoal"
			drift_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			column.add_child(drift_summary)
		var raw_award: Variant = reward.get("leagueAward")
		var award: Dictionary = raw_award if raw_award is Dictionary else {}
		var season_prize: Dictionary = award.get("seasonPrize",{})
		var podium_bonus := int(award.get("podiumCredits",0))
		var message := ""
		var reason := str(feedback.get("reason",""))
		var title_awarded: bool = str(award.get("leagueId","")) == "apex-elite" and not season_prize.is_empty()
		if title_awarded:
			message = "Чемпионская медаль получена и появилась перед ником."
		elif not season_prize.is_empty():
			message = "Приз сезона зачислен."
		elif LEAGUE_RESULT_TEXT.has(reason):
			message = LEAGUE_RESULT_TEXT[reason]
		elif not counts:
			message = "Кредиты и опыт засчитаны. Этот заезд не влияет на повышение."
		elif reason == "best-not-improved":
			message = "Рейтинг не изменился: лучший результат не побит."
		elif feedback.leagueId != receipt.after.leagueId:
			message = "Заезд засчитан в сезон предыдущей лиги."
		# The promotion card above is the only congratulations treatment.
		if message != "" and promotion.is_empty():
			var explanation := UI.label(message,20,UI.PRIMARY if title_awarded else UI.SECONDARY)
			explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			column.add_child(explanation)
		if reward.get("repeatPilotXp",false):
			var repeat_label := UI.label("Повтор результата: −%d%% к XP за финиш" % roundi((1.0-NativeCareer.REPEAT_EVENT_XP_SCALE)*100.0),18,UI.SECONDARY)
			repeat_label.name = "FinishRepeatPilotXP"
			details.add_child(repeat_label)
		if not season_prize.is_empty():
			details.add_child(UI.label("Включён бонус сезона: "+UI.money(season_prize.get("credits",0)),18,ACCENT))
		elif podium_bonus > 0:
			details.add_child(UI.label("Включён бонус первого подиума: "+UI.money(podium_bonus),18,ACCENT))
		if counts:
			_finish_objectives(details, app, str(feedback.leagueId), receipt)
		if str(feedback.get("leagueId","")) == "apex-elite" and not season_prize.is_empty():
			var trophy: Dictionary = app.career.champion_trophy()
			if trophy.unlocked and not trophy.claimed:
				var prize_button := UI.button("К трофею Бриллиантовой лиги",_open_champion_trophy.bind(view))
				prize_button.name = "FinishChampionTrophy"
				column.add_child(prize_button)
	if not receipt.get("ok",false):
		var reasons := {"already-recorded":"Награда за этот заезд уже сохранена.","save-failed":"Не удалось сохранить прогресс. Освободи место на диске и повтори сохранение.","missing-session-id":"Не удалось определить заезд.","invalid-result":"Результат заезда не прошёл проверку.","invalid-session-id":"Не удалось определить заезд.","engineering-session":"Инженерные сессии проходят без денежных наград."}
		var failure := UI.label(reasons.get(receipt.get("reason",""),"Не удалось сохранить награду"),20,ACCENT)
		failure.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(failure)
		if receipt.get("reason")=="save-failed":
			var retry := UI.button("Повторить сохранение",func():build(view,rows))
			UI.slanted(retry)
			column.add_child(retry)
	else:
		var starting_xp := float(receipt.get("before",{}).get("xp",app.profile.data.xp-reward.get("xp",0)))
		var starting_level := NativeCareer.level(starting_xp)
		var update_reward := func(fraction: float):
			credit_label.text = "+"+UI.money(float(reward.get("credits",0))*fraction)
			xp_label.text = "+%d XP" % roundi(float(reward.get("xp",0))*fraction)
			var xp := starting_xp+float(reward.get("xp",0))*fraction
			var progress := NativeCareer.xp_progress(xp)
			var rank := int(progress.level)
			if rank > starting_level:
				level_label.text = "Уровень %d → %d" % [starting_level,rank]
				level_label.add_theme_color_override("font_color",ACCENT)
			else:
				level_label.text = "Уровень %d" % rank
			next_level_label.text = UI.pilot_level_hint(progress,xp)
			bar.value = UI.pilot_level_fraction(progress)
		if app.settings.reduced_motion:
			update_reward.call(1.0)
		else:
			var tween: Tween = view.create_tween()
			tween.tween_method(update_reward,0.0,1.0,1.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var session_stats := UI.label("Макс. скорость: %.0f км/ч  ·  Дистанция: %.2f км" % [result.topSpeedKmh,result.distanceKm],18,UI.SECONDARY)
	session_stats.name = "FinishSessionStats"
	session_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(session_stats)
	var expand := _disclosure("Детали заезда","Скрыть детали",details)
	expand.name = "FinishDetailsToggle"
	expand.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(expand)
	column.add_child(details)
	if career_result:
		var fit := func():
			panel.size.y = minf(542.0, column.get_combined_minimum_size().y + card.get_minimum_size().y)
		column.minimum_size_changed.connect(fit)
		fit.call()
	_actions(view,false,str(promotion.get("to","")))

static func _disclosure(closed_text: String, open_text: String, section: Control) -> Button:
	var button := Button.new()
	button.text = closed_text+"  ▾"
	button.add_theme_font_override("font",UI.font(620))
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size = Vector2(214,49)
	button.toggle_mode = true
	section.hide()
	button.toggled.connect(func(open: bool):
		section.visible = open
		button.text = (open_text+"  ▴") if open else (closed_text+"  ▾")
	)
	return button

# Render only the transition recorded by this successful save, not an already
# opened league, an unsaved result, or a duplicate result screen.
static func _settled_promotion(receipt: Dictionary) -> Dictionary:
	if not receipt.get("ok",false): return {}
	var value: Variant = receipt.get("reward",{}).get("leaguePromotion")
	if not value is Dictionary: return {}
	var from := str(value.get("from",""))
	var to := str(value.get("to",""))
	if from == to or not CareerScreen.LEAGUE_NAMES.has(from) or not CareerScreen.LEAGUE_NAMES.has(to): return {}
	if str(receipt.get("before",{}).get("leagueId","")) != from or str(receipt.get("after",{}).get("leagueId","")) != to: return {}
	return value

static func _promotion_card(parent: VBoxContainer,app,promotion: Dictionary) -> void:
	var to := str(promotion.to)
	var tint: Color = CareerScreen.LEAGUE_ACCENTS[to]
	var hero := PanelContainer.new()
	hero.name = "FinishLeaguePromotion"
	var style := UI.box(Color("ffffff").lerp(tint,0.11),tint,10)
	style.border_width_top = 3
	style.content_margin_top = 14
	style.content_margin_bottom = 15
	hero.add_theme_stylebox_override("panel",style)
	parent.add_child(hero)
	var row := UI.row(hero,16)
	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(70,80)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_theme_stylebox_override("panel",UI.box(tint,Color.TRANSPARENT,6,0))
	row.add_child(badge)
	var rank := NativePrograms.LEAGUES.find(to)
	var number := UI.label(CareerScreen.LEAGUE_NUMBERS[rank],31,Color("f0f2f7"))
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(number)
	var copy := UI.column(row,3)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.add_child(UI.label("ПОЗДРАВЛЯЕМ  /  НОВАЯ ЛИГА",15,tint))
	var title := UI.label(CareerScreen.LEAGUE_NAMES[to],32)
	title.name = "FinishPromotionNewLeague"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_child(title)
	var path := UI.label("%s  →  %s" % [CareerScreen.LEAGUE_NAMES[promotion.from],CareerScreen.LEAGUE_NAMES[to]],17,UI.SECONDARY)
	path.name = "FinishPromotionTransition"
	path.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_child(path)
	var next: Dictionary = app.career.promotion_progress(to)
	var prize: Dictionary = next.seasonReward
	var series_offer := UI.label("Классы: %s  ·  Приз сезона: %s + %d XP" % [app.career.league_class_summary(to),UI.money(prize.credits),int(prize.xp)],16,tint)
	series_offer.name = "FinishPromotionSeriesOffer"
	series_offer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_child(series_offer)
	var target := "До титула" if to == "apex-elite" else "До следующей лиги"
	var delta := UI.label("Рейтинг новой лиги  %d / %d  ·  %s: %d" % [next.points,next.league.promotionPoints,target,next.remainingPoints],16,tint)
	delta.name = "FinishPromotionRating"
	delta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_child(delta)
	if not app.settings.reduced_motion:
		hero.modulate.a = 0.30
		var animation := hero.create_tween()
		animation.tween_property(hero,"modulate:a",1.0,0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

static func _finish_objectives(column: VBoxContainer, app, league_id: String, receipt: Dictionary) -> void:
	var progress: Dictionary = app.career.promotion_progress(league_id)
	var previous: Dictionary = receipt.before.leagues.get(league_id,{}).get("objectives",{})
	var section := UI.column(column,3)
	section.name = "FinishLeagueObjectives"
	section.add_child(UI.label("ЦЕЛИ СЕЗОНА  /  " + str(CareerScreen.LEAGUE_NAMES[league_id]).to_upper(),17,CareerScreen.LEAGUE_ACCENTS[league_id]))
	for goal: Dictionary in progress.objectives:
		var line := UI.row(section,14)
		line.name = "FinishGoal_" + str(goal.key)
		var caption := UI.label(("✓  " if goal.complete else "·  ") + str(goal.label),18,UI.TEXT if goal.complete else UI.SECONDARY)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(caption)
		var current := int(goal.current)
		var target := int(goal.target)
		var delta := maxi(0, current - int(previous.get(goal.key,current)))
		var readout := "%d / %d" % [mini(current,target),target]
		# Older saves can have preserved completions from a previous ruleset.
		if goal.complete and current < target: readout = "Готово"
		if delta > 0: readout += "   +%d" % delta
		line.add_child(UI.label(readout,18,ACCENT if delta > 0 else UI.SECONDARY))

static func _open_champion_trophy(view) -> void:
	view.app.career_tab = "leagues"
	view.app.career_detail_league = "apex-elite"
	view.leave("career")

static func _result_row(table: VBoxContainer,values: Array,player: bool,heading := false,show_medal := false) -> void:
	var band := PanelContainer.new()
	var background := Color("eceffd") if player else SURFACE if heading else Color.TRANSPARENT
	var row_style := UI.box(background,ACCENT if player else Color.TRANSPARENT,4,0)
	row_style.set_border_width_all(1 if player else 0)
	row_style.content_margin_left = 15
	row_style.content_margin_right = 15
	row_style.content_margin_top = 4
	row_style.content_margin_bottom = 4
	band.add_theme_stylebox_override("panel",row_style)
	table.add_child(band)
	var row := UI.row(band,14)
	for index in values.size():
		if index == 1 and show_medal and not heading:
			var identity := UI.row(row,7)
			identity.custom_minimum_size = Vector2(COLUMN_WIDTHS[index],38)
			var icon := Control.new()
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.custom_minimum_size = Vector2(22,22)
			identity.add_child(icon)
			UI.glyph(icon,"champion",Rect2(0,0,22,22),UI.PRIMARY)
			var name := UI.label(str(values[index]),21,ACCENT)
			name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			identity.add_child(name)
			continue
		var cell := UI.label(str(values[index]),17 if heading else 21,UI.SECONDARY if heading else ACCENT if player else UI.TEXT)
		cell.custom_minimum_size = Vector2(COLUMN_WIDTHS[index],38)
		cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(cell)
	var line := ColorRect.new()
	line.color = UI.LINE
	line.custom_minimum_size.y = 1
	table.add_child(line)

static func _title(view,eyebrow: String,heading: String) -> void:
	# The photograph belongs to the circuit just driven, including the drag strip.
	var photo := TextureRect.new()
	preload("res://scripts/presentation/race_photo.gd").bind(photo,view.app,view.source_track.id,view.source_car.id)
	if photo.texture:
		photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.place(photo,view.overlay,Rect2(0,0,1920,256))
		var fade := GradientTexture2D.new()
		fade.fill_from = Vector2(0,0.2)
		fade.fill_to = Vector2(1,0.8)
		fade.gradient = Gradient.new()
		fade.gradient.offsets = PackedFloat32Array([0.0,0.48,1.0])
		fade.gradient.colors = PackedColorArray([Color("ffffff"),Color("ffffffbe"),Color("ffffff")])
		var overlay := TextureRect.new()
		overlay.texture = fade
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.place(overlay,view.overlay,Rect2(0,0,1920,256))
	else:
		photo.free()
	UI.rule(view.overlay,Rect2(72,69,32,3),ACCENT)
	UI.place(UI.label(eyebrow,17,ACCENT),view.overlay,Rect2(120,51,718,36))
	var title := UI.title(heading,60)
	UI.place(title,view.overlay,Rect2(68,88,803,86))
	UI.place(UI.label(view.source_track.name+"   /   "+view.source_car.name,23),view.overlay,Rect2(72,184,788,40))
	UI.rule(view.overlay,Rect2(0,255,1920,1))
	var service = view.sim.player.service
	if service and (service.tank or service.delta(service.hardest)>=.00005):
		var key: String = service.hardest
		var text := "%s   −%.2f %%   ›" % [service.items[key][0],service.delta(key)*100]
		if service.tank:
			var tank=service.tank
			text="Расход  %.2f %s   ·   Сервис   ›"%[tank.used,tank.unit]
			if tank.bonus>0: text="%.2f %s   ·   +%d CR   ›"%[tank.used,tank.unit,tank.bonus]
		var report := UI.button(text,_service_report.bind(view.app,service))
		report.name = "ServiceReport"
		report.add_theme_font_size_override("font_size",18)
		report.tooltip_text = "Запас, средний расход и износ за заезд"
		UI.place(report,view.overlay,Rect2(540,179,317,51))

static func _service_report(app, service) -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",10)
	if service.tank:
		var tank = service.tank
		column.custom_minimum_size.x = 760
		var units := UI.label("Расход   %.2f %s     ·     Осталось   %.2f %s"%[tank.used,tank.unit,tank.left,tank.unit],24,ACCENT)
		units.name="EnergyReport"
		column.add_child(units)
		var avg := "%.1f %s/100 км"%[tank.average,tank.unit] if tank.distance>=.1 else "—"
		column.add_child(UI.label("Средний расход   %s      ·      На пополнение   %s"%[avg,UI.money(maxi(0,ceili(tank.used*tank.rate-tank.credit_offset-.000001)))],19))
		if tank.bonus>0:
			column.add_child(UI.label("Экономичный финиш   +%d CR    ·    Включено в награду"%tank.bonus,19,ACCENT))
	column.add_child(UI.label(("Мотор" if service.electric else "Антифриз")+" до %.0f °C     ·     Потери тяги до %.1f %%" % [service.peak_heat,service.peak_penalty*100],19,UI.SECONDARY))
	if service.knocks>0:
		column.add_child(UI.label("Сильные удары   %d   ·   Проверь амортизаторы и охлаждение"%service.knocks,17,Color("9d4c02")))
	var head := UI.row(column,8)
	var name_label := UI.label("Деталь",17,ACCENT)
	name_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	head.add_child(UI.label("Расход",17,ACCENT))
	var remaining_label := UI.label("Осталось",17,ACCENT)
	remaining_label.custom_minimum_size.x = 100
	remaining_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(remaining_label)
	var end := Control.new()
	end.custom_minimum_size.x=11
	head.add_child(end)
	var list := ScrollContainer.new()
	list.custom_minimum_size = Vector2(560,292)
	column.add_child(list)
	var inset := MarginContainer.new()
	inset.add_theme_constant_override("margin_right",14)
	inset.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	list.add_child(inset)
	var rows := UI.column(inset,10)
	var keys: Array = service.items.keys()
	keys.sort_custom(func(a,b): return service.delta(a)>service.delta(b))
	for key in keys:
		if service.delta(key)<=0 and service.loss[key]<.7: continue
		var row := UI.row(rows,8)
		var title := UI.label(service.items[key][0],18)
		title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		row.add_child(title)
		var used: float = service.delta(key)*100
		row.add_child(UI.label("—" if used==0 else "< 0,01 %" if used<.005 else "−%.2f %%"%used,18,UI.SECONDARY))
		var remaining := UI.label("%.1f %%"%(100-100*service.loss[key]),18,Color("9d4c02") if service.loss[key]>.7 else UI.TEXT)
		remaining.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		remaining.custom_minimum_size.x = 100
		row.add_child(remaining)
	column.add_child(UI.label("Заменить детали можно в разделе «Тюнинг → Сервис».",18))
	app.dialog("Состояние после заезда",column)

static func _metrics(parent: Control,values: Array) -> void:
	var surface := Panel.new()
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := UI.box(Color("ffffff"),UI.LINE,4)
	surface.add_theme_stylebox_override("panel",style)
	UI.place(surface,parent,Rect2(1148,66,700,140))
	var width := surface.size.x/values.size()
	for index in values.size():
		var left := index*width
		if index > 0:
			UI.rule(surface,Rect2(left,32,1,76))
		UI.place(UI.label(values[index][0],14,UI.SECONDARY),surface,Rect2(left+18,24,width-30,24))
		var reading := UI.label(values[index][1],32,ACCENT if index==0 else UI.TEXT)
		reading.add_theme_font_override("font",RaceInstruments.italic(620))
		UI.place(reading,surface,Rect2(left+18,62,width-24,48))

static func _actions(view, qualified_for_race := false, new_league: String = "") -> void:
	var actions := UI.row(view.overlay,16)
	UI.rule(view.overlay,Rect2(72,905,1776,1))
	actions.position = Vector2(72,938)
	actions.size.x = 1776
	var items := [["Ещё заезд","restart"],["В гараж","garage"],["Главная","home"]]
	var funding: Dictionary = {}
	if view.session_kind.is_empty() and not view.network_session:
		funding = view.app.funding_return_for(str(view.event.get("id","")))
	if not funding.is_empty():
		items.remove_at(1)
		items.push_front(["К машине: "+str(view.app.car(funding.car).name),"funding-car"])
	if view.session_kind == "qualifying":
		items[0][0] = "Повторить квалификацию"
		if qualified_for_race:
			items.push_front(["Подготовка к гонке","qualified-race"])
	if view.session_kind == "practice" and not view.app.practice_return.is_empty():
		items.push_front(["В мастерскую","workshop"])
	if not view.event.is_empty() and view.session_kind.is_empty() and not view.network_session:
		if not new_league.is_empty():
			items.push_front(["Открыть новую лигу","promotion"])
		else:
			items.insert(0 if funding.is_empty() else 1,["Продолжить карьеру","career"])
	var primary_item: Array = items.pop_front()
	items.append(primary_item)
	for item in items:
		var primary: bool = item == primary_item
		if primary:
			var spacer := Control.new()
			spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			actions.add_child(spacer)
		var button := UI.button(item[0],_action.bind(view,item[1],new_league),primary)
		if item[1] == "funding-car":
			button.name = "FinishFundingCar"
			button.tooltip_text = "Вернуться к машине для этапа «%s»" % str(view.app.career.event(funding.event).get("title",""))
		if item[1] == "promotion":
			button.name = "FinishOpenNewLeague"
		if item[1] == "qualified-race":
			button.name = "StartQualifiedRace"
		if primary:
			UI.slanted(button,true)
		else:
			var icons:={"home":"home","career":"career","garage":"garage","restart":"refresh","workshop":"workshop"}
			UI.row_action(button,icons.get(item[1],""),false,59)
		button.custom_minimum_size = Vector2(316 if primary else 216,59)
		actions.add_child(button)
		if primary:
			button.grab_focus()

static func _action(view,id: String,new_league: String = "") -> void:
	if id == "funding-car":
		view.app.return_to_funding_car(view,str(view.event.get("id","")))
	elif id == "promotion":
		view.app.career_tab = "leagues"
		view.app.career_detail_league = new_league
		view.leave("career")
	elif id == "qualified-race":
		view.leave("briefing")
		view.app._focus_body_button("BriefingStart")
	elif id=="restart":
		if view.network_session:
			if view.network_session.role=="host":
				view.network_session.start()
			else:
				view.app.notify("Новый заезд запускает ведущий комнаты")
			return
		var app = view.app
		var kind: String = view.session_kind
		if kind.is_empty():
			view.leave("races" if view.event.is_empty() else "briefing")
			app._focus_body_button("FreeRaceStart" if view.event.is_empty() else "BriefingStart")
		else:
			var from_workshop: bool = kind == "practice" and not app.practice_return.is_empty()
			view.leave("workshop" if from_workshop else ("races" if view.event.is_empty() else "briefing"))
			app.call_deferred("start_engineering",kind)
	else:
		if id == "career": view.app.career_tab = "season"
		view.leave(id)

static func _practice(view,rows: Array) -> void:
	var app = view.app
	var recorder = view.telemetry
	var run: Dictionary = recorder.finish(view.session_kind,view.sim.player.valid_best,view.sim.player.lap_times)
	var history: Array = Telemetry.load_history(app.practice_history_path)
	var previous: Dictionary = Telemetry.select_previous(run,history)
	history.append(run)
	Telemetry.save_history(history,app.practice_history_path)
	var qualifying: bool = view.session_kind == "qualifying"
	var grid: Array = []
	if qualifying and app.weekend and app.weekend.accept_qualification(rows):
		grid = app.weekend.state.grid.rows
	_title(view,"КВАЛИФИКАЦИЯ" if qualifying else "ИНЖЕНЕРНАЯ ПРАКТИКА","Сессия завершена")
	_metrics(view.overlay,[
		["ЛУЧШИЙ КРУГ",UI.format_time(run.bestLap)],
		["МАКС. СКОРОСТЬ","%.0f км/ч" % run.top],
		["ДЛИТЕЛЬНОСТЬ","%.1f с" % run.time],
	])
	var factory: Dictionary = Telemetry.replay_factory(view.source_car,run)
	var comparison: Dictionary = Telemetry.comparison_window(run,previous)
	var speed_lines := [{"name":"Этот заезд","color":ACCENT,"values":_points(run,"speed")}]
	if comparison.get("available",false):
		speed_lines.append({"name":"Предыдущий заезд","color":Color("485260"),"values":_points(previous,"speed")})
	var analysis_parent: Control = view.overlay
	var plot_rect := Rect2(974,296,874,498)
	if qualifying:
		_qualifying_grid(view.overlay,grid)
		plot_rect = Rect2(974,368,874,426)
		analysis_parent = Control.new()
		analysis_parent.name = "QualificationEngineeringDetails"
		analysis_parent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.place(analysis_parent,view.overlay,Rect2(0,0,1920,1080))
		var expand := _disclosure("Телеметрия","Скрыть телеметрию",analysis_parent)
		expand.name = "QualificationEngineeringToggle"
		UI.place(expand,view.overlay,Rect2(974,296,250,51))
	else:
		_chart(view.overlay,Rect2(72,296,874,498),"Скорость",speed_lines,"км/ч")
	var electric: bool = view.source_car.get("engineering",{}).get("electric",view.source_car.id == "volt")
	var heat_key := "motor" if electric else "coolant"
	var heat_lines := [{"name":"Эта настройка","color":ACCENT,"values":_points(run,heat_key)}]
	if factory.get("available",false):
		heat_lines.append({"name":"Заводская комплектация","color":Color("485260"),"values":_points(factory,heat_key)})
	var heat_title := "Температура электромотора" if electric else "Температура охлаждения"
	_chart(analysis_parent,plot_rect,heat_title,heat_lines,"°C")
	var note := "Заводской график: тепловой расчёт по записанной нагрузке."
	if not factory.get("available",false):
		note = str(factory.get("reason","Недостаточно данных для заводского сравнения"))
	UI.place(UI.label(note,21,UI.SECONDARY),analysis_parent,Rect2(70,825,1750,50))
	_actions(view,not grid.is_empty() and not view.event.is_empty())

static func _qualifying_grid(parent: Control, grid: Array) -> void:
	var panel := Panel.new()
	panel.name = "QualifyingGrid"
	panel.add_theme_stylebox_override("panel",UI.box(SURFACE,UI.LINE,10))
	UI.place(panel,parent,Rect2(72,296,874,498))
	UI.place(UI.label("Стартовая решётка",29),panel,Rect2(24,20,600,48))
	UI.place(UI.label("ЛУЧШИЙ КРУГ",15,UI.SECONDARY),panel,Rect2(660,25,170,36))
	UI.rule(panel,Rect2(24,80,826,1))
	if grid.is_empty():
		UI.place(UI.label("Не удалось сформировать решётку. Повтори квалификацию.",21,UI.SECONDARY),panel,Rect2(24,102,826,46))
		return
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(scroll,panel,Rect2(24,90,826,392))
	var list := UI.column(scroll,3)
	list.name = "QualifyingOrder"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for entry: Dictionary in grid:
		var local: bool = entry.local
		var band := PanelContainer.new()
		if local: band.name = "QualifyingPlayerRow"
		if local:
			band.add_theme_stylebox_override("panel",UI.box(Color("eceffd"),ACCENT,4))
		else:
			band.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
		list.add_child(band)
		var line := UI.row(band,12)
		line.custom_minimum_size.y = 42
		var position := UI.label("%02d" % entry.position,22,ACCENT if local else UI.SECONDARY)
		position.custom_minimum_size.x = 62
		position.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.add_child(position)
		var pilot := UI.label("Ты · "+entry.name if local else entry.name,21,ACCENT if local else UI.TEXT)
		pilot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pilot.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.add_child(pilot)
		var time := UI.label(UI.format_time(entry.best) if entry.best > 0 else "Нет зачётного круга",19,UI.TEXT if entry.best > 0 else UI.SECONDARY)
		time.custom_minimum_size.x = 184
		line.add_child(time)

static func _chart(parent: Control,rect: Rect2,title: String,lines: Array,unit: String) -> void:
	var surface := Panel.new()
	surface.add_theme_stylebox_override("panel",UI.box(SURFACE,UI.LINE,10))
	UI.place(surface,parent,rect)
	UI.place(UI.label(title,29),surface,Rect2(24,20,rect.size.x-48,48))
	UI.rule(surface,Rect2(24,80,rect.size.x-48,1))
	var chart := Chart.new()
	UI.place(chart,surface,Rect2(24,108,rect.size.x-48,rect.size.y-127))
	chart.set_series(lines,unit)

static func _points(run: Dictionary,key: String) -> Array:
	var points: Array = []
	for sample in run.get("samples",[]):
		if sample is Dictionary and sample.has(key):
			points.append(Vector2(float(sample.get("t",0)),float(sample[key])))
	return points
