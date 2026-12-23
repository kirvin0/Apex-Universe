extends RefCounted
## Physical role names match the shipped GLBs and existing key bindings.
## One set of detents per car per stint. Never write into a homologated setup.
const BIAS := "fan_dial"
const TC := "temperature_dial"
const SPECIAL := "distribution_dial"
const ABS := "abs_switch"
const MAP := "map_switch"
const PIT := "pit_switch"
const RESET := "base_switch"
const DIALS := [BIAS,TC,SPECIAL]
const BUTTONS := [ABS,MAP,PIT,RESET]
const LIMIT_KMH := 60.0
const MAP_MODES := ["Гонка","Экономия","Дождь"]
const ABS_MODES := ["Обычная","Спорт","Выкл."]
# Parameter, default (used only for non-setup controls), low, high, increment,
# cap engraving, name and a description of clockwise rotation.
const PROFILES := {
 "traccia":["rearPhase",0,-2,2,1,"4WS","Подруливание задней оси","Минус уменьшает радиус поворота, плюс смягчает смену направления."],
	"aurora": ["fanDuty",70,30,100,10,"FAN","Вентилятор мотора","Вентилятор лучше охлаждает мотор, но забирает часть мощности."],
	"veloce": ["shiftFirmness",0,-2,2,1,"DCT","Скорость смены передач","Быстрее смыкаются сцепления, резче возвращается тяга."],
	"nord": ["powerLock",35,0,80,5,"LSD","Блокировка под газом","Под газом машина устойчивее, но поворачивает менее охотно."],
	"tempest": ["overrun",100,40,160,20,"EB","Торможение мотором","Отпустите газ, и мотор сильнее затормозит задние колёса."],
	"pinnacle": ["wingTravel",100,0,100,20,"AERO","Ход активного крыла","Крыло сильнее опускается на прямой и поднимается при торможении."],
	"kerbside": ["frontSplit",50,20,80,5,"AWD","Тяга на передней оси","Больше тяги спереди, меньше на задней оси."],
	"cinder": ["response",100,50,150,10,"GAS","Отклик газа","Тяга нарастает быстрее при том же пределе мощности."],
	"volt": ["regen",60,0,100,10,"REG","Рекуперация","Сильнее замедление накатом, если батарея принимает заряд."],
	"stratos": ["coastLock",20,0,80,5,"COAST","Блокировка на сбросе","На сбросе газа заднюю ось меньше уводит, но машина хуже поворачивает."],
	"apex-gt": ["migration",0,-4,4,1,"MIG","Смещение при торможении","При сильном торможении плюс переносит усилие вперёд, минус — назад."],
}
const HELP := {
	BIAS:"Больше усилия на передней оси, меньше на задней.",
	TC:"Больше помощи при пробуксовке, мягче разгон на выходе.",
	ABS:"В спорте колёса сильнее проскальзывают. Без ABS можно заблокировать колёса.",
	MAP:"Гонка даёт всю тягу. Экономия и дождь смягчают газ и снижают нагрев.",
	PIT:"Ограничивает тягу у 60 км/ч. На въезде тормозите сами.",
	RESET:"Вернуть регулировки к значениям на старте заезда.",
}
var profile: Array
var base: Dictionary
var values: Dictionary
var ranges := {}
var abs_mode := 0
var map_mode := 0
var limited := false
var locked := false
var fan_ratio := 1.0
var engine_brake := 1.0
var shift_scale := 1.0
var response := 1.0
var migration := 0.0
var revision := 0

func _init(spec: Dictionary,setup: Dictionary={},fixed:=false) -> void:
	configure(spec,setup,fixed)

func configure(spec: Dictionary,setup: Dictionary,fixed:=false) -> void:
	locked = fixed
	profile = PROFILES.get(spec.get("id",""),PROFILES.aurora)
	var params: Dictionary = setup.get("values",spec.get("setup",{}).get("values",{}))
	base = params.duplicate()
	base.brakeBias = params.get("brakeBias",60.0)
	base.tc = params.get("tc",.8)
	base[profile[0]] = params.get(profile[0],profile[1])
	ranges[BIAS] = ["brakeBias",48.0,72.0,1.0]
	ranges[TC] = ["tc",0.0,1.0,.1]
	ranges[SPECIAL] = [profile[0],profile[2],profile[3],profile[4]]
	for param in spec.get("schema",[]):
		for row in ranges.values():
			if row[0]==param.key:
				row[1]=param.min
				row[2]=param.max
	values = base.duplicate()
	_restore()

func _restore() -> void:
	values.merge(base,true)
	abs_mode=0
	map_mode=0
	limited=false
	fan_ratio=1.0
	engine_brake=1.0
	shift_scale=1.0
	response=1.0
	migration=0.0
	revision+=1

func adjust(role: String, step:=0) -> bool:
	if locked: return false
	if role in ranges:
		var row: Array = ranges[role]
		var current := float(values[row[0]])
		var next := current + float(row[3])*(step if step else 1)
		if not step and is_equal_approx(current,row[2]): next = row[1]
		values[row[0]] = clampf(snappedf(next,.0001),row[1],row[2])
	elif step: return false
	elif role==ABS: abs_mode=(abs_mode+1)%3
	elif role==MAP: map_mode=(map_mode+1)%3
	elif role==PIT: limited=not limited
	elif role==RESET:
		_restore()
		return true
	else: return false
	fan_ratio = float(values.get("fanDuty",70))/maxf(1,base.get("fanDuty",70))
	engine_brake = float(values.get("overrun",100))*.01
	shift_scale = 1.0-.17*float(values.get("shiftFirmness",0))
	response = float(values.get("response",100))*.01
	migration = float(values.get("migration",0))*.01
	revision+=1
	return true

func fraction(role: String) -> float:
	var row: Array = ranges[role]
	return clampf(inverse_lerp(row[1],row[2],values[row[0]]),0,1)

func demand(pedal: float, velocity: float) -> float:
	# Limit requested torque, never write vehicle speed or apply the brakes.
	var target := pedal
	if map_mode==1: target=.88*pedal*lerpf(.72,1,pedal)
	elif map_mode==2: target=.74*pedal*lerpf(.45,1,pedal)
	if limited: target *= 1.0-smoothstep(LIMIT_KMH-3.0,LIMIT_KMH,velocity*3.6)
	return target

func caption(role: String) -> String:
	match role:
		BIAS: return "Баланс тормозов"
		TC: return "Контроль тяги"
		SPECIAL: return profile[6]
		ABS: return "ABS"
		MAP: return "Режим тяги"
		PIT: return "Пит-лимитер"
		RESET: return "Сброс регулировок"
	return ""

func help(role: String) -> String:
	return profile[7] if role==SPECIAL else HELP.get(role,"")

func reading(role: String) -> String:
	match role:
		BIAS: return "%.1f %% вперёд"%values.brakeBias
		TC: return "%d %%"%roundi(values.tc*100) if values.tc>0 else "Выкл."
		SPECIAL:
			var n:=float(values[profile[0]])
			if profile[0]=="rearPhase":return "%+d"%roundi(n)
			if profile[0]=="migration": return "%+d п. п."%roundi(n)
			if profile[0]=="shiftFirmness": return ["Плавно","Мягко","Стандарт","Быстро","Спринт"][int(n)+2]
			return "%d %%"%roundi(n)
		ABS: return ABS_MODES[abs_mode]
		MAP: return MAP_MODES[map_mode]
		PIT: return "60 км/ч" if limited else "Выкл."
		RESET: return "Как на старте"
	return ""
