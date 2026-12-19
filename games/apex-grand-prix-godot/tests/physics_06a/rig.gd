extends RefCounted

const Car = preload("res://scripts/driving/native_vehicle.gd")
const Race = preload("res://scripts/driving/native_race.gd")
const Valley = preload("res://scripts/roam/valley_vehicle.gd")
const World = preload("res://scripts/roam/world.gd")
const Obstacles = preload("res://scripts/roam/obstacles.gd")
const Ground = preload("res://scripts/roam/ground.gd")
const DT := 1.0/60.0
const BASE = "8ed18c2363b6c5487d258243d6a4a01bff1f971a"

class Strip extends RefCounted:
	var n := 4
	var half_width := 999.
	var apron := 1000.
	var tx := [0.]
	var tz := [1.]
	var rx := [-1.]
	var rz := [0.]
	var grade := 0.
	var belt := Vector3.ZERO
	var shoulder := INF
	var material := "concrete"
	func project(x:float,z:float,_hint:=-1) -> Dictionary:
		return {"index":0,"s":z,"lateral":-x,"y":grade*z}
	func project_height(_x:float,z:float,_i:int) -> float:
		return grade*z
	func support_velocity(_point:Vector3) -> Vector3:
		return belt

class Yard extends World:
	var obstacles := Obstacles.new()
	var surface := 0
	var water := 0.
	var split := false
	var feature := ""
	var grade := 0.
	func base_material(p:Vector2, patch:Ground.Patch) -> void:
		var kind := Ground.WET if split and p.x>0. else surface
		patch.material(kind,kind,0.,0.,1.,water)
	func base_height(p:Vector2) -> float:
		match feature:
			"kerb": return .065 if p.x>.3 and p.y>=3. and p.y<4.2 else 0.
			"wash": return .024*sin(p.y*3.) if p.y>1. and p.y<14. else 0.
			"diagonal": return -.22 if p.x*p.y>0. else 0.
			"plate": return .21 if absf(p.x)<.4 else 0.
			"jump": return .17*clampf(p.y,0.,4.) if p.y<4. else (.0 if p.x>0. else -.25)
		return p.y*grade
	func collide(car,dt:float) -> void:
		car.wall_impact=0.
		obstacles.solve(car,dt)
	func insert(center:Vector2,half:Vector2,kind:int,top:=2.) -> void:
		var idx:=obstacles.shapes.size()
		obstacles.shapes.append_array(PackedFloat32Array([center.x,center.y,half.x,half.y,-.2,top,1.,0.,kind]))
		if obstacles.spans.is_empty():obstacles.spans.resize(Obstacles.CELLS*Obstacles.CELLS+1)
		obstacles.offsets.clear()
		# Small local index, same nine-float layout as the baked obstacles.
		for z in range(-1,2):
			for x in range(-1,2):
				var cell:=Obstacles.cell(Vector2(x*16.,z*16.))
				obstacles.spans[cell]=obstacles.offsets.size()
				for k in range(0,idx+1,9):obstacles.offsets.append(k)
				obstacles.spans[cell+1]=obstacles.offsets.size()

var fleet:Dictionary={}
var failed:Array=[]
var quick:=OS.get_cmdline_user_args().has("quick")
var baseline:=OS.get_cmdline_user_args().has("base")
var rows:Dictionary={}

func _init():
	var catalogue:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	for entry in catalogue.cars:fleet[entry.id]=entry

func create(id:String,road,speed:=0.,heading:=0.):
	var car=Valley.new(fleet[id],road) if road is World else Car.new(fleet[id],road)
	car.place_at(0.,0.,heading)
	car.vx=car.forward.x*speed
	car.vz=car.forward.z*speed
	return car

func expect(ok:bool,what:String) -> void:
	if not ok:failed.append(what)

func finish(tree:SceneTree) -> void:
	print("RESULT ",JSON.stringify({"base":BASE,"baseline":baseline,"quick":quick,"dt":DT,"cases":rows,"failed":failed},"",true,true))
	print("Cases ",rows.size()," failed ",failed.size()," ",failed.slice(0,14))
	tree.quit(1 if not failed.is_empty() else 0)
