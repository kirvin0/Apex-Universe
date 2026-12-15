extends RefCounted

# Wear is a consumed fraction. Only the local player's installed hardware is
# sampled. A setup is a recipe, not a second copy of the hardware.
const PILOTS := {"aurora":6}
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
	return PILOTS.has(id)

static func definitions(id: String) -> Dictionary:
	if not supports(id): return {}
	var out := PARTS.duplicate()
	for i in 4:
		out["damper"+CORNERS[i]]=[DAMPERS[i]+" амортизатор","suspension",60,"dampers","Неровности и перегрев ускоряют износ. Нагруженное в повороте колесо хуже держит дорогу, а шина быстрее стирается."]
		out["tyre"+CORNERS[i]]=["Шина · "+LOCATIONS[i],"chassis",50,"tyres","Следи за давлением и температурой. Скольжение ускоряет износ, а стёртый протектор снижает сцепление. У каждого состава свой ресурс."]
	for i in range(1,PILOTS[id]+1):
		out["gear%d"%i] = ["Шестерни · %d-я передача"%i,"gearing",110,"transmission","Нагружается только включённая пара. Высокий момент и горячее масло ускоряют износ. Потери тяги возникают на этой передаче."]
	return out

static func _level(definition: Array, configuration: Dictionary) -> int:
	var category: String = definition[3]
	if category=="": return 0
	if category=="tyres":
		return int(configuration.installed.tyres)*4+maxi(0,TYRES.find(configuration.compound))
	return int(configuration.installed.brakes if category=="brakes" else configuration.components.get(category,0))

static func serial(key: String, tier: int) -> String:
	return "%s@%d"%[key,tier]

static func normalize(raw) -> Dictionary:
	var out := {}
	if not raw is Dictionary: return out
	for id in PILOTS:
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
	return roundi(items[key][2]*(1+.25*level(key)))

func delta(key: String) -> float:
	return loss[key]-initial[key]

func _rank() -> void:
	for key in items:
		if weakest=="" or loss[key]>loss[weakest]: weakest=key
		if hardest=="" or delta(key)>delta(hardest): hardest=key

func save_run(profile) -> bool:
	_rank()
	if committed or hardest=="" or delta(hardest)<=0: return true
	committed = profile.transact(func():
		var bank: Dictionary = profile.data.get("service",{})
		var store: Dictionary = bank.get(id,{})
		for key in items:
			if delta(key)>0: store[serial(key,tier[key])] = loss[key]
		bank[id] = store
		profile.data.service = bank
		return true)
	return committed

func replace_part(profile, configuration: Dictionary, key: String) -> bool:
	if not items.has(key) or not id in profile.data.ownedCars or configuration.get("carId")!=id: return false
	var tag := serial(key,tier[key])
	var cost := price(key)
	if tier[key]!=_level(items[key],configuration) or loss[key]<=0.0: return false
	return profile.transact(func():
		var bank: Dictionary = profile.data.get("service",{}).get(id,{})
		if profile.data.credits<cost or not is_equal_approx(bank.get(tag,0.0),loss[key]): return false
		profile.data.credits -= cost
		bank.erase(tag)
		return true)

func lubrication_penalty(key: String) -> float:
	return 1+(1.9 if key=="oil" else 2.0)*_worn(key)

func _damage(key: String, amount: float) -> void:
	loss[key] = minf(1,loss[key]+amount/(1.0+.28*tier[key]))

func _worn(key: String) -> float:
	return smoothstep(.28,1.0,loss[key])

func bind(motor: Dictionary, settings: Dictionary) -> void:
	values = settings
	base = motor.effects.duplicate()
	_refresh(motor.effects,1,0,25)

func _refresh(effects: Dictionary, gear: int, throttle: float, brake_temp: float) -> void:
	var boost := maxf(0,values.ecu-1)
	var flow := (1-.32*_worn("pump"))*(1-.38*_worn("radiator"))
	effects.cooling = base.cooling*flow
	effects.fanCooling = base.fanCooling*flow
	effects.heat = base.heat*(1+boost*2.35+.10*_worn("bearings")+.065*_worn("oil"))
	effects.gearCooling = base.gearCooling*(1-.27*_worn("gearOil"))
	shift_seconds = base.shiftTime*2.0*(1+.87*_worn("sync")+.35*_worn("clutch"))
	effects.shiftTime = shift_seconds
	slip = _worn("clutch")*.24*throttle*throttle
	var pair := _worn("gear%d"%gear) if gear>0 else 0.0
	power = (1-.16*_worn("rings")-.08*_worn("bearings"))*(1-.18*_worn("turbo")*throttle)*(1-slip)
	if gear>0: power *= (1-.13*pair)*(1-.09*_worn("diff"))
	var pressure := 1-.34*_worn("fluid")*smoothstep(215,590,brake_temp)
	front_brake = pressure*(1-.34*_worn("padF")-.21*_worn("discF"))
	rear_brake = pressure*(1-.34*_worn("padR")-.21*_worn("discR"))
	for i in 4: damper_loss[i] = _worn("damper"+CORNERS[i])
	front_support = 1-.23*(damper_loss[0]+damper_loss[1])
	rear_support = 1-.23*(damper_loss[2]+damper_loss[3])

# Work is integrated in seconds, with discrete synchronisation energy at
# engagement. These are accelerated game lifetimes, not maintenance intervals.
func step(dt: float, heat: Dictionary, effects: Dictionary, input: Dictionary, gear: int, offroad: float = 0, mode: String = "vehicle") -> void:
	var gas := float(input.throttle)
	var drive := mode in ["vehicle","gearing"]
	var pair := clampi(gear,1,PILOTS[id]) if drive else 0
	if pair!=last_gear:
		if last_gear>0 and pair>0:
			var jump: float = absf(values["gear%d"%pair]/values["gear%d"%last_gear]-1.0)*input.rpmFraction
			_damage("sync",(.00048+.003*jump*jump)*(1+_worn("gearOil"))*(1+gas*.5))
			_damage("clutch",.00019+gas*(.00032+.001*jump))
			heat.clutch += (1.2+6*jump)*(.3+gas)
		last_gear = pair
	pending += dt
	if pending>=.05:
		_integrate(pending,heat,input,pair,offroad,mode)
		_refresh(effects,pair,gas,heat.brakes)
		_rank()
		pending = 0
	heat.powerFactor *= power
	heat.brakeFactor *= lerpf(rear_brake,front_brake,values.brakeBias*.01)
	if mode=="suspension": heat.damperFactor *= (front_support+rear_support)*.5
	peak_heat = maxf(peak_heat,heat.coolant)
	if gas>.5: peak_penalty = maxf(peak_penalty,1-heat.powerFactor)

func _integrate(dt: float, heat: Dictionary, input: Dictionary, gear: int, offroad: float, mode: String) -> void:
	var rpm := clampf(input.rpmFraction,0,1.15)
	var gas := clampf(input.throttle,0,1)
	var boost := maxf(0,values.ecu-1)
	var load: float = gas*(.25+.75*rpm)*values.ecu
	var speed := absf(input.speedKmh)/120.0
	var spin := minf(1.0,absf(input.slip))
	var work := dt*load
	if not mode in ["brakes","suspension","chassis"]:
		var hot := maxf(0,heat.coolant-106)/24+maxf(0,heat.oil-122)/30
		var cold := clampf((60-heat.oil)/40,0,1)*gas*rpm
		var stress := work*(1+boost*5+1.6*smoothstep(.94,1.025,rpm))*(1+minf(1.7,hot*.55)+cold*.55)
		var friction := stress*lubrication_penalty("oil")
		_damage("oil",stress*(1+minf(.45,hot*.17))/2950)
		_damage("rings",friction*(1+boost*3)/7800)
		_damage("bearings",friction*(.55+rpm*rpm)/8300)
		_damage("turbo",friction*gas*(1+boost*3)/6700)
		_damage("pump",dt*rpm*rpm*(1+.55*hot)/6700 if gas>.01 or speed>.02 else 0)
		_damage("radiator",dt*(speed*(.6+offroad*6)+hot*.6)/7800)
	if gear>0:
		var torque: float = work*(1+maxf(0,heat.gearbox-110)/13)
		var flash := smoothstep(0,.8,spin)+maxf(0,1-speed*6)
		_damage("clutch",work*(.16+4*flash+slip*12)*(1+maxf(0,heat.clutch-155)/25)/1600)
		_damage("gearOil",(torque+dt*speed*.2)/2600)
		_damage("gear%d"%gear,torque*lubrication_penalty("gearOil")*(1+spin)/2100)
		_damage("diff",torque*(1+spin*2)/5700)
	if mode in ["brakes","vehicle","gearing"]:
		var energy: float = dt*speed*clampf(input.brake,0,1)*values.brakeForce*.01
		var bias := float(values.brakeBias)*.01
		var fade := maxf(0,heat.brakes-420)/175
		_damage("fluid",energy*(1+fade*fade*4)/1300)
		for axle in ["F","R"]:
			var share := bias if axle=="F" else 1-bias
			var strain: float = energy*share*(1+fade*share*3)
			_damage("pad"+axle,strain/280)
			_damage("disc"+axle,strain*(1+5*_worn("pad"+axle))/1040)
	if mode in ["vehicle","chassis","suspension"]:
		for axle in ["F","R"]:
			var impact: float = input.roadLoad+offroad*.6+float(input.brake if axle=="F" else gas)*.07
			var heat_load := maxf(0,heat["damper"+axle]-100)/35
			var cycle: float = dt*speed*impact*(1+heat_load)*values["spring"+axle]/70/1300
			var start := 0 if axle=="F" else 2
			for i in range(start,start+2):
				_damage("damper"+CORNERS[i],cycle*clampf(wheel_loads[i],.1,2.4))
