extends SceneTree

class TransferApp extends RefCounted:
	var catalog: Dictionary
	var profile
	var career
	var settings: Dictionary = {"car":"aurora","quality":"high","fps":60,"camera":"chase","hud":"full","hud_scale":1.0,"master":0.75,"engine":0.8,"tyres":0.6,"music":0.3,"ui":0.55,"reduced_motion":false,"transmission":"auto","touch":false}
	var settings_path: String = "user://transfer-test-settings.json"
	var selected_car: String = "aurora"
	var viewed_index: int = 0
	var track_id: String = "apex-park"
	var laps: int = 3
	var opponents: int = 7
	var difficulty: String = "normal"
	var transmission: String = "auto"
	var weekend
	var active_event: Dictionary = {}

var failures := 0
var checks := 0

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func _initialize() -> void:
	var transfer = load("res://scripts/presentation/save_transfer.gd")
	if not transfer:
		check(false,"Native save transfer must exist")
		quit(1)
		return
	var app = TransferApp.new()
	app.catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	app.profile = load("res://scripts/domain/native_profile.gd").new(app.catalog)
	app.profile.path = "user://transfer-test-profile.json"
	app.career = load("res://scripts/domain/native_career.gd").new(app.catalog,app.profile.data)
	var options = {"practice_path":"user://transfer-test-practice.json"}
	var envelope: Dictionary = transfer.export_envelope(app,options)
	check(envelope.format == "apex-save" and envelope.version == 1,"Export includes a versioned portable envelope")
	check(envelope.career.credits == 900 and envelope.settings.master == 0.75 and envelope.practice.records.is_empty(),"Export includes career preferences and optional history")
	var before: Dictionary = app.profile.data.duplicate(true)
	check(not transfer.import_payload(app,{"format":"wrong","version":1,"career":before},options).ok and app.profile.data == before,"Unknown import format cannot overwrite career")
	check(not transfer.import_payload(app,{"version":10},options).ok and app.profile.data == before,"An incomplete object cannot reset an existing save")
	var invalid: Dictionary = envelope.duplicate(true)
	invalid.settings.fps = "malformed"
	invalid.career.credits = 9999
	check(not transfer.import_payload(app,invalid,options).ok and app.profile.data == before,"Invalid preferences are rejected before the career is written")
	invalid = envelope.duplicate(true)
	invalid.practice.records = [{"columns":["t"],"data":[[0.0]]}]
	check(not transfer.import_payload(app,invalid,options).ok and app.profile.data == before,"Malformed telemetry cannot overwrite a valid career")
	invalid = envelope.duplicate(true)
	invalid.career.programs.sponsors = "broken"
	check(not transfer.validate_payload(invalid,app.catalog).ok,"Malformed nested career containers are rejected before import")
	var imported: Dictionary = envelope.duplicate(true)
	imported.career.credits = 4321
	imported.career.service={"aurora":{"oil@0":.42,"gear2@1":.19,"unknown":.8},"other":{"turbo@0":.25}}
	imported.career.tanks={"nord":{"left":7.25,"offset":.4,"awards":{"apex-park":4}},"volt":{"left":33.1},"unknown":{"left":5}}
	imported.career.mastery.aurora = {"xp":6200,"races":12,"wins":8,"bestLapMs":65231,"claimedMilestones":[2,4,4,5,4.5,"6"]}
	imported.settings.master = 0.25
	var browser_file := "user://transfer-test-browser.json"
	check(transfer._write_atomic(browser_file,JSON.stringify(imported)) and transfer.import_file(app,browser_file,options).ok,"A complete browser JSON file imports successfully")
	check(app.profile.data.mastery.aurora.claimedMilestones == [2,4],"Import preserves valid claimed mastery milestones from JSON numbers")
	var reopened = load("res://scripts/domain/native_profile.gd").new(app.catalog)
	check(reopened.load_from(app.profile.path) and reopened.data.mastery.aurora.claimedMilestones == [2,4],"Claimed mastery milestones persist after reloading the transferred profile")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(browser_file))
	check(reopened.data.get("service",{})=={"aurora":{"oil@0":.42,"gear2@1":.19}},"Transfer preserves known service entries and ignores unsupported parts")
	check(reopened.data.tanks.size()==2 and reopened.data.tanks.nord.left==7.25 and reopened.data.tanks.nord.awards["apex-park"]==4 and reopened.data.tanks.nord.offset==.4 and reopened.data.tanks.volt.left==33.1,"Transfer preserves fuel, charge, fractional change and efficiency progress")
	check(app.career.profile.credits == 4321 and app.settings.master == 0.25,"Import preserves the live career domain reference and preferences")
	var stable: Dictionary = app.profile.data.duplicate(true)
	var blocker_path := "user://transfer-write-blocker"
	var blocker = FileAccess.open(blocker_path,FileAccess.WRITE)
	blocker.store_string("x")
	blocker.close()
	var normal_settings_path: String = app.settings_path
	app.settings_path = blocker_path+"/settings.json"
	var unwritable: Dictionary = imported.duplicate(true)
	unwritable.career.credits = 5555
	check(not transfer.import_payload(app,unwritable,options).ok and app.profile.data == stable and app.career.profile == stable,"Failed secondary-file write restores the complete career and keeps helper references")
	app.settings_path = normal_settings_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(blocker_path))
	var raw: Dictionary = app.catalog.default_profile.duplicate(true)
	raw.credits = 7890
	check(transfer.import_payload(app,raw,options).ok and app.profile.data.credits == 7890 and app.settings.master == 0.25,"Raw legacy v10 imports preserve current native preferences")
	var browser: Dictionary = imported.duplicate(true)
	browser.settings = {"car":"aurora","quality":"medium","frameRate":"30","camera":"hood","hudMode":"minimal","hudScale":"large","volume":0.4,"engineVolume":0.6,"roadVolume":0.2,"uiVolume":0.5,"transmission":"manual","trackId":"sierra-alta","laps":5,"opponents":3,"difficulty":"hard"}
	check(transfer.import_payload(app,browser,options).ok,"Browser preferences can be transferred without a browser profile reader")
	check(app.settings.fps == 30 and app.settings.hud == "minimal" and app.settings.hud_scale == 1.25 and app.settings.master == 0.4 and app.track_id == "sierra-alta","Browser preference names map to native controls")
	var exported: Dictionary = transfer.export_envelope(app,options)
	exported.career.credits = 0
	check(app.profile.data.credits == 4321,"Exported snapshots cannot mutate the active wallet")
	app.settings.fps = 0
	app.settings.master = 0.85
	app.settings.hud = "full"
	app.settings.hud_scale = 1.0
	var uncapped: Dictionary = transfer.export_envelope(app,options)
	check(transfer.import_payload(app,uncapped,options).ok and app.settings.fps == 0,"Monitor frame-rate setting fps=0 survives native export and import")
	check(app.settings.master==0.85 and app.settings.hud=="full" and app.settings.hud_scale==1.0,"Explicit native preferences override stale browser aliases during round-trip")
	var drag_backup: Dictionary = transfer.export_envelope(app,options)
	drag_backup.settings.track_id = "drag-strip"
	check(transfer.import_payload(app,drag_backup,options).ok and app.track_id == "drag-strip","A native backup taken with Drag Strip selected can be restored")
	drag_backup.settings.erase("track_id")
	drag_backup.settings.trackId = "drag-strip"
	check(transfer.import_payload(app,drag_backup,options).ok and app.track_id == "drag-strip","Legacy trackId can refer to any listed venue too")
	var bad_track: Dictionary = drag_backup.duplicate(true)
	bad_track.settings.trackId = "unknown-venue"
	var before_bad_track: String = app.track_id
	check(not transfer.import_payload(app,bad_track,options).ok and app.track_id == before_bad_track,"An unlisted venue is still rejected without changing the current selection")
	check(transfer.has_method("transact_files"),"Import stages every payload before publishing any file")
	if transfer.has_method("transact_files"):
		exercise_transaction_failures(transfer,app,options)
	for path in [app.profile.path,app.settings_path,options.practice_path]:
		for suffix in ["",".bak",".tmp"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("TRANSFER: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func exercise_transaction_failures(transfer, app, options: Dictionary) -> void:
	var paths = [app.profile.path,app.settings_path,options.practice_path]
	for scenario in ["staging","commit"]:
		app.profile.save()
		transfer._write_atomic(app.settings_path,JSON.stringify(app.settings))
		var snapshots: Dictionary = {}
		for path in paths: snapshots[path] = FileAccess.get_file_as_string(path)
		var memory: Dictionary = app.profile.data.duplicate(true)
		var settings_memory: Dictionary = app.settings.duplicate(true)
		var shared: Dictionary = app.profile.data
		var candidate: Dictionary = transfer.export_envelope(app,options)
		candidate.career.credits = 8765
		candidate.settings.master = 0.1
		var fault_options: Dictionary = options.duplicate(true)
		if scenario == "staging":
			fault_options.file_ops = {"write":func(path,text):
				if str(path).contains("practice.json.import-stage-"): return false
				return transfer._stage_write(path,text)}
		else:
			fault_options.file_ops = {"rename":func(source,target):
				if str(source).contains(".import-stage-") and str(target).ends_with("settings.json"): return ERR_CANT_CREATE
				return DirAccess.rename_absolute(source,target),
				"write":func(path,text):
					# A full disk would reject rollback writes too. Restoring backups must use rename.
					if not str(path).contains(".import-stage-"): return false
					return transfer._stage_write(path,text)}
		var result: Dictionary = transfer.import_payload(app,candidate,fault_options)
		check(not result.ok and result.get("rollback_ok",false),scenario+" failure is reported with completed recovery")
		for path in paths: check(FileAccess.get_file_as_string(path)==snapshots[path],scenario+" failure retains the complete prior disk file "+path)
		check(app.profile.data==memory and app.settings==settings_memory,scenario+" failure does not publish in-memory changes")
		check(is_same(shared,app.profile.data) and is_same(shared,app.career.profile),scenario+" failure preserves both live Dictionary references")
		var restarted = load("res://scripts/domain/native_profile.gd").new(app.catalog)
		check(restarted.load_from(app.profile.path) and restarted.data.credits==memory.credits,scenario+" failure cannot resurrect the imported wallet on the next launch")
	var memory: Dictionary = app.profile.data.duplicate(true)
	var candidate: Dictionary = transfer.export_envelope(app,options)
	candidate.career.credits = 7654
	var broken_recovery: Dictionary = options.duplicate(true)
	broken_recovery.file_ops = {"rename":func(source,target):
		if str(source).contains(".import-stage-") and str(target).ends_with("settings.json"): return ERR_CANT_CREATE
		if str(source).contains(".import-backup-") and str(target).ends_with("profile.json"): return ERR_UNAUTHORIZED
		return DirAccess.rename_absolute(source,target)}
	var unresolved: Dictionary = transfer.import_payload(app,candidate,broken_recovery)
	check(not unresolved.ok and not unresolved.get("rollback_ok",true) and unresolved.get("reason")=="rollback-failed","A failed backup restore is explicit rather than claiming cancellation succeeded")
	check(app.profile.data==memory,"Failed backup restoration still leaves live in-memory career unchanged")
	var restored := false
	for recovery in unresolved.get("recovery",[]):
		if recovery.path == ProjectSettings.globalize_path(app.profile.path) and FileAccess.file_exists(recovery.backup):
			if FileAccess.file_exists(recovery.path): DirAccess.remove_absolute(recovery.path)
			restored = DirAccess.rename_absolute(recovery.backup,recovery.path) == OK
	check(restored and JSON.parse_string(FileAccess.get_file_as_string(app.profile.path)).credits == memory.credits,"An unresolved rename leaves the old complete backup available for recovery")
