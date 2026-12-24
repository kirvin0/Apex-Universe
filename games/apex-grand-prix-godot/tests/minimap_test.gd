extends SceneTree

const Lens=preload("res://scripts/presentation/minimap_camera.gd")
const TrackMap=preload("res://scripts/presentation/track_map.gd")
const Atlas=preload("res://scripts/roam/atlas.gd")
const Navigator=preload("res://scripts/roam/navigator.gd")
var checks:=0
var failures:=0

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		push_error(what)
		failures+=1

func _initialize():
	call_deferred("run")

func run():
	var speeds:=[]
	for fps:int in [30,60,120]:
		var lens:=Lens.new()
		var dt:=1./fps
		var pos:=Vector2(-440.,280.)
		lens.advance(pos,0.,Vector2.ZERO,dt)
		var previous:=0.
		for i in fps:
			lens.advance(pos,PI*.5,Vector2.RIGHT*60.,dt)
			check(lens.zoom_out>previous and lens.zoom_out-previous<.09,"Continuous acceleration")
			previous=lens.zoom_out
		speeds.append(lens.zoom_out)
		check(previous>.90 and absf(lens.heading-PI*.5)<.004,"Settles east at speed")
		for i in fps:
			lens.advance(pos,0.,Vector2.ZERO,dt)
			check(lens.zoom_out<previous and previous-lens.zoom_out<.1,"Smooth braking")
			previous=lens.zoom_out
		check(previous<.04 and absf(lens.heading-PI*.5)<.004,"Stop holds course")
		lens.advance(pos+Vector2(350.,0.),PI-.02,Vector2.ZERO,dt)
		lens.advance(pos+Vector2(350.,0.),-PI+.02,Vector2.UP.rotated(-PI+.02)*20.,dt)
		check(absf(angle_difference(PI,lens.heading))<.021,"No spin across the bearing seam")
		for i in fps:lens.advance(pos,0.,Vector2.DOWN*8.,dt)
		check(absf(angle_difference(PI,lens.heading))<.01,"Reverse follows motion")
	check(absf(speeds[0]-speeds[2])<.001,"Frame rate independent")
	var nav:=Navigator.new()
	nav.navigate(nav.start_point("grove"),nav.start_point())
	check(not nav.driver.is_finite() and not nav.route.is_empty(),"Route can be ready before driver spawns")
	var loading:=Atlas.new()
	root.add_child(loading)
	loading.size=Vector2(324,214)
	loading.setup(nav,true,true)
	loading.refresh(.02,0.)
	await process_frame
	check(not loading.lens.last.is_finite(),"Loading cannot set a bogus minimap origin")
	loading.queue_free()
	nav.driver=nav.start_point()
	nav.bearing=PI*.5
	var atlas:=Atlas.new()
	root.add_child(atlas)
	atlas.size=Vector2(324,214)
	atlas.setup(nav,true,true)
	atlas.refresh(.02,20.,Vector2(20,0))
	var ahead:=nav.driver+Vector2(50,0)
	check(atlas.to_ui(ahead).is_equal_approx(atlas.size*.5+Vector2.UP*50.*atlas.scale_m()),"Valley road leads up")
	check(atlas.world(atlas.to_ui(ahead)).distance_to(ahead)<.001,"Valley projection roundtrip")
	var survey:=Atlas.new()
	root.add_child(survey)
	survey.size=Vector2(810,640)
	survey.setup(nav)
	check(survey.world(survey.to_ui(ahead)).distance_to(ahead)<.001,"Pause atlas retains north and zoom")
	check(survey.to_ui(ahead).x>survey.to_ui(nav.driver).x,"Planning map ignores the driver's course")
	var map:=TrackMap.new()
	root.add_child(map)
	map.size=Vector2(320,186)
	var track:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/apex-park.json"))
	var car:={"pos":Vector3(track.px[0],0.,track.pz[0]),"forward":Vector3.RIGHT,"vx":20.,"vz":0.}
	map.configure(track,[car],car)
	var overview:=map._point(map.start_point)
	map.navigation({})
	var near:=map._anchor()+Vector2(2.,-3.)
	var separated:=map._rival_point(near)-map._anchor()
	check(separated.length()>21. and absf(separated.angle_to(near-map._anchor()))<.001,"Keep close rival visible with correct bearing")
	check(map._rival_point(map._anchor()).is_finite(),"Coincident marker is finite")
	check(map._rival_point(map._anchor()+Vector2.UP*55.)==map._anchor()+Vector2.UP*55.,"Keep distant cars in place")
	check(map._point(map.start_point).is_equal_approx(map._anchor()) and map._anchor().y>map.size.y*.5,"Track looks ahead of the player")
	check(map._point(map.start_point+Vector2.RIGHT*40.).y<map._point(map.start_point).y,"Track turns in same direction as Valley")
	map.navigation({"map_rotate":false})
	check(map._point(map.start_point+Vector2.RIGHT*40.).x>map.size.x*.5,"Fixed north with live zoom")
	map.navigation({"map_rotate":false,"map_zoom":false})
	check(map._rival_point(near)==near,"Overview retains accurate positions")
	check(map._point(map.start_point)==overview and not map.navigating,"Original overview remains available")
	await process_frame
	print("MINIMAP ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
