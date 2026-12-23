extends RefCounted

## Construct once at grid creation. No reference to player progress, lap time,
## placement, wallet or difficulty. A promotion changes the driver, not the car.
const Tuning = preload("res://scripts/domain/native_tuning.gd")
const CLASSES := ["C","B","A","S","X"]

static func _prepared(stock: Dictionary, reference: Dictionary) -> Dictionary:
	# Fit the same purchased tiers, but start from this model's own ratios,
	# alignment and engine map. Never put a clutch or turbo on an EV.
	var setup := Tuning.factory_setup(stock)
	for key in setup.installed:
		setup.installed[key] = reference.installed.get(key,0)
	for key in setup.components:
		if stock.powertrain.electric and key in ["induction","clutch"]: continue
		setup.components[key] = reference.components.get(key,0)
	setup.compound = reference.compound
	var car := Tuning.tuned_car(stock,setup.installed)
	car.setup = setup
	car.powertrain = Tuning.drivetrain(car,setup)
	return car

static func _inspect(car: Dictionary, event: Dictionary, rules: Dictionary) -> Dictionary:
	var parts: Dictionary = car.setup.installed.duplicate()
	parts.components = car.setup.components
	return Tuning.inspection(car,car.setup,parts,event,rules)

static func _performance(car: Dictionary, entry: Dictionary, drag: bool, venue: String) -> Dictionary:
	var m: Dictionary = entry.forecast.model
	var top: float = entry.forecast.topKmh
	# Estimate usable acceleration at road speeds. Peak kW alone drastically
	# overstates how fast a single-speed electric car is on a long straight.
	var pull := 0.0
	for speed: float in [10.,23.,36.]:
		var force := 0.0
		for gear in range(1, int(m.gears)+1):
			force = maxf(force,Tuning.wheel_force(m,speed,gear))
		var limit: float = car.phys.grip * (1.75 if m.drive=="AWD" else 1.32)
		pull += clampf((force-m.rolling-m.drag*speed*speed)/m.mass,0.0,limit)
	# Relative indices, not a second driving model. Weight the fast port
	# straight and the technical Sierra bends differently.
	var corner := sqrt(float(car.phys.grip)*(1.0+car.phys.down*1250.)/8.)
	var straight := top/240.
	var launch := sqrt(maxf(.01,pull/20.))
	var speed_weight := .33 if venue=="port-aurora" else .18 if venue=="sierra-alta" else .24
	var pace: float = straight*speed_weight + launch*.22 + corner*(.68-speed_weight) + car.phys.brake/14.*.10
	if drag: pace = launch*.80 + minf(straight,.94)*.20
	return {"pace":pace, "top":top, "launch":launch, "rating":entry.rating, "group":CLASSES.find(entry.classId)}

static func _distance(a: Dictionary, b: Dictionary, drag: bool) -> float:
	var delta: int = absi(a.rating-b.rating)
	if delta>72 or absi(a.group-b.group)>1: return INF
	if a.group>=3 and b.group<3: return INF
	var gap := absf(b.pace/a.pace - 1.)
	var speed := absf(b.top/maxf(a.top,1.) - 1.)
	var pull := absf(b.launch/a.launch - 1.)
	if speed > (.21 if drag else .16): return INF
	# A car from the category above can contest a hypercar when it also
	# has comparable speed on the straight. Never promote a weaker entry.
	var upper := .15 if a.group==3 and b.group==4 else .095
	if drag and gap>.075 or not drag and (b.pace/a.pace<.905 or b.pace/a.pace>1.+upper): return INF
	if drag and pull>.09: return INF
	return gap + speed*.23 + pull*.14 + delta*.00055

static func roster(catalog: Dictionary, player: Dictionary, venue: Dictionary, event: Dictionary = {}, stock_only: bool = false) -> Array:
	var cars: Array = catalog.cars
	# A test-car seat is never eligible for an AI, even in a one-model field.
	if player.id=="traccia":
		return cars.filter(func(item):return item.id in ["aurora","nord","kerbside"])
	var prescribed := str(event.get("rivalCar",""))
	for car in cars:
		if car.id==prescribed: return [car]
	var reference := _inspect(player,event,catalog.regulations)
	var drag: bool = event.get("mode",venue.get("mode","circuit"))=="drag"
	var benchmark := _performance(player,reference,drag,venue.id)
	var entries: Array = []
	var same := {}
	for stock in cars:
		if event.has("monocupCar") and event.monocupCar!=stock.id: continue
		var candidate: Dictionary = stock if stock_only else _prepared(stock,player.setup)
		if not stock_only and stock.id!=player.id and benchmark.group>=3 and not drag \
				and stock.get("forecast",{}).get("topKmh",0.) < benchmark.top*.84 and stock.forecast.topKmh >= benchmark.top*.76:
			# Use the garage's long gearing preset only where it actually helps.
			# Factory hardware, tyre package and the tech rules still apply.
			candidate.setup = Tuning.preset(stock,candidate.setup,"speed")
			candidate.powertrain = Tuning.drivetrain(candidate,candidate.setup)
		var entry := _inspect(candidate,event,catalog.regulations)
		if not entry.ok:
			if stock_only: continue
			candidate = stock
			entry = _inspect(candidate,event,catalog.regulations)
			if not entry.ok: continue
		if stock.id==player.id:
			same = candidate
			continue
		var distance := _distance(benchmark,_performance(candidate,entry,drag,venue.id),drag)
		if is_finite(distance) or event.has("monocupCar"):
			entries.append({"car":candidate,"distance":distance})
	entries.sort_custom(func(a,b):return a.distance<b.distance if a.distance!=b.distance else a.car.id<b.car.id)
	# A small roster cycles through equally matched machines. Never fill
	# empty seats with progressively weaker models just for variety.
	var field: Array = entries.map(func(item):return item.car)
	if same.is_empty() and reference.ok: same = player
	if not same.is_empty():
		field.insert(1 if not field.is_empty() and entries[0].distance<.115 else 0,same)
	return field
