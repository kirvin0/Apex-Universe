extends RefCounted
## Physical and visual verge layout. Stations and signed offsets in metres.
## Keep this resource independent of the scene tree and rendering assets.
const Ground = preload("res://scripts/roam/ground.gd")
const RUNOFFS := [[424, 478, 1], [653, 693, -1], [863, 910, 1], [1414, 1470, 1], [1766, 1826, -1], [2380, 2426, -1]]

static func trap_width(station: float, start: int, finish: int) -> float:
	return 2.59 * maxf(0.0, sin(PI * (station-start) / float(finish-start))) ** .72


# The wheel effects use the same tapered outline and side as the visible trap.
static func on_gravel(station: float, lateral: float) -> bool:
	if absf(lateral) < 9.57 or absf(lateral) > 12.16: return false
	for zone in RUNOFFS:
		var start: int = zone[0]
		var finish: int = zone[1]-posmod(zone[1]-start, 2)
		if station < start or station > finish or lateral * zone[2] <= 0.0: continue
		var s := start + floori((station-start)*.5)*2
		var width := lerpf(trap_width(s, start, finish), trap_width(mini(s+2, finish), start, finish), (station-s)*.5)
		return absf(lateral) >= 12.16-width
	return false


static func verge(id:String, theme:String, station:float, lateral:float, height:float) -> int:
	match id:
		"apex-park": return Ground.GRAVEL if on_gravel(station,lateral) else Ground.GRASS
		"port-aurora": return Ground.CONCRETE
		"sierra-alta":
			var offset := absf(lateral)
			return Ground.GRASS if offset>=7.8 and offset<12.3 and height<80. else Ground.GRAVEL
		"drag-strip": return Ground.DIRT
	return Ground.GRASS if theme=="park" else Ground.GRAVEL

# Non-deformable circuit aprons, unlike the volumetric terrain in the Valley.
# Blend across the actual tread width, including a partial kerb contact.
static func sample(patch:Ground.Patch, track, index:int, station:float, lateral:float, width:float, offroad:float) -> void:
	var edge:float=absf(lateral)-track.half_width
	var half:=maxf(.04,width*.5)
	if edge<=-half:
		if patch.secondary!=Ground.ROAD or patch.primary!=Ground.ROAD:
			patch.material(Ground.ROAD,Ground.ROAD,0.,0.,0.,0.)
		return
	var outer:=Ground.GRASS
	var kerb:=0.
	if track is NativeTrack:
		if index>=0 and index<track.radius.size() and track.radius[index]<=250.:
			kerb=track.kerb_width
		outer=verge(track.id,track.theme,station,lateral,patch.height)
	var outside:=smoothstep(-half,half,edge)
	var shoulder:=smoothstep(kerb-half,kerb+half,edge)
	if shoulder<=0.:
		patch.material(Ground.ROAD,Ground.CONCRETE,outside,0.,0.,0.)
	else:
		patch.material(Ground.CONCRETE if kerb>0. else Ground.ROAD,outer,shoulder,0.,0.,0.)
		# Tread can recover part of the grip lost on a loose verge. It
		# cannot improve a dry kerb or give either axis extra asphalt grip.
		if outer>=Ground.GRAVEL:
			patch.grip=patch.grip.lerp(Vector2.ONE,clampf(offroad,0.,1.)*.35*shoulder)
