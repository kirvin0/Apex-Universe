extends AcceptDialog
## Isolated audition. Sliders produce test signals and never touch the save or physics.

const Audio = preload("res://scripts/audio/native_audio.gd")
const Model = preload("res://scripts/audio/native_audio_model.gd")
const UI = preload("res://scripts/presentation/ui.gd")

var audio
var catalog: Array
var copy_settings: Dictionary
var car_select: OptionButton
var surface_select: OptionButton
var camera_select: OptionButton
var tyre_mode: OptionButton
var rpm: HSlider
var gas: HSlider
var speed: HSlider
var slip: HSlider
var braking: HSlider
var shift_controls: HBoxContainer
var gear_display: Label
var shift_down: Button
var shift_up: Button
var gear := 1
var shift_remaining := 0.0
var target_rpm := 1200.0
var telemetry: Label
var paused := true
var redraw := 0.0

func open(cars: Array, settings: Dictionary) -> void:
	theme=UI.theme()
	theme.default_font_size=16
	catalog=cars
	copy_settings=settings.duplicate()
	title="Звуковой стенд"
	ok_button_text="Закрыть"
	close_requested.connect(queue_free)
	confirmed.connect(queue_free)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",7)
	add_child(column)
	car_select=_options(column,"Машина",cars.map(func(car): return car.name))
	for i in cars.size():
		if cars[i].id==settings.get("car","aurora"): car_select.select(i)
	surface_select=_options(column,"Покрытие",["Асфальт","Гравий"])
	camera_select=_options(column,"Слушатель",["Снаружи","В салоне","С капота","В гараже"])
	tyre_mode=_options(column,"Сценарий шин",["Свободная настройка","Боковой занос","Пробуксовка","Блокировка колёс"])
	tyre_mode.name="TyreScenario"
	tyre_mode.item_selected.connect(_tyre_scenario)
	rpm=_slider(column,"Обороты",10500,1200,"об/мин")
	gas=_slider(column,"Газ",100,25,"%")
	speed=_slider(column,"Скорость",350,35,"км/ч")
	slip=_slider(column,"Скольжение",100,0,"%")
	braking=_slider(column,"Тормоз",100,0,"%")
	shift_controls=HBoxContainer.new()
	column.add_child(shift_controls)
	gear_display=UI.label("КПП · 1",16)
	gear_display.custom_minimum_size.x=145
	shift_controls.add_child(gear_display)
	shift_down=Button.new()
	shift_up=Button.new()
	for button in [shift_down,shift_up]:
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		shift_controls.add_child(button)
	shift_down.text="Передача ниже"
	shift_up.text="Передача выше"
	shift_down.pressed.connect(_shift.bind(-1))
	shift_up.pressed.connect(_shift.bind(1))
	car_select.item_selected.connect(func(_index: int):
		gear=1
		shift_remaining=0.0
		_refresh_gears()
	)
	_refresh_gears()
	var buses: Array = ["Все группы"]
	for key in Model.BUS_KEYS:
		buses.append(Model.load_library().buses.get(key,key))
	var solo := _options(column,"Прослушивание",buses)
	solo.item_selected.connect(func(index: int): audio.set_bus_solo("" if index==0 else Model.BUS_KEYS[index-1]))
	var play := Button.new()
	play.name="AudioPlay"
	play.text="Включить звук"
	play.custom_minimum_size.y=44
	column.add_child(play)
	play.pressed.connect(func():
		paused=not paused
		audio.set_paused(paused)
		_refresh_gears()
		play.text="Включить звук" if paused else "Пауза"
	)
	telemetry=UI.label("",14,UI.MUTED)
	column.add_child(telemetry)
	audio=Audio.new()
	add_child(audio)
	audio.set_paused(true)
	audio.configure(catalog[car_select.selected],copy_settings)
	popup_centered(Vector2i(640,620))

func _tyre_scenario(index: int) -> void:
	# Leave the chosen car, surface, camera, solo bus and playback state alone.
	var settings: Array=[
		[35,0,25,0,.12],
		[86,90,66,0,.66],
		[24,90,96,0,.78],
		[74,90,0,96,.23],
	][index]
	speed.value=settings[0]
	slip.value=settings[1]
	gas.value=settings[2]
	braking.value=settings[3]
	var motor: Dictionary=catalog[car_select.selected].powertrain
	rpm.value=lerpf(motor.idle,motor.redline,settings[4])

func _refresh_gears() -> void:
	var motor: Dictionary=catalog[car_select.selected].powertrain
	gear_display.text="КПП · D" if motor.electric else "КПП · %d" % gear
	shift_down.disabled=paused or motor.electric or gear<=1 or shift_remaining>0.0
	shift_up.disabled=paused or motor.electric or gear>=motor.gears or shift_remaining>0.0

func _shift(direction: int) -> void:
	var motor: Dictionary=catalog[car_select.selected].powertrain
	var next := gear+direction
	if motor.electric or shift_remaining>0.0 or next<1 or next>motor.gears: return
	target_rpm=clampf(rpm.value*float(motor.ratios[next-1])/float(motor.ratios[gear-1]), motor.idle, motor.redline)
	gear=next
	shift_remaining=float(motor.get("effects",{}).get("shiftTime",.12))
	_refresh_gears()

func _options(parent: Node,label: String,values: Array) -> OptionButton:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var name_label := UI.label(label,16)
	name_label.custom_minimum_size.x=145
	row.add_child(name_label)
	var choice := OptionButton.new()
	choice.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(choice)
	for value in values: choice.add_item(str(value))
	return choice

func _slider(parent: Node,label: String,maximum: float,initial: float,unit: String) -> HSlider:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var name_label := UI.label(label,16)
	name_label.custom_minimum_size.x=145
	row.add_child(name_label)
	var change := HSlider.new()
	change.max_value=maximum
	change.value=initial
	change.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(change)
	var display := UI.label("%d %s"%[initial,unit],15)
	display.custom_minimum_size.x=115
	row.add_child(display)
	change.value_changed.connect(func(value: float): display.text="%d %s"%[value,unit])
	return change

func _process(dt: float) -> void:
	if paused or not is_instance_valid(audio): return
	var car: Dictionary=catalog[car_select.selected]
	var motor: Dictionary=car.powertrain
	if shift_remaining>0.0:
		rpm.value=lerpf(rpm.value,target_rpm,1.0-exp(-24.0*dt))
	var rpm_value := clampf(rpm.value,float(motor.idle),float(motor.redline))
	audio.apply_camera(["chase","cockpit","hood","chase"][camera_select.selected])
	var frame := {"actualRpm":rpm_value,"throttle":gas.value*.01,
		"speedKmh":speed.value,"off_track":float(surface_select.selected),"contact":[1.0,1.0],
		"af_rel":slip.value*.0014,"ar_rel":slip.value*.004,
		"kap_f":-braking.value*.007,"kap_r":slip.value*.005*gas.value*.01-braking.value*.004,
		"brake":braking.value*.01,
		"gear":gear,"shift_flash":shift_remaining,"power_cut":.18 if shift_remaining>0.0 else 1.0,
		"audio_room":camera_select.selected==3,"dt":dt,"powertrain":motor}
	if tyre_mode.selected==1:
		frame.kap_r=slip.value*.002*gas.value*.01-braking.value*.004
	elif tyre_mode.selected==2:
		var drive: String=motor.get("drive","RWD")
		var spin := slip.value*.008*gas.value*.01
		frame.af_rel=0.0
		frame.ar_rel=0.0
		frame.kap_f=spin if drive!="RWD" else 0.0
		frame.kap_r=spin if drive!="FWD" else 0.0
	elif tyre_mode.selected==3:
		frame.af_rel=0.0
		frame.ar_rel=0.0
		frame.kap_f=-slip.value*.008*braking.value*.01
		frame.kap_r=frame.kap_f*.82
	audio.update_bench(frame,car)
	if shift_remaining>0.0:
		shift_remaining=maxf(0.0,shift_remaining-dt)
		if shift_remaining==0.0:
			rpm.value=target_rpm
			_refresh_gears()
	redraw+=dt
	if redraw>=.22:
		redraw=0
		var monitor_car := frame.duplicate()
		monitor_car.spec=car
		monitor_car.speed=speed.value/3.6
		telemetry.text=audio.diagnostics(monitor_car)
