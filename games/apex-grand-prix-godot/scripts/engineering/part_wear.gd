extends RefCounted

# Wear is a consumed fraction. Only the local player's installed hardware is
# sampled. A setup is a recipe, not a second copy of the hardware.
const Energy = preload("res://scripts/engineering/race_energy.gd")
var tank: Energy
var electric := false
var dct := false
var pack_temp := 25.0
var charge_rate := 0.0
var regen_rate := 0.0
var knocks := 0
var impact_delay := 0.0
var load_scale := 1.0
var driven_axles := "RWD"
const CORNERS := ["FL","FR","RL","RR"]
const LOCATIONS := ["передняя левая","передняя правая","задняя левая","задняя правая"]
const DAMPERS := ["Передний левый","Передний правый","Задний левый","Задний правый"]
const TYRES := ["road","sport","soft","hard"]
# Name, assembly, stock price, inventory slot, cause and effect.
const PARTS := {
	"oil":["Моторное масло","engine",45,"","На высоких оборотах масло нагревается. Старое масло хуже защищает вкладыши, кольца и турбину."],
	"bearings":["Вкладыши коленвала","engine",240,"internals","Береги холодный мотор и меняй масло вовремя. Изношенные вкладыши повышают трение и нагрев."],
	"rings":["Поршневые кольца","engine",210,"internals","Перегрев и высокое давление снижают компрессию. При том же газе мотор отдаёт меньше мощности."],
	"turbo":["Турбина","engine",280,"induction","При форсировке растёт нагрузка на турбину. Изношенная турбина теряет наддув, особенно под полным газом."],
	"pump":["Водяной насос","engine",95,"cooling","Долгая работа у отсечки изнашивает насос. Циркуляция падает, масло и мотор греются быстрее."],
	"radiator":["Радиатор","engine",140,"cooling","Жара и выезды на обочину снижают теплоотдачу. Открой воздуховоды, если температура растёт."],
	"clutch":["Диск сцепления","gearing",150,"clutch","Старты под полным газом и резкие переключения нагревают диск. При пробуксовке обороты растут быстрее скорости."],
	"sync":["Синхронизаторы","gearing",165,"transmission","Чем больше разница оборотов при переключении, тем выше нагрузка. Изношенной коробке нужно больше времени."],
	"gearOil":["Масло коробки","gearing",55,"","При длительной нагрузке масло теряет свойства. Коробка греется, быстрее изнашиваются зубья и синхронизаторы."],
	"diff":["Главная пара","chassis",190,"","Пробуксовка и тяга на выходе из поворотов нагружают главную пару. Износ снижает тягу на колёсах."],
	"padF":["Передние колодки","brakes",65,"brakes","Частые торможения и смещение баланса вперёд стирают колодки. При малом остатке страдают диски."],
	"padR":["Задние колодки","brakes",50,"brakes","Чем больше тормозное усилие сзади, тем быстрее стираются колодки. При малом остатке страдают диски."],
	"discF":["Передние диски","brakes",125,"brakes","Высокая температура и стёртые колодки повреждают диски. Передние тормоза теряют эффективность."],
	"discR":["Задние диски","brakes",105,"brakes","Перегрев и износ колодок повреждают диски. Задние колёса слабее замедляют машину."],
	"fluid":["Тормозная жидкость","brakes",40,"","После перегревов жидкость хуже переносит жару. При повторном торможении падает давление."],
}

static func supports(id: String) -> bool:
	return Energy.FLEET.has(id)

static func definitions(id: String) -> Dictionary:
	if not supports(id): return {}
	var out := PARTS.duplicate()
	var spec: Array = Energy.FLEET[id]
	if not spec[5]: out.erase("turbo")
	if id in ["veloce","nord","tempest","traccia"]:
		out.clutch = ["Пакет сцеплений","gearing",195,"clutch","На старте и при частых переключениях диски сильно нагреваются. Если они проскальзывают, до колёс доходит меньше тяги."]
		out.sync = ["Муфты выбора передач","gearing",185,"transmission","При резких сменах передач муфты изнашиваются быстрее. Коробке нужно больше времени для включения следующей пары."]
	if id=="volt":
		for key in ["oil","bearings","rings","clutch","sync"]: out.erase(key)
		out.cells = ["Модули батареи","engine",540,"","Длительная разрядка под большим током и жара снижают отдачу батареи. Ближе к разряду лучше сбавить темп."]
		out.inverter = ["Инвертор","engine",320,"induction","Силовая электроника работает при разгоне и рекуперации. Если она перегрелась, доступная мощность падает."]
		out.rotor = ["Подшипники ротора","engine",205,"internals","На высоких оборотах и при перегреве растёт трение. Изношенные подшипники снижают отдачу моторов."]
		out.pump = ["Насос охлаждения","engine",136,"cooling","Горячие моторы нагружают насос. При износе снижается отвод тепла от моторов и инвертора."]
		out.radiator = ["Теплообменник","engine",160,"cooling","Перегрев и выезды на грунт снижают эффективность охлаждения. Следи за температурой инвертора."]
		out.gearOil = ["Масло редуктора","gearing",60,"","При длительной нагрузке масло теряет свойства и хуже защищает зубья редуктора."]
	for i in 4:
		out["damper"+CORNERS[i]]=[DAMPERS[i]+" амортизатор","suspension",60,"dampers","Неровности и перегрев ускоряют износ. Нагруженное в повороте колесо хуже держит дорогу, а шина быстрее стирается."]
		out["tyre"+CORNERS[i]]=["Шина · "+LOCATIONS[i],"chassis",50,"tyres","Следи за давлением и температурой. Скольжение ускоряет износ, а стёртый протектор снижает сцепление. У каждого состава свой ресурс."]
	for i in range(1,int(spec[4])+1):
		out["gear%d"%i] = ["Шестерни · %d-я передача"%i,"gearing",110,"transmission","Нагружается только включённая пара. Высокий момент и горячее масло ускоряют износ. Потери тяги возникают на этой передаче."]
	if id=="volt":
		out.gear1 = ["Шестерни редуктора","gearing",225,"transmission","От резких стартов и сильной рекуперации изнашиваются зубья. Чем старше масло, тем больше потери тяги."]
	else:
		out.reversePair = ["Шестерни заднего хода","gearing",125,"transmission","Включение R на ходу изнашивает шестерни и сцепление. Чем выше скорость вперёд, тем сильнее удар. Износ снижает тягу на заднем ходу."]
	return out

static func _level(definition: Array, configuration: Dictionary) -> int:
	var category: String = definition[3]
	if category=="": return 0
	if category=="tyres":
		return int(configuration.get("installed",{}).get("tyres",0))*4+maxi(0,TYRES.find(configuration.compound))
	return int(configuration.get("installed",{}).get("brakes",0) if category=="brakes" else configuration.components.get(category,0))

static func serial(key: String, tier: int) -> String:
	return "%s@%d"%[key,tier]

static func normalize(raw) -> Dictionary:
	var out := {}
	if not raw is Dictionary: return out
	for id in Energy.FLEET:
		var store = raw.get(id)
		if not store is Dictionary: continue
		var cleaned := {}
		var items := definitions(id)
		for key in items:
			var slot: String = items[key][3]
			for i in range(1 if slot=="" else 4 if slot=="brakes" else 16 if slot=="tyres" else 3):
				var tag := serial(key,i)
				var loss = store.get(tag)
				if (loss is float or loss is int) and is_finite(loss) and loss>0:
					cleaned[tag] = minf(loss,1)
		if not cleaned.is_empty(): out[id] = cleaned
	return out

var id: String
var items: Dictionary
var tier := {}
var loss := {}
var initial := {}
var values: Dictionary
var base := {}
var power := 1.0
var slip := 0.0
var front_brake := 1.0
var rear_brake := 1.0
var wheel_loads := [1.0,1.0,1.0,1.0]
var damper_loss := [0.0,0.0,0.0,0.0]
var front_support := 1.0
var rear_support := 1.0
var weakest := ""
var hardest := ""
var pending := 0.0
var peak_heat := 0.0
var peak_penalty := 0.0
var last_gear := 0
var shift_seconds := 0.0
var committed := false

func _init(car_id: String, configuration: Dictionary, bank: Dictionary) -> void:
	id = car_id
	electric = id=="volt"
	dct = id in ["nord","veloce","tempest","traccia"]
	items = definitions(id)
	values = configuration.values
	for key in items:
		tier[key] = _level(items[key],configuration)
		loss[key] = float(bank.get(id,{}).get(serial(key,tier[key]),0.0))
	initial = loss.duplicate()
	_rank()

func level(key: String) -> int:
	return floori(tier[key]/4.0) if items[key][3]=="tyres" else tier[key]

func price(key: String) -> int:
	return roundi(items[key][2]*(1+.25*level(key))*Energy.FLEET[id][3])

func delta(key: String) -> float:
	return loss[key]-initial[key]

func _rank() -> void:
	for key in items:
		if weakest=="" or loss[key]>loss[weakest]: weakest=key
		if hardest=="" or delta(key)>delta(hardest): hardest=key

func save_run(profile) -> bool:
	_rank()
	if committed: return true
	var worn := hardest!="" and delta(hardest)>0
	if not worn and (not tank or tank.used==0): return true
	committed = profile.transact(func():
		if tank and not tank.store_trip(profile.data): return false
		if not worn: return true
		write_losses(profile.data)
		return true)
	return committed

# Free drives settle energy, damage and earnings together. Do not start
# a second save transaction or finish a still-running service interval.
func write_losses(data: Dictionary) -> void:
	var bank: Dictionary = data.get("service",{})
	var store: Dictionary = bank.get(id,{})
	for key in items:
		if delta(key)>0: store[serial(key,tier[key])] = loss[key]
	if not store.is_empty():
		bank[id] = store
		data.service = bank

func replace_part(profile, configuration: Dictionary, key: String) -> bool:
	return replace_all(profile,configuration,[key])

func due() -> Array:
	var keys := items.keys().filter(func(k): return loss[k]>=.7)
	keys.sort_custom(func(a,b): return loss[a]>loss[b])
	return keys

func replace_all(profile, configuration: Dictionary, keys: Array) -> bool:
	if not id in profile.data.ownedCars or configuration.get("carId")!=id:return false
	return _replace(profile,configuration,keys)

# The driver already passed the ownership gate when mounting this live car.
# The special online car has no garage entry. Never rebuild a running motor
# from already degraded effects, or reset the fuel, heat or driver controls.
func replace_fitted(profile,car,keys:Array) -> bool:
	if car.service!=self or not car.is_player or car.spec.id!=id:return false
	if id not in profile.data.ownedCars and not (id=="traccia" and car.has_meta("traccia_seat")):return false
	if not _replace(profile,car.setup,keys):return false
	for key in keys:
		loss[key]=0.
		initial[key]=0.
	for i in 4:
		if "tyre"+CORNERS[i] in keys:car.wheel_tyre_wear[i]=0.
	car.refresh_tyre_averages()
	_rank()
	_refresh(car.powertrain.effects,car.selected_gear(),0.,car.thermal.brakes)
	return true

func _replace(profile,configuration:Dictionary,keys:Array)->bool:
	if keys.is_empty():return false
	var tags := {}
	var cost := 0
	var bank: Dictionary = profile.data.get("service",{}).get(id,{})
	for key in keys:
		if not items.has(key) or tier[key]!=_level(items[key],configuration) or loss[key]<=0: return false
		var tag := serial(key,tier[key])
		if tags.has(tag) or not is_equal_approx(bank.get(tag,0.0),loss[key]): return false
		tags[tag]=true
		cost+=price(key)
	if profile.data.credits<cost: return false
	return profile.transact(func():
		profile.data.credits-=cost
		for tag in tags: bank.erase(tag)
		return true)

# Use the actual impulse direction, not the decaying camera-shake value.
# Glancing contacts below the threshold do not incur a service charge.
func contact(strength: float, forward: float, right: float) -> void:
	if impact_delay>0 or strength<.24: return
	knocks+=1
	impact_delay=.45
	var force := pow(clampf((strength-.2)/.8,0,1),2)
	var corner: String = CORNERS[(0 if forward>=0 else 2)+(1 if right>0 else 0)]
	_damage("damper"+corner,force*.027)
	_damage("radiator",force*.032*maxf(0,forward))

func lubrication_penalty(key: String) -> float:
	return 1+(1.9 if key=="oil" else 2.0)*_worn(key)

func _damage(key: String, amount: float) -> void:
	loss[key] = minf(1,loss[key]+amount/(1.0+.28*level(key)))

func _worn(key: String) -> float:
	return smoothstep(.28,1.0,loss.get(key,0.0))

func _pair_key(gear: int) -> String:
	if gear<0: return "gear1" if electric else "reversePair"
	return "gear%d"%gear

# One selection, one synchronisation loss. The first-gear reduction is the
# game's proxy for the reverse reduction. Scale with squared mismatch speed
# (rotating energy), separately from sustained clutch slip under throttle.
func engage_reverse(heat: Dictionary, opposing_ms: float, shaft_rpm: float, pedal: float) -> float:
	if opposing_ms<.05: return 0. # Ignore stationary solver noise and projection round-off.
	var key := _pair_key(-1)
	var before: float=loss[key]
	var speed_ratio := opposing_ms/(100./3.6)
	var speed_load := speed_ratio*speed_ratio
	var shock := speed_load if electric else .65*speed_load+.35*pow(shaft_rpm/10000.,2)
	# Soften the upper tail without making all high-speed shifts identical.
	if shock>4.: shock=4.+2.*(1.-exp(-.5*(shock-4.)))
	shock *= load_scale*(1.+.65*pedal)
	var hot := 1.+clampf((heat.gearbox-105.)/55.,0.,1.)
	var teeth := shock*hot*lubrication_penalty("gearOil")
	if electric:
		# A direction change loads the same reduction and power electronics.
		_damage(key,.012*teeth)
		_damage("inverter",.006*shock*(1.+smoothstep(80.,125.,heat.inverter)))
		heat.inverter+=3.*shock
	else:
		_damage(key,(.032 if dct else .045)*teeth)
		_damage("sync",(.022 if dct else .031)*teeth)
		_damage("clutch",(.032 if dct else .024)*shock*(1.+smoothstep(150.,230.,heat.clutch)))
		heat.clutch+=12.*shock
	_damage("gearOil",.002*shock*hot)
	_damage("diff",(.003 if electric else .007)*shock)
	heat.gearbox+=(1.2 if electric else 2.4)*shock
	_rank()
	return loss[key]-before

func bind(motor: Dictionary, settings: Dictionary) -> void:
	values = settings
	base = motor.effects.duplicate()
	driven_axles = motor.drive
	load_scale = clampf(pow(float(motor.peakTorque)/(1406.0 if electric else 340.0),.35),.86,1.24)
	_refresh(motor.effects,1,0,25)

func _refresh(effects: Dictionary, gear: int, throttle: float, brake_temp: float) -> void:
	var boost := maxf(0,values.ecu-1)
	var flow := (1-.32*_worn("pump"))*(1-.38*_worn("radiator"))
	effects.cooling = base.cooling*flow
	effects.fanCooling = base.fanCooling*flow
	effects.heat = base.heat*(1+boost*2.35+.10*_worn("bearings")+.065*_worn("oil")+.13*_worn("inverter")+.07*_worn("rotor"))
	effects.gearCooling = base.gearCooling*(1-.27*_worn("gearOil"))
	shift_seconds = base.shiftTime*(1.0 if dct else 2.0 if id=="aurora" else 1.32)*(1+.87*_worn("sync")+.35*_worn("clutch"))
	effects.shiftTime = shift_seconds
	slip = _worn("clutch")*.24*throttle*throttle
	var pair := _worn(_pair_key(gear)) if gear!=0 else 0.0
	power = (1-.16*_worn("rings")-.08*_worn("bearings"))*(1-.18*_worn("turbo")*throttle)*(1-slip)
	if electric:
		power = (1-.16*_worn("cells"))*(1-.18*_worn("inverter"))*(1-.10*_worn("rotor"))
	if gear!=0: power *= (1-.13*pair)*(1-.09*_worn("diff"))
	var pressure := 1-.34*_worn("fluid")*smoothstep(215,590,brake_temp)
	front_brake = pressure*(1-.34*_worn("padF")-.21*_worn("discF"))
	rear_brake = pressure*(1-.34*_worn("padR")-.21*_worn("discR"))
	for i in 4: damper_loss[i] = _worn("damper"+CORNERS[i])
	front_support = 1-.23*(damper_loss[0]+damper_loss[1])
	rear_support = 1-.23*(damper_loss[2]+damper_loss[3])

# Work is integrated in seconds, with discrete synchronisation energy at
# engagement. These are accelerated game lifetimes, not maintenance intervals.
func step(dt: float, heat: Dictionary, effects: Dictionary, input: Dictionary, gear: int, offroad: float = 0, mode: String = "vehicle") -> void:
	impact_delay = maxf(0,impact_delay-dt)
	var gas := float(input.throttle)
	var drive := mode in ["vehicle","gearing"]
	var pair := clampi(gear,-1,Energy.FLEET[id][4]) if drive else 0
	if pair!=last_gear:
		if pair<0 or last_gear<0:
			_refresh(effects,pair,gas,heat.brakes)
		if last_gear>0 and pair>0 and not electric:
			var jump: float = absf(values["gear%d"%pair]/values["gear%d"%last_gear]-1.0)*input.rpmFraction
			_damage("sync",(.00048+.003*jump*jump)*(1+_worn("gearOil"))*(1+gas*.5)*(1+.25*float(values.get("shiftFirmness",0))))
			_damage("clutch",.00019+gas*(.00032+.001*jump))
			heat.clutch += (1.2+6*jump)*(.3+gas)
		last_gear = pair
	if pair<0 and not electric:
		# Opposing torque dissipates work even after the initial shift.
		var slip_kj := float(input.get("counterKw",0.))*dt
		heat.clutch+=slip_kj*.2
		_damage("clutch",slip_kj*.00012*(1.+smoothstep(150.,230.,heat.clutch)))
	pending += dt
	if pending>=.05:
		_integrate(pending,heat,input,pair,offroad,mode)
		_refresh(effects,pair,gas,heat.brakes)
		_rank()
		pending = 0
	heat.powerFactor *= power
	heat.brakeFactor *= lerpf(rear_brake,front_brake,values.brakeBias*.01)
	if mode=="suspension": heat.damperFactor *= (front_support+rear_support)*.5
	peak_heat = maxf(peak_heat,heat.motor if electric else heat.coolant)
	if gas>.5: peak_penalty = maxf(peak_penalty,1-heat.powerFactor)

func _integrate(dt: float, heat: Dictionary, input: Dictionary, gear: int, offroad: float, mode: String) -> void:
	var rpm := clampf(input.rpmFraction,0,1.15)
	var gas := clampf(input.throttle,0,1)
	var boost := maxf(0,values.ecu-1)
	var load: float = gas*(.25+.75*rpm)*values.ecu
	var speed := absf(input.speedKmh)/120.0
	var spin := minf(1.0,absf(input.slip))
	var work := dt*load*load_scale
	var regen := clampf(regen_rate/145.0,0,1.0) if electric else 0.0
	if electric and mode not in ["brakes","suspension","chassis"]:
		var current := maxf(charge_rate/500.0,load*.48)+regen*.32
		var temp := maxf(0,pack_temp-44)/12.0
		_damage("cells",dt*current*(.6+current)*(1+temp*temp)/8600.0)
		_damage("inverter",dt*current*(1+maxf(0,heat.inverter-98)/18)/5500)
		_damage("rotor",dt*rpm*rpm*(.2+load)*(1+maxf(0,heat.motor-119)/30)/5300)
		_damage("pump",dt*(rpm*load+current)/11000)
		_damage("radiator",dt*(speed*(.6+offroad*6)+temp*.6)/7800)
	elif mode not in ["brakes","suspension","chassis"]:
		var hot := maxf(0,heat.coolant-106)/24+maxf(0,heat.oil-122)/30
		var cold := clampf((60-heat.oil)/40,0,1)*gas*rpm
		var stress := work*(1+boost*5+1.6*smoothstep(.94,1.025,rpm))*(1+minf(1.7,hot*.55)+cold*.55)
		var friction := stress*lubrication_penalty("oil")
		_damage("oil",stress*(1+minf(.45,hot*.17))/2950)
		_damage("rings",friction*(1+boost*3)/7800)
		_damage("bearings",friction*(.55+rpm*rpm)/8300)
		if items.has("turbo"): _damage("turbo",friction*gas*(1+boost*3)/6700)
		_damage("pump",dt*rpm*rpm*(1+.55*hot)/6700 if gas>.01 or speed>.02 else 0)
		_damage("radiator",dt*(speed*(.6+offroad*6)+hot*.6)/7800)
	if gear!=0:
		var torque: float = (work+dt*regen*.45)*(1+maxf(0,heat.gearbox-110)/13)
		var flash := smoothstep(0,.8,spin)+maxf(0,1-speed*6)
		if not electric: _damage("clutch",work*(.16+4*flash+slip*12)*(1+maxf(0,heat.clutch-155)/25)/1600)
		_damage("gearOil",(torque+dt*speed*.2)/2600)
		_damage(_pair_key(gear),torque*lubrication_penalty("gearOil")*(1+spin)/(7200 if electric else 2100))
		var split := absf(float(values.get("frontSplit",50))-50.0)*.01 if driven_axles=="AWD" else 0.0
		var lock := float(values.get("powerLock",35))*.01
		_damage("diff",torque*(1+spin*(1.2+lock*2)+split)/5700)
	if mode in ["brakes","vehicle","gearing"]:
		var energy: float = dt*speed*clampf(input.brake,0,1)*values.brakeForce*.01
		var drag_brake: float = dt*speed*float(input.get("rearLock",0))*.44
		var bias := float(values.brakeBias)*.01
		var fade := maxf(0,heat.brakes-420)/175
		_damage("fluid",energy*(1+fade*fade*4)/1300)
		for axle in ["F","R"]:
			var share := bias if axle=="F" else 1-bias
			var strain: float = (energy*share+(drag_brake if axle=="R" else 0.0))*(1+fade*share*3)
			_damage("pad"+axle,strain/280)
			_damage("disc"+axle,strain*(1+5*_worn("pad"+axle))/1040)
	if mode in ["vehicle","chassis","suspension"]:
		for axle in ["F","R"]:
			var impact: float = input.roadLoad+offroad*.6+float(input.brake if axle=="F" else gas)*.07
			var heat_load := maxf(0,heat["damper"+axle]-100)/35
			var travel := clampf(100.0/float(values["ride"+axle]),.72,1.5)
			var damping: float = (values["bump"+axle]+values["rebound"+axle])*.1
			var cycle: float = dt*speed*impact*(1+heat_load)*values["spring"+axle]/70/1300*travel*(.65+.35*damping)
			var start := 0 if axle=="F" else 2
			for i in range(start,start+2):
				_damage("damper"+CORNERS[i],cycle*clampf(wheel_loads[i],.1,2.4))
