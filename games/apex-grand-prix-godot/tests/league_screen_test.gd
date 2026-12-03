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
	app.career_tab = "leagues"
	app.show_screen("career")
	await process_frame
	var ladder: Node = app.body.find_child("LeagueLadder",true,false)
	check(ladder != null and ladder.get_child_count() == 5,"All five divisions appear together")
	var school := app.body.find_child("LeagueDetailTitle",true,false) as Label
	check(school != null and app.career_detail_league.is_empty(),"First entrance defaults to the current league")
	var elite := app.body.find_child("LeagueTile_apex-elite",true,false) as Button
	if elite == null:
		quit(1)
		return
	elite.pressed.emit()
	await process_frame
	check(app.career_detail_league == "apex-elite" and app.profile.data.leagueProgress.unlockedLeague == "rookie","Previewing a locked league must not unlock it")
	var calendar := app.body.find_child("LeagueCalendar",true,false) as Button
	check(is_instance_valid(calendar),"A player can inspect a locked league calendar")
	if calendar == null:
		quit(1)
		return
	calendar.pressed.emit()
	await process_frame
	var elite_stage := app.body.find_child("LeagueStage_elite-apex-cup",true,false) as Button
	check(app.career_tab == "events" and app.career_calendar_league == "apex-elite" and elite_stage != null and elite_stage.disabled,"A predicted future event is visible but cannot start")
	app.career_tab = "season"
	app.show_screen("career")
	await process_frame
	var preview := app.body.find_child("SeasonViewPrize",true,false) as Button
	check(preview != null and app.career.featured_prize().league == "bronze","The new driver is shown the Bronze prize")
	if preview != null: preview.pressed.emit()
	await process_frame
	check(app.career_tab == "leagues" and app.career_detail_league == "bronze","The prize button opens Bronze, not the previously viewed Elite")
	check(app.profile.data.leagueProgress.unlockedLeague == "rookie" and not app.career.league_prize("bronze").unlocked,"Previewing the Bronze prize does not award it")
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
	check(not claims.is_empty(),"An earned, unclaimed league prize stays actionable in the redesigned screen")
	print("LEAGUE SCREEN: %d checks; %d failures" % [checks,failures])
	quit(0 if failures == 0 else 1)
