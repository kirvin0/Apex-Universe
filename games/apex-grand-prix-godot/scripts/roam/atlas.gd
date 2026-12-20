extends Control
## One projection for the planning page, the pause atlas and the live navigator.
const Guide=preload("res://scripts/roam/navigator.gd")
const Jobs=preload("res://scripts/roam/jobs.gd")
const UI=preload("res://scripts/presentation/ui.gd")
const ORANGE=Color("ffb55e")
const BLUE=Color("5ae7f7")
const INK=Color("0a141bee")
const BASE=Color("0a121a")
const PALE=Color("dbe6ee")
const GLOW=Color("c6fa48")
const MARKS:={"factory":[-23,-40],"skid":[50,41],"pass":[-76,-36],"grove":[46,-39],"strip":[-44,-39],
	"pit":[33,-37],"highway":[61,0],"works":[10,39],"fen":[0,-37],"summit":[72,2],"lake":[50,-8],"fuel":[50,1]}
signal visit(id:String)
signal changed
var nav:Guide
var small:=false
var interactive:=true
var pick:Dictionary={}
var down:=Vector2.ZERO
var grabbed:=false
var dragging:=false
var hover:=""
var missions:=false
var elevation:=INF
var pilot:=false
var rate:=0.
var _placed:=Vector2.ZERO
var _pointer:=0.
var _clock:=0.
var pad_pointer:=Vector2.INF

func setup(guide:Guide,mini:=false,driving:=false):
	nav=guide
	small=mini
	pilot=driving
	clip_contents=true
	mouse_filter=Control.MOUSE_FILTER_IGNORE if mini else Control.MOUSE_FILTER_STOP
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if not mini:
		mouse_default_cursor_shape=Control.CURSOR_DRAG
		mouse_exited.connect(func():
			if hover!="":
				hover=""
				queue_redraw())
	queue_redraw()

func refresh(dt:float,v:float):
	if not visible:return
	# North stays up, the needle points in the actual direction of travel.
	_clock+=dt
	if _clock<.0333:return
	_clock=0.
	_placed=nav.driver
	_pointer=nav.bearing
	rate=lerpf(rate,smoothstep(12.,57.,v),minf(dt*3.,1.))
	queue_redraw()

func scale_m()->float:
	if small:return lerpf(.51,.265,rate)
	return minf(size.x,size.y)*nav.zoom/4096.

func to_ui(p:Vector2)->Vector2:
	return (p-(_placed if small else nav.focus))*scale_m()+size*.5

func world(point:Vector2)->Vector2:
	return nav.focus+(point-size*.5)/scale_m()

func confine():
	var margin:Vector2=(Vector2.ONE*2048.-size*.5/scale_m()).max(Vector2.ZERO)
	nav.focus=nav.focus.clamp(-margin,margin)
	queue_redraw()

func zoom(factor:float,local:Vector2=Vector2.INF):
	if not local.is_finite():local=size*.5
	var at:=world(local)
	nav.zoom=clampf(nav.zoom*factor,1.,7.5)
	nav.focus+=at-world(local)
	confine()

func centre(on_driver:bool):
	nav.zoom=2.65 if on_driver else 1.
	nav.focus=nav.driver if on_driver else Vector2.ZERO
	confine()

func _hit(p:Vector2)->String:
	var nearest:=""
	var closest:=34.
	for k in pick:
		if pick[k].has_point(p):return k
		var distance:=to_ui(nav.start_point(k)).distance_to(p)
		if distance<closest:
			closest=distance
			nearest=k
	return nearest

func pad_motion(aim:Vector2,lens:float,dt:float):
	if small or not interactive:return
	if not pad_pointer.is_finite():pad_pointer=size*.5
	var at:=pad_pointer+aim*minf(size.x,size.y)*dt*.98
	pad_pointer=at.clamp(Vector2.ONE*21.,size-Vector2.ONE*21.)
	if lens!=0.:zoom(exp(-lens*dt*1.65),pad_pointer)
	if at!=pad_pointer:
		nav.focus+=(at-pad_pointer)/scale_m()
		confine()
	hover=_hit(pad_pointer)
	queue_redraw()

func pad_select():
	if small or not interactive:return
	if not pad_pointer.is_finite():pad_pointer=size*.5
	var id:=_hit(pad_pointer)
	if not id.is_empty():visit.emit(id)
	else:
		var p:=world(pad_pointer)
		if p.abs().x<=2000. and p.abs().y<=2000.:pin(p)
	queue_redraw()

func _gui_input(event:InputEvent):
	if not interactive or small:return
	if event is InputEventMouse and pad_pointer.is_finite():
		pad_pointer=Vector2.INF
		hover=""
		queue_redraw()
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom(1.27 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1./1.27,event.position)
			accept_event()
		elif event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
			pin(Vector2.INF)
			accept_event()
		elif event.button_index==MOUSE_BUTTON_LEFT:
			if event.pressed:
				down=event.position
				grabbed=true
				dragging=false
			elif grabbed:
				grabbed=false
				if dragging:
					dragging=false
				else:
					var item:=_hit(event.position)
					if not item.is_empty() and not event.shift_pressed:visit.emit(item)
					else:
						var p:=world(event.position)
						if absf(p.x)<=2000. and absf(p.y)<=2000.:pin(p)
			accept_event()
	if event is InputEventMouseMotion:
		if grabbed and (event.button_mask&MOUSE_BUTTON_MASK_LEFT):
			if event.position.distance_to(down)>4.:dragging=true
			if dragging:
				nav.focus-=event.relative/scale_m()
				confine()
				accept_event()
		else:
			var id:=_hit(event.position)
			if id!=hover:
				hover=id
				mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if id!="" else Control.CURSOR_DRAG
				queue_redraw()

func pin(p:Vector2):
	nav.navigate(p,nav.driver if pilot else nav.start_point(),elevation)
	changed.emit()
	queue_redraw()

func _label(text:String,centre_at:Vector2,pt:int,ink:Color,font:Font)->Vector2:
	var s:=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt)
	var at:=centre_at+Vector2(-s.x*.5,font.get_ascent(pt)-s.y*.5)
	draw_string(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,ink)
	return s

func _marker(where:Vector2,shade:Color,hot:bool,shape:String):
	var radius:=14. if hot else 10.
	if hot:
		draw_circle(where,radius+11.,Color(shade,.17))
		draw_arc(where,radius+7.,0.,TAU,32,Color(shade,.74),1.25,true)
	if shape=="job":
		var diamond:=PackedVector2Array([where+Vector2.UP*(radius+3.),where+Vector2.RIGHT*(radius+3.),where+Vector2.DOWN*(radius+3.),where+Vector2.LEFT*(radius+3.)])
		draw_colored_polygon(diamond,shade)
		draw_circle(where,4.2,INK,true,-1.,true)
		return
	draw_circle(where,radius+2.,INK,true,-1,true)
	draw_circle(where,radius,shade,true,-1,true)
	draw_circle(where,radius*.51,INK,true,-1,true)
	if hot:draw_circle(where,radius*.25,shade,true,-1,true)

func _place(key:String,job_id:String):
	var is_job:=job_id!=""
	var where:=to_ui(nav.start_point(key))
	if not Rect2(Vector2.ZERO,size).grow(60.).has_point(where):return
	var selected:=nav.job==job_id if is_job else key==nav.chosen and not missions
	var color:=GLOW if selected or key==hover else (ORANGE if is_job else Color("f1f5f4"))
	var title:String=Jobs.TITLE[job_id] if is_job else nav.sites[key].name
	var pt:=20 if selected else 18
	var font:=UI.font(750 if selected else 625)
	var w:=font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
	var offset:Array=MARKS[key]
	var delta:=Vector2(offset[0],offset[1])
	if absf(delta.y)<24.:delta.x=signf(delta.x)*(w*.5+35.)
	if is_job:
		match key:
			"factory":delta=Vector2(-66.,-49.)
			"pit":delta=Vector2(12.,-48.)
			"strip":delta=Vector2(-41.,-49.)
			"grove":delta=Vector2(85.,-43.)
	var extent:=Vector2(w*.5+12.,18.)
	var c:=(where+delta).clamp(extent+Vector2.ONE*7.,size-extent-Vector2.ONE*7.)
	var box:=Rect2(c-extent,extent*2.)
	if box.grow(6.).has_point(where):
		c.y=where.y+43. if where.y<size.y*.5 else where.y-43.
		box.position=c-extent
	pick[key]=box
	var selected_color:=color if selected else INK
	var bg:=UI.box(selected_color,Color(INK,.34) if selected else Color(color,.25),7)
	draw_style_box(bg,box)
	_label(title,c,pt,BASE if selected else color,font)
	_marker(where,color,selected,"job" if is_job else "spot")

func _line(curve:PackedVector2Array,tone:Color,w:float):
	if curve.size()<=1:return
	var pts:=PackedVector2Array()
	pts.resize(curve.size())
	var origin:=to_ui(Vector2.ZERO)
	var m:=scale_m()
	for i in curve.size():pts[i]=origin+curve[i]*m
	draw_polyline(pts,Color("03101aed"),w+3.,true)
	draw_polyline(pts,tone,w,true)

func _pin(p:Vector2,tint:Color):
	var point:=to_ui(p)
	var edge:=point-size*.5
	var f:float=maxf(absf(edge.x)/(size.x*.5-23.),absf(edge.y)/(size.y*.5-23.))
	if f>1.:
		if small:
			var d:=edge.normalized()
			point=size*.5+edge/f
			draw_circle(point,14.,BASE,true,-1,true)
			draw_colored_polygon(PackedVector2Array([point+d*10.,point-d*6.+d.orthogonal()*7.,point-d*6.-d.orthogonal()*7.]),tint)
		return
	draw_circle(point,9,BASE,true,-1,true)
	draw_circle(point,6,tint,true,-1,true)
	draw_arc(point,14,0,TAU,32,tint,3.,true)
	for i in 4:
		var dir:=Vector2.UP.rotated(i*PI*.5)
		draw_line(point+dir*11.,point+dir*20.,tint,2.,true)

func _route():
	if not nav.event_course.is_empty():
		var start:int=nav.event_sample
		var end:int=nav.event_course.size()-4
		if small:end=mini(end,start+70)
		_line(nav.event_course.slice(start,end),ORANGE,4.)
	if nav.event_line:_line(nav.event_line.remaining(),ORANGE,4.)
	for p in nav.event_marks:_pin(p,ORANGE)
	if nav.found:_line(nav.trail,Color("63edc7"),2.9)
	if nav.pin.is_finite():
		var trail:=nav.remaining()
		_line(trail,BLUE,5. if not small else 3.8)
		if not trail.is_empty():
			var first:=nav.driver if pilot else nav.start_point()
			if first.distance_to(trail[0])>12.:draw_dashed_line(to_ui(first),to_ui(trail[0]),BLUE,2.,5.)
			if nav.pin.distance_to(trail[-1])>9.:draw_dashed_line(to_ui(trail[-1]),to_ui(nav.pin),BLUE,2.,5.)
	if nav.marker.is_finite():
		var point:=to_ui(nav.marker)
		var radius:float=nav.atlas.points[nav.target][2]*scale_m()
		draw_circle(point,radius,Color(ORANGE,.26),true,-1.,true)
		draw_arc(point,radius,0.,TAU,44,ORANGE,2.,true)
		_pin(nav.marker,ORANGE)
	if nav.pin.is_finite():_pin(nav.pin,BLUE)

func _arrow(location:Vector2,yaw:float):
	var centre_at:=to_ui(location)
	draw_circle(centre_at,17.,Color("051118ee"),true,-1,true)
	draw_arc(centre_at,17.,0,TAU,32,Color("ffffffb0"),1.,true)
	var points:=PackedVector2Array()
	for p in [Vector2(0,-14),Vector2(-10,11),Vector2(0,6),Vector2(10,11)]:
		points.append(centre_at+p.rotated(yaw))
	draw_colored_polygon(points,GLOW)

func _draw():
	if not nav:return
	pick.clear()
	draw_rect(Rect2(Vector2.ZERO,size),BASE)
	var origin:=to_ui(-Vector2.ONE*2048.)
	var paper_rect:=Rect2(origin,Vector2.ONE*4096.*scale_m())
	if nav.paper:draw_texture_rect(nav.paper,paper_rect,false)
	if not small:
		draw_rect(paper_rect,Color("09202b31"))
		for i in range(-4,5):
			var a:=to_ui(Vector2(i*500,0))
			var b:=to_ui(Vector2(0,i*500))
			draw_line(Vector2(a.x,0),Vector2(a.x,size.y),Color("f7fbff14"),1.)
			draw_line(Vector2(0,b.y),Vector2(size.x,b.y),Color("f7fbff14"),1.)
		for place in nav.sites:
			var task:=""
			if missions:
				task=str(Jobs.SITE.find_key(place)) if place in Jobs.SITE.values() else ""
				if task=="":continue
			_place(place,task)
	_route()
	for friend in nav.friends.values():
		var p:Vector2=to_ui(friend.at)
		if small:
			var offset:=p-size*.5
			if offset.length()<24.:
				if offset.length()<.1:offset=Vector2.UP
				p=size*.5+offset.normalized()*24.
			p=p.clamp(Vector2.ONE*11.,size-Vector2.ONE*11.)
		if not Rect2(Vector2.ZERO,size).has_point(p):continue
		draw_circle(p,11.,Color("09141e"),true,-1,true)
		draw_circle(p,7.,Color("54d7ff"),true,-1,true)
		if not small:
			var title:Vector2=(p+Vector2(0,-29)).clamp(Vector2(102,20),size-Vector2(101,20))
			var font:=UI.font(695)
			var width:=font.get_string_size(friend.name,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+24.
			draw_rect(Rect2(title-Vector2(.5*width,17.),Vector2(width,34.)),Color("061221e8"))
			_label(friend.name,title,18,Color("92e6ff"),font)
	if pilot and nav.driver.is_finite():
		_arrow(_placed if small else nav.driver,_pointer if small else nav.bearing)
	if small:
		draw_rect(Rect2(Vector2.ZERO,size),Color("c8f2ff49"),false,2.)
		draw_circle(Vector2(23,23),14,INK)
		_label("С",Vector2(23,22),17,PALE,UI.font(760))
	elif pad_pointer.is_finite() and interactive:
		var ink:=GLOW if hover!="" else Color.WHITE
		draw_arc(pad_pointer,14.,0.,TAU,32,INK,6.,true)
		draw_arc(pad_pointer,14.,0.,TAU,32,ink,2.4,true)
		draw_circle(pad_pointer,3.8,INK)
		draw_circle(pad_pointer,2.,ink)
