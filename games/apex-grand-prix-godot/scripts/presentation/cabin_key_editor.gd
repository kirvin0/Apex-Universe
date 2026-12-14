extends VBoxContainer

const UI = preload("res://scripts/presentation/ui.gd")
const Keys = preload("res://scripts/presentation/cabin_bindings.gd")
const INFO = "Выберите клавишу для замены.   Backspace убирает привязку,   Esc отменяет ввод."
var app
var keys: Dictionary
var buttons := {}
var recording := ""
var feedback: Label

func build(owner_app) -> void:
	app = owner_app
	name = "CabinKeyEditor"
	custom_minimum_size.x = 1000
	add_theme_constant_override("separation",18)
	keys = Keys.bindings(app.settings)
	add_child(UI.label("Одинаковые клавиши во всех машинах. Крутилки можно менять и колесом мыши.",20))
	var panels := UI.row(self,48)
	var left := UI.column(panels,9)
	var right := UI.column(panels,9)
	left.size_flags_horizontal=SIZE_EXPAND_FILL
	right.size_flags_horizontal=SIZE_EXPAND_FILL
	left.add_child(UI.label("ПЕРЕКЛЮЧАТЕЛИ",16,UI.GOLD))
	right.add_child(UI.label("РЕГУЛЯТОРЫ     /     МЕНЬШЕ    И    БОЛЬШЕ",16,UI.GOLD))
	for role in Keys.CONTROLS:
		var dial: bool = Keys.CONTROLS[role].size()==3
		var row := UI.row(right if dial else left,8)
		var title := UI.label(Keys.CONTROLS[role][0],20)
		title.size_flags_horizontal=SIZE_EXPAND_FILL
		row.add_child(title)
		if dial:
			_make_key(row,role+"-")
			_make_key(row,role+"+")
		else:
			_make_key(row,role)
	right.add_child(HSeparator.new())
	right.add_child(UI.label("Обдув     Ноги  /  Лицо  /  Стекло",18))
	right.add_child(UI.label("Дворники     Выкл.  /  Обычно  /  Быстро",18))
	var reset := UI.button("Вернуть стандартные клавиши",_reset)
	reset.custom_minimum_size=Vector2(0,46)
	right.add_child(reset)
	feedback=UI.label(INFO,18)
	add_child(feedback)
	_refresh()

func _make_key(row: HBoxContainer,action: String) -> void:
	var button := UI.button("",_begin.bind(action))
	button.custom_minimum_size=Vector2(106,45)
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
	feedback.add_theme_color_override("font_color",UI.GOLD if recording else Color("b0c1d2"))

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
		_refresh("Уже назначено на «%s». Освободите клавишу или выберите другую." % Keys.CONTROLS[role][0])
		return true
	keys[recording]=code
	_store()
	return true
