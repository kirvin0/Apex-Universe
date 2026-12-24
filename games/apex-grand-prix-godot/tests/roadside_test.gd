extends SceneTree
const Film=preload("res://scripts/roam/coating.gd")
const Stops=preload("res://scripts/roam/roadside.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const Guide=preload("res://scripts/roam/navigator.gd")
const Energy=preload("res://scripts/engineering/race_energy.gd")
const Station=preload("res://scripts/presentation/fuel_station.gd")
const Map=preload("res://scripts/roam/blackstone.gd")
var world:=Map.new()
var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
var root_path:="user://tests/roadside-%s"%Time.get_ticks_usec()
var failures:=0
var checks:=0

func check(result:bool,title:String):
	checks+=1
	if not result:
		failures+=1
		push_error(title)

func _initialize():
	if not world.open(false):quit(1);return
	coating_roundtrip()
	var nav:=Guide.new()
	var counts:={"fuel":0,"wash":0,"shop":0}
	for id in Stops.SITES:
		var s:Dictionary=Stops.SITES[id]
		counts[s.kind]+=1
		nav.navigate(s.at,nav.start_point())
		check(nav.pinned_stop()==id and nav.distance>0. and not nav.route.is_empty(),"Mapped "+id)
		var axis:=Vector2(sin(s.yaw),cos(s.yaw))
		var clear:=true
		for i in range(-4,22):
			for j in [-1,0,1]:
				var p:Vector2=s.at+axis*i+axis.orthogonal()*j
				if not world.obstacles.available(p,world.field_height(p),1.05):clear=false
		check(clear,"Approach "+id)
		if id!="central":
			var post:Vector2=s.at+axis*4.7+axis.orthogonal()*4.68
			check(not world.obstacles.available(post,world.field_height(post),.32),"Solid posts "+id)
	check(counts=={"fuel":3,"wash":2,"shop":1},"Only six stops")
	for car in catalog.cars:trial(car.id)
	for id in Energy.FLEET:
		var store=NativeProfile.new(catalog)
		store.data.tanks={id:{"left":0.}}
		var t:=Energy.new(id,store.data)
		var normal:=t.quote(10)
		t.delivery=true
		check(t.quote(10)*2==normal*3,"Fifty percent markup "+id)
	print("ROADSIDE ",checks," checks, ",failures," failures")
	quit(1 if failures>0 else 0)

func coating_roundtrip():
	var f:=Film.new()
	var copy:=Film.new()
	check(f.snapshot()=="","No payload for clean paint")
	f.soil=Vector4(.2,.3,.4,.5)
	f.damp=Vector4(.1,.2,.3,.4)
	f.grit=Vector4(.4,.1,.2,.3)
	f.aft=Vector4(.8,.7,.6,.5)
	f.lift=Vector4(.15,.16,.17,.18)
	f.screen=.79
	f.dew=.24
	f.sweep_history.resize(Film.MASK_SIZE)
	f.sweep_history.fill(1.)
	var plain:=f.snapshot()
	check(plain.length()==88 and copy.restore(plain) and copy.snapshot()==plain,"All corners and glass, no blade path")
	for i in Film.MASK_SIZE:f.sweep_history[i]=float(i%2)
	var longest:=f.snapshot()
	check(copy.restore(longest) and copy.sweep_history==f.sweep_history and copy.snapshot()==longest,"Every swept bin survives the wire")
	for bad in [null,12,{},[],plain+"0000",plain+"0101",longest+"0101","-"+plain.substr(1),"z"+plain.substr(1)]:
		check(not Film.valid_snapshot(bad),"Invalid film rejected")
	check(not copy.restore(plain+"0101") and copy.snapshot()==longest,"Bad data leaves the last visible film intact")
	check(copy.restore("") and not copy.visible() and copy.sweep_history[0]==1.,"Clear the glass and body together")

func trial(id:String):
	var profile:=NativeProfile.new(catalog)
	profile.path=root_path+id+".json"
	profile.data.credits=7000
	if not id in profile.data.ownedCars:profile.data.ownedCars.append(id)
	profile.data.tanks={id:{"left":5.}}
	profile.data.service={id:{"radiator@0":.81,"pump@0":.73}}
	var career:=NativeCareer.new(catalog,profile.data)
	var sim:=Drive.new()
	if not sim.start_profile(world,profile,career,id,world.spawn("strip")):
		check(false,"Open "+id)
		return
	var trip:=sim.journey
	var car=sim.player
	var cash:int=profile.data.credits
	check(not trip.refuel(car,6.) and not sim.tow_to_fuel(),"No remote purchase or free travel "+id)
	for stop in ["central","east","alpine"]:
		sim.place(Stops.bay(stop))
		car.vz=-1.
		check(not trip.refuel(car,6.),"No moving purchase")
		car.vz=0.
		car.airborne=true
		check(not trip.refuel(car,6.),"No purchase in air")
		car.airborne=false
		var goal:=trip.energy.left+1.
		check(trip.refuel(car,goal) and not trip.refuel(car,goal),"Exactly once at "+stop)
		cash-=trip.energy.rate
		check(cash==profile.data.credits and trip.energy.left==goal,"Fuel and balance "+id)
		if id=="volt":check(is_equal_approx(car.electric.soc,goal/82.),"Battery follows charge")
		if id=="aurora":check(is_equal_approx(car.powertrain.mass,car.powertrain.wetReference+.745*(goal-22.5)),"Fuel mass")
	var path=profile.path
	for stop in ["west_wash","lake_wash"]:
		sim.place(Stops.bay(stop))
		check(not trip.refuel(car,12.) and not trip.wash(car,0),"No fuel at wash or payment for clean car")
		var f=car.film
		f.soil=Vector4.ONE*.12
		var dust:=Stops.wash_price(f)
		f.soil=Vector4.ONE
		f.damp=Vector4.ONE
		f.dew=.75
		f.screen=1.
		f.sweep_history.resize(Film.MASK_SIZE)
		f.sweep_history.fill(1.)
		f.sweep_history[56]=.05
		trip.tick(car,1./60.)
		var snapshot:String=f.snapshot()
		check(sim.save_drive() and not snapshot.is_empty(),"Save the dirty car")
		var cold:=NativeProfile.new(catalog)
		var fresh:=Drive.new()
		check(cold.load_from(path) and fresh.start_profile(world,cold,NativeCareer.new(catalog,cold.data),id,Stops.bay(stop)) and fresh.player.film.snapshot()==snapshot,"Restore body and windscreen "+id)
		var bill:=Stops.wash_price(f)
		check(bill>dust and bill==Stops.WASH_MAX and not trip.wash(car,dust),"Quote tied to dirt")
		profile.path=path+"/out"
		check(not trip.wash(car,bill) and f.visible() and profile.data.credits==cash,"Failed wash rolled back")
		check(profile.data.native.valley.coats.get(id)==snapshot,"Failed payment keeps saved grime")
		profile.path=path
		check(trip.wash(car,bill) and not f.visible() and not trip.wash(car,bill),"Paid wash once")
		check(cold.load_from(path) and not cold.data.native.valley.coats.has(id) and cold.data.credits==cash-bill,"Clear persisted grime and charge in the same save")
		cash-=bill
		check(cash==profile.data.credits and sim.deposits[id]==f,"Clean same mounted film")
	sim.place(Stops.bay("works_shop"))
	var kit=car.service
	var wear=kit.loss.pump
	var price:int=kit.price("radiator")
	check(not trip.repair(car,["radiator"],price-1),"No forged price")
	check(not trip.repair(car,["radiator","radiator"],price*2),"No duplicate replacement")
	var cooling:float=car.powertrain.effects.cooling
	profile.data.credits=0
	check(not trip.repair(car,["radiator"],price) and kit.loss.radiator>.8,"Unaffordable")
	profile.data.credits=cash
	profile.path=path+"/out"
	check(not trip.repair(car,["radiator"],price) and kit.loss.radiator>.8 and profile.data.credits==cash,"Failed repair rolled back")
	profile.path=path
	check(trip.repair(car,["radiator"],price) and not trip.repair(car,["radiator"],price),"Exactly one repair")
	cash-=price
	check(kit.loss.pump==wear and kit.loss.radiator==0. and car.powertrain.effects.cooling>cooling,"Live effects, other wear retained")
	check(profile.data.credits==cash and trip.energy.left==8.,"No tank reset")
	var lobby:=Energy.new(id,profile.data)
	lobby.delivery=true
	check(lobby.purchase(profile,10.),"Lobby purchase")
	cash-=lobby.rate*3
	var saved:=NativeProfile.new(catalog)
	check(saved.load_from(path) and saved.data.credits==cash and absf(saved.data.tanks[id].left-10.)<.00001,"Reload "+id)
	check(not saved.data.service[id].has("radiator@0") and saved.data.service[id]["pump@0"]>.72,"Reload wear")
