extends RefCounted
## The sections come from the same survey as the underside beams and
## their bearings in courts.bsv. Measured from the north edge at 1 m.
const START := 1194
const END := 1256
const ROAD := "res://data/blackstone_p2.json"
static var _samples:Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROAD))

static func valid()->bool:
	for x in ["-1387","-1358"]:
		var levels:Array = _samples.get(x,[])
		if levels.size()!=END-START+1 or not is_equal_approx(levels[-1],30.8):
			return false
	return true

static func height(x:float,z:float)->float:
	var levels:Array = _samples[str(int(x))]
	var index:=clampf(z-START,0.,END-START)
	return lerpf(levels[floori(index)],levels[ceili(index)],index-floorf(index))
