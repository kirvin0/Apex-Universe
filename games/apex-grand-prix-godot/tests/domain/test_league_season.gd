extends SceneTree

var catalog: Dictionary
var failures := 0
var checks := 0
const Tuning = preload("res://scripts/domain/native_tuning.gd")
const EXPECTED_STOCK_CLASSES := {"aurora":"C","veloce":"B","nord":"B","kerbside":"C","tempest":"A","cinder":"A","volt":"A","pinnacle":"S","stratos":"S","apex-gt":"X"}

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func fresh() -> NativeCareer:
	var profile := NativeProfile.new(catalog)
	return NativeCareer.new(catalog,profile.data)

func sample(item: Dictionary, car_id: String, place: int, clean := true) -> Dictionary:
	return {"eventId":item.id,"carId":car_id,"mode":item.mode,"trackId":item.trackId,"position":place,"participants":int(item.opponents)+1,"opponents":item.opponents,"laps":item.laps,"difficulty":item.difficulty,"bestLapMs":82000,"dragTimeMs":12000,"offTrackSeconds":0.0,"collisions":0 if clean else 1,"resets":0,"distanceKm":5.3}

func finish(career: NativeCareer, id: String, place: int, clean := true) -> Dictionary:
	var item := career.event(id)
	var car_id := career.entry_car_for(item,"aurora")
	var status := career.event_status(id,car_id)
	if not status.canEnter:
		# A factory road compound cannot enter APEX Pro; sport tyres are
		# a free setup selection, not another purchase or an XP gate.
		for owned: String in career.profile.ownedCars:
			var setup := career.active_setup(owned)
			setup.compound = "sport"
			career.update_setup(owned,setup)
		car_id = career.entry_car_for(item,"aurora")
	check(career.event_status(id,car_id).canEnter,"An owned or awarded car must be eligible for %s (%s)" % [id,car_id])
	var result := career.record_race(sample(item,car_id,place,clean))
	check(result.get("leagueFeedback",{}).get("eligible",false),"Legitimate finish must settle: " + id)
	return result

func check_daily_contracts() -> void:
	var pilot := fresh()
	pilot.profile.daily.contractIds = ["finish","podium","win"]
	var solo := sample(pilot.event("club-sprint"),"aurora",1)
	solo.erase("eventId")
	solo.opponents = 0
	solo.participants = 1
	var quoted_finish: Dictionary = pilot.daily_contracts()[0]
	var solo_reward := pilot.record_race(solo)
	check(quoted_finish.credits == 101 and quoted_finish.xp == 27 and solo_reward.claimedContracts[0] == quoted_finish,"Daily preview and settlement use the same reduced contract award")
	check(pilot.profile.daily.claimed == ["finish"] and solo_reward.raceCredits > 0,"Solo race pays a purse and daily finish, never daily win or podium")
	pilot.record_race(sample(pilot.event("drag-open-night"),"aurora",2))
	check(pilot.profile.daily.claimed == ["finish"],"Second out of two is not a daily podium")
	pilot.record_race(sample(pilot.event("club-sprint"),"aurora",3))
	check(pilot.profile.daily.claimed == ["finish","podium"],"Third out of four earns the daily podium")
	pilot.record_race(sample(pilot.event("drag-open-night"),"aurora",1))
	check(pilot.profile.daily.claimed == ["finish","podium"],"A head-to-head win does not pay circuit dailies")
	var replay := pilot.record_race(solo)
	check(replay.claimedContracts.is_empty(),"Replays cannot claim the same daily prize again")
	var clean_pilot := fresh()
	clean_pilot.profile.daily.contractIds = ["clean","podium","win"]
	solo.erase("collisions")
	clean_pilot.record_race(solo)
	check(clean_pilot.profile.daily.claimed.is_empty(),"Missing telemetry does not count as a clean daily race")
	solo.collisions = 0
	clean_pilot.record_race(solo)
	check(clean_pilot.profile.daily.claimed == ["clean"],"A clean solo finish still satisfies the daily clean driving challenge")

func run() -> void:
	catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	check_daily_contracts()
	var league_config: Dictionary = {}
	for league: Dictionary in catalog.career.LEAGUES: league_config[league.id] = league
	var expected_targets := {"rookie":24,"bronze":40,"silver":45,"gold":50,"apex-elite":58}
	var minimum_car_price := 999999
	for offer: Dictionary in catalog.career.CAR_CATALOG:
		if int(offer.price) > 0: minimum_car_price = mini(minimum_car_price,int(offer.price))
	for car: Dictionary in catalog.cars:
		var stock_class: Dictionary = Tuning.classification(car,Tuning.factory_setup(car))
		check(stock_class.classId == EXPECTED_STOCK_CLASSES.get(car.id,""),"Factory class is known for %s" % car.id)
	for league_id: String in NativePrograms.LEAGUES:
		var config: Dictionary = league_config[league_id]
		var rules := fresh().league_rules(league_id)
		var prize: Dictionary = config.get("seasonPrize",{})
		check(int(rules.points) == expected_targets[league_id] and int(rules.venues) == 3,"%s uses its configured promotion target and three distinct venues" % league_id)
		check(int(prize.get("credits",0)) > 0 and int(prize.get("xp",0)) > 0 and int(prize.credits) < minimum_car_price,"%s has a modest, explicit one-time season prize" % league_id)
		var audit := fresh()
		for event: Dictionary in audit.league_events(league_id):
			var legal: Array[Dictionary] = audit.eligible_stock_cars(event)
			check(not legal.is_empty(),"Every %s event has a factory-legal car: %s" % [league_id,event.id])
			for eligible: Dictionary in legal:
				check(eligible.classId in event.allowedClasses,"%s matches the declared class at %s" % [eligible.id,event.id])
	var weak := fresh()
	var first := finish(weak,"club-sprint",4,false)
	var credits: int = weak.profile.credits
	var replay := finish(weak,"club-sprint",4,false)
	check(replay.leagueAward.ratingAdded == 0 and replay.leagueAward.podiumCredits == 0,"No repeat rating or podium purse")
	check(replay.raceCredits > 0 and replay.raceCredits < first.raceCredits and weak.profile.credits > credits,"Repeated finishes still pay a smaller recovery purse")
	var bad := sample(weak.event("club-sprint"),"aurora",1)
	bad.trackId = "sierra-alta"
	check(weak.record_race(bad).leagueFeedback.reason == "wrong-format","Another track cannot count for this event")
	bad = sample(weak.event("club-sprint"),"aurora",1)
	bad.position = 99
	check(weak.record_race(bad).leagueFeedback.reason == "wrong-field","Out-of-range podium is not normalized into league progress")
	var drag := finish(weak,"drag-open-night",2)
	check(not drag.leagueAward.countsForPromotion and weak.promotion_progress().podiums == 0,"Losing a head-to-head does not count as a championship podium")
	var drift := finish(weak,"drift-invitational",2)
	check(drift.leagueFeedback.reason == "goal-not-met" and not drift.leagueFeedback.countsForPromotion,"Unmet drift challenge states its reason in side-series feedback")
	var corrected := sample(weak.event("drift-invitational"),"aurora",2)
	corrected.driftSeconds = 20.0
	check(weak.record_race(corrected).leagueAward.ratingAdded == 0 and weak.profile.leagueProgress.bestPositionByEvent.get("drift-invitational") == 2 and weak.promotion_progress().podiums == 0,"Successful drift cup progresses only its own event")
	check(weak.promotion_progress().carryoverPoints == 0 and weak.profile.leagueProgress.podiumsByLeague.rookie == 0,"Side events cannot inflate historic aggregates")
	check(weak.profile.leagueProgress.unlockedLeague == "rookie" and not weak.promotion_progress().ready,"Poor championship finishes cannot be farmed into promotion")

	var steady := fresh()
	steady.profile.daily.claimed = steady.profile.daily.contractIds.duplicate()
	check(not steady.claim_champion_trophy(),"A new pilot cannot claim the champion trophy")
	finish(steady,"club-sprint",1)
	var repeated := finish(steady,"club-sprint",1)
	check(repeated.leagueAward.ratingAdded == 0 and not steady.promotion_progress().ready,"A talented player must perform at different venues")
	var harbor := finish(steady,"rookie-harbor",2)
	check(steady.profile.leagueProgress.unlockedLeague == "rookie" and not harbor.leaguePromotion,"Two tracks are not enough to finish the three-venue Rookie season")
	var rookie_final := finish(steady,"rookie-sierra",4)
	check(steady.profile.leagueProgress.unlockedLeague == "bronze" and rookie_final.leaguePromotion.credits == 680 and rookie_final.leagueAward.seasonPrize.xp == 95,"A third distinct track completes Rookie and pays its one-time prize")
	check(finish(steady,"rookie-harbor",1).leagueAward.seasonPrize.is_empty(),"Replaying a past season never pays its completion purse again")
	var playoff := [
		["bronze",["apex-cup","sierra-climb","bronze-harbor"],[1,2,3]],
		["silver",["port-cup","silver-aurora-cup","silver-summit"],[1,2,3]],
		["gold",["endurance","gold-aero-cup","gold-harbor"],[1,2,3]],
		["apex-elite",["elite-apex-cup","elite-aurora-cup","elite-summit"],[1,3,1]],
	]
	var purchases: Array[String] = []
	var funding_races := 0
	var recent_eligible: Array[String] = ["rookie-sierra","rookie-harbor","club-sprint"]
	for league: Array in playoff:
		check(steady.profile.leagueProgress.unlockedLeague == league[0],"Standard competitive ladder reaches %s" % league[0])
		check(not steady.claim_champion_trophy(),"Opening a league is not winning the title")
		for index in 3:
			var round := steady.event(league[1][index])
			var car_id := steady.entry_car_for(round,"aurora")
			var setup := steady.entry_factory_setup(round,car_id)
			if not steady.event_status(round.id,car_id).canEnter and setup.is_empty():
				var offer := steady.entry_purchase_for(round)
				check(not offer.is_empty(),"A purchasable car can meet the regulation: "+str(round.id))
				if offer.is_empty(): continue
				var extra := 0
				while not steady.car_status(offer.id).canBuy and extra < 10:
					# Use a recent open event and rotate between eligible rounds.
					finish(steady,recent_eligible[extra%mini(3,recent_eligible.size())],1)
					extra += 1
				funding_races += extra
				check(steady.purchase_car(offer.id),"Credits and XP earned in earlier races fund "+str(offer.id))
				purchases.append(str(offer.id))
				print("Career bought ",offer.id," for ",offer.price," CR after ",extra," extra earlier races")
				car_id = offer.id
				setup = steady.entry_factory_setup(round,car_id)
			if not steady.event_status(round.id,car_id).canEnter and not setup.is_empty():
				check(steady.update_setup(car_id,setup),"Existing car can be prepared without spending")
			if steady.event(league[1][index]).difficulty != "easy" and index == 0:
				var item := steady.event(league[1][0])
				var invalid := sample(item,steady.entry_car_for(item,"aurora"),1)
				invalid.difficulty = "easy"
				check(steady._season_entry_reason(item,steady.normalize_result(invalid),invalid) == "below-difficulty","Difficulty floor cannot be bypassed or counted in the campaign budget")
			var result := finish(steady,league[1][index],league[2][index])
			recent_eligible.push_front(round.id)
			if index < 2:
				check(result.leagueAward.seasonPrize.is_empty(),"Three distinct circuit venues required in upper tiers")
			else:
				check(result.leagueAward.seasonPrize.get("credits",0) > 0,"Finishing the league earns the once-only purse")
	check(steady.promotion_progress("apex-elite").seasonComplete,"Elite has a playable finish, not a forever-progress screen")
	check(steady.profile.native.seasonAwards.size() == 5,"Each season completes exactly once")
	var championship := steady.promotion_progress("apex-elite")
	check(championship.objectives.size() == 5 and championship.eventProgress.size() == 4,"Career UI can display the Elite objectives and complete calendar")
	check(funding_races in range(4,11) and purchases.size() <= 4,"The complete title route requires earned funds, with extra races but no grind wall")
	print("Title achieved after ",steady.profile.races," results with ",funding_races," funding races")
	var before_trophy: float = steady.profile.credits
	check(steady.champion_trophy().unlocked and steady.claim_champion_trophy(),"Completing the Elite title grants the sole permanent trophy")
	check("apex-gt" not in steady.profile.ownedCars and steady.profile.credits == before_trophy and not steady.claim_champion_trophy(),"The title grants a collectible, never a free car or extra credits")
	var already_owned := fresh()
	already_owned.profile.leagueProgress.unlockedLeague = "apex-elite"
	already_owned.profile.native = {"seasonAwards":["apex-elite"]}
	already_owned.profile.ownedCars.append("apex-gt")
	check(already_owned.claim_champion_trophy() and already_owned.profile.ownedCars.count("apex-gt") == 1 and already_owned.profile.credits == 900,"An owner earns the trophy marker without a duplicate or payout")

	var restored := NativeProfile.new(catalog)
	restored.path = "user://league-season-test.json"
	check(restored.import_legacy(steady.profile),"Updated native season saves round-trip")
	var linked := NativeCareer.new(catalog,restored.data)
	check(linked.profile.credits == steady.profile.credits and linked.champion_trophy().claimed and "apex-gt" not in linked.profile.ownedCars and not linked.claim_champion_trophy(),"Credits and championship trophy round-trip without duplicate payouts")
	check(linked.promotion_progress("apex-elite").seasonComplete and linked.profile.leagueProgress.bestPositionByEvent.get("elite-summit",0) == 1,"Native event results and title survive import")
	var old: Dictionary = catalog.default_profile.duplicate(true)
	old.leagueProgress.unlockedLeague = "gold"
	old.leagueProgress.ratingByLeague.bronze = 99
	old.credits = 12345
	old.ownedCars = ["aurora","veloce","stratos","apex-gt"]
	old.native = {"championTrophy":true,"leaguePrizes":{"bronze":"veloce"}}
	check(restored.import_legacy(old) and linked.promotion_progress("bronze").promoted and linked.profile.leagueProgress.unlockedLeague == "gold" and linked.profile.credits == 12345 and linked.profile.native.leaguePrizes.bronze == "veloce" and "veloce" in linked.profile.ownedCars and "stratos" in linked.profile.ownedCars and "apex-gt" in linked.profile.ownedCars and linked.champion_trophy().claimed,"Existing promotions, stored rating, wallet and garage reward markers survive")
	check(linked.promotion_progress("bronze").historicalPoints == 99 and linked.promotion_progress("bronze").carryoverPoints == 10,"Preserve the old tally and cap carryover to a quarter of the new target")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(restored.path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(restored.path+".bak"))
	print("LEAGUE SEASON: %d checks; %d failures" % [checks,failures])
	quit(0 if failures == 0 else 1)
