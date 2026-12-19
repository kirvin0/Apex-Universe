extends SceneTree

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		push_error(message)
		failures += 1

func run() -> void:
	var app := (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	app.profile.path = "user://tests/league-screen-profile.json"
	app.settings_path = "user://tests/league-screen-settings.json"
	app.profile.import_legacy(app.catalog.default_profile.duplicate(true))
	app.show_screen("home")
	var home := app.body.find_child("HomeTitle",true,false) as Label
	check(home != null and home.text == "Главная","Home uses the same clear wording as the navigation")
	app.career_tab = "leagues"
	app.show_screen("career")
	await process_frame
	var ladder: Node = app.body.find_child("LeagueLadder",true,false)
	check(ladder != null and ladder.get_child_count() == 5,"All five divisions appear together")
	var school := app.body.find_child("LeagueDetailTitle",true,false) as Label
	check(school != null and school.text == "Лига новичков" and app.career_detail_league.is_empty(),"First entrance defaults to the renamed current league")
	var rookie_classes := app.body.find_child("LeagueClassSummary",true,false) as Label
	check(rookie_classes != null and rookie_classes.text == "Кольцо C   ·   Драг C","The Rookie overview shows its eligible competition classes")
	var rookie_prize := app.body.find_child("LeagueSeasonPrize",true,false) as HBoxContainer
	check(rookie_prize != null and rookie_prize.get_child_count() == 2 and rookie_prize.get_child(1).text.contains("680") and rookie_prize.get_child(1).text.contains("95 XP"),"The Rookie season prize is visible as credits and XP")
	var next := app.body.find_child("LeagueNextAction",true,false) as Button
	var left := app.body.find_child("LeagueRatingRemaining",true,false) as Label
	var total := app.body.find_child("LeagueRatingTotal",true,false) as Label
	check(next != null and next.text == "Подготовка к заезду" and not next.disabled,"The current league directly offers the recommended Rookie start")
	check(left != null and left.text == "До повышения осталось 24 очков рейтинга" and total != null and total.text == "0 / 24","Prominent remaining rating distinguishes the shortfall from the target")
	if next != null:
		var calendar := app.body.find_child("LeagueCalendar",true,false) as Button
		check(next.get_global_rect().position.y < calendar.get_global_rect().position.y,"Recommended primary action appears before the calendar")
	var elite := app.body.find_child("LeagueTile_apex-elite",true,false) as Button
	if elite == null:
		quit(1)
		return
	elite.pressed.emit()
	await process_frame
	check(app.career_detail_league == "apex-elite" and app.profile.data.leagueProgress.unlockedLeague == "rookie","Previewing a locked league must not unlock it")
	var back := app.body.find_child("LeagueBackToCurrent",true,false) as Button
	check(back != null and app.body.find_child("LeagueNextAction",true,false) == null,"A locked preview offers return, never a fake start")
	if back != null:
		back.pressed.emit()
		await process_frame
		check(app.career_detail_league == "rookie" and app.body.find_child("LeagueNextAction",true,false) != null,"Returning selects the player's actual league")
		var elite_again := app.body.find_child("LeagueTile_apex-elite",true,false) as Button
		elite_again.pressed.emit()
		await process_frame
	var calendar := app.body.find_child("LeagueCalendar",true,false) as Button
	check(is_instance_valid(calendar),"A player can inspect a locked league calendar")
	if calendar == null:
		quit(1)
		return
	calendar.pressed.emit()
	await process_frame
	var elite_stage := app.body.find_child("LeagueStage_elite-apex-cup",true,false) as Button
	check(elite_stage!=null and not elite_stage.disabled,"A locked stage can be inspected")
	if not elite_stage:quit(1);return
	elite_stage.pressed.emit()
	var locked_start:=app.popup.find_child("LeagueStageDetailStart_elite-apex-cup",true,false) as Button
	var elite_cars := app.popup.find_child("LeagueStageCars_elite-apex-cup",true,false) as Label
	check(app.career_tab == "events" and app.career_calendar_league == "apex-elite" and locked_start != null and locked_start.disabled,"A predicted future event is visible but cannot start")
	check(elite_cars != null and elite_cars.text.contains("Pinnacle V12 (S)") and elite_cars.text.contains("MOTERRAIN GT-R (X)"),"Elite calendar maps its S/X event to actual legal models")
	app._close_dialog()
	for league: Dictionary in app.catalog.career.LEAGUES:
		app.career_detail_league = str(league.id)
		app.career_tab = "leagues"
		app.show_screen("career")
		await process_frame
		var heading := app.body.find_child("LeagueDetailTitle",true,false) as Label
		var class_summary := app.body.find_child("LeagueClassSummary",true,false) as Label
		var season_prize := app.body.find_child("LeagueSeasonPrize",true,false) as HBoxContainer
		check(heading != null and heading.text == str(league.name),"The %s series title matches the career catalog" % league.id)
		check(class_summary != null and class_summary.text == app.career.league_class_summary(str(league.id)),"The %s overview uses its own event classes" % league.id)
		check(season_prize != null and season_prize.get_child_count() == 2 and season_prize.get_child(1).text.ends_with(" XP"),"The %s season prize stays visible" % league.id)
		app.career_calendar_league = str(league.id)
		app.career_tab = "events"
		app.show_screen("career")
		await process_frame
		for event: Dictionary in app.career.league_events(str(league.id)):
			var stage:=app.body.find_child("LeagueStage_"+str(event.id),true,false) as Button
			check(stage!=null and not stage.disabled,"Calendar offers details for "+str(event.id))
			if not stage:continue
			stage.pressed.emit()
			var stock_list := app.popup.find_child("LeagueStageCars_" + str(event.id),true,false) as Label
			var eligible_models: Array[Dictionary] = app.career.eligible_stock_cars(event)
			check(stock_list != null and not eligible_models.is_empty(),"The %s calendar lists stock cars for %s" % [league.id,event.id])
			if stock_list:
				for model: Dictionary in eligible_models:
					check(stock_list.text.contains("%s (%s)" % [model.name,model.classId]),"The %s calendar shows %s in class %s" % [event.id,model.name,model.classId])
			var first_win := app.popup.find_child("LeagueStageFirstWin_" + str(event.id),true,false) as Label
			if event.has("firstWinBonus"):
				check(first_win != null and first_win.text.contains("XP"),"The %s calendar previews its first-win reward" % event.id)
			app._close_dialog()
	app.career_tab = "season"
	app.show_screen("career")
	await process_frame
	var season_rating := app.body.find_child("LeagueRatingRemaining",true,false) as Label
	var season_details := app.body.find_child("SeasonLeagueDetails",true,false) as Button
	check(season_rating != null and season_rating.text == "До повышения осталось 24 очков рейтинга" and season_details != null,"The next-race page retains a focused rating summary and a separate detailed view")
	if season_details != null:
		season_details.pressed.emit()
		await process_frame
		check(app.career_tab == "leagues" and app.career_detail_league == "rookie" and app.body.find_child("LeagueNextAction",true,false) != null,"Season details open the current league, not the previously inspected Elite")
		app.career_tab = "season"
		app.show_screen("career")
		await process_frame
	var preview := app.body.find_child("SeasonViewPrize",true,false) as Button
	check(preview != null and not app.career.champion_trophy().unlocked,"The new driver can preview the locked final trophy")
	if preview != null: preview.pressed.emit()
	await process_frame
	check(app.career_tab == "leagues" and app.career_detail_league == "apex-elite","The trophy preview opens the Diamond league")
	check(app.profile.data.leagueProgress.unlockedLeague == "rookie" and not app.career.champion_trophy().unlocked,"Previewing the Elite trophy does not award it")
	app.profile.data.leagueProgress.unlockedLeague = "bronze"
	app.career_detail_league = "bronze"
	app.career_tab = "leagues"
	app.show_screen("career")
	await process_frame
	var reward_panel: Node = app.body.find_child("LeagueOverview",true,false)
	var claims: Array[Node] = []
	for button: Button in reward_panel.find_children("*","Button",true,false):
		if button.text.begins_with("Забрать"):
			claims.append(button)
	check(claims.is_empty(),"Promotion no longer offers a free car")
	app.profile.data.leagueProgress.unlockedLeague = "silver"
	app.career_detail_league = "silver"
	app.profile.data.leagueProgress.bestEventRatingPoints["port-cup"] = 17
	app.show_screen("career")
	var silver_classes := app.body.find_child("LeagueClassSummary",true,false) as Label
	check(silver_classes != null and silver_classes.text == "Кольцо C/B/A   ·   Драг B/A/S","Silver distinguishes circuit and drag car classes")
	var remaining := app.body.find_child("LeagueRatingRemaining",true,false) as Label
	check(remaining != null and remaining.text == "До повышения осталось 28 очков рейтинга","Silver shows the real 45 minus 17 rating shortfall")
	app.profile.data.leagueProgress.bestEventRatingPoints["silver-aurora-cup"] = 14
	app.profile.data.leagueProgress.bestEventRatingPoints["silver-summit"] = 14
	app.show_screen("career")
	remaining = app.body.find_child("LeagueRatingRemaining",true,false) as Label
	check(remaining != null and remaining.text == "Порог рейтинга набран" and app.profile.data.leagueProgress.unlockedLeague == "silver","Meeting the rating alone never implies a promotion")
	app.profile.data.leagueProgress.unlockedLeague = "apex-elite"
	app.career_tab = "events"
	app.career_calendar_league = "apex-elite"
	app.show_screen("career")
	var details:=app.body.find_child("LeagueStage_elite-apex-cup",true,false) as Button
	if details:details.pressed.emit()
	var purchase := app.popup.find_child("LeagueStageDetailStart_elite-apex-cup",true,false) as Button
	check(purchase != null and not purchase.disabled and purchase.text.begins_with("Подобрать машину в гараже"),"Blocked Elite event points to a purchase, not a loan")
	if purchase: purchase.pressed.emit()
	check(app.screen == "garage" and app.profile.data.ownedCars == ["aurora"] and app.selected_car == "aurora","Opening the recommended car does not spend, loan or change selected car")
	app.career_tab = "leagues"
	app.career_detail_league = "apex-elite"
	app.show_screen("career")
	check(app.body.find_child("ClaimChampionTrophy",true,false) == null,"Entry to Elite does not give the trophy")
	app.profile.data.native = {"seasonAwards":["apex-elite"]}
	app.show_screen("career")
	var trophy := app.body.find_child("ClaimChampionTrophy",true,false) as Button
	check(trophy != null,"The completed title opens the trophy claim")
	var cash: float = app.profile.data.credits
	if trophy: trophy.pressed.emit()
	check(app.screen == "career" and app.selected_car == "aurora" and app.profile.data.credits == cash,"The trophy stays in career and changes neither car nor wallet")
	check(app.profile.load_from(app.profile.path) and app.career.champion_trophy().claimed and not "apex-gt" in app.profile.data.ownedCars,"The collectible survives reload without unlocking the car")
	app.profile.import_legacy(app.catalog.default_profile.duplicate(true))
	app._select_owned_car("aurora")
	app.career_tab = "leagues"
	app.career_detail_league = "rookie"
	app.show_screen("career")
	var start := app.body.find_child("LeagueNextAction",true,false) as Button
	if start: start.pressed.emit()
	check(start != null and app.screen == "briefing" and not is_instance_valid(app.race_view) and app.active_event.id == "club-sprint","The recommended round opens for preparation before launching")
	app.queue_free()
	await create_timer(0.25).timeout
	print("LEAGUE SCREEN: %d checks; %d failures" % [checks,failures])
	quit(0 if failures == 0 else 1)
