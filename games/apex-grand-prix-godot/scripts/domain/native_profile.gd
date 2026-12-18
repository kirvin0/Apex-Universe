class_name NativeProfile
extends RefCounted

const Tuning = preload("native_tuning.gd")
const Programs = preload("native_programs.gd")
var catalog: Dictionary
var data: Dictionary
var path: String = "user://profile.json"
var last_error: String = ""

func _init(content: Dictionary) -> void:
	catalog = content
	data = catalog.get("default_profile", {}).duplicate(true)
	if not data.has("programs"): data.programs = Programs.create()

func load_from(filename: String = "user://profile.json") -> bool:
	last_error = ""
	for candidate in [filename,filename+".bak"]:
		if not FileAccess.file_exists(candidate): continue
		var file = FileAccess.open(candidate, FileAccess.READ)
		if not file:
			last_error = "Не удалось открыть сохранение"
			continue
		if file.get_length() > 16000000:
			last_error = "Сохранение слишком большое"
			continue
		var raw = JSON.parse_string(file.get_as_text())
		if not _replace(raw): continue
		path = filename
		last_error = ""
		return true
	return false

func save() -> bool:
	last_error = ""
	var destination = ProjectSettings.globalize_path(path)
	var directory = destination.get_base_dir()
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		last_error = "Не удалось создать папку сохранения"
		return false
	var temporary = destination + ".tmp"
	var file = FileAccess.open(temporary, FileAccess.WRITE)
	if not file:
		last_error = "Не удалось записать сохранение"
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.flush()
	var write_error = file.get_error()
	file.close()
	if write_error != OK:
		last_error = "Не удалось завершить запись"
		return false
	# Rename the old complete file aside first; restore it if publishing the new file fails.
	var backup = destination + ".bak"
	var had_old = FileAccess.file_exists(destination)
	if had_old:
		if FileAccess.file_exists(backup): DirAccess.remove_absolute(backup)
		if DirAccess.rename_absolute(destination, backup) != OK:
			last_error = "Не удалось обновить сохранение"
			return false
	if DirAccess.rename_absolute(temporary, destination) != OK:
		if had_old: DirAccess.rename_absolute(backup, destination)
		last_error = "Не удалось обновить сохранение"
		return false
	return true

func import_legacy(raw: Dictionary) -> bool:
	var previous = data.duplicate(true)
	if not _replace(raw): return false
	if save(): return true
	data.clear()
	data.merge(previous, true)
	return false

func transact(command: Callable) -> bool:
	var previous = data.duplicate(true)
	var result = command.call()
	var accepted = result if result is bool else result is Dictionary and not result.is_empty() and result.get("ok", true)
	if accepted and save(): return true
	data.clear()
	data.merge(previous, true)
	return false

func _replace(raw) -> bool:
	if not raw is Dictionary or not raw.get("version") is float and not raw.get("version") is int:
		last_error = "Неизвестный формат сохранения"
		return false
	var version = int(raw.version)
	if version < 1 or version > 10 or float(version) != raw.version:
		last_error = "Неподдерживаемая версия сохранения"
		return false
	var normalized = catalog.default_profile.duplicate(true)
	# Browser migrations 1–6 intentionally enter the new season with a fresh profile.
	if version <= 6:
		for definition in catalog.cars: normalized.dragRecords[definition.id] = 0
	if version > 6:
		var service := preload("res://scripts/engineering/part_wear.gd").normalize(raw.get("service"))
		if not service.is_empty(): normalized.service = service
		var tanks := preload("res://scripts/engineering/race_energy.gd").normalize(raw.get("tanks"))
		if not tanks.is_empty(): normalized.tanks = tanks
		for key in ["credits","xp","races","wins","podiums"]: normalized[key] = Programs.integer(raw.get(key), 1000000000000)
		normalized.podiums = maxi(normalized.wins, normalized.podiums)
		normalized.distanceKm = clampf(Tuning.number(raw.get("distanceKm")), 0, 1000000000)
		normalized.ownedCars = Programs.unique(raw.get("ownedCars"), Programs.CARS)
		if "aurora" not in normalized.ownedCars: normalized.ownedCars.append("aurora")
		for car in catalog.cars:
			var id = car.id
			var purchased = _dict(_dict(raw.get("upgrades")).get(id))
			for part in Tuning.PARTS: normalized.upgrades[id][part] = clampi(int(Tuning.number(purchased.get(part))), 0, 3)
			for category in Tuning.CATEGORIES:
				var max_tier = car.components.get(category, []).size() - 1
				var value = _dict(purchased.get("components")).get(category, 0)
				normalized.upgrades[id].components[category] = clampi(int(Tuning.number(value)), 0, maxi(0, max_tier)) if Tuning.number(value) == floor(Tuning.number(value)) else 0
			var mastery = _dict(_dict(raw.get("mastery")).get(id))
			if not mastery.is_empty():
				var entry = {}
				for key in ["xp","races","wins","bestLapMs"]: entry[key] = Programs.integer(mastery.get(key), 86400000 if key == "bestLapMs" else 1000000000000)
				entry.claimedMilestones = []
				var claimed = mastery.get("claimedMilestones")
				if claimed is Array:
					# JSON decodes integer levels as floats; keep the domain's integer representation.
					for value in claimed:
						if (value is float or value is int) and float(value) in [2.0,4.0,6.0]:
							var level := int(value)
							if level not in entry.claimedMilestones:
								entry.claimedMilestones.append(level)
				normalized.mastery[id] = entry
			normalized.dragRecords[id] = Programs.integer(_dict(raw.get("dragRecords")).get(id), 86400000)
			var workshop = _dict(_dict(raw.get("workshop")).get(id))
			if not workshop.is_empty():
				var entry = {"active":Tuning.validate_setup(car, workshop.get("active"), normalized.upgrades[id]).setup,"saved":[]}
				var saved = workshop.get("saved", [])
				if saved is Array:
					for item in saved.slice(0, 30):
						if not item is Dictionary or not item.get("name") is String or not item.get("setup") is Dictionary or item.setup.get("carId") != id: continue
						var value = {"name":item.name.left(60),"trackId":str(item.get("trackId","apex-park")).left(40),"setup":Tuning.validate_setup(car,item.setup,normalized.upgrades[id]).setup}
						if Tuning.number(item.get("updatedAt")) > 0 and Tuning.number(item.get("updatedAt")) <= 8640000000000000: value.updatedAt = item.updatedAt
						entry.saved.append(value)
				normalized.workshop[id] = entry
		for event in NativeCareer.career_events(catalog):
			var saved = _dict(_dict(raw.get("eventStats")).get(event.id))
			if saved.is_empty(): continue
			var entry = {}
			for key in ["starts","wins","bestPosition","bestDragMs"]: entry[key] = Programs.integer(saved.get(key), 16 if key == "bestPosition" else 86400000 if key == "bestDragMs" else 1000000000000)
			if NativeCareer.LEAGUE_MISSIONS.has(event.id) and saved.get("leagueMissionClaimed",false) == true: entry.leagueMissionClaimed = true
			normalized.eventStats[event.id] = entry
		var progress = _dict(raw.get("leagueProgress"))
		if progress.get("unlockedLeague") in Programs.LEAGUES: normalized.leagueProgress.unlockedLeague = progress.unlockedLeague
		for field in ["ratingByLeague","championshipPointsByLeague","podiumsByLeague"]:
			for id in Programs.LEAGUES: normalized.leagueProgress[field][id] = Programs.integer(_dict(progress.get(field)).get(id), 1000000)
		for field in ["bestEventPoints","bestEventRatingPoints","bestPositionByEvent"]:
			for event in NativeCareer.career_events(catalog):
				var value = Programs.integer(_dict(progress.get(field)).get(event.id), 16 if field == "bestPositionByEvent" else 1000000)
				if value > 0: normalized.leagueProgress[field][event.id] = value
		normalized.programs = Programs.normalize(raw.get("programs"), catalog)
		for id in normalized.dragRecords:
			var time = normalized.dragRecords[id]
			if not time: continue
			if not normalized.programs.venues["drag-strip"].records.has(id): normalized.programs.venues["drag-strip"].records[id] = {"bestLapMs":0,"bestDragMs":0,"rewardedLapMs":0,"rewardedDragMs":0}
			var record = normalized.programs.venues["drag-strip"].records[id]
			if not record.bestDragMs or time < record.bestDragMs: record.bestDragMs = time
			if not record.rewardedDragMs: record.rewardedDragMs = time
		var daily = _dict(raw.get("daily"))
		var ids: Array = []
		for contract in catalog.career.DAILY_CONTRACTS: ids.append(contract.id)
		normalized.daily = {"date":daily.get("date", "") if daily.get("date", "") is String else "","contractIds":Programs.unique(daily.get("contractIds"), ids),"claimed":Programs.unique(daily.get("claimed"), ids)}
		if version == 7: _rebalance(normalized)
	# Native-only one-shot payout receipts do not alter browser career registries.
	var native = _dict(raw.get("native"))
	if native.get("receipts") is Array:
		var receipts: Array = []
		for receipt in native.receipts:
			if receipt is String and not receipt.strip_edges().is_empty() and receipt.length() <= 128 and receipt not in receipts: receipts.append(receipt)
		normalized.native = {"receipts":receipts.slice(maxi(0,receipts.size()-256))}
	var history: Array[String] = []
	if native.get("recentCustomTracks") is Array:
		for id in native.recentCustomTracks.slice(-NativeCareer.CUSTOM_HISTORY_SIZE):
			if id is String and id in Programs.TRACKS: history.append(id)
	if not history.is_empty():
		if not normalized.has("native"): normalized.native = {}
		normalized.native.recentCustomTracks = history
	var prizes := {}
	for id in Programs.LEGACY_LEAGUE_PRIZES:
		var claimed = _dict(native.get("leaguePrizes")).get(id)
		if claimed == "credits" or claimed in Programs.LEGACY_LEAGUE_PRIZES[id].cars:
			prizes[id] = claimed
	if not prizes.is_empty():
		if not normalized.has("native"): normalized.native = {}
		normalized.native.leaguePrizes = prizes
	if native.get("championTrophy") == true:
		if not normalized.has("native"): normalized.native = {}
		normalized.native.championTrophy = true
	if native.get("valley") is Dictionary:
		if not normalized.has("native"): normalized.native = {}
		normalized.native.valley = preload("res://scripts/roam/ledger.gd").normalize(native.valley)
	var completed := Programs.unique(native.get("seasonAwards"), Programs.LEAGUES)
	if not completed.is_empty():
		if not normalized.has("native"): normalized.native = {}
		normalized.native.seasonAwards = completed
	data.clear()
	data.merge(normalized, true)
	return true

func _rebalance(profile: Dictionary) -> void:
	var old = profile.leagueProgress
	var out = catalog.default_profile.leagueProgress.duplicate(true)
	for event in catalog.career.CAREER_EVENTS:
		var position = int(old.bestPositionByEvent.get(event.id, 0))
		if not position: continue
		var field = int(event.opponents) + 1
		var old_points = old.bestEventPoints.get(event.id, 0)
		var index = Programs.LEAGUES.find(event.leagueId)
		var clean = old_points > 0 and old.bestEventRatingPoints.get(event.id, 0) > Tuning.js_round(old_points * [1.0,1.05,1.1,1.15,1.2][index])
		var normalized_rank = (clampi(position, 1, field) - 1) * 7.0 / (field - 1)
		var lower = floori(normalized_rank)
		var upper = mini(7, lower + 1)
		var points_table = [16,12,10,8,6,4,3,2]
		var points = Tuning.js_round(lerpf(points_table[lower], points_table[upper], normalized_rank - lower) * event.get("pointsScale", 1))
		var rating = Tuning.js_round(points * catalog.career.LEAGUES[index].ratingMultiplier) + (1 if clean and points else 0)
		out.bestEventPoints[event.id] = points
		out.bestEventRatingPoints[event.id] = rating
		out.bestPositionByEvent[event.id] = mini(position, field)
		out.championshipPointsByLeague[event.leagueId] += points
		out.ratingByLeague[event.leagueId] += rating
		if position <= 3: out.podiumsByLeague[event.leagueId] += 1
	for index in range(4):
		var league = catalog.career.LEAGUES[index]
		if out.ratingByLeague[league.id] < league.promotionPoints or out.podiumsByLeague[league.id] < league.promotionPodiums or profile.eventStats.get(league.promotionEvent, {}).get("wins", 0) == 0: break
		out.unlockedLeague = Programs.LEAGUES[index + 1]
	profile.leagueProgress = out

static func _dict(value) -> Dictionary:
	return value if value is Dictionary else {}
