class_name NativeCareer
extends RefCounted

const Tuning = preload("native_tuning.gd")
const Programs = preload("native_programs.gd")
const DIFFICULTY = {"easy":0.75,"normal":1.0,"hard":1.25,"insane":1.55}
const PLACE_CREDITS = [360,270,215,170,140,115,95,75]
const PLACE_XP = [105,75,55,40,30,22,16,12]
var catalog: Dictionary
var profile: Dictionary

static func event_difficulty(event: Dictionary, preference: String) -> String:
	var minimum := str(event.get("difficulty","easy"))
	return preference if DIFFICULTY.get(preference,0.0) >= DIFFICULTY.get(minimum,1.0) else minimum

func _init(content: Dictionary, data: Dictionary) -> void:
	catalog = content
	profile = data
	if not profile.has("programs"): profile.programs = Programs.create()
	ensure_daily()

func car(id: String) -> Dictionary:
	for item in catalog.cars:
		if item.id == id: return item
	return {}

func event(id: String) -> Dictionary:
	for item in catalog.career.CAREER_EVENTS:
		if item.id == id: return item
	return {}

func league(id: String) -> Dictionary:
	for item in catalog.career.LEAGUES:
		if item.id == id: return item
	return catalog.career.LEAGUES[0]

static func xp_for_level(pilot_level: int) -> int:
	var n = maxi(0, pilot_level - 1)
	return 180 * n + 100 * n * n

static func level(xp: float = 0) -> int:
	var out = 1
	while out < 99 and xp >= xp_for_level(out + 1): out += 1
	return out

static func xp_progress(xp: float = 0) -> Dictionary:
	var rank = level(xp)
	var current = xp_for_level(rank)
	var next = xp_for_level(rank + 1)
	return {"level":rank,"current":current,"next":next,"progress":minf(1, (xp - current) / maxf(1, next - current))}

static func mastery_level(xp: float = 0) -> int:
	return 1 + floori(sqrt(maxf(0, xp) / 320))

static func mastery_progress(xp: float = 0) -> Dictionary:
	var rank = mastery_level(xp)
	var current = 320 * (rank - 1) * (rank - 1)
	var next = 320 * rank * rank
	return {"level":rank,"current":current,"next":next,"progress":minf(1, (xp - current) / maxf(1, next - current))}

func car_status(id: String) -> Dictionary:
	for item in catalog.career.CAR_CATALOG:
		if item.id != id: continue
		var out = item.duplicate(true)
		out.owned = id in profile.ownedCars
		out.playerLevel = level(profile.xp)
		out.missingCredits = maxf(0, item.price - profile.credits)
		out.missingXp = maxi(0, xp_for_level(item.level) - profile.xp)
		out.canBuy = not out.owned and out.missingCredits == 0 and out.missingXp == 0
		return out
	return {}

func purchase_car(id: String) -> bool:
	var status = car_status(id)
	if not status.get("canBuy", false): return false
	profile.credits -= status.price
	profile.ownedCars.append(id)
	if profile.programs.targetCarId == id: profile.programs.targetCarId = ""
	return true

func upgrade_status(car_id: String, part_id: String) -> Dictionary:
	if car(car_id).is_empty() or part_id not in Tuning.PARTS: return {}
	var current = clampi(int(profile.upgrades[car_id].get(part_id, 0)), 0, 3)
	var cost = car(car_id).upgradeCosts[part_id][current] if current < 3 else 0
	var owned = car_id in profile.ownedCars
	return {"owned":owned,"level":current,"maxed":current >= 3,"cost":cost,"missingCredits":maxf(0,cost-profile.credits),"canBuy":owned and current < 3 and profile.credits >= cost}

func purchase_upgrade(car_id: String, part_id: String) -> bool:
	var status = upgrade_status(car_id, part_id)
	if not status.get("canBuy", false): return false
	# Freeze the current installed level before unlocking the next package.
	_ensure_workshop(car_id)
	profile.credits -= status.cost
	profile.upgrades[car_id][part_id] = status.level + 1
	return true

func component_status(car_id: String, category: String, tier: int) -> Dictionary:
	var spec = car(car_id)
	if spec.is_empty() or category not in Tuning.CATEGORIES: return {}
	var option: Dictionary = {}
	for item in spec.components.get(category, []):
		if item.tier == tier: option = item.duplicate(true)
	if option.is_empty(): return {}
	var unlocked = profile.upgrades[car_id].components.get(category, 0)
	var owned = unlocked >= tier
	var car_owned = car_id in profile.ownedCars
	var missing = maxf(0, option.price - profile.credits)
	var needs_previous = tier > unlocked + 1
	option.merge({"carId":car_id,"category":category,"ownedTier":unlocked,"owned":owned,"carOwned":car_owned,"missingCredits":missing,"needsPrevious":needs_previous,"canBuy":car_owned and tier > 0 and not owned and not needs_previous and missing == 0}, true)
	return option

func purchase_component(car_id: String, category: String, tier: int) -> bool:
	var quote = component_status(car_id, category, tier)
	if not quote.get("canBuy", false): return false
	profile.credits -= quote.price
	profile.upgrades[car_id].components[category] = tier
	return true

func active_setup(car_id: String) -> Dictionary:
	var spec = car(car_id)
	if spec.is_empty(): return {}
	return Tuning.validate_setup(spec, profile.workshop.get(car_id, {}).get("active"), profile.upgrades.get(car_id, {})).setup

func _ensure_workshop(car_id: String) -> void:
	if not profile.workshop.has(car_id): profile.workshop[car_id] = {"active":active_setup(car_id),"saved":[]}

func update_setup(car_id: String, setup: Dictionary) -> bool:
	if car_id not in profile.ownedCars: return false
	var checked = Tuning.validate_setup(car(car_id), setup, profile.upgrades[car_id])
	if not checked.errors.is_empty(): return false
	_ensure_workshop(car_id)
	profile.workshop[car_id].active = checked.setup
	return true

func saved_setups(car_id: String) -> Array:
	return profile.workshop.get(car_id, {}).get("saved", [])

func save_setup(car_id: String, name: String, track_id: String = "apex-park") -> int:
	if car_id not in profile.ownedCars or saved_setups(car_id).size() >= 30: return -1
	_ensure_workshop(car_id)
	var label = name.strip_edges().left(60)
	if label.is_empty(): label = car(car_id).name + " — " + track_id
	profile.workshop[car_id].saved.append({"name":label,"trackId":track_id.left(40),"setup":active_setup(car_id),"updatedAt":int(Time.get_unix_time_from_system() * 1000)})
	return saved_setups(car_id).size() - 1

func load_setup(car_id: String, index: int) -> bool:
	var entries = saved_setups(car_id)
	return update_setup(car_id, entries[index].setup) if index >= 0 and index < entries.size() else false

func delete_setup(car_id: String, index: int) -> bool:
	var entries = saved_setups(car_id)
	if index < 0 or index >= entries.size(): return false
	entries.remove_at(index)
	return true

func rename_setup(car_id: String, index: int, name: String) -> bool:
	var entries = saved_setups(car_id)
	if index < 0 or index >= entries.size() or name.strip_edges().is_empty(): return false
	entries[index].name = name.strip_edges().left(60)
	entries[index].updatedAt = int(Time.get_unix_time_from_system() * 1000)
	return true

func duplicate_setup(car_id: String, index: int) -> bool:
	var entries = saved_setups(car_id)
	if index < 0 or index >= entries.size() or entries.size() >= 30: return false
	var copied = entries[index].duplicate(true)
	copied.name = copied.name.left(51) + " · копия"
	copied.updatedAt = int(Time.get_unix_time_from_system() * 1000)
	entries.append(copied)
	return true

func select_sponsor(id: String) -> bool:
	if not profile.programs.sponsors.has(id) or profile.programs.activeSponsor == id: return false
	profile.programs.activeSponsor = id
	if profile.programs.sponsors[id].leagueId.is_empty(): profile.programs.sponsors[id].leagueId = profile.leagueProgress.unlockedLeague
	return true

func renew_sponsor(id: String) -> bool:
	if not profile.programs.sponsors.has(id) or not profile.programs.sponsors[id].finished: return false
	profile.programs.sponsors[id] = Programs.fresh_deal(mini(10000, profile.programs.sponsors[id].cycle + 1), profile.leagueProgress.unlockedLeague)
	profile.programs.activeSponsor = id
	return true

func set_target_car(id: String) -> bool:
	if id not in Programs.CARS or id in profile.ownedCars: return false
	profile.programs.targetCarId = id
	return true

func sponsor_progress(id: String = "") -> Dictionary:
	return Programs.sponsor_progress(profile, profile.programs.activeSponsor if id.is_empty() else id, catalog)

func venue_progress(id: String) -> Dictionary:
	var output: Dictionary = {}
	for venue in catalog.programs.PROGRAM_VENUES:
		if venue.id == id: output = venue.duplicate(true)
	if output.is_empty(): return {}
	output.state = profile.programs.venues[id]
	output.next = null
	output.steps = []
	for medal in catalog.programs.VENUE_MEDALS:
		if medal.id not in output.state.claimed:
			output.next = medal
			output.steps = Programs.steps(output.state, medal.goals)
			break
	return output

func milestone_progress(milestone: Dictionary) -> Dictionary:
	return Programs.milestone_progress(profile, milestone)

func ensure_daily(now: Dictionary = {}) -> bool:
	if now.is_empty(): now = Time.get_date_dict_from_system()
	var date = "%04d-%02d-%02d" % [now.year, now.month, now.day]
	if profile.daily.get("date") == date and profile.daily.get("contractIds", []).size() == 3: return false
	var ranked: Array = []
	for contract in catalog.career.DAILY_CONTRACTS: ranked.append({"id":contract.id,"rank":_hash(date + ":" + contract.id)})
	ranked.sort_custom(func(a, b): return a.rank < b.rank)
	var ids: Array = []
	for item in ranked.slice(0, 3): ids.append(item.id)
	profile.daily = {"date":date,"contractIds":ids,"claimed":[]}
	return true

func daily_contracts() -> Array:
	ensure_daily()
	var output: Array = []
	for id in profile.daily.contractIds:
		for contract in catalog.career.DAILY_CONTRACTS:
			if contract.id == id:
				var item = contract.duplicate(true)
				item.complete = id in profile.daily.claimed
				output.append(item)
	return output

static func _hash(value: String) -> int:
	var out: int = 2166136261
	for index in value.length(): out = ((out ^ value.unicode_at(index)) * 16777619) & 0xffffffff
	return out

func inspect_entry(car_id: String, event_id: String = "", setup: Dictionary = {}) -> Dictionary:
	return Tuning.inspection(car(car_id), active_setup(car_id) if setup.is_empty() else setup, profile.upgrades.get(car_id, {}), event(event_id), catalog.regulations)

func event_status(id: String, car_id: String = "aurora") -> Dictionary:
	var item = event(id)
	if item.is_empty(): return {}
	var league_unlocked = Programs.LEAGUES.find(item.leagueId) <= Programs.LEAGUES.find(profile.leagueProgress.unlockedLeague)
	var level_unlocked = level(profile.xp) >= item.get("unlockLevel", item.get("level", 1))
	var previous_won = not item.has("requiresWin") or profile.eventStats.get(item.get("requiresWin", ""), {}).get("wins", 0) > 0
	var inspection = inspect_entry(car_id, id)
	return {"event":item,"leagueUnlocked":league_unlocked,"levelUnlocked":level_unlocked,"previousWon":previous_won,"unlocked":league_unlocked and level_unlocked and previous_won,"inspection":inspection,"canEnter":league_unlocked and level_unlocked and previous_won and inspection.ok}

func record_event_start(id: String) -> bool:
	if event(id).is_empty(): return false
	if not profile.eventStats.has(id): profile.eventStats[id] = {"starts":0,"wins":0,"bestPosition":0}
	profile.eventStats[id].starts += 1
	return true

func promotion_progress(id: String = "") -> Dictionary:
	var current = league(profile.leagueProgress.unlockedLeague if id.is_empty() else id)
	var progress = profile.leagueProgress
	var points = progress.ratingByLeague[current.id]
	var podiums = progress.podiumsByLeague[current.id]
	var trial_won = not current.promotionEvent.is_empty() and profile.eventStats.get(current.promotionEvent, {}).get("wins", 0) > 0
	return {"league":current,"points":points,"remainingPoints":maxi(0, current.promotionPoints-points),"championshipPoints":progress.championshipPointsByLeague[current.id],"podiums":podiums,"remainingPodiums":maxi(0,current.promotionPodiums-podiums),"trialWon":trial_won,"ready":current.id != "apex-elite" and points >= current.promotionPoints and podiums >= current.promotionPodiums and trial_won}

func league_prize(id: String) -> Dictionary:
	if not Programs.LEAGUE_PRIZES.has(id): return {}
	var prize: Dictionary = Programs.LEAGUE_PRIZES[id].duplicate(true)
	prize.league = id
	prize.available = prize.cars.filter(func(model): return model not in profile.ownedCars)
	prize.unlocked = Programs.LEAGUES.find(id) <= Programs.LEAGUES.find(profile.leagueProgress.unlockedLeague)
	prize.claimed = profile.get("native",{}).get("leaguePrizes",{}).get(id,"")
	return prize

func featured_prize() -> Dictionary:
	for id in Programs.LEAGUES:
		var prize := league_prize(id)
		if not prize.is_empty() and prize.claimed == "": return prize
	return {}

func claim_league_prize(id: String,selection: String) -> bool:
	var prize := league_prize(id)
	if prize.is_empty() or not prize.unlocked or prize.claimed != "": return false
	if selection == "credits" and prize.available.is_empty():
		profile.credits += int(prize.credits)
	elif selection in prize.available:
		profile.ownedCars.append(selection)
		if profile.programs.targetCarId == selection: profile.programs.targetCarId = ""
	else:
		return false
	if not profile.has("native"): profile.native = {}
	if not profile.native.has("leaguePrizes"): profile.native.leaguePrizes = {}
	profile.native.leaguePrizes[id] = selection
	return true

func entry_car_for(item: Dictionary,selected: String) -> String:
	if event_status(item.id,selected).canEnter: return selected
	for owned in profile.ownedCars:
		if owned != selected and event_status(item.id,owned).canEnter: return owned
	return selected

# Recommend the next result that can advance this profile, using the same entry
# inspection and personal bests that the championship uses when awarding points.
func next_season_event(car_id: String) -> Dictionary:
	var progress := promotion_progress()
	var best_score := -INF
	var choice := {}
	for item in catalog.career.CAREER_EVENTS:
		if item.leagueId != progress.league.id: continue
		var status := event_status(item.id,car_id)
		if not status.unlocked: continue
		var entry_car := car_id if status.canEnter else entry_car_for(item,car_id)
		var best := int(profile.leagueProgress.bestPositionByEvent.get(item.id,0))
		var wins := int(profile.eventStats.get(item.id,{}).get("wins",0))
		var max_rating := int(league_points(item,1,int(item.opponents)+1,true).ratingPoints)
		var gain := maxi(0,max_rating-int(profile.leagueProgress.bestEventRatingPoints.get(item.id,0)))
		var task := "Повтори этап"
		var priority := 0
		if wins == 0:
			task = "Выиграй этап"
			priority = 20
		if progress.remainingPoints > 0 and gain > 0:
			var previous := int(profile.leagueProgress.bestEventRatingPoints.get(item.id,0))
			var needed := mini(int(progress.remainingPoints),gain)
			task = "Выиграй и проведи чистый заезд"
			for place in range(int(item.opponents)+1,0,-1):
				if int(league_points(item,place,int(item.opponents)+1).ratingPoints) >= previous+needed:
					task = "Выиграй заезд" if place == 1 else "Финишируй не ниже %d-го места" % place
					break
			priority = 40 + mini(gain,19)
		if progress.remainingPodiums > 0 and (best == 0 or best > 3):
			task = "Финишируй в первой тройке"
			priority = 70
		if item.id == progress.league.promotionEvent and not progress.trialWon:
			task = "Выиграй контрольный этап"
			priority = 90
		var score := float(priority)
		if status.canEnter or entry_car != car_id: score += 200
		if entry_car == car_id: score += 0.5
		if score > best_score:
			best_score = score
			choice = {"event":item,"carId":entry_car,"goal":task,"best":best,"wins":wins}
	return choice

static func championship_points(position: int, participants: int = 8, scale: float = 1) -> int:
	var field = clampi(participants, 1, 16)
	var place = clampi(position, 1, field)
	if field < 2: return 0
	var normalized = (place - 1) * 7.0 / (field - 1)
	var lower = floori(normalized)
	var upper = mini(7, lower + 1)
	var points = [16,12,10,8,6,4,3,2]
	return Tuning.js_round(lerpf(points[lower], points[upper], normalized-lower) * clampf(scale if scale != 0 else 1, 0, 1))

func league_points(item: Dictionary, position: int, participants: int = 8, clean: bool = false) -> Dictionary:
	if not item.has("leagueId"): return {"points":0,"ratingPoints":0,"cleanBonus":0}
	var points = championship_points(position, participants, item.get("pointsScale", 1))
	var clean_bonus = 1 if points > 0 else 0
	return {"points":points,"ratingPoints":Tuning.js_round(points * league(item.leagueId).ratingMultiplier) + (clean_bonus if clean else 0),"cleanBonus":clean_bonus}

func calculate_reward(options: Dictionary) -> Dictionary:
	var drag = options.get("mode") == "drag"
	var opponents = clampi(Programs.integer(options.get("opponents")), 0, 8)
	var field = clampi(Programs.integer(options.get("participants"),16), 1, 16) if options.get("participants",0) else opponents + 1
	var position = clampi(Programs.integer(options.get("position", 1)), 1, field)
	var laps = 1 if drag else clampi(int(Tuning.number(options.get("laps"),3)),1,8)
	var track_id = "drag-strip" if drag else options.get("trackId", "apex-park")
	var length = 0.0
	for track in catalog.tracks:
		if track.id == track_id: length = track.length
	if length == 0:
		for track in catalog.tracks:
			if track.id == "apex-park": length = track.length
	var distance = 0.402336 if drag else length * laps / 1000
	var difficulty = DIFFICULTY.get(options.get("difficulty"), 1.0)
	var field_multiplier = 0.55 if opponents == 0 else 0.78 + opponents * 0.055
	var event_multiplier = clampf(Tuning.number(options.get("rewardScale"),1.0), 0.5, 2.1)
	if options.get("rewardScale") == 0: event_multiplier = 1.0
	var multiplier = difficulty * field_multiplier * event_multiplier
	var place_index = mini(7, position-1)
	var tail = pow(0.8, maxi(0, position-8))
	var distance_units = distance / 2.656
	var credits_base = (30 + PLACE_CREDITS[place_index] * 0.085 if drag else (130 + PLACE_CREDITS[place_index] * 0.45) * distance_units) * tail
	var xp_base = (6 + PLACE_XP[place_index] * 0.055 if drag else (55 + PLACE_XP[place_index] * 0.5) * distance_units) * tail
	var clean_credits = Tuning.js_round((8 if drag else 30 * distance_units) * multiplier)
	var clean_xp = Tuning.js_round((3 if drag else 10 * distance_units) * multiplier)
	return {"credits":Tuning.js_round(credits_base*multiplier)+(clean_credits if options.get("clean",false) else 0),"xp":Tuning.js_round(xp_base*multiplier)+(clean_xp if options.get("clean",false) else 0),"cleanCredits":clean_credits,"cleanXp":clean_xp,"distanceKm":distance,"difficultyMultiplier":difficulty,"eventMultiplier":event_multiplier}

func normalize_result(raw: Dictionary) -> Dictionary:
	if Tuning.number(raw.get("position"),-1) < 1: return {}
	var result = raw.duplicate(true)
	var opponents = mini(8, Programs.integer(raw.get("opponents")))
	var participants = clampi(Programs.integer(raw.get("participants")),1,16) if raw.get("participants",0) else opponents+1
	result.mode = "drag" if raw.get("mode") == "drag" else "circuit"
	result.carId = raw.get("carId") if raw.get("carId") in Programs.CARS else "aurora"
	result.trackId = "drag-strip" if result.mode == "drag" else raw.get("trackId","apex-park")
	if result.trackId not in Programs.TRACKS: result.trackId = "apex-park"
	result.position = mini(participants, int(raw.position))
	result.participants = participants
	result.opponents = opponents
	result.laps = clampi(Programs.integer(raw.get("laps",1)),1,8)
	result.hasCleanTelemetry = true
	for key in ["offTrackSeconds","collisions","resets"]:
		var value = raw.get(key)
		result.hasCleanTelemetry = result.hasCleanTelemetry and (value is int or value is float) and is_finite(float(value)) and value >= 0
	result.falseStart = bool(raw.get("falseStart",false))
	for key in ["collisions","resets"]: result[key] = Programs.integer(raw.get(key))
	for key in ["bestLapMs","dragTimeMs"]: result[key] = Programs.integer(raw.get(key),86400000)
	result.offTrackSeconds = maxf(0,Tuning.number(raw.get("offTrackSeconds")))
	result.driftSeconds = clampf(Tuning.number(raw.get("driftSeconds")),0,6000)
	result.distanceKm = clampf(Tuning.number(raw.get("distanceKm")),0,1000)
	result.topSpeedKmh = clampf(Tuning.number(raw.get("topSpeedKmh")),0,600)
	result.difficulty = raw.get("difficulty") if DIFFICULTY.has(raw.get("difficulty")) else "normal"
	return result

func record_race(raw: Dictionary) -> Dictionary:
	if raw.get("sessionKind", "") in ["practice","qualifying"]: return {}
	var result = normalize_result(raw)
	if result.is_empty(): return {}
	ensure_daily()
	var active_deal = profile.programs.sponsors[profile.programs.activeSponsor]
	if not active_deal.finished and active_deal.leagueId.is_empty(): active_deal.leagueId = profile.leagueProgress.unlockedLeague
	var id = result.carId
	var drag = result.mode == "drag"
	var clean = result.hasCleanTelemetry and result.resets == 0 and result.collisions == 0 and not result.falseStart and result.offTrackSeconds <= 12
	var competitive = result.participants > 1 and result.opponents > 0
	var payout_options = result.duplicate(true)
	payout_options.clean = clean
	var payout = calculate_reward(payout_options)
	var previous_level = level(profile.xp)
	if not profile.mastery.has(id): profile.mastery[id] = {"xp":0,"races":0,"wins":0,"bestLapMs":0,"claimedMilestones":[]}
	var mastery = profile.mastery[id]
	var previous_mastery = mastery_level(mastery.xp)
	var previous_drag = profile.dragRecords.get(id,0)
	var new_drag = drag and not result.falseStart and result.dragTimeMs > 0 and (previous_drag == 0 or result.dragTimeMs < previous_drag)
	var venue_record = profile.programs.venues[result.trackId].records.get(id,{})
	var record_time = result.dragTimeMs if drag else result.bestLapMs
	var previous_best = previous_drag if drag else venue_record.get("bestLapMs",0)
	var personal_best = new_drag if drag else record_time > 0 and (previous_best == 0 or record_time < previous_best)
	var baseline = venue_record.get("rewardedDragMs",previous_drag) if drag else venue_record.get("rewardedLapMs",previous_best)
	if baseline == 0: baseline = previous_best
	var record_bonus = personal_best and (baseline == 0 or baseline-record_time >= maxf(50,baseline*0.005))
	var bonus_credits = 100 if record_bonus else 0
	var bonus_xp = 35 if record_bonus else 0
	profile.races += 1
	if competitive and result.position == 1:
		profile.wins += 1
		mastery.wins += 1
	if competitive and result.position <= 3: profile.podiums += 1
	profile.distanceKm += result.distanceKm
	mastery.races += 1
	mastery.xp += payout.xp
	if not drag and result.bestLapMs > 0 and (mastery.bestLapMs == 0 or result.bestLapMs < mastery.bestLapMs): mastery.bestLapMs = result.bestLapMs
	if new_drag: profile.dragRecords[id] = result.dragTimeMs
	var mastery_rewards: Array = []
	var current_mastery = mastery_level(mastery.xp)
	for milestone in catalog.career.CAR_MASTERY_REWARDS:
		if milestone.level <= previous_mastery or milestone.level > current_mastery or milestone.level in mastery.claimedMilestones: continue
		mastery.claimedMilestones.append(milestone.level)
		mastery_rewards.append(milestone)
		bonus_credits += milestone.credits
		bonus_xp += milestone.xp
	var claimed: Array = []
	for contract in daily_contracts():
		if contract.complete or not _contract_met(contract.id,result,personal_best,new_drag): continue
		profile.daily.claimed.append(contract.id)
		claimed.append(contract)
		bonus_credits += contract.credits
		bonus_xp += contract.xp
	var item = event(str(result.get("eventId", "")))
	var event_id = item.get("id", "")
	var goal_met = not item.has("driftTargetSeconds") or result.driftSeconds >= item.driftTargetSeconds
	var first_clear = false
	if not event_id.is_empty():
		if not profile.eventStats.has(event_id): profile.eventStats[event_id] = {"starts":0,"wins":0,"bestPosition":0}
		var stat = profile.eventStats[event_id]
		if competitive and result.position == 1 and goal_met:
			first_clear = stat.wins == 0
			stat.wins += 1
			if first_clear and item.has("firstWinBonus"):
				bonus_credits += item.firstWinBonus.credits
				bonus_xp += item.firstWinBonus.xp
		if not stat.bestPosition or result.position < stat.bestPosition: stat.bestPosition = result.position
		if drag and result.dragTimeMs > 0 and not result.falseStart:
			stat.bestDragMs = mini(stat.get("bestDragMs",result.dragTimeMs),result.dragTimeMs) if stat.get("bestDragMs",0) else result.dragTimeMs
	var league_award = _record_league(item,result,clean,goal_met) if competitive and item.has("leagueId") else {}
	var feedback = league_award if not league_award.is_empty() else {"eventId":"","leagueId":"","eligible":false,"reason":"free-race","pointsAdded":0,"ratingAdded":0}
	var program_reward = Programs.record(profile,result,{"competitive":competitive,"clean":clean,"goalMet":goal_met,"recordBonus":record_bonus,"recordBaseline":baseline},catalog)
	bonus_credits += program_reward.credits
	bonus_xp += program_reward.xp
	profile.credits += payout.credits + bonus_credits
	profile.xp += payout.xp + bonus_xp
	return {"credits":payout.credits+bonus_credits,"raceCredits":payout.credits,"bonusCredits":bonus_credits,"xp":payout.xp+bonus_xp,"raceXp":payout.xp,"bonusXp":bonus_xp,"recordBonusCredits":100 if record_bonus else 0,"programAwards":program_reward.awards,"clean":clean,"newPersonalBest":personal_best and not drag,"claimedContracts":claimed,"masteryRewards":mastery_rewards,"masteryLevel":current_mastery,"previousLevel":previous_level,"level":level(profile.xp),"eventId":event_id,"eventGoalMet":goal_met,"eventFirstClear":first_clear,"leagueAward":league_award if not league_award.is_empty() else null,"leagueFeedback":feedback,"leaguePromotion":league_award.get("promotion"),"newDragRecord":new_drag,"dragRecordMs":profile.dragRecords.get(id,0)}

func _record_league(item: Dictionary, result: Dictionary, clean: bool, goal_met: bool) -> Dictionary:
	var p = profile.leagueProgress
	var previous_position = p.bestPositionByEvent.get(item.id,0)
	var previous_rating = p.bestEventRatingPoints.get(item.id,0)
	if not goal_met:
		return {"eventId":item.id,"leagueId":item.leagueId,"eligible":true,"reason":"goal-not-met","points":0,"ratingPoints":0,"pointsAdded":0,"ratingAdded":0,"previousBestPosition":previous_position,"previousBestRating":previous_rating,"actualDriftSeconds":result.driftSeconds,"requiredDriftSeconds":item.get("driftTargetSeconds",0),"goalMet":false,"promotion":null}
	var award = league_points(item,result.position,result.participants,clean)
	var old_points = p.bestEventPoints.get(item.id,0)
	var better = award.points > old_points or (award.points == old_points and award.points > 0 and (not previous_position or result.position < previous_position)) or award.ratingPoints > previous_rating
	var reason = "first-result" if not previous_position else "improved-result" if better else "best-not-improved"
	if better:
		p.bestEventPoints[item.id] = maxi(award.points,old_points)
		p.bestEventRatingPoints[item.id] = maxi(award.ratingPoints,previous_rating)
		p.bestPositionByEvent[item.id] = mini(previous_position,result.position) if previous_position else result.position
		p.championshipPointsByLeague[item.leagueId] += maxi(0,award.points-old_points)
		p.ratingByLeague[item.leagueId] += maxi(0,award.ratingPoints-previous_rating)
		if result.position <= 3 and (not previous_position or previous_position > 3): p.podiumsByLeague[item.leagueId] += 1
	var promotion = null
	var current = league(p.unlockedLeague)
	if promotion_progress(current.id).ready:
		var index = Programs.LEAGUES.find(current.id)
		if index < 4:
			var next = catalog.career.LEAGUES[index+1]
			p.unlockedLeague = next.id
			promotion = {"from":current.id,"to":next.id,"name":next.name}
	return {"eventId":item.id,"leagueId":item.leagueId,"points":award.points,"ratingPoints":award.ratingPoints,"eligible":true,"reason":reason,"pointsAdded":maxi(0,award.points-old_points) if better else 0,"ratingAdded":maxi(0,award.ratingPoints-previous_rating) if better else 0,"previousBestPosition":previous_position,"previousBestRating":previous_rating,"bestPosition":p.bestPositionByEvent.get(item.id,0),"unlockedLeague":p.unlockedLeague,"promotion":promotion,"goalMet":true}

static func _contract_met(id: String, result: Dictionary, personal_best: bool, new_drag: bool) -> bool:
	match id:
		"finish": return true
		"podium": return result.position <= 3
		"win": return result.position == 1
		"clean": return result.resets == 0 and not result.falseStart and result.collisions == 0 and result.offTrackSeconds <= 12
		"drift": return result.driftSeconds >= 8
		"speed": return result.topSpeedKmh >= 180
		"personal-best": return result.mode != "drag" and personal_best
		"drag-finish": return result.mode == "drag" and not result.falseStart
		"drag-record": return new_drag
		"new-track": return result.trackId in ["sierra-alta","port-aurora"] and result.mode != "drag"
	return false
