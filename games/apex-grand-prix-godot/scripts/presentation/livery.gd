extends RefCounted
## Compact, version-stable garage selection. Only a bounded number crosses
## the network. Every car is painted in its own local coordinate system.
const PATTERNS:=["Без винила","Две полосы","Асимметрия","Когти","Шашки","Горизонт"]
const INKS:=["f8f6ea","141722","b4beca","ffd067","ff532e","cf164b","ab7dff","2e80ff","26e9ca","bdfa35"]
const COATS:=["Глянец","Сатин","Матовый"]
const SIZES:=["Узкий","Обычный","Широкий"]
const COUNT:=540

static func valid(value)->int:
	if (value is int or value is float) and value>=0 and value<COUNT and int(value)==value:return int(value)
	return 0

static func read(settings:Dictionary,id:String)->int:
	var cars=settings.get("liveries")
	return valid(cars.get(id)) if cars is Dictionary else 0

static func encode(pattern:int,ink:int,coat:int,width:int)->int:
	return pattern+6*(ink+10*(coat+3*((width+2)%3)))

static func decode(code:int)->Vector4i:
	return Vector4i(code%6,int(code/6)%10,int(code/60)%3,(int(code/180)+1)%3)

static func apply(materials:Array,spec:Dictionary,code:int):
	var style:=decode(valid(code))
	var body:Dictionary=spec.body
	var layout:=Vector4(float(style.x),float(style.w)*.25+.75,2./body.W,2./body.L)
	for paint:ShaderMaterial in materials:
		paint.set_shader_parameter("vinyl_layout",layout)
		paint.set_shader_parameter("vinyl_color",Color(INKS[style.y]))
		paint.set_shader_parameter("satin",float(style.z)*.5)
