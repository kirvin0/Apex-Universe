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
	canvas.draw_rect(Rect2(0,0,1024,231),Color("041117"))
	var center:=Vector2(256,112)
	var arc_end: float=TAU*clampf(r.charge/100,0,1)
	var charge_color:=TURQUOISE if r.charge>=15 else Color("ff9952")
	canvas.draw_arc(center,79,-PI/2,1.5*PI,80,Color("193842"),8,true)
	if arc_end>0:
		canvas.draw_arc(center,79,-PI/2,arc_end-PI/2,80,charge_color,6,true)
	for j in 24:
		var v:=Vector2.UP.rotated(TAU*j/24.)
		canvas.draw_line(center+v*87,center+v*(94 if j%6==0 else 90),Color("537681"),2.)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(258,56),Vector2(236,94),Vector2(254,94),
		Vector2(248,118),Vector2(276,82),Vector2(260,82),Vector2(267,56)]),charge_color)
	_label(canvas,Vector2(176,157),160,"%.0f%%"%r.charge,34,Color.WHITE)
	for i in 4:
		var x:=6 if i%2==0 else 344
		var y:=49 if i<2 else 148
		var temp: float=[motor,inverter,r.pack,r.brakes][i]
		_label(canvas,Vector2(x,y),162,["МОТОР","ИНВЕРТОР","БАТАРЕЯ","ТОРМОЗА"][i],21,LABEL)
		_label(canvas,Vector2(x,y+38),162,Dash.temperature(temp),32,Color("ff9454") if temp>[145,110,53,690][i] else TURQUOISE)
	for x in [31,369]:
		canvas.draw_line(Vector2(x,111),Vector2(x+112,111),Color("27444d"),2.)
	_power_plot(canvas,r)

func _power_plot(canvas: Node2D,r: Dictionary) -> void:
	# Leave room for regeneration even at a very low battery limit.
	# Scale the complete trace together, including samples before derating.
	var scale:=maxf(1.,r.limit)
	for value in history:
		scale=maxf(scale,maxf(value,-value*2.))
	_label(canvas,Vector2(521,31),235,"ТЯГА   %.0f кВт"%r.draw,22,TURQUOISE)
	_label(canvas,Vector2(757,31),245,"ВОЗВРАТ   %.0f кВт"%r.regen,22,GREEN)
	const ZERO=142.
	for i in 5:
		var y:=54+i*22
		canvas.draw_line(Vector2(541,y),Vector2(994,y),Color("426974") if i==4 else Color("15333d"),2.)
	for i in 6:
		var x:=541.+453.*i/5.
		canvas.draw_line(Vector2(x,54),Vector2(x,186),Color("15333d"),1.)
	canvas.draw_line(Vector2(541,186),Vector2(994,186),Color("15333d"),2.)
	var prev:=Vector2.ZERO
	for i in history.size():
		var p:=Vector2(994-453.*(history.size()-i-1)/(COUNT-1),ZERO-history[i]/scale*88.)
		var color:=TURQUOISE if history[i]>=0 else GREEN
		if absf(p.y-ZERO)>.5:canvas.draw_line(Vector2(p.x,ZERO),p,Color(color,.17),4.8)
		if i:
			if (prev.y-ZERO)*(p.y-ZERO)<0.:
				var crossing:=prev.lerp(p,(ZERO-prev.y)/(p.y-prev.y))
				canvas.draw_line(prev,crossing,GREEN if prev.y>ZERO else TURQUOISE,3.,true)
				prev=crossing
			canvas.draw_line(prev,p,color,3.,true)
		prev=p
	if not history.is_empty():canvas.draw_circle(prev,4.8,Color.WHITE)
	_label(canvas,Vector2(532,215),467,"ДОСТУПНАЯ МОЩНОСТЬ   %.0f кВт"%r.limit,20,LABEL)
