extends VBoxContainer

const UI = preload("res://scripts/presentation/ui.gd")
const Keys = preload("res://scripts/presentation/cabin_bindings.gd")
const DriverPanel = preload("res://scripts/driving/driver_panel.gd")
const INFO = "Выберите клавишу для замены.   Backspace убирает привязку,   Esc отменяет ввод."
var app
var keys: Dictionary
var buttons := {}
var recording := ""
var feedback: Label

var panel: DriverPanel
var guide: Label

func build(owner_app) -> void:
	app = owner_app
	name = "CabinKeyEditor"
	custom_minimum_size.x = 1050
	add_theme_constant_override("separation",14)
	keys = Keys.bindings(app.settings)
	var spec: Dictionary=app.car()
	var view=app.race_view
	if is_instance_valid(view) and is_instance_valid(view.cockpit_presentation):
		panel=view.cockpit_presentation.panel
		spec=view.sim.player.spec
	elif is_instance_valid(app.garage_cabin) and is_instance_valid(app.garage_cabin.rig):
		panel=app.garage_cabin.rig.panel
		spec=app.garage_cabin.car
	else:
		panel=DriverPanel.new(spec,app.career.active_setup(spec.id))
	var columns := UI.row(self,48)
	var left := UI.column(columns,7)
	var right := UI.column(columns,7)
	left.custom_minimum_size.x=574
	left.add_theme_constant_override("separation",10)
	right.size_flags_horizontal=SIZE_EXPAND_FILL
	left.add_child(UI.label("НА ТРАССЕ     /     "+spec.name.to_upper(),18,UI.PRIMARY))
	right.add_child(UI.label("ОБОРУДОВАНИЕ",18,UI.SECONDARY))
	for role in DriverPanel.DIALS+DriverPanel.BUTTONS:
		var row:=UI.row(left,8)
		var title:=UI.label(panel.caption(role),19)
		title.size_flags_horizontal=SIZE_EXPAND_FILL
		row.add_child(title)
		var value:=UI.label(panel.reading(role) if role!=DriverPanel.RESET else "",17,UI.SECONDARY)
		value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		if role in DriverPanel.DIALS:
			_make_key(row,role+"-")
			_make_key(row,role+"+")
		else:
			_make_key(row,role)
	for role in Keys.CONTROLS.keys()+Keys.RADIO.keys():
		if role in DriverPanel.DIALS or role in DriverPanel.BUTTONS: continue
		var row := UI.row(right,8)
		var title := UI.label(Keys.caption(role),19)
		title.size_flags_horizontal=SIZE_EXPAND_FILL
		row.add_child(title)
		_make_key(row,role)
	var glance:=UI.row(left,8)
	var look:=UI.label("Удерживать для обзора панели",18)
	look.size_flags_horizontal=SIZE_EXPAND_FILL
	glance.add_child(look)
	_make_key(glance,Keys.LOOK)
	var reset := UI.button("Вернуть стандартные клавиши",_reset)
	reset.custom_minimum_size=Vector2(0,44)
	left.add_child(reset)
	add_child(HSeparator.new())
	guide=UI.label("",18)
	add_child(guide)
	_describe(DriverPanel.SPECIAL)
	feedback=UI.label(INFO,17)
	add_child(feedback)
	_refresh()

func _describe(role: String) -> void:
	if not is_instance_valid(guide): return
	if role in Keys.RADIO:
		guide.text="Радио работает во всех камерах. Громкость можно изменить в разделе «Звук»."
	elif panel.locked:
		guide.text="В сетевом заезде регулировки машины зафиксированы."
	elif role==Keys.LOOK:
		guide.text="В заезде с камеры пилота удерживайте клавишу, чтобы посмотреть на руль и консоль."
	elif role in DriverPanel.DIALS or role in DriverPanel.BUTTONS:
		guide.text=panel.caption(role)+"   ·   "+panel.help(role)
	else:
		guide.text="Клавиши общие для всех машин. Крутилки в салоне можно вращать колесом мыши."

func _make_key(row: HBoxContainer,action: String) -> void:
	var button := UI.button("",_begin.bind(action))
	var role:=action.trim_suffix("+").trim_suffix("-")
	button.custom_minimum_size=Vector2(90,44)
	button.mouse_entered.connect(_describe.bind(role))
	button.focus_entered.connect(_describe.bind(role))
	button.add_theme_font_size_override("font_size",18)
	row.add_child(button)
	buttons[action]=button

func _begin(action: String) -> void:
	recording=action
	_refresh("Нажмите свободную клавишу.   Backspace убирает привязку,   Esc отменяет ввод.")

func _refresh(message: String=INFO) -> void:
	for action in buttons:
		var suffix := "−   " if action.ends_with("-") else ("+   " if action.ends_with("+") else "")
		buttons[action].text="…" if recording==action else suffix+Keys.legend(keys[action])
	feedback.text=message
	feedback.add_theme_color_override("font_color",UI.PRIMARY if recording else Color("485260"))

func _reset() -> void:
	keys=Keys.defaults()
	_store()

func _store() -> void:
	recording=""
	app.settings.cabin_keys=keys.duplicate()
	app._flush_settings()
	_refresh()

func accept(event: InputEventKey) -> bool:
	if not recording or not is_visible_in_tree(): return false
	if not event.pressed or event.echo: return true
	var code := Keys.physical(event)
	if code==KEY_ESCAPE:
		recording=""
		_refresh()
		return true
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed or event.shift_pressed:
		_refresh("Нажмите одну клавишу без модификаторов.")
		return true
	if code==KEY_BACKSPACE or code==KEY_DELETE:
		code=0
	elif not Keys.valid(code):
		_refresh("Эта клавиша зарезервирована. Выберите другую.")
		return true
	var other = keys.find_key(code)
	if code and other!=null and other!=recording:
		var role: String=other.trim_suffix("+").trim_suffix("-")
		_refresh("Уже назначено на «%s». Освободите клавишу или выберите другую." % (panel.caption(role) if role in DriverPanel.DIALS else "Обзор панели" if role==Keys.LOOK else Keys.caption(role)))
		return true
	keys[recording]=code
	_store()
	return true
