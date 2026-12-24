extends Control
const Stops=preload("res://scripts/roam/roadside.gd")
const Page=preload("res://scripts/roam/planner.gd")
const UI=preload("res://scripts/presentation/ui.gd")
var session
var owner_profile
var vehicle
var site:String
var is_wash:bool
var invoice:int
var parts:Array=[]
var chosen:Array=[]
var rows:Dictionary={}
var confirm:Button
var advice:Label
var remainder:Label

func open(view,id:String):
	session=view
	var app=view.app
	vehicle=view.sim.player
	owner_profile=app.profile
	site=id
	is_wash=Stops.SITES[id].kind==Stops.WASH
	name="RoadsideOrder"
	custom_minimum_size=Vector2(840,358 if is_wash else 597)
	Page.label(self,vehicle.spec.name,Rect2(0,0,500,49),30,UI.TEXT,740)
	Page.label(self,UI.money(owner_profile.data.credits),Rect2(510,0,330,49),24,UI.PRIMARY,680,true)
	UI.rule(self,Rect2(0,60,840,1),Page.LINE)
	if is_wash:_wash()
	else:_service()
	var y:=int(custom_minimum_size.y)-148
	UI.rule(self,Rect2(0,y-5,840,1),Page.LINE)
	advice=Page.label(self,"",Rect2(0,y+6,840,44),20,UI.SECONDARY,550)
	remainder=Page.label(self,"",Rect2(0,y+69,345,67),20,UI.TEXT,650)
	confirm=Page.button(self,app,"PayOrder","",_pay,Rect2(350,y+69,490,67),true,23)
	_refresh()
	app.dialog(Stops.SITES[id].name,self)
	if not confirm.disabled:confirm.grab_focus()
	elif not rows.is_empty():rows.values()[0].grab_focus()

func _wash():
	invoice=Stops.wash_price(vehicle.film)
	var dirty:=roundi(Stops.contamination(vehicle.film)*100.)
	var title:="Загрязнение   %d %%"%maxi(1,dirty) if invoice else "Машина уже чистая"
	Page.label(self,title,Rect2(0,69,840,48),24,UI.TEXT,660)
	UI.plate(self,Rect2(0,126,840,9),UI.LINE,Color.TRANSPARENT,4)
	if invoice:UI.plate(self,Rect2(0,126,maxf(9.,dirty*8.4),9),UI.PRIMARY,Color.TRANSPARENT,4)
	Page.label(self,"Кузов, стёкла, арки и колёса    ·    От %d до %d CR по загрязнению"%[Stops.WASH_MIN,Stops.WASH_MAX],Rect2(0,147,840,46),20,UI.SECONDARY)

func _service():
	var wear=vehicle.service
	parts=wear.items.keys().filter(func(k):return wear.loss[k]>=.01)
	parts.sort_custom(func(a,b):return wear.loss[a]>wear.loss[b])
	if parts.is_empty():
		Page.label(self,"Замена не требуется",Rect2(0,170,840,58),32,UI.TEXT,725)
		Page.label(self,"Износ каждой установленной детали меньше 1 %.",Rect2(0,234,838,50),21,UI.SECONDARY)
		return
	Page.label(self,"Деталь",Rect2(22,72,355,43),18,UI.SECONDARY)
	Page.label(self,"Износ",Rect2(414,72,116,43),18,UI.SECONDARY,520,true)
	Page.label(self,"Замена",Rect2(551,72,154,43),18,UI.SECONDARY,520,true)
	var scroll:=ScrollContainer.new()
	scroll.follow_focus=true
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(scroll,self,Rect2(0,119,840,258))
	var stack:=VBoxContainer.new()
	stack.add_theme_constant_override("separation",6)
	scroll.add_child(stack)
	for key in parts:
		var b:Button=session.app._menu_button("",_toggle.bind(key))
		b.name="Part_"+key
		b.custom_minimum_size=Vector2(810,58)
		stack.add_child(b)
		var percentage:=floori(wear.loss[key]*100.)
		b.accessibility_name="%s, износ %d %%, %d CR"%[wear.items[key][0],percentage,wear.price(key)]
		b.tooltip_text=wear.items[key][4]
		var desc:=Page.label(b,wear.items[key][0],Rect2(21,0,393,58),20,UI.TEXT,610)
		desc.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		Page.label(b,"%d %%"%percentage,Rect2(414,0,116,58),20,Page.AMBER if percentage>=70 else UI.SECONDARY,655,true)
		Page.label(b,UI.money(wear.price(key)),Rect2(551,0,154,58),20,UI.TEXT,630,true)
		var indicator:=Page.label(b,"+",Rect2(730,0,58,58),26,UI.PRIMARY,740)
		indicator.name="Selection"
		indicator.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		rows[key]=b
	Page.button(self,session.app,"WornParts","Износ от 70 %",_pick.bind(wear.due()),Rect2(0,385,264,49),false,19).disabled=wear.due().is_empty()
	Page.button(self,session.app,"EveryPart","Выбрать всё",_pick.bind(parts),Rect2(282,385,265,49),false,19)
	Page.button(self,session.app,"ClearParts","Снять выбор",_pick.bind([]),Rect2(565,385,275,49),false,19)

func _pick(keys:Array):
	chosen=keys.duplicate()
	_refresh()

func _toggle(key:String):
	if key in chosen:chosen.erase(key)
	else:chosen.append(key)
	_refresh()
	rows[key].grab_focus()

func _refresh():
	if not is_wash:
		invoice=0
		for k in rows:
			var selected:bool=k in chosen
			if selected:invoice+=vehicle.service.price(k)
			rows[k].get_node("Selection").text="✓" if selected else "+"
			rows[k].add_theme_stylebox_override("normal",UI.box(Color("d6e5ff") if selected else UI.TILE,UI.PRIMARY if selected else UI.LINE,8))
	var cash:int=owner_profile.data.credits
	confirm.disabled=invoice==0 or invoice>cash
	var text:="Помыть машину" if is_wash else "Заменить детали"
	confirm.text=text+"   ·   "+UI.money(invoice) if invoice else "Готово"
	remainder.text="Останется  "+UI.money(maxi(0,cash-invoice))
	advice.text="Мойка очистит машину целиком. Износ деталей сохранится." if is_wash else "Выбрано деталей   ·   %d"%chosen.size()
	if invoice>cash:
		remainder.text="Не хватает  "+UI.money(invoice-cash)
		advice.text="Недостаточно средств." if is_wash else "Сними часть деталей с заказа."
	elif not invoice:
		if not is_wash and parts.size()>0:
			confirm.text="Выбери детали"
			advice.text="Цена указана с установкой. Сильнее всего изношены детали вверху."
		else:
			advice.text="Оплата не требуется."
			confirm.disabled=false

func _pay():
	if not is_instance_valid(session) or not is_visible_in_tree() or confirm.disabled:return
	var app=session.app
	var sim=session.sim
	if not is_instance_valid(app.popup) or not app.popup.is_ancestor_of(self):return
	if app.profile!=owner_profile or sim.player!=vehicle or sim.journey.stop_key(vehicle)!=site or sim.state!="paused":return
	if invoice==0:
		app._close_dialog()
		return
	var paid:bool=sim.journey.wash(vehicle,invoice) if is_wash else sim.journey.repair(vehicle,chosen,invoice)
	if not paid:
		advice.text="Не удалось оформить заказ. Проверь баланс и сохранение."
		return
	confirm.disabled=true
	if is_wash:session.grime.apply(vehicle.film)
	var msg:=("Машина чистая" if is_wash else "Заменено деталей   ·   %d"%chosen.size())+"    −"+UI.money(invoice)
	app._close_dialog()
	session.pause_front()
	var saved=session.pause_panel.get_node_or_null("Saved")
	if saved:saved.text=msg
