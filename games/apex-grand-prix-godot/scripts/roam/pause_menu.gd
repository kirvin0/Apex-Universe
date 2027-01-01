extends Control
const UI=preload("res://scripts/presentation/ui.gd")
const Page=preload("res://scripts/roam/planner.gd")
const Stops=preload("res://scripts/roam/roadside.gd")
const PRIMARY=UI.PRIMARY
const LIGHT=UI.TEXT
const MUTED=UI.SECONDARY
const ORANGE=Page.AMBER
var session
var app

func atlas(view):
	session=view
	app=view.app
	UI.rule(self,Rect2(0,0,1920,84),UI.PANEL)
	UI.glyph(self,"map",Rect2(48,26,32,32),PRIMARY)
	Page.label(self,"Карта долины",Rect2(100,16,600,52),27,LIGHT,670)
	var balance:=UI.money(app.profile.data.credits)
	Page.label(self,balance,Rect2(1180,15,381,54),24,PRIMARY,675,true)
	Page.button(self,app,"CloseAtlas","К машине    M",view._resume,Rect2(1623,15,249,54))
	var menu:=Page.new()
	add_child(menu)
	menu.build(app,view.guide,view)

func build(view):
	session=view
	app=view.app
	UI.reveal(self,app.settings.reduced_motion)
	UI.rule(self,Rect2(0,0,1920,1080),Color("060d178b"))
	UI.rule(self,Rect2(0,0,704,1080),UI.PANEL)
	UI.rule(self,Rect2(704,0,1,1080),UI.LINE)
	var sim=view.sim
	Page.button(self,app,"Tour","События долины",view.events,Rect2(367,119,283,62))
	var trip=sim.journey
	var job=trip.jobs
	var car=sim.player
	var car_name:String=car.spec.name
	var area:String=view.field.location(Vector2(car.pos.x,car.pos.z)).name
	app._car_stripes(self,Vector2(52,68),20)
	Page.label(self,"СВОБОДНАЯ ЕЗДА",Rect2(95,54,480,45),20,PRIMARY,745)
	var title:=Page.label(self,"Пауза",Rect2(47,102,590,87),65,LIGHT,780)
	title.add_theme_font_override("font",UI.display_font())
	Page.label(self,car_name+"    /    "+area,Rect2(52,198,614,41),23,MUTED,560)
	var y:=282
	var stored:bool=not trip.overdue
	var live:bool=not job.id.is_empty() or trip.tour.id!=""
	var dry:bool=view._depleted()
	var next:Button
	var stop:String=view.roadside_key()
	var at_fuel:bool=stop!="" and Stops.SITES[stop].kind==Stops.FUEL
	if not stored:
		Page.paragraph(self,"Не удалось сохранить поездку. "+trip.issue,Rect2(52,y,589,100),22,ORANGE)
		next=Page.button(self,app,"RetryDriveSave","Повторить сохранение",view.pause_front,Rect2(52,y+114,594,72),true,24)
		next.grab_focus()
		return
	if view.field.ruts.blocked():
		Page.paragraph(self,"Не удалось обновить следы на грунте. Освободи место на диске и попробуй снова. Твой прогресс сохранён.",Rect2(52,y,589,146),23,ORANGE)
		next=Page.button(self,app,"RetryTerrain","Повторить и продолжить",view._resume,Rect2(52,y+157,598,75),true,24)
		Page.button(self,app,"LeaveDrive","Завершить поездку",view.leave.bind("valley"),Rect2(52,y+246,598,67),false,22)
		next.grab_focus()
		return
	if dry:
		var caption:="Зарядить" if trip.energy.electric else "Заправиться"
		next=Page.button(self,app,"CallTeam",caption if at_fuel else "Эвакуация к АЗС",pump if at_fuel else view.tow_to_station,Rect2(52,y,598,79),true,26)
	else:
		next=Page.button(self,app,"ContinueDrive","Продолжить",view._resume,Rect2(52,y,598,79),true,26)
		Page.label(next,"Esc",Rect2(454,0,108,77),18,UI.ON_PRIMARY,630,true)
	UI.slanted(next,true)
	next.grab_focus()
	y+=101
	var link:=Page.button(self,app,"Atlas","",view.open_atlas,Rect2(52,y,598,68))
	UI.row_action(link,"",true,68)
	link.accessibility_name="Карта и задания"
	UI.glyph(link,"map",Rect2(26,21,26,26),PRIMARY)
	Page.label(link,"Карта и задания",Rect2(76,0,430,68),23,LIGHT,620)
	Page.label(link,"M",Rect2(459,0,104,68),19,MUTED,580,true)
	y+=82
	var garage:=Page.button(self,app,"SwitchDrive","Сменить машину",choose_car,Rect2(52,y,290,64),false,21)
	garage.disabled=app.profile.data.ownedCars.size()<2
	garage.tooltip_text="В гараже одна машина" if garage.disabled else "Смена машины прервёт задание" if live else "Мои машины"
	var fill:=Page.button(self,app,"FuelDrive","",pump,Rect2(355,y,295,64))
	fill.accessibility_name=("Зарядка" if trip.energy.electric else "Заправка") if at_fuel else "К АЗС"
	fill.tooltip_text=Stops.SITES[stop].name if at_fuel else "Маршрут до ближайшей АЗС с зарядной колонкой"
	fill.disabled=dry
	Page.label(fill,fill.accessibility_name,Rect2(21,0,154,64),21,LIGHT,620)
	Page.label(fill,trip.energy.display(),Rect2(146,0,126,64),20,ORANGE if trip.energy.fraction()<.12 else PRIMARY,645,true)
	y+=78
	var reset:=Page.button(self,app,"TowDrive","На дорогу",view.recover,Rect2(52,y,290,64),false,21)
	reset.disabled=dry
	reset.tooltip_text="Эвакуация сохранит задание и добавит время в зачёт."
	var restart:=Page.button(self,app,"RestartDrive","Начать заново",view.restart_trip,Rect2(355,y,295,64),false,21)
	restart.disabled=dry
	y+=78
	Page.button(self,app,"DriveSetup","Настройки",view._settings,Rect2(52,y,290,64),false,21)
	Page.button(self,app,"DriveKeys","Управление",app._controls,Rect2(355,y,295,64),false,21)
	for pair in [["SwitchDrive","vehicle"],["TowDrive","locator"],["RestartDrive","refresh"],["DriveSetup","settings"],["DriveKeys","controls"]]:
		var entry:=get_node(pair[0]) as Button
		UI.row_action(entry,pair[1],false,64)
		entry.add_theme_stylebox_override("disabled",entry.get_theme_stylebox("normal"))
		entry.add_theme_font_size_override("font_size",21)
	y+=88
	var info:="М   Карта      ·      F7   Колёса      ·      F9   Частота кадров"
	if dry:
		info="После оплаты заведи двигатель, чтобы продолжить." if at_fuel else "Эвакуация бесплатна. Текущее задание прервётся. Запас пополняется на станции."
	elif live:
		info="Эвакуация сохранит задание и добавит время. Смена машины и места старта его прервёт."
	if stop!="" and not at_fuel and not dry:
		Page.button(self,app,"VisitShop",Stops.SITES[stop].name,counter,Rect2(52,y,598,62),false,21)
	else:Page.paragraph(self,info,Rect2(52,y,604,71),19,ORANGE if live or dry else MUTED)
	UI.rule(self,Rect2(53,862,597,1),Page.LINE)
	Page.button(self,app,"LeaveDrive","Завершить поездку",view.leave.bind("valley"),Rect2(52,895,598,67),false,22)
	Page.label(self,"Прогресс сохранён",Rect2(53,977,590,41),18,MUTED).name="Saved"
	Page.density_selector(self,app,view,Rect2(52,784,598,61))
	var summary:=UI.plate(self,Rect2(1256,52,606,238),UI.PANEL,UI.LINE,15)
	Page.label(summary,"За поездку",Rect2(32,23,316,44),27,LIGHT,690)
	Page.label(summary,UI.money(app.profile.data.credits),Rect2(332,23,235,44),23,PRIMARY,705,true)
	UI.rule(summary,Rect2(34,80,540,1),Page.LINE)
	var stats:=[["Пройдено","%.1f км"%(sim.session_metres*.001)],["Заработок","+%d CR"%trip.session_credits],["Опыт","+%d XP"%trip.session_xp]]
	for k in 3:
		Page.label(summary,stats[k][0],Rect2(33+k*183,105,182,32),18,MUTED)
		Page.label(summary,stats[k][1],Rect2(33+k*183,141,205,51),27,LIGHT,740)
	if not job.id.is_empty():
		var task:=UI.plate(self,Rect2(1256,311,606,274),UI.PANEL,UI.LINE,15)
		Page.label(task,job.offer.title,Rect2(31,20,539,46),27,ORANGE,740)
		Page.paragraph(task,job.clue(trip.drift),Rect2(34,83,540,76),22,LIGHT)
		Page.button(task,app,"Abandon","Отменить задание",view.cancel_job,Rect2(34,175,537,62))
	if not view.crew:
		var together:=UI.plate(self,Rect2(1256,311 if job.id.is_empty() else 611,606,238),UI.PANEL,UI.LINE,15)
		together.name="SoloInvite"
		Page.label(together,"Вместе в долине",Rect2(32,18,385,49),27,LIGHT,690)
		Page.label(together,"До 4 пилотов",Rect2(413,20,160,45),19,MUTED,560,true)
		Page.label(together,"Друг присоединится к этой поездке.",Rect2(33,72,540,41),21,MUTED,530)
		Page.button(together,app,"InviteDrive","Пригласить друга",app._friends.bind("friends"),Rect2(32,139,541,64),false,22)

func choose_car():
	Page.vehicles(app,session.change_car)

func counter():
	var id:String=session.roadside_key()
	if id=="":return
	if Stops.SITES[id].kind==Stops.FUEL:pump()
	else:preload("res://scripts/roam/roadside_order.gd").new().open(session,id)

func pump():
	var id:String=session.roadside_key()
	if id=="" or Stops.SITES[id].kind!=Stops.FUEL:
		if not session._depleted():session.nearest_station()
		return
	var journey=session.sim.journey
	var offer=journey.fuel_offer(session.sim.player)
	Page.Station.open(app,offer,Callable(),_purchase.bind(offer),_filled)

func _purchase(to:float,aid:bool,offer)->bool:
	if session.pause_panel!=self or session.sim.state!="paused" or session.roadside_key()=="":return false
	return session.sim.journey.refuel(session.sim.player,to,aid,offer)

func _filled():
	var v=session
	v.pause_front()
	var status:=v.pause_panel.get_node_or_null("Saved") as Label
	if status:
		status.text="Запас пополнен   ·   "+v.sim.journey.energy.display()
		if not v.sim.player.engine_running:status.text+="   ·   Включи зажигание"
		status.add_theme_color_override("font_color",PRIMARY)
