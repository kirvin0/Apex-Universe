extends RefCounted
## Physical keys keep the same positions across keyboard layouts and across cars.
## Each row describes a switch, or the two directions of one rotary control.
const CONTROLS := {
	"lights_switch": ["Фары", KEY_H],
	"horn_switch": ["Звуковой сигнал", KEY_K],
	"wipers_switch": ["Стеклоочистители", KEY_V],
	"lamp_switch": ["Свет в салоне", KEY_L],
	"hazard_switch": ["Аварийная сигнализация", KEY_J],
	"dim_switch": ["Подсветка приборов", KEY_B],
	"window_switch_left": ["Левое стекло", KEY_U],
	"window_switch_right": ["Правое стекло", KEY_I],
	"fan_dial": ["Вентилятор", KEY_1, KEY_2],
	"temperature_dial": ["Температура", KEY_3, KEY_4],
	"distribution_dial": ["Направление обдува", KEY_5, KEY_6],
}
const BLOCKED := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_C, KEY_R, KEY_F8, KEY_F9, KEY_F11]

static func valid(code: int) -> bool:
	if code in BLOCKED: return false
	return (code>=KEY_A and code<=KEY_Z) or (code>=KEY_0 and code<=KEY_9) or \
		(code>=KEY_F1 and code<=KEY_F12 and code!=KEY_F4) or (code>=KEY_KP_0 and code<=KEY_KP_9) or \
		code in [KEY_COMMA,KEY_PERIOD,KEY_SLASH,KEY_SEMICOLON,KEY_APOSTROPHE,KEY_BRACKETLEFT,
			KEY_BRACKETRIGHT,KEY_MINUS,KEY_EQUAL,KEY_BACKSLASH,KEY_KP_ADD,KEY_KP_SUBTRACT]

static func defaults() -> Dictionary:
	var keys := {}
	for role in CONTROLS:
		var row: Array = CONTROLS[role]
		if row.size()==2:
			keys[role]=row[1]
		else:
			keys[role+"-"]=row[1]
			keys[role+"+"]=row[2]
	return keys

static func bindings(settings: Dictionary) -> Dictionary:
	var keys := defaults()
	var stored = settings.get("cabin_keys")
	if not stored is Dictionary: return keys
	var taken := {}
	for action in keys:
		var code = stored.get(action,keys[action])
		if not (code is int or code is float) or int(code)!=code: return defaults()
		if code!=0:
			if not valid(int(code)) or taken.has(int(code)): return defaults()
			taken[int(code)] = true
		keys[action]=int(code)
	return keys

static func physical(event: InputEventKey) -> int:
	return event.physical_keycode if event.physical_keycode else event.keycode

static func dispatch(rig, settings: Dictionary, event: InputEventKey) -> bool:
	if not event.pressed or event.echo or event.alt_pressed or event.ctrl_pressed or event.meta_pressed: return false
	var code := physical(event)
	if not valid(code): return false
	var action = bindings(settings).find_key(code)
	if action==null: return false
	var step := -1 if action.ends_with("-") else (1 if action.ends_with("+") else 0)
	return rig.activate(action.left(-1) if step else action,step)

static func legend(code: int) -> String:
	return OS.get_keycode_string(code) if code else "—"

static func hint(role: String, settings: Dictionary) -> String:
	if not CONTROLS.has(role): return ""
	var keys := bindings(settings)
	var title: String = CONTROLS[role][0]
	if keys.has(role):
		return title + ("   ·   "+legend(keys[role]) if keys[role] else "")
	return title + "   ·   %s / %s   ·   Колесо мыши" % [legend(keys[role+"-"]),legend(keys[role+"+"])]
