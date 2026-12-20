extends RefCounted

const UI=preload("res://scripts/presentation/ui.gd")
const Tuning=preload("res://scripts/domain/native_tuning.gd")

# Comparing never activates a car, touches the livery, or charges the pilot.
static func open(app) -> void:
	var box:=VBoxContainer.new()
	box.add_theme_constant_override("separation",18)
	UI.explanation(box,"Выбери две машины. Зелёные числа показывают, на сколько одна машина лучше другой по этому показателю.",18)
	var headings:=UI.row(box,26)
	var pickers:=[]
	var choices:=[app.viewed_index,app.garage_reference]
	var content:=UI.row(box,26)
	for i in 2:
		var pick:=OptionButton.new()
		pick.name="CompareChoice%d"%i
		pick.accessibility_name="Машина для сравнения %d"%(i+1)
		pick.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		pick.custom_minimum_size.y=54
		for spec in app.catalog.cars:pick.add_item(spec.name)
		pick.select(choices[i])
		headings.add_child(pick)
		pickers.append(pick)
		pick.item_selected.connect(func(index):
			if index==choices[1-i]:
				choices[1-i]=choices[i]
				pickers[1-i].select(choices[i])
			choices[i]=index
			_render(app,content,choices))
	_render(app,content,choices)
	app.dialog("Сравнение машин",box,Vector2(1460,932))
	pickers[1].grab_focus()

static func _render(app,content:Control,choices:Array) -> void:
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	var models:=[]
	for i in choices:
		var car:Dictionary=app.catalog.cars[i]
		var f:Dictionary=app._current_forecast(car)
		var hp:=roundi(f.powerKw/Tuning.KW_PER_METRIC_HP)
		models.append([hp,roundi(f.mass),roundi(f.topKmh),roundi(hp*1000./f.mass)])
	for i in 2:
		var car:Dictionary=app.catalog.cars[choices[i]]
		var owned:bool=car.id in app.profile.data.ownedCars
		var card:=UI.sheet(content,13,22,UI.SHEET)
		var photo:=TextureRect.new()
		photo.texture=load("res://assets/thumbnails/%s.png"%car.id)
		photo.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		photo.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		photo.custom_minimum_size.y=192
		card.add_child(photo)
		var label:="Твоя настройка" if owned else "Заводская комплектация"
		UI.line_of(card,label+"    /    "+str(car.powertrain.drive),19,UI.SECONDARY)
		for j in 4:
			var line:=UI.row(card,18)
			var value:int=models[i][j]
			var other:int=models[1-i][j]
			var better:=value<other if j==1 else value>other
			UI.line_of(line,["Мощность","Масса","Макс. скорость","На тонну"][j],20)
			var unit:String=["л.с.","кг","км/ч","л.с."][j]
			if other!=value:line.add_child(UI.label("%+d"%(value-other),18,Color("00634a") if better else UI.SECONDARY))
			line.add_child(UI.label("%d %s"%[value,unit],24))
			UI.level_bar(card,float(value)/maxi(1,maxi(value,other)),UI.PRIMARY if better else Color("737d90"),5)
		var detail:="В гараже"
		if owned:
			detail+="   ·   Сохранённые наборы    %d"%app.career.saved_setups(car.id).size()
		else:
			var status:Dictionary=app.career.car_status(car.id)
			var left:=PackedStringArray()
			if status.missingCredits:left.append(UI.money(status.missingCredits))
			if status.missingXp:left.append(str(status.missingXp)+" XP")
			detail=UI.money(status.price)+"   ·   "+("Можно купить" if status.canBuy else "Ещё  "+"  ·  ".join(left))
		UI.line_of(card,detail,19,UI.SECONDARY)
		var choice:=int(choices[i])
		var anchor:=int(choices[1-i])
		var link:=UI.action(card,"PreviewCompared%d"%i,"Уже выбрана" if car.id==app.selected_car else "Выбрать машину" if owned else "Посмотреть в гараже",func():
			app.garage_reference=anchor
			app._close_dialog()
			if not owned:app.garage_owned_only=false
			if app.viewed_index==choice:app.show_screen("garage")
			else:app._view_car(choice),i==1)
		link.disabled=car.id==app.selected_car and choice==app.viewed_index
		if car.id==app.selected_car and choice!=app.viewed_index:link.text="К выбранной машине"
