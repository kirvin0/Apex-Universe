extends RefCounted

const UI = preload("res://scripts/presentation/ui.gd")

static func watch(app, control: Control, action: Callable) -> void:
	var sync = app.pilot_cloud
	sync.changed.connect(action)
	control.tree_exiting.connect(func():
		if is_instance_valid(sync) and sync.changed.is_connected(action): sync.changed.disconnect(action),CONNECT_ONE_SHOT)

static func note(box, text: String) -> Label:
	var label := UI.label(text,21,UI.MUTED)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 810
	box.add_child(label)
	return label

static func content() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 850
	box.add_theme_constant_override("separation",20)
	return box

static func open(app) -> void:
	var sync = app.pilot_cloud
	var id: String = app.accounts.state.active
	var box := content()
	var state := UI.label(sync.status(),23,UI.ACCENT)
	box.add_child(state)
	note(box,"Карьера, гараж, настройки машин и история практики сохраняются на сервере. Графика и управление остаются на этом ПК. Без интернета можно продолжить игру.")
	var buttons := UI.row(box,12)
	var backup := UI.button("Оставить с этого ПК",func(): sync.resolve(true))
	var restore := UI.button("Взять с сервера",func(): sync.resolve(false),true)
	buttons.add_child(backup)
	buttons.add_child(restore)
	var help := note(box,"")
	var actions := UI.row(box,12)
	var enable := UI.button("Включить синхронизацию",func(): sync.enable(),true)
	var retry := UI.button("Сверить сейчас",func(): sync.retry(id))
	var copy := UI.button("Скопировать код доступа",func():
		DisplayServer.clipboard_set(sync.links[id].key)
		app.notify("Код скопирован. Храни его как пароль."))
	actions.add_child(enable)
	actions.add_child(retry)
	actions.add_child(copy)
	var update := func():
		var on: bool = sync.links.has(id)
		var conflict: bool = sync.conflicts.has(id)
		state.text = sync.status()
		buttons.visible = conflict
		backup.disabled = not sync.job.is_empty()
		restore.disabled = backup.disabled
		retry.visible = on and not conflict
		retry.disabled = not sync.job.is_empty()
		enable.visible = not on
		copy.visible = on
		copy.disabled = not on or int(sync.links[id].revision)==0
		if conflict:
			help.text = "Обе копии изменились. Выбери, какой прогресс сохранить. Перед загрузкой с сервера игра оставит резервную копию на этом ПК."
		elif on:
			help.text = "Сохрани код в надёжном месте. На втором компьютере открой «Профили пилотов» → «Подключить пилота». Код даёт полный доступ к этой карьере."
		else:
			help.text = "Подключится только этот пилот. После первой синхронизации сохрани личный код доступа для входа с другого ПК."
	update.call()
	watch(app,state,update)
	app.dialog("Облако  ·  "+app.accounts.display_name(),box,Vector2(1030,550))

static func connect_pilot(app) -> void:
	var sync = app.pilot_cloud
	var box := content()
	sync.join_error = ""
	note(box,"На первом компьютере открой «Профили пилотов» → «Облако» и скопируй код доступа. Здесь появится отдельный пилот. Текущий прогресс сохранится.")
	var pilot := LineEdit.new()
	pilot.max_length = 28
	pilot.placeholder_text = "Имя пилота на этом ПК"
	var code := LineEdit.new()
	code.secret = true
	code.placeholder_text = "Вставь личный код доступа"
	for field in [pilot,code]:
		field.custom_minimum_size.y = 58
		box.add_child(field)
	var error := note(box,"")
	var apply := UI.button("Загрузить пилота",func(): sync.join(code.text.strip_edges(),pilot.text.strip_edges()),true)
	box.add_child(apply)
	var update := func():
		error.text = sync.join_error
		apply.disabled = not sync.job.is_empty()
		apply.text = "Загружаем…" if sync.job.get("mode")=="join" else "Загрузить пилота"
	update.call()
	watch(app,error,update)
	app.dialog("Подключить пилота",box,Vector2(1030,592))
