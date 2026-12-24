extends RefCounted
## The navigation line is optional. Off-road origins project to a mapped
## lane and the final link is dotted. The car is never advanced by this path.
const Map=preload("res://scripts/roam/blackstone.gd")
const Jobs=preload("res://scripts/roam/jobs.gd")
const ASSETS="res://assets/blackstone/"
const Stops=preload("res://scripts/roam/roadside.gd")

func pinned_stop()->String:
	if pin.is_finite():
		for id in Stops.SITES:
			if pin.is_equal_approx(Stops.SITES[id].at):return id
	return ""

const FAR=Vector2.INF
var friends:Dictionary={}
var atlas:Dictionary
var sites:Dictionary={}
var paper:Texture2D
var chosen:="factory"
var job:=""
var ticket:Dictionary={}
var event_book
var trip_number:=0
var event_line
var event_marks:=[]
var event_course:=PackedVector2Array()
var event_sample:=0
var pro:=false
var pin:=FAR
var focus:=Vector2.ZERO
var zoom:=1.
var found:=false
var trail:=PackedVector2Array()
var route:=PackedVector2Array()
var distance:=0.
var marker:=FAR
var target:=""
var linked_target:=""
var driver:=FAR
var bearing:=0.
var _graph:AStar2D
var _grade:=PackedFloat32Array()
var _last:=FAR
var _cut:=0
var _hops:=PackedFloat32Array()

static func texture(key:String)->Texture2D:
	var im:=Image.new()
	if im.load_webp_from_buffer(FileAccess.get_file_as_bytes(ASSETS+key+".bsv"))!=OK:
		push_error("Cannot read Blackstone texture "+key)
		return null
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

func _init():
	atlas=Map.survey()
	for entry in atlas.launch:
		sites[entry.id]=entry
	for road in atlas.roads:
		if road.id=="secret-willow":
			for i in range(0,road.points.size(),2):
				trail.append(Vector2(road.points[i],road.points[i+1]))
	paper=texture("contours")

func select(site:String)->void:
	if not site in sites:return
	chosen=site
	job=""
	pro=false

func mission(id:String)->void:
	if not id in Jobs.JOBS:return
	chosen=Jobs.SITE[id]
	job=id

func start_point(key:String="")->Vector2:
	var where:Array=sites[chosen if key=="" else key].at
	return Vector2(where[0],where[2])

func aim(key:String)->Vector2:
	if not atlas.points.has(key):return FAR
	var v:Array=atlas.points[key]
	return Vector2(v[0],v[1])

func destination()->Vector2:
	return pin if pin.is_finite() else marker

func follow(car,journey)->void:
	driver=Vector2(car.pos.x,car.pos.z)
	bearing=atan2(car.forward.x,-car.forward.z)
	found=journey.records.found
	target=journey.jobs.target_id()
	marker=aim(target)
	if linked_target!="" and linked_target!=target:navigate(FAR,driver)
	if not pin.is_finite():return
	var close:=driver.distance_squared_to(pin)<400.
	if close and not car.airborne and (pinned_stop()=="" or Stops.at_car(car)==pinned_stop()):
		navigate(FAR,driver)
		journey.push("Метка достигнута","Можно выбрать новое место на карте")
		return
	if _last.distance_squared_to(driver)<2.25:return
	if route.size()<2:
		navigate(pin,driver,car.ride_y,linked_target)
		return
	var near_d:=INF
	var closest:=_cut
	for k in range(_cut,mini(_cut+10,route.size())):
		var d:=driver.distance_squared_to(route[k])
		if d<near_d:
			near_d=d
			closest=k
	# Rejoin after a detour or a reset. Recompute at most once per 18 m
	# off the road. Retire waypoints already passed while still on route.
	var off:=sqrt(near_d)
	if off>29.:
		if _last.distance_to(driver)>18.:navigate(pin,driver,car.ride_y,linked_target)
		return
	_cut=closest
	distance=off+_hops[closest]
	_last=driver

# A blue road line is opt-in. If it belongs to a job, expire only that
# line when the objective changes. A manually placed pin lives on its own.
func heading(to_pin:bool)->float:
	var to:=pin if to_pin else marker
	if to_pin and _cut<route.size() and route[_cut].distance_to(driver)<40.:
		# A fixed index would give a poor cue on tightly sampled hairpins.
		for i in range(_cut,mini(route.size(),_cut+10)):
			if i==route.size()-1 and route[i].distance_to(to)<12.:break
			if driver.distance_to(route[i])>=22.:
				to=route[i]
				break
	if not to.is_finite():return -bearing
	var aim_to:=to-driver
	return wrapf(atan2(aim_to.x,-aim_to.y)-bearing,-PI,PI)

func remaining()->PackedVector2Array:
	return route.slice(_cut) if _cut>0 else route

func _load_graph()->bool:
	var bytes:=FileAccess.get_file_as_bytes(ASSETS+"guides.bsv")
	if bytes.size()<8:return false
	var count:=bytes.decode_u32(0)
	var links:=bytes.decode_u32(4)
	if count<2 or 8+count*12+links*8!=bytes.size():return false
	_graph=AStar2D.new()
	_graph.reserve_space(count)
	_grade.resize(count)
	var nodes:=bytes.slice(8,8+count*12).to_float32_array()
	for i in count:
		_graph.add_point(i,Vector2(nodes[3*i],nodes[3*i+1]))
		_grade[i]=nodes[3*i+2]
	var edges:=bytes.slice(8+count*12).to_int32_array()
	for i in range(0,edges.size(),2):
		_graph.connect_points(edges[i],edges[i+1])
	return true

func navigate(at:Vector2,origin:Vector2,y:float=INF,link:String="")->void:
	linked_target=link
	pin=at
	_last=origin
	route.clear()
	distance=0.
	_cut=0
	if not pin.is_finite():return
	distance=pin.distance_to(origin)
	if not _graph and not _load_graph():return
	var to:=_graph.get_closest_point(pin)
	var from:=_graph.get_closest_point(origin)
	if is_finite(y) and absf(_grade[from]-y)>3.6:
		# Distinguish the approach deck from the bypass underneath.
		var best:=INF
		for i in _grade.size():
			var d:=origin.distance_squared_to(_graph.get_point_position(i))+pow((_grade[i]-y)*2.,2.)
			if d<best:
				best=d
				from=i
	route=_graph.get_point_path(from,to)
	if route.is_empty():return
	_hops.resize(route.size())
	var cost:=pin.distance_to(route[-1])
	for i in range(route.size()-1,-1,-1):
		_hops[i]=cost
		if i>0:cost+=route[i].distance_to(route[i-1])
	distance=cost+origin.distance_to(route[0])

static func units(metres:float)->String:
	if metres<1000.:return "%d м"%roundi(metres)
	return ("%.1f км"%(metres*.001)).replace(".",",")
