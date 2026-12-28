extends Control
const Post=preload("res://scripts/roam/tyre_post.gd")
const Page=preload("res://scripts/roam/planner.gd")
const UI=preload("res://scripts/presentation/ui.gd")
const CORNERS:=["Переднее левое","Переднее правое","Заднее левое","Заднее правое"]
const NAMES:=["Передняя ось","Задняя ось","Тормоза вперёд","Усилие тормозов","Контроль тяги"]
var session
var owner_profile
var vehicle
var batch:Dictionary
var before:Dictionary
var expected:Dictionary
var variables:Dictionary
var draft:Dictionary={}
var outputs:Dictionary={}
var advice:Label
var record:Button
var apply:Button

static func diff(value:float,old:float)->String:
	var n:=roundi(value*10.)-roundi(old*10.)
	return "%+.1f"%(n*.1) if n!=0 else "±0.0"

func readings(prior:Dictionary):
	Page.label(self,"Замер на месте",Rect2(0,0,380,46),27,UI.TEXT,730)
	if not prior.is_empty():Page.label(self,"Δ к прошлому",Rect2(338,3,226,40),19,UI.PRIMARY,660,true)
	for j in 4:
		var x:float=[0.,195.,318.,445.][j]
		var w:float=[195.,111.,109.,119.][j]
		Page.label(self,["Колесо","Факт, psi","Шина, °C","Износ, %"][j],Rect2(x,49,w,39),18,UI.SECONDARY,595,j>0)
	for i in 4:
		var pos:=95.+i*73.
		var v:Array=batch.wheels[i]
		var title:=Page.label(self,CORNERS[i],Rect2(0,pos,219,36),20,UI.TEXT,620)
		title.tooltip_text="Температура поверхности протектора"
		var now:=[float(v[0]),float(v[1]),float(v[2])*100.]
		UI.rule(self,Rect2(0,pos-5.,564,1),Page.LINE)
		for j in 3:
			var x:float=[202.,323.,460.][j]
			Page.label(self,"%.1f"%now[j],Rect2(x,pos,104,35),23,UI.TEXT,665,true)
			if not prior.is_empty():
				var prev:float=prior.wheels[i][j]*(100. if j==2 else 1.)
				Page.label(self,diff(now[j],prev),Rect2(x,pos+32.,104,29),18,UI.PRIMARY,585,true)
		var k:="%.1f psi"%batch.targets[i/2]
		Page.label(self,"Задано   "+k,Rect2(0,pos+33.,186,26),17,UI.SECONDARY,545)
	var text:="Сохрани замер и вернись после круга для сравнения."
	if not prior.is_empty():text="Прошлые настройки   %.1f / %.1f psi   ·   Перед / зад"%prior.targets
	Page.label(self,text,Rect2(0,397,573,38),18,UI.SECONDARY,555)

func controls():
	Page.label(self,"Настройки машины",Rect2(622,0,447,46),27,UI.TEXT,730)
	if variables.is_empty():
		Page.label(self,"У этой машины фиксированные\nнастройки.",Rect2(622,93,444,78),21,UI.SECONDARY)
		return
	var index:=0
	var right:=1035.
	for key in Post.FIELDS:
		if not variables.has(key):continue
		draft[key]=expected.values[key]
		var y:=62.+index*66.
		var label:=Page.label(self,NAMES[Post.FIELDS.find(key)],Rect2(621,y,194,49),19,UI.TEXT,610)
		label.tooltip_text=variables[key].help
		var less:=Page.button(self,session.app,"Less_"+key,"−",adjust.bind(key,-1),Rect2(right-222.,y,52,49),false,23)
		var more:=Page.button(self,session.app,"More_"+key,"+",adjust.bind(key,1),Rect2(right-52.,y,52,49),false,23)
		var value:=Page.label(self,"",Rect2(right-170.,y,118,49),19,UI.TEXT,670)
		value.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		outputs[key]=[value,less,more]
		index+=1
	Page.label(self,"Задано при %.0f °C. Нагрев повышает давление."%vehicle.GRID_TYRE_C,Rect2(622,393,452,46),17,UI.SECONDARY,525)

func open(view):
	session=view
	var app=view.app
	var d=view.sim
	owner_profile=app.profile
	vehicle=d.player
	name="TyreCard"
	batch=Post.take(vehicle)
	before=d.bays.previous(vehicle,"tyres")
	variables=Post.schema(d)
	if not variables.is_empty():expected=d.journey.career.active_setup(vehicle.spec.id)
	custom_minimum_size=Vector2(1038,583)
	UI.rule(self,Rect2(590,8,1,421),Page.LINE)
	readings(before)
	controls()
	UI.rule(self,Rect2(0,446,1037,1),Page.LINE)
	advice=Page.label(self,"",Rect2(0,456,1037,46),20,UI.SECONDARY,590)
	record=Page.button(self,app,"Remember","Запомнить замер",remember,Rect2(0,512,297,62),false,21)
	apply=Page.button(self,app,"ApplyPit","Применить",save_setup,Rect2(322,512,299,62),false,21)
	apply.visible=not variables.is_empty()
	Page.button(self,app,"BackToDrive","Вернуться за руль",drive,Rect2(682,512,355,62),true,22)
	refresh()
	app.dialog("Пост 04    /    "+str(vehicle.spec.name),self)
	record.grab_focus()

func adjust(key:String,delta:int):
	var field:Dictionary=variables[key]
	draft[key]=clampf(snappedf(draft[key]+field.step*delta,.0001),field.min,field.max)
	refresh()

func refresh():
	var changed:=false
	for k in outputs:
		var v:float=draft[k]
		var ui:Array=outputs[k]
		ui[0].text="%.1f psi"%v if k.begins_with("pressure") else ("%.1f %%"%v if k!="tc" else "%.0f %%"%(v*100))
		ui[1].disabled=v<=variables[k].min+.000001
		ui[2].disabled=v>=variables[k].max-.000001
		var edited:=not is_equal_approx(v,expected.values[k])
		if edited:changed=true
		ui[0].add_theme_color_override("font_color",UI.PRIMARY if edited else UI.TEXT)
	apply.disabled=not changed
	advice.text="Изменения попадут в активную настройку этой машины." if changed else "Замер относится к моменту остановки. Износ шин сохраняется."

func ready_for_edit()->bool:
	if not is_visible_in_tree() or not is_instance_valid(session):return false
	var app=session.app
	var sim=session.sim
	if not is_instance_valid(app.popup) or not app.popup.is_ancestor_of(self):return false
	if owner_profile!=app.profile or vehicle!=sim.player or sim.state!="paused" or not sim.bays.parked(sim):
		advice.text="Проверь, что машина стоит в свободном боксе."
		return false
	return true

func remember():
	if record.disabled or not ready_for_edit():return
	var d=session.sim
	d.bays.remember(d,"tyres",batch)
	if not d.save_drive():
		advice.text="Замер не сохранён. Повтори сохранение из паузы."
		return
	record.disabled=true
	record.text="Замер сохранён"
	advice.text="После следующего круга сравни давление, нагрев и износ с этим замером."

func save_setup():
	if apply.disabled or not ready_for_edit():return
	if not Post.save(session.sim,draft,expected):
		advice.text="Изменения не применены. Проверь сохранение и текущую машину."
		return
	expected=session.sim.journey.career.active_setup(vehicle.spec.id)
	refresh()
	advice.text="Настройки применены. Слева — замер до регулировки."

func drive():
	if not is_instance_valid(session) or not is_visible_in_tree():return
	session.app._close_dialog()
	session._resume()
