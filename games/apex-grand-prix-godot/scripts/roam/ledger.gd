extends RefCounted
## Only aggregate native data is serialized. No route state, unclaimed payouts,
## spawns, terrain buffers or grant commands survive loading a save file.
const Tuning=preload("res://scripts/domain/native_tuning.gd")
const Programs=preload("res://scripts/domain/native_programs.gd")
const JOBS:=["night","pit","range","forest"]
const MEMORY:=12
const RECENT:=4

static func normalize(value)->Dictionary:
	var raw:Dictionary=value if value is Dictionary else {}
	var out:={"version":1,"found":raw.get("found") is bool and raw.found,"wins":{},"recent":[],"districts":[]}
	out.signal_found=raw.get("signal_found") is bool and raw.signal_found
	out.tour=preload("res://scripts/roam/tour_log.gd").clean(raw.get("tour"))
	for key in ["generation","credits","xp","chains","longest","best","changes"]:
		out[key]=Programs.integer(raw.get(key),1.e12)
	for key in ["metres","sliding","seconds"]:
		out[key]=clampf(Tuning.number(raw.get(key)),0.,1.e12)
	if raw.get("wins") is Dictionary:
		for id in JOBS:
			for tag in [id,id+"+"]:
				var n:=Programs.integer(raw.wins.get(tag))
				if n>0:out.wins[tag]=n
	if raw.get("recent") is Array:
		for id in raw.recent.slice(-RECENT):
			if id is String and id in JOBS:out.recent.append(id)
	if raw.get("districts") is Array:
		for code in raw.districts.slice(-MEMORY):
			if not code is Array:continue
			var places:=[]
			for block in code.slice(0,16):
				if (block is float or block is int) and block>=0 and block<4096 and int(block) not in places:places.append(int(block))
			if not places.is_empty():out.districts.append(places)
	return out

static func read(data:Dictionary)->Dictionary:
	return normalize(data.get("native",{}).get("valley",null))
