extends Control
## Share a quiet left margin with the circuit map, trip feedback and telemetry.
## Alerts, switch feedback and invitations have independent lifetimes.
const UI = preload("res://scripts/presentation/ui.gd")
const Ink = preload("res://scripts/presentation/race_instruments.gd")
const WEAR = Color("ffc886")
const DANGER = Color("ff9f87")
const MAX_WIDTH := 524.
const LIFT := 14.

class Line extends Label:
	var age := 0.
	var life := 0.
	var kind := ""
	var tone := Color.WHITE
	var shift := 0.

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		add_theme_font_override("font", UI.font(670))
		add_theme_font_size_override("font_size", 23)
		add_theme_constant_override("line_spacing", 2)
		Ink.ink(self)
		autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hide()

	func present(value: String, icon: String, tint: Color, duration: float) -> void:
		if value.strip_edges().is_empty():
			hide()
			return
		if not visible or text != value or kind != icon:
			age = 0.
			text = value
			kind = icon
			tone = tint
			queue_redraw()
		life = duration
		show()

	func animate(dt: float, reduced: bool) -> void:
		age += dt
		if life > 0.:
			life -= dt
			if life <= 0.:
				hide()
				return
		var enter := 1. if reduced else 1.-pow(1.-minf(1.,age/.21),3.)
		var leave := 1. if reduced or life < 0. else smoothstep(0.,.32,life)
		modulate.a = (.18+.82*enter)*leave
		shift = (enter-1.)*LIFT

	func fit(bottom: float, factor: float) -> float:
		if not visible: return bottom
		scale = Vector2.ONE*factor
		var w := floorf(MAX_WIDTH/factor)
		if size.x != w:
			size.x = w
			size.y = 0.
		var h := maxf(34.,get_minimum_size().y)
		size.y = h
		position = Vector2(Ink.EDGE.x+(38.+shift)*factor,bottom-h*factor).round()
		return position.y-7.*factor

	# A dark keyline keeps these open strokes legible over sunlit road and snow.
	func _draw() -> void:
		draw_set_transform(Vector2(-36,5))
		for stroke in [5.,2.2]:
			var color := Color("061221c9") if stroke>3. else tone
			match kind:
				"social":
					draw_arc(Vector2(9,7),4.5,0.,TAU,24,color,stroke,true)
					draw_arc(Vector2(9,21),7.5,PI,TAU,24,color,stroke,true)
					draw_line(Vector2(20,7),Vector2(20,15),color,stroke,true)
					draw_line(Vector2(16,11),Vector2(24,11),color,stroke,true)
				"hint":
					draw_arc(Vector2(12,12),10.,0.,TAU,32,color,stroke,true)
					draw_circle(Vector2(12,7),stroke*.6,color,true,-1,true)
					draw_line(Vector2(12,11),Vector2(12,18),color,stroke,true)
				"wear":
					draw_polyline(PackedVector2Array([Vector2(15,3),Vector2(11,5),Vector2(10,11),Vector2(2,19),Vector2(5,22),Vector2(14,14),Vector2(19,13),Vector2(22,9),Vector2(17,10),Vector2(14,7),Vector2(15,3)]),color,stroke,true)
				"warning":
					draw_polyline(PackedVector2Array([Vector2(12,2),Vector2(23,21),Vector2(1,21),Vector2(12,2)]),color,stroke,true)
					draw_line(Vector2(12,9),Vector2(12,15),color,stroke,true)
					draw_circle(Vector2(12,17.6),stroke*.55,color,true,-1,true)
				_:
					draw_arc(Vector2(12,12),10.,0.,TAU,32,color,stroke,true)
					draw_polyline(PackedVector2Array([Vector2(6.7,12),Vector2(10.4,15.8),Vector2(17.5,8.5)]),color,stroke,true)

var info := Line.new()
var warning := Line.new()
var social := Line.new()
var hint := Line.new()
var _primary: Button
var _secondary: Button
var _bottom := Ink.BOTTOM
var _scale := 1.
var _reduced := false
var _next_service_check := 0.
var _notified := {}
var _pending: Array[String] = []

func _init() -> void:
	name = "DrivingNotices"
	mouse_filter = MOUSE_FILTER_IGNORE
	info.name = "DriverFeedback"
	warning.name = "VehicleWarning"
	social.name = "FriendNotice"
	hint.name = "InstrumentHint"
	hint.add_theme_font_size_override("font_size",19)
	add_child(info)
	add_child(warning)
	add_child(social)
	add_child(hint)
	set_process(false)

func actions(first: Button, second: Button = null) -> void:
	if _primary==first and _secondary==second:return
	if first and first!=_primary and first!=_secondary:UI.reveal(first,_reduced)
	if second and second!=_primary and second!=_secondary:UI.reveal(second,_reduced)
	_primary=first
	_secondary=second
	_layout()

func _place_action(item: Button, bottom: float) -> float:
	if not is_instance_valid(item) or not item.visible:return bottom
	var zoom:=clampf(_scale,.95,1.08)
	item.scale=Vector2.ONE*zoom
	item.size.x=floorf((MAX_WIDTH+38.)/zoom)
	item.size.y=maxf(52.,item.get_minimum_size().y+6.)
	item.position=Vector2(Ink.EDGE.x,bottom-item.size.y*zoom).round()
	return item.position.y-5.

func _layout() -> void:
	var y:=_place_action(_secondary,_place_action(_primary,_bottom))
	y=warning.fit(info.fit(y,_scale),_scale)
	hint.fit(social.fit(y,_scale),_scale)

func _process(delta: float) -> void:
	if not is_visible_in_tree():return
	for line in [info,warning,social,hint]:
		if line.visible:line.animate(delta,_reduced)
	_layout()
	# Only a steady, persistent warning can sleep. Its exit needs every frame.
	if not info.visible and not social.visible and not hint.visible and (not warning.visible or (warning.life<0. and warning.age>.24)):
		set_process(false)

func arrange(settings: Dictionary, bottom: float, cockpit: bool) -> void:
	var zoom := clampf(settings.get("hud_scale",1.),.8,1.3)
	if cockpit: zoom = minf(1.,zoom)
	var reduced := bool(settings.get("reduced_motion",false))
	if _bottom==bottom and _scale==zoom and reduced==_reduced:return
	_bottom = bottom
	_scale = zoom
	_reduced = reduced
	_process(0.)

func post(value: String, duration := 3.2) -> Label:
	if value.strip_edges().is_empty():return info
	hint.hide()
	var wear := value.contains("Износ") or value.contains("замен")
	var problem := value.begins_with("Не удалось") or value.begins_with("Сначала") or value.begins_with("Нет ")
	info.present(value,"wear" if wear else "warning" if problem else "control",WEAR if wear or problem else Ink.GUIDE,duration)
	_process(0.)
	set_process(true)
	return info

func friend_notice(value: String, duration: float) -> void:
	social.present(value,"social",Ink.GUIDE,duration)
	_process(0.)
	set_process(true)

func instrument(value: String) -> void:
	if value.is_empty():
		hint.hide()
		return
	hint.present(value,"hint",Ink.COOL,1.6)
	_process(0.)
	set_process(true)

func _service(player, enabled: bool, clock: float) -> void:
	if not player.service or clock<_next_service_check:return
	_next_service_check = clock+.4
	var parts = player.service
	var worst := ""
	var count := 0
	for key in parts.loss:
		var amount: float = parts.loss[key]
		if amount<.7 or parts.initial[key]>=.7 or _notified.has(key):continue
		_notified[key] = true
		if worst=="" or amount>parts.loss[worst]:worst=key
		count+=1
	if not enabled:
		_pending.clear()
		return
	if worst!="":
		_pending.append("Пора заменить  ·  "+str(parts.items[worst][0]) if count==1 else "Нужна замена деталей  ·  %d"%count)
	if not info.visible and not _pending.is_empty():
		post(_pending.pop_front(),4.)

func observe(player, enabled: bool, empty: bool, clock: float, started: bool, circuit := true) -> void:
	var alert := ""
	if started:
		if empty:
			alert = "Батарея разряжена" if player.powertrain.electric else "Топливо закончилось"
		elif enabled:
			if player.service and (player.thermal.coolant>=118. or player.thermal.oil>=142. or (player.service.electric and (player.thermal.motor>=130. or player.thermal.inverter>=105.))):
				alert = "Перегрев  ·  Сбавь газ"
			elif player.service and player.refused_shift>0.:
				alert = "Сначала снизь скорость"
			elif circuit and player.off_track:
				alert = "Вне трассы"
		_service(player,enabled,clock)
	if alert.is_empty():
		if warning.visible:
			if not enabled or not started or _reduced: warning.hide()
			elif warning.life<0.:
				warning.life=.32
				set_process(true)
	elif not warning.visible or alert!=warning.text or warning.life>0.:
		warning.present(alert,"warning",DANGER if empty or alert.begins_with("Перегрев") else WEAR,-1.)
		_process(0.)
		set_process(true)
