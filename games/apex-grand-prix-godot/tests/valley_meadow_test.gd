extends SceneTree
## CPU readback from the sparse stem layer only. No render-side ground writes.
const Meadow=preload("res://scripts/roam/meadow.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const G=preload("res://scripts/roam/ground.gd")
const Map=preload("res://scripts/roam/blackstone.gd")
const Wake=preload("res://scripts/presentation/wake_field.gd")
var failures:=0
var checks:=0

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		push_error(what)
		failures+=1

func _initialize():
	var map:=Map.new()
	if not map.open(false):quit(1);return
	var cars:Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars
	var sim:=Drive.new()
	sim.open(map,cars[0],map.spawn("strip"))
	var car=sim.player
	var field:=Meadow.new()
	var air:=Wake.new(map)
	for k in 60:
		sim.step(1./60.,{"throttle":.29})
		field.stamp(car,float(k)/60.)
	check(field.pages.is_empty(),"Clean runway")
	# Fixture with measured tyre widths and static normal loads. Move a
	# single outer tyre across the negative-coordinate tile boundary.
	var wheel=car.wheels[0]
	wheel.patch.kind=G.GRASS
	wheel.patch.water=0.
	wheel.normal=wheel.rest
	wheel.load_n=3200.
	wheel.slip_speed=0.
	wheel.sideways=0.
	var contact:=Vector2(-3.15,-3.15)
	for k in 7:
		wheel.patch.at=contact+Vector2(0.,-.9+.3*k)
		field.stamp(car,1.+k/60.)
	var first:=field.query(contact,1.1)
	check(first.a>.7 and first.g>.95,"World-space forward compression")
	check(field.query(contact+Vector2.RIGHT*.27,1.1).a==0.,"Real tyre width")
	check(field.query(contact+Vector2.UP*.1,1.1).a>.54,"No seam over page edge")
	for k in 7:
		wheel.patch.at=contact+Vector2(0.,.9-.3*k)
		field.stamp(car,2.+k/60.)
	var repeat:=field.query(contact,2.1)
	check(repeat.a>first.a and repeat.g<-.85,"Reverse on same stem")
	check(field.query(contact,2.1)==repeat,"Stopped clock")
	check(field.query(contact,11.).a<repeat.a and field.query(contact,22.).a==0.,"Regrowth")
	wheel.patch.at=contact+Vector2.RIGHT*1.7
	car.set_meta("visual_placement",99)
	field.stamp(car,2.12)
	check(field.query(contact+Vector2.RIGHT,2.12).a==0.,"Respawn within a sector")
	wheel.normal=0.
	wheel.patch.at=contact+Vector2.RIGHT*2.7
	field.stamp(car,2.14)
	check(field.query(wheel.patch.at,2.14).a==0.,"Unloaded tyre")
	wheel.normal=wheel.rest
	wheel.patch.kind=G.CONCRETE
	field.stamp(car,2.16)
	check(field.query(wheel.patch.at,2.16).a==0.,"Bridge bed")
	for i in 235:
		var at:=Vector2(i*4.,1.)
		field._lay(at,at,Vector2.UP,.14,.77,3.+i*.03)
	check(field.pages.size()==Meadow.CAP,"Bounded pages")
	field.clear()
	check(field.pages.is_empty() and field.contacts.is_empty(),"Restart clears holds")
	air.fixed=true
	for k in [-1,0,1]:
		air.reset()
		air.background=Vector3(k*4.,0.,0.)
		air.begin(1./60.)
		var p:Vector3=sim.player.pos+Vector3.UP*.45
		check(is_equal_approx(air.velocity(p).x,k*4.),"Open air, m/s")
	print("VALLEY MEADOW ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
