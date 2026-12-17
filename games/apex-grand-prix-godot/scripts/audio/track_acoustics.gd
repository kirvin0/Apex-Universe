extends RefCounted
## Sound at a circuit, including the first reflections of live car audio.
## Forest, sea and high-altitude wind remain independent of the vehicle buses.
const Sound = preload("res://scripts/audio/race_sound.gd")
# Short and long wall returns in ms, followed by room size and damping.
const SPACES := {
	"park": Vector4(38,76,.32,.71),
	"drag": Vector4(25,57,.23,.63),
	"harbor": Vector4(47,102,.44,.47),
	"mountain": Vector4(129,247,.71,.64),
	"valley": Vector4(23,61,.38,.68),
	"garage": Vector4(11,24,.21,.57)
}
var group := AudioStreamPlayer.new()
var taps := AudioEffectDelay.new()
var room: AudioEffectReverb
var circuit := ""
var crowd := 0.0
var launch := 0.0
var landscape := Vector3.ZERO
var _previous_state := ""
var _strength := 0.0
var _gain := 0.0
var _closed := false

func install(parent: Node, bus: StringName, track_index: int, reverb: AudioEffectReverb) -> void:
	room=reverb
	group.bus=bus
	group.volume_db=-80.0
	parent.add_child(group)
	taps.dry=1.0
	taps.tap1_level_db=-80.0
	taps.tap2_level_db=-80.0
	taps.feedback_active=false
	AudioServer.add_bus_effect(track_index,taps,0)

func prepare(theme: String) -> void:
	if theme==circuit: return
	stop()
	circuit=theme
	var space: Vector4=SPACES.get(theme,SPACES.park)
	taps.tap1_delay_ms=space.x
	taps.tap2_delay_ms=space.y
	room.room_size=space.z
	room.damping=space.w
	if theme=="park": group.stream=Sound.clip("stands")
	elif theme=="drag": group.stream=Sound.clip("staging")
	else: group.stream=null

static func stands(arc: float) -> float:
	# Two groups of grandstand-spectator-bodies in APEX Park (metres
	# along the centreline), separated by a gap across the pit exit.
	var main := smoothstep(-78,56,arc)*(1.0-smoothstep(183,263,arc))
	var east := smoothstep(161,247,arc)*(1.0-smoothstep(347,471,arc))
	return maxf(main,east*.86)

func update(theme: String, arc: float, length: float, speed: float, curvature: float,
		state: String, stage: float, perspective: float, enabled: bool, dt: float) -> void:
	prepare(theme)
	var near := arc-length if arc>length*.5 else arc
	var distance := absf(near)
	var at_grid := 1.0-smoothstep(42,210,distance)
	crowd=stands(near) if theme=="park" else 0.0
	if _previous_state=="countdown" and state=="racing": launch=1.0
	_previous_state=state
	launch*=exp(-dt*.47)
	var target := 0.0
	var send := 0.0
	match theme:
		"park":
			var cheer := .12+.21*smoothstep(3,37,speed)+.31*launch
			target=crowd*cheer
			send=.024+.14*maxf(crowd,at_grid)
		"drag":
			target=.17*(.10+.90*at_grid)/(1.0+.018*speed)
			send=.025+.12*at_grid
		"mountain":
			send=.058+.105*curvature
		"harbor":
			send=.091+.061*curvature
		"valley":
			# Mountain face, nearby industrial sheds and a real tunnel roof.
			send=.029+.049*landscape.x+.079*landscape.y+.286*landscape.z
			room.room_size=lerpf(room.room_size,.32+.33*landscape.x+.23*landscape.z,1.-exp(-dt*5.))
			room.damping=lerpf(room.damping,.72-.37*landscape.z-.12*landscape.y,1.-exp(-dt*6.))
		"garage":
			send=.18
	_strength=lerpf(_strength,send*perspective,1.0-exp(-dt*5.0))
	taps.tap1_level_db=linear_to_db(maxf(.0001,_strength*.78))
	taps.tap2_level_db=linear_to_db(maxf(.0001,_strength*.46))
	taps.tap1_pan=-stage*.67
	taps.tap2_pan=stage*.73
	room.wet=_strength*.79
	var level := target*perspective if enabled else 0.0
	_gain=lerpf(_gain,level,1.0-exp(-dt*5.5))
	if group.stream and level>.001 and not group.playing and not _closed:
		group.play()
	if level<=.001 and _gain<.001 and group.playing: group.stop()
	group.volume_db=linear_to_db(maxf(.0001,_gain))

func suspend(value: bool) -> void:
	_closed=value
	group.stream_paused=value

func stop() -> void:
	group.stop()
	_gain=0.0
	_strength=0.0
	crowd=0.0
	launch=0.0
	_previous_state=""
	taps.tap1_level_db=-80.0
	taps.tap2_level_db=-80.0
	if room: room.wet=0.0
