extends RefCounted

const UI = preload("res://scripts/presentation/ui.gd")
const Cloud = preload("res://scripts/presentation/cloud_dialog.gd")
const TABS := ["friends","requests","invites","search"]
const HEADINGS := ["Друзья","Заявки","Приглашения","Найти пилота"]
var app
var net
var tab: String
var box: VBoxContainer
var list: VBoxContainer
var menu: VBoxContainer
var directory: HBoxContainer
var filter_row: HBoxContainer
var quick_filter: LineEdit
var only_online: Button
var guide: Label
var viewport: ScrollContainer
var last_page := ""
var search: HBoxContainer
var heading: Label
var copy: Button
var hint: Label
var feedback: Label
var input: LineEdit
var onboard: VBoxContainer
var enroll_name: LineEdit
var enable: Button
var help: Label
var buttons := []
var managing := ""
var confirm := ""
var in_lobby := false
var drive
var watching_drive:=false
var was_ready := false

static func open(owner,initial:String=""):
	var controller=new()
	controller.build(owner,initial)

func build(owner,initial:String):
	app=owner
	net=app.social
	net.switch_pilot()
	in_lobby=is_instance_valid(app.popup) and app.popup.has_meta("lobby_controller")
	if app.screen=="race" and is_instance_valid(app.get("race_view")) and app.race_view.has_method("invite_friend"):
		drive=app.race_view
	tab=initial if initial in TABS else ("invites" if net.info.get("invites",[]).size()>0 else "friends")
	if initial=="" and tab=="friends" and net.info.get("incoming",[]).size()>0:tab="requests"
	box=VBoxContainer.new()
	box.add_theme_constant_override("separation",14)
	var bar:=UI.row(box,12)
	heading=UI.label("",23)
	heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	heading.clip_text=true
	bar.add_child(heading)
	copy=UI.button("",func():
		if net.registered():
			DisplayServer.clipboard_set(_id(net.info.self.id))
			app.notify("Публичный ID скопирован"))
	copy.tooltip_text="Скопировать публичный ID для друзей"
	copy.name="FriendID"
	bar.add_child(copy)
	onboard=UI.column(box,18)
	var steps:=UI.row(onboard,20)
	var primary:=UI.sheet(steps,17,26,Color("d0daec"))
	guide=UI.line_of(primary,"",17,UI.PRIMARY,690)
	UI.line_of(primary,"Список друзей",29,UI.TEXT,740)
	help=UI.explanation(primary,"",20)
	enroll_name=LineEdit.new()
	enroll_name.name="FriendNickname"
	enroll_name.max_length=28
	enroll_name.placeholder_text="Твоё имя для поиска"
	enroll_name.accessibility_name="Имя для друзей"
	if not app.accounts.state.active.is_empty():enroll_name.text=app.accounts.display_name()
	enroll_name.custom_minimum_size.y=58
	primary.add_child(enroll_name)
	primary.add_spacer(false)
	enable=UI.action(primary,"EnableFriends","",_enable,true,56)
	enroll_name.text_submitted.connect(func(_value):
		if not enable.disabled:_enable())
	var paths:=UI.sheet(steps,14,26,UI.SHEET)
	if not in_lobby and app.screen!="race":
		UI.line_of(paths,"Есть код комнаты?",25,UI.TEXT,690)
		UI.explanation(paths,"Присоединись к заезду без добавления в друзья.")
		UI.action(paths,"PlayByCode","Войти по коду комнаты   →",app._online)
		paths.add_child(HSeparator.new())
		UI.line_of(paths,"Играл на другом ПК?",24,UI.TEXT,690)
		UI.explanation(paths,"Верни свою карьеру и список друзей.")
		UI.action(paths,"ExistingProfile","Войти в профиль",func():
			var from_pilot: bool = app.popup.has_meta("pilot_parent")
			Cloud.connect_pilot(app)
			app.popup.set_meta("friends_parent",true)
			if from_pilot:app.popup.set_meta("pilot_parent",true))
	elif drive and not drive.crew:
		UI.line_of(paths,"Вместе в долине",24,UI.TEXT,680)
		UI.explanation(paths,"Подключи профиль и найди друга по имени или ID. Когда вы станете друзьями, пригласи его прямо в эту поездку.")
	else:
		UI.line_of(paths,"В этой комнате",24,UI.TEXT,680)
		UI.explanation(paths,"Подключи профиль, чтобы пригласить знакомого пилота. Для входа в другой профиль сначала выйди из комнаты.")
	directory=UI.row(box,22)
	menu=UI.sheet(directory,9,16,Color("d4d8df"))
	menu.get_parent().size_flags_horizontal=Control.SIZE_FILL
	menu.get_parent().custom_minimum_size.x=331
	for i in TABS.size():
		var b:=UI.action(menu,"Tab_"+TABS[i],HEADINGS[i],_switch.bind(TABS[i]))
		buttons.append(b)
	menu.add_spacer(false)
	if not in_lobby and app.screen!="race":
		UI.action(menu,"FriendRoom","Комнаты и вход по коду",app._online)
	var roster:=UI.column(directory,11)
	roster.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	filter_row=UI.row(roster,10)
	quick_filter=LineEdit.new()
	quick_filter.name="FriendFilter"
	quick_filter.placeholder_text="Имя или ID в списке друзей"
	quick_filter.accessibility_name="Фильтр друзей"
	quick_filter.clear_button_enabled=true
	quick_filter.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	quick_filter.custom_minimum_size.y=52
	filter_row.add_child(quick_filter)
	only_online=UI.action(filter_row,"OnlineOnly","Только в сети",_filter)
	only_online.toggle_mode=true
	quick_filter.text_changed.connect(func(_value):_filter())
	search=UI.row(roster,10)
	input=LineEdit.new()
	input.name="FriendQuery"
	input.max_length=36
	input.placeholder_text="Точное имя пилота или MT-XXXX-XXXX"
	input.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	input.custom_minimum_size.y=54
	input.text_submitted.connect(func(_s):_search())
	search.add_child(input)
	var find:=UI.button("Найти",_search,true)
	find.name="SearchPilot"
	find.custom_minimum_size.x=168
	search.add_child(find)
	hint=UI.label("",18,UI.SECONDARY)
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	roster.add_child(hint)
	viewport=ScrollContainer.new()
	viewport.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	viewport.custom_minimum_size.y=436
	viewport.follow_focus=true
	roster.add_child(viewport)
	list=UI.column(viewport,9)
	list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	feedback=UI.label("",19,UI.PRIMARY)
	feedback.clip_text=true
	box.add_child(feedback)
	var back:=UI.button("К комнате",app._close_dialog)
	back.visible=in_lobby
	back.name="ReturnToRoom"
	box.add_child(back)
	var redraw:=Callable(self,"_render")
	net.changed.connect(redraw)
	Cloud.watch(app,box,_cloud_changed)
	box.tree_exiting.connect(func():
		if is_instance_valid(net) and net.changed.is_connected(redraw):net.changed.disconnect(redraw),CONNECT_ONE_SHOT)
	net.message=""
	_render()
	app.dialog("Друзья",box,Vector2(1450,818) if net.registered() else Vector2(1350,587))
	if net.registered():buttons[TABS.find(tab)].grab_focus()
	elif not enroll_name.visible:enable.grab_focus()
	elif enroll_name.visible:enroll_name.grab_focus()
	app.popup.set_meta("friends_screen",self)
	if in_lobby:app.popup.set_meta("friends_lobby",true)
	net.refresh()

func _cloud_changed():
	if not net.registered():_render()

func _enable():
	if not net.connected_slot():
		if not app.pilot_cloud.links.has(net.pilot):app.pilot_cloud.enable()
		else:app.pilot_cloud.retry(net.pilot)
	elif not enroll_name.text.strip_edges().is_empty():
		net.act("enroll",{"name":enroll_name.text.strip_edges()})
	else:
		enroll_name.grab_focus()
		feedback.text="Введи публичное имя пилота."
		feedback.visible=true

func _filter():
	managing=""
	confirm=""
	viewport.scroll_vertical=0
	_render()

func _clear_filter():
	quick_filter.text=""
	only_online.button_pressed=false
	_filter()
	quick_filter.grab_focus()

func _switch(to:String):
	tab=to
	managing=""
	confirm=""
	net.message=""
	_render()
	if tab=="search":input.grab_focus()
	else:buttons[TABS.find(tab)].grab_focus()

func _search():
	if input.text.strip_edges().is_empty():return
	net.act("search",{"query":input.text.strip_edges()})

static func _id(tag:String)->String:
	return "MT-"+tag.left(4)+"-"+tag.right(4)

func _empty(title:String,sub:String,cta:String="",go:String=""):
	var stack:=UI.column(list,10)
	stack.add_child(UI.label(title,25))
	var msg:=UI.label(sub,19,UI.SECONDARY)
	msg.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(msg)
	if not cta.is_empty():
		var btn:=UI.button(cta,_switch.bind(go),true)
		btn.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
		stack.add_child(btn)

func _do(action:String, person:Dictionary):
	managing=""
	confirm=""
	var args:={"target":person.id}
	if action in ["dismiss","join"]:args.invite=person.invite
	if action=="withdraw":args.invite=person.sent
	if not net.act(action,args):
		feedback.text="Подожди ответа сервера."
		feedback.visible=true

func _play(person:Dictionary):
	if not net.room().is_empty():
		_do("invite",person)
	elif drive and not drive.crew:
		drive.invite_friend(person)
	elif app.screen!="race" and (not app.online_session or app.online_session.role.is_empty()):
		app._online()
		app.popup.get_meta("lobby_controller").invite_on_create(person)
	else:
		app.notify("Приглашение доступно в открытой комнате на автоматическом сервере.")

func _btn(row:Control,text:String,action:Callable,key:String,strong:=false)->Button:
	var btn:=UI.button(text,action,strong)
	btn.name=key
	btn.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	btn.custom_minimum_size.y=46
	row.add_child(btn)
	return btn

func _group(text:String):
	var header:=UI.label(text,18,UI.SECONDARY)
	header.custom_minimum_size.y=30
	list.add_child(header)

func _person(item:Dictionary,kind:String):
	var tag:String=item.id
	var card:=PanelContainer.new()
	var bg:=UI.box(UI.SHEET,Color.TRANSPARENT,11,0)
	bg.content_margin_left=18
	bg.content_margin_right=15
	bg.content_margin_top=10
	bg.content_margin_bottom=10
	card.add_theme_stylebox_override("panel",bg)
	card.name="Row_"+kind+"_"+tag
	list.add_child(card)
	var row:=UI.row(card,13)
	var online:bool=item.get("online",false) and net.failure.is_empty()
	var circle:=UI.label(item.name.left(1).to_upper(),23,UI.PRIMARY if online else UI.TEXT)
	circle.add_theme_stylebox_override("normal",UI.box(Color("d2e8ff") if online else UI.TILE,Color.TRANSPARENT,25))
	circle.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	circle.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	circle.custom_minimum_size=Vector2(50,50)
	circle.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	row.add_child(circle)
	var text:=UI.column(row,3)
	text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var nameplate:=UI.label(item.name,22)
	nameplate.clip_text=true
	nameplate.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	nameplate.tooltip_text=item.name
	text.add_child(nameplate)
	var detail:=_id(tag)
	if kind=="friends":
		detail=("Нет данных" if not net.failure.is_empty() else ("В сети" if online else "Не в сети"))+"    ·    "+detail
	if kind=="invites":detail=net.venue(item)+"    ·    "+detail
	var status:=UI.label(detail,17,UI.PRIMARY if online else UI.SECONDARY)
	status.clip_text=true
	status.tooltip_text=detail
	text.add_child(status)
	if kind=="friends":
		if managing==tag:
			if confirm=="":
				for option in ["remove","block"]:
					_btn(row,"Удалить" if option=="remove" else "Заблокировать",_confirm.bind(option),option)
			else:
				_btn(row,"Удалить из друзей?" if confirm=="remove" else "Заблокировать?",_do.bind(confirm,item),"Confirm",true)
			_btn(row,"Назад",_manage.bind(""),"Back")
		else:
			if item.has("sent"):
				_btn(row,"Отозвать приглашение",_do.bind("withdraw",item),"Withdraw")
			else:
				var direct:bool=not net.room().is_empty() or (drive and not drive.crew)
				var invite:=_btn(row,"Пригласить" if direct else "Создать заезд",_play.bind(item),"Invite",online and direct)
				invite.disabled=not direct and (app.screen=="race" or (app.online_session and not app.online_session.role.is_empty()))
				invite.tooltip_text="Приглашение действует три минуты" if direct else "Выбрать карту и создать комнату для друга"
				if drive:
					invite.disabled=invite.disabled or _sending() or _full()
					if not drive.opening.is_empty() and drive.opening.target==item.id:invite.text="Подключаем…"
			var manage:=_btn(row,"•••",_manage.bind(tag),"Manage")
			manage.tooltip_text="Управление дружбой"
			manage.accessibility_name="Управление дружбой с "+str(item.name)
	elif kind=="invites":
		var join:=_btn(row,"Войти",_do.bind("join",item),"Join",true)
		join.disabled=app.screen=="race" or (app.online_session and not app.online_session.role.is_empty())
		if join.disabled:join.tooltip_text="Сначала выйди из текущей комнаты"
		_btn(row,"Отклонить",_do.bind("dismiss",item),"Dismiss")
	elif kind=="incoming":
		_btn(row,"Принять",_do.bind("accept",item),"Accept",true)
		_btn(row,"Отклонить",_do.bind("decline",item),"Decline")
		_btn(row,"Блокировать",_do.bind("block",item),"Block")
	elif kind=="outgoing":_btn(row,"Отменить",_do.bind("cancel",item),"Cancel")
	elif kind=="blocked":_btn(row,"Разблокировать",_do.bind("unblock",item),"Unblock")
	elif kind=="search":
		if net._contains(net.info,"friends","id",tag):row.add_child(UI.label("Уже в друзьях",18,UI.SECONDARY))
		elif net._contains(net.info,"outgoing","id",tag):row.add_child(UI.label("Заявка отправлена",18,UI.SECONDARY))
		elif net._contains(net.info,"incoming","id",tag):_btn(row,"Принять заявку",_do.bind("accept",item),"Accept",true)
		else:_btn(row,"Добавить в друзья",_do.bind("request",item),"Request",true)

func _confirm(action:String):
	confirm=action
	_render()

func _manage(tag:String):
	managing=tag
	confirm=""
	_render()

func _sending()->bool:
	return not drive.opening.is_empty() or not net.planned.is_empty() or net.job.get("action")=="invite" or net.pending.get("action")=="invite"

func _full()->bool:
	return drive.crew and drive.crew.net.pilots.size()>=drive.crew.net.LIMIT

func _render():
	if not is_instance_valid(box) or box.is_queued_for_deletion():return
	if drive and drive.crew and not watching_drive:
		watching_drive=true
		var channel=drive.crew.session
		var update:=func(_value):_render()
		channel.roster_changed.connect(update)
		channel.status_changed.connect(update)
		box.tree_exiting.connect(func():
			channel.roster_changed.disconnect(update)
			channel.status_changed.disconnect(update),CONNECT_ONE_SHOT)
	var ready:bool=net.registered()
	var data:Dictionary=net.info
	var slot:bool=net.connected_slot()
	var has_key:bool=app.pilot_cloud.links.has(net.pilot)
	var same_page:=last_page==tab
	last_page=tab
	var scroll_pos:=viewport.scroll_vertical if same_page else 0
	var old_focus:Control=box.get_viewport().gui_get_focus_owner() if box.is_inside_tree() else null
	var locator:NodePath=list.get_path_to(old_focus) if old_focus and list.is_ancestor_of(old_focus) else NodePath("")
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	feedback.text=net.failure if not net.failure.is_empty() else net.message
	feedback.add_theme_color_override("font_color",Color("9d4c02") if not net.failure.is_empty() else UI.PRIMARY)
	feedback.visible=not feedback.text.is_empty()
	directory.visible=ready
	filter_row.visible=ready and tab=="friends" and not data.get("friends",[]).is_empty()
	copy.visible=ready
	onboard.visible=not ready
	list.get_parent().visible=ready
	search.visible=ready and tab=="search"
	hint.visible=ready
	if not ready:
		heading.text="Как будем играть?"
		guide.text="2   /   Публичное имя" if slot else "1   /   Подключение профиля"
		enroll_name.visible=slot
		if slot:
			help.text="Другие игроки смогут найти тебя по точному имени или публичному ID. Статус в сети увидят только друзья."
			enable.text="Подключить друзей"
		else:
			help.text="Включи облако и выбери игровое имя. После этого сможешь звать друзей в заезд без обмена кодами."
			enable.text="Сверить профиль" if has_key else "Включить облако"
			if has_key:help.text+="\n"+app.pilot_cloud.status()
		if slot and box.is_inside_tree() and old_focus==enable and enroll_name.text.is_empty():enroll_name.grab_focus.call_deferred()
		enable.disabled=not app.pilot_cloud.job.is_empty() or net.job.get("action")=="enroll"
		return
	if not was_ready:
		was_ready=true
		if box.is_inside_tree():
			var panel:=box.get_parent().get_parent().get_parent() as PanelContainer
			if panel:
				panel.size=Vector2(1450,818)
				panel.position=(Vector2(1920,1080)-panel.size)*.5
			buttons[TABS.find(tab)].grab_focus.call_deferred()
		if not drive:
			if data.invites.size()>0:tab="invites"
			elif data.incoming.size()>0:tab="requests"
	heading.text="%s     ·     В сети %d из %d" % [data.self.name,net.online(),data.friends.size()]
	copy.text="Скопировать ID    "+_id(data.self.id)
	var counts:=[data.friends.size(),data.incoming.size()+data.outgoing.size(),data.invites.size(),0]
	for i in TABS.size():
		buttons[i].text=HEADINGS[i]+("  ·  %d" % counts[i] if counts[i] else "")
		UI.segment(buttons[i],tab==TABS[i],true)
	hint.text="Передавай друзьям только публичный ID. Личный код входа оставь у себя."
	if tab=="friends":
		if drive and not drive.opening.is_empty():hint.text="Подключаем поездку к сети… Закрой окно, чтобы отменить."
		elif drive and _sending():hint.text="Отправляем приглашение…"
		elif drive and _full():hint.text="В долине уже четыре пилота. Дождись свободного места."
		elif drive and not drive.crew:hint.text="Выбери друга. Он присоединится к твоей поездке без кода."
		elif not net.room().is_empty():hint.text="Комната открыта. Выбери, кого пригласить в этот заезд."
		elif app.screen=="race" or (app.online_session and not app.online_session.role.is_empty()):
			hint.text="Приглашения доступны в комнате на автоматическом сервере, пока открыт вход."
		elif not data.friends.is_empty():hint.text="Выбери друга и создай заезд. Когда комната откроется, приглашение уйдёт автоматически."
		UI.segment(only_online,only_online.button_pressed,true)
		var needle:=quick_filter.text.strip_edges().to_lower()
		for live in [true,false]:
			if not live and only_online.button_pressed:continue
			var group:=""
			for item in data.friends:
				var active:bool=item.get("online",false) and net.failure.is_empty()
				if active!=live:continue
				if not needle.is_empty() and not needle in (str(item.name)+" "+_id(item.id)+" "+str(item.id)).to_lower():continue
				if group.is_empty():
					group="В сети" if live else ("Статус недоступен" if not net.failure.is_empty() else "Не в сети")
					_group(group)
				_person(item,"friends")
		if list.get_child_count()==0 and not data.friends.is_empty():
			_empty("Нет совпадений" if not needle.is_empty() else "Сейчас никого нет в сети","Вернись к полному списку или открой поиск пилотов.")
			UI.action(list,"ResetFilter","Показать всех друзей",_clear_filter)
		if data.friends.is_empty():_empty("С кем поедем?","Найди друга по имени или публичному ID. После подтверждения он появится здесь.","Найти пилота","search")
	elif tab=="requests":
		for kind in ["incoming","outgoing","blocked"]:
			if data[kind].is_empty():continue
			_group({"incoming":"Входящие","outgoing":"Отправленные","blocked":"Заблокированные"}[kind])
			for item in data[kind]:_person(item,kind)
		if list.get_child_count()==0:_empty("Заявок пока нет","Здесь можно принять запрос друга или отменить свою заявку.")
	elif tab=="invites":
		hint.text="Приглашение доступно 3 минуты, пока друг в комнате."
		if app.screen=="race" or (app.online_session and not app.online_session.role.is_empty()):hint.text="Чтобы принять приглашение, сначала выйди из текущего заезда или комнаты."
		for item in data.invites:_person(item,"invites")
		if data.invites.is_empty():_empty("Нет активных приглашений","Когда друг позовёт тебя в гонку или в долину, здесь появится кнопка входа.")
	else:
		for item in net.matches:_person(item,"search")
		if net.matches.is_empty() and net.searched:_empty("Никого не нашли","Проверь написание имени или попроси друга скопировать свой публичный ID.")
		if not net.searched:_empty("Как найти друга","Введи полное имя или публичный ID. Если имена совпадут, сверь ID под именем пилота.")
	viewport.set_deferred("scroll_vertical",scroll_pos)
	if not locator.is_empty():
		var restored=list.get_node_or_null(locator)
		if restored:restored.grab_focus.call_deferred()
		else:buttons[TABS.find(tab)].grab_focus.call_deferred()
