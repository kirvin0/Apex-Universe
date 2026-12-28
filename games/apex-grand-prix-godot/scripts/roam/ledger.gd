extends RefCounted
## Save totals and the visible layer on each vehicle. No route state, unclaimed payouts,
## spawns, terrain buffers or grant commands survive loading a save file.
const Tuning=preload("res://scripts/domain/native_tuning.gd")
const Programs=preload("res://scripts/domain/native_programs.gd")
const Film=preload("res://scripts/roam/coating.gd")
const Energy=preload("res://scripts/engineering/race_energy.gd")
const JOBS:=["night","pit","range","forest"]
const MEMORY:=12
const RECENT:=4

static func normalize(value)->Dictionary:
	var raw:Dictionary=value if value is Dictionary else {}
	var out:={"version":1,"found":raw.get("found") is bool and raw.found,"wins":{},"recent":[],"districts":[]}
	out.instruments={}
	var readings=raw.get("instruments")
	if readings is Dictionary:
		for id in Energy.FLEET:
			var own=readings.get(id)
			if not own is Dictionary:continue
			var item:={}
			var deck=own.get("scale")
			if deck is Dictionary:
				var kg:=Tuning.number(deck.get("kg"))
				var front:=Tuning.number(deck.get("front"))
				if kg>0. and kg<30000. and front>0. and front<kg:
					item.scale={"kg":kg,"front":front,"rear":kg-front}
			var tyres:=preload("res://scripts/roam/tyre_post.gd").clean(own.get("tyres"))
			if not tyres.is_empty():item.tyres=tyres
			var strip=own.get("strip")
			if strip is Dictionary:
				var ms:=Tuning.number(strip.get("ms"))
				var metres:=Tuning.number(strip.get("metres"))
				if ms>0. and ms<40000. and metres>0. and metres<305.:
					item.strip={"ms":ms,"metres":metres}
			if not item.is_empty():out.instruments[id]=item
	out.coats={}
	if raw.get("coats") is Dictionary:
		for id in Energy.FLEET:
			var film=raw.coats.get(id)
			if Film.valid_snapshot(film) and film!="":out.coats[id]=film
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
