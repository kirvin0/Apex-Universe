extends Control

const UI = preload("res://scripts/presentation/ui.gd")
const Wear = preload("res://scripts/engineering/part_wear.gd")
const WARN = Color("ffbf68")
const CRITICAL = Color("ff8470")
var w
var state: Wear
var active := ""
var options := {}
var label: Label
var unit: Label
var reading: Label
var condition: Label
var reason: Label
var fill: Panel
var replace: Button
var quote: Label
var hint: Label
var diagnosis: Label

func _text(content: String, size_px: int, y: int, height: int, weight := 500) -> Label:
	var item: Label = w._label(content,size_px,UI.WHITE,weight)
	UI.place(item,self,Rect2(30,y,422,height))
	return item

func build(workshop) -> void:
	w = workshop
	name = "WorkshopService"
	UI.place(self,w,Rect2(1384,277,482,661))
	UI.plate(self,Rect2(0,0,482,661),w.PANEL,w.GLASS_LINE)
	unit = _text("",16,26,28,650)
	unit.modulate = UI.ACCENT
	label = _text("",27,56,48,660)
	reading = _text("",52,115,74,670)
	condition = _text("",18,132,52,610)
	condition.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.plate(self,Rect2(30,203,422,9),w.FIELD,Color.TRANSPARENT,4)
	fill = UI.plate(self,Rect2(30,203,422,9),Color.WHITE,Color.TRANSPARENT,4)
	reason = _text("",19,229,125)
	reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reason.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	reason.add_theme_constant_override("line_spacing",5)
	diagnosis = _text("",17,351,40,610)
	diagnosis.modulate = w.BLUE
	UI.rule(self,Rect2(30,396,422,1),w.GLASS_LINE)
	hint = _text("",17,410,70)
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	hint.modulate = UI.MUTED
	quote = _text("",20,496,45,590)
	replace = w._action_button("",_confirm,true)
	replace.name = "ReplacePart"
	UI.place(replace,self,Rect2(30,566,422,65))

func _tint(loss: float) -> Color:
	return CRITICAL if loss>=.8 else WARN if loss>=.5 else w.GREEN

func populate(column: VBoxContainer) -> void:
	state = Wear.new(w.spec.id,w.setup,w.app.profile.data.get("service",{}))
	options.clear()
	var names := state.items.keys()
	var keys := names.duplicate()
	keys.sort_custom(func(a,b):
		if state.loss[a]==state.loss[b]: return names.find(a)<names.find(b)
		return state.loss[a]>state.loss[b])
	for key in keys:
		var part: Array = state.items[key]
		if w.section!="vehicle" and part[1]!=w.section: continue
		var amount: float = state.loss[key]
		var item: Button = w._action_button("",_select.bind(key))
		item.name = "Resource_"+key
		item.custom_minimum_size = Vector2(414,75)
		item.accessibility_name = "%s, осталось %.1f %%"%[part[0],100-amount*100]
		column.add_child(item)
		options[key] = item
		var title: Label = w._label(part[0],16 if str(part[0]).length()>23 else 18,UI.WHITE,550)
		UI.place(title,item,Rect2(17,9,306,39))
		var value: Label = w._label("%.1f %%"%(100-100*amount),18,_tint(amount),610)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UI.place(value,item,Rect2(308,9,92,39))
		UI.plate(item,Rect2(18,54,383,4),w.GLASS_LINE,Color.TRANSPARENT,2)
		if amount<1: UI.plate(item,Rect2(18,54,383*(1-amount),4),_tint(amount),Color.TRANSPARENT,2)
	if not options.is_empty(): _select(active if options.has(active) else options.keys()[0])

func _select(key: String) -> void:
	active = key
	for k in options: UI.segment(options[k],k==active)
	var amount: float = state.loss[key]
	var part: Array = state.items[key]
	label.text = part[0]
	label.add_theme_font_size_override("font_size",22 if label.text.length()>22 else 27)
	unit.text = "ОСТАТОК РЕСУРСА    /    "+("УРОВЕНЬ %d"%state.level(key) if state.level(key)>0 else "СТАНДАРТ")
	reading.text = "%.1f %%"%(100-amount*100)
	reading.modulate = _tint(amount)
	condition.text = "Пора менять" if amount>=.8 else "Есть износ" if amount>=.5 else "В норме"
	condition.modulate = reading.modulate
	reason.text = part[4]
	diagnosis.text = _benefit(key)
	w.pose_dirty = true
	if w.section=="gearing" and key.begins_with("gear") and key!="gearOil":
		w.working_view = true
		w.display_buttons[0].set_pressed_no_signal(true)
	fill.modulate = reading.modulate
	fill.visible = amount<1
	fill.size.x = 422*(1-amount)
	var cost := state.price(key)
	var missing: int = cost-int(w.app.profile.data.credits)
	quote.text = "Стоимость замены    "+UI.money(cost)
	hint.text = "Стенд даёт прогноз. На трассе ресурс тратится даже при выходе и рестарте."
	replace.disabled = w._locked() or amount<.001 or missing>0
	replace.text = "Заменить деталь"
	if w._locked(): replace.text = "Закрытый парк"
	elif amount<.001: replace.text = "Замена не нужна"
	elif missing>0: replace.text = "Не хватает "+UI.money(missing)
	elif key in ["oil","fluid","gearOil"]: replace.text = "Заменить"

func _benefit(key: String) -> String:
	# Compare the same loaded component before and after the proposed work.
	var bank: Dictionary = w.app.profile.data.get("service",{}).duplicate(true)
	var fresh := Wear.new(w.spec.id,w.setup,bank)
	fresh.loss[key]=0.0
	var gear := int(key.trim_prefix("gear")) if key.begins_with("gear") and key!="gearOil" else 1
	var before: Dictionary
	# The rig may already be hot. Compare the installed parts at equal load,
	# using the unmodified tuning coefficients for both calculations.
	var motor: Dictionary = w.Tuning.drivetrain(w.spec,w.setup)
	for sample in [state,fresh]:
		sample.bind(motor,w.setup.values)
		sample._refresh(motor.effects,gear,1,590)
		if sample==state:
			before=motor.effects.duplicate()
			motor.effects=sample.base.duplicate()
	var after: Dictionary = motor.effects
	if key=="sync": return "Смена передачи    %.0f → %.0f мс"%[state.shift_seconds*1000,fresh.shift_seconds*1000]
	if key in ["radiator","pump"]:
		return "Охлаждение после замены    +%.1f %%"%(100*(after.cooling/before.cooling-1))
	if key in ["gearOil","oil"]:
		var old := state.lubrication_penalty(key)
		return "Износ шестерён    ×%.2f"%old if key=="gearOil" else "Износ деталей мотора    ×%.2f"%old
	if state.items[key][1]=="brakes":
		var bias: float = w.setup.values.brakeBias*.01
		var b := lerpf(state.rear_brake,state.front_brake,bias)
		var a := lerpf(fresh.rear_brake,fresh.front_brake,bias)
		return "Горячие тормоза    %.1f → %.1f %%"%[100*b,100*a]
	if key.begins_with("tyre"): return "Потеря сцепления от износа    %.1f %%"%(state.loss[key]*36)
	if key.begins_with("damper"):
		var i := Wear.CORNERS.find(key.trim_prefix("damper"))
		return "Потеря опоры в повороте    до %.1f %%"%(11*state.damper_loss[i])
	return "Тяга после замены    +%.1f %%"%(100*(fresh.power/state.power-1))

func _confirm() -> void:
	if not is_visible_in_tree() or replace.disabled or w._locked(): return
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",18)
	content.add_child(UI.label(w.spec.name+"   /   "+label.text,23))
	content.add_child(UI.label("Ресурс    %s   →   100 %%"%reading.text,21,UI.ACCENT))
	var cost := state.price(active)
	content.add_child(UI.label("Останется  "+UI.money(w.app.profile.data.credits-cost),20,UI.MUTED))
	var buy := UI.button("Заменить за "+UI.money(cost),_pay.bind(state,active),true)
	buy.name = "ConfirmReplacement"
	buy.custom_minimum_size.y = 58
	content.add_child(buy)
	w.app.dialog("Подтвердить замену",content)

func _pay(offer: Wear, key: String) -> void:
	if not is_visible_in_tree() or not is_instance_valid(w.app.popup): return
	w.app._close_dialog()
	if w._locked() or state!=offer or key!=active or w.spec.id!=w.app.selected_car: return
	if offer.replace_part(w.app.profile,w.app.career.active_setup(w.spec.id),key):
		if is_instance_valid(w.app.wallet): w.app.wallet.text = UI.money(w.app.profile.data.credits)
		w.app.notify(label.text+"   ·   Ресурс восстановлен")
		w._reset_bench()
		w._update_forecast()
	else:
		w.app.notify("Замена не сохранена. Баланс не изменился.")
	w._render_panel()
