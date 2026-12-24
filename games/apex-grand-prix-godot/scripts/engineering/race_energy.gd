extends RefCounted

# Per-car game balance. Capacity (litres or kWh), CR per unit, reference
# use per 100 km at race pace, service labour, gears and induction.
const FLEET := {
	"traccia": [52, 8, 48, 1.12, 6, false],
	"aurora": [45, 7, 40, 1.0, 6, true],
	"veloce": [57, 8, 52, 1.16, 6, true],
	"nord": [54, 8, 51, 1.11, 6, true],
	"tempest": [64, 9, 58, 1.35, 7, false],
	"pinnacle": [78, 10, 63, 1.58, 7, false],
	"kerbside": [52, 8, 42, 1.18, 6, true],
	"cinder": [74, 9, 67, 1.42, 6, false],
	"volt": [82, 2, 242, 1.33, 1, false],
	"stratos": [50, 9, 47, 1.28, 6, false],
	"apex-gt": [65, 10, 59, 1.55, 7, true],
}
const CIRCUITS := {"apex-park":1.0, "port-aurora":1.025, "sierra-alta":1.01}
const EMPTY := .00001
var id: String
var capacity: float
var electric: bool
# Keep race rebates at the base tariff even when fuel was delivered.
const Market = preload("res://scripts/engineering/fuel_market.gd")
var delivery := false
var station_id := ""
var market_slot := Market.slot()
var rate: int

func unit_price() -> float:
	if delivery:
		return _delivered(market_slot)
	if station_id!="":
		return Market.cents(rate,station_id,market_slot)*.01
	return float(rate)

func _delivered(tick: int) -> float:
	return Market.average_cents(rate,tick)*Market.DELIVERY_FACTOR*.01

func station_price(site: String, tick: int) -> String:
	return Market.display(Market.cents(rate,site,tick),unit)

var reference: float
var opening: float
var left: float
var used := 0.0
var distance := 0.0
var instant := 0.0
var flow := 0.0
var average := 0.0
var history := 0.0
var last_use := 0.0
var spent := 0
var awards := {}
var bonus := 0
var target := 0.0
var qualified := false
var unit: String
var recommended := 0.0
var route := ""
var kms := 0.0
var assist := 0.0
var credit_offset := 0.0

static func _value(v, fallback: float, maximum: float) -> float:
	if not (v is float or v is int) or not is_finite(v): return fallback
	return clampf(v,0,maximum)

static func normalize(raw) -> Dictionary:
	var clean := {}
	if not raw is Dictionary: return clean
	for car in FLEET:
		var record = raw.get(car)
		if not record is Dictionary: continue
		var size: float = FLEET[car][0]
		var wins := {}
		if record.get("awards") is Dictionary:
			for track in CIRCUITS:
				var count := int(_value(record.awards.get(track),0,1000000))
				if count>0: wins[track] = count
		var volume := _value(record.get("left"),size,size)
		clean[car] = {"left":volume, "history":_value(record.get("history"),0,650),
			"last":_value(record.get("last"),0,size), "spent":int(_value(record.get("spent"),0,1e9)),
			"awards":wins, "sponsored":_value(record.get("sponsored"),0,volume),
			"offset":_value(record.get("offset"),0,.999999)}
	return clean

func _init(car: String, data: Dictionary) -> void:
	id = car
	var spec: Array = FLEET[id]
	capacity = spec[0]
	rate = spec[1]
	reference = spec[2]
	electric = id=="volt"
	unit = "кВт·ч" if electric else "л"
	var record: Dictionary = data.get("tanks",{}).get(id,{})
	opening = record.get("left",capacity)
	left = opening
	history = record.get("history",0.0)
	last_use = record.get("last",0.0)
	spent = record.get("spent",0)
	awards = record.get("awards",{}).duplicate()
	assist = record.get("sponsored",0.0)
	credit_offset = record.get("offset",0.0)

func fraction() -> float:
	return left/capacity

static func meter(vehicle):
	var service=vehicle.get("service")
	return service.tank if service else vehicle.get("online_charge")

static func charge_fraction(vehicle) -> float:
	var trip=meter(vehicle)
	if trip and trip.electric: return trip.fraction()
	var ev=vehicle.get("electric")
	return _value(ev.get("soc"),0.,1.) if ev is Dictionary else 0.

static func charge_percent(soc:float) -> int:
	# Don't report a full battery when a short run has used less than 0.5%.
	if soc>=1.-.0000001: return 100
	if soc<=.0000001: return 0
	return clampi(roundi(100.*soc),1,99)

func display() -> String:
	return "%d %%"%charge_percent(fraction()) if electric else "%.1f л"%left

func plan(track: Dictionary, laps: int, ecu: float, practice := false) -> void:
	route = track.id
	var drag: bool = track.get("mode")=="drag"
	kms = .402 if drag else float(track.length)*.001*(2 if practice else maxi(1,laps))
	target = reference*CIRCUITS.get(route,1.0)
	var estimate := maxf(target*maxf(.78,ecu),history)
	# Include the starting grid and leave a buffer for overtaking and traffic.
	recommended = minf(capacity,ceilf(kms*estimate*.0135 + (.7 if drag else 1.0)))

func _bill(amount: float, price: float) -> int:
	# CR are integers. Carry fractional overpayment so small top-ups cost
	# exactly as much as buying the same quantity in one visit.
	return maxi(0,ceili(amount*price-credit_offset-.000001))

func quote(to: float) -> int:
	return _bill(minf(capacity,to)-opening,unit_price())

func delivery_estimate() -> int:
	# The event can finish several price periods after the starting grid.
	return _bill(used,_delivered(Market.slot()))

func _same(data: Dictionary) -> bool:
	var record: Dictionary = data.get("tanks",{}).get(id,{})
	return (absf(record.get("left",capacity)-opening)<.000001 and spent==int(record.get("spent",0))
		and absf(record.get("offset",0.)-credit_offset)<.000001)

func _record(data: Dictionary) -> void:
	if not data.has("tanks"): data.tanks={}
	data.tanks[id] = {"left":left,"history":history,"last":last_use,"spent":spent,
		"awards":awards.duplicate(),"sponsored":assist,"offset":credit_offset}

func purchase(store, to: float, aid: bool = false) -> bool:
	if not is_finite(to) or to<=opening+EMPTY or to>capacity or (id!="traccia" and not id in store.data.ownedCars): return false
	var cost := quote(to)
	var cash := int(store.data.credits)
	if aid:
		if to!=recommended or cash>=cost or recommended<=opening: return false
	elif cost>cash: return false
	if not _same(store.data): return false
	return store.transact(func():
		var updated = get_script().new(id,store.data)
		updated.left = to
		updated.spent += mini(cost,cash)
		var exact := (to-opening)*unit_price()-credit_offset
		updated.credit_offset = 0.0 if aid else clampf(cost-exact,0,.999999)
		if aid: updated.assist += maxf(0.0,exact-cash)/unit_price()
		store.data.credits -= mini(cost,cash)
		updated._record(store.data)
		return true)

func bind(car) -> void:
	if electric:
		car.electric.energyJ = opening*3600000.0
		car.electric.soc = fraction()
	else:
		# Homologation mass includes a half tank. Recompute from the original
		# value, never from the previous tick's mass.
		var m: Dictionary = car.powertrain
		if not m.has("wetReference"): m.wetReference=m.mass
		_mass(m)

func _mass(m: Dictionary) -> void:
	m.mass = float(m.wetReference)+(left-capacity*.5)*.745

# The game computes delivered torque after the map, cut, clutch, boost and
# heat limits. Approximate fuel from shaft work plus pumping and idle losses.
func step(car, dt: float, speed: float, shared_grid:bool=false) -> void:
	distance += speed*dt*.001
	var per_hour := 0.0
	if electric:
		per_hour = car.electric.driveKw-car.electric.regenKw
		# Network cars start with identical physics on all peers. Meter only
		# the local pilot's measured net kW over this active simulation tick.
		# A new grid resets the shared pack, never the pilot's stored kWh.
		var remaining:float=left-per_hour*dt/3600.0 if shared_grid else car.electric.energyJ/3600000.0
		left = clampf(remaining,0,capacity)
	elif left>0 and car.engine_running:
		var m: Dictionary = car.powertrain
		var revs := clampf(car.rev_frac,0,1.05)
		var pedal := clampf(car.drive_pedal,0,1)
		var coast: bool = car.selector!=0 and pedal<.012 and speed>3 and revs>.265 and car.shift_flash<=0 and not car.reverse
		if not coast:
			var kw: float = car.driveline_torque_nm*maxf(m.idle,revs*m.redline)*TAU/60000.0
			var enrich := 1.0+.19*pow(revs,4)+.09*pedal*pedal+.45*maxf(0,m.ecu-1)
			var cold := 1.0+.13*clampf((70.0-car.thermal.coolant)/50.0,0,1)
			var idle := reference*.034*(1+revs*revs*2.7)
			var wear: float = 1.0+.45*(1.0-car.service.power)
			per_hour = (idle+.351*kw*enrich*wear)*cold
		left = maxf(0,left-per_hour*dt/3600.0)
		_mass(m)
	if left<=EMPTY: left=0.0
	used = opening-left
	flow = 0.0 if left<=0.0 or not car.engine_running else lerpf(flow,per_hour,1-exp(-dt*3.0))
	instant = flow*100.0/maxf(10,speed*3.6)
	if distance>=.1: average = used*100.0/distance

func store_trip(data: Dictionary) -> bool:
	if not _same(data): return false
	last_use = used
	var prior := history
	if distance>=1.0 and average>0:
		var valid := clampf(average,reference*.6,reference*1.65)
		history = lerpf(history,valid,.3) if history>0 else valid
	var before := assist
	assist = clampf(assist-used,0,left)
	_record(data)
	# A failed disk write must be retryable without averaging twice.
	history = prior
	assist = before
	return true

func rebate_percent() -> int:
	var wins := int(awards.get(route,0))
	return 65 if wins>=7 else 50 if wins>=3 else 35

# Actual distance is not a target. Extra detours, coasting after the finish
# or repeated resets must not improve the efficiency score.
func settle(data: Dictionary, result: Dictionary, payout: Dictionary) -> void:
	if not route in CIRCUITS or result.get("carId")!=id or result.get("trackId")!=route: return
	if result.get("mode")!="circuit" or result.get("opponents",0)<1 or result.position*2>result.participants+1: return
	if result.get("resets",0)>0 or distance<kms*.94 or kms<1.0 or used<=0 or used>target*kms*.01: return
	if not payout.clean or not data.get("tanks",{}).has(id): return
	qualified=true
	var paid_units := maxf(0,used-assist)
	bonus=mini(roundi(paid_units*rate*rebate_percent()*.01),floori(payout.raceCredits*.08))
	var medals: Dictionary = data.tanks[id].awards
	medals[route]=int(medals.get(route,0))+1
	data.credits+=bonus
	payout.credits+=bonus
	payout.bonusCredits+=bonus
