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
	UI.place(self,app.body,Rect2(1377,114,485,632))
	UI.plate(self,Rect2(0,0,485,632),Color("101620f5"))
	app._menu_text(self,"Внешний вид",Rect2(28,16,430,45),32,UI.WHITE,720)
	app._garage_paints(spec,self,29,71)
	title("ВИНИЛ",163)
	options(0,Style.PATTERNS,193,2)
	title("ЦВЕТ ВИНИЛА",333)
	for i in Style.INKS.size():
		var b:=Button.new()
		b.name="Ink%d"%i
		b.accessibility_name="Цвет винила "+str(i+1)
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
	app._menu_text(self,caption,Rect2(29,y,422,24),16,UI.GOLD,640)

func options(group:int,names:Array,y:int,columns:int):
	var w:=435./columns
	for i in names.size():
		var b:Button=app._menu_button(names[i],change.bind(group,i))
		b.add_theme_font_size_override("font_size",18)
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
				continue
			for state in ["normal","hover","pressed","focus","disabled"]:
				var color:=Color(Style.INKS[i])
				if b.disabled:color=color.darkened(.65)
				var edge:=UI.WHITE if state in ["hover","focus"] else UI.ACCENT if active else Color("556375")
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

func reset():
	if app.settings.get("liveries") is Dictionary:app.settings.liveries.erase(spec.id)
	app.set_paint(0,spec.id)
	app.show_screen("garage")
