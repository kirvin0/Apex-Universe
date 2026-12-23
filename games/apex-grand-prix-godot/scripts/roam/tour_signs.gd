extends Control
const Book=preload("res://scripts/roam/trials.gd")
const Page=preload("res://scripts/roam/planner.gd")
const Nav=preload("res://scripts/roam/navigator.gd")
const UI=Page.UI
const HUD=preload("res://scripts/presentation/race_instruments.gd")
var progress:Label
var clock:Label
var invite:Button
var tag
var note
var shell
var turn
var target:=""
var destination:=Vector2.INF
var path
var marks:=[]
var reference:TextureRect
var number:=-1
var hint:=false
var objects:Node3D
var placed:=""
var beams:=[]

# The sign posts, coloured flags and tread impressions are attached to the
# world, so cockpit, mirrors and the orbit camera see the very same clues.
func prop(batch:Array,at:Vector3,dim:Vector3,yaw:float,colour:Color):
	batch.append([Transform3D(Basis(Vector3.UP,yaw).scaled_local(dim),at),colour])

func lane_markers(view,t,batch:Array):
	# A physical pair is visible in the mirrors too. Place only the currently
	# selected course, not hundreds of permanent meshes across the valley.
	var p:Vector2=t.course.line[0]
	for i in t.gates.size():
		var g:Dictionary=t.gates[i]
		var f:Vector2=g.dir if g.dir!=Vector2.ZERO else g.get("face",g.get("axis",p.direction_to(g.at)))
		var yaw:=atan2(f.x,f.y)
		var radius:=minf(g.r,11.)
		var h:float=g.y if is_finite(g.y) else view.field.base_height(g.at)
		for s in [-1,1]:
			var edge:Vector2=g.at+f.orthogonal()*s*radius
			var y:float=h if is_finite(g.y) else view.field.base_height(edge)
			var at:=Vector3(edge.x,y,edge.y)
			var tint:=Color("0f8390") if g.stop else Color("f58221")
			prop(batch,at+Vector3.UP*.049,Vector3(.51,.092,.51),yaw,Color("282f31"))
			for j in 5:
				var w:=.29-j*.046
				prop(batch,at+Vector3.UP*(.158+j*.14),Vector3(w,.143,w),yaw,Color("f6f1dc") if j in [1,3] else tint)
			if not g.stop:continue
			for j in range(-3,4):
				var corner:Vector2=edge+f*(float(j)*radius*.22)
				var floor_y:float=h if is_finite(g.y) else view.field.base_height(corner)
				prop(batch,Vector3(corner.x,floor_y+.046,corner.y),Vector3(.18,.043,radius*.14),yaw,Color("eddcaf"))
		p=g.at

func place_clues(view,t):
	var key:String=t.id+str(t.alt) if t.id in ["search","signals","clip"] or t.id in Book.FIELD else ""
	if key==placed:return
	placed=key
	beams.clear()
	if is_instance_valid(objects):
		objects.visible=false
		objects.queue_free()
	if key=="":return
	objects=Node3D.new()
	view.add_child(objects)
	var batch:=[]
	if t.id in Book.FIELD:
		lane_markers(view,t,batch)
	elif t.id=="search":
		var line:PackedVector2Array=t.course.line
		for i in range(2,line.size()-1,3):
			var f:Vector2=line[i].direction_to(line[i+1])
			var yaw:=atan2(f.x,f.y)
			var q:Vector2=line[i]+f.orthogonal()*(3.25 if i%2 else -3.25)
			var foot:=Vector3(q.x,view.field.field_height(q),q.y)
			prop(batch,foot+Vector3.UP*.51,Vector3(.075,1.3,.085),yaw,Color("58402c"))
			prop(batch,foot+Vector3.UP*1.1,Vector3(.43,.17,.08),yaw+.38,Color("149cff" if t.alt else "e5b261"))
			for j in 3:
				var twig:Vector2=q-f.orthogonal()*signf((q-line[i]).dot(f.orthogonal()))*(.38+j*.19)+f*(.33*j)
				prop(batch,Vector3(twig.x,view.field.field_height(twig)+.085,twig.y),Vector3(.095,.12,.87-.16*j),yaw+j*.94,Color("8b633d"))
			for side in [-1,1]:
				for n in 11:
					var r:Vector2=line[i]+f.orthogonal()*.78*side+f*(.28*n)
					prop(batch,Vector3(r.x,view.field.field_height(r)+.042,r.y),Vector3(.23,.05,.13 if t.alt else .21),yaw+.32*side,Color("342820"))
	else:
		for i in t.gates.size():
			var gate:Dictionary=t.gates[i]
			if t.id=="clip" and not gate.has("front"):continue
			var d:Vector2=gate.dir
			var angle:=atan2(d.x,d.y)
			for side in ([-1,1] if t.id=="signals" else [0]):
				var p:Vector2=gate.at+d.orthogonal()*side*minf(8.,gate.r)
				var base:=Vector3(p.x,view.field.field_height(p),p.y)
				if not side:
					prop(batch,base+Vector3.UP*.07,Vector3(.61,.1,1.4),angle,Color("ffb634" if gate.front else "79e7ff"))
					continue
				prop(batch,base+Vector3.UP*1.31,Vector3(.13,2.7,.13),angle,Color("464443"))
				prop(batch,base+Vector3.UP*2.6,Vector3(.78,1.15,.36),angle,Color("121c21"))
				var bar:=MeshInstance3D.new()
				var shell:=BoxMesh.new()
				shell.size=Vector3(.58,.68,.39)
				bar.mesh=shell
				var glow:=StandardMaterial3D.new()
				glow.emission_enabled=true
				glow.emission_energy_multiplier=3.0
				bar.material_override=glow
				bar.position=base+Vector3.UP*2.6
				bar.rotation.y=angle
				objects.add_child(bar)
				beams.append(glow)
	if batch.is_empty():return
	var props:=MultiMeshInstance3D.new()
	var mm:=MultiMesh.new()
	var finish:=StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo=true
	finish.vertex_color_is_srgb=true
	finish.roughness=.91
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=BoxMesh.new()
	mm.instance_count=batch.size()
	for i in batch.size():
		mm.set_instance_transform(i,batch[i][0])
		mm.set_instance_color(i,batch[i][1])
	props.multimesh=mm
	props.material_override=finish
	objects.add_child(props)

func setup(view):
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	size=Vector2(1920,1080)
	invite=Page.button(self,view.app,"Challenge","",func():view.events(view.sim.journey.tour.offer,true),Rect2(40,0,560,66),true,22)
	HUD.action(invite,true)
	invite.hide()
	shell=HUD.floating(self,Rect2(40,30,760,84))
	turn=HUD.pointer(shell,Vector2(14,20))
	tag=Page.label(shell,"",Rect2(42,0,365,40),25,HUD.LIGHT,760)
	progress=Page.label(shell,"",Rect2(418,0,150,40),23,HUD.GUIDE,735)
	clock=Page.label(shell,"",Rect2(580,0,165,40),23,HUD.LIGHT,665)
	note=Page.label(shell,"",Rect2(42,39,712,36),20,HUD.LIGHT,625)
	for text in [tag,note,progress,clock]:
		HUD.ink(text,HUD.GUIDE if text==progress else HUD.LIGHT)
		text.clip_text=true
		text.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	shell.hide()
	reference=TextureRect.new()
	reference.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	UI.place(reference,self,Rect2(44,168,432,243))
	reference.hide()

func arrange(cabin:bool,factor:float):
	shell.scale=Vector2.ONE*factor
	reference.scale=Vector2.ONE*minf(factor,.58 if cabin else 1.)
	reference.position=Vector2(shell.position.x,shell.position.y+shell.size.y*factor+12.)

# Size once per event. Time and checkpoint changes do not move the other fields.
func _heading(title:String,counter:String,elapsed:String):
	var timed:=not elapsed.is_empty()
	if tag.text!=title or clock.visible!=timed:
		tag.text=title
		clock.visible=timed
		var font:Font=tag.get_theme_font("font")
		var extent:float=font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,25).x
		tag.size.x=minf(365. if timed else 508.,ceilf(extent)+8.)
		progress.position.x=tag.position.x+tag.size.x+14.
		# Reserve enough width for all checkpoint numbers before the clock.
		var digits:=counter.get_slice("/",1).strip_edges().length() if timed else 0
		progress.size.x=36.+digits*31. if timed else 172.
		clock.position.x=progress.position.x+progress.size.x+4.
	progress.text=counter
	clock.text=elapsed

func project(view,at:Vector2,h:float)->Vector2:
	var p:=Vector3(at.x,h,at.y)
	if view.camera.is_position_behind(p):return Vector2(-900,-900)
	var screen:Vector2=view.get_viewport().get_visible_rect().size
	return (view.camera.unproject_position(p)-screen*.5)/minf(screen.x/1920.,screen.y/1080.)+Vector2(960,540)

func update_signs(view):
	var sim=view.sim
	var t=sim.journey.tour
	var nav=view.guide
	var car=sim.player
	var p:Vector2=t.pos(car)
	var axis:=Vector2(car.forward.x,car.forward.z)
	var look:Vector3=-view.camera.global_basis.z
	t.sight=Vector2(look.x,look.z).normalized()
	var active:bool=t.id!=""
	place_clues(view,t)
	for i in beams.size():
		var c:=Color("39f880" if i/2==t.current else "ffac19" if i/2==t.current+1 else "242424")
		if beams[i].albedo_color!=c:
			beams[i].albedo_color=c
			beams[i].emission=c if i/2 in [t.current,t.current+1] else Color.BLACK
	reference.visible=t.id=="photo"
	if reference.visible and number!=t.gates[t.current].photo:
		number=t.gates[t.current].photo
		reference.texture=Nav.texture("lake"+str(number))
		hint=false
	invite.visible=not active and t.offer!="" and (not t.data.quiet or t.route==t.offer)
	if invite.visible:
		invite.text=Book.EVENTS[t.offer][1]+"   ·   Условия"+("" if view.display.touch else "   "+view.interaction_hint())
	if target!=t.route or destination!=t.destination:
		target=t.route
		destination=t.destination
		path=null
		if target!="":
			path=Nav.new()
			path.navigate(destination,p,car.ride_y)
		nav.event_line=path
	if t.id=="grand":
		# Share the packed course and draw just the nearby bends on the HUD.
		nav.event_course=t.course.line
		nav.event_sample=t.gates[t.current-1].sample if t.current>0 else 0
	elif not nav.event_course.is_empty():
		nav.event_course=PackedVector2Array()
	nav.event_marks.clear()
	marks.clear()
	queue_redraw()
	shell.visible=active or (path!=null and not invite.visible)
	turn.show()
	if path and not active and not invite.visible:
		path.follow(car,sim.journey)
		turn.rotation=path.heading(true)
		_heading(Book.EVENTS[target][1],Nav.units(path.distance),"")
		note.text="К месту старта    /    "+Book.AREAS[Book.EVENTS[target][0]]
		nav.event_marks.append(destination)
		return
	if not active:
		shell.hide()
		if not t.data.quiet and sim.journey.jobs.id=="":
			for k in t.book.starts:
				var at:Vector2=t.book.starts[k]
				if p.distance_to(at)<95. and not t.seen.has(k) and t.data.places.has(k):
					marks.append([project(view,at,view.field.field_height(at)+3.),Book.EVENTS[k][1],UI.ACCENT,[]])
		return
	var targets:Array=t.targets()
	# Don't let the next update from physics erase the optional photo clue.
	var clue:=""
	if reference.visible:targets.clear()
	if t.id=="search" and t.current<2:
		targets.clear()
		for i in range(3,t.course.line.size()-1,6):
			var q:Vector2=t.course.line[i]
			if p.distance_to(q)<35.:
				marks.append([project(view,q,view.field.field_height(q)+1.6),"Синяя лента" if t.alt else "Свежая колея",Color("95e6ff"),[]])
	var best:=INF
	var next:=Vector2.ZERO
	for i in targets:
		var g:Dictionary=t.gates[i]
		var at:Vector2=g.at
		var distance:=p.distance_to(at)
		nav.event_marks.append(at)
		if distance<best:next=at;best=distance
		if distance>280.:continue
		var y:float=g.y if is_finite(g.y) else view.field.base_height(at)
		var d:Vector2=g.dir if g.dir!=Vector2.ZERO else g.get("face",g.get("axis",axis))
		var pair:=[]
		for s in [-1,1]:
			var edge:Vector2=at+s*d.orthogonal()*minf(8.,g.r)
			pair.append(project(view,edge,y+.15))
			pair.append(project(view,edge,y+2.3))
		var label:="СТОП" if g.stop else "↑" if d.dot(axis)>.0 else "↶"
		if g.has("label"):label=g.label
		marks.append([project(view,at,y+3.1),label+"   %d м"%roundi(distance),UI.ACCENT if d.dot(axis)>.0 else Color("ffb55e"),pair])
	turn.rotation=axis.angle_to(next-p)
	turn.visible=is_finite(best)
	if reference.visible and hint:
		var shore:Vector2=t.gates[t.current].at-p
		turn.rotation=axis.angle_to(shore)
		turn.visible=shore.length()>55.
		clue="Осмотри берег в радиусе 55 м" if not turn.visible else "Вдоль берега   ·   около %d м"%(roundi(shore.length()/50.)*50)
	var elapsed:="%.1f с"%t.time
	if t.id=="grand":
		elapsed="%02d:%02d"%[int(t.time/60.),int(t.time)%60]
	_heading(Book.EVENTS[t.id][1],"%d / %d"%[t.taken.size(),t.gates.size()],elapsed)
	note.text="Старт через %.1f с"%t.countdown if t.countdown>0. else clue if clue!="" else t.note
	if t._wait>0.:note.text=t.reason
	if t.start_held:note.text="Подготовка старта…" if view.crew.net.meet.phase()=="grid" else "Старт через %.1f с"%t.countdown
	elif t._state.pause>0.:note.text="Ян прокладывает колею   ·   %.1f с"%t._state.pause
	if t.id in ["weave","dispatch","apexes","runup","radar","ranger","draft"] and t.current+1<t.gates.size():
		var preview:Dictionary=t.gates[t.current+1]
		if p.distance_to(preview.at)<220.:
			var title:="Стоп" if preview.stop else "Далее"
			if t.id=="radar":title="%d км/ч"%Book.Runs.radar(t.current+1,t.alt)
			marks.append([project(view,preview.at,view.field.base_height(preview.at)+4.),title,UI.MUTED,[]])
	if t.id=="signals" and t.current+1<t.gates.size():
		var g:Dictionary=t.gates[t.current+1]
		nav.event_marks.append(g.at)
		marks.append([project(view,g.at,view.field.field_height(g.at)+4.),"Далее   ·   "+g.label,UI.MUTED,[]])

func _draw():
	var boxes:Array[Rect2]=[]
	for m in marks:
		var xy:Vector2=m[0]
		for i in range(0,m[3].size(),2):
			var a:Vector2=m[3][i]
			var b:Vector2=m[3][i+1]
			if a.x>0. and b.x>0. and a.distance_to(b)<550.:
				draw_line(a,b,Color("141c22"),8.,true)
				draw_line(a,b,m[2],4.,true)
		if not Rect2(0,0,1920,1080).has_point(xy):continue
		var font=UI.font(695)
		var w:float=font.get_string_size(m[1],HORIZONTAL_ALIGNMENT_LEFT,-1,18).x
		# Two nearby starts can project onto the same point under the bridge.
		# Give the earlier cue priority and retain both labels on separate lines.
		xy.x=clampf(xy.x,w*.5+24.,1896.-w*.5)
		var rect:=Rect2(xy.x-w*.5-12,xy.y-34,w+24,33)
		for attempt in range(boxes.size()):
			var collision:=false
			for other in boxes:
				if rect.intersects(other.grow(5.)):
					collision=true
					break
			if not collision:break
			rect.position.y-=39.
		if rect.position.y<12.:continue
		boxes.append(rect)
		xy.y=rect.position.y+34.
		draw_string_outline(font,xy-Vector2(w*.5,11),m[1],HORIZONTAL_ALIGNMENT_LEFT,-1,18,5,Color("061221e8"))
		draw_string(font,xy-Vector2(w*.5,11),m[1],HORIZONTAL_ALIGNMENT_LEFT,-1,18,m[2])
