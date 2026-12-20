extends Control
## Shop selections are temporary. Only the explicit install action changes the profile.
const UI = preload("res://scripts/presentation/ui.gd")
const Tuning = preload("res://scripts/domain/native_tuning.gd")
const PACKAGES = {
	"engine":["Пакет двигателя","engine","Мощность и разгон","base"],
	"tyres":["Комплект шин","vehicle","Сцепление с трассой","grip"],
	"brakes":["Тормозная система","brakes","Эффективность торможения","brake"],
	"aero":["Аэродинамика","vehicle","Прижимная сила","down"]
}
const EFFECTS = {
	"induction":["heat","Тепловая нагрузка"],"internals":["heat","Тепловая нагрузка"],
	"cooling":["cooling","Охлаждение"],"transmission":["gearCooling","Охлаждение КПП"],
	"clutch":["clutchCooling","Охлаждение сцепления"],"dampers":["damperSupport","Поддержка подвески"],
	"brakeCooling":["brakeCooling","Охлаждение тормозов"]
}
var workshop
var entries: Array[Dictionary] = []
var selected := 0
var tier := 0
var listing: ScrollContainer
var category_buttons: Array[Button] = []
var details: Control
var isolate: Button
var isolated := false
var focus_nodes: Array[MeshInstance3D] = []
var finishes: Array[Dictionary] = []

func build(owner_screen) -> void:
	workshop = owner_screen
	name = "PartsBrowser"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(1920,1080)
	visible = false

func _caption(parent: Control, text: String, rect: Rect2, pixels: int, color: Color = UI.TEXT, weight: int = 550) -> Label:
	var label := UI.label(text,pixels,color)
	label.add_theme_font_override("font",UI.font(weight))
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UI.place(label,parent,rect)
	return label

func _set_entries() -> void:
	entries.clear()
	var spec: Dictionary = workshop.spec
	var section: String = workshop.section
	for category in workshop.app.catalog.component_categories:
		if section != "vehicle" and category.section != section and not (section == "brakes" and category.id == "brakeCooling"): continue
		var options: Array = spec.components.get(category.id,[])
		if options.size() < 2: continue # e.g. no clutch or intake on the electric car
		var assembly: String = "brakes" if category.id == "brakeCooling" and section != "chassis" else category.section
		entries.append({"key":category.id,"label":category.name,"assembly":assembly,"options":options,"package":false})
	for key in PACKAGES:
		var info: Array = PACKAGES[key]
		var parent_section: String = "chassis" if key in ["tyres","aero"] else info[1]
		if section not in ["vehicle",parent_section]: continue
		var options := [{"tier":0,"name":"Заводская настройка","price":0}]
		for i in spec.upgradeCosts[key].size():
			options.append({"tier":i+1,"name":"Уровень %d" % (i+1),"price":spec.upgradeCosts[key][i]})
		entries.append({"key":key,"label":info[0],"assembly":info[1],"options":options,"package":true})

func _installed(entry: Dictionary) -> int:
	return int(workshop.setup["installed" if entry.package else "components"].get(entry.key,0))

func _owned(entry: Dictionary) -> int:
	var upgrades: Dictionary = workshop.app.profile.data.upgrades[workshop.spec.id]
	return int(upgrades.get(entry.key,0) if entry.package else upgrades.components.get(entry.key,0))

func open_section() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	category_buttons.clear()
	focus_nodes.clear()
	visible = true
	isolated = false
	_set_entries()
	UI.plate(self,Rect2(54,277,482,661))
	_caption(self,"Каталог",Rect2(80,296,280,48),31,UI.TEXT,730)
	_caption(self,"%02d" % entries.size(),Rect2(384,299,122,42),22,UI.SECONDARY).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	listing = ScrollContainer.new()
	listing.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	listing.follow_focus=true
	UI.place(listing,self,Rect2(74,362,444,550))
	var column := UI.column(listing,10)
	column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if entries.is_empty():
		workshop._paragraph(column,"У этого узла есть только регулировки.")
		return
	for i in entries.size():
		var entry: Dictionary = entries[i]
		var button := UI.button("",_choose.bind(i))
		button.name = "Category_"+entry.key
		button.custom_minimum_size = Vector2(0,89)
		button.accessibility_name = entry.label
		UI.glyph(button,entry.key if entry.key in ["induction","internals","cooling","clutch","transmission","tyres","aero"] else entry.assembly,Rect2(22,28,32,32),UI.SECONDARY)
		_caption(button,entry.label,Rect2(75,12,322,34),21,UI.TEXT,650)
		_caption(button,"",Rect2(75,49,332,26),16,UI.SECONDARY).name="InstalledPart"
		column.add_child(button)
		category_buttons.append(button)
	details = Control.new()
	details.mouse_filter=Control.MOUSE_FILTER_IGNORE
	UI.place(details,self,Rect2(1384,277,482,661))
	isolate=UI.button("Только деталь",_toggle_focus)
	isolate.name="PartIsolation"
	isolate.toggle_mode=true
	isolate.add_theme_font_size_override("font_size",18)
	UI.place(isolate,self,Rect2(1151,865,202,52))
	_choose(0,false)

func _choose(index: int, focus: bool = true) -> void:
	selected = index
	tier = _installed(entries[index])
	workshop.working_view = entries[index].key in ["internals","clutch","transmission"]
	workshop.display_buttons[0].set_pressed_no_signal(workshop.working_view)
	isolated=entries[index].key in ["tyres","aero"] and workshop.spec.id in workshop.Detail.WHEELBASE
	_refresh()
	if focus: category_buttons[index].grab_focus()

func _preview(level: int) -> void:
	tier=level
	_refresh()
	var button := details.get_node_or_null("Tier%d" % tier) as Button
	if button: button.grab_focus()

func _candidate() -> Dictionary:
	var next: Dictionary = workshop.setup.duplicate(true)
	var entry := entries[selected]
	next["installed" if entry.package else "components"][entry.key]=tier
	return next

func refresh_installed() -> void:
	if not visible or entries.is_empty(): return
	tier = _installed(entries[selected])
	_refresh()

func _refresh() -> void:
	var entry := entries[selected]
	var current := _installed(entry)
	var owned := _owned(entry)
	for i in category_buttons.size():
		var category := entries[i]
		var active: Dictionary = category.options[_installed(category)]
		UI.segment(category_buttons[i],i==selected)
		var status := category_buttons[i].get_node("InstalledPart") as Label
		status.text = active.name
		status.add_theme_color_override("font_color",UI.PRIMARY if i==selected else UI.SECONDARY)
	for child in details.get_children():
		details.remove_child(child)
		child.queue_free()
	var next := _candidate()
	workshop._show_model(entry.assembly,next.components,next.installed,entry.key if isolated else "")
	workshop.section_title.text=entry.label
	_style_part(entry)
	UI.plate(details,Rect2(0,0,482,661))
	_caption(details,"ПАКЕТ УЛУЧШЕНИЙ" if entry.package else "ВАРИАНТЫ ДЕТАЛИ",Rect2(24,18,407,32),17,UI.PRIMARY,730)
	var selected_option: Dictionary = entry.options[tier]
	for option in entry.options:
		var level := int(option.tier)
		var active := level==tier
		var tile := UI.button("",_preview.bind(level))
		tile.name="Tier%d"%level
		tile.accessibility_name=option.name
		var label: String = "На машине" if level==current else "В наличии" if level<=owned else UI.money(option.price)
		tile.tooltip_text="%s · %s" % [option.name,label]
		UI.segment(tile,active)
		UI.place(tile,details,Rect2(22,61+level*62,438,53))
		_caption(tile,option.name,Rect2(14,3,277,46),17,UI.TEXT,610)
		_caption(tile,label,Rect2(288,3,134,46),16,UI.PRIMARY if level==current or active else UI.SECONDARY,610).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	var y: int = 61+entry.options.size()*62
	var note: String = selected_option.get("description","")
	if entry.package:
		var physics_key: String = PACKAGES[entry.key][3]
		var data := Tuning.tuned_car(workshop.spec,next.installed)
		var gain := roundi(100*(float(data.phys[physics_key])/maxf(.0001,float(workshop.spec.phys[physics_key]))-1))
		note = "%s   %+d%% к заводскому уровню" % [PACKAGES[entry.key][2],gain] if tier>0 else "Заводская настройка без улучшений."
	var description := _caption(details,note.replace("; ","  ·  "),Rect2(25,y,431,62),18,UI.SECONDARY)
	description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_caption(details,"На машине" if tier==current else "После установки",Rect2(25,y+70,232,30),18,UI.TEXT,690)
	if tier!=current:
		_caption(details,"Сейчас   →   Прогноз",Rect2(260,y+70,197,30),16,UI.PRIMARY,630).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	_comparison(entry,next,y+105)
	var blocked := _blocked_reason(entry)
	var action := UI.button("Установлено" if tier==current else "Установить бесплатно" if tier<=owned else "Установить за  "+UI.money(selected_option.price),_request_install,true)
	action.disabled = tier==current or not blocked.is_empty()
	if not blocked.is_empty(): action.text = "Недоступно"
	action.name="InstallPart"
	action.add_theme_font_size_override("font_size",20)
	var hint := blocked
	if hint.is_empty():
		if tier==current: hint = "Выбери другой вариант для сравнения"
		elif tier<=owned: hint = "Деталь уже в коллекции"
		else: hint = "После покупки останется "+UI.money(workshop.app.profile.data.credits-selected_option.price)
	_caption(details,hint,Rect2(22,535,438,32),17,Color("9d4c02") if not blocked.is_empty() else UI.SECONDARY).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	UI.place(action,details,Rect2(22,575,438,62))

func _comparison(entry: Dictionary, next: Dictionary, y: int) -> void:
	var spec: Dictionary = workshop.spec
	var existing: Dictionary = workshop.setup
	var old_car := Tuning.tuned_car(spec,existing.installed)
	var new_car := Tuning.tuned_car(spec,next.installed)
	var before := Tuning.forecast(old_car,existing)
	var after := Tuning.forecast(new_car,next)
	var metrics := [
		["Мощность",roundi(before.powerKw/Tuning.KW_PER_METRIC_HP),roundi(after.powerKw/Tuning.KW_PER_METRIC_HP),"л.с."],
		["Макс. скорость",roundi(before.topKmh),roundi(after.topKmh),"км/ч"],
		["Масса",roundi(before.mass),roundi(after.mass),"кг"]]
	if entry.package and entry.key!="engine":
		var key: String = PACKAGES[entry.key][3]
		var scale := 100.0/maxf(.0001,float(spec.phys[key]))
		metrics[1]=[{"tyres":"Сцепление","brakes":"Торможение","aero":"Прижим"}[entry.key],roundi(old_car.phys[key]*scale),roundi(new_car.phys[key]*scale),"%"]
	elif not entry.package:
		var effect: Array = EFFECTS[entry.key]
		metrics[1]=[effect[1],roundi(Tuning.component_effects(spec,existing)[effect[0]]*100),roundi(Tuning.component_effects(spec,next)[effect[0]]*100),"%"]
	for i in metrics.size():
		var row: Array=metrics[i]
		var line := y+i*37
		var change := int(row[2])-int(row[1])
		var good: bool = change<0 if row[0] in ["Масса","Тепловая нагрузка"] else change>0
		_caption(details,row[0],Rect2(25,line,194,35),17,UI.SECONDARY)
		var pair := ("%s → " % row[1] if change else "") + "%s %s" % [row[2],row[3]]
		_caption(details,pair,Rect2(221,line,163,35),17,UI.TEXT,660).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		var delta := _caption(details,"%+d" % change if change else "—",Rect2(389,line,68,35),17,UI.SECONDARY if not change else UI.PRIMARY if good else Color("9d4c02"),680)
		delta.name="PartDelta%d"%i
		delta.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT

func _blocked_reason(entry: Dictionary) -> String:
	if workshop._locked(): return "Изменения закрыты после квалификации"
	if workshop.running: return "Сначала останови испытание"
	if tier<=_owned(entry): return ""
	if tier>_owned(entry)+1: return "Сначала купи уровень %d" % (tier-1)
	var cost := int(entry.options[tier].price)
	var missing := cost-int(workshop.app.profile.data.credits)
	return "Не хватает "+UI.money(missing) if missing>0 else ""

func _request_install() -> void:
	var entry := entries[selected]
	if not _blocked_reason(entry).is_empty() or tier==_installed(entry): return
	if tier<=_owned(entry):
		workshop._commit(_candidate())
		refresh_installed()
		return
	var option: Dictionary=entry.options[tier]
	var dialog := VBoxContainer.new()
	dialog.custom_minimum_size.x=684
	dialog.add_theme_constant_override("separation",19)
	dialog.add_child(UI.label("%s   /   %s" % [workshop.spec.name,entry.label],20,UI.SECONDARY))
	dialog.add_child(UI.label(option.name,28))
	dialog.add_child(UI.label("Баланс после покупки   "+UI.money(workshop.app.profile.data.credits-option.price),21))
	var confirm := UI.button("Купить и установить за "+UI.money(option.price),_purchase.bind(entry.key,tier),true)
	confirm.name="ConfirmPart"
	confirm.custom_minimum_size.y=60
	dialog.add_child(confirm)
	workshop.app.dialog("Покупка детали",dialog)

func _purchase(key: String, level: int) -> void:
	var app = workshop.app
	if not is_visible_in_tree() or not is_instance_valid(app.popup): return
	app._close_dialog()
	var entry := entries[selected]
	if key!=entry.key or tier!=level or tier<=_owned(entry) or not _blocked_reason(entry).is_empty(): return
	var next := _candidate()
	if not app.weekend.can_edit(next): return
	var id: String=workshop.spec.id
	# Treat payment, installation and the save as one operation so failure
	# restores both the previous setup and the wallet.
	var accepted: bool=app.profile.transact(func():
		var paid: bool=app.career.purchase_upgrade(id,key) if entry.package else app.career.purchase_component(id,key,level)
		return paid and app.career.update_setup(id,next)
	)
	if accepted:
		app.weekend.setup_changed(next)
		workshop._accept_committed(workshop.setup.duplicate(true),true)
		app.notify("Установлено · "+str(entry.options[level].name))
	else:
		app.notify("Установку не удалось сохранить. Баланс не изменился.")
	refresh_installed()

func _style_part(entry: Dictionary) -> void:
	focus_nodes.clear()
	finishes.clear()
	var materials := {}
	var model: Node3D=workshop.app.world.current_model
	if not is_instance_valid(model): return
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if mesh.mesh==null: continue
		var detail := _matches(mesh,entry.key)
		if detail: focus_nodes.append(mesh)
		if entry.assembly=="vehicle" and not detail: continue
		for surface in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(surface) as StandardMaterial3D
			if not source or source.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED: continue
			var key := source.get_instance_id()*2+int(detail)
			if not materials.has(key):
				var mat := source.duplicate() as StandardMaterial3D
				mat.albedo_color=source.albedo_color.lerp(Color("1039f5") if detail else Color("4a586d"),.87 if detail else .46)
				mat.metallic=.48 if detail else mat.metallic
				mat.roughness=.29 if detail else clampf(mat.roughness,.24,.62)
				materials[key]=mat
			if detail:
				finishes.append({"mesh":mesh,"index":surface,"source":source,"highlight":materials[key]})
			mesh.set_surface_override_material(surface,materials[key])
	isolate.visible=not focus_nodes.is_empty()
	if not isolate.visible: isolated=false
	_apply_focus()

const TAGS := {
		"induction":["intake","plenum","charge-pipe","compressor","boost","turbo","throttle"],
		"internals":["piston","connecting rod","crankshaft","rotor core","rotor-core","copper-winding","stator","motor-core","electric motor"],
		"cooling":["coolant","radiator","cooling","fan-blade","fan blade","water-pump"],
		"transmission":["gear","transmission","reducer","differential","input-shaft"],
		"clutch":["clutch","flywheel"],"dampers":["damper","strut","coil spring","coil-spring"],
		"brakeCooling":["brake-duct","brake duct","cooling","ventilation","brake-air"],
		"brakes":["disc","rotor","caliper","brake"],"engine":["block","inverter","cylinder","motor"],
		"aero":["wing","splitter","spoiler","diffuser"],"tyres":["tire","tyre","wheel-spin","wheel_spin"]}

func _matches(node: MeshInstance3D, key: String) -> bool:
	var tag: Dictionary=node.get_meta("extras",{})
	if tag.has("bench_slot"):
		var category: String=tag.get("componentCategory","")
		if key=="engine": return category=="engine" or (category=="internals" and tag.has("cutawayOpacity"))
		if key in ["internals","clutch","transmission"] and tag.has("cutawayOpacity"): return false
		return category==key
	var part: Node = node
	while part and part!=workshop.app.world.current_model:
		var data: Dictionary=part.get_meta("extras",{})
		if data.get("componentCategory","")==key: return true
		var source := str(data.get("source_name",part.name)).to_lower()
		for word in TAGS[key]:
			if source.contains(word): return true
		part=part.get_parent()
	return false

func _toggle_focus() -> void:
	isolated=not isolated
	if entries[selected].key in ["tyres","aero"] and workshop.spec.id in workshop.Detail.WHEELBASE:
		_refresh()
		return
	_apply_focus()

func _apply_focus() -> void:
	isolate.set_pressed_no_signal(isolated)
	isolate.text="Показать узел" if isolated else "Только деталь"
	for surface in finishes:
		surface.mesh.set_surface_override_material(surface.index,surface.source if isolated else surface.highlight)
	workshop.motion.apply(0.0,{},false,workshop.exploded,workshop.heat,true,isolated or workshop.working_view)
	if isolated:
		for item in workshop.motion.entries:
			var node: Node3D=item.node
			if node is MeshInstance3D: node.visible = node in focus_nodes and not (item.data.has("cutawayOpacity") and entries[selected].key=="internals")
		# Internals can sit behind several hidden cutaway groups in a GLB.
		# Reveal parents as well. motion.apply restores the authored view.
		for mesh in focus_nodes:
			var group: Node=mesh.get_parent()
			while group and group!=workshop.app.world.current_model:
				if group is Node3D: group.visible=true
				group=group.get_parent()
	workshop.pose_dirty=false
	workshop.app.world.contact_shadow.visible=not isolated and workshop.app.world.assembly_section=="vehicle"
	workshop._refit_model()
	if workshop.spec.id in workshop.Detail.WHEELBASE:
		var select: String = entries[selected].key
		if select in ["brakes","brakeCooling"]:
			# Frame the physical corner and keep the preview materials. A full
			# car-wide bounding box makes the small hose nearly invisible.
			var views: Array = workshop.Detail.details(workshop.spec.id,"brakes",{})
			workshop._aim_detail(views[1 if select=="brakes" else 3])
		elif select=="dampers":
			workshop._aim_detail(["","wheel_fl",Vector3(-.2,.18,0),Vector3(.34,.43,-1),1.83,false])
