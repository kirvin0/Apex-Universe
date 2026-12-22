extends HBoxContainer

const UI = preload("res://scripts/presentation/ui.gd")
const Radio = preload("res://scripts/audio/car_radio.gd")
var picker: OptionButton
var receiver: Radio
var title: Label
var listen: Button
var skip: Button

func build(radio: Radio, selector: OptionButton=null) -> void:
	picker = selector
	receiver = radio
	add_theme_constant_override("separation",8)
	title = UI.label("",18,UI.TEXT)
	title.name = "RadioTitle"
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(title)
	listen = UI.button("Слушать",_toggle)
	listen.name = "RadioPreview"
	skip = UI.button("Далее",_skip)
	skip.name = "RadioNext"
	skip.tooltip_text = "Следующий трек"
	for button in [listen,skip]:
		button.custom_minimum_size = Vector2(118,44)
		button.add_theme_font_size_override("font_size",18)
		add_child(button)
	receiver.changed.connect(_refresh)
	_refresh()

func _toggle() -> void:
	receiver.set_preview(not receiver.preview)

func _skip() -> void:
	receiver.next_track()
	if not receiver.driving: receiver.set_preview(true)

func _refresh() -> void:
	title.text = receiver.title()
	if is_instance_valid(picker):
		picker.select(receiver.station)
		picker.disabled = not receiver.can_tune()
	if not receiver.can_tune():
		title.text = ("Автоэфир" if receiver.air.automatic else "Эфир ведущего")+"  ·  "+title.text

	listen.visible = not receiver.driving
	listen.text = "Остановить" if receiver.preview else "Слушать"
	listen.disabled = receiver.station==0 or receiver.settings.master<=0. or receiver.settings.radio<=0.
	skip.disabled = receiver.station==0 or not receiver.can_tune()

func _exit_tree() -> void:
	if is_instance_valid(receiver):
		receiver.changed.disconnect(_refresh)
		receiver.set_preview(false)
