extends SceneTree
# Run with tools/online/run_cloud_test.py against a private, disposable service.
var checks := 0
var failed := 0
var base := "user://sync-test-"+Crypto.new().generate_random_bytes(8).hex_encode()
var url := ""

func _initialize():
	call_deferred("_go")

func expect(value, label):
	checks += 1
	if not value:
		failed += 1
		push_error("Cloud check failed: "+label)
	else: print("OK ",label)

func game(folder):
	var app = (load("res://main.tscn") as PackedScene).instantiate()
	app.accounts.root = base.path_join(folder)
	root.add_child(app)
	app.pilot_cloud.set_process(false)
	app.pilot_cloud.endpoint = url
	return app

func wait_for(sync):
	var stop := Time.get_ticks_msec()+36000
	while not sync.job.is_empty() and Time.get_ticks_msec()<stop:
		if sync.prepare.is_started(): sync._process(0.0)
		await process_frame
	if not sync.job.is_empty():
		push_error("Cloud request timed out")
		quit(1)

func tick(sync):
	sync.retry(sync.app.accounts.state.active)
	sync._process(3.0)
	await wait_for(sync)

func wait_until(test: Callable, label: String) -> bool:
	var start := Time.get_ticks_msec()
	while not test.call() and Time.get_ticks_msec() - start < 10000:
		await process_frame
	var result: bool = test.call()
	expect(result, label)
	return result

func credentials(owner, login: String, password: String, confirm: bool):
	for name in ["PilotUsername", "PilotPassword", "PilotConfirm"] if confirm else ["PilotUsername","PilotPassword"]:
		var field: LineEdit = owner.popup.find_child(name,true,false)
		field.text = login if name == "PilotUsername" else password
		field.text_changed.emit(field.text)
	owner.popup.find_child("AccountSubmit",true,false).pressed.emit()

func first_time():
	var dialog = preload("res://scripts/presentation/cloud_dialog.gd")
	var login := "pilot_local"
	var password := Crypto.new().generate_random_bytes(15).hex_encode()
	var pc = game("offline-setup")
	pc.profile.data.xp = 806
	dialog.open(pc)
	pc.popup.find_child("CloudEnable",true,false).pressed.emit()
	pc.pilot_cloud._process(3.0)
	if not await wait_until(func():return not pc.popup.find_child("ManageLogin",true,false).disabled and pc.popup.find_child("ManageLogin",true,false).is_visible_in_tree(),"cloud activation unlocks setup"):return
	pc.popup.find_child("ManageLogin",true,false).pressed.emit()
	credentials(pc,login,password,true)
	if not await wait_until(func():return pc.popup.find_child("ManageLogin",true,false)!=null,"guest credentials without enrolling in friends"):return
	pc.queue_free()
	await process_frame
	var other = game("offline-login")
	dialog.connect_pilot(other)
	credentials(other,login,password,false)
	if not await wait_until(func():return other.accounts.state.active!="","login with original computer closed"):return
	expect(other.profile.data.xp==806 and other.accounts.state.players.size()==1,"guest career migrated to new PC")
	dialog.connect_pilot(other)
	credentials(other,login,password,false)
	if not await wait_until(func():return not is_instance_valid(other.popup),"second sign-in opens same slot"):return
	expect(other.accounts.state.players.size()==1 and int(other.pilot_cloud.links[other.accounts.state.active].revision)==1,"no duplicate profile or new revision")
	other.queue_free()
	await process_frame

func _go():
	var args = OS.get_cmdline_user_args()
	if args.is_empty() or (not args[0].begins_with("http://127.0.0.1:") and args[0]!=preload("res://scripts/domain/pilot_cloud.gd").URL):
		quit(2)
		return
	url=args[0]
	var a=game("first")
	var ca=a.pilot_cloud
	a._accounts()
	await process_frame
	preload("res://scripts/presentation/cloud_dialog.gd").open(a)
	await process_frame
	a.profile.data.xp=145
	expect(ca.enable(),"enable guest")
	a._close_dialog()
	await process_frame
	await tick(ca)
	expect(ca.links.has("") and ca.links[""].revision==1,"server accepted local progress")
	if failed:
		print(ca.status())
		quit(1)
		return
	var key=ca.links[""].key
	var b=game("second")
	var cb=b.pilot_cloud
	preload("res://scripts/presentation/cloud_dialog.gd").connect_pilot(b)
	await process_frame
	cb.join(key,"Pilot 2")
	await wait_for(cb)
	var id=b.accounts.state.active
	expect(id!="" and b.profile.data.xp==145,"restore to independent second PC")
	if failed:
		print(cb.join_error)
		quit(1)
		return
	expect(not JSON.stringify(preload("res://scripts/presentation/save_transfer.gd").export_envelope(b)).contains(key),"save export contains no code")
	await tick(cb)
	expect(cb.links[id].revision==1 and cb.errors.is_empty(),"unchanged check")
	a.profile.data.xp=200
	a.profile.save()
	await tick(ca)
	await tick(cb)
	expect(b.profile.data.xp==200 and cb.links[id].revision==2,"automatic pull")
	expect(FileAccess.file_exists(cb._path(id,"before-cloud.json")),"local backup")
	b.profile.data.xp=251
	b.profile.save()
	cb.endpoint="http://127.0.0.1:1/pilot/v1/save"
	await tick(cb)
	expect(cb.errors.has(id) and b.profile.data.xp==251 and cb.links[id].revision==2,"offline survives")
	cb.endpoint=url
	await tick(cb)
	await tick(ca)
	expect(a.profile.data.xp==251,"reconnect from second PC")
	a.profile.data.xp=370
	a.profile.save()
	b.profile.data.xp=400
	b.profile.save()
	await tick(ca)
	await tick(cb)
	expect(cb.conflicts.has(id) and b.profile.data.xp==400,"no silent overwrite")
	cb.resolve(false)
	await wait_for(cb)
	expect(b.profile.data.xp==370 and not cb.conflicts.has(id),"explicit server version")
	a.profile.data.xp=432
	a.profile.save()
	b.profile.data.xp=477
	b.profile.save()
	await tick(ca)
	await tick(cb)
	cb.resolve(true)
	await wait_for(cb)
	await tick(ca)
	expect(a.profile.data.xp==477,"explicit local version")
	b.queue_free()
	await process_frame
	var c=game("second")
	expect(c.pilot_cloud.links.has(id) and c.profile.data.xp==477,"restart with saved link")
	# A long race can produce many disk checkpoints before the user visits a menu.
	var previous_screen=a.screen
	a.screen="race"
	a.profile.data.xp=480
	a.profile.save()
	await tick(ca)
	await tick(c.pilot_cloud)
	expect(c.profile.data.xp==480 and not ca.drive_due.is_empty(),"drive writes reach second PC without going to menu")
	a.profile.data.xp=481
	a.profile.save()
	await tick(ca)
	await tick(c.pilot_cloud)
	expect(c.profile.data.xp==480,"rapid drive changes coalesce")
	a.screen=previous_screen
	await tick(ca)
	await tick(c.pilot_cloud)
	expect(c.profile.data.xp==481,"leaving race flushes recent progress")
	a.screen="race"
	c.profile.data.xp=530
	c.profile.save()
	await tick(c.pilot_cloud)
	ca.drive_due.clear()
	await tick(ca)
	expect(a.profile.data.xp==481 and not ca.conflicts.has(""),"no remote changes to an ongoing race")
	a.screen=previous_screen
	await tick(ca)
	expect(a.profile.data.xp==530,"remote changes resume in menu")
	c.queue_free()
	a.queue_free()
	await process_frame
	await first_time()
	print("Cloud checks ",checks," failed ",failed)
	quit(1 if failed else 0)
