extends Node
## Only the active pilot publishes presence. Player names and friendships
## live outside the career save and never take part in conflict resolution.
signal changed
signal notice(text: String, tab: String)
const UI = preload("res://scripts/presentation/ui.gd")
const PERIOD := 6.0
const ERRORS := {
	"expired_code":"Код уже использован или истёк. Создай новый на первом ПК.",
	"expired_invite":"Приглашение больше не действует.",
	"leave_first":"Сначала выйди из текущей комнаты.",
	"not_found":"Пилот недоступен. Проверь имя или ID.",
	"not_friends":"Приглашать можно только друзей.",
	"limit":"Достигнут лимит списка. Удали ненужные заявки.",
	"no_room":"Сначала создай комнату на автоматическом сервере.",
	"bad_name":"Введи имя пилота или ID.",
	"missing":"Дождись сохранения профиля в облаке.",
	"slow":"Подожди немного перед повторной отправкой.",
	"stale":"Заявка уже обработана.",
	"register":"Сначала подключи список друзей."
}
var app
var sync
var device := Crypto.new().generate_random_bytes(16).hex_encode()
var pilot := "!"
var info := {}
var matches := []
var searched := false
var failure := ""
var message := ""
var countdown := 0.0
var cooldown := 0
var job := {}
var pending := {}
var http: HTTPRequest
var last_room := ""
var pairing := ""
var deadline := 0
var pair_error := ""
var banner: Button
var banner_tab := ""
var initialized := false
var notifications := []
var toast_time := 0.0
var planned := {}

func schedule_invite(session,person:Dictionary):
	planned={"id":person.id,"room":session.room,"until":Time.get_ticks_msec()+60000}

func setup(owner):
	app = owner
	sync = app.pilot_cloud
	http = _channel()
	http.request_completed.connect(_complete)
	notice.connect(_enqueue)
	switch_pilot()

func _channel() -> HTTPRequest:
	var channel := HTTPRequest.new()
	channel.use_threads = true
	channel.max_redirects = 0
	channel.timeout = 9
	channel.body_size_limit = 131072
	add_child(channel)
	return channel

func connected_slot() -> bool:
	return pilot == app.accounts.state.active and not sync.expired.has(pilot) and int(sync.links.get(pilot,{}).get("revision",0)) > 0

func signing_in() -> bool:
	return job.get("action")=="redeem" or pending.get("action")=="redeem"

func registered() -> bool:
	return info.get("registered",false)

func room() -> String:
	var s = app.online_session
	if not s or not s.connected or not s.config.get("server_url","").is_empty(): return ""
	if not s.valley and (s.race == null or s.race.state not in ["idle","finished"]): return ""
	return s.room

func _url() -> String:
	return sync.gateway().trim_suffix("/save")

func _headers(id: String) -> PackedStringArray:
	return PackedStringArray(["Content-Type: application/json","Authorization: Bearer "+str(sync.links[id].key)])

func offline():
	if not registered() or not sync.links.has(pilot): return
	var bye := _channel()
	bye.request_completed.connect(func(_r,_s,_h,_b):bye.queue_free(),CONNECT_ONE_SHOT)
	if bye.request(_url()+"/social",_headers(pilot),HTTPClient.METHOD_POST,JSON.stringify({"action":"offline","device":device})) != OK:
		bye.queue_free()

func switch_pilot():
	if pilot == app.accounts.state.active: return
	offline()
	http.cancel_request()
	pilot = app.accounts.state.active
	device = Crypto.new().generate_random_bytes(16).hex_encode()
	job = {}
	pending = {}
	planned = {}
	info = {}
	matches = []
	searched = false
	message = ""
	failure = ""
	pairing = ""
	pair_error = ""
	initialized = false
	last_room = ""
	countdown = 0.
	cooldown = 0
	notifications.clear()
	if is_instance_valid(banner): banner.queue_free()
	banner = null
	changed.emit()

func _process(dt):
	switch_pilot()
	if not pairing.is_empty() and remaining() <= 0:
		pairing = ""
		changed.emit()
	_show_notice(dt)
	if not connected_slot() or not job.is_empty(): return
	if not pending.is_empty():
		var action := pending
		pending = {}
		_send(action)
		return
	if not planned.is_empty():
		if not app.online_session or app.online_session.room!=planned.room or Time.get_ticks_msec()>planned.until:
			planned={}
		elif room()==planned.room:
			var recipient:String=planned.id
			planned={}
			act("invite",{"target":recipient})
			return
	countdown -= dt
	if countdown <= 0. or (registered() and last_room != room() and failure.is_empty()):
		_send({"action":"poll"})

func refresh():
	countdown = 0.

func remaining() -> int:
	return maxi(0,ceili((deadline-Time.get_ticks_msec())/1000.))

func act(action: String, arguments: Dictionary = {}) -> bool:
	switch_pilot()
	if action != "redeem" and not connected_slot(): return false
	if not pending.is_empty() or job.get("action","poll")!="poll": return false
	var data := arguments.duplicate()
	data.action = action
	message = ""
	pair_error = ""
	if action in ["redeem","pair","cancel_pair"]:
		data.panel = app.popup
	if job.is_empty(): _send(data)
	else: pending = data
	return true

func _send(data: Dictionary):
	var action: String = data.action
	if data.has("panel") and (not is_instance_valid(data.panel) or app.popup!=data.panel):return
	var redeem := action == "redeem"
	var body := data.duplicate()
	body.erase("panel")
	job = {"id":pilot,"action":action,"panel":data.get("panel"),"alias":str(body.get("alias","")),"start":Time.get_ticks_msec()}
	body.erase("alias")
	var headers := PackedStringArray(["Content-Type: application/json"])
	if not redeem:
		if not connected_slot():
			job = {}
			return
		headers = _headers(pilot)
		body.device = device
		if action == "poll" and not pairing.is_empty():body.checking_pair=true
		last_room = room()
		body.room = last_room
		if not last_room.is_empty():
			var s = app.online_session
			body.track = "blackstone-valley" if s.valley else str(s.selected_track().id)
	if action != "poll": changed.emit()
	if http.request(_url()+("/pair" if redeem else "/social"),headers,HTTPClient.METHOD_POST,JSON.stringify(body)) != OK:
		_complete(-1,0,PackedStringArray(),PackedByteArray())

func _complete(result:int, code:int, _headers:PackedStringArray, body:PackedByteArray):
	var j := job
	job = {}
	if j.is_empty() or j.id != app.accounts.state.active or j.id!=pilot: return
	var parsed = JSON.parse_string(body.get_string_from_utf8()) if result==HTTPRequest.RESULT_SUCCESS and code in [200,409] else null
	var ok:bool = code==200 and parsed is Dictionary
	var problem := "Нет связи со службой друзей. Повторим автоматически."
	if parsed is Dictionary:problem = ERRORS.get(parsed.get("error",""),"Не удалось выполнить действие. Повтори попытку.")
	if code==429:problem="Слишком много попыток. Подожди минуту."
	if code==404:problem="Служба друзей пока недоступна на сервере."
	if j.action in ["redeem","pair","cancel_pair"]:
		if not is_instance_valid(j.panel) or j.panel!=app.popup:return
		if not ok:
			pair_error = problem
			if j.action == "redeem": sync.join_error = problem
		elif j.action == "redeem":
			sync.join(str(parsed.get("key","")),sync.free_alias(j.alias if not j.alias.is_empty() else str(parsed.get("name",""))))
		else:
			pairing = str(parsed.get("code",""))
			deadline = j.start+int(parsed.get("ttl",0))*1000
			countdown = minf(countdown,PERIOD)
		changed.emit()
		return
	if not ok or not parsed.get("registered") is bool:
		if j.action=="invite":app.notify(problem)
		if code==409:
			message = problem
			countdown = 0.
		else:
			failure = problem
			cooldown = mini(4,cooldown+1)
			countdown = 60. if code==429 else minf(30.,3.*(1<<cooldown))
		changed.emit()
		return
	var before := info
	var was_down := not failure.is_empty()
	failure = ""
	cooldown = 0
	info = parsed
	var retired:bool = info.get("pair_active",true)==false and not pairing.is_empty()
	if retired:pairing=""
	info.erase("pair_active")
	for offer in info.get("invites",[]): offer.erase("seconds")
	countdown = PERIOD if registered() or not pairing.is_empty() else 60.
	if j.action=="search":
		matches = info.get("matches",[])
		searched = true
	if j.action in ["block","remove","request","accept","cancel","decline"]:
		matches = []
		searched = false
	if registered(): _diff(before)
	if j.action != "poll":
		message = str({"request":"Заявка отправлена","accept":"Теперь вы друзья","invite":"Приглашение отправлено на 3 минуты","rename":"Имя обновлено","remove":"Пилот удалён из друзей","block":"Пилот заблокирован","withdraw":"Приглашение отозвано","cancel":"Заявка отменена","dismiss":"Приглашение отклонено"}.get(j.action,""))
	if j.action=="invite":app.notify("Приглашение отправлено")
	if j.action=="join" and info.has("join"):
		var invitation:Dictionary=info.join
		info.erase("join")
		app.call_deferred("_join_friend",invitation,pilot)
	info.erase("matches")
	# Do not rebuild focusable rows when only the server clock changes.
	if retired or was_down or j.action!="poll" or before!=info: changed.emit()

func _diff(old:Dictionary):
	var known := {}
	for item in old.get("friends",[]):known[item.id]=item.online
	for item in info.get("friends",[]):
		if not initialized:break
		if not known.has(item.id):
			if not _contains(old,"incoming","id",item.id):notice.emit("%s теперь в друзьях" % item.name,"friends")
		elif item.online and not known[item.id]:
			notice.emit("%s в сети" % item.name,"friends")
	for item in info.get("incoming",[]):
		if not _contains(old,"incoming","id",item.id): notice.emit("%s хочет добавить тебя в друзья" % item.name,"requests")
	for item in info.get("invites",[]):
		if not _contains(old,"invites","invite",item.invite): notice.emit("%s приглашает · %s" % [item.name,venue(item)],"invites")
	initialized = true

func venue(item:Dictionary) -> String:
	if item.valley: return "Blackstone Valley"
	for track in app.catalog.tracks:
		if track.id == item.track: return track.name
	return "Гонка"

func _contains(state:Dictionary, group:String, field:String, value:String) -> bool:
	for item in state.get(group,[]):
		if item[field] == value: return true
	return false

func count() -> int:
	return info.get("incoming",[]).size()+info.get("invites",[]).size()

func online() -> int:
	var n:=0
	for entry in info.get("friends",[]):
		if entry.online:n+=1
	return n

func _enqueue(text:String, tab:String):
	if is_instance_valid(app.popup) and app.popup.has_meta("friends_screen") and app.popup.get_meta("friends_screen").tab==tab: return
	if notifications.size()>=6:notifications.pop_front()
	if tab=="invites": notifications.push_front([text,tab])
	else: notifications.append([text,tab])

func _show_notice(dt:float):
	toast_time -= dt
	if is_instance_valid(banner):
		if toast_time>0. and app.screen!="race":return
		banner.hide()
		banner.queue_free()
		banner=null
	if notifications.is_empty() or not app.canvas:return
	if app.screen=="race":
		var feed=app.driving_feed()
		if not feed:return
		var next:Array=notifications.front()
		if feed.social.visible and (next[1]!="invites" or banner_tab=="invites"):return
		notifications.pop_front()
		banner_tab=next[1]
		if banner_tab=="friends" and (not app.settings.get("notices",true) or app.settings.hud=="minimal"):return
		feed.friend_notice(next[0],6.5 if banner_tab=="invites" else 3.8)
		return
	var data:Array=notifications.pop_front()
	banner_tab=data[1]
	var can_open:bool=not is_instance_valid(app.popup) or app.popup.has_meta("lobby_controller")
	banner=UI.button(data[0]+("     →" if can_open else ""),_tap)
	banner.name="FriendNotification"
	banner.z_index=8
	banner.focus_mode=Control.FOCUS_NONE
	banner.mouse_filter=Control.MOUSE_FILTER_STOP if can_open else Control.MOUSE_FILTER_IGNORE
	banner.add_theme_stylebox_override("normal",UI.box(Color("ffffff"),UI.PRIMARY,10))
	banner.add_theme_font_size_override("font_size",19)
	banner.clip_text=true
	banner.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	UI.place(banner,app.canvas,Rect2(1124,103,740,54))
	toast_time=6.5 if banner_tab=="invites" else 3.8

func _tap():
	if app.screen=="race" or (is_instance_valid(app.popup) and not app.popup.has_meta("lobby_controller")):return
	app._friends(banner_tab)
	toast_time=0.
