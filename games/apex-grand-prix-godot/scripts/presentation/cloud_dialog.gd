extends RefCounted

const UI = preload("res://scripts/presentation/ui.gd")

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
	var label := UI.label(text,20,UI.MUTED)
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
	var state := UI.label(sync.status(),23,UI.ACCENT)
	box.add_child(state)
	note(box,"Карьера, гараж, тюнинг и история практики доступны на других устройствах. Управление и графика остаются на этом ПК.")
	var buttons := UI.row(box,12)
	var backup := UI.button("Оставить с этого ПК",func(): sync.resolve(true))
	var restore := UI.button("Взять с сервера",func(): sync.resolve(false),true)
	buttons.add_child(backup)
	buttons.add_child(restore)
	var help := note(box,"")
	var actions := UI.row(box,12)
	var enable := UI.button("Включить синхронизацию",func(): sync.enable(),true)
	enable.name="CloudEnable"
	var retry := UI.button("Сверить сейчас",func(): sync.retry(id))
	var copy := UI.button("Скопировать ключ восстановления",func():
		DisplayServer.clipboard_set(sync.links[id].key)
		app.notify("Секретный ключ скопирован. Храни его как пароль."))
	var generate := UI.button("Войти на другом ПК",func():social.act("pair",{"name":app.accounts.display_name()}),true)
	generate.name="PairCreate"
	for item in [enable,generate,retry,copy]:actions.add_child(item)
	var code_box := UI.column(box,10)
	code_box.add_child(HSeparator.new())
	var row:=UI.row(code_box,22)
	var code:=UI.label("",36,UI.ACCENT)
	code.name="OneTimeCode"
	code.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(code)
	var clock:=UI.label("",20)
	row.add_child(clock)
	row.add_child(UI.button("Копировать",func():
		if not social.pairing.is_empty():DisplayServer.clipboard_set(social.pairing)))
	var cancel:=UI.button("Отменить код",func():social.act("cancel_pair"))
	row.add_child(cancel)
	note(code_box,"На втором ПК открой «Профили пилотов» → «Войти по коду». Введи этот код один раз. Никому его не отправляй.")
	var error:=note(box,"")
	error.add_theme_color_override("font_color",Color("ffb486"))
	var tick := func():
		var seconds:int=social.remaining()
		clock.text="%d:%02d" % [seconds/60,seconds%60]
	var update := func():
		var on: bool = sync.links.has(id)
		var conflict: bool = sync.conflicts.has(id)
		var ready: bool = on and int(sync.links[id].revision)>0
		state.text = sync.status()
		buttons.visible = conflict
		backup.disabled = not sync.job.is_empty()
		restore.disabled = backup.disabled
		retry.visible = on and not conflict
		retry.disabled = not sync.job.is_empty()
		enable.visible = not on
		copy.visible = ready and not conflict
		code_box.visible=ready and not conflict and not social.pairing.is_empty()
		generate.visible=ready and not conflict and not code_box.visible
		generate.disabled=not sync.job.is_empty() or social.job.get("action")=="pair" or not social.pending.is_empty()
		generate.text="Получаем код…" if social.job.get("action")=="pair" else "Войти на другом ПК"
		cancel.disabled=social.job.get("action")=="cancel_pair"
		var key:String=social.pairing
		code.text=key.left(4)+"   "+key.substr(4,4)+"   "+key.right(4)
		tick.call()
		error.text=social.pair_error
		error.visible=not error.text.is_empty()
		if conflict:
			help.text = "Обе копии изменились. Выбери, какой прогресс сохранить. Перед загрузкой с сервера останется резервная копия на этом ПК."
		elif on:
			help.text = "Одноразовый код работает 3 минуты. Если потеряешь доступ к этому ПК, войти поможет заранее сохранённый ключ восстановления."
		else:
			help.text = "После первой синхронизации появится вход с другого ПК. Личный ключ даёт полный доступ к карьере."
	social.pair_error=""
	update.call()
	_listen(app,state,update)
	app.dialog("Моё облако  ·  "+app.accounts.display_name().left(20),box,Vector2(1120,690))
	var timer:=Timer.new()
	box.add_child(timer)
	timer.timeout.connect(tick)
	timer.start(1.)

static func connect_pilot(app) -> void:
	var sync = app.pilot_cloud
	var social=app.social
	var box := content()
	sync.join_error = ""
	social.pair_error=""
	note(box,"На первом ПК открой «Профили пилотов» → «Моё облако» → «Войти на другом ПК». Можно также использовать сохранённый ключ восстановления.")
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
	error.add_theme_color_override("font_color",Color("ffb486"))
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
	app.dialog("Войти в профиль",box,Vector2(1040,615))
	code.grab_focus.call_deferred()
