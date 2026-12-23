extends SceneTree
## Exercise real menu actions against an isolated copy of the default profile.
var checks := 0
var failures := 0
var app

func check(ok: bool, message: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var isolated := OS.get_environment("APEX_ISOLATED_ROOT").replace("\\","/").to_lower()
	if isolated.is_empty() or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(isolated+"/"):
		push_error("Run the menu tests with a separate user data directory.")
		quit(2)
		return
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	root.size=Vector2i(1280,720)
	app.settings.reduced_motion=true
	app.settings.ui=0
	app.settings.quality="low"
	app.profile.path="user://menu-test.json"
	app.settings_path="user://menu-settings.json"
	app.profile.import_legacy(app.catalog.default_profile.duplicate(true))
	app.show_screen("home")
	app.body.get_node("HomeWorkshop").pressed.emit()
	app.body.find_child("WorkshopDone",true,false).pressed.emit()
	check(app.screen=="home" and root.gui_get_focus_owner()==app.body.get_node("HomeWorkshop"),"Close returns to the home shortcut")
	app.body.get_node("HomeGarage").pressed.emit()
	app.body.get_node("GarageOwned").pressed.emit()
	check(app.catalog_rows.get_child_count()==app.profile.data.ownedCars.size(),"Owned filter lists the pilot's cars")
	app.body.get_node("GarageAll").pressed.emit()
	check(app.catalog_rows.get_child_count()==app.catalog.cars.size(),"All cars are available after clearing the filter")
	app.body.get_node("Paint2").pressed.emit()
	check(app.settings.paints.aurora==2 and app.settings.paints.size()==1,"A paint choice belongs to the selected car")
	app.body.get_node("GarageDesign").pressed.emit()
	var panel=app.body.get_node("LiveryPanel")
	for code in panel.Style.COUNT:
		var v=panel.Style.decode(code)
		check(panel.Style.encode(v.x,v.y,v.z,v.w)==code,"Livery selection round trip")
	check(panel.Style.valid(-1)==0 and panel.Style.valid(540)==0 and panel.Style.valid("3")==0,"Invalid styles default to stock")
	panel.groups[0][3].pressed.emit()
	panel.groups[1][8].pressed.emit()
	panel.groups[2][2].pressed.emit()
	panel.groups[3][0].pressed.emit()
	var chosen=app.style_index("aurora")
	check(chosen!=0 and app.style_index("volt")==0,"Style stays with one car")
	check(app.world.showroom_paints[0].get_shader_parameter("vinyl_layout").x==3.,"Preview on actual paint")
	app._back_from_menu()
	app.body.get_node("GarageDesign").pressed.emit()
	panel=app.body.get_node("LiveryPanel")
	check(panel.choice==Vector4i(3,8,2,0),"Keep choices when returning to the panel")
	check(app._flush_settings() and panel.Style.read(JSON.parse_string(FileAccess.get_file_as_string(app.settings_path)),"aurora")==chosen,"Saved style")
	panel.select(2)
	panel.set_category(2)
	panel.symbols[11].pressed.emit()
	panel.faces(2)
	panel.set_zone(1)
	panel.set_category(1)
	panel.symbols[3].pressed.emit()
	panel.set_detail(8,"_ink")
	panel.select(3)
	panel.serial=0
	panel.step_number(0,-1)
	panel.step_number(1,-1)
	var previous_ink:int=panel.style.side_ink
	panel.number_ink(9)
	var custom:int=app.style_index("aurora")
	var ink:Dictionary=panel.Style.unpack(custom)
	check(ink.digit_ink==9 and ink.plate==2 and ink.side_ink==previous_ink,"Digits keep their own ink")
	check(ink.number==101 and ink.faces==2 and ink.side==36 and ink.hood==16 and ink.hood_ink==8,"Two zones and 99")
	check(panel.Style.decode(custom)==Vector4i(3,8,2,0),"Preserve finish with new decals")
	check(app._flush_settings() and panel.Style.read(JSON.parse_string(FileAccess.get_file_as_string(app.settings_path)),"aurora")==custom,"Save complete studio design")
	panel.get_node("CleanBody").pressed.emit()
	check(panel.style.side==0 and panel.style.hood==0 and panel.style.number==1 and panel.style.bands==3 and panel.style.brand==1,"Clean has no marks")
	check(app.paint_index("aurora")==2 and panel.choice.z==2,"Clean keeps colour and finish")
	check(app.world.showroom_paints[0].get_shader_parameter("film_removed")==true,"Clean paint suppresses the printed seam mask")
	panel.restore()
	panel=app.body.get_node("LiveryPanel")
	check(app.style_index("aurora")==chosen and panel.Style.valid(panel.Style.LIMIT)==0,"Restore opening design and reject overflow")
	panel.reset()
	check(app.style_index("aurora")==0 and app.paint_index("aurora")==0,"Factory reset")
	check(app.world.showroom_paints[0].get_shader_parameter("film_removed")==false,"Factory reset restores stock shading")
	app._back_from_menu()
	app.set_paint(2)
	app.top.get_node("Menu_workshop").pressed.emit()
	await process_frame
	check(app.screen=="workshop" and app.workshop.summary_layer.visible,"Tuning is one click from the global menu")
	var work=app.workshop
	work._queue_value("pressureF",work.setup.values.pressureF+.1)
	work.tab_buttons.parts.pressed.emit()
	check(work.pending.is_empty(),"Tab changes commit pending adjustments")
	var parts=work.parts
	var old: Dictionary=app.profile.data.duplicate(true)
	var cost: int=app.car().components.induction[1].price
	parts.details.get_node("Tier2").pressed.emit()
	check(parts.details.get_node("InstallPart").disabled,"Buying a locked level is disabled")
	parts.details.get_node("Tier1").pressed.emit()
	check(app.profile.data==old and not parts.details.get_node("InstallPart").disabled,"Preview is free and does not change the setup")
	check(parts.details.get_node("PartDelta0").text.begins_with("+"),"Intake comparison uses the forecast")
	parts.details.get_node("InstallPart").pressed.emit()
	app._close_dialog()
	check(app.profile.data==old,"Cancel leaves the wallet and parts untouched")
	parts.details.get_node("InstallPart").pressed.emit()
	app.popup.find_child("ConfirmPart",true,false).pressed.emit()
	check(app.profile.data.credits==old.credits-cost and work.setup.components.induction==1,"Buying confirms amount and installs once")
	check(int(app.profile.data.upgrades.aurora.components.induction)==1 and app.wallet.text==app.UI.money(old.credits-cost),"Wallet and ownership update together")
	parts._request_install()
	check(not is_instance_valid(app.popup) and app.profile.data.credits==old.credits-cost,"No duplicate payment")
	work._undo()
	check(work.setup.components.induction==0 and app.profile.data.credits==old.credits-cost,"Undo removes a part without changing ownership")
	work._redo()
	check(work.setup.components.induction==1 and parts.tier==1,"Redo restores the model selection")
	parts._preview(0)
	parts._request_install()
	check(work.setup.components.induction==0 and app.profile.data.credits==old.credits-cost,"Returning to stock is free")
	parts._preview(1)
	parts._request_install()
	check(work.setup.components.induction==1 and app.profile.data.credits==old.credits-cost,"Refitting a purchased part is free")
	parts._preview(2)
	check(parts.details.get_node("InstallPart").disabled,"Insufficient credits prevent purchase")
	app.profile.data.credits=5000
	parts._choose(parts.entries.size()-1)
	parts._preview(1)
	var package_cost: int=app.car().upgradeCosts.engine[0]
	parts._request_install()
	app.popup.find_child("ConfirmPart",true,false).pressed.emit()
	check(app.profile.data.credits==5000-package_cost and work.setup.installed.engine==1,"Upgrade package uses its own price and level")
	parts._preview(2)
	var lock_before: Dictionary=app.profile.data.duplicate(true)
	app.weekend.state.lock={"signature":"closed"}
	parts._request_install()
	check(app.profile.data==lock_before and not is_instance_valid(app.popup),"Parc fermé protects purchases")
	app.weekend.state.lock={}
	work._select_tab("settings")
	check(work.summary_layer.visible and not parts.visible and not work.bench_layer.visible,"Preview ends when returning to adjustments")
	var undo_size: int=work.undo_stack.size()
	work._select_tab("saved")
	work._save_dialog()
	var name_field := app.popup.find_children("*","LineEdit",true,false)[0] as LineEdit
	name_field.text="Спринт"
	name_field.text_submitted.emit(name_field.text)
	check(app.career.saved_setups("aurora")[0].name=="Спринт" and not is_instance_valid(app.popup),"Saving by keyboard closes the dialog")
	work._duplicate_saved(0)
	work._rename_dialog(1)
	app.popup.find_children("*","LineEdit",true,false)[0].text="Квалификация"
	app.popup.find_child("SaveSetup",true,false).pressed.emit()
	check(app.career.saved_setups("aurora")[1].name=="Квалификация","Rename the copy independently")
	work._delete_saved(1)
	app._close_dialog()
	check(app.career.saved_setups("aurora").size()==2,"Cancel deletion keeps both setups")
	work._delete_saved(1)
	app.popup.find_child("DeleteSetup",true,false).pressed.emit()
	check(app.career.saved_setups("aurora").size()==1 and work.tab=="saved" and work.undo_stack.size()==undo_size,"Manage setups without leaving or resetting undo")
	work._select_tab("bench")
	check(work.bench_layer.visible and work.charts[0].visible,"Measurements have their own view")
	for spec in app.catalog.cars:
		if spec.id not in app.profile.data.ownedCars: app.profile.data.ownedCars.append(spec.id)
		app.selected_car=spec.id
		app.workshop_section="vehicle"
		app.show_screen("workshop")
		work=app.workshop
		work._select_tab("parts")
		parts=work.parts
		check(parts.entries.size()==(9 if spec.id=="volt" else 11),"Catalogue respects powertrain: "+spec.id)
		var original: Dictionary=app.profile.data.duplicate(true)
		for index in parts.entries.size():
			parts._choose(index,false)
			var entry: Dictionary=parts.entries[index]
			var key: String=spec.id+"/"+entry.key
			check(entry.options.size()>=2 and app.world.assembly_section==entry.assembly,"Correct assembly "+key)
			check(not parts.focus_nodes.is_empty() or entry.package,"Physical component can be highlighted: "+key)
			if not parts.focus_nodes.is_empty():
				parts._toggle_focus()
				check(parts.focus_nodes.any(func(node):return node.is_visible_in_tree()),"Isolated geometry is visible: "+key)
				parts._toggle_focus()
			parts._preview(1)
			check(app.world.current_id==spec.id and app.profile.data==original,"Preview belongs to the car and makes no purchase: "+key)
			await process_frame
		work._select_tab("settings")
		check(app.world.assembly_section=="vehicle","Leaving the catalog restores the selected assembly")
		await process_frame
	print("MENU WORKSHOP: ",checks," checks, ",failures," failures")
	app.queue_free()
	await create_timer(.2).timeout
	quit(1 if failures else 0)
