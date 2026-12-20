extends Control
const Book=preload("res://scripts/roam/trials.gd")
const Page=preload("res://scripts/roam/planner.gd")
const Nav=preload("res://scripts/roam/navigator.gd")
const UI=Page.UI
var invite:Button
var tag
var note
var shell
var turn
var target:=""
var path
var marks:=[]
var reference:TextureRect
var number:=-1
var hint:=false

func setup(view):
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	size=Vector2(1920,1080)
	invite=Page.button(self,view.app,"Challenge","",func():view.events(view.sim.journey.tour.offer,true),Rect2(680,126,560,66),true,22)
	invite.hide()
	shell=UI.plate(self,Rect2(44,40,716,109),Color("08121df5"),Page.LINE,12)
	tag=Page.label(shell,"",Rect2(25,10,616,44),24,UI.ACCENT,720)
	note=Page.label(shell,"",Rect2(25,53,661,40),19,Page.TEXT)
	note.clip_text=true
	turn=Polygon2D.new()
	turn.polygon=PackedVector2Array([Vector2(0,-16),Vector2(-12,10),Vector2(0,5),Vector2(12,10)])
	turn.position=Vector2(668,35)
	turn.color=UI.ACCENT
	shell.add_child(turn)
	shell.hide()
	reference=TextureRect.new()
	reference.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	UI.place(reference,self,Rect2(44,168,432,243))
	reference.hide()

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
	reference.visible=t.id=="photo"
	if reference.visible and number!=t.gates[t.current].photo:
		number=t.gates[t.current].photo
		reference.texture=Nav.texture("lake"+str(number))
		hint=false
	invite.visible=not active and t.offer!="" and (not t.data.quiet or target==t.offer)
	if invite.visible:invite.text=Book.EVENTS[t.offer][1]+"    ·    Условия    Enter"
	if t.route!="" and t.offer==t.route and not t.data.quiet:t.route=""
	if target!=t.route:
		target=t.route
		path=null
		if target!="":
			path=Nav.new()
			path.navigate(t.book.starts[target],p,car.ride_y)
		nav.event_line=path
	nav.event_marks.clear()
	marks.clear()
	queue_redraw()
	shell.visible=active or path!=null
	turn.show()
	if path and not active and not invite.visible:
		path.follow(car,sim.journey)
		turn.rotation=path.heading(true)
		tag.text=Book.EVENTS[target][1]+"    ·    "+Nav.units(path.distance)
		note.text="К месту старта    /    "+Book.AREAS[Book.EVENTS[target][0]]
		nav.event_marks.append(t.book.starts[target])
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
				marks.append([project(view,q,view.field.field_height(q)+1.2),"Синяя лента" if t.alt else "Свежая колея",Color("95e6ff"),[]])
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
		var d:Vector2=g.dir if g.dir!=Vector2.ZERO else axis
		var pair:=[]
		for s in [-1,1]:
			var edge:Vector2=at+s*d.orthogonal()*minf(8.,g.r)
			pair.append(project(view,edge,y+.15))
			pair.append(project(view,edge,y+2.3))
		var label:="СТОП" if g.stop else "↑" if d.dot(axis)>.0 else "↶"
		if g.has("label"):label=g.label
		marks.append([project(view,at,y+3.1),label+"   %d м"%roundi(distance),UI.ACCENT if d.dot(axis)>.0 else Page.AMBER,pair])
	turn.rotation=axis.angle_to(next-p)
	turn.visible=is_finite(best)
	if reference.visible and hint:
		var shore:Vector2=t.gates[t.current].at-p
		turn.rotation=axis.angle_to(shore)
		turn.visible=shore.length()>55.
		clue="Осмотри берег в радиусе 55 м" if not turn.visible else "Вдоль берега   ·   около %d м"%(roundi(shore.length()/50.)*50)
	tag.text="%s   ·   %d / %d    ·    %.1f с"%[Book.EVENTS[t.id][1],t.taken.size(),t.gates.size(),t.time]
	note.text="Старт через %.1f с"%t.countdown if t.countdown>0. else clue if clue!="" else t.note
	if t._wait>0.:note.text=t.reason
	if t._state.pause>0.:note.text="Ян прокладывает колею   ·   %.1f с"%t._state.pause
	if t.id=="signals" and t.current+1<t.gates.size():
		var g:Dictionary=t.gates[t.current+1]
		nav.event_marks.append(g.at)
		marks.append([project(view,g.at,view.field.field_height(g.at)+4.),"Далее   ·   "+g.label,Page.SOFT,[]])

func _draw():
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
		draw_rect(Rect2(xy.x-w*.5-12,xy.y-34,w+24,33),Color("07101de8"))
		draw_string(font,xy-Vector2(w*.5,11),m[1],HORIZONTAL_ALIGNMENT_LEFT,-1,18,m[2])
