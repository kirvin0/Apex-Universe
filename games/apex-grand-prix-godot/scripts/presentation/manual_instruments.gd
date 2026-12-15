extends Control
## All readouts use the same fixed-step frame as the assembly and the sound engine.
const UI = preload("res://scripts/presentation/ui.gd")
const LIME = UI.ACCENT
const BLUE = Color("7acaff")
const AMBER = Color("ffc165")
const RED = Color("ff785f")
const FAINT = Color("34404f")
const MUTED = Color("a6b6c8")
var gas: Button
var brake: Button
var up: Button
var down: Button
var state := {}
var motor := {}
var limits := {}
var mode := ""
var peak := 0.0
var active := false
var heat_meter: Control
var heavy: Font
var normal: Font

func build(work) -> void:
	heavy=work._font(675)
	normal=work._font(490)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	for index in 4:
		var action: Button = work._action_button("",func():pass)
		action.name=["Gas","Brake","Downshift","Upshift"][index]
		UI.place(action,self,Rect2(218*(index%2),118 if index<2 else 175,206,47 if index<2 else 41))
		match index:
			0: gas=action
			1: brake=action
			2: down=action
			3: up=action
	gas.button_down.connect(work._hold_pedal.bind(0,true))
	gas.button_up.connect(work._hold_pedal.bind(0,false))
	brake.button_down.connect(work._hold_pedal.bind(1,true))
	brake.button_up.connect(work._hold_pedal.bind(1,false))
	down.pressed.connect(work._shift.bind(-1))
	up.pressed.connect(work._shift.bind(1))
	down.text="Q    Понизить"
	up.text="E    Повысить"
	down.tooltip_text="Понизить передачу · Q или левый бампер"
	up.tooltip_text="Повысить передачу · E или правый бампер"

func configure(bench) -> void:
	mode=bench.mode
	motor=bench.model
	peak=0.0
	limits=bench.spec.engineering.thermal
	gas.text="W    Разгон" if mode=="brakes" else "W    Газ"
	brake.text="S    Нагрузка" if mode=="pull" else "S    Тормоз"
	gas.tooltip_text="Удерживай кнопку, W или правый курок"
	brake.tooltip_text="Удерживай для нагрузки на вал" if mode=="pull" else "Удерживай кнопку, S или левый курок"
	up.visible=mode in ["gearing","vehicle"] and not motor.electric
	down.visible=up.visible

func update_frame(frame: Dictionary, playing: bool) -> void:
	state=frame
	active=playing
	peak=maxf(peak,frame.speedKmh if mode=="brakes" else frame.powerHp)
	down.disabled=frame.gear<=1 or frame.shifting
	up.disabled=frame.gear>=motor.gears or frame.shifting
	if is_instance_valid(heat_meter): heat_meter.queue_redraw()
	queue_redraw()

func add_guidance(work, column: VBoxContainer) -> void:
	var hint: String
	match mode:
		"brakes": hint="Для проверки на перегрев удерживай W и S вместе. Меняй баланс, чтобы сравнить усилие на осях."
		"pull": hint="Удерживай W и добавляй нагрузку клавишей S. Отпусти газ, чтобы дать мотору остыть."
		"gearing":
			hint="Зелёным выделена включённая пара шестерён. Перед понижением сбрось скорость."
			if motor.electric: hint="У электромотора одна передача. Отпусти газ и проследи за замедлением на роликах."
		_: return
	column.add_child(HSeparator.new())
	heat_meter=Control.new()
	heat_meter.mouse_filter=Control.MOUSE_FILTER_IGNORE
	heat_meter.custom_minimum_size.y=51
	heat_meter.draw.connect(_draw_meter.bind(heat_meter))
	column.add_child(heat_meter)
	work._paragraph(column,hint)

func _draw_meter(meter: Control) -> void:
	if state.is_empty() or meter!=heat_meter: return
	var sensors: Array
	if mode=="brakes": sensors=["brakes"]
	elif mode=="gearing": sensors=["gearbox"] if motor.electric else ["gearbox","clutch"]
	else: sensors=["motor","inverter"] if motor.electric else ["coolant","oil"]
	# Follow the component closest to its own thermal limit, not the
	# hottest absolute reading. The notch marks onset of the warning band.
	var key: String=sensors[0]
	for candidate in sensors:
		if state.thermal[candidate]/limits.hot[candidate] > state.thermal[key]/limits.hot[key]: key=candidate
	var labels := {"brakes":"Диски","gearbox":"Масло редуктора" if motor.electric else "Коробка","clutch":"Сцепление",
		"motor":"Мотор","inverter":"Инвертор","coolant":"Антифриз","oil":"Масло"}
	var width := meter.size.x
	var value: float=state.thermal[key]
	var threshold: float=limits.hot[key]
	var shade := _temperature_color(key)
	if shade==UI.WHITE: shade=BLUE
	meter.draw_string(normal,Vector2(0,20),labels[key],HORIZONTAL_ALIGNMENT_LEFT,width*.49,17,UI.WHITE)
	meter.draw_string(normal,Vector2(width*.49,20),"Предел  %.0f °C"%threshold,HORIZONTAL_ALIGNMENT_RIGHT,width*.51,16,MUTED)
	meter.draw_rect(Rect2(0,35,width,5),FAINT)
	meter.draw_rect(Rect2(0,35,width*clampf(value/threshold,0,1),5),shade)
	meter.draw_rect(Rect2(width*limits.warm[key]/threshold,32,2,11),AMBER)
	meter.draw_rect(Rect2(width-2,32,2,11),RED)

func _text(pos: Vector2, width: float, caption: String, pixels: int, color: Color, right:=false, bold:=false) -> void:
	draw_string(heavy if bold else normal,pos,caption,HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT,width,pixels,color)

func _temperature_color(key: String) -> Color:
	var temperature: float=state.thermal.get(key,0)
	if temperature>=limits.hot.get(key,INF): return RED
	if temperature>=limits.warm.get(key,INF): return AMBER
	return UI.WHITE

func _draw() -> void:
	if state.is_empty() or motor.is_empty(): return
	var discs := mode=="brakes"
	var engine := mode=="pull"
	var value: float=state.speedKmh if discs else state.rpm
	var maximum: float=250 if discs else motor.redline
	var caption: String="Скорость роликов" if discs else "Обороты"
	_text(Vector2(0,21),200,caption,16,MUTED)
	var display := "%d" % roundi(value)
	_text(Vector2(-2,72),210,display,51,UI.WHITE,false,true)
	var dx := heavy.get_string_size(display,HORIZONTAL_ALIGNMENT_LEFT,-1,51).x
	_text(Vector2(dx+10,71),105,"км/ч" if discs else "об/мин",17,MUTED)
	var secondary := "Усилие" if discs else "Мощность" if engine else "Редуктор" if motor.electric else "Передача"
	var reading := "%.1f кН" % (state.brakeForceN/1000) if discs else "%d л.с." % roundi(state.powerHp) if engine else "1 / 1" if motor.electric else "%d → %d" % [state.gear,state.targetGear] if state.shifting and state.gear!=state.targetGear else "%d / %d" % [state.gear,motor.gears]
	_text(Vector2(255,21),169,secondary,16,MUTED,true)
	_text(Vector2(231,69),193,reading,33,AMBER if state.shifting else LIME,true,true)
	for j in 40:
		var color := LIME if j<32 else AMBER if j<37 else RED
		var x := j*10.65
		draw_colored_polygon(PackedVector2Array([Vector2(x+3,88),Vector2(x+11,88),Vector2(x+8,100),Vector2(x,100)]),color if j<roundi(40*value/maximum) else FAINT)
	for index in 2:
		var fraction: float=state.pedalGas if index==0 else state.pedalBrake
		var x := index*218.0+6.0
		draw_rect(Rect2(x,167,194,3),FAINT)
		draw_rect(Rect2(x,167,194*fraction,3),LIME if index==0 else BLUE)
	if not up.visible:
		var auxiliary := "Пик   %.0f км/ч" % peak if discs else "Пик   %.0f л.с." % peak
		_text(Vector2(0,205),202,auxiliary,18,UI.WHITE)
		var detail := "Возврат   %.1f кВт" % state.regenKw
		if engine: detail="Нагрузка   %d %%" % roundi(state.pedalBrake*100)
		if discs: detail="Баланс   %d / %d" % [roundi(state.brakeBias),100-roundi(state.brakeBias)]
		_text(Vector2(199,205),225,detail,17,MUTED,true)
	var readings: Array
	if discs:
		readings=[["brakes","Диски","°C"],["brakeFactor","Эффективность","%",100.0],["brakeForceFrontN","Передняя ось","Н"],["brakeForceRearN","Задняя ось","Н"]]
	elif engine:
		readings=[["motor","Электромотор","°C"],["inverter","Инвертор","°C"]] if motor.electric else [["coolant","Антифриз","°C"],["oil","Масло","°C"]]
		readings.append_array([["powerFactor","Доступно","%",100.0],["torqueNm","Крутящий момент","Н·м"]])
	else:
		readings=[["gearbox","Редуктор" if motor.electric else "Коробка","°C"],["motor","Мотор","°C"] if motor.electric else ["clutch","Сцепление","°C"],["speedKmh","Ролики","км/ч"],["wheelPowerHp","На колёсах","л.с."]]
	for idx in 4:
		var p := Vector2(220*(idx%2),233+floori(idx/2.0)*71)
		var entry: Array=readings[idx]
		var key: String=entry[0]
		var actual: float=state.get(key,state.thermal.get(key,0))
		actual*=float(entry[3]) if entry.size()>3 else 1.0
		draw_line(p,p+Vector2(204,0),FAINT)
		_text(p+Vector2(0,21),205,entry[1],16,MUTED)
		var pattern := "%.1f %s" if entry[2]=="°C" else "%.0f %s"
		_text(p+Vector2(0,53),205,pattern%[actual,entry[2]],25,_temperature_color(key),false,true)
	var tip := "Удерживай W или кнопку «Газ»"
	if discs: tip="Разгони ролики и нажми S"
	if active:
		tip={"driving":"Под нагрузкой","shifting":"Смена передачи","limit":"Ограничитель оборотов","absorber":"Нагрузка на вал","rolling":"Выбег","braking":"Торможение"}.get(state.stage,"Без нагрузки")
	var shade := AMBER if state.stage=="limit" else MUTED
	var factor: float=state.thermal.brakeFactor if discs else state.thermal.powerFactor
	if state.locked:
		tip="Сначала снизь скорость"
		shade=AMBER
	elif factor<.995:
		var loss: float = state.thermal.get("brakeLoss" if discs else "engineLoss",0)
		var cause := "Износ" if loss>.005 else "Перегрев"
		if loss>.005 and 1-factor>loss+.005: cause = "Износ и нагрев"
		tip="%s  ·  %s −%.0f %%" % [cause,"усилие" if discs else "мощность",100*(1-factor)]
		shade=RED
	elif active:
		for key in (["brakes"] if discs else ["motor","inverter","gearbox"] if motor.electric else ["coolant","oil","gearbox","clutch"]):
			if _temperature_color(key)!=UI.WHITE:
				tip="Высокая температура  ·  %.0f °C" % state.thermal[key]
				shade=_temperature_color(key)
				break
	draw_circle(Vector2(6,392),4,shade)
	_text(Vector2(20,398),403,tip,17,shade,false,true)
