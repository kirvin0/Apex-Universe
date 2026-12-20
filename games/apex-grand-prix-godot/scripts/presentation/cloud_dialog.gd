extends RefCounted

const UI = preload("res://scripts/presentation/ui.gd")
const Login = preload("res://scripts/presentation/pilot_login.gd")

static func watch(app, control: Control, action: Callable) -> void:
	var sync = app.pilot_cloud
	sync.changed.connect(action)
	control.tree_exiting.connect(func():
		if is_instance_valid(sync) and sync.changed.is_connected(action): sync.changed.disconnect(action),CONNECT_ONE_SHOT)

static func _listen(app, control:Control, action:Callable):
	watch(app,control,action)
	var social=app.social
	social.changed.connect(action)
	control.tree_exiting.connect(func():
		if is_instance_valid(social) and social.changed.is_connected(action):social.changed.disconnect(action),CONNECT_ONE_SHOT)

static func note(box, text: String) -> Label:
	var label := UI.label(text,20,UI.SECONDARY)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 810
	box.add_child(label)
	return label

static func content() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 850
	box.add_theme_constant_override("separation",17)
	return box

static func open(app) -> void:
	var sync = app.pilot_cloud
	var social = app.social
	var id: String = app.accounts.state.active
	var box := content()
	var state := UI.label(sync.status(),23,UI.PRIMARY)
	box.add_child(state)
	note(box,"Карьера, гараж, тюнинг и история практики доступны на других устройствах. Управление и графика остаются на этом ПК.")
	var buttons := UI.row(box,12)
	var backup := UI.button("Оставить с этого ПК",func(): sync.resolve(true))
	var restore := UI.button("Взять с сервера",func(): sync.resolve(false),true)
	buttons.add_child(backup)
	buttons.add_child(restore)
	var account := UI.column(box, 12)
	account.add_child(HSeparator.new())
	var header := UI.row(account, 14)
	var label := UI.label("Вход на другом ПК", 25)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(label)
	var help := note(account, "")
	var details := {"loaded":false, "fetching":false, "login":"", "owner":false}
	var manage := UI.button("Настроить вход", func():
		var action := "setup" if str(details.login).is_empty() else "change"
		Login.new().build(app, action, details.login, details.owner, open.bind(app)), true)
	manage.name = "ManageLogin"
	manage.custom_minimum_size = Vector2(260, 56)
	header.add_child(manage)
	var relog := UI.button("Войти в профиль", connect_pilot.bind(app), true)
	relog.name = "ReconnectPilot"
	header.add_child(relog)
	var actions := UI.row(box,12)
	var enable := UI.button("Включить синхронизацию",func(): sync.enable(),true)
	enable.name="CloudEnable"
	var retry := UI.button("Сверить сейчас",func(): sync.retry(id))
	var copy := UI.button("Скопировать ключ восстановления",func():
		DisplayServer.clipboard_set(sync.links[id].key)
		app.notify("Секретный ключ скопирован. Храни его как пароль."))
	var generate := UI.button("Разовый код",func():social.act("pair",{"name":app.accounts.display_name()}))
	generate.name="PairCreate"
	var refresh_info := func():
		if details.fetching or not is_instance_valid(account) or not account.is_visible_in_tree() or sync.expired.has(id): return
		details.fetching = true
		manage.disabled = true
		help.text = "Проверяем способ входа…"
		sync.account("info", {}, func(result: Dictionary, problem: String):
			details.fetching = false
			manage.disabled = not problem.is_empty()
			if not problem.is_empty():
				help.text = problem
				return
			details.loaded = true
			details.login = result.login
			details.owner = result.get("owner",false)
			if str(details.login).is_empty():
				manage.text = "Настроить вход"
				help.text = "Задай логин и пароль. Потом сможешь войти с любого компьютера, даже когда этот ПК выключен."
			else:
				label.text = "Логин  ·  " + details.login
				label.tooltip_text = details.login
				manage.text = "Сменить пароль"
				help.text = "На другом ПК выбери «Профили пилотов» → «Войти в профиль». Введи этот логин и пароль один раз."
			copy.visible = details.owner and not sync.conflicts.has(id) and not sync.expired.has(id))
	retry.pressed.connect(refresh_info)
	for item in [enable,generate,retry,copy]:
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(item)
	var warning := note(box,"")
	var code_box := UI.column(box,10)
	code_box.add_child(HSeparator.new())
	var row:=UI.row(code_box,22)
	var code:=UI.label("",36,UI.PRIMARY)
	code.name="OneTimeCode"
	code.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(code)
	var clock:=UI.label("",20)
	row.add_child(clock)
	row.add_child(UI.button("Копировать",func():
		if not social.pairing.is_empty():DisplayServer.clipboard_set(social.pairing)))
	var cancel:=UI.button("Отменить код",func():social.act("cancel_pair"))
	row.add_child(cancel)
	note(code_box,"Код действует 3 минуты. На втором ПК выбери «Войти в профиль» → «Войти по коду или ключу». Никому не отправляй код.")
	var error:=note(box,"")
	error.add_theme_color_override("font_color",Color("9d4c02"))
	var tick := func():
		var seconds:int=social.remaining()
		clock.text="%d:%02d" % [seconds/60,seconds%60]
	var update := func():
		var on: bool = sync.links.has(id)
		var conflict: bool = sync.conflicts.has(id)
		var expired: bool = sync.expired.has(id)
		var ready: bool = on and int(sync.links[id].revision)>0 and not expired
		state.text = sync.status()
		buttons.visible = conflict
		backup.disabled = not sync.job.is_empty()
		restore.disabled = backup.disabled
		retry.visible = on and not conflict and not expired
		retry.disabled = not sync.job.is_empty()
		enable.visible = not on
		account.visible = (ready and not conflict) or expired
		manage.visible = not expired
		relog.visible = expired
		copy.visible = ready and not conflict and details.owner
		if expired:
			help.text = "Войди с новым паролем, чтобы продолжить синхронизацию этого пилота."
		elif ready and not conflict and not details.loaded and not details.fetching:
			manage.disabled = true
			refresh_info.call_deferred()
		code_box.visible=ready and not conflict and not social.pairing.is_empty()
		generate.visible=ready and not conflict and not code_box.visible
		generate.disabled=not sync.job.is_empty() or social.job.get("action")=="pair" or not social.pending.is_empty()
		generate.text="Получаем код…" if social.job.get("action")=="pair" else "Разовый код"
		cancel.disabled=social.job.get("action")=="cancel_pair"
		var key:String=social.pairing
		code.text=key.left(4)+"   "+key.substr(4,4)+"   "+key.right(4)
		tick.call()
		error.text=social.pair_error
		error.visible=not error.text.is_empty()
		warning.visible = conflict or (not ready and not expired)
		if conflict:
			warning.text = "Обе копии изменились. Выбери, какой прогресс сохранить. Перед загрузкой с сервера останется резервная копия на этом ПК."
		elif not ready:
			warning.text = "После первой синхронизации здесь можно будет задать логин и пароль для входа с любого ПК."
	social.pair_error=""
	update.call()
	_listen(app,state,update)
	var frame: VBoxContainer = app.dialog("Моё облако  ·  "+app.accounts.display_name().left(20),box,Vector2(1120,500))
	var resize := func():
		var panel := frame.get_parent() as PanelContainer
		if not panel: return
		panel.size.y = 686 if code_box.visible else (508 if account.visible else 440)
		panel.position.y = floorf((1080.0-panel.size.y)*0.5)
	code_box.visibility_changed.connect(resize)
	account.visibility_changed.connect(resize)
	resize.call()
	var timer:=Timer.new()
	box.add_child(timer)
	timer.timeout.connect(tick)
	timer.start(1.)

static func connect_pilot(app) -> void:
	app.pilot_cloud.join_error = ""
	Login.new().build(app, "login", "", false, _connect_code.bind(app))

static func _connect_code(app) -> void:
	var sync = app.pilot_cloud
	var social=app.social
	var box := content()
	sync.join_error = ""
	social.pair_error=""
	note(box,"На первом ПК открой «Профили пилотов» → «Моё облако» → «Разовый код». Если у тебя есть ключ восстановления, вставь его вместо кода.")
	var code := LineEdit.new()
	code.name="PilotLoginCode"
	code.secret = true
	code.max_length=96
	code.placeholder_text = "Одноразовый код или ключ восстановления"
	code.context_menu_enabled=true
	var pilot := LineEdit.new()
	pilot.name="PilotLoginAlias"
	pilot.max_length = 28
	pilot.placeholder_text = "Имя на этом ПК (необязательно)"
	for field in [code,pilot]:
		field.custom_minimum_size.y = 58
		box.add_child(field)
	note(box,"Профиль добавится отдельно. Остальные пилоты и их прогресс сохранятся.")
	var error := note(box,"")
	error.add_theme_color_override("font_color",Color("9d4c02"))
	var submit:=func():
		var value:=code.text.strip_edges().replace("-","").replace(" ","")
		var alias:=pilot.text.strip_edges()
		sync.join_error=""
		if value.length()==12:
			social.act("redeem",{"code":value.to_upper(),"alias":alias})
		elif sync.valid_key(value.to_lower()):
			sync.join(value.to_lower(),sync.free_alias(alias))
		else:
			sync.join_error="Нужен код из 12 символов или полный ключ из 64 символов."
			sync.changed.emit()
	var apply := UI.button("Войти и загрузить прогресс",submit,true)
	apply.name="PilotSignIn"
	box.add_child(apply)
	box.add_child(UI.button("Войти по логину и паролю",connect_pilot.bind(app)))
	var update := func():
		error.text = sync.join_error
		error.visible=not error.text.is_empty()
		var busy:bool=not sync.job.is_empty() or social.signing_in() or not social.pending.is_empty()
		apply.disabled = busy or code.text.strip_edges().is_empty()
		apply.text = "Загружаем…" if busy else "Войти и загрузить прогресс"
	code.text_changed.connect(func(_t):update.call())
	for field in [pilot,code]:field.text_submitted.connect(func(_v):
		if not apply.disabled:submit.call())
	update.call()
	_listen(app,error,update)
	app.dialog("Код или ключ восстановления",box,Vector2(1040,644))
	code.grab_focus.call_deferred()
