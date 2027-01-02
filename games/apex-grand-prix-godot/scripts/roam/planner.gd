extends Control
## Destination selection, shared by the paddock and the paused drive.
const Stops=preload("res://scripts/roam/roadside.gd")
const Guide=preload("res://scripts/roam/navigator.gd")
const Atlas=preload("res://scripts/roam/atlas.gd")
const Jobs=preload("res://scripts/roam/jobs.gd")
const Journey=preload("res://scripts/roam/journey.gd")
const Ledger=preload("res://scripts/roam/ledger.gd")
const UI=preload("res://scripts/presentation/ui.gd")
const Energy=preload("res://scripts/engineering/race_energy.gd")
const Market=Energy.Market
const Station=preload("res://scripts/presentation/fuel_station.gd")
const TEXT=UI.TEXT
const SOFT=UI.SECONDARY
const PRIMARY=UI.PRIMARY
const BLUE=UI.PRIMARY
const AMBER=Color("9d4c02")
const LINE=UI.LINE
const WIDTH=780.
var app
var view
var nav:Guide
var panel:=Control.new()
var chart:=Atlas.new()
var records:Dictionary={}
var destination_note:Label
var photo_cache:Texture2D
var photo_site:=""
var tabs:Array[Button]=[]
var primary:Button
var mission:=false
var live:=false

static func label(parent:Control,s:String,box:Rect2,pt:=20,ink:=TEXT,w:=540,right:=false)->Label:
	var t:=UI.label(s,pt,ink)
	t.add_theme_font_override("font",UI.font(w))
	t.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	if right:t.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	UI.place(t,parent,box)
	return t

static func paragraph(parent:Control,s:String,box:Rect2,pt:=21,ink:=SOFT)->Label:
	var t:=UI.label(s,pt,ink)
	t.add_theme_font_override("font",UI.font(490))
	t.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	t.add_theme_constant_override("line_spacing",5)
	t.clip_text=true
	UI.place(t,parent,box)
	return t

static func button(parent:Control,app_root,id:String,caption:String,action:Callable,place:Rect2,main:=false,pt:=20)->Button:
	var b:Button=app_root._menu_button(caption,action,main)
	b.name=id
	b.add_theme_font_size_override("font_size",pt)
	UI.place(b,parent,place)
	return b

static func icon(parent:Control,app_root,id:String,symbol:String,action:Callable,at:Vector2,tip:String,side:=50.)->Button:
	var b:=button(parent,app_root,id,"",action,Rect2(at,Vector2.ONE*side))
	b.tooltip_text=tip
	b.accessibility_name=tip
	UI.glyph(b,symbol,Rect2(Vector2.ONE*(side*.5-12.),Vector2.ONE*24.),TEXT)
	return b

static func tank_for(app_root)->Energy:
	var t:=Energy.new(app_root.selected_car,app_root.profile.data)
	var config:=Journey.prepare(app_root.career,app_root.selected_car)
	Journey.plan(t,config.powertrain.ecu if not config.is_empty() else 1.)
	return t

static func thumbnail(host,parent:Control,id:String,bounds:Rect2):
	var photo:TextureRect=host._picture(parent,"res://assets/thumbnails/%s.png"%id,bounds,true)
	if not photo.texture.has_mipmaps():
		var image:=photo.texture.get_image()
		if image.is_compressed():image.decompress()
		image.generate_mipmaps()
		photo.texture=ImageTexture.create_from_image(image)
	photo.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

static func vehicles(app_root,change:Callable):
	var content:=GridContainer.new()
	content.columns=2
	content.add_theme_constant_override("h_separation",15)
	content.add_theme_constant_override("v_separation",14)
	var origin:Button
	var profile=app_root.profile
	for car in app_root.catalog.cars:
		if car.id not in profile.data.ownedCars:continue
		var id:String=car.id
		var t:=Energy.new(id,profile.data)
		var present:bool=id==app_root.selected_car
		var cb:=func():
			if profile!=app_root.profile or id not in app_root.profile.data.ownedCars:return
			app_root._close_dialog()
			change.call(id)
		var entry:Button=app_root._menu_button("",cb)
		entry.accessibility_name=car.name
		entry.name="Take_"+id
		entry.custom_minimum_size=Vector2(435,110)
		content.add_child(entry)
		if present:
			origin=entry
			app_root._active_button(entry)
		thumbnail(app_root,entry,id,Rect2(10,11,166,86))
		label(entry,car.name,Rect2(188,18,238,38),24,PRIMARY if present else TEXT,710)
		label(entry,"%s    ·    %s"%[car.powertrain.drive,t.display()],Rect2(188,57,237,32),18,SOFT)
	app_root.dialog("Мои машины",content,Vector2(1014,316+125*(ceili(content.get_child_count()/2.)-1)))
	if origin:origin.grab_focus()

func build(application,guide:Guide,drive_view=null)->void:
	app=application
	nav=guide
	view=drive_view
	live=is_instance_valid(view)
	name="ValleyPlan"
	size=Vector2(1920,996)
	position=Vector2(0,84)
	mouse_filter=Control.MOUSE_FILTER_STOP
	records=Ledger.read(app.profile.data)
	nav.found=records.found
	if not live:
		if nav.linked_target!="":nav.navigate(Vector2.INF,nav.start_point())
		nav.marker=Vector2.INF
		nav.target=""
		nav.driver=Vector2.INF
	else:
		var jobs=view.sim.journey.jobs
		if jobs.id!="":
			nav.mission(jobs.id)
			nav.pro=jobs.pro
	_create_map()
	UI.rule(self,Rect2(0,0,WIDTH,size.y),UI.PANEL)
	UI.rule(self,Rect2(WIDTH,0,1,size.y),UI.LINE)
	app._car_stripes(self,Vector2(48,45),20)
	label(self,"BLACKSTONE VALLEY",Rect2(89,35,426,35),19,PRIMARY,720)
	if not live:
		var friends:=button(self,app,"ValleyFriends","С друзьями",app._online,Rect2(491,22,239,57),false,21)
		friends.tooltip_text="Создать комнату здесь или присоединиться по коду"
	else:
		label(self,"4 × 4 км",Rect2(450,35,280,35),19,SOFT,540,true)
	var title:=label(self,"Открытый мир",Rect2(45,76,697,85),62,TEXT,790)
	title.add_theme_font_override("font",UI.display_font())
	UI.rule(self,Rect2(50,224,680,1),LINE)
	var width:=214
	var board:=button(self,app,"Tour","События   ↗",events,Rect2(480,165,250,58),false,21)
	board.tooltip_text="Испытания, серии, рекорды и соревнования"
	UI.tab(board,false)
	for i in 2:
		var t:=button(self,app,"SelectSites" if i==0 else "SelectJobs","Места старта" if i==0 else "Задания",_tab.bind(i==1),Rect2(50+i*width,165,width,58),false,21)
		for state in ["normal","pressed","hover"]:
			t.add_theme_stylebox_override(state,UI.box(UI.TILE if state!="normal" else Color.TRANSPARENT,Color.TRANSPARENT,7))
		tabs.append(t)
	add_child(panel)
	panel.size=size
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	refresh()

func events():
	if live:view.events()
	elif not app.canvas.has_node("ValleyEvents"):load("res://scripts/roam/tour_board.gd").new().open(app,nav)

const Traffic=preload("res://scripts/roam/civil_traffic.gd")

# Direct selection is important in a live valley. Cycling through Off
# would remove the entire population while choosing a different density.
class TrafficPicker extends OptionButton:
	var manager
	var owner_app

	func sync():
		var mode:int=manager.density if manager else clampi(int(owner_app.settings.get("traffic",2)),0,3)
		if selected!=mode:select(mode)
		disabled=manager!=null and not manager.authoritative
		tooltip_text="Плотность выбирает ведущий" if disabled else "Гражданские машины в свободной езде. В заездах дорога свободна."

	func _process(_delta:float):
		# A room can change leader or density while this menu remains open.
		if manager and (selected!=manager.density or disabled==manager.authoritative):sync()

	func choose(mode:int):
		if mode<0 or mode>=item_count or (manager and not manager.authoritative):
			sync()
			return
		if manager:manager.set_density(mode)
		owner_app.settings.traffic=mode
		owner_app._save_settings()
		sync()

static func density_selector(parent:Control,root,drive,box:Rect2)->TrafficPicker:
	var picker:=TrafficPicker.new()
	picker.name="RoadTraffic"
	picker.accessibility_name="Плотность трафика"
	picker.owner_app=root
	picker.manager=drive.sim.civil if drive else null
	picker.fit_to_longest_item=false
	picker.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	picker.add_theme_font_size_override("font_size",19)
	for mode in Traffic.NAMES.size():
		picker.add_item("Трафик   ·   "+Traffic.NAMES[mode],mode)
	UI.place(picker,parent,box)
	picker.set_process(picker.manager!=null)
	picker.item_selected.connect(picker.choose)
	picker.sync()
	return picker

func _create_map():
	chart.name="Destinations"
	UI.place(chart,self,Rect2(WIDTH,0.,1920.-WIDTH,996.))
	chart.setup(nav,false,live)
	if live:chart.elevation=view.sim.player.ride_y
	chart.visit.connect(_selected)
	chart.changed.connect(_legend)
	var roadside:=button(self,app,"Roadside","АЗС, мойки и сервис",_services,Rect2(814,30,277,55),false,19)
	roadside.tooltip_text="Выбрать точку и проложить маршрут"
	density_selector(self,app,view,Rect2(814,98,277,55))
	var tool:=Control.new()
	tool.mouse_filter=Control.MOUSE_FILTER_IGNORE
	UI.place(tool,self,Rect2(1852,0,68,996))
	for i in 2:
		icon(tool,app,["ZoomIn","ZoomOut"][i],["plus","minus"][i],chart.zoom.bind(1.38 if i==0 else 1./1.38),Vector2(13,367+i*55),["Приблизить","Отдалить"][i],46)
	icon(tool,app,"FitMap","map",chart.centre.bind(false),Vector2(13,477),"Вся долина",46)
	if live:icon(tool,app,"LocateCar","locator",chart.centre.bind(true),Vector2(13,532),"К машине",46)
	var north:=label(tool,"С",Rect2(0,32,68,29),18,TEXT,750)
	north.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var point:=Polygon2D.new()
	point.polygon=PackedVector2Array([Vector2(34,66),Vector2(42,94),Vector2(34,88),Vector2(26,94)])
	point.color=PRIMARY
	tool.add_child(point)
	UI.plate(self,Rect2(963,918,766,54),UI.PANEL,UI.LINE,12)
	destination_note=label(self,"",Rect2(976,923,740,44),18,SOFT,525)
	destination_note.name="MapHint"
	destination_note.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_legend()

func _legend():
	if nav.pin.is_finite():
		var id:=nav.pinned_stop()
		var title:String="До метки" if id=="" else Stops.SITES[id].name
		destination_note.text=title+"  ·  "+Guide.units(nav.distance)+"       ПКМ   Убрать метку"
		destination_note.add_theme_color_override("font_color",BLUE)
	else:
		destination_note.text="ЛКМ  ·  Поставить метку          Колесо  ·  Масштаб"
		destination_note.add_theme_color_override("font_color",TEXT)

func _tab(jobs:bool):
	if jobs:
		var running:String=view.sim.journey.jobs.id if live else ""
		if running!="":
			nav.mission(running)
			nav.pro=view.sim.journey.jobs.pro
		elif nav.job=="":
			var id=Jobs.SITE.find_key(nav.chosen)
			nav.mission(id if id!=null else "night")
	else:nav.select(nav.chosen)
	refresh()
	UI.reveal(panel,app.settings.reduced_motion)

func _services():
	var content:=VBoxContainer.new()
	content.custom_minimum_size.x=900
	content.add_theme_constant_override("separation",9)
	var here:=nav.driver if live else nav.start_point()
	var first:Button
	var tank:=Energy.new(app.selected_car,app.profile.data)
	var heading:=UI.label("",19,SOFT)
	heading.name="MarketClock"
	heading.custom_minimum_size.y=45
	content.add_child(heading)
	for id in Stops.SITES:
		var s:Dictionary=Stops.SITES[id]
		var row:=UI.button("",_pin_service.bind(id))
		row.name="Route_"+id
		row.custom_minimum_size=Vector2(900,77)
		row.accessibility_name=s.name
		content.add_child(row)
		if not first or id==nav.pinned_stop():first=row
		var active:bool=id==nav.pinned_stop()
		var detail:=""
		if s.kind==Stops.WASH:detail="%d–%d CR   ·   Кузов, стёкла и колёса"%[Stops.WASH_MIN,Stops.WASH_MAX]
		if s.kind==Stops.SHOP:detail="Проверка износа и замена деталей"
		UI.row_action(row,"",active,77)
		var symbol:="tank" if s.kind==Stops.FUEL else ("service" if s.kind==Stops.SHOP else "drop")
		UI.glyph(row,symbol,Rect2(23,23,31,31),PRIMARY)
		label(row,s.name,Rect2(78,6,475,36),22,PRIMARY if active else TEXT,650)
		label(row,detail,Rect2(78,40,567,31),17,SOFT).name="Detail"
		label(row,Guide.units(here.distance_to(s.at))+" по прямой",Rect2(603,16,254,45),18,PRIMARY,615,true)
	var clock:=Timer.new()
	clock.wait_time=1.
	clock.process_mode=Node.PROCESS_MODE_ALWAYS
	clock.ignore_time_scale=true
	clock.timeout.connect(_refresh_prices.bind(content,tank))
	content.add_child(clock)
	_refresh_prices(content,tank)
	app.dialog("Услуги в долине",content)
	clock.start()
	first.grab_focus()

func _refresh_prices(content:Control,tank:Energy):
	var now:=Market.now()
	var tick:=Market.slot(now)
	var left:=Market.INTERVAL-now%Market.INTERVAL
	var heading:=content.get_node("MarketClock") as Label
	heading.text="Выбери точку для маршрута.     Цены меняются каждые %d мин   ·   До обновления %02d:%02d"%[Market.INTERVAL/60,left/60,left%60]
	if heading.get_meta("slot",-1)==tick:return
	heading.set_meta("slot",tick)
	var best:=Market.cheapest(tank.rate,tick)
	for id in Market.SITES:
		var row:=content.get_node("Route_"+id) as Button
		var text:=row.get_node("Detail") as Label
		text.text=tank.station_price(id,tick)+("    ·    Лучшая цена" if id==best else "")
		text.add_theme_color_override("font_color",PRIMARY if id==best else SOFT)
		row.accessibility_name=Stops.SITES[id].name+"   "+text.text

func _pin_service(id:String):
	app._dismiss_dialog()
	_selected(id)
	get_node("Roadside").grab_focus()

func _selected(key:String):
	if key in Stops.SITES:
		chart.pin(Stops.SITES[key].at)
		if nav.zoom>1.01:
			nav.focus=nav.pin
			chart.confine()
		return
	if mission:
		var id=Jobs.SITE.find_key(key)
		if id==null:return
		if live and view.sim.journey.jobs.id==id:nav.pro=view.sim.journey.jobs.pro
		nav.mission(id)
	else:
		nav.select(key)
	refresh()

func _cycle(dir:int):
	var list:Array=Jobs.SITE.values() if mission else nav.sites.keys()
	var key:String=list[posmod(list.find(nav.chosen)+dir,list.size())]
	if nav.zoom>1.01:
		nav.focus=nav.start_point(key)
		chart.confine()
	_selected(key)
	UI.reveal(panel,app.settings.reduced_motion)
	var focus:=panel.get_node_or_null("Next" if dir>0 else "Previous") as Button
	if focus:focus.grab_focus()

func _ghost_image(parent:Control,box:Rect2,top:=.5)->void:
	if nav.chosen!=photo_site:
		photo_cache=nav.texture("photo-"+nav.chosen)
		photo_site=nav.chosen
	var frame:=TextureRect.new()
	frame.texture=photo_cache
	frame.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	frame.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	frame.mouse_filter=Control.MOUSE_FILTER_IGNORE
	UI.place(frame,parent,box)
	var shade:=TextureRect.new()
	var ramp:=Gradient.new()
	ramp.colors=PackedColorArray([Color("0a101aaa",top),Color("0a101a1a"),Color("0a101aea")])
	ramp.offsets=PackedFloat32Array([0.,.39,1.])
	var grad:=GradientTexture2D.new()
	grad.gradient=ramp
	grad.fill_from=Vector2.ZERO
	grad.fill_to=Vector2.DOWN
	shade.texture=grad
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	UI.place(shade,parent,box)

func refresh():
	for item in panel.get_children():
		panel.remove_child(item)
		item.queue_free()
	mission=not nav.job.is_empty()
	chart.missions=mission
	for i in tabs.size():
		var selected:bool=mission==(i==1)
		UI.tab(tabs[i],selected,21)
	chart.queue_redraw()
	if not live and nav.pin.is_finite():chart.pin(nav.pin)
	var active:bool=live and not view.sim.journey.jobs.id.is_empty()
	var site:Dictionary=nav.sites[nav.chosen]
	_ghost_image(panel,Rect2(50,254,680,147 if mission else 277))
	var title:String=Jobs.TITLE[nav.job] if mission else site.name
	var i:int=Jobs.JOBS.find(nav.job) if mission else nav.sites.keys().find(nav.chosen)
	var n:=Jobs.JOBS.size() if mission else nav.sites.size()
	var list:=button(panel,app,"SiteList",("Все задания" if mission else "Все места")+"    %02d / %02d   ↓"%[i+1,n],_index,Rect2(68,267,255,48),false,17)
	list.tooltip_text="Выбрать задание из списка" if mission else "Выбрать место из списка"
	label(panel,title,Rect2(72,332 if mission else 455,524,61),37,UI.WHITE,750)
	for j in 2:
		var id:String=["Previous","Next"][j]
		icon(panel,app,id,["chevron_left","chevron_right"][j],_cycle.bind(-1 if j==0 else 1),Vector2(600+j*57,339 if mission else 463),["Назад по списку","Вперёд по списку"][j],50)
	if mission:
		var locked:bool=active and view.sim.journey.jobs.id==nav.job
		var offer:Dictionary=view.sim.journey.jobs.offer if locked else Jobs.quote(nav.job,nav.pro,app.selected_car,records)
		for j in 2:
			var option:=button(panel,app,"Regular" if not j else "Advanced",["Базовый","Сложный"][j],_difficulty.bind(j==1),Rect2(50+j*170,415,160,50),false,18)
			if nav.pro==(j==1):app._active_button(option)
			option.disabled=locked and nav.pro!=(j==1)
		label(panel,"+%d CR   /   +%d XP"%[offer.credits,offer.xp],Rect2(397,415,331,50),23,PRIMARY,720,true)
		var detail:=paragraph(panel,offer.description,Rect2(52,483,680,90),20,TEXT)
		detail.add_theme_constant_override("line_spacing",3)
		var hint:String=offer.start
		if offer.bonus:hint="За открытие просеки ещё +%d CR и +%d XP"%[Jobs.DISCOVERY.x,Jobs.DISCOVERY.y]
		elif offer.efficiency<1.:hint="Награда за повтор снижена. Попробуй другое задание."
		elif locked:hint=view.sim.journey.jobs.clue(view.sim.journey.drift)
		label(panel,hint,Rect2(51,565,681,32),18,AMBER if offer.bonus or offer.efficiency<1. else SOFT,530)
	else:
		paragraph(panel,site.description,Rect2(51,550,678,64),21,TEXT)
	UI.rule(panel,Rect2(50,617,680,1),LINE)
	if not live:_garage()
	else:_live_summary(active)
	_actions(active)

func _index():
	var items:=VBoxContainer.new()
	items.custom_minimum_size.x=1040
	var grid:=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",16)
	grid.add_theme_constant_override("v_separation",10)
	items.add_child(grid)
	var selected:Button
	var sites:Array=Jobs.SITE.values() if mission else nav.sites.keys()
	for key in sites:
		var site:Dictionary=nav.sites[key]
		var job=Jobs.SITE.find_key(key) if mission else null
		var title:String=Jobs.TITLE[job] if mission else site.name
		var row:=UI.button("",_jump.bind(key))
		row.name="Destination_"+str(key)
		row.accessibility_name=title
		row.custom_minimum_size=Vector2(510,86)
		var current:bool=key==nav.chosen
		UI.row_action(row,"",current,86)
		grid.add_child(row)
		UI.glyph(row,"check" if current else "locator",Rect2(16,26,32,32),PRIMARY if current else SOFT)
		label(row,title,Rect2(65,7,434,37),22,PRIMARY if current else TEXT,650)
		var distance:=Guide.units(nav.start_point(key).distance_to(nav.driver if live else nav.start_point()))
		var caption:String="Выбрано" if current else distance+" по прямой"
		if mission:
			var offer=Jobs.quote(job,nav.pro,app.selected_car,records)
			caption="%s    ·    %d CR    /    %d XP"%[site.name,offer.credits,offer.xp]
		label(row,caption,Rect2(66,44,432,33),17,SOFT)
		if current:selected=row
	app.dialog("Задания долины" if mission else "Места старта",items)
	if selected:selected.grab_focus()

func _jump(key:String):
	app._dismiss_dialog()
	if nav.zoom>1.01:
		nav.focus=nav.start_point(key)
		chart.confine()
	_selected(key)
	panel.get_node("SiteList").grab_focus()

func _difficulty(advanced:bool):
	if live and view.sim.journey.jobs.id==nav.job:return
	nav.pro=advanced
	refresh()
	panel.get_node("Advanced" if advanced else "Regular").grab_focus()

func _garage():
	var car:Dictionary=app.car()
	var models:int=app.profile.data.ownedCars.size()
	var selector:=button(panel,app,"ValleyGarage","",_vehicles,Rect2(50,643,680,106))
	selector.accessibility_name="Мои машины. "+str(car.name)
	thumbnail(app,selector,car.id,Rect2(18,6,193,94))
	label(selector,car.name,Rect2(234,14,380,43),29,TEXT,740)
	var setup:Dictionary=app.career.active_setup(car.id)
	var rubber:String={"sport":"Спортивные","soft":"Мягкие","hard":"Жёсткие","road":"Дорожные"}.get(setup.compound,"Спортивные")
	var hp:=roundi(app._current_forecast(car).powerKw/app.tuning.KW_PER_METRIC_HP)
	label(selector,"%s   ·   %d л.с.   ·   %s шины"%[car.powertrain.drive,hp,rubber],Rect2(234,58,420,32),18,SOFT)
	UI.glyph(selector,"chevron_right",Rect2(629,39,26,26),PRIMARY if models>1 else SOFT)
	var tune:=button(panel,app,"ValleyTune","",app._quick_workshop,Rect2(50,762,308,67))
	tune.accessibility_name="Тюнинг и шины"
	UI.glyph(tune,"workshop",Rect2(28,20,27,27),SOFT)
	label(tune,"Тюнинг и шины",Rect2(76,0,226,65),21,TEXT,610)
	var trip:=tank_for(app)
	var pump:=button(panel,app,"ValleyFuel","",_fuel,Rect2(370,762,360,67))
	pump.accessibility_name="Зарядка" if trip.electric else "Заправка"
	UI.glyph(pump,"power" if trip.electric else "tank",Rect2(27,20,26,26),AMBER if trip.fraction()<.12 else SOFT)
	label(pump,pump.accessibility_name,Rect2(73,0,161,65),21,TEXT,610)
	label(pump,trip.display(),Rect2(195,0,140,65),21,AMBER if trip.fraction()<.12 else PRIMARY,645,true)

func _live_summary(active:bool):
	var data=view.sim.journey
	label(panel,app.car().name,Rect2(51,631,410,52),28,TEXT,700)
	label(panel,data.energy.display(),Rect2(490,631,236,52),24,PRIMARY,660,true)
	var line:=""
	if active:
		line="%s  ·  %s"%[data.jobs.offer.title,data.jobs.clue(data.drift)]
		button(panel,app,"Abandon","Отменить задание",view.cancel_job,Rect2(50,764,330,62))
		if mission and nav.job==data.jobs.id and nav.marker.is_finite():
			# Only destinations known on the atlas. Never expose the hidden forest clues.
			button(panel,app,"GuideToGoal","Маршрут к цели",_guide_to_target,Rect2(396,764,334,62))
		elif not mission:
			paragraph(panel,"Переезд прервёт задание",Rect2(397,783,324,52),18,AMBER)
	elif data.tour.id!="":
		line="Сначала заверши заезд или отмени его в событиях."
	elif mission:
		line="Личное задание. Друзья остаются в комнате и могут ехать своим маршрутом." if view.crew else "К месту старта можно приехать самостоятельно или сразу переместиться туда."
	else:
		line="При перемещении расход и износ сохранятся."
	paragraph(panel,line,Rect2(51,690,680,69),20,SOFT)
	if not active:
		button(panel,app,"ToHere","Маршрут сюда",chart.pin.bind(nav.start_point()),Rect2(50,764,321,62))
		if mission and data.tour.id=="":button(panel,app,"AcceptHere","Взять одному" if view.crew else "Взять задание",view.accept_here.bind(nav.job,nav.pro),Rect2(386,764,344,62))

func _guide_to_target():
	if not nav.marker.is_finite() or not live:return
	nav.navigate(nav.marker,nav.driver,chart.elevation,nav.target)
	chart.queue_redraw()
	_legend()
	primary.grab_focus()

func _actions(active:bool):
	var ongoing:bool=active and mission and view.sim.journey.jobs.id==nav.job
	var go:="К старту задания" if mission else "Выехать"
	var back:="Назад"
	if live:
		go="Продолжить" if ongoing else "К месту старта" if mission else "Переместиться"
		back="В паузу"
	var back_button:=button(panel,app,"PlanBack",back,_back,Rect2(50,867,211,78),false,22)
	back_button.tooltip_text="Esc"
	primary=button(panel,app,"ValleyGo",go,_go,Rect2(275,867,455,78),true,25)
	UI.slanted(primary,true)
	if live and view.sim.journey.tour.id!="":
		primary.disabled=true
	elif live and active and mission and not ongoing:
		primary.disabled=true
		primary.tooltip_text="Сначала закончи текущее задание или откажись от него"
		if not panel.has_node("Conflict"):
			label(panel,"Сейчас идёт другое задание",Rect2(264,944,465,38),17,AMBER,520,true).name="Conflict"
	if not primary.disabled:primary.grab_focus()
	else:back_button.grab_focus()

func _vehicles():
	vehicles(app,_choose)

func _choose(id:String):
	if id not in app.profile.data.ownedCars:return
	app._select_owned_car(id)
	app.viewed_index=app.catalog.cars.find(app.car())
	refresh()

func _fuel():
	if live:return
	Station.open(app,tank_for(app),Callable(),Callable(),_filled)

func _filled():
	if is_instance_valid(app.wallet):app.wallet.text=UI.money(app.profile.data.credits)
	refresh()

func _go():
	if live:
		if view.sim.journey.tour.id!="":return
		if view.sim.journey.jobs.id!="" and view.sim.journey.jobs.id==nav.job:
			view._resume()
		elif view.sim.journey.jobs.id=="" or nav.job=="":
			view.travel(nav.chosen,nav.job,nav.pro)
		return
	if tank_for(app).left<=Energy.EMPTY:
		_fuel()
		return
	app.enter_valley()

func _back():
	if live:view.pause_front()
	else:app.show_screen(app.valley_return)
