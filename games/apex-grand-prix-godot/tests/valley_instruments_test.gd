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
	return Vector3(p.x,row[4]+angle,p.y)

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

func wet_mass():
	var table:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var deck:Array=world.yards.courts.stops.scale
	var first:=.0
	for litres in [4.,36.]:
		var d:=Drive.new()
		var p=preload("res://scripts/domain/native_profile.gd").new(table)
		p.path="user://07b-weigh-%d.json"%int(litres)
		p.data.tanks={"aurora":{"left":litres}}
		var career=preload("res://scripts/domain/native_career.gd").new(table,p.data)
		check(d.start_profile(world,p,career,"aurora",spot(deck)),"Begin with fitted tank")
		hold(d)
		if not d.bays.command(d):check(false,"Wet weight read");continue
		var m:float=d.bays.receipt.kg
		var actual:float=d.player.powertrain.mass
		print("TANK ",litres," L   engine ",actual," kg   chassis ",d.player.dynamics.mass," kg   scale ",m)
		check(absf(m-actual)<.001,"Initial mass / "+str(litres))
		if first>0.:check(absf(m-first-32.*.745)<.015,"Fuel follows the existing mass calculation")
		first=m
		d.place(spot(deck,0.,21.))
		hold(d)
		d.place(spot(deck))
		hold(d)
		check(d.bays.command(d) and absf(m-d.bays.receipt.kg)<.01,"Reset does not change mass")

func _initialize():
	if not world.open(false):quit(2);return
	fleet.append(preload("res://traccia/spec.gd").build())
	weigh()
	wet_mass()
	runs()
	checks_at_pits()
	print("INSTRUMENTS ",checks," checks ",errors," failures")
	quit(1 if errors else 0)

func launch(d,mode:="",hz:=60)->bool:
	var gate:Array=world.yards.courts.stops.start
	d.place(spot(gate))
	hold(d)
	if not d.bays.offered or not d.bays.command(d):return false
	var lane=d.bays.lane
	if mode=="cancel":return d.bays.command(d)
	if mode=="busy":return false
	var brake:=false
	var start:=Vector3.ZERO
	var end:=Vector3.ZERO
	var mx:=0.
	var old:=0.
	var step:=1./hz
	for j in 28*hz:
		var v:float=d.player.speed_kmh
		mx=maxf(mx,v)
		brake=brake or v>=(52. if mode=="short" else 104.)
		if old>=100. and v<100.:start=d.player.pos
		old=v
		var waiting:bool=lane.state=="count" and mode!="false"
		var control:={"brake":1.} if brake or waiting else {"throttle":1.}
		d.step(step,control)
		if lane.state in ["","end"]:break
	end=d.player.pos
	print("SPRINT ",d.player.spec.id," ",mode," ",hz," ",lane.verdict," ",snappedf(mx,.1)," km/h ",lane.status.replace("\n"," ")," displacement ",snappedf(start.distance_to(end),.01))
	if mode!="":return lane.verdict==mode
	if lane.verdict!="clean":return false
	check(absf(start.distance_to(end)-d.bays.receipt.metres)<.06+28./hz,"Incorrect stopping distance")
	check(d.bays.receipt.ms>0 and d.bays.receipt.ms<24000,"Invalid launch")
	return d.collisions==0

func runs():
	var gate:Array=world.yards.courts.stops.start
	var d:=Drive.new()
	var guest:=Drive.new()
	d.open(world,fleet[0],spot(gate))
	guest.open(world,fleet[1],spot(gate,.0,151.))
	d.cars.append(guest.player)
	hold(d)
	check(not d.bays.command(d),"Occupied crossing")
	d.cars.pop_back()
	d.bays.lane.remote_event=true
	hold(d)
	check(not d.bays.command(d),"Remote challenge")
	d.bays.lane.remote_event=false
	d.place(spot(gate,0,0,PI))
	hold(d)
	check(not d.bays.command(d),"Wrong direction")
	d.place(spot(gate))
	hold(d)
	check(d.bays.command(d),"Free lane")
	d.cars.append(guest.player)
	hold(d,4)
	check(d.bays.lane.verdict=="busy","Late driver did not cancel")
	d.cars.pop_back()
	for mode in ["cancel","short","false"]:
		check(launch(d,mode),"Failure mode "+mode)
		check(d.bays.previous(d.player,"strip").is_empty(),"Invalid run recorded")
	for i in fleet.size():
		d.change_vehicle(fleet[i],spot(gate))
		check(launch(d),"Brake "+fleet[i].id)
		if d.bays.receipt.is_empty():continue
		var result:=Ledger.normalize({"instruments":d.bays.memory})
		check(result.instruments.get(fleet[i].id,{}).has("strip"),"Missing sprint record")
		if i!=0:continue
		var old:Dictionary=d.bays.receipt
		for hz in [30,120]:
			check(launch(d,"",hz),"Repeat")
			check(d.bays.last_test==old,"Previous result lost")
			old=d.bays.receipt
		check(launch(d,"false") and d.bays.previous(d.player,"strip")==old,"False start replaced record")

class Fault extends NativeProfile:
	var refuse:=false
	func save()->bool:
		if refuse:return false
		return super()

func checks_at_pits():
	const Post=preload("res://scripts/roam/tyre_post.gd")
	var gate:Array=world.yards.courts.stops.tyres
	var d:=Drive.new()
	var db:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var file:=Fault.new(db)
	file.path="user://tests/pits-"+str(Time.get_ticks_usec())+".json"
	var garage:=NativeCareer.new(db,file.data)
	check(d.start_profile(world,file,garage,"aurora",spot(gate,0.,6.)),"Pit not open")
	hold(d)
	check(not d.bays.parked(d),"Partial tyre stop")
	d.place(spot(gate))
	hold(d)
	check(d.bays.parked(d) and d.bays.offered,"Pit state")
	var original:=garage.active_setup("aurora")
	var input:Dictionary={"pressureF":28.6,"tc":.45,"brakeBias":57.,"pressureR":27.2,"brakeForce":91.}
	check(not Post.save(d,input,original),"Live edit")
	d.pause()
	var car=d.player
	check(d.save_drive(),"Settle before post")
	var place:Vector3=car.pos
	var credits:float=file.data.credits
	# Four different corners, including a hot inside rear.
	for i in 4:
		car.wheel_tyre_temp[i]=float(43+7*i)
		car.wheel_tyre_core[i]=float(50+11*i)
		car.wheel_tyre_wear[i]=float(i)*.1
	car._refresh_tyre_pressure()
	car.driver_panel.map_mode=1
	var batch:=Post.take(car)
	check(batch.wheels[1][1]==50. and batch.wheels[3][2]>.29 and batch.wheels[0][0]<batch.targets[0],"Bad read")
	check(Post.clean(batch)==batch and Post.clean({"wheels":[]}).is_empty(),"Measurement schema")
	check(d.bays.previous(car,"tyres").is_empty(),"Reading committed on arrival")
	check(not Post.save(d,{"pressureR":99.},original) and not Post.save(d,{"pressureR":27.002},original),"Range / increment")
	check(not Post.save(d,{"ecu":1.01},original) and not Post.save(d,{"pressureF":"24"},original),"Parc rules")
	var other:=Drive.new()
	other.open(world,fleet[1],spot(gate,0.,5.6))
	d.cars.append(other.player)
	check(not Post.save(d,input,original),"Late arrival")
	d.cars.pop_back()
	car.network_stock=true
	check(Post.schema(d).is_empty() and not Post.save(d,input,original),"Factory lock")
	car.network_stock=false
	file.refuse=true
	check(not Post.save(d,input,original),"Atomic write")
	file.refuse=false
	check(Post.take(car)==batch and garage.active_setup("aurora")==original,"Failed edit retained")
	d.bays.remember(d,"tyres",batch)
	check(Post.save(d,input,original),"Rejected legitimate edit")
	check(not Post.save(d,input,original),"Accepted old quote twice")
	var result:=Post.take(car)
	for i in 4:
		check(result.wheels[i][1]==batch.wheels[i][1] and result.wheels[i][2]==batch.wheels[i][2],"Wear reset")
		check(absf(result.wheels[i][0]-car._tyre_pressure(input.pressureF if i<2 else input.pressureR,car.wheel_tyre_core[i]))<.0001,"Live pressure")
	for key in input:
		check(car.driver_panel.values[key]==input[key] and car.setup.values[key]==input[key],"Cabin setting "+key)
	check(car.driver_panel.map_mode==1 and car.pos==place and file.data.credits==credits,"Pit side effects")
	var visitor:=NativeProfile.new(db)
	check(visitor.load_from(file.path),"Load visit")
	var after=NativeCareer.new(db,visitor.data)
	check(is_equal_approx(after.active_setup("aurora").values.pressureR,27.2),"Pressure lost on disk")
	var trip:=Drive.new()
	check(trip.start_profile(world,visitor,after,"aurora",spot(gate)),"Reload")
	hold(trip)
	var snapshot:=trip.bays.previous(trip.player,"tyres")
	check(not snapshot.is_empty() and is_equal_approx(snapshot.targets[0],28.),"Lost history")
	print("PITS ",batch," => ",result," clutch ",car.gear," credits ",file.data.credits)
	d.resume()
	d.place(spot(gate,0.,13.))
	hold(d)
	check(d.bays.prompt.is_empty() and d.bays.previous(car,"tyres")==batch,"Exit")
