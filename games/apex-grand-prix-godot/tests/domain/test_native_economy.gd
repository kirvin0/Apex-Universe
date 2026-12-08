extends SceneTree

var catalog: Dictionary
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func fresh() -> NativeCareer:
	var store := NativeProfile.new(catalog)
	var pilot := NativeCareer.new(catalog,store.data)
	pilot.profile.daily.claimed = pilot.profile.daily.contractIds.duplicate()
	return pilot

func result(track := "apex-park",laps := 3,rivals := 5,place := 1,tier := "normal") -> Dictionary:
	return {
		"trackId":track,"mode":"drag" if track=="drag-strip" else "circuit","carId":"aurora",
		"laps":laps,"opponents":rivals,"participants":rivals+1,"position":place,"difficulty":tier,
		"offTrackSeconds":0.0,"collisions":0,"resets":0,
		"bestLapMs":82000 if track!="drag-strip" else 0,"dragTimeMs":14200 if track=="drag-strip" else 0,
	}

func stage(item: Dictionary,place := 1) -> Dictionary:
	var sample := result(item.trackId,item.laps,item.opponents,place,item.difficulty)
	sample.eventId = item.id
	return sample

func verify_view(pilot: NativeCareer,sample: Dictionary) -> void:
	var profile_snapshot := pilot.profile.duplicate(true)
	var quote := pilot.free_reward_preview(sample)
	check(profile_snapshot == pilot.profile,"Preview is read-only")
	var paid := pilot.record_race(sample)
	check(int(paid.raceCredits) in range(quote.creditsMin,quote.creditsMax+1),"Settled credits inside advertised base range")
	check(int(paid.raceXp) in range(quote.xpMin,quote.xpMax+1),"Settled XP inside advertised base range")
	check(paid.leagueFeedback.ratingAdded==0,"Custom race never grants championship rating")

func run() -> void:
	catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var custom := fresh()
	var best := result()
	var quote := custom.free_reward_preview(best)
	check(quote.creditsMin < quote.creditsMax and quote.xpMin < quote.xpMax,"Outcome range has room for driving skill")
	verify_view(custom,best)
	verify_view(custom,result("apex-park",5,7,3,"hard"))
	check(custom.free_reward_preview(best).repeat and custom.recommended_custom_track()!="apex-park","Changing field and distance does not refresh the same track bonus")
	var repeated := custom.free_reward_preview(best)
	check(repeated.creditsMax < quote.creditsMax and repeated.xpMax < quote.xpMax,"Repeated circuits pay less")
	check(not custom.free_reward_preview(result("sierra-alta")).repeat,"A different circuit offers full custom purse")
	verify_view(custom,best)
	var stored := NativeProfile.new(catalog)
	stored.path = "user://economy-history-test.json"
	check(stored.import_legacy(custom.profile),"Custom variety can be exported and restored")
	var linked := NativeCareer.new(catalog,stored.data)
	check(linked.free_reward_preview(best) == custom.free_reward_preview(best),"Reload cannot reset a repeat discount")
	for id: String in ["port-aurora","sierra-alta","port-aurora","sierra-alta"]:
		verify_view(linked,result(id))
	check(not linked.free_reward_preview(best).repeat,"Changing circuits restores the ordinary purse")
	var solo := fresh()
	var practice := result("apex-park",2,0)
	verify_view(solo,practice)
	check(solo.profile.get("native",{}).get("recentCustomTracks",[]).is_empty(),"Solo cannot reset competitive history or earn program progress")
	var no_pay := practice.duplicate()
	no_pay.sessionKind = "practice"
	var no_pay_quote := solo.free_reward_preview(no_pay)
	check(no_pay_quote.practice and no_pay_quote.creditsMax==0 and no_pay_quote.xpMax==0 and solo.record_race(no_pay).is_empty(),"Engineering practice is genuinely unpaid")
	check(fresh().free_reward_preview(result("apex-park",5,5,1)).xpMax > fresh().free_reward_preview(result("apex-park",5,4,1)).xpMax,"Competitive full-length events reward getting past the field")
	var drag := fresh()
	drag.profile.daily.contractIds = ["finish","podium","win"]
	drag.profile.daily.claimed = []
	var sprint := result("drag-strip",1,1,2,"normal")
	var loss := drag.record_race(sprint)
	check(drag.profile.podiums==0 and drag.profile.programs.stats.podiums==0 and loss.claimedContracts.is_empty(),"Legal drag loss is not a podium in any award system")
	sprint.position=1
	sprint.falseStart=true
	var penalty := drag.record_race(sprint)
	check(penalty.claimedContracts.is_empty() and penalty.programAwards.is_empty() and penalty.bonusCredits==0 and penalty.bonusXp==0 and drag.profile.wins==0,"False start cannot trigger any win, daily, mastery or program reward")
	sprint.falseStart=false
	var legal := drag.record_race(sprint)
	check(legal.raceCredits>penalty.raceCredits and drag.profile.wins==1 and drag.profile.daily.claimed.is_empty(),"A legal drag win pays, but cannot stack a circuit daily")
	var drag_event := drag.event("drag-open-night")
	var side_quote := drag.event_reward_preview(drag_event,"easy")
	check(int(side_quote.firstWin.xp)==105,"First Drag Open win does not pay hundreds of XP on top of a quarter mile")
	var drift := fresh()
	var drift_item := drift.event("drift-invitational")
	var miss := stage(drift_item,2)
	var failed := drift.record_race(miss)
	drift.record_race(miss)
	miss.driftSeconds = float(drift_item.driftTargetSeconds)
	var clean_goal := drift.record_race(miss)
	var replay := drift.record_race(miss)
	check(clean_goal.eventGoalMet and replay.repeatPilotXp and replay.raceCredits>failed.raceCredits and replay.raceXp>failed.raceXp and replay.leagueFeedback.ratingAdded==0,"Missing the drift goal never earns more than even a discounted qualifying finish")
	var sponsor := fresh()
	sponsor.profile.programs.sponsors.precision.finished = true
	check(sponsor.renew_sponsor("precision"),"A sponsor can still renew")
	var deal_before: Dictionary = sponsor.profile.programs.sponsors.precision.duplicate(true)
	sponsor.record_race(stage(sponsor.event("club-sprint")))
	check(sponsor.profile.programs.sponsors.precision==deal_before,"Renewed custom sponsor cannot be completed in a league")
	for i in 4:
		sponsor.record_race(best)
	check(not sponsor.profile.programs.sponsors.precision.finished,"Repeat sponsor requires two venues")
	var new_route := sponsor.record_race(result("port-aurora"))
	check(sponsor.profile.programs.sponsors.precision.finished and new_route.programAwards.any(func(row):return row.kind=="sponsor"),"Renewed sponsor pays on an eligible alternative circuit")
	check(not sponsor.record_race(result("port-aurora")).programAwards.any(func(row):return row.kind=="sponsor"),"Sponsor payment remains one-shot")
	print("NATIVE ECONOMY: ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
