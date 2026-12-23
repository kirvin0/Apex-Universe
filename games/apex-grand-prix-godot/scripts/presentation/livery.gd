extends RefCounted
## One JSON-safe integer per car for disk, lobby, circuit and Valley. Preserve
## the first 540 codes exactly, including their original default stripe width.
const Film=preload("res://scripts/presentation/factory_film.gd")
const PATTERNS:=["Без винила","Две полосы","Асимметрия","Когти","Шашки","Горизонт",
	"Спринт","Каскад","Разлом","Пульс","Ралли","Вершины","Пит-лейн","Росчерк"]
const INKS:=["f8f6ea","141722","b4beca","ffd067","ff532e","cf164b","ab7dff","2e80ff","26e9ca","bdfa35"]
const COLORS:=["Белый","Графит","Серебро","Янтарь","Оранжевый","Малиновый","Сиреневый","Синий","Бирюзовый","Лайм"]
const COATS:=["Глянец","Сатин","Матовый"]
const SIZES:=["Узкий","Обычный","Широкий"]
const SYMBOLS:=["Без наклейки","Разряд","Крыло","Апекс","Турбина","Поршень","Финиш","Протектор","Цель","Стрела","Спидометр","Огонь","Венок",
	"Перевал","Волна","Лес","Затмение","Компас","Вулкан","Север","Снежинка","Луна","Закат","Кристалл","Звезда",
	"Лиса","Сокол","Кобра","Акула","Волк","Пантера","Жук","Олень","Сова","Скат","Медведь","Рысь"]
const COUNT:=540
const OFFSET:=1000
const KEYS:=["brand","bands","number","plate","side","hood","side_ink","hood_ink","side_size","hood_size","side_y","hood_z","faces","digit_ink"]
const RADIX:=[2,4,102,3,37,37,10,10,3,3,3,3,3,10]
const BASES:=14*10*3*3
const LIMIT:=OFFSET+BASES*2*4*102*3*37*37*10*10*3*3*3*3*3*10
# Number centre (longitudinal, height), width. Side panel usable z/y
# range. Hood centre z, maximum stamp width, fore-aft adjustment.
const FIT:={
	"aurora":[-.096,.603,.35, -.73,.58,.604,.43, 1.49,.62,.155],
	"veloce":[.148,.54,.42, -.805,.76,.546,.424, 1.51,.64,.17],
	"nord":[-.137,.454,.442, -.914,.78,.495,.47, 1.58,.65,.16],
	"tempest":[.283,.404,.385, -.343,.762,.408,.378, 1.71,.56,.14],
	"pinnacle":[.464,.365,.255, -.36,.636,.361,.198, 1.704,.48,.12],
	"kerbside":[.247,.65,.414, -.592,.63,.639,.448, 1.779,.505,.063],
	"cinder":[.135,.478,.415, -.642,.716,.509,.446, 1.925,.685,.108],
	"volt":[.298,.479,.395, -.796,.61,.524,.426, 1.66,.582,.126],
	"stratos":[.17,.363,.395, -.408,.556,.381,.349, 1.438,.55,.124],
	"apex-gt":[.285,.346,.378, -.335,.603,.362,.331, 1.644,.61,.146]
}

static func valid(value)->int:
	if (value is int or value is float) and value>=0 and value<LIMIT and int(value)==value:
		if value<COUNT or value>=OFFSET:return int(value)
	return 0

static func read(settings:Dictionary,id:String)->int:
	var cars=settings.get("liveries")
	return valid(cars.get(id)) if cars is Dictionary else 0

static func encode(pattern:int,ink:int,coat:int,width:int)->int:
	return pattern+6*(ink+10*(coat+3*((width+2)%3)))

static func decode(code:int)->Vector4i:
	if code>=OFFSET:
		var b:=(code-OFFSET)%BASES
		return Vector4i(b%14,(b/14)%10,(b/140)%3,(b/420+1)%3)
	return Vector4i(code%6,int(code/6)%10,int(code/60)%3,(int(code/180)+1)%3)

static func unpack(code:int)->Dictionary:
	code=valid(code)
	var rest:int=0 if code<OFFSET else (code-OFFSET)/BASES
	var result:={}
	for i in KEYS.size():
		result[KEYS[i]]=rest%int(RADIX[i])
		rest=rest/int(RADIX[i])
	return result

static func pack(v:Vector4i,style:Dictionary)->int:
	var rest:int=0
	for i in range(KEYS.size()-1,-1,-1):
		rest=rest*int(RADIX[i])+clampi(style.get(KEYS[i],0),0,RADIX[i]-1)
	if rest==0 and v.x<6:return encode(v.x,v.y,v.z,v.w)
	return OFFSET+v.x+14*(v.y+10*(v.z+3*((v.w+2)%3)))+BASES*rest

static func apply(materials:Array,spec:Dictionary,code:int,state:Dictionary={}):
	var style:=decode(valid(code))
	var s:=unpack(code)
	var body:Dictionary=spec.body
	var layout:=Vector4(float(style.x),float(style.w)*.25+.75,2./body.W,2./body.L)
	for paint:ShaderMaterial in materials:
		paint.set_shader_parameter("film_removed",s.brand!=0 or s.number!=0 or s.bands!=0)
		paint.set_shader_parameter("vinyl_layout",layout)
		paint.set_shader_parameter("vinyl_color",Color(INKS[style.y]))
		paint.set_shader_parameter("satin",float(style.z)*.5)
	if not FIT.has(spec.id) or materials.is_empty():return
	Film.show_layers(state,spec.id,s,materials[0])
	var f:Array=FIT[spec.id]
	var targets:=materials.duplicate()
	if state.get("carbon"):targets.append(state.carbon)
	var num:=Vector4(f[0],f[1],f[2],s.number-2)
	var end:float=f[0]-f[2]*.55 if s.number!=1 else f[4]
	var width:=minf((end-float(f[3]))*.89,float(f[6])*1.48)*float([.8,.58,1.][s.side_size])
	var side:=Vector4((end+float(f[3]))*.5,float(f[5])+float([0.,-.13,.13][s.side_y])*float(f[6]),width,s.side)
	var hood:=Vector4(float(f[7])+float([0.,-1.,1.][s.hood_z])*float(f[9]),0.,float(f[8])*float([.78,.53,1.][s.hood_size]),s.hood)
	for paint:ShaderMaterial in targets:
		var flashes:=1. if spec.id=="pinnacle" and s.bands&1 else 0.
		paint.set_shader_parameter("film_layout",Vector4(s.faces,s.plate,body.W*.355,flashes))
		paint.set_shader_parameter("film_number",num)
		paint.set_shader_parameter("film_side",side)
		paint.set_shader_parameter("film_hood",hood)
		if s.side or s.hood or s.number>=2:
			paint.set_shader_parameter("film_atlas",load("res://assets/film/insignia.svg"))
			paint.set_shader_parameter("film_side_color",Color(INKS[s.side_ink]))
			paint.set_shader_parameter("film_hood_color",Color(INKS[s.hood_ink]))
			paint.set_shader_parameter("film_digit_color",Color(INKS[s.digit_ink]))
