extends SceneTree
## Safety, measurements and side effects at the voluntary stopping points.
const World=preload("res://scripts/roam/blackstone.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const Desk=preload("res://scripts/roam/work_bays.gd")
const Ledger=preload("res://scripts/roam/ledger.gd")
var world:=World.new()
var fleet:Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars
var checks:=0
var errors:=0

func check(p:bool,m:String):
	checks+=1
	if p:return
	if errors<16:push_error(m)
	errors+=1

static func spot(row:Array,x:=0.,z:=0.,angle:=0.)->Vector3:
	var p:=Vector2(row[0],row[1])+Vector2(x,z).rotated(row[4])
	return Vector3(p.x,-row[4]+angle,p.y)

static func hold(d,n:=84):
	for k in n:d.step(1./60.,{"brake":1.})

func weigh():
	var span:Array=world.yards.courts.stops.scale
	var d:=Drive.new()
	var outside:=spot(span,0.,-13.)
	for i in fleet.size():
		var spec:Dictionary=fleet[i]
		d.open(world,spec,spot(span,0.,0.,PI if i%2 else 0.))
		hold(d,10)
		check(not d.bays.command(d) and d.bays.receipt.is_empty(),"Moving platform")
		hold(d)
		check(d.bays.offered and d.bays.receipt.is_empty(),"No opt-in "+spec.id)
		var ok:=d.bays.command(d)
		var mass:float=d.player.dynamics.mass
		var front:=0.
		var vertical:=0.
		for w in d.player.wheels:
			vertical+=w.weight*mass/Desk.G
			if w.front:front+=w.weight*mass/Desk.G
		print("WEIGH ",spec.id," physical ",mass," support ",vertical," front ",front," measured ",d.bays.receipt," ",d.bays.prompt)
		check(ok,"Stable full vehicle "+spec.id)
		if ok:
			var r=d.bays.receipt
			check(absf(r.kg-d.player.powertrain.mass)<.001 and absf(r.front+r.rear-mass)<.001,"Mass inconsistency")
			check(absf(vertical-mass)<mass*.01 and absf(front-r.front)<mass*.012,"Corner weights")
		check(not d.bays.command(d),"Repeated entry")
		d.place(outside)
		hold(d,14)
		check(not d.bays.command(d) and d.bays.prompt=="","Ghost on vacant platform")
		d.place(spot(span,0.,-5.73))
		hold(d)
		check(not d.bays.command(d) and d.bays.prompt.contains("целиком"),"Partial arrival")
		d.place(spot(span,0.,2.44))
		hold(d)
		var guest:=Drive.new()
		guest.open(world,fleet[0],spot(span,0.,-3.49))
		d.cars.append(guest.player)
		check(not d.bays.command(d),"Remote driver arrived during read")
		hold(d)
		check(not d.bays.offered and d.bays.prompt.contains("одна"),"Second car on deck")
		d.cars.pop_back()
		hold(d)
		check(d.bays.command(d) and d.bays.last_test.has("kg"),"Lost previous measurement")
		var result:=Ledger.normalize({"instruments":d.bays.memory})
		check(result.instruments.get(spec.id,{}).has("scale"),"Record "+spec.id)

func _initialize():
	if not world.open(false):quit(2);return
	fleet.append(preload("res://traccia/spec.gd").build())
	weigh()
	print("INSTRUMENTS ",checks," checks ",errors," failures")
	quit(1 if errors else 0)
