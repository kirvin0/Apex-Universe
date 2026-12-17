extends SceneTree
## Straight rolling on pavement must transfer water and fines even when
## slip audio is zero. Keep the four contact sources independent.
const Drive=preload("res://scripts/roam/drive.gd")
const RangeRig=preload("res://tests/valley_range.gd")
const Marks=preload("res://scripts/presentation/apex_park_tyre_marks.gd")
const Sound=preload("res://scripts/audio/native_audio_model.gd")

var bad:=0
var checks:=0

func expect(ok:bool,what:String):
	checks+=1
	if not ok:
		push_error(what)
		bad+=1

func _initialize():
	call_deferred("_test")

func _test():
	var rig:=RangeRig.new()
	var drive:=Drive.new()
	drive.open(rig,JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars[0],Vector3(0,0,-12.))
	var car=drive.player
	car.vz=12.
	for i in 12:drive.step(1./60.,{})
	var marks:=Marks.new(rig)
	root.add_child(marks)
	var wheel:=Node3D.new()
	root.add_child(wheel)
	var binding:={"geometry":{"wheel_radius":.32,"wheel_width":.21},"corners":{}}
	for key in Marks.WHEELS:binding.corners[key]={"pivot":wheel,"road_cache":{}}
	var level:=Sound.tyre_slip_levels(car,true)
	expect(level.x<.2 and level.y<.2 and car.speed>6.,"Straight coast, no burn-out")
	for i in 8:
		wheel.position=Vector3(0.,.32,-14.+i*.65)
		marks.deposit(car,binding,car.pos)
	expect(marks.sequence==0,"Dry coast leaves no prints")
	car.wheels[0].water_film=.82
	car.wheels[3].loose_film=.74
	for i in 8:
		wheel.position=Vector3(0.,.32,-8.+i*.65)
		marks.deposit(car,binding,car.pos)
	var history:Dictionary=marks.contacts.get(car.get_instance_id(),{})
	expect(history.size()==2 and history.has(&"fl") and history.has(&"rr"),"Correct corners transfer residue")
	var films:={}
	for cell in marks.cells.values():
		for ink in cell.deposit:films[roundi(ink.y)]=true
	expect(marks.sequence>0 and films.size()==2 and films.has(1) and films.has(2),"Water and mud transferred independently")
	var before:=marks.sequence
	for i in 4:
		wheel.position=Vector3(.0,.68,-3.+i*.56)
		marks.deposit(car,binding,car.pos)
	expect(marks.sequence==before and marks.contacts.is_empty(),"No streak in the air")
	marks.free()
	wheel.free()
	print("VALLEY MARKS ",checks," checks, ",bad," failures")
	quit(1 if bad else 0)
