extends SceneTree
# Run with test_dual_relay.py ui. Never open the real pilot's profile.
const Session=preload("res://scripts/network/native_online_session.gd")
var app
var pilot
var lobby
var failed:=0
var checks:=0

func _initialize():
	call_deferred("run")

func check(ok:bool,msg:String)->bool:
	checks+=1
	if not ok:
		failed+=1
		push_error(msg)
	return ok

func wait_for(test:Callable)->bool:
	var start:=Time.get_ticks_msec()
	while not test.call():
		if Time.get_ticks_msec()-start>6000:return false
		pilot.step(.012)
		await create_timer(.01).timeout
	return true

func warning()->bool:
	return is_instance_valid(app.popup) and app.popup.has_meta("room_exit")

func dismiss():
	if warning():app._close_dialog()

func verify(roam:bool,server:String):
	app._online()
	lobby=app.popup.get_meta("lobby_controller")
	var base=app.popup
	var owner=app.online_session
	lobby._mode(0 if roam else 1)
	lobby.server_edit.text=server
	lobby.create_button.pressed.emit()
	if not check(await wait_for(func():return owner.last_participant()),"Lobby active"):return
	var code=owner.room
	var id=owner.link.id
	lobby.leave_button.pressed.emit()
	if not check(warning(),"Warn last driver before disconnecting"):return
	await process_frame
	await process_frame
	var cancel=app.popup.find_child("RoomExitCancel",true,false)
	var confirm=app.popup.find_child("RoomExitConfirm",true,false)
	check(root.gui_get_focus_owner()==cancel,"Default is Stay")
	check(not cancel.get_global_rect().intersects(confirm.get_global_rect()),"Distinct actions")
	check(confirm.get_global_rect().end.x<app.canvas.get_global_rect().end.x,"Confirmation fits canvas")
	cancel.pressed.emit()
	check(app.popup==base and owner.link.id==id and owner.room==code and owner.connected,"Cancel preserves original lobby")
	app._close_dialog()
	check(warning(),"X / Esc does not bypass warning")
	dismiss()
	app._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check(warning(),"Window close warns last driver")
	dismiss()
	if roam:
		var view=load("res://scripts/roam/free_drive_view.gd").new()
		view.app=app
		view.crew=load("res://scripts/roam/convoy_view.gd").new(owner)
		view.leave("valley")
		check(warning(),"Finish drive asks first")
		dismiss()
		# The test never builds the 3D world that normally owns this pass.
		view.atmosphere.free()
		view.free()
	else:
		var view=load("res://scripts/presentation/race_view.gd").new()
		view.app=app
		view.network_session=owner
		view._confirm_leave()
		check(warning(),"Race pause asks once")
		dismiss()
		view.free()
	lobby.leave_button.pressed.emit()
	pilot.join({"room":code,"server_url":server,"car_id":"aurora"})
	if not check(await wait_for(func():return not pilot.roster.is_empty() and not warning()),"New participant dismisses stale warning"):return
	lobby.leave_button.pressed.emit()
	check(not warning() and owner.link==null,"No warning when another player remains")
	check(await wait_for(func():return pilot.last_participant()),"Other pilot can manage the room")
	lobby.room_edit.text=code
	lobby.join_button.pressed.emit()
	if not check(await wait_for(func():return not owner.roster.is_empty()),"Rejoin by original code"):return
	pilot.leave()
	if not check(await wait_for(func():return owner.last_participant() and lobby.start_button.visible),"New leader has start controls"):return
	lobby.leave_button.pressed.emit()
	if not check(warning(),"Promoted player also warned"):return
	app.popup.find_child("RoomExitConfirm",true,false).pressed.emit()
	check(owner.link==null and not warning() and app.popup==base,"Confirmation exits once")
	app._close_dialog()
	await process_frame

func run():
	var isolate:=OS.get_environment("APEX_ISOLATED_ROOT").replace("\\","/").to_lower()
	if isolate.is_empty() or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(isolate+"/"):
		quit(2)
		return
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.settings.reduced_motion=true
	app.show_screen("home")
	await process_frame
	pilot=Session.new(app.catalog)
	for roam in [false,true]:
		await verify(roam,OS.get_cmdline_user_args()[0])
		if failed>0:break
	pilot.leave()
	if app.online_session:app.online_session.leave()
	app.queue_free()
	await process_frame
	print("ROOM EXIT ",checks," checks, ",failed," failures")
	quit(int(failed>0))
