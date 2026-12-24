extends Control
## One projection for the planning page, the pause atlas and the live navigator.
const Guide=preload("res://scripts/roam/navigator.gd")
const Jobs=preload("res://scripts/roam/jobs.gd")
const UI=preload("res://scripts/presentation/ui.gd")
const ORANGE=Color("ffb55e")
const BLUE=Color("83c3ff")
const MAP_BLUE=Color("3564ff")
const MINI_PAPER=preload("res://scripts/roam/navigator_paper.gdshader")
const MINI_AMBER=Color("ffc17d")
const SMALL_LANES={"dual":6.2,"circle":4.3,"link":4.3,"country":4.3,"alpine":4.1,"factory":3.5,
	"trail":2.4,"runway":14.,"taxi":3.,"drift":5.3}
var relief:TextureRect
var road_sections:Array[Dictionary]=[]

const INK=Color("0a141bee")
const BASE=Color("eef1f7")
const PALE=Color("dbe6ee")
const GLOW=UI.PRIMARY
const TrackMap=preload("res://scripts/presentation/track_map.gd")
const MiniCamera=preload("res://scripts/presentation/minimap_camera.gd")
var lens:=MiniCamera.new()
const MARKS:={"factory":[45,-46],"skid":[50,41],"pass":[-76,-36],"grove":[46,-39],"strip":[-44,-39],
	"pit":[33,-37],"highway":[61,0],"works":[10,39],"fen":[0,-37],"summit":[72,2],"lake":[50,-8],"fuel":[50,1]}
signal visit(id:String)
signal changed
var nav:Guide
var small:=false
var interactive:=true
var pick:Dictionary={}
const Stops=preload("res://scripts/roam/roadside.gd")
var amenities:Dictionary={}
var down:=Vector2.ZERO
var grabbed:=false
var dragging:=false
var hover:=""
var missions:=false
var elevation:=INF
var pilot:=false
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
	if mini:
		_prepare_roads()
	else:
		mouse_default_cursor_shape=Control.CURSOR_DRAG
		mouse_exited.connect(func():
			if hover!="":
				hover=""
				queue_redraw())
	queue_redraw()

func _prepare_roads():
	# One small, filtered crop of the existing atlas, no second viewport or terrain.
	if not relief:
		relief=TextureRect.new()
		relief.mouse_filter=Control.MOUSE_FILTER_IGNORE
		relief.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		relief.texture_repeat=CanvasItem.TEXTURE_REPEAT_DISABLED
		relief.show_behind_parent=true
		var shader:=ShaderMaterial.new()
		shader.shader=MINI_PAPER
		relief.material=shader
		add_child(relief)
		relief.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	relief.texture=nav.paper
	road_sections.clear()
	for road in nav.atlas.roads:
		if not road.visible:continue
		var tint:=Color("adbecb")
		match road.kind:
			"trail":tint=Color("b19d83")
			"taxi","runway":tint=Color("738596")
			"dual":tint=Color("c9d6dd")
		_cache_road(road.points,2,SMALL_LANES.get(road.kind,3.8),tint,0)
	for deck in nav.atlas.decks:_cache_road(deck.guide,4,5.4,Color("c5d2dc"),1)
	for bore in nav.atlas.tunnels:_cache_road(bore.guide,4,3.5,Color("a7bcca"),2)

func _cache_road(raw:Array,stride:int,width:float,tone:Color,kind:int):
	# Short sections share endpoints. Cull in metres before submitting vertices.
	var pts:=PackedVector2Array()
	var bounds:=Rect2()
	for i in range(0,raw.size(),stride):
		var at:=Vector2(raw[i],raw[i+int(stride/2)])
		if pts.is_empty():bounds=Rect2(at,Vector2.ZERO)
		bounds=bounds.expand(at)
		pts.append(at)
		if pts.size()>=36 or i+stride>=raw.size():
			if pts.size()>1:
				road_sections.append({"pts":pts,"rect":bounds.grow(1.),"width":width,"tone":tone,"kind":kind})
			pts=PackedVector2Array([at])
			bounds=Rect2(at,Vector2.ZERO)

func _roads():
	var m:=scale_m()
	var view:=lens.projection(_placed,size*.5,m)
	var area:=view.affine_inverse()*Rect2(Vector2.ZERO,size)
	var shader:=relief.material as ShaderMaterial
	shader.set_shader_parameter("crop",Vector4(_placed.x+2048.,_placed.y+2048.,size.x/m,size.y/m)/4096.)
	shader.set_shader_parameter("east",Vector2.RIGHT.rotated(lens.heading))
	shader.set_shader_parameter("extent",size)
	var visible_area:=area.grow(14./m)
	draw_set_transform_matrix(view)
	for piece in road_sections:
		if not visible_area.intersects(piece.rect):continue
		var width:float=piece.width/m
		draw_polyline(piece.pts,Color("101c2ad6"),width+3./m,true)
		if piece.kind==2:
			for i in range(0,piece.pts.size()-1,6):
				draw_line(piece.pts[i],piece.pts[mini(i+3,piece.pts.size()-1)],piece.tone,width,true)
		else:
			draw_polyline(piece.pts,piece.tone,width,true)
			if piece.kind==1:draw_polyline(piece.pts,Color("46596d"),1.9/m,true)
	draw_set_transform(Vector2.ZERO,0.,Vector2.ONE)

func refresh(dt:float,v:float,velocity:=Vector2.INF):
	if not visible or not nav.driver.is_finite():return
	_clock+=dt
	if _clock<1./125. and lens.last.is_finite() and dt>0.:return
	_placed=nav.driver
	if not velocity.is_finite():velocity=Vector2.UP.rotated(nav.bearing)*v
	lens.advance(_placed,nav.bearing,velocity,_clock)
	_pointer=nav.bearing-lens.heading
	_clock=0.
	queue_redraw()

func scale_m()->float:
	if small:return lerpf(.62,.255,lens.zoom_out)
	return minf(size.x,size.y)*nav.zoom/4096.

func to_ui(p:Vector2)->Vector2:
	if small:return (p-_placed).rotated(-lens.heading)*scale_m()+size*.5
	return (p-nav.focus)*scale_m()+size*.5

func world(point:Vector2)->Vector2:
	if small:return _placed+(point-size*.5).rotated(lens.heading)/scale_m()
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
	for id in amenities:
		if p.distance_to(amenities[id])<=19.:return id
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
	draw_circle(where,radius+2.,Color.WHITE if hot else INK,true,-1,true)
	draw_circle(where,radius,shade,true,-1,true)
	draw_circle(where,radius*.51,Color.WHITE if hot else INK,true,-1,true)
	if hot:draw_circle(where,radius*.25,shade,true,-1,true)

func _place(key:String,job_id:String):
	var is_job:=job_id!=""
	var where:=to_ui(nav.start_point(key))
	if not Rect2(Vector2.ZERO,size).grow(60.).has_point(where):return
	var selected:=nav.job==job_id if is_job else key==nav.chosen and not missions
	var hot := selected or key==hover
	var color:=GLOW if hot else (ORANGE if is_job else Color.WHITE)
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
	var bg:=UI.box(GLOW if hot else Color(UI.PANEL,.96),Color.WHITE if hot else Color("14234b36"),6)
	draw_style_box(bg,box)
	_label(title,c,pt,UI.ON_PRIMARY if hot else UI.TEXT,font)
	_marker(where,color,selected,"job" if is_job else "spot")

func _line(curve:PackedVector2Array,tone:Color,w:float):
	if curve.size()<=1:return
	var m:=scale_m()
	if small:
		draw_set_transform_matrix(lens.projection(_placed,size*.5,m))
		draw_polyline(curve,Color("0b1628d6"),(w+3.8)/m,true)
		draw_polyline(curve,MINI_AMBER if tone==ORANGE else tone,(w+.65)/m,true)
		draw_set_transform(Vector2.ZERO,0.,Vector2.ONE)
	else:
		var pts:=Transform2D(0.,Vector2(m,m),0.,to_ui(Vector2.ZERO))*curve
		draw_polyline(pts,Color("ffffffeb") if tone==BLUE else Color("03101aed"),w+3.,true)
		draw_polyline(pts,MAP_BLUE if tone==BLUE else tone,w,true)

func _pin(p:Vector2,tint:Color):
	if tint==BLUE and not small:tint=MAP_BLUE
	if small and tint==ORANGE:tint=MINI_AMBER
	var point:=to_ui(p)
	var edge:=point-size*.5
	var f:float=maxf(absf(edge.x)/(size.x*.5-23.),absf(edge.y)/(size.y*.5-23.))
	if f>1.:
		if small:
			var d:=edge.normalized()
			point=size*.5+edge/f
			draw_circle(point,13.,INK,true,-1,true)
			draw_colored_polygon(PackedVector2Array([point+d*10.,point-d*6.+d.orthogonal()*7.,point-d*6.-d.orthogonal()*7.]),tint)
		return
	if small:
		draw_circle(point,11.,INK,true,-1.,true)
		draw_arc(point,8.5,0.,TAU,24,tint,3.4,true)
		draw_circle(point,3.2,tint,true,-1.,true)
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
		var blue:=BLUE if small else MAP_BLUE
		_line(trail,BLUE,5. if not small else 3.8)
		if not trail.is_empty():
			var first:=nav.driver if pilot else nav.start_point()
			if first.distance_to(trail[0])>12.:draw_dashed_line(to_ui(first),to_ui(trail[0]),blue,2.,5.)
			if nav.pin.distance_to(trail[-1])>9.:draw_dashed_line(to_ui(trail[-1]),to_ui(nav.pin),blue,2.,5.)
	if nav.marker.is_finite():
		var point:=to_ui(nav.marker)
		var radius:float=nav.atlas.points[nav.target][2]*scale_m()
		draw_circle(point,radius,Color(ORANGE,.26),true,-1.,true)
		draw_arc(point,radius,0.,TAU,44,ORANGE,2.,true)
		_pin(nav.marker,ORANGE)
	if nav.pin.is_finite():_pin(nav.pin,BLUE)

func _arrow(location:Vector2,yaw:float):
	TrackMap.draw_heading(self,to_ui(location),yaw)

func _services():
	amenities.clear()
	for id in Stops.SITES:
		var s:Dictionary=Stops.SITES[id]
		var p:=to_ui(s.at)
		if not Rect2(Vector2.ZERO,size).grow(-10.).has_point(p):continue
		if small and p.distance_squared_to(size*.5)<23.*23.:continue
		var active:bool=(nav.pin.is_finite() and nav.pin.is_equal_approx(s.at)) or hover==id
		var color:=Color("ffa949") if s.kind==Stops.FUEL else (Color("50dcec") if s.kind==Stops.WASH else Color("bca7ff"))
		var r:=12.5 if small else 17.
		if not small:amenities[id]=p
		draw_circle(p,r+1.6,Color.WHITE if active else color,true,-1.,true)
		draw_circle(p,r,INK,true,-1.,true)
		draw_set_transform(p,0.,Vector2.ONE*(r/15.))
		match s.kind:
			Stops.FUEL:
				draw_polyline(PackedVector2Array([Vector2(-7,9),Vector2(-7,-8),Vector2(2,-8),Vector2(2,9)]),color,2.,true)
				draw_line(Vector2(-9,9),Vector2(4,9),color,2.,true)
				draw_line(Vector2(-7,-1),Vector2(2,-1),color,2.,true)
				draw_polyline(PackedVector2Array([Vector2(2,1),Vector2(5,1),Vector2(5,6),Vector2(8,6),Vector2(8,-4),Vector2(5,-7)]),color,2.,true)
			Stops.WASH:
				draw_polyline(PackedVector2Array([Vector2(-6,0),Vector2(0,-9),Vector2(6,0)]),color,2.,true)
				draw_arc(Vector2(0,3),6.6,-.49,PI+.49,25,color,2.,true)
				draw_arc(Vector2(0,3),3.,.15,1.3,9,color,1.7,true)
			Stops.SHOP:
				draw_line(Vector2(-7,7),Vector2(2,-2),color,4.,true)
				draw_arc(Vector2(3,-3),5.,-.2,4.84,20,color,3.,true)
		draw_set_transform(Vector2.ZERO,0.,Vector2.ONE)
		if not small and hover==id:
			var c:Vector2=(p+Vector2(0,-42)).clamp(Vector2(156,22),size-Vector2(156,22))
			draw_style_box(UI.box(INK,Color.TRANSPARENT,8),Rect2(c-Vector2(150,19),Vector2(300,38)))
			_label(s.name,c,18,Color.WHITE,UI.font(650))

func _draw():
	if not nav:return
	pick.clear()
	# A pinned route can be present while the loading screen still owns
	# the view and the pilot has no world position yet.
	if small and pilot and not nav.driver.is_finite():return
	if small:
		_roads()
	else:
		draw_rect(Rect2(Vector2.ZERO,size),BASE)
		var origin:=to_ui(-Vector2.ONE*2048.)
		var paper_rect:=Rect2(origin,Vector2.ONE*4096.*scale_m())
		if nav.paper:draw_texture_rect(nav.paper,paper_rect,false)
		draw_rect(paper_rect,Color("0a132325"))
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
	_services()
	for friend in nav.friends.values():
		var p:Vector2=to_ui(friend.at)
		if small:
			var offset:=p-size*.5
			if offset.length()<24.:
				if offset.length()<.1:offset=Vector2.UP
				p=size*.5+offset.normalized()*24.
			p=MiniCamera.edge_point(p-size*.5,size*.5,12.)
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
		var dial:=Vector2(26,26)
		var north:=Vector2.UP.rotated(-lens.heading)
		draw_circle(dial,17.,Color("101c2cda"),true,-1.,true)
		draw_arc(dial,16.5,0.,TAU,36,Color("b6cede80"),1.3,true)
		_label("С",dial,16,Color("d4e0ea"),UI.font(710))
		draw_colored_polygon(PackedVector2Array([dial+north*21.,dial+north*11.+north.orthogonal()*5.,dial+north*11.-north.orthogonal()*5.]),MINI_AMBER)
	elif pad_pointer.is_finite() and interactive:
		var ink:=GLOW if hover!="" else Color.WHITE
		draw_arc(pad_pointer,14.,0.,TAU,32,INK,6.,true)
		draw_arc(pad_pointer,14.,0.,TAU,32,ink,2.4,true)
		draw_circle(pad_pointer,3.8,INK)
		draw_circle(pad_pointer,2.,ink)
