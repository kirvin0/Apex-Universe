extends RefCounted
## The one way lane has no tyre supplier or free replacement. Read real
## contact temperatures, pressure and wear. Only the garage's parc fermé
## settings can be changed here. A fixed specification is read-only.
const Tune=preload("res://scripts/domain/native_tuning.gd")
const FIELDS:=["pressureF","pressureR","brakeBias","brakeForce","tc"]

static func take(car)->Dictionary:
	var tyres:={"wheels":[],"targets":[]}
	for k in ["pressureF","pressureR"]:
		tyres.targets.append(car.setup.values[k])
	for i in 4:
		tyres.wheels.append([car.wheel_tyre_pressure[i],car.wheel_tyre_temp[i],car.wheel_tyre_wear[i]])
	return tyres

static func clean(v)->Dictionary:
	if not v is Dictionary:return {}
	var targets=v.get("targets")
	var wheels=v.get("wheels")
	if not targets is Array or targets.size()!=2 or not wheels is Array or wheels.size()!=4:return {}
	var out:={"targets":[],"wheels":[]}
	for i in targets:
		var t:=Tune.number(i)
		if t<=0. or t>100.:return {}
		out.targets.append(t)
	for row in wheels:
		if not row is Array or row.size()!=3:return {}
		var p:=Tune.number(row[0],-1.)
		var t:=Tune.number(row[1],-1000.)
		var w:=Tune.number(row[2],-1.)
		if p<=0. or p>220. or t < -120. or t>1200. or w<0. or w>1.:return {}
		out.wheels.append([p,t,w])
	return out

static func schema(d)->Dictionary:
	var car=d.player
	var trip=d.journey
	if not trip or car.network_stock or car.spec.id not in trip.store.data.ownedCars:return {}
	var fields:={}
	for variable in car.spec.get("schema",[]):
		var key:String=variable.key
		if key in Tune.PARC_ALLOWED and key in FIELDS:fields[key]=variable
	return fields

static func save(d,requested:Dictionary,expected:Dictionary)->bool:
	if d.state!="paused" or not d.bays.parked(d):return false
	var allowed:=schema(d)
	if allowed.is_empty() or requested.is_empty():return false
	var car=d.player
	var trip=d.journey
	var owner=trip.career
	var profile=trip.store
	var id:String=car.spec.id
	if not is_same(owner.profile,profile.data) or owner.active_setup(id)!=expected:return false
	if not car.is_player or not car.service or car.service.tank!=trip.energy:return false
	var updated:Dictionary=expected.duplicate(true)
	var changes:={}
	for key in requested:
		if not allowed.has(key):return false
		var field:Dictionary=allowed[key]
		var value:=Tune.number(requested[key],INF)
		if value<field.min or value>field.max:return false
		if is_equal_approx(value,expected.values[key]):continue
		if absf(value-field.min-snappedf(value-field.min,field.step))>.00001:return false
		updated.values[key]=value
		changes[key]=value
	if changes.is_empty() or not trip.settle(car):return false
	var success:bool=profile.transact(func():
		if not is_same(profile.data,owner.profile) or not d.bays.parked(d):return false
		if int(profile.data.get("native",{}).get("valley",{}).get("generation",0))!=trip.records.generation:return false
		if id not in profile.data.get("upgrades",{}) or owner.active_setup(id)!=expected:return false
		return owner.update_setup(id,updated))
	if not success:return false
	# Keep the vehicle, contact histories, engine, limiter, panel overrides,
	# gear, coating and fuel ledger in place. Configure only the edited fields.
	var current:Dictionary=owner.active_setup(id)
	var power:=Tune.drivetrain(car.spec,current)
	for k in changes:
		var value=current.values[k]
		car.setup.values[k]=value
		if car.driver_panel:
			car.driver_panel.base[k]=value
			car.driver_panel.values[k]=value
	if car.driver_panel:car.driver_panel.revision+=1
	car.powertrain.rolling=power.rolling
	car._refresh_tyre_pressure()
	return true
