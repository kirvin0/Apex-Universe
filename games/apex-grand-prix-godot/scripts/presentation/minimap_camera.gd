extends RefCounted
## Screen-up direction and metres in view. Simulation and planning maps
## never inherit this presentation state. Bearings are clockwise from -Z.
const CORNERS := ["auto","top_right","bottom_left","bottom_right"]
var rotating := true
var automatic := true
var heading := 0.
var zoom_out := 0.
var last := Vector2.INF
var _reversing := false
var _turn_sign := 1.

func preferences(settings:Dictionary) -> void:
	rotating = settings.get("map_rotate",true) != false
	automatic = settings.get("map_zoom",true) != false
	if not rotating:heading=0.
	if not automatic:zoom_out=0.

func advance(at:Vector2, nose:float, velocity:Vector2, dt:float) -> void:
	var fresh := not last.is_finite() or last.distance_squared_to(at)>80.*80.
	last=at
	var speed := velocity.length()
	# Keep the parking view steady. Open up progressively from 10 to 200 km/h.
	var wide := smoothstep(2.8,56.,speed) if automatic else 0.
	var step := clampf(dt,0.,.1)
	var response := 2.45 if wide>zoom_out else 3.25
	zoom_out = wide if fresh else lerpf(zoom_out,wide,1.-exp(-step*response))
	if absf(zoom_out-wide)<.0001:zoom_out=wide
	if not rotating:return
	# At parking speeds wheel slip and small corrections can flip velocity
	# across zero. Hold the last reliable course until the car moves again.
	if fresh:
		heading=nose
		_reversing=false
	if speed<.8:return
	var longitudinal := velocity.dot(Vector2.UP.rotated(nose))
	if longitudinal>1.1:_reversing=false
	elif longitudinal< -1.6:_reversing=true
	var course := nose + (PI if _reversing else 0.)
	course += angle_difference(course,atan2(velocity.x,-velocity.y))*smoothstep(1.6,6.,speed)
	if fresh:
		heading=course
		return
	var turn := angle_difference(heading,course)
	if absf(turn)>PI-.07:turn=absf(turn)*_turn_sign
	elif absf(turn)>.02:_turn_sign=signf(turn)
	# Settle without overshoot, and cap the swing when switching to reverse.
	var limit := step*4.2
	heading=wrapf(heading+clampf(turn*(1.-exp(-step*7.8)),-limit,limit),-PI,PI)

func projection(center:Vector2, anchor:Vector2, pixels_per_metre:float) -> Transform2D:
	var view:=Transform2D(-heading,Vector2.ZERO).scaled(Vector2.ONE*pixels_per_metre)
	view.origin=anchor-view.basis_xform(center)
	return view

static func edge_point(offset:Vector2, half_size:Vector2, margin:float) -> Vector2:
	var room:=(half_size-Vector2.ONE*margin).max(Vector2.ONE)
	var ratio:=offset.abs()/room
	return half_size+offset/maxf(1.,maxf(ratio.x,ratio.y))
