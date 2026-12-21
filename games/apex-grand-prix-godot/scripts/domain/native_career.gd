class_name NativeCareer
extends RefCounted

const Tuning = preload("native_tuning.gd")
const Programs = preload("native_programs.gd")
const DIFFICULTY = {"easy":0.75,"normal":1.0,"hard":1.25,"insane":1.55}
const PLACE_CREDITS = [360,270,215,170,140,115,95,75]
const PLACE_XP = [105,75,55,40,30,22,16,12]
# Native showroom unlocks; ownership and previously earned progress are unchanged.
const SHOWROOM_PILOT_LEVELS := {
	"veloce":4,"nord":6,"kerbside":7,"tempest":8,"cinder":10,
	"pinnacle":12,"volt":14,"stratos":17,"apex-gt":20,
}
# Tune only future native payouts. The shared XP curve, mastery, prices,
# and earned balances remain unchanged.
const RACE_CREDITS_SCALE := 0.82
const PILOT_RACE_XP_SCALE := 0.76
const DAILY_CREDITS_SCALE := 0.46
const DAILY_XP_SCALE := 0.38
const REPEAT_EVENT_CREDITS_SCALE := 0.62
const REPEAT_EVENT_XP_SCALE := 0.65
const PAYOUT_DIFFICULTY := {"easy":0.75,"normal":1.0,"hard":1.16,"insane":1.32}
const CUSTOM_HISTORY_SIZE := 5
## Native rounds inherit eligibility and technical rules from a shipped circuit
## round. Keep browser catalog and migration baselines unchanged.
const NATIVE_ROUNDS := [
	{"id":"rookie-harbor","base":"club-sprint","trackId":"port-aurora","title":"Дебют в Порт-Авроре","description":"Два круга на улицах порта. Закрепи место в тройке на второй трассе.","firstWinBonus":{"credits":350,"xp":130}},
	{"id":"rookie-sierra","base":"club-sprint","trackId":"sierra-alta","title":"Кубок предгорья","description":"Зачётный старт в Сьерра-Альта. Смена высоты проверит точность и темп.","firstWinBonus":{"credits":380,"xp":135}},
	{"id":"bronze-harbor","base":"apex-cup","trackId":"port-aurora","title":"Кубок доков","description":"Третий зачётный этап Bronze. На длинных прямых готовь обгон до зоны торможения.","firstWinBonus":{"credits":650,"xp":200}},
	{"id":"silver-summit","base":"port-cup","trackId":"sierra-alta","title":"Горный кубок Silver","description":"Высотный этап Silver. На спуске берегись позднего торможения.","firstWinBonus":{"credits":980,"xp":260}},
	{"id":"gold-harbor","base":"endurance","trackId":"port-aurora","title":"5 кругов Порт-Авроры","description":"Пять зачётных кругов в порту. Стабильный темп решает больше одного обгона.","firstWinBonus":{"credits":1400,"xp":340}},
	{"id":"elite-summit","base":"elite-apex-cup","trackId":"sierra-alta","title":"Финал на Сьерра-Альта","description":"Финальный экзамен в горах: удержи темп и завоюй титул Бриллиантовой лиги.","firstWinBonus":{"credits":2200,"xp":460}},
]
## Optional one-time challenges add variety to each league stage without changing
## its championship scoring, entry rules, or promotion requirements.
const LEAGUE_MISSIONS := {
	"club-sprint":{"title":"Чистый поток","description":"Финишируй чисто и разгонись свыше 165 км/ч.","kind":"clean-speed","target":165.0,"rewardCredits":80,"rewardXp":20},
	"drift-invitational":{"title":"Держи угол","description":"Набери не меньше 24 секунд в заносе за этап.","kind":"drift","target":24.0,"rewardCredits":90,"rewardXp":22},
	"drag-open-night":{"title":"Ночная четверть мили","description":"Пройди 402 м без фальстарта за 17 с или быстрее.","kind":"drag-time","target":17000,"rewardCredits":85,"rewardXp":20},
	"rookie-harbor":{"title":"Подиум на набережной","description":"Финишируй в первой тройке на улицах порта.","kind":"podium","rewardCredits":90,"rewardXp":22},
	"rookie-sierra":{"title":"Без кнопки возврата","description":"Пройди горный этап без возврата машины на трассу.","kind":"no-reset","rewardCredits":90,"rewardXp":22},
	"apex-cup":{"title":"Новый эталон MOTERRAIN Park","description":"Улучши свой лучший круг на этой машине.","kind":"personal-best","rewardCredits":110,"rewardXp":24},
	"sierra-climb":{"title":"Подъём без касаний","description":"Закончи гонку без столкновений с соперниками и барьерами.","kind":"no-contact","rewardCredits":115,"rewardXp":26},
	"drag-city-cup":{"title":"Четверть мили быстрее","description":"Поставь личный рекорд на дистанции 402 метра.","kind":"drag-record","rewardCredits":115,"rewardXp":26},
	"bronze-harbor":{"title":"Поймай поток","description":"Разгонись на портовой прямой минимум до 175 км/ч.","kind":"speed","target":175.0,"rewardCredits":115,"rewardXp":26},
	"port-cup":{"title":"Портовый подиум без касаний","description":"Финишируй в первой тройке чисто, без столкновений и сброса.","kind":"clean-podium","rewardCredits":140,"rewardXp":30},
	"drag-sponsor-trial":{"title":"Закрой контракт первым","description":"Выиграй дуэль без фальстарта.","kind":"drag-win","rewardCredits":145,"rewardXp":30},
	"silver-aurora-cup":{"title":"Заводской темп","description":"Обнови личный круговой рекорд на MOTERRAIN Park.","kind":"personal-best","rewardCredits":145,"rewardXp":30},
	"silver-summit":{"title":"Скорость на перевале","description":"Достигни 165 км/ч и финишируй в горном этапе.","kind":"speed","target":165.0,"rewardCredits":150,"rewardXp":32},
	"endurance":{"title":"Дистанция без ошибок","description":"Закончи все пять кругов без столкновений, сброса и долгих выездов.","kind":"long-clean","rewardCredits":180,"rewardXp":38},
	"gold-aero-cup":{"title":"Горный рекорд","description":"Улучши свой лучший круг на Сьерра-Альта.","kind":"personal-best","rewardCredits":185,"rewardXp":40},
	"drag-gold-cup":{"title":"Золото на 402 метрах","description":"Установи новый личный рекорд на драг-стрипе.","kind":"drag-record","rewardCredits":185,"rewardXp":40},
	"gold-harbor":{"title":"Подъём в таблице","description":"Финишируй в верхней половине участников.","kind":"top-half","rewardCredits":185,"rewardXp":40},
	"drag-apex-final":{"title":"Финальная реакция","description":"Выиграй финальный заезд без фальстарта.","kind":"drag-win","rewardCredits":225,"rewardXp":48},
	"elite-apex-cup":{"title":"Безупречная победа","description":"Выиграй шестикруговой чемпионат чисто.","kind":"clean-win","rewardCredits":240,"rewardXp":50},
	"elite-aurora-cup":{"title":"Подиум без ошибок","description":"Финишируй в первой тройке без столкновений и сброса.","kind":"clean-podium","rewardCredits":235,"rewardXp":50},
	"elite-summit":{"title":"Чистый горный рекорд","description":"Поставь личный рекорд круга без столкновений и сброса.","kind":"clean-record","rewardCredits":245,"rewardXp":52},
}
var catalog: Dictionary
var profile: Dictionary
var _calendar: Array

static func event_difficulty(event: Dictionary, preference: String) -> String:
	# League rounds carry their own tier. A free-race preference must not
	# silently change either the season opponents or the quoted prize.
	if not str(event.get("leagueId","")).is_empty() and DIFFICULTY.has(event.get("difficulty")):
		return event.difficulty
	var minimum := str(event.get("difficulty","easy"))
	return preference if DIFFICULTY.get(preference,0.0) >= DIFFICULTY.get(minimum,1.0) else minimum

func _init(content: Dictionary, data: Dictionary) -> void:
	catalog = content
	profile = data
	_calendar = career_events(content)
	if not profile.has("programs"): profile.programs = Programs.create()
	ensure_daily()

func car(id: String) -> Dictionary:
	for item in catalog.cars:
		if item.id == id: return item
	return {}

func event(id: String) -> Dictionary:
	for item in _calendar:
		if item.id == id: return item
	return {}

static func career_events(content: Dictionary) -> Array:
	var original: Array = content.career.CAREER_EVENTS
	var output := original.duplicate(true)
	for round in NATIVE_ROUNDS:
		for template in original:
			if template.id != round.base: continue
			var item: Dictionary = template.duplicate(true)
			item.merge(round, true)
			item.erase("base")
			item.erase("promotionTrial")
			item.erase("requiresWin")
			item.badge = "%s · ЧЕМПИОНАТ" % str(item.leagueId).to_upper()
			output.append(item)
			break
	for item: Dictionary in output:
		if not item.has("firstWinBonus"): continue
		var sprint: bool = item.mode == "drag"
		item.firstWinBonus = {
			"credits":Tuning.js_round(item.firstWinBonus.credits*(0.50 if sprint else 0.76)),
			"xp":Tuning.js_round(item.firstWinBonus.xp*(0.25 if sprint else 0.76))}
	return output

func league_events(id: String = "") -> Array:
	return _calendar.duplicate() if id.is_empty() else _calendar.filter(func(item): return item.leagueId == id)

static func championship_event(item: Dictionary) -> bool:
	return item.get("mode") == "circuit" and not item.has("driftTargetSeconds")

func league(id: String) -> Dictionary:
	for item in catalog.career.LEAGUES:
		if item.id == id: return item
	return catalog.career.LEAGUES[0]

func league_rules(id: String) -> Dictionary:
	var config := league(id)
	var prize: Dictionary = config.get("seasonPrize", {})
	return {
		"points": maxi(1, int(config.get("promotionPoints", 1))),
		"podiums": maxi(0, int(config.get("promotionPodiums", 0))),
		"venues": maxi(1, int(config.get("promotionVenues", 1))),
		"finalWins": maxi(0, int(config.get("finalWins", 0))),
		"promotionEvent": str(config.get("promotionEvent", "")),
		"credits": maxi(0, int(prize.get("credits", 0))),
		"xp": maxi(0, int(prize.get("xp", 0))),
		"podiumCredits": maxi(0, int(config.get("podiumPrizeCredits", 0))),
	}

func league_mission(event_id: String) -> Dictionary:
	if not LEAGUE_MISSIONS.has(event_id): return {}
	var mission: Dictionary = LEAGUE_MISSIONS[event_id].duplicate(true)
	mission["claimed"] = bool(profile.eventStats.get(event_id,{}).get("leagueMissionClaimed",false))
	return mission

func league_class_summary(id: String) -> String:
	var circuit: Array[String] = []
	var drag: Array[String] = []
	for item in league_events(id):
		var classes: Array[String] = drag if item.get("mode", "") == "drag" else circuit
		for value in item.get("allowedClasses", []):
			var class_id := str(value)
			if class_id not in classes: classes.append(class_id)
	var order := ["C", "B", "A", "S", "X"]
	for classes in [circuit, drag]:
		classes.sort_custom(func(a: String, b: String) -> bool: return order.find(a) < order.find(b))
	var parts: Array[String] = []
	if not circuit.is_empty(): parts.append("Кольцо " + "/".join(circuit))
	if not drag.is_empty(): parts.append("Драг " + "/".join(drag))
	return "   ·   ".join(parts)

static func xp_for_level(pilot_level: int) -> int:
	var n = maxi(0, pilot_level - 1)
	return 180 * n + 100 * n * n

const MAX_PILOT_LEVEL := 99

static func level(xp: float = 0) -> int:
	var out = 1
	while out < MAX_PILOT_LEVEL and xp >= xp_for_level(out + 1): out += 1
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
		out.level = int(SHOWROOM_PILOT_LEVELS.get(id,int(item.level)))
		out.missingXp = maxi(0, ceili(xp_for_level(out.level) - float(profile.xp)))
		out.canBuy = not out.owned and out.missingCredits == 0 and out.playerLevel >= out.level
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
	if not id.is_empty() and (id not in Programs.CARS or id in profile.ownedCars): return false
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
			output.next = Programs.medal_reward(medal)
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
				item.credits = Tuning.js_round(item.credits * DAILY_CREDITS_SCALE)
				item.xp = Tuning.js_round(item.xp * DAILY_XP_SCALE)
				match id:
					"finish": item.text = "Финишировать в кольцевом заезде"
					"podium": item.text = "В кольцевом заезде финишировать в тройке, опередив соперника"
					"win": item.text = "Выиграть кольцевую гонку с соперниками"
					"clean": item.text = "Чисто финишировать в кольцевом заезде"
					"speed": item.text = "Разогнаться до 180 км/ч в кольцевом заезде"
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
	# Promotion is already a driving gate. Do not make a newly promoted
	# driver earn ordinary XP before they can race the new championship.
	var level_unlocked = championship_event(item) or level(profile.xp) >= item.get("unlockLevel", item.get("level", 1))
	var previous_won = not item.has("requiresWin") or profile.eventStats.get(item.get("requiresWin", ""), {}).get("wins", 0) > 0
	var inspection = inspect_entry(car_id, id)
	return {"event":item,"leagueUnlocked":league_unlocked,"levelUnlocked":level_unlocked,"previousWon":previous_won,"unlocked":league_unlocked and level_unlocked and previous_won,"inspection":inspection,"canEnter":league_unlocked and level_unlocked and previous_won and inspection.ok}

func record_event_start(id: String) -> bool:
	if event(id).is_empty(): return false
	if not profile.eventStats.has(id): profile.eventStats[id] = {"starts":0,"wins":0,"bestPosition":0}
	profile.eventStats[id].starts += 1
	return true

func promotion_progress(id: String = "") -> Dictionary:
	var current := league(profile.leagueProgress.unlockedLeague if id.is_empty() else id).duplicate()
	var rules := league_rules(current.id)
	var progress: Dictionary = profile.leagueProgress
	var elite: bool = current.id == "apex-elite"
	current.promotionPoints = rules.points
	current.promotionPodiums = rules.podiums
	current.promotionVenues = rules.venues
	var current_index: int = Programs.LEAGUES.find(current.id)
	var unlocked_index: int = Programs.LEAGUES.find(progress.unlockedLeague)
	var promoted: bool = current_index < unlocked_index
	var points := 0
	var championship := 0
	var podiums := 0
	var wins := 0
	var venues: Array[String] = []
	var rounds: Array[Dictionary] = []
	for item in league_events(current.id):
		var counts := championship_event(item)
		var position := int(progress.bestPositionByEvent.get(item.id,0))
		var best_rating := int(progress.bestEventRatingPoints.get(item.id,0))
		var best_points := int(progress.bestEventPoints.get(item.id,0))
		var won := int(profile.eventStats.get(item.id,{}).get("wins",0)) > 0
		rounds.append({"event":item,"bestPosition":position,"bestRating":best_rating if counts else 0,"countsForPromotion":counts,"validResult":position > 0,"won":won})
		if not counts: continue
		points += best_rating
		championship += best_points
		if position > 0 and item.trackId not in venues: venues.append(item.trackId)
		if position > 0 and position <= 3: podiums += 1
		if won: wins += 1
	# Pre-season saves can contain side-cup points in their league aggregate.
	# Keep that historic tally visible and give a bounded head start, but the
	# revised track, podium and control-race criteria still need to be earned.
	var historical_points := int(progress.ratingByLeague.get(current.id,0))
	var carryover := clampi(historical_points-points,0,floori(float(rules.points)*0.25))
	points += carryover
	var trial_event := str(rules.promotionEvent)
	var trial_won: bool = not trial_event.is_empty() and profile.eventStats.get(trial_event, {}).get("wins", 0) > 0
	var objectives := [
		_objective("rating","Рейтинг",points,rules.points,promoted),
		_objective("venues","Трассы в зачёте",venues.size(),rules.venues,promoted),
		_objective("podiums","Подиумы на этапах",podiums,rules.podiums,promoted),
	]
	if not trial_event.is_empty():
		var trial: Dictionary = event(trial_event)
		objectives.append(_objective("trial","Победа: " + str(trial.get("title", "контрольная гонка")),int(trial_won),1,promoted))
	if elite: objectives.append(_objective("wins","Победы на разных этапах",wins,rules.finalWins,false))
	var ready: bool = current_index == unlocked_index and objectives.all(func(step): return step.complete)
	var earned: bool = current.id in profile.get("native",{}).get("seasonAwards",[])
	return {"league":current,"points":points,"historicalPoints":historical_points,"carryoverPoints":carryover,"remainingPoints":maxi(0,rules.points-points) if not promoted else 0,"championshipPoints":championship,"podiums":podiums,"remainingPodiums":maxi(0,rules.podiums-podiums) if not promoted else 0,"trialWon":trial_won,"ready":ready and not elite,"promoted":promoted,"seasonComplete":promoted or earned or (elite and ready),"objectives":objectives,"eventProgress":rounds,"seasonReward":{"credits":rules.credits,"xp":rules.xp,"earned":earned,"available":not earned and not promoted}}

static func _objective(key: String, label: String, current: int, target: int, preserved: bool) -> Dictionary:
	return {"key":key,"label":label,"current":current,"target":target,"complete":preserved or current >= target}

func champion_trophy() -> Dictionary:
	return {
		"unlocked":profile.leagueProgress.unlockedLeague == "apex-elite" and promotion_progress("apex-elite").seasonComplete,
		"claimed":profile.get("native",{}).get("championTrophy",false) == true,
	}

func champion_medal() -> Dictionary:
	if not champion_trophy().unlocked: return {}
	return {"id":"apex-legend","tooltip":"Медаль «Легенда Apex» за завершение Бриллиантовой лиги"}

func claim_champion_trophy() -> bool:
	var trophy := champion_trophy()
	if not trophy.unlocked or trophy.claimed: return false
	if not profile.has("native"): profile.native = {}
	profile.native.championTrophy = true
	return true

# Read-only check for a legal car without any installed upgrades. Some series
# require Sport tyres, which are free; this does not change the player's setup.
func entry_factory_setup(item: Dictionary, car_id: String) -> Dictionary:
	var spec := car(car_id)
	if spec.is_empty(): return {}
	var setup := Tuning.factory_setup(spec)
	for compound in [setup.get("compound","sport"),"sport","road"]:
		setup.compound = compound
		if Tuning.inspection(spec,setup,{},item,catalog.regulations).ok: return setup
	return {}

func eligible_stock_cars(item: Dictionary) -> Array[Dictionary]:
	var output: Array[Dictionary] = []
	for spec: Dictionary in catalog.cars:
		var setup := entry_factory_setup(item,str(spec.id))
		if setup.is_empty(): continue
		var technical_class: Dictionary = Tuning.classification(spec,setup)
		output.append({"id":spec.id,"name":spec.name,"classId":technical_class.classId})
	return output

func entry_car_for(item: Dictionary,selected: String) -> String:
	if selected in profile.ownedCars and event_status(item.id,selected).canEnter: return selected
	for owned in profile.ownedCars:
		if owned != selected and event_status(item.id,owned).canEnter: return owned
	if selected in profile.ownedCars and not entry_factory_setup(item,selected).is_empty(): return selected
	for owned in profile.ownedCars:
		if owned != selected and not entry_factory_setup(item,owned).is_empty(): return owned
	return selected

func entry_purchase_for(item: Dictionary) -> Dictionary:
	for owned in profile.ownedCars:
		if event_status(item.id,owned).inspection.ok or not entry_factory_setup(item,owned).is_empty(): return {}
	var offer := {}
	for entry in catalog.career.CAR_CATALOG:
		if not offer.is_empty() and float(entry.price) >= float(offer.price): continue
		if not entry_factory_setup(item,entry.id).is_empty():
			offer = car_status(entry.id)
	return offer

# Recommend the next result that can advance this profile, using the same entry
# inspection and personal bests that the championship uses when awarding points.
func next_season_event(car_id: String) -> Dictionary:
	var progress := promotion_progress()
	var best_score := -INF
	var choice := {}
	for item in league_events(progress.league.id):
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
		if championship_event(item) and best == 0:
			task = "Финишируй на новой зачётной трассе"
			priority = 65
		if championship_event(item) and progress.remainingPoints > 0 and gain > 0:
			var previous := int(profile.leagueProgress.bestEventRatingPoints.get(item.id,0))
			var needed := mini(int(progress.remainingPoints),gain)
			task = "Выиграй и проведи чистый заезд"
			for place in range(int(item.opponents)+1,0,-1):
				if int(league_points(item,place,int(item.opponents)+1).ratingPoints) >= previous+needed:
					task = "Выиграй заезд" if place == 1 else "Финишируй не ниже %d-го места" % place
					break
			priority = maxi(priority,40 + mini(gain,19))
		if championship_event(item) and progress.remainingPodiums > 0 and (best == 0 or best > 3):
			task = "Финишируй в первой тройке"
			priority = 70
		if item.id == progress.league.promotionEvent and not progress.trialWon:
			task = "Выиграй контрольный этап"
			priority = 90
		elif not progress.seasonComplete and championship_event(item) and wins == 0 and progress.league.id == "apex-elite":
			task = "Выиграй ещё один этап финала"
			priority = 82
		if not championship_event(item): priority -= 60
		var score := float(priority)
		if event_status(item.id,entry_car).canEnter: score += 200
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

func _season_entry_reason(item: Dictionary, result: Dictionary, raw: Dictionary) -> String:
	if result.falseStart and result.mode == "drag": return "false-start"
	var field := int(item.opponents) + 1
	if result.participants != field or result.opponents != int(item.opponents) or int(raw.position) != result.position:
		return "wrong-field"
	if str(result.trackId) != item.trackId or result.mode != item.mode or result.laps != int(item.laps):
		return "wrong-format"
	# A result already earned in a harder field remains eligible.
	if DIFFICULTY[result.difficulty] < DIFFICULTY.get(item.get("difficulty","easy"),1.0):
		return "below-difficulty"
	if str(result.carId) not in profile.ownedCars or not event_status(item.id, result.carId).canEnter:
		return "ineligible-entry"
	return ""

func event_reward_preview(item: Dictionary, difficulty: String) -> Dictionary:
	# Quote only the core finish purse and separate conditional first win.
	var result := {"position":1,"participants":int(item.opponents)+1,"opponents":item.opponents,
		"laps":item.laps,"trackId":item.trackId,"mode":item.mode,"difficulty":event_difficulty(item,difficulty)}
	var row := _range_preview(item,result,true)
	var wins := int(profile.eventStats.get(item.id,{}).get("wins",0))
	var first_win: Dictionary = item.get("firstWinBonus",{}) if wins == 0 and result.opponents > 0 else {}
	var earned_rating := int(profile.leagueProgress.bestEventRatingPoints.get(item.id,0))
	var rating := maxi(0,int(league_points(item,1,result.participants,true).ratingPoints)-earned_rating) if championship_event(item) else 0
	row.merge({"credits":row.creditsMax,"xp":row.xpMax,"rating":rating,"firstWin":first_win,"championship":championship_event(item)})
	return row

func free_reward_preview(options: Dictionary) -> Dictionary:
	if options.get("sessionKind","") in ["practice","qualifying"]:
		return {"creditsMin":0,"creditsMax":0,"xpMin":0,"xpMax":0,"practice":true,"repeat":false,"solo":true}
	var result := {"position":1,"opponents":clampi(int(options.get("opponents",0)),0,8),
		"laps":clampi(int(options.get("laps",1)),1,8),"trackId":options.get("trackId","apex-park"),
		"mode":options.get("mode","circuit"),"difficulty":options.get("difficulty","normal")}
	result.participants = int(result.opponents)+1
	return _range_preview({},result,false)

func _range_preview(item: Dictionary,result: Dictionary,event_valid: bool) -> Dictionary:
	var best := _race_purse(item,result,event_valid,true,true)
	var last := result.duplicate(true)
	last.position = result.participants
	# Missing a drifting objective is still a finish, but not a cup result.
	var worst := _race_purse(item,last,event_valid,false,not item.has("driftTargetSeconds"))
	return {"creditsMin":worst.credits,"creditsMax":best.credits,"xpMin":worst.xp,"xpMax":best.xp,
		"solo":int(result.opponents) == 0,"practice":false,"repeat":best.repeatCustom}

func recommended_custom_track() -> String:
	var recent: Array = profile.get("native",{}).get("recentCustomTracks",[])
	var best := "apex-park"
	for id: String in ["sierra-alta","port-aurora"]:
		if recent.count(id) < recent.count(best): best = id
	return best

func _repeated_custom(track_id: String) -> bool:
	var recent: Array = profile.get("native",{}).get("recentCustomTracks",[])
	return recent.count(track_id) >= 2

func _remember_custom(track_id: String) -> void:
	if not profile.has("native"): profile.native = {}
	var recent: Array = profile.native.get("recentCustomTracks",[])
	recent.append(track_id)
	profile.native.recentCustomTracks = recent.slice(maxi(0,recent.size()-CUSTOM_HISTORY_SIZE))

func _race_purse(item: Dictionary,result: Dictionary,valid_event: bool,clean: bool,goal_met: bool) -> Dictionary:
	var event_id: String = item.get("id","")
	var payout_options := result.duplicate(true)
	payout_options.clean = clean
	var competitive := int(result.opponents) > 0 and int(result.participants) > 1
	var drag: bool = result.get("mode") == "drag"
	var counts := valid_event and goal_met
	var reward_scale := float(item.get("rewardScale",1.0)) if counts else 1.0
	# Stronger formats and difficulties still pay more, but no longer multiply
	# an already long late-league race into a second season prize.
	payout_options.rewardScale = lerpf(1.0,reward_scale,0.42)
	var payout := calculate_reward(payout_options)
	var difficulty := str(result.get("difficulty","normal"))
	var challenge_target := float(PAYOUT_DIFFICULTY.get(difficulty,1.0))
	if challenge_target > 1.0:
		var finish_rank := float(int(result.position)-1) / maxi(1,int(result.participants)-1)
		challenge_target = lerpf(1.0,challenge_target,1.0-0.75*finish_rank)
	var challenge := challenge_target / float(DIFFICULTY.get(difficulty,1.0))
	var cash_scale := RACE_CREDITS_SCALE * challenge
	var xp_scale := PILOT_RACE_XP_SCALE * challenge
	var repeat_custom := false
	if event_id.is_empty() and competitive:
		repeat_custom = _repeated_custom(str(result.trackId))
		# Circuit custom races supply a parallel route to the garage. Short
		# drag duels and repeating the same circuit are not optimal farms.
		if drag:
			cash_scale *= 0.80 if not repeat_custom else 0.50
			xp_scale *= 0.84 if not repeat_custom else 0.52
		else:
			cash_scale *= 1.06 if not repeat_custom else 0.76
			xp_scale *= 1.10 if not repeat_custom else 0.78
			if not repeat_custom and int(result.laps) >= 4 and int(result.opponents) >= 5 and int(result.position) < int(result.participants):
				xp_scale *= 1.12
	elif not competitive:
		cash_scale *= 0.58
		xp_scale *= 0.52
	if counts and championship_event(item):
		xp_scale *= 0.90
	if valid_event and not goal_met:
		cash_scale *= 0.55
		xp_scale *= 0.52
	if result.get("falseStart",false):
		cash_scale *= 0.28
		xp_scale *= 0.20
	var old_best := int(profile.leagueProgress.bestPositionByEvent.get(event_id,0))
	var old_rating := int(profile.leagueProgress.bestEventRatingPoints.get(event_id,0))
	var race_credits := maxi(1,Tuning.js_round(payout.credits*cash_scale))
	var pilot_xp := maxi(1,Tuning.js_round(payout.xp*xp_scale))
	var repeat_event := false
	if counts and old_best > 0:
		var quote := league_points(item,result.position,result.participants,clean)
		if result.position >= old_best and int(quote.ratingPoints) <= old_rating:
			race_credits = maxi(1,Tuning.js_round(race_credits*REPEAT_EVENT_CREDITS_SCALE))
			pilot_xp = maxi(1,Tuning.js_round(pilot_xp*REPEAT_EVENT_XP_SCALE))
			repeat_event = true
	var mastery_scale := 0.0 if result.get("falseStart",false) else (0.54 if not competitive else (0.70 if repeat_custom or repeat_event else 1.0))
	return {"credits":race_credits,"xp":pilot_xp,"repeatPilotXp":repeat_event,
		"repeatCustom":repeat_custom,"masteryXp":maxi(0,Tuning.js_round(payout.xp*mastery_scale))}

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
	var competitive = result.participants > 1 and result.opponents > 0 and not result.falseStart
	var item := event(str(result.get("eventId", "")))
	var event_id: String = item.get("id", "")
	var entry_reason := _season_entry_reason(item,result,raw) if not item.is_empty() else ""
	var valid_event: bool = not item.is_empty() and entry_reason.is_empty()
	var goal_met = not item.has("driftTargetSeconds") or result.driftSeconds >= item.driftTargetSeconds
	var purse := _race_purse(item,result,valid_event,clean,goal_met)
	if event_id.is_empty() and str(result.get("eventId","")).is_empty() and competitive:
		_remember_custom(str(result.trackId))
	var race_credits: int = purse.credits
	var pilot_xp: int = purse.xp
	var repeat_event_xp: bool = purse.repeatPilotXp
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
	var record_bonus = clean and personal_best and (baseline == 0 or baseline-record_time >= maxf(50,baseline*0.005))
	var record_credits := (35 if drag else 75) if record_bonus else 0
	var bonus_credits = record_credits
	var bonus_xp = (8 if drag else 25) if record_bonus else 0
	profile.races += 1
	if competitive and result.position == 1:
		profile.wins += 1
		mastery.wins += 1
	if competitive and result.position <= 3 and result.position < result.participants: profile.podiums += 1
	profile.distanceKm += result.distanceKm
	mastery.races += 1
	mastery.xp += purse.masteryXp
	if not drag and result.bestLapMs > 0 and (mastery.bestLapMs == 0 or result.bestLapMs < mastery.bestLapMs): mastery.bestLapMs = result.bestLapMs
	if new_drag: profile.dragRecords[id] = result.dragTimeMs
	var mastery_rewards: Array = []
	var current_mastery = mastery_level(mastery.xp)
	for milestone in catalog.career.CAR_MASTERY_REWARDS:
		if milestone.level <= previous_mastery or milestone.level > current_mastery or milestone.level in mastery.claimedMilestones: continue
		mastery.claimedMilestones.append(milestone.level)
		var earned: Dictionary = milestone.duplicate(true)
		earned.credits = Tuning.js_round(milestone.credits*0.76)
		earned.xp = Tuning.js_round(milestone.xp*0.68)
		mastery_rewards.append(earned)
		bonus_credits += earned.credits
		bonus_xp += earned.xp
	var claimed: Array = []
	for contract in daily_contracts():
		if result.falseStart or contract.complete or not _contract_met(contract.id,result,competitive,clean,personal_best,new_drag): continue
		profile.daily.claimed.append(contract.id)
		claimed.append(contract)
		bonus_credits += contract.credits
		bonus_xp += contract.xp
	var first_clear = false
	if valid_event:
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
	var league_award = _record_league(item,result,clean,goal_met) if valid_event else {}
	var league_mission_award := _record_league_mission(item,result,clean,personal_best,new_drag) if valid_event else {}
	bonus_credits += int(league_mission_award.get("awardedCredits",0))
	bonus_xp += int(league_mission_award.get("awardedXp",0))
	var feedback = league_award if not league_award.is_empty() else {"eventId":event_id,"leagueId":item.get("leagueId",""),"eligible":false,"reason":entry_reason if not entry_reason.is_empty() else "free-race","pointsAdded":0,"ratingAdded":0}
	var class_bonus := int(league_award.get("podiumCredits",0))
	var season: Dictionary = league_award.get("seasonPrize",{})
	bonus_credits += class_bonus+int(season.get("credits",0))
	bonus_xp += int(season.get("xp",0))
	var program_reward = Programs.record(profile,result,{"competitive":competitive,"clean":clean,"goalMet":goal_met,"recordBonus":record_bonus,"recordBaseline":baseline,"custom":str(result.get("eventId","")).is_empty()},catalog)
	bonus_credits += program_reward.credits
	bonus_xp += program_reward.xp
	profile.credits += race_credits + bonus_credits
	profile.xp += pilot_xp + bonus_xp
	var reward := {"credits":race_credits+bonus_credits,"raceCredits":race_credits,"bonusCredits":bonus_credits,"xp":pilot_xp+bonus_xp,"raceXp":pilot_xp,"bonusXp":bonus_xp,"recordBonusCredits":record_credits,"programAwards":program_reward.awards,"clean":clean,"newPersonalBest":personal_best and not drag,"claimedContracts":claimed,"masteryRewards":mastery_rewards,"masteryLevel":current_mastery,"previousLevel":previous_level,"level":level(profile.xp),"eventId":event_id,"eventGoalMet":goal_met,"eventFirstClear":first_clear,"leagueAward":league_award if not league_award.is_empty() else null,"leagueFeedback":feedback,"leaguePromotion":league_award.get("promotion"),"leagueMission":league_mission_award,"newDragRecord":new_drag,"dragRecordMs":profile.dragRecords.get(id,0)}
	if repeat_event_xp:
		reward.repeatPilotXp = true
	if purse.repeatCustom:
		reward.repeatCustom = true
	return reward

func _record_league_mission(item: Dictionary,result: Dictionary,clean: bool,personal_best: bool,new_drag: bool) -> Dictionary:
	var mission := league_mission(str(item.get("id","")))
	if mission.is_empty(): return {}
	mission["completed"] = false
	mission["alreadyCompleted"] = bool(mission.get("claimed",false))
	mission["awardedCredits"] = 0
	mission["awardedXp"] = 0
	if mission.alreadyCompleted: return mission
	var done := false
	match str(mission.get("kind","")):
		"clean-speed": done = clean and float(result.get("topSpeedKmh",0.0)) > float(mission.get("target",0.0))
		"drift": done = bool(result.get("hasCleanTelemetry",false)) and float(result.get("driftSeconds",0.0)) >= float(mission.get("target",0.0))
		"drag-time": done = result.get("mode","") == "drag" and not bool(result.get("falseStart",false)) and int(result.get("dragTimeMs",0)) > 0 and int(result.get("dragTimeMs",0)) <= int(mission.get("target",0))
		"podium": done = int(result.get("participants",0)) > 1 and int(result.get("position",16)) <= 3
		"no-reset": done = bool(result.get("hasCleanTelemetry",false)) and int(result.get("resets",0)) == 0
		"personal-best": done = personal_best and result.get("mode","") == "circuit"
		"no-contact": done = bool(result.get("hasCleanTelemetry",false)) and int(result.get("collisions",0)) == 0 and not bool(result.get("falseStart",false))
		"drag-record": done = new_drag
		"speed": done = bool(result.get("hasCleanTelemetry",false)) and float(result.get("topSpeedKmh",0.0)) >= float(mission.get("target",0.0))
		"clean-podium": done = clean and int(result.get("participants",0)) > 1 and int(result.get("position",16)) <= 3
		"drag-win": done = result.get("mode","") == "drag" and int(result.get("participants",0)) > 1 and int(result.get("position",16)) == 1 and not bool(result.get("falseStart",false))
		"long-clean": done = clean and result.get("mode","") == "circuit" and int(result.get("laps",0)) >= 5
		"top-half": done = int(result.get("participants",0)) > 1 and int(result.get("position",16)) <= ceili(float(result.get("participants",1))/2.0)
		"clean-win": done = clean and int(result.get("participants",0)) > 1 and int(result.get("position",16)) == 1
		"clean-record": done = clean and personal_best and result.get("mode","") == "circuit"
	mission["completed"] = done
	if not done: return mission
	mission["claimed"] = true
	mission["awardedCredits"] = int(mission.get("rewardCredits",0))
	mission["awardedXp"] = int(mission.get("rewardXp",0))
	var stat: Dictionary = profile.eventStats.get(str(item.id),{})
	stat["leagueMissionClaimed"] = true
	profile.eventStats[str(item.id)] = stat
	return mission

func _record_league(item: Dictionary, result: Dictionary, clean: bool, goal_met: bool) -> Dictionary:
	var p = profile.leagueProgress
	var rules := league_rules(item.leagueId)
	var counts := championship_event(item)
	var previous_position = p.bestPositionByEvent.get(item.id,0)
	var previous_rating = p.bestEventRatingPoints.get(item.id,0)
	if not goal_met:
		return {"eventId":item.id,"leagueId":item.leagueId,"eligible":true,"reason":"goal-not-met","points":0,"ratingPoints":0,"pointsAdded":0,"ratingAdded":0,"previousBestPosition":previous_position,"previousBestRating":previous_rating,"actualDriftSeconds":result.driftSeconds,"requiredDriftSeconds":item.get("driftTargetSeconds",0),"goalMet":false,"promotion":null,"countsForPromotion":championship_event(item),"podiumCredits":0,"seasonPrize":{}}
	var award = league_points(item,result.position,result.participants,clean)
	var old_points = p.bestEventPoints.get(item.id,0)
	var better = award.points > old_points or (award.points == old_points and award.points > 0 and (not previous_position or result.position < previous_position)) or award.ratingPoints > previous_rating
	var reason = "first-result" if not previous_position else "improved-result" if better else "best-not-improved"
	if better:
		p.bestEventPoints[item.id] = maxi(award.points,old_points)
		p.bestEventRatingPoints[item.id] = maxi(award.ratingPoints,previous_rating)
		p.bestPositionByEvent[item.id] = mini(previous_position,result.position) if previous_position else result.position
		if counts:
			p.championshipPointsByLeague[item.leagueId] += maxi(0,award.points-old_points)
			p.ratingByLeague[item.leagueId] += maxi(0,award.ratingPoints-previous_rating)
			if result.position <= 3 and (not previous_position or previous_position > 3): p.podiumsByLeague[item.leagueId] += 1
	var promotion = null
	var season_prize := {}
	var podium_credits: int = rules.podiumCredits if counts and better and result.position <= 3 and (not previous_position or previous_position > 3) else 0
	var current := promotion_progress()
	if counts and current.league.id == item.leagueId and (current.ready or current.seasonComplete) and current.seasonReward.available:
		if not profile.has("native"): profile.native = {}
		if not profile.native.has("seasonAwards"): profile.native.seasonAwards = []
		profile.native.seasonAwards.append(current.league.id)
		season_prize = {"leagueId":current.league.id,"credits":current.seasonReward.credits,"xp":current.seasonReward.xp}
		var index: int = Programs.LEAGUES.find(current.league.id)
		if index < Programs.LEAGUES.size()-1:
			var next := league(Programs.LEAGUES[index+1])
			p.unlockedLeague = next.id
			promotion = {"from":current.league.id,"to":next.id,"name":next.name,"credits":season_prize.credits,"xp":season_prize.xp}
	return {"eventId":item.id,"leagueId":item.leagueId,"points":award.points if counts else 0,"ratingPoints":award.ratingPoints if counts else 0,"eligible":true,"reason":reason,"pointsAdded":maxi(0,award.points-old_points) if better and counts else 0,"ratingAdded":maxi(0,award.ratingPoints-previous_rating) if better and counts else 0,"previousBestPosition":previous_position,"previousBestRating":previous_rating,"bestPosition":p.bestPositionByEvent.get(item.id,0),"unlockedLeague":p.unlockedLeague,"promotion":promotion,"goalMet":true,"countsForPromotion":counts,"podiumCredits":podium_credits,"seasonPrize":season_prize}

static func _contract_met(id: String, result: Dictionary, competitive: bool, clean: bool, personal_best: bool, new_drag: bool) -> bool:
	if result.mode == "drag" and id not in ["drag-finish","drag-record"]: return false
	match id:
		"finish": return true
		"podium": return competitive and result.position <= 3 and result.position < result.participants
		"win": return competitive and result.position == 1
		"clean": return clean
		"drift": return result.driftSeconds >= 8
		"speed": return result.topSpeedKmh >= 180
		"personal-best": return result.mode != "drag" and personal_best
		"drag-finish": return result.mode == "drag" and not result.falseStart
		"drag-record": return new_drag
		"new-track": return result.trackId in ["sierra-alta","port-aurora"] and result.mode != "drag"
	return false
