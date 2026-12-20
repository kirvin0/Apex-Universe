extends VBoxContainer
## Short-lived form. Only the server-issued device key goes into pilot-cloud.json.
const UI = preload("res://scripts/presentation/ui.gd")

var app
var mode: String
var username: LineEdit
var password: LineEdit
var current: LineEdit
var confirmation: LineEdit
var error: Label
var submit: Button
var sending := false
var caption: String
var back: Callable
var login_name: String
var recovery_available: bool

func _note(text: String, color := UI.SECONDARY) -> Label:
	var item := UI.label(text, 20, color)
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(item)
	return item

func _field(id: String, title: String, hint: String, hidden: bool) -> LineEdit:
	var row := UI.row(self, 15)
	var label := UI.label(title, 20)
	label.custom_minimum_size.x = 202
	row.add_child(label)
	var field := LineEdit.new()
	field.name = id
	field.accessibility_name = title
	field.placeholder_text = hint
	field.secret = hidden
	field.custom_minimum_size.y = 56
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD if hidden else LineEdit.KEYBOARD_TYPE_DEFAULT
	field.text_changed.connect(_edited)
	row.add_child(field)
	if hidden:
		var reveal := Button.new()
		reveal.text = "Показать"
		reveal.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		reveal.name = "Reveal" + id
		reveal.accessibility_name = "Показать · " + title
		reveal.custom_minimum_size.x = 142
		reveal.focus_mode = Control.FOCUS_CLICK
		reveal.toggle_mode = true
		reveal.toggled.connect(func(on):
			field.secret = not on
			reveal.text = "Скрыть" if on else "Показать")
		reveal.focus_exited.connect(func(): reveal.button_pressed = false)
		row.add_child(reveal)
	return field

func build(owner_app, action: String, login: String, is_owner: bool, go_back: Callable) -> void:
	app = owner_app
	mode = action
	back = go_back
	login_name = login
	recovery_available = is_owner
	custom_minimum_size.x = 850
	add_theme_constant_override("separation", 17)
	var entering := mode == "login"
	if entering:
		_note("Карьера, машины и друзья загрузятся на этот ПК. Игра запомнит вход, и в следующий раз достаточно будет выбрать пилота.")
	elif mode == "setup":
		_note("Один раз задай логин и пароль для этого пилота. С ними можно войти на любом ПК. Друзья по-прежнему увидят только игровое имя.")
	else:
		_note("Логин   ·   " + login, UI.PRIMARY)
		_note("На других ПК, где ты входил по паролю, потребуется войти заново. Исходный ключ восстановления продолжит работать.")
	if entering or mode == "setup":
		username = _field("PilotUsername", "Логин", "Твой логин" if entering else "От 3 до 32 символов, без пробелов", false)
		if not entering:
			var candidate: String = app.accounts.display_name().strip_edges().to_lower()
			if candidate != "гость" and _valid_login(candidate): username.text = candidate
		username.text_submitted.connect(func(_value): password.grab_focus())
	if mode == "change":
		current = _field("PilotCurrent", "Текущий пароль", "Действующий пароль", true)
		current.text_submitted.connect(func(_value): password.grab_focus())
	password = _field("PilotPassword", "Пароль" if entering or mode == "setup" else "Новый пароль",
		"Твой пароль" if entering else "От 15 символов, можно фразу с пробелами", true)
	if not entering:
		confirmation = _field("PilotConfirm", "Повтори пароль", "Ещё раз для проверки", true)
		password.text_submitted.connect(func(_value): confirmation.grab_focus())
		confirmation.text_submitted.connect(_enter)
	else:
		password.text_submitted.connect(_enter)
	error = _note("",Color("9d4c02"))
	error.name = "AccountError"
	caption = {"login":"Войти и загрузить прогресс", "setup":"Сохранить логин и пароль",
		"change":"Сменить пароль", "reset":"Задать новый пароль"}[mode]
	submit = UI.button(caption, _submit, true)
	submit.name = "AccountSubmit"
	submit.custom_minimum_size.y = 58
	add_child(submit)
	if entering:
		var more := UI.row(self,12)
		var alternate := UI.button("Войти по коду или ключу", go_back)
		alternate.name = "UseLoginCode"
		alternate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		more.add_child(alternate)
		more.add_child(UI.button("Забыл пароль", _recovery))
		_note("Ещё нет логина? На ПК с прогрессом открой «Моё облако» → «Настроить вход».")
	else:
		var more := UI.row(self,12)
		more.add_child(UI.button("К облаку", go_back))
		if mode == "change":
			var forgot := UI.button("Забыл пароль", _recovery)
			forgot.name = "ForgotPassword"
			more.add_child(forgot)
	if entering:
		app.pilot_cloud.changed.connect(_refresh)
		app.social.changed.connect(_refresh)
	_refresh()
	var title: String = {"login":"Войти в профиль", "setup":"Настроить вход", "change":"Сменить пароль", "reset":"Восстановить доступ"}[mode]
	var height: int = {"login":608, "setup":606, "change":678, "reset":586}[mode]
	app.dialog(title,self,Vector2(1030,height))
	var first := username if username else (current if current else password)
	first.grab_focus.call_deferred()

func _recovery() -> void:
	if sending: return
	if mode == "change" and recovery_available:
		var form = get_script().new()
		form.build(app, "reset", login_name, true, back)
		return
	error.text = "На исходном ПК открой «Моё облако» → «Сменить пароль» → «Забыл пароль». Если ПК недоступен, войди с сохранённым ключом восстановления."
	_refresh()

func _edited(_value: String) -> void:
	error.text = ""
	app.pilot_cloud.join_error = ""
	_refresh()

func _refresh() -> void:
	var busy := sending
	if mode == "login":
		var sync = app.pilot_cloud
		busy = busy or not sync.job.is_empty() or app.social.signing_in()
		if not sync.join_error.is_empty(): error.text = sync.join_error
	submit.disabled = (busy or password.text.is_empty() or (username != null and username.text.strip_edges().is_empty())
		or (confirmation != null and confirmation.text.is_empty()) or (current != null and current.text.is_empty()))
	submit.text = ("Входим…" if mode == "login" else "Сохраняем…") if busy else caption
	error.visible = not error.text.is_empty()
	for field in [username, password, current, confirmation]:
		if field: field.editable = not sending and not (mode == "login" and app.pilot_cloud.job.get("mode") == "join")

func _valid_login(value: String) -> bool:
	var pattern := RegEx.new()
	pattern.compile("^[a-zа-яё0-9][a-zа-яё0-9._-]{2,31}$")
	return pattern.search(value.strip_edges().to_lower()) != null

func _enter(_value: String) -> void:
	if not submit.disabled: _submit()

func _submit() -> void:
	if sending or submit.disabled: return
	var sync = app.pilot_cloud
	error.text = ""
	sync.join_error = ""
	if username and not _valid_login(username.text):
		error.text = sync.ACCOUNT_ERRORS.bad_login
	elif password.text.length() > 128 or (mode != "login" and password.text.length() < 15):
		error.text = sync.ACCOUNT_ERRORS.weak_password
	elif confirmation and password.text != confirmation.text:
		error.text = "Пароли не совпадают. Введи их ещё раз."
		confirmation.grab_focus()
		confirmation.select_all()
	elif current and current.text == password.text:
		error.text = "Новый пароль должен отличаться от текущего."
	if not error.text.is_empty():
		_refresh()
		return
	var data := {"password":password.text}
	if username: data.login = username.text.strip_edges()
	if mode == "setup": data.name = app.accounts.display_name()
	if current: data.current = current.text
	sending = true
	_refresh()
	sync.account(mode, data, _answer)

func _answer(reply: Dictionary, problem: String) -> void:
	sending = false
	if not problem.is_empty():
		error.text = problem
		_refresh()
		return
	password.clear()
	if current: current.clear()
	if confirmation: confirmation.clear()
	if mode == "login":
		app.pilot_cloud.join(reply.key, app.pilot_cloud.free_alias(str(reply.get("name",""))))
		_refresh()
		return
	app.social.pairing = ""
	back.call()
	app.notify("Вход настроен. На другом ПК выбери «Войти в профиль»." if mode == "setup" else "Пароль изменён.")
