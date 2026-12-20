extends RefCounted
## Frame pacing and optional shadow budget. They never change simulation, visibility of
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

static func uses_metal() -> bool:
	return OS.has_feature("macos") and DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_driver_name() == "metal"

static func engine_cap(fps: int, vsync: bool, refresh_hz: float, metal: bool) -> int:
	# Metal already paces presentation on a synchronized display. An extra
	# sleep at the same rate alternates short and long frames around 16.67 ms.
	if metal and vsync and fps > 0 and absf(refresh_hz - fps) < .5:
		return 0
	return fps

static func apply_frame_limit(fps: int) -> void:
	if not uses_metal():
		Engine.max_fps = fps
		return
	var vsync := DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_ENABLED
	var refresh := DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())
	Engine.max_fps = engine_cap(fps, vsync, refresh, true)

# On Windows Compatibility a blocking swap can cost another refresh on
# every late frame. A 60 Hz engine cap on a 75 Hz display also has no
# evenly spaced retraces. In Auto use the selected game clock during that
# race, and restore normal presentation when returning to the paddock.
static func supports_race_pacing() -> bool:
	return OS.has_feature("windows") and DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() in ["gl_compatibility","forward_plus"]

static func auto_pacing(fps: int, refresh: float) -> bool:
	if fps <= 0 or not is_finite(refresh) or refresh <= fps + .5: return false
	return absf(refresh - roundf(refresh / fps) * fps) > .5

var saved_sync := -1
var watch_swap := false
var late_time := 0.0
var measured_time := 0.0
var late_limit := 0.0

func configure_pacing(settings: Dictionary) -> void:
	if not supports_race_pacing(): return
	watch_swap = false
	measured_time = 0.0
	late_time = 0.0
	var enabled := bool(settings.get("vsync",true))
	var fps := int(settings.get("fps",60))
	var refresh := DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())
	var automatic: bool = enabled and settings.get("sync_mode","auto") == "auto" and fps > 0 and refresh > 0.0
	var normal := DisplayServer.VSYNC_ENABLED if enabled else DisplayServer.VSYNC_DISABLED
	var release := automatic and auto_pacing(fps,refresh)
	saved_sync = normal
	if automatic and not release:
		late_limit = 1.30 / minf(float(fps),refresh)
		watch_swap = true
	var requested := DisplayServer.VSYNC_DISABLED if release else normal
	if DisplayServer.window_get_vsync_mode() != requested:
		DisplayServer.window_set_vsync_mode(requested)

func observe_swap(delta: float) -> void:
	if not watch_swap or delta <= 0.0 or delta > .15: return
	measured_time += delta
	if delta > late_limit: late_time += delta
	if measured_time < 2.5: return
	# At most one transition per stint, never oscillate at a threshold.
	if late_time > .7 * measured_time:
		watch_swap = false
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	measured_time = 0.0
	late_time = 0.0

func restore_pacing() -> void:
	watch_swap = false
	if saved_sync < 0: return
	if DisplayServer.window_get_vsync_mode() != saved_sync:
		DisplayServer.window_set_vsync_mode(saved_sync as DisplayServer.VSyncMode)
	saved_sync = -1

func viewport_level(adaptive: bool) -> int:
	# Reallocating Metal render targets or changing MSAA mid-lap can trigger
	# synchronous pipeline compilation. Adapt distant shadows and props only.
	return level if adaptive and not uses_metal() else 0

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

func distance(quality: String, pinned:=false) -> float:
	var normal:=175.0 if quality=="cinematic" else (105.0 if quality=="high" else 52.0)
	return normal if pinned else maxf(24.0,normal * float(DISTANCE[level]))

func shadow_mode(quality: String, pinned:=false) -> int:
	return DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if quality=="cinematic" and (pinned or level<2) else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
