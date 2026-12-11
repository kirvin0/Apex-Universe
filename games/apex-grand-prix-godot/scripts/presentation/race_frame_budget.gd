extends RefCounted
## Optional shadow-distance budget. It never changes simulation, visibility of
## race information, mirrors, AA, or the user's saved graphic preset.
const MIN_RAISE_SECONDS := 1.8
const MIN_RECOVER_SECONDS := 5.0
const PRESSURE := [0.018,0.0305,0.044]
const RECOVER := [0.0172,0.0285,0.039]
const DISTANCE := [1.0,.65,.48,.34]
var pressure_thresholds: Array = PRESSURE.duplicate()
var recovery_thresholds: Array = RECOVER.duplicate()
var target_interval_ratio := 1.0
var frame_ms := 16.666
var level := 0
var demand := 0
var dwell := 0.0

func reset() -> bool:
	var changed := level != 0
	level=0
	demand=0
	dwell=0.0
	frame_ms=16.666
	return changed

# Frame intervals include the deliberate engine limiter wait. Keep real elapsed
# time for dwell, but compare to the selected frame budget on a capped display.
func set_fps_limit(fps: int) -> void:
	target_interval_ratio = 60.0 / fps if fps > 0 and fps < 60 else 1.0

func configure_thresholds(pressure: Array, recovery: Array) -> void:
	if pressure.size() != 3 or recovery.size() != 3:
		return
	pressure_thresholds = pressure.duplicate()
	recovery_thresholds = recovery.duplicate()

func restore_default_thresholds() -> void:
	configure_thresholds(PRESSURE, RECOVER)

func tick(delta: float, enabled: bool) -> bool:
	if not enabled: return reset() if level != 0 or demand != 0 else false
	if not is_finite(delta) or delta<=0.0: return false
	var dt:=minf(delta,.10)
	frame_ms=lerpf(frame_ms,dt*1000.0,1.0-exp(-1.6*dt))
	var next:=level
	if level<3 and frame_ms>float(pressure_thresholds[level])*1000.0*target_interval_ratio:
		next=level+1
	elif level>0 and frame_ms<float(recovery_thresholds[level-1])*1000.0*target_interval_ratio:
		next=level-1
	if next==level:
		dwell=0.0
		demand=level
		return false
	if next!=demand:
		dwell=0.0
		demand=next
	dwell+=dt
	if dwell < (MIN_RAISE_SECONDS if next>level else MIN_RECOVER_SECONDS): return false
	level=next
	demand=level
	dwell=0.0
	return true

func distance(quality: String) -> float:
	var normal:=175.0 if quality=="cinematic" else (105.0 if quality=="high" else 52.0)
	return maxf(24.0,normal * float(DISTANCE[level]))

func shadow_mode(quality: String) -> int:
	return DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if quality=="cinematic" and level<2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
