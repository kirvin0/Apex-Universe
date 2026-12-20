extends RefCounted

const UI = preload("res://scripts/presentation/ui.gd")
const Tuning = preload("res://scripts/domain/native_tuning.gd")
const Telemetry = preload("res://scripts/engineering/native_telemetry.gd")
const GOOD := Color("07684d")
const WARN := Color("944104")
const GOALS := [
	["track","Под трассу","Настройка с учётом выбранной трассы."],
	["acceleration","Быстрый старт","Короткая главная пара помогает разгоняться. На длинной прямой раньше достигнешь предельных оборотов."],
	["speed","Длинные прямые","Более длинная передача оставляет запас на прямой. Для выхода из медленных поворотов потребуется больше времени."],
	["grip","Повороты","Меняются развал и помощь при пробуксовке. Проверь сцепление в затяжных поворотах."],
	["stable","Устойчивость","Тормозной баланс смещается вперёд. Настройки задней оси помогают удержать машину на входе в поворот."],
	["drift","Дрифт","Меньше вмешательства при пробуксовке и больше блокировки под тягой. Заднюю ось будет проще сорвать в занос."],
	["balanced","Базовые значения","Возвращает регулировки к заводским значениям. Установленные детали и состав шин сохранятся."]]
const TYRES := {"sport":"Спортивные","road":"Дорожные","soft":"Мягкие слики","hard":"Жёсткие слики"}
const UNITS := {"engine":"Силовая установка","tyres":"Шины","aero":"Аэродинамика","brakes":"Тормоза","cooling":"Охлаждение","internals":"Силовой блок","induction":"Впуск","transmission":"Коробка передач","clutch":"Сцепление","dampers":"Амортизаторы","brakeCooling":"Охлаждение тормозов"}

static func formatted(item: Dictionary,v: float) -> String:
	if item.key=="ecu":return String.num(v*100.,1)+" %"
	return (String.num(v,4)+" "+str(item.unit)).strip_edges()

static func differences(spec: Dictionary,base: Dictionary,next: Dictionary) -> Array:
	var result: Array=[]
	for item in spec.schema:
		var old:=float(base.values.get(item.key,item.value))
		var value:=float(next.values.get(item.key,item.value))
		if not is_equal_approx(old,value):
			result.append([item.label,formatted(item,old),formatted(item,value)])
	if base.compound!=next.compound:
		result.append(["Состав шин",TYRES[base.compound],TYRES[next.compound]])
	for group in ["installed","components"]:
		for key in next.get(group,{}):
			var old:=int(base.get(group,{}).get(key,0))
			var target:=int(next[group][key])
			if old!=target:
				result.append([UNITS.get(key,key),"Ур. %d"%old,"Ур. %d"%target])
	return result

static func _comparison(parent: Node,lines: Array,from: String,to: String,height: int) -> void:
	var headings:=UI.row(parent,14)
	UI.line_of(headings,"Регулировка",18,UI.SECONDARY).size_flags_stretch_ratio=2.3
	for caption in [from,to]:
		UI.line_of(headings,caption,18,UI.SECONDARY).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	var scroll:=ScrollContainer.new()
	scroll.custom_minimum_size.y=height
	scroll.follow_focus=true
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var table:=UI.column(scroll,9)
	table.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if lines.is_empty():
		UI.explanation(table,"Значения совпадают. Менять настройки не нужно.")
	for line in lines:
		var row:=UI.row(table,14)
		UI.line_of(row,line[0],19).size_flags_stretch_ratio=2.3
		UI.line_of(row,line[1],19,UI.SECONDARY).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		UI.line_of(row,line[2],19,UI.PRIMARY,680).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		table.add_child(HSeparator.new())
	if lines.size()>height/44:scroll.focus_mode=Control.FOCUS_ALL

static func factory(w) -> void:
	w._flush_pending()
	var form:=VBoxContainer.new()
	form.add_theme_constant_override("separation",19)
	UI.explanation(form,"Все отличия от заводской комплектации. «Отмена» в мастерской возвращает предыдущее изменение.")
	_comparison(form,differences(w.spec,Tuning.factory_setup(w.spec),w.setup),"С завода","Сейчас",361)
	w.app.dialog("Изменения   /   "+str(w.spec.name),form,Vector2(1120,648))

static func choose(w) -> void:
	if w.running or w._locked():return
	w._flush_pending()
	var pane:=HBoxContainer.new()
	pane.add_theme_constant_override("separation",28)
	var categories:=UI.column(pane,6)
	categories.custom_minimum_size.x=331
	var view:=UI.sheet(pane,16,24,UI.SHEET)
	for index in GOALS.size():
		var title:String=GOALS[index][1] if index else w.app.track().name
		var b:=UI.action(categories,"Goal_"+GOALS[index][0],title,_goal.bind(w,categories,view,index),false,69)
		b.accessibility_name=title
	w.app.dialog("Подобрать настройку",pane,Vector2(1380,798))
	_goal(w,categories,view,0)
	categories.get_child(0).grab_focus()

static func _goal(w,categories:Control,view:Control,index:int) -> void:
	for child in view.get_children():
		view.remove_child(child)
		child.queue_free()
	for i in categories.get_child_count():UI.segment(categories.get_child(i),i==index,true)
	var goal:Array=GOALS[index]
	var raw:=Tuning.preset(w.spec,w.setup,goal[0],w.app.track_id)
	var result:=Tuning.validate_setup(w.spec,raw,w.app.profile.data.upgrades[w.spec.id])
	var lines:=differences(w.spec,w.setup,result.setup)
	var by_track:=2 if w.app.track_id=="port-aurora" else 3 if w.app.track_id=="sierra-alta" else 4
	var reason: Array=GOALS[by_track] if index==0 else goal
	UI.line_of(view,reason[1],30,UI.TEXT,710)
	UI.explanation(view,reason[2],19).custom_minimum_size.y=57
	_comparison(view,lines,"Сейчас","Будет",244)
	view.add_spacer(false)
	var check:Dictionary=w.app.career.inspect_entry(w.spec.id,str(w.app.active_event.get("id","")),result.setup)
	var valid:bool=result.errors.is_empty()
	UI.line_of(view,"  ·  ".join(result.errors) if not valid else ("Допуск сохранится" if check.ok else "Проверь требования к заезду")+"   /   "+check.rule.name,18,GOOD if valid and check.ok else WARN)
	var apply:=UI.action(view,"ApplyGoal","Применить к машине",func():
		if w._commit(result.setup):
			w.app._close_dialog()
			w._render_panel()
			w.app.notify("Настройки изменены. Отменить можно в мастерской."),true,58)
	apply.disabled=not valid or lines.is_empty() or w._locked()

static func render(w,book:Control) -> void:
	# The three records pages replace the entire model area and its hit target.
	var panel:=UI.plate(book,Rect2(0,181,1920,765),UI.CANVAS,Color.TRANSPARENT,0)
	panel.mouse_filter=Control.MOUSE_FILTER_STOP
	var layout:=HBoxContainer.new()
	layout.add_theme_constant_override("separation",40)
	UI.place(layout,book,Rect2(56,213,1808,724))
	var lead:=UI.column(layout,18)
	lead.custom_minimum_size.x=479
	var title:String={"inspection":"Техосмотр","saved":"Мои наборы","history":"Практика"}[w.tab]
	lead.add_child(UI.title(title,45))
	var venue:=TextureRect.new()
	preload("res://scripts/presentation/race_photo.gd").bind(venue,w.app,w.app.track_id)
	venue.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	venue.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	venue.custom_minimum_size.y=195
	lead.add_child(venue)
	UI.line_of(lead,w.app.track().name,28,UI.TEXT,695)
	var scroll:=ScrollContainer.new()
	scroll.name="WorkshopRecords"
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.follow_focus=true
	layout.add_child(scroll)
	var entries:=UI.column(scroll,16)
	entries.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	match w.tab:
		"saved":_saved(w,lead,entries)
		"history":_history(w,lead,entries)
		"inspection":_inspection(w,lead,entries)

static func _saved(w,lead,entries) -> void:
	var saved:Array=w.app.career.saved_setups(w.app.selected_car)
	UI.explanation(lead,"Сохрани настройки машины перед экспериментами. Сравнить набор с текущим можно до установки.")
	UI.action(lead,"SaveHere","Сохранить текущие настройки",w._save_dialog,true,60)
	var share:=UI.row(lead,10)
	for pair in [["ImportSetup","Импорт",w._import_dialog],["ExportSetup","Экспорт",w._export_dialog]]:
		UI.action(share,pair[0],pair[1],pair[2]).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	UI.line_of(lead,"%d из 30 наборов для машины"%saved.size(),18,UI.SECONDARY)
	if saved.is_empty():
		var card:=UI.sheet(entries,20,32,UI.SHEET)
		UI.line_of(card,"ТЕКУЩАЯ КОНФИГУРАЦИЯ",16,UI.PRIMARY,690)
		UI.line_of(card,"Первый набор для "+str(w.spec.name),32,UI.TEXT,710)
		var forecast:=Tuning.forecast(Tuning.tuned_car(w.spec,w.setup.installed),w.setup)
		var metrics:=UI.row(card,18)
		UI.stat(metrics,"Мощность","%d л.с."%roundi(forecast.powerKw/Tuning.KW_PER_METRIC_HP))
		UI.stat(metrics,"Масса","%d кг"%roundi(forecast.mass))
		UI.stat(metrics,"Макс. скорость","%d км/ч"%roundi(forecast.topKmh))
		UI.stat(metrics,"Шины",TYRES[w.setup.compound],23)
		UI.explanation(card,"Регулировки уже сохранены на машине. Именованный набор позволит вернуть их после следующей настройки.")
		_comparison(card,differences(w.spec,Tuning.factory_setup(w.spec),w.setup),"С завода","Сейчас",282)
	for index in saved.size():
		var entry:Dictionary=saved[index]
		var item:=UI.sheet(entries,17,22,UI.SHEET)
		var heading:=UI.row(item,16)
		UI.line_of(heading,entry.name,26,UI.TEXT,675)
		heading.add_child(UI.label(w.app.track(str(entry.get("trackId",""))).name,18,UI.SECONDARY))
		var lines:=differences(w.spec,w.setup,entry.setup)
		var actions:=UI.row(item,13)
		var review:=UI.action(actions,"Diff"+str(index),"Сравнить   ·   %d"%lines.size() if lines else "Уже на машине",_preview_saved.bind(w,entry,index))
		review.disabled=lines.is_empty()
		actions.add_spacer(false)
		for pair in [["Переименовать",w._rename_dialog],["Создать копию",w._duplicate_saved],["Удалить",w._delete_saved],["Применить",w._load_saved]]:
			var b:=UI.action(actions,"Edit%d_%d"%[index,actions.get_child_count()],pair[0],pair[1].bind(index),pair[0]=="Применить")
			if pair[0]=="Применить":b.disabled=lines.is_empty() or w.running

static func _preview_saved(w,entry:Dictionary,index:int) -> void:
	var form:=VBoxContainer.new()
	form.add_theme_constant_override("separation",18)
	UI.line_of(form,entry.name,27,UI.TEXT,680)
	_comparison(form,differences(w.spec,w.setup,entry.setup),"Сейчас","Из набора",333)
	UI.action(form,"AcceptSaved","Применить набор",func():
		w.app._close_dialog()
		w._load_saved(index),true)
	w.app.dialog("Сравнение с машиной",form,Vector2(1120,687))

static func _inspection(w,lead,entries) -> void:
	var report: Dictionary=w.app.career.inspect_entry(w.spec.id,str(w.app.active_event.get("id","")),w.setup)
	var passed:=0
	var form:=UI.sheet(entries,12,28,UI.SHEET)
	UI.line_of(form,"Регламент   /   "+str(report.rule.name),28,UI.TEXT,690)
	for check in report.checks:
		if check.ok:passed+=1
		form.add_child(HSeparator.new())
		var row:=UI.row(form,14)
		row.custom_minimum_size.y=41
		var mark:=UI.label("✓" if check.ok else "!",21,GOOD if check.ok else WARN)
		mark.custom_minimum_size.x=29
		row.add_child(mark)
		var heading:=UI.line_of(row,str(check.name).replace("Performance Rating","Рейтинг машины"),20,UI.TEXT,625)
		heading.size_flags_stretch_ratio=.78
		var detail:=str(check.detail)
		if check.section=="tyres":
			for id in TYRES:detail=detail.replace(id,TYRES[id])
		var line:=UI.explanation(row,detail,18,UI.SECONDARY if check.ok else WARN)
		line.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if not check.ok:
			UI.action(row,"Review%d"%form.get_child_count(),"Проверить   →",_fix.bind(w,check))
	UI.line_of(lead,"Допуск получен" if report.ok else "Нужны изменения",28,GOOD if report.ok else WARN,680)
	UI.level_bar(lead,float(passed)/maxi(1,report.checks.size()),GOOD if report.ok else WARN)
	UI.explanation(lead,"Выполнено %d из %d требований. Класс %s, рейтинг %d."%[passed,report.checks.size(),report.classId,report.rating])
	if report.ok:
		UI.action(lead,"InspectionBench","Проверить на стенде   →",w._select_tab.bind("bench"),false,56)
	else:
		UI.action(lead,"EditInspection","Перейти к настройке",w._select_tab.bind("settings"))
		UI.explanation(lead,"Проверка обновится при следующем открытии допуска. Изменения вносятся только в мастерской.",17)

static func _fix(w,check: Dictionary) -> void:
	if check.section=="saved":
		w._select_tab("saved")
	elif check.name in ["Компоненты","Установленные пакеты","Аэродинамика"]:
		w._select_tab("parts")
		w._select_section("vehicle")
	elif check.section=="overview":
		w.app._leave_workshop()
	else:
		w._select_tab("settings")
		w._select_section("chassis" if check.section=="tyres" else check.section)
		if check.section=="tyres" and is_instance_valid(w.panel_scroll):
			w.panel_scroll.set_deferred("scroll_vertical",100000)

static func _history(w,lead,entries) -> void:
	var records:=Telemetry.load_history(w.app.practice_history_path)
	var all:=records.filter(func(item):return item.car==w.app.selected_car)
	var local:=all.filter(func(item):return item.track==w.app.track_id)
	var source:Array=local if w.list_track else all
	UI.explanation(lead,"Показатели в истории зависят от выбранного узла. Для сопоставления заездов важны одинаковые условия.")
	var focus:=OptionButton.new()
	focus.custom_minimum_size.y=50
	focus.accessibility_name="Какие датчики сравнивать"
	for item in w.SECTIONS:
		focus.add_item(item[1])
		if item[0]==w.section:focus.select(focus.item_count-1)
	focus.item_selected.connect(func(i):w._select_section(w.SECTIONS[i][0]))
	lead.add_child(focus)
	UI.action(lead,"DrivePractice","Начать практику   →",w._start_session.bind("practice"),true,58)
	var tabs:=UI.row(entries,12)
	for option in [false,true]:
		var filter:=UI.action(tabs,"Here" if option else "Everywhere","Эта трасса   ·   %d"%local.size() if option else "Все трассы   ·   %d"%all.size(),_show_history.bind(w,option))
		UI.tab(filter,w.list_track==option)
		filter.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if source.is_empty():
		var empty:=UI.sheet(entries,22,32,UI.SHEET)
		UI.line_of(empty,"Пока нет заездов на этой трассе" if not all.is_empty() else "Сравни настройки на трассе",31,UI.TEXT,685)
		for hint in [["01","Запусти практику","Выбери узел слева и проедь круг без соперников."],["02","Сними показания","Заверши заезд, чтобы сохранить данные о скорости, шинах и нагреве."],["03","Сравни два заезда","Поменяй один параметр, повтори заезд в тех же условиях и открой измерения."]]:
			var step:=UI.row(empty,20)
			step.add_child(UI.label(hint[0],26,UI.PRIMARY))
			var words:=UI.column(step,6)
			words.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			UI.line_of(words,hint[1],22,UI.TEXT,650)
			UI.explanation(words,hint[2],19)
		return
	for i in range(source.size()-1,-1,-1):
		var record: Dictionary=source[i]
		var card:=UI.sheet(entries,16,24,UI.SHEET)
		var heading:=UI.row(card,18)
		UI.line_of(heading,w.app.track(str(record.track)).name,26,UI.TEXT,680)
		UI.action(heading,"Trace%d"%i,"Измерения и сравнение",w._trace_dialog.bind(record,records),i==source.size()-1)
		var metrics:=UI.row(card,16)
		UI.stat(metrics,"Лучший круг",UI.format_time(float(record.get("bestLap",0))))
		UI.stat(metrics,"Макс. скорость","%.1f км/ч"%record.get("top",0))
		UI.stat(metrics,"Длительность","%.1f с"%record.get("time",0))

static func _show_history(w,here:bool) -> void:
	w.list_track=here
	w._render_panel()
	w.book.find_child("Here" if here else "Everywhere",true,false).grab_focus()
