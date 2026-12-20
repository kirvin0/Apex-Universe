extends AcceptDialog
## Isolated audition. Sliders produce test signals and never touch the save or physics.

const Audio = preload("res://scripts/audio/native_audio.gd")
const Model = preload("res://scripts/audio/native_audio_model.gd")
const UI = preload("res://scripts/presentation/ui.gd")
const Vehicle = preload("res://scripts/driving/native_vehicle.gd")
const VENUES := ["","park","mountain","harbor","drag"]
const DEMO_LENGTH := 12.0

var audio
var catalog: Array
var copy_settings: Dictionary
var car_select: OptionButton
var surface_select: OptionButton
var camera_select: OptionButton
var tyre_mode: OptionButton
var venue: OptionButton
var play: Button
var run_button: Button
var demo: Vehicle
var demo_time := 0.0
var demo_distance := 0.0
var _manual: Array=[]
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
	venue=_options(column,"Окружение",["Без трассы","MOTERRAIN Park","Sierra Alta","Port Aurora","MOTERRAIN Drag Strip"])
	venue.name="AudioVenue"
	venue.select(1)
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
		if demo:
			_start_demo()
		elif tyre_mode.selected>0:
			_tyre_scenario(tyre_mode.selected)
		_refresh_gears()
	)
	_refresh_gears()
	var buses: Array = ["Все группы"]
	for key in Model.BUS_KEYS:
		buses.append(Model.load_library().buses.get(key,key))
	var solo := _options(column,"Прослушивание",buses)
	solo.item_selected.connect(func(index: int): audio.set_bus_solo("" if index==0 else Model.BUS_KEYS[index-1]))
	var actions := HBoxContainer.new()
	column.add_child(actions)
	play=Button.new()
	play.name="AudioPlay"
	play.text="Включить звук"
	play.pressed.connect(func(): _play(paused))
	run_button=Button.new()
	run_button.name="AudioRun"
	run_button.text="Разгон и торможение"
	run_button.tooltip_text="12 секунд · запуск, разгон, сброс газа и торможение"
	run_button.pressed.connect(func():
		if demo: _end_demo()
		else: _start_demo()
	)
	for button in [play,run_button]:
		button.custom_minimum_size.y=44
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		actions.add_child(button)
	UI.segment(run_button,true,true)
	telemetry=UI.label("",14,UI.SECONDARY)
	column.add_child(telemetry)
	audio=Audio.new()
	add_child(audio)
	audio.set_paused(true)
	audio.configure(catalog[car_select.selected],copy_settings)
	popup_centered(Vector2i(640,620))

func _play(enabled: bool) -> void:
	paused=not enabled
	audio.set_paused(paused)
	_refresh_gears()
	play.text="Включить звук" if paused else "Пауза"

func _start_demo() -> void:
	if not demo:
		_manual=[gear,rpm.value,gas.value,speed.value,slip.value,braking.value,tyre_mode.selected]
		tyre_mode.select(0)
		tyre_mode.disabled=true
		for slider in [rpm,gas,speed,slip,braking]: slider.editable=false
	var car: Dictionary=catalog[car_select.selected]
	demo=Vehicle.new(car)
	demo_time=0.0
	demo_distance=0.0
	shift_remaining=0.0
	gear=1
	audio.stop_all()
	audio.configure(car,{})
	run_button.text="Остановить"
	_play(true)

func _end_demo() -> void:
	demo=null
	audio.stop_all()
	var motor: Dictionary=catalog[car_select.selected].powertrain
	gear=mini(_manual[0],int(motor.gears))
	var sliders := [rpm,gas,speed,slip,braking]
	for i in sliders.size():
		sliders[i].value=_manual[i+1]
		sliders[i].editable=true
	tyre_mode.select(_manual[6])
	tyre_mode.disabled=false
	_manual.clear()
	shift_remaining=0.0
	run_button.text="Разгон и торможение"
	telemetry.text=""
	_play(false)

func _advance_demo(dt: float) -> void:
	# Use the actual automatic gearbox at a repeatable road speed. Neither
	# the live vehicle nor the player's transmission settings are modified.
	demo_time+=dt
	var t := demo_time
	var v := minf(1.0,maxf(0,(t-.92)/6.7))
	var coast := smoothstep(7.46,8.52,t)
	var stopping := smoothstep(8.35,11.74,t)
	var velocity := (46.0*(1.34*v-.34*v*v)-3.4*coast)*(1.0-stopping)
	demo_distance+=velocity*dt
	demo.throttle=.96*smoothstep(.86,1.21,t)*(1.0-smoothstep(7.25,7.36,t))
	demo.step_gearbox(dt,velocity,velocity)
	gear=demo.gear
	speed.value=velocity*3.6
	gas.value=demo.throttle*100.0
	braking.value=71*smoothstep(8.3,8.82,t)*(1.0-smoothstep(11.25,11.77,t))
	slip.value=0.0
	rpm.value=lerpf(demo.powertrain.idle,demo.powertrain.redline,demo.rpm)
	run_button.text="Стоп  ·  %d с"%ceili(DEMO_LENGTH-t)
	_refresh_gears()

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
	shift_down.disabled=demo!=null or paused or motor.electric or gear<=1 or shift_remaining>0.0
	shift_up.disabled=demo!=null or paused or motor.electric or gear>=motor.gears or shift_remaining>0.0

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
	if paused or not is_instance_valid(audio) or audio._focus_suspended: return
	if demo:
		if demo_time>=DEMO_LENGTH:
			_end_demo()
			return
		_advance_demo(minf(dt,.1))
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
	if venue.selected!=0 and not frame.audio_room:
		frame.track={"theme":VENUES[venue.selected],"length":3000.0}
		frame.audio_arc=demo_distance if demo else 0.0
	if demo:
		frame.shift_flash=demo.shift_flash
		frame.power_cut=demo.power_cut
		if motor.electric: frame.regenKw=braking.value*smoothstep(1,22,speed.value)
	elif tyre_mode.selected==1:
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
