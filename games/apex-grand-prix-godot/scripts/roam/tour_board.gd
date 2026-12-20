extends Control
const Book=preload("res://scripts/roam/trials.gd")
const Log=preload("res://scripts/roam/tour_log.gd")
const Page=preload("res://scripts/roam/planner.gd")
const UI=preload("res://scripts/presentation/ui.gd")
const ACC=UI.ACCENT
const FG=Page.TEXT
const DIM=Page.SOFT
var app
var view
var nav
var trip
var t
var data:Dictionary
var book
var key:=""
var alt:=false
var cup:=""
var page:=0
var tab:=0
var confirm:=false
var list:=[]
var panel
var result:Dictionary={}
var origin:Vector2
var invitation:=false
var seed:=0

func open(host,guide,drive=null,choice:="",invite:=false):
	app=host
	nav=guide
	view=drive
	invitation=invite
	name="ValleyEvents"
	if view:
		trip=view.sim.journey
		t=trip.tour
		data=t.data
		book=t.book
		origin=t.pos(view.sim.player)
		result=t.result
		if not result.is_empty():choice=result.id
		if t.id!="":choice=t.id
		if choice!="" and choice==t.last:
			alt=t.alt
			if t.series!="" and Log.series_stage(t.series,data)==choice:cup=t.series
		if invitation and choice==t.route:
			alt=t.route_alt
			cup=t.route_cup
		elif choice=="" and t.route!="":
			choice=t.route
			alt=t.route_alt
			cup=t.route_cup
	else:
		data=Page.Ledger.read(app.profile.data).tour
		if not nav.event_book:nav.event_book=Book.new(nav.atlas)
		book=nav.event_book
		origin=nav.start_point()
	seed=(int(data.attempts)/3+nav.trip_number)%Book.EVENTS.size()
	list=Book.EVENTS.keys()
	key=choice if choice!="" else data.favorite if data.favorite!="" else nearby()
	page=list.find(key)/6
	UI.place(self,view.pause_panel if view else app.canvas,Rect2(0,0,1920,1080))
	mouse_filter=Control.MOUSE_FILTER_STOP
	draw_page()

func nearby()->String:
	var nearest:=""
	var distance:=INF
	for k in book.starts:
		var d:=origin.distance_to(book.starts[k])
		if d<distance and Log.open(data,k):distance=d;nearest=k
	return nearest

func text(s:String,x,y,w,h,pt:=20,c:=FG,weight:=560):
	var line:=Page.label(panel,s,Rect2(x,y,w,h),pt,c,weight)
	line.clip_text=true
	return line

func btn(code,label,fn,x,y,w,h,active:=false,pt:=20):
	return Page.button(panel,app,code,label,fn,Rect2(x,y,w,h),active,pt)

func draw_page():
	if is_instance_valid(panel):
		remove_child(panel)
		panel.queue_free()
	panel=UI.plate(self,Rect2(0,0,1920,1080),Color("0a1019fc"),Color.TRANSPARENT,0)
	text("СВОБОДНАЯ ЕЗДА     /     BLACKSTONE VALLEY",72,44,890,30,18,ACC,730)
	text("События долины",68,78,930,78,58,FG,780)
	btn("Back","Продолжить поездку" if view else "Назад",close,1550,62,298,66)
	for i in 3:btn("List"+str(i),["Все события","Для тебя","Серии"][i],section.bind(i),72+235*i,185,223,56,tab==i)
	var start:=page*6
	for i in range(start,mini(start+6,list.size())):
		var item:String=list[i]
		var y:=260+(i-start)*104
		var e:Array=Book.EVENTS[item]
		var b=btn("Event_"+item,"",select.bind(item),72,y,696,93)
		var selected:bool=item==key and (tab!=2 or cup==Book.SERIES.keys()[i])
		var line:String=e[1] if Log.open(data,item) else "Неизвестный маршрут"
		var sub:String=Book.AREAS[e[0]]+"   /   "+e[3]
		if tab==1:sub=["Рядом","Ещё один шанс","Попробуй новое"][i]+"   ·   "+sub
		if tab==2:
			var group=Book.SERIES.keys()[i]
			line=Book.SERIES[group][0]
			sub="Этап %d/3   ·   %s    ·   %d очков"%[data.series.get(group,{}).get("stage",0)+1,e[1],data.series.get(group,{}).get("score",0)]
		if selected:UI.rule(b,Rect2(0,9,4,75),ACC)
		Page.label(b,line,Rect2(25,11,626,38),25,ACC if selected else FG,690)
		Page.label(b,sub,Rect2(26,51,635,30),18,DIM)
		if data.favorite==item:Page.label(b,"★",Rect2(631,18,40,44),24,ACC)
	if list.size()>6:
		btn("Prev","‹",flip.bind(-1),72,893,71,51)
		text("%d    /    %d"%[page+1,ceili(list.size()/6.)],169,893,100,51)
		btn("Next","›",flip.bind(1),271,893,71,51)
	btn("Nearest","Ближайшее",select.bind(nearby()),533,893,235,51)
	btn("Quiet","Приглашения   ·   "+("выкл" if data.quiet else "вкл"),toggle.bind("quiet"),72,970,328,58)
	btn("Drivers","Экипажи   ·   "+("выкл" if data.solo else "вкл"),toggle.bind("solo"),416,970,352,58)
	UI.rule(panel,Rect2(810,188,1,840),Color("304050"))
	if key=="":return
	card()

func card():
	var e:Array=Book.EVENTS[key]
	var area:String=Book.AREAS[e[0]]
	var person:Array=Book.PEOPLE[e[5]]
	var person_data:Dictionary=data.people.get(str(e[5]),{})
	var known:=Log.open(data,key)
	var car:Dictionary=app.car()
	var tank=trip.energy if trip else Page.tank_for(app)
	var locked:=Log.admit(key,alt,data,car,tank)
	var active:bool=t!=null and t.id!=""
	if trip and trip.jobs.id!="":locked="Сначала заверши текущее задание"
	if active:locked="Идёт заезд «"+Book.EVENTS[t.id][1]+"»"
	text(area.to_upper()+"    /    "+("МАСТЕРСТВО" if alt else "ОСНОВНОЙ"),862,184,640,52,19,ACC,730)
	btn("Favorite","Открепить" if data.favorite==key else "Закрепить",toggle.bind("favorite"),1632,185,216,51)
	if not known:
		text("Неизвестный маршрут",860,270,960,78,46,FG,760)
		Page.paragraph(panel,Book.HIDDEN[key],Rect2(866,390,780,150),28,FG)
		return
	text(e[1],858,256,1000,71,48,FG,780)
	var goal:String=e[2]
	if alt:
		goal=goal.replace("на восток","на запад").replace("100 км/ч","120 км/ч")
		if key=="tandem":goal="Веди Льва в парном заносе, сделай перекладку и выровняйся на выходе."
		if key=="shore":goal="Обойди озеро с запада через лес и держись настила на северной насыпи."
	Page.paragraph(panel,goal,Rect2(864,335,979,85),25,FG)
	var cash:=Log.quote(key,alt,data)
	var bonus:=Log.medal(key,alt,data)
	var code=Log.code(key,alt)+"/"+car.id
	var pb:float=float(data.best.get(code,0))*.001
	var stats:=[["ПОКРЫТИЕ",e[3]],["ОРИЕНТИР","~ %d с   ·   "%e[6]+("Сложно" if alt else "Средне" if e[6]>=65 else "Легко")],["ФИНИШ",e[4]],["НАГРАДА","%d CR   /   %d XP"%[cash.x+bonus,cash.y+roundi(bonus*.31)]],["РЕКОРД  ·  "+car.name,("%.2f м" if key in ["survey","brake"] else "%.2f с")%pb if pb>0. else "Нет результата"],["ЭКИПАЖ",person[0]+"   ·   "+app.car(person[1]).name]]
	for i in stats.size():
		var x:=864+i%3*332
		var y:=438+i/3*95
		text(stats[i][0],x,y,320,29,16,DIM,680)
		text(stats[i][1],x,y+28,325,42,22,FG,630)
	UI.rule(panel,Rect2(864,634,980,1),Page.LINE)
	text("%s     ·     Победы %d    /    Поражения %d    /    Отрыв %.1f с"%[person[2],person_data.get("wins",0),person_data.get("loss",0),person_data.get("lead",0)*.001],864,647,975,45,20,DIM)
	var unlocked:bool=data.wins.has(Log.code(key,false))
	btn("Variant","Основной" if alt else "Мастерство",variant,864,712,205,58).disabled=not unlocked
	Page.paragraph(panel,("После победы   ·   " if not unlocked else "")+e[7],Rect2(1096,704,750,78),21,Page.AMBER)
	text("%s     ·     %s     ·     %s"%[car.name,tank.display(),locked if locked!="" else "Переезд к старту без ремонта и дозаправки"],864,804,976,49,21,Page.AMBER if locked!="" else DIM)
	if active:
		btn("Abandon","Отменить заезд",abandon,864,935,454,76)
		return
	if result.get("id","")==key:
		text(("Победа" if result.won else "Реванш")+"   ·   %.2f с   ·   "%result.time+result.detail+("   ·   +%d CR   +%d XP"%[result.cash.x,result.cash.y] if result.won else ""),864,855,990,45,21,ACC if result.won else Page.AMBER,690)
		if result.series!="":
			btn("NextStage",result.series+"   →",next_stage,864,935,432,76)
		else:btn("Rematch","Реванш",rematch,864,935,432,76)
	elif t and t.route==key and t.route_alt==alt and t.route_cup==cup:
		btn("Unroute","Убрать маршрут",unroute,864,935,432,76)
	else:btn("Route","Построить маршрут",navigate,864,935,432,76).disabled=locked!="" and not locked.begins_with("Пополни")
	var go=btn("Go","Подтвердить старт" if confirm else "Повторить" if result.get("id","")==key else "К старту   →",start,1318,935,530,76,true,24)
	go.disabled=locked!=""
	if not go.disabled:go.grab_focus()

func next_stage():
	var group:String=t.series
	section(2)
	if Book.SERIES.has(group):select(Log.series_stage(group,data))

func section(i):
	tab=i
	page=0
	list=Book.EVENTS.keys()
	if tab==1:
		var pool=list.slice(seed)+list.slice(0,seed)
		list=[nearby()]
		for k in [data.lost,data.last]+pool:
			if k!="" and k not in list and Log.open(data,k):list.append(k);break
		for k in pool:
			if k not in list and Log.open(data,k) and not data.wins.has(Log.code(k,true)):list.append(k);break
		if list.size()<3:
			for k in pool:
				if k not in list and Log.open(data,k):list.append(k);break
	elif tab==2:
		list=[]
		for group in Book.SERIES:list.append(Log.series_stage(group,data))
	if list.size():select(list[0])

func flip(d):
	page=posmod(page+d,ceili(list.size()/6.))
	select(list[page*6])

func select(k):
	if not list.has(k):tab=0;list=Book.EVENTS.keys()
	page=list.find(k)/6
	key=k
	alt=false
	cup=Book.SERIES.keys()[list.find(k)] if tab==2 else ""
	confirm=false
	draw_page()

func variant():
	alt=not alt
	confirm=false
	draw_page()

func toggle(k):
	var value=("" if key==data.favorite else key) if k=="favorite" else not data[k]
	if trip:
		data[k]=value
		trip._dirty=true
		trip.settle(view.sim.player)
	else:
		var committed:bool=app.profile.transact(func():
			var state=Page.Ledger.read(app.profile.data)
			state.tour[k]=value
			if not app.profile.data.has("native"):app.profile.data.native={}
			app.profile.data.native.valley=state
			return true)
		if committed:data[k]=value
	draw_page()

func abandon():
	t.clear()
	trip.drift.reset()
	close()

func rematch():
	alt=data.wins.has(Log.code(key,false)) and not alt
	cup=""
	confirm=true
	draw_page()

func start():
	if not confirm:confirm=true;draw_page();return
	if view:
		if t.enter(view.sim,key,alt,cup):view._resume()
		else:draw_page()
	else:
		nav.job=""
		nav.ticket={"route":false,"id":key,"alt":alt,"cup":cup}
		queue_free()
		app.enter_valley()

func navigate():
	if view:
		t.guide_to(key,alt,cup)
		view._resume()
	else:
		nav.job=""
		nav.ticket={"route":true,"id":key,"alt":alt,"cup":cup}
		queue_free()
		app.enter_valley()

func unroute():
	t.dismiss(key)
	close()

func close():
	if view:
		if invitation:t.dismiss(key)
		t.result={}
		view._resume()
	else:queue_free()
