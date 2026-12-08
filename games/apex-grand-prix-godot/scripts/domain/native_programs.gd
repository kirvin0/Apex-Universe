class_name NativePrograms
extends RefCounted

# Historical claim markers only: preserve old saves without issuing these rewards.
const LEGACY_LEAGUE_PRIZES := {
	"bronze":{"cars":["veloce","kerbside"],"credits":4500},
	"silver":{"cars":["nord","tempest"],"credits":8000},
	"gold":{"cars":["pinnacle","volt"],"credits":28000},
	"apex-elite":{"cars":["stratos","apex-gt"],"credits":46000},
}
const Tuning = preload("native_tuning.gd")
const LEAGUES = ["rookie","bronze","silver","gold","apex-elite"]
const CARS = ["aurora","veloce","nord","kerbside","tempest","cinder","pinnacle","volt","stratos","apex-gt"]
const TRACKS = ["apex-park","sierra-alta","port-aurora","drag-strip"]

static func fresh_deal(cycle: int = 0, league_id: String = "") -> Dictionary:
	return {"cycle":cycle,"leagueId":league_id,"finished":false,"finishes":0,"clean":0,"podiums":0,"tracks":[]}

static func fresh_venue() -> Dictionary:
	return {"finishes":0,"clean":0,"podiums":0,"cars":[],"records":{},"claimed":[]}

static func create() -> Dictionary:
	var out = {"revision":1,"targetCarId":"veloce","activeSponsor":"precision","sponsors":{},"venues":{},"stats":{"finishes":0,"clean":0,"podiums":0,"cars":[],"tracks":[]},"claimedMilestones":[]}
	for id in ["precision","pace","explorer"]: out.sponsors[id] = fresh_deal()
	for id in TRACKS: out.venues[id] = fresh_venue()
	return out

static func integer(value, maximum: float = 1000000000) -> int:
	return int(clampf(floor(Tuning.number(value)), 0, maximum))

static func unique(raw, known: Array) -> Array:
	var out: Array = []
	if raw is Array:
		for value in raw:
			if value in known and value not in out: out.append(value)
	return out

static func normalize(raw, catalog: Dictionary) -> Dictionary:
	var out = create()
	if not raw is Dictionary: return out
	if raw.get("targetCarId") == "" or raw.get("targetCarId") in CARS: out.targetCarId = raw.targetCarId
	if raw.get("activeSponsor") in out.sponsors: out.activeSponsor = raw.activeSponsor
	var stats = raw.get("stats", {}) if raw.get("stats", {}) is Dictionary else {}
	for key in ["finishes","clean","podiums"]: out.stats[key] = integer(stats.get(key))
	out.stats.cars = unique(stats.get("cars"), CARS)
	out.stats.tracks = unique(stats.get("tracks"), TRACKS)
	var milestones: Array = []
	for entry in catalog.get("programs", {}).get("CAREER_MILESTONES", []): milestones.append(entry.id)
	out.claimedMilestones = unique(raw.get("claimedMilestones"), milestones)
	for id in out.sponsors:
		var saved = raw.get("sponsors", {}).get(id, {})
		if not saved is Dictionary: continue
		var deal = out.sponsors[id]
		deal.cycle = integer(saved.get("cycle"), 10000)
		deal.finished = saved.get("finished") == true
		deal.leagueId = saved.get("leagueId", "") if saved.get("leagueId", "") in LEAGUES else ""
		for key in ["finishes","clean","podiums"]: deal[key] = integer(saved.get(key))
		deal.tracks = unique(saved.get("tracks"), TRACKS)
	for id in TRACKS:
		var saved = raw.get("venues", {}).get(id, {})
		if not saved is Dictionary: continue
		var venue = out.venues[id]
		for key in ["finishes","clean","podiums"]: venue[key] = integer(saved.get(key))
		venue.cars = unique(saved.get("cars"), CARS)
		venue.claimed = unique(saved.get("claimed"), ["bronze","silver","gold"])
		for car_id in CARS:
			var record = saved.get("records", {}).get(car_id)
			if not record is Dictionary: continue
			venue.records[car_id] = {}
			for key in ["bestLapMs","bestDragMs","rewardedLapMs","rewardedDragMs"]: venue.records[car_id][key] = integer(record.get(key), 86400000)
	return out

static func steps(state: Dictionary, goals: Dictionary) -> Array:
	var out: Array = []
	for key in goals:
		var value = state.get(key, 0)
		var current = value.size() if value is Array else integer(value)
		out.append({"key":key,"current":current,"target":goals[key],"done":current >= goals[key]})
	return out

static func sponsor_progress(profile: Dictionary, id: String, catalog: Dictionary) -> Dictionary:
	var sponsors = catalog.get("programs", {}).get("SPONSORS", [])
	var sponsor: Dictionary = {}
	for item in sponsors:
		if item.id == id: sponsor = item.duplicate(true)
	if sponsor.is_empty(): return {}
	var state = profile.programs.sponsors.get(id, fresh_deal())
	var tier = mini(int(state.cycle), 2)
	var goals = sponsor.goals.duplicate(true)
	if goals.has("finishes"): goals.finishes += tier
	if goals.has("clean"): goals.clean += floori(tier / 2.0)
	if goals.has("podiums"): goals.podiums += floori(tier / 2.0)
	if goals.has("tracks") and tier >= 2: goals.tracks = 4
	var league_id = state.leagueId if not state.leagueId.is_empty() else profile.leagueProgress.unlockedLeague
	var league_index = maxi(0, LEAGUES.find(league_id))
	var multiplier = 1.0 + mini(int(state.cycle), 2) * 0.08 + league_index * 0.06
	if int(state.cycle) > 0:
		if id != "explorer": goals.tracks = 2
		sponsor.description += " Для повторного контракта меняй трассы в свободных заездах с соперниками."
	sponsor.merge({"state":state,"steps":steps(state, goals),"credits":Tuning.js_round(620 * multiplier),"xp":Tuning.js_round(140 * multiplier)}, true)
	return sponsor

static func milestone_progress(profile: Dictionary, milestone: Dictionary) -> Dictionary:
	var current: int
	var target: int
	if milestone.has("league"):
		current = maxi(0, LEAGUES.find(profile.leagueProgress.unlockedLeague))
		target = LEAGUES.find(milestone.league)
	else:
		var value = profile.programs.stats.get(milestone.stat, 0)
		current = value.size() if value is Array else integer(value)
		target = milestone.target
	return {"current":current,"target":target,"done":current >= target}

static func medal_reward(medal: Dictionary) -> Dictionary:
	var quote := medal.duplicate(true)
	quote.credits = Tuning.js_round(medal.credits*0.78)
	quote.xp = Tuning.js_round(medal.xp*0.75)
	return quote

static func milestone_reward(milestone: Dictionary) -> Dictionary:
	var quote := milestone.duplicate(true)
	quote.credits = Tuning.js_round(milestone.credits*(0.62 if milestone.has("league") else 0.80))
	quote.xp = Tuning.js_round(milestone.xp*(0.60 if milestone.has("league") else 0.78))
	return quote

static func record(profile: Dictionary, result: Dictionary, context: Dictionary, catalog: Dictionary) -> Dictionary:
	var state = profile.programs
	var venue = state.venues.get(result.trackId, {})
	var awards: Array = []
	if venue.is_empty() or result.carId not in CARS: return {"credits":0,"xp":0,"awards":awards}
	if not venue.records.has(result.carId): venue.records[result.carId] = {"bestLapMs":0,"bestDragMs":0,"rewardedLapMs":0,"rewardedDragMs":0}
	var record = venue.records[result.carId]
	var drag = result.mode == "drag"
	var best_key = "bestDragMs" if drag else "bestLapMs"
	var paid_key = "rewardedDragMs" if drag else "rewardedLapMs"
	var time = integer(result.get("dragTimeMs" if drag else "bestLapMs"), 86400000)
	if time > 0 and not result.falseStart:
		if record[best_key] == 0 or time < record[best_key]: record[best_key] = time
		if record[paid_key] == 0 and context.recordBaseline > 0: record[paid_key] = context.recordBaseline
		if context.recordBonus: record[paid_key] = time
	if not context.competitive or not context.goalMet or result.falseStart: return {"credits":0,"xp":0,"awards":awards}
	var podium = result.position <= 3 and result.position < result.participants
	for destination in [state.stats, venue]:
		destination.finishes += 1
		if context.clean: destination.clean += 1
		if podium: destination.podiums += 1
		if result.carId not in destination.cars: destination.cars.append(result.carId)
	if result.trackId not in state.stats.tracks: state.stats.tracks.append(result.trackId)
	var active = state.activeSponsor
	var deal = state.sponsors[active]
	if not deal.finished and (int(deal.cycle) == 0 or context.get("custom",false)) and (not drag or active == "explorer"):
		if deal.leagueId.is_empty(): deal.leagueId = profile.leagueProgress.unlockedLeague
		deal.finishes += 1
		if context.clean: deal.clean += 1
		if podium: deal.podiums += 1
		if result.trackId not in deal.tracks: deal.tracks.append(result.trackId)
		var progress = sponsor_progress(profile, active, catalog)
		if not progress.is_empty() and all_done(progress.steps):
			deal.finished = true
			awards.append({"id":"sponsor:%s:%d" % [active, int(deal.cycle)],"kind":"sponsor","title":progress.name,"credits":progress.credits,"xp":progress.xp})
	for medal in catalog.get("programs", {}).get("VENUE_MEDALS", []):
		if medal.id in venue.claimed: continue
		if not all_done(steps(venue, medal.goals)): break
		venue.claimed.append(medal.id)
		var venue_name = result.trackId
		for definition in catalog.get("programs", {}).get("PROGRAM_VENUES", []):
			if definition.id == result.trackId: venue_name = definition.name
		var quote := medal_reward(medal)
		awards.append({"id":"venue:%s:%s" % [result.trackId,medal.id],"kind":"venue","tier":medal.id,"venueId":result.trackId,"title":venue_name + ": " + medal.name,"credits":quote.credits,"xp":quote.xp})
	for milestone in catalog.get("programs", {}).get("CAREER_MILESTONES", []):
		if milestone.id in state.claimedMilestones or not milestone_progress(profile, milestone).done: continue
		state.claimedMilestones.append(milestone.id)
		var quote := milestone_reward(milestone)
		awards.append({"id":milestone.id,"kind":"milestone","title":milestone.name,"credits":quote.credits,"xp":quote.xp})
	var credits = 0
	var xp = 0
	for award in awards:
		credits += award.credits
		xp += award.xp
	return {"credits":credits,"xp":xp,"awards":awards}

static func all_done(goals: Array) -> bool:
	for goal in goals:
		if not goal.done: return false
	return true
