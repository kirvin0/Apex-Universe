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
var rpm: HSlider
var gas: HSlider
var speed: HSlider
var slip: HSlider
var braking: HSlider
var telemetry: Label
var paused := true
var redraw := 0.0

func open(cars: Array, settings: Dictionary) -> void:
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
	rpm=_slider(column,"Обороты",10500,1200,"об/мин")
	gas=_slider(column,"Газ",100,25,"%")
	speed=_slider(column,"Скорость",350,35,"км/ч")
	slip=_slider(column,"Скольжение",100,0,"%")
	braking=_slider(column,"Тормоз",100,0,"%")
	var buses: Array = ["Все группы"]
	for key in Model.BUS_KEYS:
		buses.append(Model.load_library().buses.get(key,key))
	var solo := _options(column,"Прослушивание",buses)
	solo.item_selected.connect(func(index: int): audio.set_bus_solo("" if index==0 else Model.BUS_KEYS[index-1]))
	var play := Button.new()
	play.text="Включить звук"
	play.custom_minimum_size.y=44
	column.add_child(play)
	play.pressed.connect(func():
		paused=not paused
		audio.set_paused(paused)
		play.text="Включить звук" if paused else "Пауза"
	)
	telemetry=Label.new()
	telemetry.add_theme_font_size_override("font_size",14)
	column.add_child(telemetry)
	audio=Audio.new()
	add_child(audio)
	audio.set_paused(true)
	audio.configure(catalog[car_select.selected],copy_settings)
	popup_centered(Vector2i(610,560))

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
	var rpm_value := clampf(rpm.value,float(motor.idle),float(motor.redline))
	audio.apply_camera(["chase","cockpit","hood","chase"][camera_select.selected])
	var frame := {"actualRpm":rpm_value,"throttle":gas.value*.01,
		"speedKmh":speed.value,"off_track":float(surface_select.selected),"contact":[1.0,1.0],
		"kap_f":slip.value*.007,"kap_r":slip.value*.008,"brake":braking.value*.01,
		"audio_room":camera_select.selected==3,"dt":dt,"powertrain":motor}
	audio.update_bench(frame,car)
	redraw+=dt
	if redraw>=.22:
		redraw=0
		var monitor_car := frame.duplicate()
		monitor_car.spec=car
		monitor_car.speed=speed.value/3.6
		telemetry.text=audio.diagnostics(monitor_car)
