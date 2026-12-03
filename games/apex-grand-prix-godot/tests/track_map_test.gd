extends SceneTree

const TrackMap = preload("res://scripts/presentation/track_map.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failures += 1

func point_at(track: NativeTrack, distance: float) -> Vector2:
	var frame := track.at(distance)
	return Vector2(frame.x,frame.z)

func run() -> void:
	var map := TrackMap.new()
	root.add_child(map)
	map.size = Vector2(257,143)
	var drag: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/drag-strip.json"))
	var track := NativeTrack.new(drag)
	map.configure(drag,[])
	check(map.start_point.is_equal_approx(point_at(track,track.drag_start_s)),"Drag map should show the staging line rather than sample zero")
	check(map.finish_point.is_equal_approx(point_at(track,track.drag_start_s+402.336)),"Drag map should show the fractional quarter-mile finish")
	check(map.drag_leg[0] == map.start_point and map.drag_leg[-1] == map.finish_point,"Highlighted leg must connect start and finish")
	check(map.points[-1].is_equal_approx(point_at(track,float(drag.renderLength))) and map.extent.y < 1,"Visible staging/braking lane must not include the sampled service loop")
	map.configure(drag,[],null,201.168)
	check(map.finish_point.is_equal_approx(point_at(track,track.drag_start_s+201.168)),"A custom race distance must move the finish")
	for id: String in ["apex-park","sierra-alta","port-aurora"]:
		var circuit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/%s.json" % id))
		map.configure(circuit,[])
		check(map.drag_leg.is_empty() and map.points[-1] == map.points[0] and map.start_point == map.finish_point,"Circuit map must retain a closed route and a single start/finish: " + id)
	map.configure({},[])
	check(map.points.is_empty() and map.drag_leg.is_empty(),"Empty track data must clear the previous route")
	print("TRACK MAP: 9 checks, %d failures" % failures)
	quit(0 if failures == 0 else 1)
