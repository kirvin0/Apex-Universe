extends RefCounted
## Twin displays share one refresh and one time series of actual electrical power.
const UI=preload("res://scripts/presentation/ui.gd")
const Dash=preload("res://scripts/presentation/cockpit_dashboard.gd")
const TURQUOISE=Color("4bede2")
const GREEN=Color("70ffad")
const LABEL=Color("a7c7d3")
const COUNT=96
var history:=PackedFloat32Array()
var motor:=NAN
var inverter:=NAN

func sample(r: Dictionary,thermal) -> void:
	motor=Dash.number(thermal,"motor",NAN) if thermal is Dictionary else NAN
	inverter=Dash.number(thermal,"inverter",NAN) if thermal is Dictionary else NAN
	if history.size()>=COUNT:history.remove_at(0)
	history.append(r.draw-r.regen)

func _label(canvas: Node2D,p: Vector2,width: int,value: String,size: int,color: Color) -> void:
	canvas.draw_string(UI.font(600),p,value,HORIZONTAL_ALIGNMENT_CENTER,width,size,color)

func paint(canvas: Node2D,r: Dictionary) -> void:
	canvas.draw_rect(Rect2(0,0,1024,231),Color("06141b"))
	var center:=Vector2(256,112)
	var arc_end: float=TAU*clampf(r.charge/100,0,1)
	canvas.draw_arc(center,75,-PI/2,1.5*PI,80,Color("193842"),4,true)
	canvas.draw_arc(center,75,-PI/2,arc_end-PI/2,80,TURQUOISE,5,true)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(258,56),Vector2(236,94),Vector2(254,94),
		Vector2(248,118),Vector2(276,82),Vector2(260,82),Vector2(267,56)]),TURQUOISE)
	_label(canvas,Vector2(176,157),160,"%.0f%%"%r.charge,34,Color.WHITE)
	for i in 4:
		var x:=9 if i%2==0 else 341
		var y:=49 if i<2 else 148
		var temp: float=[motor,inverter,r.pack,r.brakes][i]
		_label(canvas,Vector2(x,y),162,["МОТОР","ИНВЕРТОР","БАТАРЕЯ","ТОРМОЗА"][i],19,LABEL)
		_label(canvas,Vector2(x,y+38),162,Dash.temperature(temp),28,Color("ff9454") if temp>[145,110,53,690][i] else TURQUOISE)
	var scale:=maxf(1.,r.limit)
	_label(canvas,Vector2(530,36),459,"ТЯГА   %.0f кВт      ВОЗВРАТ   %.0f кВт"%[r.draw,r.regen],22,Color.WHITE)
	for i in 5:
		var y:=57+i*32
		canvas.draw_line(Vector2(541,y),Vector2(994,y),Color("2b555c") if i==3 else Color("123039"),2.)
	var prev:=Vector2.ZERO
	for i in history.size():
		var p:=Vector2(994-453.*(history.size()-i-1)/(COUNT-1),153-clampf(history[i]/scale,-.45,1.)*96.)
		var color:=TURQUOISE if history[i]>=0 else GREEN
		canvas.draw_line(Vector2(p.x,153),p,Color(color,.17),4.8)
		if i:canvas.draw_line(prev,p,color,3.,true)
		prev=p
	if not history.is_empty():canvas.draw_circle(prev,4.8,Color.WHITE)
	_label(canvas,Vector2(532,217),467,"ДОСТУПНАЯ МОЩНОСТЬ   %.0f кВт"%r.limit,18,LABEL)
