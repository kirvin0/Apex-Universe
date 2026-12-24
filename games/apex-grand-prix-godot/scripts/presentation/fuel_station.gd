extends Control

const UI = preload("res://scripts/presentation/ui.gd")
const Energy = preload("res://scripts/engineering/race_energy.gd")
const Market = Energy.Market
const Stops = preload("res://scripts/roam/roadside.gd")
const SURCHARGE := (Market.DELIVERY_FACTOR-1)*100
const WARN := Color("9d4c02")
const DIM := Color("485260")
var app
var trip: Energy
var launch: Callable
var travelling: Callable
var in_valley := false
var replenished: Callable
var slider: HSlider
var goal: Label
var amount: Label
var money: Label
var buy: Button
var fallback: Button
var meter: Panel
var plan_fill: Panel
var options := []
var grants := false
var target := 0.0
var active_profile

static func prepare(owner_app, kind := "") -> Energy:
	var car_id: String = owner_app.selected_car
	var item: Dictionary = owner_app.active_event
	var venue: Dictionary = owner_app.track(item.get("trackId",owner_app.track_id))
	var laps: int = int(item.get("laps",owner_app.laps))
	var data: Dictionary = owner_app.profile.data
	var model := Energy.new(car_id,data)
	model.plan(venue,laps,owner_app.career.active_setup(car_id).values.ecu,not kind.is_empty())
	return model

static func check_start(owner_app, kind: String, start: Callable) -> bool:
	var model := prepare(owner_app,kind)
	if model.left+Energy.EMPTY>=model.recommended: return true
	open(owner_app,model,start)
	return false

static func shortcut(owner_app, panel: Control, rect: Rect2) -> Button:
	var button: Button = owner_app._menu_button("",func():open(owner_app,prepare(owner_app)))
	button.name="FuelStop"
	button.add_theme_font_size_override("font_size",19)
	UI.place(button,panel,rect)
	refresh(button,prepare(owner_app))
	return button

static func refresh(button: Button, model: Energy) -> void:
	var title := "Заряд" if model.electric else "Бак"
	var low := model.left<model.recommended
	if button.size.x>=320:
		title="Зарядить" if model.electric else "Заправить"
	button.text = "%s   ·   %s   ↗"%[title,model.display()]
	button.tooltip_text = "В лобби +%d %% к средней цене трёх АЗС. Сравнить цены можно на карте долины."%SURCHARGE
	button.add_theme_color_override("font_color",WARN if low else UI.PRIMARY)

static func open(owner_app, model: Energy, start := Callable(), purchase:=Callable(),on_filled:=Callable()) -> void:
	var card = new()
	card.app=owner_app
	card.trip=model
	card.in_valley=purchase.is_valid()
	model.delivery=not card.in_valley
	if model.delivery:model.market_slot=Market.slot()
	card.launch=start
	card.travelling=purchase
	card.replenished=on_filled
	card.active_profile=owner_app.profile
	card.build()

func _text(value: String, x: int, y: int, width: int, height: int, size_px: int, color: Color=UI.TEXT, right:=false) -> Label:
	var label := UI.label(value,size_px,color)
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	if right: label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	UI.place(label,self,Rect2(x,y,width,height))
	return label

func build() -> void:
	name="Station"
	custom_minimum_size = Vector2(900,566)
	var car: Dictionary = app.car()
	var free_drive:=trip.route=="blackstone-valley"
	var venue: Dictionary = {"name":"Blackstone Valley"} if free_drive else app.track(trip.route)
	var energy := "Зарядка" if trip.electric else "Заправка"
	var title := energy+"   /   "+str(car.name)
	if trip.delivery:title+="    ·    Лобби  +%d %%"%SURCHARGE
	else:title+="    /    "+Stops.SITES[trip.station_id].name.trim_prefix("АЗС · ")
	_text("В батарее" if trip.electric else "В баке",0,0,320,26,18,DIM)
	_text("%.1f / %d %s"%[trip.left,trip.capacity,trip.unit],0,28,396,58,37)
	_text("%s   ·   %.2f км"%[venue.name,trip.kms],350,0,550,26,18,DIM,true)
	goal = _text("На дистанцию с запасом   %.0f %s"%[trip.recommended,trip.unit],396,31,504,49,22,UI.TEXT,true)
	if launch.is_valid(): goal.modulate=WARN
	UI.plate(self,Rect2(0,98,900,18),Color("dce1ea"),Color.TRANSPARENT,5)
	plan_fill = UI.plate(self,Rect2(0,98,900,18),Color("5a9079"),Color.TRANSPARENT,5)
	meter = UI.plate(self,Rect2(0,98,900,18),UI.PRIMARY,Color.TRANSPARENT,5)
	meter.size.x=trip.fraction()*900
	meter.visible=trip.left>0
	UI.rule(self,Rect2(clampf(900.0*trip.recommended/trip.capacity,1,897),92,2,30),UI.TEXT)
	if not free_drive:
		_text("В лобби +%d %% к средней цене трёх АЗС. Цена зафиксирована до закрытия."%SURCHARGE,0,310,900,24,16,DIM)
	var full := trip.capacity-trip.left<=Energy.EMPTY
	slider=HSlider.new()
	slider.name="FillLevel"
	slider.step=.01
	slider.min_value=0
	slider.max_value=trip.capacity
	slider.editable=not full
	slider.focus_mode=Control.FOCUS_ALL
	slider.accessibility_name="Заряд после пополнения" if trip.electric else "Запас после заправки"
	UI.place(slider,self,Rect2(0,127,900,32))
	slider.value_changed.connect(_preview)
	var extra := 10.0 if not trip.electric else 20.0
	for i in 3:
		var captions := ["На дистанцию","+%d %s"%[extra,trip.unit],"До 100 %" if trip.electric else "До полного"]
		var value: float = [trip.recommended,minf(trip.capacity,trip.left+extra),trip.capacity][i]
		var item: Button = app._menu_button(captions[i],_choose.bind(value))
		item.name=["RaceLoad","TopUp","Full"][i]
		item.disabled=value<=trip.left+Energy.EMPTY
		options.append([item,value])
		UI.place(item,self,Rect2(i*305,177,290,52))
	if full:
		slider.hide()
		for entry in options:entry[0].hide()
		var status:=_text("Батарея полностью заряжена" if trip.electric else "Бак полон",0,148,900,59,27,UI.PRIMARY)
		status.name="FullStatus"
		status.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	amount = _text("",0,240,500,40,22)
	amount.visible=not full
	money = _text("",440,240,460,40,19,DIM,true)
	money.visible=not full
	var stats := "Средний расход   %.1f %s/100 км"%[trip.history,trip.unit] if trip.history>0 else "Ориентир   %.1f %s/100 км"%[trip.target,trip.unit]
	_text(stats,0,285,515,30,18,DIM)
	var unit_price:=Market.display(roundi(trip.unit_price()*100),trip.unit)
	_text("%s     ·     Баланс  %s"%[unit_price,UI.money(app.profile.data.credits)],430,285,470,30,18,DIM,true).name="UnitPrice"
	UI.plate(self,Rect2(0,336,900,116),Color("f0f2f7"),Color("c8cdd8"),10)
	if free_drive:
		_prices()
	elif trip.route in Energy.CIRCUITS:
		var count := int(trip.awards.get(trip.route,0))
		var next := "Максимальный тариф" if count>=7 else "До %d %%   ·   осталось %d"%[50 if count<3 else 65,(3 if count<3 else 7)-count]
		_text("Экономичный финиш   /   возврат %d %%"%trip.rebate_percent(),22,345,540,36,21,UI.PRIMARY)
		_text(next,527,345,351,36,17,DIM,true)
		_text("Финишируй в первой половине пелотона без контактов, срезок и возвратов.",22,381,850,28,18)
		_text("Лимит на гонку   %.2f %s. Возврат до 8 %% от награды за финиш."%[trip.kms*trip.target*.01,trip.unit],22,409,850,28,18,DIM)
	else:
		_text("Драг   /   402 м",22,351,850,36,21,UI.PRIMARY)
		_text("Для короткого заезда хватит минимального запаса. Бонус действует в кольцевых гонках.",22,393,861,36,18,DIM)
	buy=app._menu_button("",_pay,true)
	buy.name="ConfirmFuel"
	buy.add_theme_font_size_override("font_size",21)
	UI.place(buy,self,Rect2(0,499,900,62))
	fallback=app._menu_button("Стартовать на остатке",_proceed)
	fallback.name="StartOnReserve"
	fallback.visible=launch.is_valid() and trip.opening>Energy.EMPTY
	UI.place(fallback,self,Rect2(0,499,320,62))
	if fallback.visible:
		buy.position.x=336
		buy.size.x=564
	_text("",0,456,900,37,17,WARN).name="Guidance"
	_choose(trip.recommended if trip.left<trip.recommended else minf(trip.capacity,trip.left+extra))
	app.dialog(title,self)
	if full and not launch.is_valid():
		buy.hide()
		var close:Button=app._menu_button("Готово",app._close_dialog,true)
		close.name="StationDone"
		UI.slanted(close,true)
		UI.place(close,self,Rect2(0,499,900,62))
		close.grab_focus()
	elif not buy.disabled:buy.grab_focus()

func _prices() -> void:
	var tick:=trip.market_slot
	var best:=Market.cheapest(trip.rate,tick)
	var heading:="Цены в долине"
	if trip.delivery:
		heading="Средняя цена АЗС    "+Market.display(Market.average_cents(trip.rate,tick),trip.unit)
	_text(heading,22,341,466,31,19,UI.TEXT)
	_text("Цена зафиксирована до закрытия",463,341,415,31,17,DIM,true)
	for i in Market.SITES.size():
		var id:String=Market.SITES[i]
		var x:=22+i*293
		if i>0:UI.rule(self,Rect2(x-15,380,1,57),Color("c8cdd8"))
		var station:String=Stops.SITES[id].name.trim_prefix("АЗС · ")
		_text(station+("   ·   Вы здесь" if id==trip.station_id else ""),x,374,277,30,17,DIM)
		var price:=trip.station_price(id,tick)
		_text(price+("   ·   Лучшая цена" if id==best else ""),x,404,279,35,18,UI.PRIMARY if id==best else UI.TEXT).name="Price_"+id

func _choose(value: float) -> void:
	slider.set_value_no_signal(value)
	_preview(value)

func _preview(value: float) -> void:
	target=clampf(value,trip.opening,trip.capacity)
	if value<target: slider.set_value_no_signal(ceilf(target*100)*.01)
	plan_fill.size.x=900*target/trip.capacity
	plan_fill.visible=target>0
	for entry in options:
		UI.segment(entry[0],not entry[0].disabled and absf(entry[1]-target)<.001)
	var cost := trip.quote(target)
	var budget := int(app.profile.data.credits)
	grants = target==trip.recommended and budget<cost
	var delta := target-trip.opening
	amount.text="+%.2f %s    →    %.2f %s"%[delta,trip.unit,target,trip.unit]
	money.text="Останется  "+UI.money(maxi(0,budget-cost))
	var full := trip.capacity-trip.opening<=Energy.EMPTY
	var no_cash := budget<cost and not grants
	var action := "Зарядить" if trip.electric else "Заправить"
	var hint := "Закончится запас — машина остановится. Стенд в мастерской бесплатный."
	if grants: hint="Команда покроет "+UI.money(cost-budget)+". На эту часть расхода бонус не начисляется."
	elif no_cash:
		hint="Не хватает "+UI.money(cost-budget)+". Выбери «На дистанцию», чтобы получить помощь." if trip.quote(trip.recommended)>budget else "Уменьши объём до доступной суммы."
	elif full: hint="Новый запас понадобится после заезда."
	elif target<trip.recommended and trip.route=="blackstone-valley": hint="Для 9 км с запасом выбери «На дистанцию»."
	elif target<trip.recommended: hint="До финиша может не хватить. Выбери «На дистанцию», чтобы взять запас."
	elif not trip.electric: hint="Дополнительная масса   +%.1f кг. Чем больше запас, тем тяжелее машина."%(delta*.745)
	get_node("Guidance").text = hint
	buy.disabled=delta<=Energy.EMPTY or no_cash
	buy.text = ("Батарея заряжена" if trip.electric else "Бак полон") if full else action+(" и стартовать" if launch.is_valid() else "")+"   ·   "+UI.money(mini(cost,budget) if grants else cost)

func _valid() -> bool:
	return is_visible_in_tree() and is_instance_valid(app.popup) and app.popup.is_ancestor_of(self) and app.profile==active_profile and app.selected_car==trip.id

func _pay() -> void:
	if not _valid() or buy.disabled: return
	if in_valley and not travelling.is_valid():return
	var saved:bool=travelling.call(target,grants) if in_valley else trip.purchase(app.profile,target,grants)
	if not saved:
		app.notify("Заправка не сохранена. Проверь баланс и место на диске.")
		return
	if replenished.is_valid():
		app._close_dialog()
		replenished.call()
		return
	# In a dry restart the race view owns the modal. The menu was freed at
	# launch and has no balance or fuel button to redraw.
	if app.screen=="race":
		_proceed()
		return
	if is_instance_valid(app.wallet): app.wallet.text=UI.money(app.profile.data.credits)
	var updated := Energy.new(trip.id,app.profile.data)
	updated.recommended=trip.recommended
	if is_instance_valid(app.body):
		for item in app.body.find_children("FuelStop","Button",true,false): refresh(item,updated)
	if not launch.is_valid(): app.notify(("Запас энергии   " if trip.electric else "В баке   ")+updated.display())
	_proceed()

func _proceed() -> void:
	if not _valid(): return
	app._close_dialog()
	if launch.is_valid(): launch.call()
