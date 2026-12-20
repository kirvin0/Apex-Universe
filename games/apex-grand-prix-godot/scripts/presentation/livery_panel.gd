extends Control
const UI=preload("res://scripts/presentation/ui.gd")
const Style=preload("res://scripts/presentation/livery.gd")
var app
var spec:Dictionary
var choice:Vector4i
var groups:=[[],[],[],[]]

func build(owner_app,car:Dictionary):
	app=owner_app
	spec=car
	choice=Style.decode(Style.read(app.settings,spec.id))
	name="LiveryPanel"
	if not app.style_original.has(spec.id):
		app.style_original[spec.id]=[app.paint_index(spec.id),Style.read(app.settings,spec.id)]
	UI.place(self,app.body,Rect2(1377,114,485,632))
	UI.plate(self,Rect2(0,0,485,632),UI.SHEET,Color.TRANSPARENT,18)
	app._menu_text(self,"Внешний вид",Rect2(28,16,270,45),29,UI.TEXT,720)
	var undo:Button=app._menu_button("К исходному",restore)
	undo.name="RestoreLook"
	undo.tooltip_text="Вернуть оформление, с которым ты открыл редактор"
	undo.add_theme_font_size_override("font_size",16)
	UI.place(undo,self,Rect2(307,15,148,42))
	app._garage_paints(spec,self,29,71)
	title("ВИНИЛ",163)
	options(0,Style.PATTERNS,193,2)
	title("ЦВЕТ ВИНИЛА",333)
	for i in Style.INKS.size():
		var b:=Button.new()
		b.name="Ink%d"%i
		b.accessibility_name=["Белый","Графит","Серебро","Янтарь","Оранжевый","Малиновый","Сиреневый","Синий","Бирюзовый","Лайм"][i]
		b.tooltip_text=b.accessibility_name
		b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		b.pressed.connect(change.bind(1,i))
		UI.place(b,self,Rect2(29+i*43,364,36,32))
		groups[1].append(b)
	title("ШИРИНА РИСУНКА",409)
	options(3,Style.SIZES,438,3)
	title("ПОКРЫТИЕ КУЗОВА",489)
	options(2,Style.COATS,518,3)
	UI.place(app._menu_button("Сбросить",reset),self,Rect2(29,573,179,44))
	UI.place(app._menu_button("Готово",app._toggle_design,true),self,Rect2(218,573,238,44))
	refresh()
	groups[0][choice.x].grab_focus()

func title(caption:String,y:int):
	app._menu_text(self,caption,Rect2(29,y,422,24),16,UI.PRIMARY,640)

func options(group:int,names:Array,y:int,columns:int):
	var w:=435./columns
	for i in names.size():
		var b:Button=app._menu_button(names[i],change.bind(group,i))
		b.add_theme_font_size_override("font_size",17)
		if group==0:
			b.alignment=HORIZONTAL_ALIGNMENT_LEFT
			b.accessibility_name=names[i]
			b.draw.connect(_pattern.bind(b,i))
		UI.place(b,self,Rect2(29+w*(i%columns),y+46*int(i/columns),w-8,40))
		groups[group].append(b)

func refresh():
	for group in groups.size():
		for i in groups[group].size():
			var b:Button=groups[group][i]
			var active:bool=choice[group]==i
			b.disabled=choice.x==0 and group in [1,3]
			if group!=1:
				UI.segment(b,active)
				if group==0:
					for state in ["normal","hover","pressed","focus"]:
						var face:=b.get_theme_stylebox(state).duplicate() as StyleBoxFlat
						face.content_margin_left=62
						b.add_theme_stylebox_override(state,face)
				continue
			for state in ["normal","hover","pressed","focus","disabled"]:
				var color:=Color(Style.INKS[i])
				if b.disabled:color=color.lerp(UI.PANEL,.62)
				var edge:=UI.TEXT if state in ["hover","focus"] else UI.PRIMARY if active else Color("556375")
				var face:=UI.box(color,edge,5,3 if active or state=="focus" else 1)
				if state=="focus":face.draw_center=false
				face.set_content_margin_all(0)
				b.add_theme_stylebox_override(state,face)

func change(group:int,index:int):
	choice[group]=index
	if not app.settings.get("liveries") is Dictionary:app.settings.liveries={}
	app.settings.liveries[spec.id]=Style.encode(choice.x,choice.y,choice.z,choice.w)
	app.set_paint(app.paint_index(spec.id),spec.id)
	refresh()

func restore():
	var saved:Array=app.style_original[spec.id]
	if not app.settings.get("liveries") is Dictionary:app.settings.liveries={}
	app.settings.liveries[spec.id]=saved[1]
	app.set_paint(saved[0],spec.id)
	app.show_screen("garage")

func _pattern(b:Button,id:int):
	var color:=UI.PRIMARY if choice.x==id else UI.SECONDARY
	b.draw_set_transform(Vector2(15,10),0,Vector2.ONE)
	match id:
		0:b.draw_line(Vector2(5,9),Vector2(29,9),color,2.,true)
		1,2,3:
			for j in (3 if id==3 else 2):
				var x:=4+j*9
				var offset:=5 if id==3 else 0
				b.draw_line(Vector2(x+offset+5,0),Vector2(x+offset-3,20-j*offset),color,3. if id==3 or (id==2 and j==1) else 7.,true)
		4:
			for j in 8:
				b.draw_rect(Rect2((j%4)*8,9*(j/4),8,9),color if (j%4+j/4)%2==0 else UI.LINE)
		5:
			b.draw_rect(Rect2(1,3,33,8),color)
			b.draw_rect(Rect2(1,13,33,3),color)
	b.draw_set_transform(Vector2.ZERO,0.,Vector2.ONE)

func reset():
	if app.settings.get("liveries") is Dictionary:app.settings.liveries.erase(spec.id)
	app.set_paint(0,spec.id)
	app.show_screen("garage")
