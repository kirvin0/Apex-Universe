extends "res://scripts/roam/world.gd"
## Deterministic test range. 13 parallel, 24 m wide lanes from z=0. Use a split
## at x=0 for left/right checks, or an isolated patch for mobility experiments.
const WIDTH := 24.
var lane := -1
var split := false
var from_z := 0.
var to_z := 275.
var incline := 0.
var depth_scale := 1.
var water_depth := .135
var under_water := Ground.BEACH
var wet_offset := 0.
var edge := .65

func _init() -> void:
	super()
	for i in Ground.NAME.size():
		launch_sites.append({"name":Ground.NAME[i],"point":Vector2(WIDTH*i,-12.),"yaw":0.0})

func base_height(p: Vector2) -> float:
	var u := clampf(p.y-from_z,0.,to_z-from_z)
	return incline*(u-.5+.5*exp(-2.*u))

func base_material(p: Vector2, patch: Ground.Patch) -> void:
	var number := clampi(roundi(p.x/WIDTH),0,Ground.NAME.size()-1) if lane<0 else lane
	var mix := smoothstep(-edge,edge,minf(p.y-from_z,to_z-p.y))
	if split:mix*=smoothstep(-.4,.4,-p.x)
	var water := mix*water_depth if number==Ground.WATER else 0.
	patch.material(Ground.ROAD,under_water if number==Ground.WATER else number,mix,wet_offset,depth_scale,water)
