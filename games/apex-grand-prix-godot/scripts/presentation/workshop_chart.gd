extends Control

const SURFACE = preload("res://scripts/presentation/ui.gd").PANEL
const PLOT = Color("e6ebf2")
const HAIRLINE = Color("d7dce5")
const GRID = Color("dce2ec")
const PAPER = Color("111321")
const MUTED = Color("505970")
const SAND = Color("143bfb")
const BLUE = Color("087775")
const AXIS_FONT_SIZE = 12
const LEGEND_FONT_SIZE = 13

var follow_samples := false
var rolling := false
var _time_start := 0.0

var _title := ""
var _unit := ""
var _series: Array[Dictionary] = []
var _readings: Array[Dictionary] = []
var _segments: Array = []
var _duration := 1.0
var _time_end := 1.0
var _value_axis := Vector3.ZERO
var _pointer := Vector2.INF
var _frame := StyleBoxFlat.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	clip_contents = true
	_frame.bg_color = SURFACE
	_frame.border_color = HAIRLINE
	_frame.set_border_width_all(1)
	_frame.set_corner_radius_all(5)
	mouse_exited.connect(_clear_pointer)
	resized.connect(queue_redraw)
	theme_changed.connect(queue_redraw)


func configure(title: String, unit: String, series: Array, duration: float) -> void:
	_title = title
	_unit = unit
	_duration = maxf(duration, 0.001) if is_finite(duration) else 1.0
	_series.clear()
	for definition in series:
		if not definition is Dictionary or not definition.has("key"):
			continue
		var key := str(definition.key)
		_series.append({
			"key": key,
			"label": str(definition.get("label", key)),
			"color": definition.get("color", SAND if _series.is_empty() else BLUE),
			"scale": definition.get("scale", 1.0),
			"step": definition.get("step", false),
		})
		if _series.size() == 2:
			break
	_clear_pointer()
	set_samples([])


func set_samples(samples: Array) -> void:
	_readings.clear()
	var latest := 0.0
	var minimum := INF
	var maximum := -INF
	var previous_time := 0.0
	var needs_sort := false
	for raw in samples:
		if not raw is Dictionary or not _finite(raw.get("t")) or raw.t < 0:
			continue
		var time := float(raw.t)
		latest = maxf(latest,time)
		var reading := {"t": time}
		needs_sort = needs_sort or time < previous_time
		previous_time = time
		for series in _series:
			var value: Variant = raw.get(series.key)
			if not _finite(value):
				continue
			var scaled := float(value) * float(series.scale)
			if not is_finite(scaled):
				continue
			reading[series.key] = scaled
			minimum = minf(minimum, scaled)
			maximum = maxf(maximum, scaled)
		_readings.append(reading)
	if needs_sort:
		_readings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.t < b.t)
	_time_end = maxf(_duration,latest)
	_time_start = 0.0
	if rolling:
		_time_start = maxf(0.0,latest-_duration)
		_time_end = maxf(latest,minf(5.0,_duration))
	elif follow_samples:
		var window := maxf(15.0,ceilf(latest / 15.0) * 15.0)
		_time_end = clampf(window,latest,_time_end)

	_segments.clear()
	for series in _series:
		_segments.append(_build_segments(series.key))
	_value_axis = _axis_for(minimum, maximum) if minimum != INF else Vector3.ZERO
	if minimum >= 0.0:
		_value_axis.x = maxf(0.0,_value_axis.x)
	if _unit == "%" and maximum <= 100.0:
		_value_axis.y = minf(100.0,_value_axis.y)
	if minimum!=INF and _series.size()==1 and _series[0].step:
		_value_axis = Vector3(1,maxf(2,ceilf(maximum)),1)
	queue_redraw()


func _build_segments(key: String) -> Array[PackedVector2Array]:
	var segments: Array[PackedVector2Array] = []
	var segment := PackedVector2Array()
	for reading in _readings:
		if reading.has(key):
			segment.append(Vector2(reading.t, reading[key]))
		elif not segment.is_empty():
			segments.append(segment)
			segment = PackedVector2Array()
	if not segment.is_empty():
		segments.append(segment)
	return segments


static func _finite(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _axis_for(minimum: float, maximum: float) -> Vector3:
	var span := maximum - minimum
	var padding := span * 0.06
	if is_zero_approx(span):
		padding = maxf(absf(minimum) * 0.05, 0.1)
	var low := minimum - padding
	var high := maximum + padding
	var target_step := maxf(0.001, (high - low) / 4.0)
	var magnitude := pow(10.0, floorf(log(target_step) / log(10.0)))
	for multiplier in [1.0, 2.0, 2.5, 5.0, 10.0]:
		var step := magnitude * float(multiplier)
		if step >= target_step:
			return Vector3(floorf(low / step) * step, ceilf(high / step) * step, step)
	return Vector3(low, high, target_step)


func _draw() -> void:
	draw_style_box(_frame, Rect2(Vector2.ZERO, size))
	if size.x < 140 or size.y < 105:
		return
	var font := get_theme_default_font()
	var unit_width := font.get_string_size(_unit, HORIZONTAL_ALIGNMENT_LEFT, -1, AXIS_FONT_SIZE).x
	var title_width := size.x - 30 - (unit_width + 12.0 if not _unit.is_empty() else 0.0)
	draw_string(font, Vector2(15, 26), _title, HORIZONTAL_ALIGNMENT_LEFT, title_width, 18, PAPER)
	draw_string(font, Vector2(size.x - unit_width - 15, 25), _unit, HORIZONTAL_ALIGNMENT_LEFT, -1, AXIS_FONT_SIZE, MUTED)

	var show_legend: bool = _series.size() > 1 or (not _series.is_empty() and _series[0].label != _title)
	if show_legend:
		var slot_width := (size.x - 30.0) / _series.size()
		for index in _series.size():
			var series := _series[index]
			var left := 15.0 + slot_width * index
			draw_line(Vector2(left, 44), Vector2(left + 13, 44), series.color, 2, true)
			draw_string(font, Vector2(left + 20, 48), series.label, HORIZONTAL_ALIGNMENT_LEFT, slot_width - 23, LEGEND_FONT_SIZE, MUTED)

	var left_pad := 43.0
	if _value_axis.z > 0:
		for edge in [_value_axis.x, _value_axis.y]:
			var text := _axis_number(edge, _value_axis.z)
			left_pad = maxf(left_pad, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, AXIS_FONT_SIZE).x + 22.0)
	var top := 62.0 if show_legend else 42.0
	var area := Rect2(left_pad, top, maxf(1.0, size.x - left_pad - 23.0), maxf(1.0, size.y - top - 29.0))
	_draw_grid(font, area)
	if _value_axis.z <= 0:
		draw_string(font, Vector2(area.position.x, area.get_center().y + 5), "Ожидание замеров", HORIZONTAL_ALIGNMENT_CENTER, area.size.x, 14, MUTED)
		return

	for index in _series.size():
		var series := _series[index]
		for segment in _segments[index]:
			_draw_segment(area, segment, series.color, series.step)
	if area.has_point(_pointer):
		_draw_hover(font, area)


func _draw_grid(font: Font, area: Rect2) -> void:
	draw_rect(area, PLOT)
	var rows := roundi((_value_axis.y - _value_axis.x) / _value_axis.z) if _value_axis.z > 0 else 4
	for index in (rows + 1):
		var y := area.end.y - area.size.y * index / rows
		var tone := HAIRLINE if index == 0 else GRID
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), tone)
		if _value_axis.z > 0:
			var text := _axis_number(_value_axis.x + _value_axis.z * index, _value_axis.z)
			draw_string(font, Vector2(4, y + 4), text, HORIZONTAL_ALIGNMENT_RIGHT, area.position.x - 12.0, AXIS_FONT_SIZE, MUTED)

	var columns := clampi(roundi(area.size.x / 90.0), 2, 8)
	var seconds := (_time_end-_time_start) / columns
	for index in (columns + 1):
		var x := area.position.x + area.size.x * index / columns
		draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), HAIRLINE if index == 0 else GRID)
		var text := "%s с" % _axis_number(_time_start+seconds*index, .1 if rolling else seconds)
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, AXIS_FONT_SIZE).x
		var left := clampf(x - width * 0.5, 8.0, size.x - width - 8.0)
		draw_string(font, Vector2(left, area.end.y + 18), text, HORIZONTAL_ALIGNMENT_LEFT, -1, AXIS_FONT_SIZE, MUTED)


func _draw_segment(area: Rect2, segment: PackedVector2Array, color: Color, step: bool) -> void:
	if segment.size() == 1:
		draw_circle(_screen_point(area, segment[0]), 2.6, color, true, -1, true)
		return
	var points := PackedVector2Array()
	for point in segment:
		var position := _screen_point(area, point)
		if step and not points.is_empty():
			points.append(Vector2(position.x, points[-1].y))
		points.append(position)
	draw_polyline(points, color, 1.9, true)
	if rolling:
		draw_circle(points[-1],5.5,Color(color,.20),true,-1,true)
		draw_circle(points[-1],2.7,color,true,-1,true)


func _screen_point(area: Rect2, reading: Vector2) -> Vector2:
	var x := area.position.x + area.size.x * inverse_lerp(_time_start,_time_end,reading.x)
	var y := area.end.y - area.size.y * inverse_lerp(_value_axis.x, _value_axis.y, reading.y)
	return Vector2(x, y)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_pointer = event.position
		queue_redraw()


func _clear_pointer() -> void:
	_pointer = Vector2.INF
	queue_redraw()


func _nearest_reading(time: float) -> Dictionary:
	var low := 0
	var high := _readings.size()
	while low < high:
		var index := (low + high) >> 1
		if _readings[index].t <= time:
			low = index + 1
		else:
			high = index
	var before := _readings[maxi(0, low - 1)]
	var after := _readings[mini(low, _readings.size() - 1)]
	return before if time - before.t <= after.t - time else after


func _draw_hover(font: Font, area: Rect2) -> void:
	var time := lerpf(_time_start,_time_end,(_pointer.x-area.position.x)/area.size.x)
	var reading := _nearest_reading(time)
	var x := area.position.x + area.size.x * inverse_lerp(_time_start,_time_end,float(reading.t))
	draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), MUTED)
	var rows := ["%s с" % _number(reading.t, 2)]
	var colors := [MUTED]
	for series in _series:
		colors.append(series.color)
		if reading.has(series.key):
			var value: float = reading[series.key]
			var text := _number(value, 2) if _unit.is_empty() else "%s %s" % [_number(value, 2), _unit]
			rows.append("%s  %s" % [series.label, text])
			draw_circle(_screen_point(area, Vector2(reading.t, value)), 3.3, series.color, true, -1, true)
		else:
			rows.append("%s  —" % series.label)
	var width := 0.0
	for row in rows:
		width = maxf(width, font.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, LEGEND_FONT_SIZE).x + 20)
	width = minf(width, area.size.x - 8)
	var left := x + 10.0 if x + 10.0 + width <= area.end.x else x - 10.0 - width
	var tooltip := Rect2(clampf(left, area.position.x + 4, area.end.x - width), area.position.y + 6, width, 15 + rows.size() * 18)
	draw_style_box(_frame, tooltip)
	for index in rows.size():
		draw_string(font, tooltip.position + Vector2(10, 18 + index * 18), rows[index], HORIZONTAL_ALIGNMENT_LEFT, width - 20, LEGEND_FONT_SIZE, colors[index])


static func _axis_number(value: float, step: float) -> String:
	for precision in range(3):
		var scaled := step * pow(10.0, precision)
		if is_equal_approx(scaled, roundf(scaled)):
			return _number(value, precision)
	return _number(value, 3)


static func _number(value: float, precision: int) -> String:
	var text := String.num(value, precision)
	if text.contains("."):
		text = text.rstrip("0").trim_suffix(".")
	return text.replace(".", ",")
