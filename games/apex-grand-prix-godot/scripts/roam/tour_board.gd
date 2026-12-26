extends Control
const Book=preload("res://scripts/roam/trials.gd")
const Rival=preload("res://scripts/roam/valley_rival.gd")
const Log=preload("res://scripts/roam/tour_log.gd")
const Page=preload("res://scripts/roam/planner.gd")
const UI=preload("res://scripts/presentation/ui.gd")
const ACC=UI.PRIMARY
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
var party
var version:=-1
var refresh_at:=0.

func open(host,guide,drive=null,choice:="",invite:=false):
	app=host
	nav=guide
	view=drive
	invitation=invite
	name="ValleyEvents"
	if view:
		trip=view.sim.journey
		t=trip.tour
		if view.crew and t.online:party=view.crew.events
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
	list=available_events()
	seed=(int(data.attempts)/3+nav.trip_number)%list.size()
	key=choice if choice!="" else data.favorite if data.favorite!="" else nearby()
	if key not in list:key=nearby()
	page=list.find(key)/6
	UI.place(self,view.pause_panel if view else app.canvas,Rect2(0,0,1920,1080))
	mouse_filter=Control.MOUSE_FILTER_STOP
	draw_page()

func available_events()->Array:
	return Book.EVENTS.keys()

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
	panel=UI.plate(self,Rect2(0,0,1920,1080),UI.PANEL,Color.TRANSPARENT,0)
	if party:
		version=party.race.changed+party.revision
		var race=party.race
		if not race.state.is_empty() and (party.mine() or party.dismissed!=race.token()):
			room_page(race)
			return
	text("СВОБОДНАЯ ЕЗДА     /     BLACKSTONE VALLEY",72,44,890,30,18,ACC,730)
	text("События долины",68,78,930,78,58,FG,780)
	btn("Back","Продолжить поездку" if view else "Назад",close,1550,62,298,66)
	var tab_width:=176
	for i in 4:
		var category=btn("List"+str(i),["Все события","Для тебя","Серии","Выезды"][i],section.bind(i),72+tab_width*i,185,tab_width-9,56,false,19)
		UI.tab(category,tab==i)
	var start:=page*6
	for i in range(start,mini(start+6,list.size())):
		var item:String=list[i]
		var y:=260+(i-start)*104
		var e:Array=Book.EVENTS[item]
		var b=btn("Event_"+item,"",select.bind(item),72,y,696,93)
		var selected:bool=item==key and (tab!=2 or cup==Book.SERIES.keys()[i])
		var line:String=e[1] if Log.open(data,item) else "Неизвестный маршрут"
		var sub:String=Book.AREAS[e[0]]+"   /   "+e[3]
		if item=="grand":sub+="   /   19,5 км"
		if tab==1:sub=["Рядом","Ещё один шанс","Попробуй новое"][i]+"   ·   "+sub
		if tab==2:
			var group=Book.SERIES.keys()[i]
			line=Book.SERIES[group][0]
			sub="Этап %d/3   ·   %s    ·   %d очков"%[data.series.get(group,{}).get("stage",0)+1,e[1],data.series.get(group,{}).get("score",0)]
		b.accessibility_name=line+"   "+sub
		UI.row_action(b,"",selected,93)
		if selected:UI.rule(b,Rect2(0,9,4,75),ACC)
		else:UI.rule(b,Rect2(25,92,646,1),Page.LINE)
		Page.label(b,line,Rect2(25,11,626,38),25,ACC if selected else FG,690)
		Page.label(b,sub,Rect2(26,51,635,30),18,DIM)
		if data.favorite==item:Page.label(b,"★",Rect2(631,18,40,44),24,ACC)
	if list.size()>6:
		var pages:=ceili(list.size()/6.)
		var step:=minf(72.,316.0/pages)
		btn("Prev","‹",flip.bind(-1),72,893,54,51).accessibility_name="Предыдущая страница"
		for i in pages:
			var number=btn("Page%d"%i,str(i+1),flip.bind(i-page),131+i*step,893,step-4,51)
			number.accessibility_name="Страница %d из %d"%[i+1,pages]
			UI.tab(number,i==page)
		btn("Next","›",flip.bind(1),131+step*pages,893,54,51).accessibility_name="Следующая страница"
	btn("Nearest","Ближайшее",select.bind(nearby()),533,893,235,51)
	btn("Quiet","Приглашения   ·   "+("выкл" if data.quiet else "вкл"),toggle.bind("quiet"),72,970,328,58)
	if party:
		var room=btn("Round","Заезд комнаты" if not party.race.state.is_empty() else "В комнате   ·   %d / 4"%party.net.pilots.size(),show_room,416,970,352,58)
		room.disabled=party.race.state.is_empty()
	else:btn("Drivers","Экипажи   ·   "+("выкл" if data.solo else "вкл"),toggle.bind("solo"),416,970,352,58)
	UI.rule(panel,Rect2(810,188,1,840),UI.LINE)
	if key=="":return
	card()

func duel_distance()->String:
	var plan:Dictionary=book.course(key,alt)
	var line:PackedVector2Array=plan.line
	var end:Vector2=plan.gates.back().at
	var length:=0.
	var nearest:=INF
	var metres:=0.
	for i in range(1,line.size()):
		var point:=Geometry2D.get_closest_point_to_segment(end,line[i-1],line[i])
		var gap:=point.distance_squared_to(end)
		if gap<=nearest:
			nearest=gap
			metres=length+line[i-1].distance_to(point)
		length+=line[i-1].distance_to(line[i])
	return ("%.2f км"%(metres*.001)).replace(".",",") if metres>=1000. else "%d м"%roundi(metres)

func card():
	var e:Array=Book.EVENTS[key]
	var area:String=Book.AREAS[e[0]]
	var person:Array=Book.PEOPLE[e[5]]
	var person_data:Dictionary=data.people.get(str(e[5]),{})
	var known:=Log.open(data,key)
	var car:Dictionary=view.sim.player.spec if trip else app.car()
	var tank=trip.energy if trip else Page.tank_for(app)
	var locked:=Log.admit(key,alt,data,car,tank)
	var active:bool=t!=null and t.id!=""
	if trip and trip.jobs.id!="":locked="Сначала заверши текущее задание"
	if active:locked="Идёт заезд «"+Book.EVENTS[t.id][1]+"»"
	text(area.to_upper()+"    /    "+("МАСТЕРСТВО" if alt else "ОСНОВНОЙ"),862,184,444 if key in Rival.DUELS else 640,52,19,ACC,730)
	btn("Favorite","Открепить" if data.favorite==key else "Закрепить",toggle.bind("favorite"),1632,185,216,51)
	if not known:
		text("Неизвестный маршрут",860,270,960,78,46,FG,760)
		Page.paragraph(panel,Book.HIDDEN[key],Rect2(866,390,780,150),28,FG)
		return
	text(e[1],858,256,1000,71,48,FG,780)
	var goal:String=e[2]
	if alt:
		goal=goal.replace("на восток","на запад").replace("100 км/ч","120 км/ч")
		if key in Book.FIELD:goal=e[7]
		if key=="grand":goal="Обратный круг через карьер, южную развязку и лес. Спустись с перевала и финишируй в промзоне."
		if key=="tandem":goal="Веди Льва в парном заносе, сделай перекладку и выровняйся на выходе."
		if key=="shore":goal="Обойди озеро с запада через лес и держись настила на северной насыпи."
	Page.paragraph(panel,goal,Rect2(864,335,979,85),25,FG)
	var cash:=Log.quote(key,alt,data)
	var bonus:=Log.medal(key,alt,data)
	var code=Log.code(key,alt)+"/"+car.id
	var division:=Log.bracket(app.career,car)
	var pb:float=float(data.best.get(code+"/"+division,0))*.001
	var class_best:float=float(data.best.get(Log.code(key,alt)+"/class/"+division,0))*.001
	var history:float=float(data.best.get(code,0))*.001
	var stats:=[["ПОКРЫТИЕ",e[3]],["ОРИЕНТИР","~ %d с   ·   "%e[6]+("Сложно" if alt else "Средне" if e[6]>=65 else "Легко")],["ФИНИШ",e[4]],["НАГРАДА","%d CR   /   %d XP"%[cash.x+bonus,cash.y+roundi(bonus*.31)]],["РЕКОРД  ·  "+car.name+"  /  "+division,("%.2f м" if key in ["survey","brake"] else "%.2f с")%pb if pb>0. else "Нет результата"],["ЭКИПАЖ",person[0]+"   ·   "+app.car(person[1]).name]]
	if key=="grand":
		stats[1]=["ДИСТАНЦИЯ","19,5 км   ·   1 круг"]
		if pb>0.:stats[4][1]=Log.lap_time(roundi(pb*1000.))
	if pb==0. and history>0.:
		stats[4]=["АРХИВ  ·  "+car.name,Log.lap_time(roundi(history*1000.)) if key=="grand" else ("%.2f м" if key in ["survey","brake"] else "%.2f с")%history]
	if class_best>0.:
		var value:=Log.lap_time(roundi(class_best*1000.)) if key=="grand" else ("%.2f м" if key in ["survey","brake"] else "%.2f с")%class_best
		text("Класс "+division+"   ·   "+value,1441,265,405,48,20,DIM,650)
	if key in Book.FIELD:stats[5]=["ФОРМАТ","Одиночный выезд"]
	if key in Rival.DUELS:
		if key!="grand":stats[1]=["ДИСТАНЦИЯ",duel_distance()]
		var level:=Rival.level(app.settings.get("difficulty","normal"))
		var spec:Dictionary=car if trip else Page.Journey.prepare(app.career,car.id)
		var opponent:Dictionary=app.car(person[1])
		if active and key==t.id and t.peer:opponent=t.peer.spec
		elif not spec.is_empty():opponent=Rival.grid(app.career.catalog,spec,key,opponent,t.pools if t else {})
		var caption:="СОПЕРНИЦА" if e[5] in [0,3] else "СОПЕРНИК"
		if party and key not in Book.FIELD:caption="ЛИЧНЫЙ ЗАЕЗД" if not active or not t.online else "В КОМНАТЕ"
		stats[5]=[caption,person[0]+"  ·  "+opponent.name]
		if active and t.online and key=="grand":stats[5]=["СОПЕРНИКИ","Пилоты комнаты"]
		if not active:
			btn("RivalLevel","Уровень  ·  "+Rival.LABELS[level]+"  ›",cycle_level,1312,185,304,51,false,19)
		elif not t.online:stats[5][0]+="  ·  "+Rival.LABELS[level].to_upper()
	for i in stats.size():
		var x:=864+i%3*332
		var y:=438+i/3*95
		text(stats[i][0],x,y,320,29,16,DIM,680)
		text(stats[i][1],x,y+28,325,42,22,FG,630)
	UI.rule(panel,Rect2(864,634,980,1),Page.LINE)
	if key=="grand":
		var hint:="Один — обгони Миру. В соперничестве — лучшее время. За контакт +4 с." if party else "Опереди Миру по времени с учётом штрафов. За контакт +4 с."
		text(hint,864,647,975,45,20,DIM)
	elif key in Book.FIELD:
		text("Чистая езда   ·   За контакт +4 с. Бонус за первое прохождение включён." if bonus else "Повтор   ·   За контакт +4 с. Можно улучшить результат.",864,647,975,45,20,DIM)
	else:text("%s     ·     Победы %d    /    Поражения %d    /    Отрыв %.1f с"%[person[2],person_data.get("wins",0),person_data.get("loss",0),person_data.get("lead",0)*.001],864,647,975,45,20,DIM)
	var unlocked:bool=data.wins.has(Log.code(key,false))
	btn("Variant","Основной" if alt else "Мастерство",variant,864,712,205,58).disabled=not unlocked
	Page.paragraph(panel,("После победы   ·   " if not unlocked else "")+(e[2] if alt and key in Book.FIELD else e[7]),Rect2(1096,704,750,78),21,Page.AMBER)
	text("%s     ·     %s     ·     %s"%[car.name,tank.display(),locked if locked!="" else "Переезд к старту без ремонта и дозаправки"],864,804,976,49,21,Page.AMBER if locked!="" else DIM)
	if active:
		btn("Abandon","Отменить заезд",abandon,864,935,454,76)
		return
	if party:
		var busy:bool=party.race.phase() in party.race.LIVE or not party.consent.is_empty()
		if party.race.phase()=="done" and party.race.deadline-party.net.now>56.:
			busy=true
			refresh_at=party.race.deadline-56.
		var private_only:bool=key in Book.FIELD
		var hint:="Один — свой результат. Вместе — общая цель. Соперничество — за место."
		if private_only:hint="Личный выезд. Ты останешься в комнате с друзьями."
		elif busy:hint="В комнате идёт другой заезд. Можно ехать одному."
		if confirm:hint="Старт только для тебя. Друзья продолжат свою поездку."
		text(hint,864,855,990,45,20,ACC)
		if t.route==key:btn("Unroute","Убрать маршрут",unroute,864,935,234,76,false,21)
		else:btn("Route","Маршрут",navigate,864,935,234,76).disabled=locked!=""
		var solo=btn("Solo","Подтвердить" if confirm else "Ехать одному",start,1110,935,738 if private_only else 238,76,true,22)
		solo.disabled=locked!="" or not party.consent.is_empty() or party.prepared
		if not solo.disabled:solo.grab_focus()
		if private_only:return
		btn("Team","Вместе",create_round.bind("team"),1360,935,181,76,false,23).disabled=busy or locked!=""
		btn("Versus","Соперничество",create_round.bind("versus"),1553,935,295,76,false,23).disabled=busy or locked!=""
		return
	if result.get("id","")==key:
		var timing:=Log.lap_time(roundi(result.time*1000.)) if key=="grand" else "%.2f с"%result.time
		text(("Победа" if result.won else "Попытка")+"   ·   "+timing+"   ·   "+result.detail+("   ·   +%d CR   +%d XP"%[result.cash.x,result.cash.y] if result.won else ""),864,855,990,45,21,ACC if result.won else Page.AMBER,690)
		if result.series!="":
			btn("NextStage",result.series+"   →",next_stage,864,935,432,76)
		else:btn("Rematch",("Основной" if alt else "Мастерство" if result.won else "Ещё попытка") if key in Book.FIELD else "Реванш",rematch,864,935,432,76)
	elif t and t.route==key and t.route_alt==alt and t.route_cup==cup:
		btn("Unroute","Убрать маршрут",unroute,864,935,432,76)
	else:btn("Route","Построить маршрут",navigate,864,935,432,76).disabled=locked!="" and not locked.begins_with("Пополни")
	var go=btn("Go","Подтвердить старт" if confirm else "Повторить" if result.get("id","")==key else "К старту   →",start,1318,935,530,76,true,24)
	UI.slanted(go,true)
	go.disabled=locked!=""
	if not go.disabled:go.grab_focus()

func next_stage():
	var group:String=t.series
	section(2)
	if Book.SERIES.has(group):select(Log.series_stage(group,data))

func section(i):
	tab=i
	page=0
	list=available_events()
	if tab==3:
		list=Book.FIELD.duplicate()
	elif tab==1:
		var pool=list.slice(seed)+list.slice(0,seed)
		list=[nearby()]
		for k in [data.lost,data.last]+pool:
			if k in pool and k not in list and Log.open(data,k):list.append(k);break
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
	if d==0:return
	page=posmod(page+d,ceili(list.size()/6.))
	select(list[page*6])
	var indicator=panel.get_node_or_null("Page%d"%page)
	if indicator:indicator.grab_focus()

func select(k):
	if not list.has(k):tab=0;list=available_events()
	if k not in list:return
	page=list.find(k)/6
	key=k
	alt=false
	cup=Book.SERIES.keys()[list.find(k)] if tab==2 else ""
	confirm=false
	draw_page()

func cycle_level():
	if t and t.id!="":return
	var index:=Rival.level(app.settings.get("difficulty","normal"))
	var value:String=Rival.LEVELS[(index+1)%Rival.LEVELS.size()]
	app.difficulty=value
	app.settings.difficulty=value
	app._save_settings()
	if t:
		t.difficulty=value
		view.sim.settings.difficulty=value
	draw_page()
	panel.get_node("RivalLevel").grab_focus()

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
		var entered:bool=party.solo(view.sim,key,alt,cup) if party else t.enter(view.sim,key,alt,cup)
		if entered:view._resume()
		else:
			confirm=false
			draw_page()
			app.notify("Не удалось начать заезд. Проверь условия старта")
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
		if party and not party.consent.is_empty() and not party.prepared:party.leave(view.sim)
		if invitation:t.dismiss(key)
		if not party or not party.prepared:t.result={}
		view._resume()
	else:queue_free()

func _process(_delta):
	if not party or not visible or is_queued_for_deletion():return
	if version!=party.race.changed+party.revision or (refresh_at>0. and party.net.now>=refresh_at):
		refresh_at=0.
		draw_page()

func create_round(mode:String):
	if not party.offer(view.sim,key,alt,cup,mode):app.notify("Не удалось собрать группу. Проверь связь и условия заезда")
	draw_page()

func show_room():
	party.dismissed=""
	draw_page()

func browse():
	party.dismissed=party.race.token()
	draw_page()

func join_room():
	if not party.join(view.sim):app.notify("Не удалось присоединиться. Проверь условия заезда")
	draw_page()

func exit_round():
	party.leave(view.sim)
	draw_page()

func start_round():
	party.race.request(party.net,"start")

func room_page(race):
	var r:Dictionary=race.state
	var mine:bool=party.mine()
	var owner:bool=r.owner==party.net.you
	var finished:bool=r.phase=="done"
	var team:bool=r.mode=="team"
	var e:Array=Book.EVENTS[r.key]
	var rows:Array=race.ranked()
	var eligible:String=party.blocked(view.sim,r)
	var title:="Вместе" if team else "Соперничество"
	var how:="Зачёт и награда, если задание выполнят все." if team else "Побеждает лучший результат с учётом штрафов."
	if r.phase=="invite":title+="   /   Сбор группы"
	elif r.phase=="grid":title+="   /   На старте"
	elif finished:
		if team:title="Командная победа" if race.team_win() else "Команда не прошла этап"
		elif rows[0].status!="ok":title="Без победителя"
		elif rows.size()>1 and rows[1].status=="ok" and rows[1].score==rows[0].score:title="Ничья"
		else:title="Победитель   ·   "+rows[0].name
	text("BLACKSTONE VALLEY     /     "+("КОМАНДА" if team else "СОПЕРНИЧЕСТВО"),84,56,1260,32,19,ACC,750)
	text(title,80,97,1450,85,54,FG,780)
	btn("Back","К машине",close,1534,76,293,66).disabled=mine and r.phase in ["invite","grid"]
	UI.rule(panel,Rect2(84,215,1744,1),Page.LINE)
	var area:String=Book.AREAS[e[0]].to_upper()+"    /    "+("МАСТЕРСТВО" if r.alt else "ОСНОВНОЙ")
	if r.key in Rival.DUELS and r.key!="grand":
		area+="    /    "+Rival.LABELS[Rival.level(r.get("level","normal"))].to_upper()
	text(area,86,281,744,38,19,ACC,740)
	text(e[1],82,329,801,72,44,FG,760)
	Page.paragraph(panel,e[7] if r.alt else e[2],Rect2(86,424,753,133),26,FG)
	text("УСЛОВИЯ ЗАЧЁТА",86,583,740,35,18,DIM,690)
	var rule:String={"survey":"Короче маршрут — выше место.","brake":"Чем меньше ошибка торможения, тем лучше.","match":"Сравниваем отклонения по секторам.","pace":"Сравниваем отклонения по секторам."}.get(r.key,"Меньше итоговое время — выше место.")
	Page.paragraph(panel,how+" "+rule,Rect2(86,630,755,101),23,FG)
	if r.cup!="":
		var same:bool=Log.series_stage(r.cup,data)==r.key
		var stage:String="Этап серии" if same else "Вне личной серии"
		if finished and t.result.get("round","")==r.token and t.result.get("series","")!="":stage=t.result.series
		text(Book.SERIES[r.cup][0]+"   ·   "+stage,86,751,798,42,22,ACC)
	text("ПИЛОТЫ     /     %d ИЗ 4"%rows.size(),951,280,490,42,19,DIM,720)
	text("РЕЗУЛЬТАТ" if finished else "СТАТУС",1521,280,290,42,19,DIM,720)
	for i in rows.size():
		var item:Dictionary=rows[i]
		var y:=334+i*110
		var own:bool=is_same(item,race.row(party.net.you))
		UI.rule(panel,Rect2(950,y,873,1),Page.LINE)
		text("%02d"%(i+1),954,y+15,63,74,25,DIM,650)
		text(item.name+("   ·   Ты" if own else ""),1026,y+15,476,74,26,ACC if own else FG,670)
		text(party.summary(item),1521,y+15,293,74,26,FG,650)
	UI.rule(panel,Rect2(84,817,1744,1),Page.LINE)
	var hint:="Ждём старта. После подтверждения вся группа переедет к старту."
	if finished:
		hint="Итоги заезда"
		if t.result.get("round","")==r.token:
			hint=t.result.detail
			if t.result.won:hint+="    ·    +%d CR   +%d XP"%[t.result.cash.x,t.result.cash.y]
		btn("Browse","К событиям",browse,85,930,340,76)
		if r.cup!="" and t.result.get("round","")==r.token and not t.result.get("series","").is_empty():
			btn("NextStage","К серии   →",func():party.dismissed=r.token;next_stage(),1390,930,438,76,true,24)
		else:btn("Retry","Повторить   →",func():party.dismissed=r.token;select(r.key);alt=r.alt;draw_page(),1390,930,438,76,true,24)
	elif r.phase=="invite":
		if mine:
			btn("Withdraw","Отменить сбор" if owner else "Выйти из группы",exit_round,85,930,340,76)
			if owner:
				hint="Ждём второго пилота. Пригласи друга в комнату." if party.net.pilots.size()==1 else "Ждём подтверждения от другого пилота." if rows.size()<2 else "Можно стартовать или дождаться остальных пилотов."
				btn("Launch","Общий старт   →",start_round,1390,930,438,76,true,24).disabled=rows.size()<2
		else:
			hint=eligible if eligible!="" else "После подтверждения дождись старта на этом экране. Машина переедет к старту."
			btn("Browse","К другим событиям",browse,85,930,340,76)
			btn("Join","Я готов",join_room,1390,930,438,76,true,24).disabled=eligible!="" or not party.consent.is_empty()
	elif mine:
		hint="Заезд идёт. Пауза не останавливает время."
		btn("Withdraw","Выйти из заезда",exit_round,85,930,340,76)
	else:
		hint="Старт уже состоялся. Можно присоединиться к следующему заезду."
		btn("Browse","К событиям",browse,85,930,340,76)
	text(hint,86,836,1736,61,23,Page.AMBER if not mine and eligible!="" and r.phase=="invite" else FG,620)
