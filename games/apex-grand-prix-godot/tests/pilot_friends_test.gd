extends SceneTree
# Driven by run_social_test.py. Disposable slots and a real loopback relay.
const Dialog=preload("res://scripts/presentation/cloud_dialog.gd")
var endpoint:String
var relay:String
var capture:String
var count:=0
var failed:=false
var base:="user://friends-"+Crypto.new().generate_random_bytes(8).hex_encode()

func _initialize():
	call_deferred("run")

func check(ok,label)->bool:
	count+=1
	if not ok:
		failed=true
		push_error("Social failure "+label)
		quit(1)
	else:print("OK ",label)
	return ok

func wait_for(test:Callable,label:String)->bool:
	var start:=Time.get_ticks_msec()
	while not test.call():
		if Time.get_ticks_msec()-start>20000:return check(false,label)
		await create_timer(.02).timeout
	return check(true,label)

func step(app):
	app.social.refresh()
	app.social._process(.01)
	await wait_for(func():return app.social.job.is_empty() and app.social.pending.is_empty(),"response")
	await process_frame

func game(folder:String):
	var owner=load("res://main.tscn").instantiate()
	owner.accounts.root=base.path_join(folder)
	root.add_child(owner)
	owner.pilot_cloud.endpoint=endpoint
	owner.pilot_cloud.set_process(false)
	owner.social.set_process(false)
	owner.social.notice.connect(func(label,tab):owner.set_meta("notice_"+tab,label))
	return owner

func make(name:String):
	var owner=game(name)
	owner._friends()
	owner.profile.data.xp=721
	press(owner,"EnableFriends")
	owner.pilot_cloud._process(3.)
	await wait_for(func():return owner.pilot_cloud.job.is_empty(),"cloud "+name)
	owner.popup.find_child("FriendNickname",true,false).text=name
	press(owner,"EnableFriends")
	await wait_for(func():return owner.social.registered(),"opt in "+name)
	await process_frame
	return owner

func press(owner,name:String):
	var button=owner.popup.find_child(name,true,false)
	if not check(button!=null and button.is_visible_in_tree() and not button.disabled,name):return
	button.pressed.emit()

func picture(app,label:String):
	if capture.is_empty():return
	for child in root.get_children():
		if child.get("canvas")!=null:child.canvas.visible=child==app
	if is_instance_valid(app.social.banner):app.social.banner.hide()
	for i in 5:await RenderingServer.frame_post_draw
	var pic=root.get_texture().get_image()
	check(pic.save_jpg(capture.path_join(label+".jpg"),.92)==OK,"shot "+label)
	for child in root.get_children():
		if child.get("canvas")!=null:child.canvas.visible=true

func room(a,b,valley:bool):
	for app in [a,b]:
		if not app.online_session:
			app.online_session=preload("res://scripts/network/native_online_session.gd").new(app.catalog)
		app.online_session.relays=[relay]
		app._online()
		press(app,"LobbyFriends")
	a.popup.get_meta("friends_screen")._switch("friends")
	press(a,"Invite")
	var lobby=a.popup.get_meta("lobby_controller")
	lobby._mode(0 if valley else 1)
	press(a,"OnlineCreate")
	if not await wait_for(func():return a.online_session.last_participant(),"host connected"):return
	await step(a)
	if not valley:
		b._close_dialog()
		b.social.toast_time=0.
	await step(b)
	check(b.has_meta("notice_invites"),"invitation alert")
	var offers=b.social.info.get("invites",[])
	if not check(offers.size()==1 and offers[0].valley==valley,"correct map"):return
	if valley:
		press(b,"Tab_invites")
	else:
		b.social._process(.01)
		if not check(is_instance_valid(b.social.banner) and b.social.banner_tab=="invites","clickable invitation banner"):return
		b.social.banner.pressed.emit()
	if valley:await picture(b,"invites")
	press(b,"Join")
	await wait_for(func():return b.online_session.connected and not a.online_session.last_participant(),"joined without sharing room code")
	check(a.online_session.room==b.online_session.room and b.online_session.valley==valley,"same game")
	var pilots=lobby.roster_list
	var names:=func():
		var entries:=[]
		for i in pilots.item_count:entries.append(pilots.get_item_text(i).get_slice(" · ",0))
		return entries
	if not await wait_for(func():return names.call().has("Леонид") and names.call().has("Вера"),"public names in lobby"):
		print("Test roster ",names.call())
		return
	if valley:await picture(a,"lobby")
	press(a,"LobbyFriends")
	a._close_dialog()
	check(a.online_session.connected and a.popup.has_meta("lobby_controller"),"return to connected lobby")
	b.online_session.leave()
	await wait_for(func():return a.online_session.last_participant(),"one pilot remains")
	a._close_dialog()
	check(a.popup.has_meta("room_exit"),"last player warning")
	a._close_dialog()
	a.online_session.leave()
	for app in [a,b]:
		app._dismiss_dialog()
		app.online_session=null
		await step(app)

func fill(app, field:String, value:String):
	var control = app.popup.find_child(field,true,false)
	control.text = value
	control.text_changed.emit(value)

func account_page(app):
	Dialog.open(app)
	await wait_for(func(): return not app.popup.find_child("ManageLogin",true,false).disabled,"account status loaded")

func password_login(a):
	var secret := Crypto.new().generate_random_bytes(13).hex_encode()
	var login := "пилот_1"
	await account_page(a)
	if failed:return
	await picture(a,"cloud-setup")
	press(a,"ManageLogin")
	fill(a,"PilotUsername",login)
	fill(a,"PilotPassword",secret)
	fill(a,"PilotConfirm",secret+"x")
	press(a,"AccountSubmit")
	check(a.popup.find_child("AccountError",true,false).visible,"confirmation mismatch explained")
	fill(a,"PilotConfirm",secret)
	await picture(a,"setup")
	press(a,"AccountSubmit")
	if not await wait_for(func():return a.popup.find_child("ManageLogin",true,false)!=null and a.popup.find_child("ManageLogin",true,false).text=="Сменить пароль","credentials attached to current pilot"):return
	await picture(a,"cloud-ready")
	a._close_dialog()
	var client=game("password-client")
	client._accounts()
	press(client,"OpenLogin")
	fill(client,"PilotUsername",login.to_upper())
	fill(client,"PilotPassword",secret+"x")
	press(client,"AccountSubmit")
	if not await wait_for(func():return client.popup.find_child("AccountError",true,false).visible,"incorrect password shown"):return
	check(client.accounts.state.players.is_empty() and not client.pilot_cloud.links.has(""),"bad password leaves guest intact")
	fill(client,"PilotPassword",secret)
	client.popup.find_child("PilotPassword",true,false).text_submitted.emit(secret)
	if not await wait_for(func():return client.accounts.state.active!="","Enter signs in on independent PC"):return
	var id:String=client.accounts.state.active
	check(client.profile.data.xp==721 and client.accounts.display_name()=="Леонид","password restores same career")
	check(client.pilot_cloud.links[id].key!=a.pilot_cloud.links[""].key,"separate device key")
	check(not FileAccess.get_file_as_string(client.pilot_cloud._path(id,"pilot-cloud.json")).contains(secret),"password not stored locally")
	await step(client)
	check(client.social.info.self.id==a.social.info.self.id and client.social.info.friends.size()==1,"password preserves friend graph")
	client.queue_free()
	await process_frame
	client=game("password-client")
	check(client.accounts.state.active==id and client.profile.data.xp==721,"restart remembers profile")
	await step(client)
	check(client.social.registered(),"restart remembers device")
	await account_page(a)
	press(a,"ManageLogin")
	await picture(a,"change")
	press(a,"ForgotPassword")
	var fresh := secret+"a"
	fill(a,"PilotPassword",fresh)
	fill(a,"PilotConfirm",fresh)
	press(a,"AccountSubmit")
	if not await wait_for(func():return a.popup.find_child("ManageLogin",true,false)!=null,"recover on original PC"):return
	a._close_dialog()
	client.profile.data.xp=761
	client.profile.save()
	var sync=client.pilot_cloud
	sync.retry(id)
	sync._process(3.)
	if not await wait_for(func():return sync.expired.has(id),"revoked device cannot write"):return
	Dialog.open(client)
	press(client,"ReconnectPilot")
	fill(client,"PilotUsername",login)
	fill(client,"PilotPassword",fresh)
	press(client,"AccountSubmit")
	if not await wait_for(func():return not sync.expired.has(id),"sign back in after reset"):return
	check(client.accounts.state.players.size()==1 and client.accounts.state.active==id and client.profile.data.xp==761,"reconnect without duplicate or progress loss")
	sync._process(3.)
	await wait_for(func():return sync.job.is_empty(),"offline changes synced")
	check(int(sync.links[id].revision)==2,"resumed existing revision history")
	client.queue_free()
	await process_frame

func run():
	var args=OS.get_cmdline_user_args()
	if args.size()<2 or not args[0].begins_with("http://127.0.0.1:") or not args[1].begins_with("ws://127.0.0.1:"):
		quit(2)
		return
	endpoint=args[0]
	relay=args[1]
	capture=OS.get_environment("FRIEND_CAPTURE")
	var a=await make("Леонид")
	var b=await make("Вера")
	if failed:return
	a._accounts()
	await picture(a,"profiles")
	Dialog.open(a)
	press(a,"PairCreate")
	await wait_for(func():return a.social.pairing.length()==12,"pair code")
	var code:String=a.social.pairing
	a._close_dialog()
	var c=game("third")
	Dialog.connect_pilot(c)
	await picture(c,"sign-in")
	press(c,"UseLoginCode")
	c.popup.find_child("PilotLoginCode",true,false).text=code
	c.popup.find_child("PilotLoginCode",true,false).text_changed.emit(code)
	press(c,"PilotSignIn")
	if not await wait_for(func():return c.accounts.state.active!="","pair new PC"):return
	check(c.profile.data.xp==721 and c.accounts.display_name()=="Леонид","same career and name")
	await step(a)
	check(a.social.pairing.is_empty(),"consumed code hidden on first PC")
	await step(c)
	check(c.social.info.self.id==a.social.info.self.id,"stable identity")
	Dialog.connect_pilot(b)
	press(b,"UseLoginCode")
	b.popup.find_child("PilotLoginCode",true,false).text=code
	b.popup.find_child("PilotLoginCode",true,false).text_changed.emit(code)
	press(b,"PilotSignIn")
	await wait_for(func():return not b.pilot_cloud.join_error.is_empty(),"one-time code rejected on reuse")
	b._close_dialog()
	a._friends("search")
	var query=a.popup.find_child("FriendQuery",true,false)
	query.text="вера"
	press(a,"SearchPilot")
	await wait_for(func():return not a.social.matches.is_empty(),"exact search")
	await picture(a,"search")
	press(a,"Request")
	await wait_for(func():return a.social.info.outgoing.size()==1,"sent request")
	await step(b)
	check(b.has_meta("notice_requests"),"friend request notification")
	b._friends()
	await picture(b,"requests")
	press(b,"Accept")
	await wait_for(func():return b.social.info.friends.size()==1,"mutual consent")
	await step(a)
	await step(c)
	check(a.social.info.friends.size()==1 and c.social.info.friends.size()==1,"persistent friendship across devices")
	await password_login(a)
	if failed:return
	c.social.offline()
	b.social.offline()
	await create_timer(.3).timeout
	await step(a)
	check(not a.social.info.friends[0].online,"friend offline")
	await step(b)
	await step(a)
	check(a.social.info.friends[0].online and a.get_meta("notice_friends").contains("в сети"),"online transition with notice")
	a._friends()
	press(a,"Tab_friends")
	await picture(a,"friends")
	await room(a,b,false)
	if failed:return
	await room(a,b,true)
	if failed:return
	a._friends("friends")
	press(a,"Manage")
	press(a,"remove")
	press(a,"Confirm")
	await wait_for(func():return a.social.info.friends.is_empty(),"removed")
	await step(b)
	check(b.social.info.friends.is_empty(),"mutual removal")
	c.accounts.select("")
	c._load_player()
	c._after_player_change()
	check(c.social.info.is_empty() and c.social.pairing=="" and c.social.notifications.is_empty(),"old account detached")
	for app in [a,b,c]:app.queue_free()
	await process_frame
	await process_frame
	print("FRIENDS ",count," checks ",int(failed)," failures")
	quit(1 if failed else 0)
