extends Control
const UI=preload("res://scripts/presentation/ui.gd")
const Style=preload("res://scripts/presentation/livery.gd")
const ATLAS=preload("res://assets/film/insignia.svg")
const BRANDED:=["veloce","nord","tempest","kerbside"]
# Per-model art direction: collection name, wrap, dye, door mark, hood mark, racing number.
const EDITIONS:={
	"aurora":["Альпийский кубок",10,0,13,22,17],"veloce":["Скудерия",2,0,12,23,48],
	"nord":["Полярная ночь",11,1,20,17,36],"tempest":["Гром",8,1,2,1,27],
	"pinnacle":["Монокок",6,1,3,26,12],"kerbside":["Экспедиция",11,1,15,17,64],
	"cinder":["Огненный след",10,1,11,30,68],"volt":["Импульс",9,1,1,4,8],
	"stratos":["Орбита",7,0,16,21,91],"apex-gt":["Квалификация",6,1,6,10,99]
}
var app
var spec:Dictionary
var choice:Vector4i
var style:Dictionary
var groups:=[[],[],[],[]]
var pages:Array[Control]=[]
var tabs:Array[Button]=[]
var controls:Dictionary={}
var toggles:Dictionary={}
var digits:Array[Button]=[]
var symbols:Array[Button]=[]
var swatches:Array[Button]=[]
var caption:Label
var scope:Label
var status:Label
var zone:=0
var category:=0
var page:=0
var serial:=27
var plate_inks:Array[Button]=[]
var decal_names:=["side","hood"]

func build(owner_app,car:Dictionary):
	app=owner_app
	spec=car
	choice=Style.decode(Style.read(app.settings,spec.id))
	style=Style.unpack(Style.read(app.settings,spec.id))
	if style.number>=2:serial=style.number-2
	name="LiveryPanel"
	if not app.style_original.has(spec.id):
		app.style_original[spec.id]=[app.paint_index(spec.id),Style.read(app.settings,spec.id)]
	UI.place(self,app.body,Rect2(1377,114,485,632))
	UI.plate(self,Rect2(0,0,485,632),UI.SHEET,Color.TRANSPARENT,18)
	app._menu_text(self,"Внешний вид",Rect2(24,12,270,45),29,UI.TEXT,720)
	var undo:=button(self,"К исходному",restore,Rect2(307,15,154,38))
	undo.name="RestoreLook"
	undo.tooltip_text="Вернуть оформление, с которым ты открыл редактор"
	var names:=["Кузов","Винил","Наклейки","Номер"]
	for i in 4:
		var tab:=button(self,names[i],select.bind(i),Rect2(23+110*i,65,110,43))
		tab.name="FilmTab%d"%i
		tabs.append(tab)
		var section:=Control.new()
		UI.place(section,self,Rect2(0,110,485,448))
		pages.append(section)
	_body()
	_vinyl()
	_stickers()
	_numbers()
	UI.rule(self,Rect2(23,561,439,1))
	var blank:=button(self,"Чистый кузов",clean,Rect2(23,577,190,42))
	blank.name="CleanBody"
	blank.tooltip_text="Убрать заводские надписи, номер, полосы и наклейки. Краска и покрытие останутся"
	var done:Button=app._menu_button("Готово",app._toggle_design,true)
	UI.place(done,self,Rect2(222,577,240,42))
	select(0,false)
	tabs[0].grab_focus()

func button(parent:Control,text:String,action:Callable,r:Rect2)->Button:
	var b:Button=app._menu_button(text,action)
	b.custom_minimum_size=Vector2.ZERO
	b.add_theme_font_size_override("font_size",17)
	UI.segment(b,false)
	UI.place(b,parent,r)
	return b

func label(p:Control,text:String,y:int,width:int=435)->Label:
	return app._menu_text(p,text,Rect2(24,y,width,28),16,UI.SECONDARY,650)

func row(p:Control,key:String,names:Array,y:int,action:Callable,x:float=24.,width:float=437.)->Array:
	var list:=[]
	var w:float=(width+6.)/names.size()
	for i in names.size():
		var b:=button(p,names[i],action.bind(i),Rect2(x+w*i,y,w-6,37))
		b.name=key+str(i)
		list.append(b)
	controls[key]=list
	return list

func palette(p:Control,y:int,action:Callable)->Array[Button]:
	var list:Array[Button]=[]
	for i in Style.INKS.size():
		var b:=button(p,"",action.bind(i),Rect2(26+i*44.5,y,35,35))
		b.accessibility_name=Style.COLORS[i]
		b.tooltip_text=b.accessibility_name
		list.append(b)
	return list

func _body():
	var p:=pages[0]
	app._garage_paints(spec,p,28,8)
	label(p,"Покрытие",101)
	groups[2]=row(p,"coat",Style.COATS,133,func(i):change(2,i))
	var title:=label(p,"Заводская графика",190,246)
	title.tooltip_text="Скрывай элементы по отдельности"
	var factory:=button(p,"Сбросить",reset,Rect2(325,184,136,35))
	factory.name="FactoryStyle"
	factory.tooltip_text="Вернуть заводскую краску и всё оформление"
	var keys:=["Номер","Надписи","Борта","Верх"]
	for i in 4:
		var b:=button(p,"",toggle.bind(i),Rect2(24+(i%2)*222,231+(i/2)*45,215,39))
		b.name="Original%d"%i
		b.accessibility_name=keys[i]
		toggles[i]=b
	status=app._menu_text(p,"",Rect2(24,319,438,33),15,UI.SECONDARY,510)
	label(p,"Готовый дизайн для "+str(spec.name),356)
	var kit:=button(p,EDITIONS[spec.id][0]+"   →",edition,Rect2(24,391,437,45))
	kit.name="SignatureStyle"

func _vinyl():
	var p:=pages[1]
	for i in Style.PATTERNS.size():
		var b:=button(p,Style.PATTERNS[i],change.bind(0,i),Rect2(24+222*(i%2),11+39*(i/2),215,34))
		b.name="Pattern%d"%i
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.draw.connect(_pattern.bind(b,i))
		groups[0].append(b)
	label(p,"Цвет винила",286)
	groups[1]=palette(p,318,func(i):change(1,i))
	label(p,"Ширина",365)
	groups[3]=row(p,"width",Style.SIZES,399,func(i):change(3,i))

func _stickers():
	var p:=pages[2]
	row(p,"zone",["Борта","Капот"],9,set_zone)
	row(p,"category",["Спорт","Природа","Звери"],55,set_category)
	for j in 12:
		var b:=button(p,"",sticker.bind(j),Rect2(24+74*(j%6),103+54*(j/6),67,48))
		b.name="Sticker%d"%j
		b.draw.connect(draw_symbol.bind(b,j))
		symbols.append(b)
	caption=label(p,"",217,275)
	var remove:=button(p,"Убрать",remove_sticker,Rect2(333,213,128,34))
	remove.name="RemoveSticker"
	swatches=palette(p,258,set_detail.bind("_ink"))
	label(p,"Размер",306,125)
	row(p,"size",["Малый","Средний","Макс."],302,set_detail.bind("_size"),134.,327.)
	scope=label(p,"Сдвиг",354,115)
	row(p,"shift",["Ниже","Центр","Выше"],350,shift,134.,327.)
	label(p,"Сторона",403,128)
	row(p,"faces",["Оба борта","Левый","Правый"],399,faces,134.,327.)

func _numbers():
	var p:=pages[3]
	row(p,"number",["Заводской","Без номера","Свой"],13,set_number)
	for i in 2:
		var x:=86+164*i
		var up:=button(p,"+",step_number.bind(i,1),Rect2(x,71,149,39))
		up.name="DigitUp%d"%i
		var b:=button(p,"",step_number.bind(i,1),Rect2(x,117,149,116))
		b.name="Digit%d"%i
		b.draw.connect(draw_digit.bind(b,i))
		digits.append(b)
		button(p,"−",step_number.bind(i,-1),Rect2(x,240,149,39))
	label(p,"Оформление",292)
	row(p,"plate",["Щит","Круг","Цифры"],324,set_plate)
	label(p,"Цвет цифр без фона",367)
	plate_inks=palette(p,401,number_ink)

func draw_symbol(b:Button,j:int):
	var id:=1+category*12+j
	b.draw_texture_rect_region(ATLAS,Rect2(7,-2,53,53),Rect2((id%8)*256,(id/8)*256,256,256),UI.PRIMARY if style[decal_names[zone]]==id else UI.TEXT)

func draw_digit(b:Button,i:int):
	var id:=40+(serial/10 if i==0 else serial%10)
	b.draw_texture_rect_region(ATLAS,Rect2(39,7,70,102),Rect2((id%8)*256,(id/8)*256,256,256),UI.PRIMARY if style.number>=2 else UI.SECONDARY)

func select(index:int,reframe:=true):
	var from_hood:=page==2 and zone==1
	page=index
	for i in 4:
		pages[i].visible=i==page
		UI.tab(tabs[i],i==page,18)
	refresh()
	if reframe and page>=2:focus_panel()
	elif from_hood:app._set_garage_angle("body")

func focus_panel():
	app._set_garage_angle("side")
	if page==2 and zone==1:
		app.world.orbit=-2.12
		app.world.height=5.15
		app.world.distance=10.4
		app.world.camera_target=Vector3(.12,.49,.43)
		app.world.orbit_offset=Vector2(1.38,-.16)
	else:
		app.world.orbit=PI-.535 if style.faces==2 and page==2 else -.535
		app.world.height=1.38
		app.world.distance=8.02
		app.world.camera_target=Vector3(0.,.42,0.)
		app.world.orbit_offset=Vector2(1.19,-.22)
	app.world._camera_pose()

func set_zone(index:int):
	zone=index
	category=maxi(0,style[decal_names[zone]]-1)/12
	refresh()
	focus_panel()

func set_category(index:int):
	category=index
	refresh()

func sticker(j:int):
	style[decal_names[zone]]=1+category*12+j
	style.bands|=1 if zone==0 else 2
	if zone==0:style.brand=1
	commit()

func remove_sticker():
	style[decal_names[zone]]=0
	commit()

func set_detail(i:int,field:String):
	style[decal_names[zone]+field]=[1,0,2][i] if field=="_size" else i
	commit()

func shift(i:int):
	style["side_y" if zone==0 else "hood_z"]=[1,0,2][i]
	commit()

func faces(i:int):
	style.faces=i
	commit()
	if i!=0:focus_panel()

func step_number(index:int,by:int):
	var tens:=serial/10
	var ones:=serial%10
	if index==0:tens=posmod(tens+by,10)
	else:ones=posmod(ones+by,10)
	serial=tens*10+ones
	set_number(2)

func set_number(i:int):
	style.number=serial+2 if i==2 else i
	if i==2:style.bands|=1
	commit()

func set_plate(i:int):
	style.plate=i
	set_number(2)

func number_ink(i:int):
	style.digit_ink=i
	style.plate=2
	set_number(2)

func toggle(i:int):
	match i:
		0:style.number=0 if style.number==1 else 1
		1:style.brand=1-style.brand
		2:style.bands^=1
		3:style.bands^=2
	commit()

func change(group:int,index:int):
	choice[group]=index
	if group==0 and index>0:style.bands=3
	commit()

func commit():
	if not app.settings.get("liveries") is Dictionary:app.settings.liveries={}
	app.settings.liveries[spec.id]=Style.pack(choice,style)
	app.set_paint(app.paint_index(spec.id),spec.id)
	refresh()

func clean():
	choice.x=0
	style=Style.unpack(0)
	style.brand=1
	style.bands=3
	style.number=1
	commit()

func edition():
	var kit:Array=EDITIONS[spec.id]
	style=Style.unpack(0)
	style.brand=1
	style.bands=3
	serial=kit[5]
	style.number=serial+2
	style.plate=1
	style.side=kit[3]
	style.hood=kit[4]
	style.side_ink={"pinnacle":0,"nord":0,"kerbside":9,"stratos":1,"volt":0}.get(spec.id,kit[2])
	style.hood_ink=1 if spec.id in ["nord","volt","kerbside","tempest"] else 0
	choice=Vector4i(kit[1],kit[2],0,1)
	commit()
	focus_panel()

func restore():
	var saved:Array=app.style_original[spec.id]
	if not app.settings.get("liveries") is Dictionary:app.settings.liveries={}
	app.settings.liveries[spec.id]=saved[1]
	app.set_paint(saved[0],spec.id)
	app.show_screen("garage")

func reset():
	if app.settings.get("liveries") is Dictionary:app.settings.liveries.erase(spec.id)
	app.set_paint(0,spec.id)
	app.show_screen("garage")

func _swatch(list:Array,chosen:int,enabled:=true):
	for i in list.size():
		var b:Button=list[i]
		b.disabled=not enabled
		for state in ["normal","hover","pressed","focus","disabled"]:
			var color:=Color(Style.INKS[i])
			if b.disabled:color=color.lerp(UI.PANEL,.62)
			var active:=i==chosen
			var edge:=UI.TEXT if state in ["hover","focus"] else UI.PRIMARY if active else Color("9399a1")
			var face:=UI.box(color,edge,18,3 if active or state=="focus" else 1)
			if state=="focus":face.draw_center=false
			face.set_content_margin_all(0)
			b.add_theme_stylebox_override(state,face)

func _mark(key:String,index:int,enabled:=true):
	for i in controls[key].size():
		var b:Button=controls[key][i]
		b.disabled=not enabled
		UI.segment(b,enabled and i==index)
		if b.disabled:b.add_theme_stylebox_override("disabled",UI.box(UI.PANEL,UI.LINE,9))

func refresh():
	var states:=[style.number==0,style.brand==0,not (style.bands&1),not (style.bands&2)]
	var available:=[true,spec.id in BRANDED and not style.side,not style.side and style.number<2 and choice.x==0,not style.hood and choice.x==0 and spec.id not in ["nord","pinnacle"]]
	for i in 4:
		var b:Button=toggles[i]
		b.disabled=not available[i]
		b.text=str(b.accessibility_name)+"   "+("✓" if states[i] else "—")
		if i==0 and style.number>=2:b.text="Номер   %02d"%serial
		if b.disabled:
			b.text=str(b.accessibility_name)+"   ·   "+("нет" if (i==1 and spec.id not in BRANDED) or (i==3 and spec.id in ["nord","pinnacle"]) else "замена")
			var skin:=UI.box(UI.PANEL,UI.LINE,9)
			skin.set_content_margin_all(4)
			b.add_theme_stylebox_override("disabled",skin)
		UI.segment(b,states[i])
	status.text="Свой рисунок заменяет заводской на этом участке." if choice.x or style.hood or style.side or style.number>=2 else "Выбери, что оставить на машине."
	for i in groups[0].size():
		var b:Button=groups[0][i]
		UI.segment(b,choice.x==i)
		for state in ["normal","hover","pressed","focus"]:
			var face:=b.get_theme_stylebox(state).duplicate() as StyleBoxFlat
			face.content_margin_left=58
			face.content_margin_top=0
			face.content_margin_bottom=0
			b.add_theme_stylebox_override(state,face)
		b.queue_redraw()
	_mark("coat",choice.z)
	_mark("width",choice.w,choice.x!=0)
	_swatch(groups[1],choice.y,choice.x!=0)
	_mark("zone",zone)
	_mark("category",category)
	var key:String=decal_names[zone]
	var symbol:int=style[key]
	for i in symbols.size():
		var idx:=1+category*12+i
		symbols[i].tooltip_text=Style.SYMBOLS[idx]
		symbols[i].accessibility_name=Style.SYMBOLS[idx]
		UI.segment(symbols[i],symbol==idx)
		symbols[i].queue_redraw()
	caption.text=Style.SYMBOLS[symbol]
	pages[2].get_node("RemoveSticker").disabled=symbol==0
	_swatch(swatches,style[key+"_ink"])
	_mark("size",[1,0,2].find(style[key+"_size"]))
	for i in 3:controls.shift[i].text=(["Ниже","Центр","Выше"] if zone==0 else ["К стеклу","Центр","К носу"])[i]
	_mark("shift",[1,0,2].find(style.side_y if zone==0 else style.hood_z))
	_mark("faces",style.faces,zone==0)
	_mark("number",mini(style.number,2))
	_mark("plate",style.plate if style.number>=2 else -1)
	_swatch(plate_inks,style.digit_ink)
	for b in digits:b.queue_redraw()

func _pattern(b:Button,id:int):
	var color:=UI.PRIMARY if choice.x==id else UI.SECONDARY
	b.draw_set_transform(Vector2(13,8),0.,Vector2.ONE)
	match id:
		0:b.draw_line(Vector2(5,9),Vector2(29,9),color,2.,true)
		1,2,3,7,10:
			for j in (3 if id in [3,7] else 2):
				var x:=4+j*(17 if id==10 else 9)
				var offset:=5 if id==3 else 0
				b.draw_line(Vector2(x+offset+5,0),Vector2(x+offset-3,18-j*offset),color,3. if id in [3,7] or (id==2 and j==1) else 6.,true)
		4:
			for j in 8:
				b.draw_rect(Rect2((j%4)*8,9*(j/4),8,9),color if (j%4+j/4)%2==0 else UI.LINE)
		5,6:
			b.draw_rect(Rect2(1,3,33,8),color)
			b.draw_rect(Rect2(1,13,33 if id==5 else 17,3),color)
		8,11:b.draw_polyline(PackedVector2Array([Vector2(1,16),Vector2(11,2),Vector2(21,14),Vector2(29,6),Vector2(36,16)]),color,3.,true)
		9:b.draw_polyline(PackedVector2Array([Vector2(1,11),Vector2(12,11),Vector2(15,17),Vector2(21,2),Vector2(24,11),Vector2(35,11)]),color,2.,true)
		12:
			for j in 4:b.draw_rect(Rect2(j*9,2,6,14),color)
		13:b.draw_colored_polygon(PackedVector2Array([Vector2(0,16),Vector2(12,6),Vector2(37,3)]),color)
	b.draw_set_transform(Vector2.ZERO,0.,Vector2.ONE)
