extends RefCounted
const UI = preload("res://scripts/presentation/ui.gd")
const Chart = preload("res://scripts/presentation/line_chart.gd")
const Telemetry = preload("res://scripts/engineering/native_telemetry.gd")

static func build(view,rows: Array) -> void:
	var app = view.app
	for child in view.overlay.get_children():
		child.queue_free()
	var background := ColorRect.new()
	background.color = Color("101416f7")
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
	var receipt: Dictionary = {"ok":true,"reward":{},"before":{},"after":{}} if spectator else load("res://scripts/domain/native_rewards.gd").new(app.profile,app.career).complete(result)
	var reward: Dictionary = receipt.get("reward",{})
	if app.weekend:
		app.weekend.cancel()
	UI.rule(view.overlay,Rect2(72,61,116,6),UI.GOLD)
	UI.place(UI.label("ФИНИШ",20,UI.GOLD),view.overlay,Rect2(72,83,600,40))
	UI.place(UI.label("Победа" if view.sim.player.position==1 else "Заезд завершён",68),view.overlay,Rect2(67,129,1320,94))
	UI.place(UI.label(view.source_track.name+" · "+view.source_car.name,25,UI.MUTED),view.overlay,Rect2(72,229,1300,42))
	UI.place(UI.label("ИТОГОВАЯ ПОЗИЦИЯ",17,UI.MUTED),view.overlay,Rect2(1460,78,380,30))
	UI.place(UI.label("P%02d" % view.sim.player.position,78,UI.GOLD),view.overlay,Rect2(1454,108,380,116))
	UI.rule(view.overlay,Rect2(72,292,1776,1))
	var table := UI.column(view.overlay,4)
	table.position = Vector2(72,336)
	_result_row(table,["Поз.","Пилот","Время","Лучший круг"],false,true)
	var classified := rows.duplicate()
	classified.sort_custom(func(a,b): return a.position < b.position)
	for row in classified:
		_result_row(table,["%02d" % row.position,row.name,UI.format_time(row.get("finish_time",row.get("race_time_ms",0))),UI.format_time(row.get("best_lap",0))],row.get("is_player",false))
	var panel := PanelContainer.new()
	UI.place(panel,view.overlay,Rect2(1208,336,640,0))
	var card := UI.box(Color("202628"),UI.LINE,3)
	card.content_margin_left = 30
	card.content_margin_right = 30
	card.content_margin_top = 22
	card.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel",card)
	var column := UI.column(panel,14)
	column.add_child(UI.label("Наблюдение за гонкой" if spectator else "Твой прогресс",33))
	var credit_label := UI.label("+0 CR",50,UI.GOLD)
	column.add_child(credit_label)
	var xp_label := UI.label("+0 XP",30)
	column.add_child(xp_label)
	var level_label := UI.label("Уровень %d" % app.career.level(app.profile.data.xp),25,UI.MUTED)
	column.add_child(level_label)
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(560,15)
	bar.max_value = 1
	bar.show_percentage = false
	column.add_child(bar)
	var feedback: Dictionary = reward.get("leagueFeedback",{})
	var rating := int(feedback.get("ratingAdded",0))
	column.add_child(UI.label("Рейтинг лиги: +%d" % rating,26,UI.GOLD if rating>0 else UI.MUTED))
	if rating==0 and not view.event.is_empty():
		var explanation := UI.label("Рейтинг растёт при улучшении лучшего результата события.",20,UI.MUTED)
		explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(explanation)
	if not receipt.get("ok",false):
		var reasons := {"already-recorded":"Награда за этот заезд уже сохранена.","save-failed":"Не удалось сохранить прогресс. Освободи место на диске и повтори сохранение.","missing-session-id":"Не удалось определить заезд.","invalid-result":"Результат заезда не прошёл проверку.","invalid-session-id":"Не удалось определить заезд.","engineering-session":"Инженерные сессии проходят без денежных наград."}
		var failure := UI.label(reasons.get(receipt.get("reason",""),"Не удалось сохранить награду"),20,UI.GOLD)
		failure.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(failure)
		if receipt.get("reason")=="save-failed":
			column.add_child(UI.button("Повторить сохранение",func():build(view,rows)))
	else:
		var tween: Tween = view.create_tween()
		var starting_xp := float(receipt.get("before",{}).get("xp",app.profile.data.xp-reward.get("xp",0)))
		tween.tween_method(func(fraction: float):
			credit_label.text = "+"+UI.money(float(reward.get("credits",0))*fraction)
			xp_label.text = "+%d XP" % roundi(float(reward.get("xp",0))*fraction)
			var xp := starting_xp+float(reward.get("xp",0))*fraction
			var progress: Dictionary = app.career.xp_progress(xp)
			level_label.text = "Уровень %d" % app.career.level(xp)
			bar.value = float(progress.get("fraction",progress.get("progress",0.0)))
		,0.0,1.0,0.1 if app.settings.reduced_motion else 1.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_actions(view)

static func _result_row(table: VBoxContainer,values: Array,player: bool,heading := false) -> void:
	var band := PanelContainer.new()
	var row_style := UI.box(Color("38352d") if player else Color("202527") if heading else Color.TRANSPARENT,Color.TRANSPARENT,0,0)
	row_style.content_margin_left = 15
	row_style.content_margin_right = 15
	row_style.content_margin_top = 3
	row_style.content_margin_bottom = 3
	band.add_theme_stylebox_override("panel",row_style)
	table.add_child(band)
	var row := UI.row(band,14)
	for index in values.size():
		var cell := UI.label(str(values[index]),18 if heading else 25,UI.MUTED if heading else UI.GOLD if player else UI.WHITE)
		cell.custom_minimum_size = Vector2([70,420,210,220][index],35)
		row.add_child(cell)
	var line := ColorRect.new()
	line.color = UI.LINE
	line.custom_minimum_size.y = 1
	table.add_child(line)

static func _actions(view) -> void:
	var actions := UI.row(view.overlay,20)
	UI.rule(view.overlay,Rect2(72,905,1776,1))
	actions.position = Vector2(72,938)
	for item in [["Ещё заезд","restart"],["В гараж","garage"],["Главная","home"]]:
		var button := UI.button(item[0],_action.bind(view,item[1]),item[1]=="restart")
		button.custom_minimum_size.x = 300
		actions.add_child(button)

static func _action(view,id: String) -> void:
	if id=="restart":
		if view.network_session:
			if view.network_session.role=="host":
				view.network_session.start()
			else:
				view.app.notify("Новый заезд запускает ведущий комнаты")
			return
		var app = view.app
		var kind: String = view.session_kind
		view.leave("races")
		if kind.is_empty():
			app.call_deferred("_start_race")
		else:
			app.call_deferred("start_engineering",kind)
	else:
		view.leave(id)

static func _practice(view,rows: Array) -> void:
	var app = view.app
	var recorder = view.telemetry
	var run: Dictionary = recorder.finish(view.session_kind,view.sim.player.valid_best,view.sim.player.lap_times)
	var history: Array = Telemetry.load_history(app.practice_history_path)
	var previous: Dictionary = Telemetry.select_previous(run,history)
	history.append(run)
	Telemetry.save_history(history,app.practice_history_path)
	if view.session_kind=="qualifying" and app.weekend:
		app.weekend.accept_qualification(rows)
	UI.rule(view.overlay,Rect2(70,46,116,6),UI.GOLD)
	UI.place(UI.label("КВАЛИФИКАЦИЯ" if view.session_kind=="qualifying" else "ИНЖЕНЕРНАЯ ПРАКТИКА",25,UI.MUTED),view.overlay,Rect2(70,65,1500,50))
	UI.place(UI.label("Сессия завершена",65),view.overlay,Rect2(65,135,1600,95))
	UI.place(UI.label("%s · %.1f с · %.0f км/ч · лучший круг %s" % [view.source_car.name,run.time,run.top,UI.format_time(run.bestLap)],26,UI.MUTED),view.overlay,Rect2(70,250,1750,55))
	var factory: Dictionary = Telemetry.replay_factory(view.source_car,run)
	var comparison: Dictionary = Telemetry.comparison_window(run,previous)
	UI.rule(view.overlay,Rect2(70,318,1780,1))
	UI.place(UI.label("Скорость",27),view.overlay,Rect2(70,329,860,40))
	UI.place(UI.label("Температура охлаждения",27),view.overlay,Rect2(990,329,860,40))
	var speed_chart := Chart.new()
	UI.place(speed_chart,view.overlay,Rect2(70,370,860,420))
	var speed_lines := [{"name":"Этот заезд","color":UI.GOLD,"values":_points(run,"speed")}]
	if comparison.get("available",false):
		speed_lines.append({"name":"Предыдущая настройка","color":Color("8aabc4"),"values":_points(previous,"speed")})
	speed_chart.set_series(speed_lines,"км/ч")
	var heat_chart := Chart.new()
	UI.place(heat_chart,view.overlay,Rect2(990,370,860,420))
	var heat_lines := [{"name":"Эта настройка","color":UI.GOLD,"values":_points(run,"coolant")}]
	if factory.get("available",false):
		heat_lines.append({"name":"Заводская комплектация","color":Color("8aabc4"),"values":_points(factory,"coolant")})
	heat_chart.set_series(heat_lines,"°C")
	var note := "Заводской график: тепловой расчёт по записанной нагрузке."
	if not factory.get("available",false):
		note = str(factory.get("reason","Недостаточно данных для заводского сравнения"))
	UI.place(UI.label(note,21,UI.MUTED),view.overlay,Rect2(70,825,1750,50))
	_actions(view)

static func _points(run: Dictionary,key: String) -> Array:
	var points: Array = []
	for sample in run.get("samples",[]):
		if sample is Dictionary and sample.has(key):
			points.append(Vector2(float(sample.get("t",0)),float(sample[key])))
	return points
