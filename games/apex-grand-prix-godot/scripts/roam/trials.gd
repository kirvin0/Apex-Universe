extends RefCounted
const Ramp=preload("res://scripts/roam/parking_ramp.gd")
## Stable IDs, world coordinates, route alternatives and skill contracts.
const PEOPLE:=[["Мира","nord","Позднее торможение"],["Лев","veloce","Широкая дуга"],["Ян","kerbside","Плотный грунт"],["Кира","cinder","Смешанная линия"]]
const EVENTS:={
	"grand":["factory","Большое кольцо","Из промзоны через город на перевал. Пересеки лес, выйди на объездную и вернись к старту через карьер.","Асфальт и грунт","Промзона",0,900,"Обратный круг через карьер и спуск с перевала"],
	"deck":["works","Верхний ярус","Опереди Миру через каркас или по внешней дуге, пройди верхний ярус и спустись под пролёт.","Бетон и щебень","Под путепроводом",0,42,"Мира срезает через каркас"],
	"bays":["works","Бетонная связка","Пройди три пролёта со стороны стрелок в любом порядке и остановись в боксе.","Щебень","Бокс ЖБИ",0,70,"Обратная сторона и новый бокс"],
	"signals":["factory","Смена ворот","Следи за зелёным сигналом и выбирай нужный въезд между складами.","Бетон","Восточные ворота",3,55,"Выезд со склада через северный створ"],
	"loads":["factory","Последняя отгрузка","Остановись у обеих рамп, затем встань на весы носом на восток.","Бетон","Весовая",3,90,"Дальние рампы и приём на запад"],
	"tandem":["skid","Второй номер","Держись в заносе за Львом, повтори перекладку и выровняйся на выходе.","Асфальт","Выход из связки",1,55,"Задавай темп первым номером"],
	"clip":["skid","На ширину ладони","В скольжении подведи нужный угол кузова к двум меткам и чисто выйди.","Асфальт","Паддок",1,55,"Другая дуга и обратный порядок углов"],
	"rut":["pit","По чужой колее","Иди по уплотнённому следу Яна или сократи путь по рыхлому песку.","Песок","Отвал",2,69,"След на другой террасе"],
	"survey":["pit","Три отметки","Собери три замера в любом порядке и вернись кратчайшим путём.","Камень и песок","Весы карьера",2,189,"Дальний уступ и новый порядок высот"],
	"chase":["pass","Разрыв","Догони Миру до верхней отсечки и финишируй впереди.","Асфальт","Смотровая",0,56,"Поздняя атака на верхних шпильках"],
	"pace":["pass","Ровный спуск","Задай ритм в первом секторе и следуй графику без остановок.","Асфальт","Нижний виток",0,85,"Новый сектор и строгая точность"],
	"search":["grove","По следам","От развилок иди по приметам к экипажу и выведи его на дорогу.","Лесная колея","Старая дорога",2,126,"Вторая цепочка следов"],
	"escort":["grove","Проводник","Доведи машину с малым клиренсом до выхода, не бросай её у брода.","Грунт и вода","Опушка",0,109,"Другая развилка и переход через ручей"],
	"islets":["fen","Сухие острова","Посети островки в любом порядке и сократи время глубокого погружения.","Торф","Старая насыпь",2,119,"Добавляется дальний остров"],
	"return":["fen","Дорога назад","Дойди до вышки и вернись по тому же грунту или обойди свою колею.","Грязь","Западный берег",2,132,"Другая вышка за протокой"],
	"shore":["lake","На другом берегу","Обогни озеро по мосту и доберись до северного берега раньше Киры.","Шоссе и грунт","Северная насыпь",3,178,"На запад по лесной дороге и гати"],
	"photo":["lake","Снимок с берега","Найди место на берегу и наведи камеру как на фотографии.","Берег","Точка съёмки",3,80,"Найди два новых ракурса"],
	"brake":["strip","Точка торможения","Набери 100 км/ч до створа и остановись точно на белой черте.","Бетон","Стоп-линия",0,25,"120 км/ч со встречного курса"],
	"match":["strip","Две попытки","Задай время и повтори его по секторам. На обратный заезд развернись.","Бетон","Стартовый створ",3,76,"Финиш на рулёжной дорожке"],
	"roll":["highway","С хода","Поравняйся с Кирой, удержи строй до створа и выиграй спринт.","Асфальт","Съезд на восток",3,47,"Другой разгон и финиш за поворотом"],
	"catch":["highway","Перехват","Выбери съезд, опереди экипаж и удерживай отрыв в движении.","Асфальт","Дальний съезд",3,64,"Обход развязки по другой ветке"],
	"hoist":["works","Ключи от крана","Забери ключи на верхнем этаже и верни их под этот же пролёт по второй рампе.","Бетон и щебень","Под парковкой",0,49,"Сначала отметься в каркасе А2. Поднимись по левой рампе и вернись по правой."],
	"shunt":["works","Монтажный бокс","Проедь галерею 03, остановись и сдай назад в бокс, сохраняя направление кузова.","Бетон","Галерея 03",0,12,"Выйди из бокса, пройди под А1 и сдай назад под каркасом."],
	"crossdock":["factory","Шлагбаум","Сними пломбу на весах, пройди крытый двор при 15–40 км/ч и остановись на выезде.","Бетон","Восточные весы",3,46,"Второй контроль внутри двора. После него держи 15–30 км/ч до выезда."],
	"dispatch":["factory","Срочная смена","Собери пропуска в двух боковых карманах и припаркуйся по ходу движения.","Асфальт","Северный пост",0,33,"Объедь склад с третьей отметкой и встань носом против хода."],
	"switchback":["skid","Маятник","Свяжи два заноса в разные стороны и выровняй машину до выхода из парка.","Асфальт","Южная связка",1,35,"Выполни две перекладки подряд и пройди финиш прямо."],
	"release":["skid","На зацепе","Набери занос в первой зоне и пройди вторую в сцеплении, сохраняя скорость.","Асфальт","Внешняя дуга",1,28,"Снова сорви заднюю ось после прямой и успей выровняться к финишу."],
	"hopper":["pit","Хрупкая порода","Погрузись на уступе и сохрани породу до разгрузки. Потери растут при пробуксовке и ударах.","Песок","Приёмный бункер",2,55,"Две загрузки на разных уступах. Доставь породу с потерями меньше трети."],
	"climb":["pit","Без отката","Пройди подъём без остановок и отката между контрольными створами.","Песок и грунт","Верхняя терраса",2,41,"Остановись на уклоне, тронься без отката и пройди узкий выход."],
	"lift":["pass","Накатом","На спуске пройди 120 м без газа и тормоза, оставаясь на дороге.","Асфальт","Каменная гряда",0,57,"Набери 80 м наката в каждой половине спуска. На отсечке счётчик начнёт новый сектор."],
	"apexes":["pass","Поздняя вершина","Меняй линию от внешнего края к внутреннему и проходи узкие створы без удара.","Серпантин","Старая галерея",0,43,"Пройди внутренние створы на коротком плече и остановись у смотровой."],
	"timber":["grove","Лесная бригада","Собери бригаду на двух остановках и доставь на делянку без сильной тряски.","Лесная дорога","Рампа лесопилки",2,60,"Сначала пройди точный створ, затем забери бригаду и доставь без контактов."],
	"ranger":["grove","Лесной дозор","Сбавь ход до 25 км/ч у двух следов, затем пройди быстрый участок от 35 км/ч.","Грунт","Восточная просека",2,61,"Чередуй быстрые и тихие зоны. У последнего следа остановись для осмотра."],
	"piles":["fen","Между свай","Пройди узкий настил и остановись в створе. Не съезжай с досок между белыми метками.","Дерево и торф","Конец настила",2,50,"Остановись для замера на середине настила, затем пройди второй створ без остановок."],
	"channel":["fen","Малая вода","Доставь пробу воды через протоку. Сохрани ход и береги образец от сильной пробуксовки.","Грязь и вода","Полевой пост",2,41,"Возьми вторую пробу на кромке и доберись до поста, сохраняя ход между пробами."],
	"buoys":["lake","Спасательный круг","Отметься у двух буйков и вернись с разворотом к лодочной станции.","Песок и грунт","Лодочная станция",3,46,"Остановись у первого буйка, затем забери второй и вернись через боковой створ."],
	"cruise":["lake","Тихий берег","Держи 35–55 км/ч вдоль берега, не выезжая с дороги, затем остановись у причала.","Асфальт","Восточный причал",3,51,"У второго створа перейди с 35–55 на 55–75 км/ч и точно остановись у причала."],
	"weave":["strip","Крыло к крылу","Пройди змейку между парами стоек и пересеки финиш быстрее 65 км/ч.","Бетон","Створ полосы",1,30,"Пройди двойную змейку с разным шагом и остановись в узком конечном боксе."],
	"runup":["strip","Лётная школа","Разгонись до 100 км/ч, удержи ось полосы и сбрось до 60 км/ч перед рулёжкой.","Бетон","Боковой съезд",1,28,"Сместись в соседний коридор после разгона, снова набери 100 км/ч и затормози в боксе."],
	"draft":["highway","Из тени","Останься за Кирой на две секунды, потом обойди её без удара и удержи лидерство до финиша.","Шоссе","Северная развязка",3,35,"Останься в строю до второго створа, затем обойди Киру через боковые ворота."],
	"radar":["highway","Зелёный коридор","Пройди три радара на указанной скорости. Считается точность, остановки после старта запрещены.","Шоссе","Южный пост",3,34,"На втором радаре смени полосу и скорость, прежде чем разгоняться к четвёртому."]
}
const Runs=preload("res://scripts/roam/field_runs.gd")
const FIELD=["hoist","shunt","crossdock","dispatch","switchback","release","hopper","climb","lift","apexes","timber","ranger","piles","channel","buoys","cruise","weave","runup","draft","radar"]
const SERIES:={"industrial":["Промышленное кольцо","signals","deck","tandem"],"wild":["За пределами асфальта","rut","escort","islets"],"cup":["Хозяин долины","brake","roll","chase"]}
const AREAS:={"works":"Стройка","factory":"Промзона","skid":"Дрифт-парк","pit":"Карьер","pass":"Перевал","grove":"Лес","fen":"Болото","lake":"Озеро","strip":"Аэродром","highway":"Шоссе"}
const HIDDEN:={"bays":"Под недостроенным пролётом найди три полосатые опоры и погрузочный двор.","search":"Проедь от лесопилки к старому лесовозу у развилки.","return":"Ищи старт на западном берегу протоки, к северу от деревянного настила.","photo":"Проверь старый спуск к лодочной станции за песчаной косой."}
var roads:Dictionary={}
var starts:Dictionary={}
var transfers:Dictionary={}
func _init(atlas:Dictionary):
	for road in atlas.get("roads",[]):
		var p:=PackedVector2Array()
		for i in range(0,road.points.size(),2):p.append(Vector2(road.points[i],road.points[i+1]))
		roads[road.id]=p
	if roads.is_empty():return
	roads["reed-gate"]=Runs.dry_bank(roads["reed-gate"])
	for id in EVENTS:starts[id]=course(id,false).line[0]
	# Road links from the fuel stop to the airfield, west depots to the
	# paddock, haul road to the scales, and the lake road to the pier.
	var apron:=lane("forecourt",1,21)
	join(apron,lane("depots",142,162))
	join(apron,lane("airway",79,31))
	join(apron,lane("access-jet",1,40))
	var haul:=lane("quarry-road",148,103)
	join(haul,lane("pit-entry",0,43))
	transfers={"brake":apron,"tandem":lane("depots",7,83),"survey":haul,"shore":lane("lakeside",1,61)}

static func points(raw:Array)->PackedVector2Array:
	var p:=PackedVector2Array()
	for i in range(0,raw.size(),2):p.append(Vector2(raw[i],raw[i+1]))
	return p

static func dense(p:PackedVector2Array)->PackedVector2Array:
	var line:=PackedVector2Array([p[0]])
	for i in range(1,p.size()):
		var n:=ceili(p[i-1].distance_to(p[i])/5.)
		for j in n:line.append(p[i-1].lerp(p[i],float(j+1)/n))
	return line

static func deck(inside:bool)->PackedVector2Array:
	var entry:=points([-1459,1136,-1449,1152,-1438,1161,-1426,1162,-1413,1162,-1404,1167,-1404,1179,-1405,1187,-1401,1194,-1393,1197,-1389,1202] if inside else [-1459,1136,-1449,1152,-1438,1161,-1432,1171,-1432,1180,-1426,1189,-1414,1193,-1398,1194,-1390,1199])
	var top:=points([-1387,1208,-1387,1258,-1386,1266,-1382,1273,-1375,1277,-1368,1277,-1362,1273,-1359,1267,-1358,1257,-1358,1205])
	var exit:=points([-1359,1194,-1364,1187,-1372,1183,-1392,1176,-1407,1164,-1419,1163,-1424,1159,-1425,1143])
	entry.append_array(top)
	entry.append_array(exit)
	return dense(entry)

static func gate(at:Vector2,dir:=Vector2.ZERO,width:=10.,y:=INF,stop:=false)->Dictionary:
	return {"at":at,"dir":dir.normalized(),"r":width,"y":y,"stop":stop}

func lane(name:String,a:int,b:int)->PackedVector2Array:
	var p:PackedVector2Array=roads[name].slice(mini(a,b),maxi(a,b)+1)
	if b<a:p.reverse()
	return p

static func join(line:PackedVector2Array,more:PackedVector2Array):
	for pt in more:
		if line[-1].distance_to(pt)>3.:line.append(pt)

func road_gate(name:String,i:int,d:int,width:float):
	var p:PackedVector2Array=roads[name]
	return gate(p[i],(p[i+1]-p[i-1])*d,width)

static func on_line(line:PackedVector2Array,i:int,width:float)->Dictionary:
	return gate(line[i],line[i+1]-line[i-1],width)

# Start and finish on the freight road. Use the actual road samples so
# the rival, timing gates and navigation follow the same bends.
func valley_loop(reverse:bool,gates:Array)->PackedVector2Array:
	var line:=lane("freight",86,122)
	for leg in [["central",49,1],["oak",28,29],["oak",1,12],["pass",0,603],
			["timberline",1,245],["bypass",633,0],["south",7,19],
			["return-west",1,215],["moraine",33,0],["dock",24,16],
			["quarry-road",150,137],["freight",1,86]]:
		join(line,lane(leg[0],leg[1],leg[2]))
	if reverse:line.reverse()
	var finish:=line.size()-1
	# Run-out keeps the pilot driving through the timing line.
	line.append_array(line.slice(1,5))
	var travelled:=0.
	var spacing:=0.
	var bend:=0.
	for i in range(1,finish+1):
		var segment:=line[i]-line[i-1]
		travelled+=segment.length()
		spacing+=segment.length()
		bend+=absf(segment.angle_to(line[i+1]-line[i]))
		if i!=finish and (finish-i<5 or spacing<48. or (spacing<155. and bend<.65)):continue
		var checkpoint:=on_line(line,i,12.)
		checkpoint.distance=travelled
		checkpoint.sample=i
		if i==finish:checkpoint.label="ФИНИШ"
		gates.append(checkpoint)
		spacing=0.
		bend=0.
	return line

func course(id:String,alt:bool)->Dictionary:
	if id in FIELD:return Runs.plan(self,id,alt)
	var line:=PackedVector2Array()
	var gates:=[]
	var rival:=PackedVector2Array()
	var free:=0
	var limit:=float(EVENTS[id][6])*3.6
	match id:
		"grand":
			line=valley_loop(alt,gates)
			rival=line
		"deck":
			line=deck(not alt)
			rival=deck(alt)
			gates=[gate(Vector2(-1387,1228),Vector2.DOWN,6.6,Ramp.height(-1387,1228.)),gate(Vector2(-1372,1274),Vector2.RIGHT,15.,30.8),gate(Vector2(-1358,1228),Vector2.UP,6.6,Ramp.height(-1358,1228.)),gate(Vector2(-1425,1153),Vector2.UP,9.,25.)]
		"bays":
			line=points([-1433,1180,-1433,1186])
			var d:=Vector2.UP if alt else Vector2.DOWN
			gates=[gate(Vector2(-1417,1177),d,5.9),gate(Vector2(-1403,1177),-d,5.9),gate(Vector2(-1364 if alt else -1355,1275),d,5.,24.),gate(Vector2(-1340,1260 if alt else 1282),Vector2.ZERO,5.,INF,true)]
			free=3
		"signals","loads":
			line=lane("freight",33 if id=="signals" else 26,19)
			join(line,lane("through",0,25))
			join(line,lane("freight",0,35))
			if id=="loads":
				gates=[gate(roads.through[16 if alt else 10],Vector2.ZERO,6.,INF,true),gate(roads.freight[9 if alt else 14],Vector2.ZERO,6.,INF,true)]
				var scale:=gate(roads.freight[29 if alt else 24],Vector2.ZERO,6.,INF,true)
				scale.face=Vector2.LEFT if alt else Vector2.RIGHT
				scale.label="Весы  ←" if alt else "Весы  →"
				gates.append(scale)
				free=2
			else:
				for choice in ([["freight",21],["freight",7],["through",20],["through",8],["switchyard",22]] if alt else [["through",5],["through",14],["through",22],["freight",11],["freight",25]]):
					var d:= -1 if alt and choice[0]!="switchyard" else 1
					var g:Dictionary=road_gate(choice[0],choice[1],d,9.)
					g.label="Секция "+str(gates.size()+1)
					gates.append(g)
		"tandem","clip":
			line=lane("s-ribbon",41,81) if alt and id=="clip" else lane("s-ribbon",6,47)
			if id=="tandem":
				rival=line.duplicate()
				for i in [8,17,26,34,40]:gates.append(on_line(line,i,17.))
			else:
				for i in [9,20,30]:
					var g:=on_line(line,i,15.)
					g.front=(i==20)==alt
					g.at+=g.dir.orthogonal()*(3.8 if i==20 else -3.8)
					g.label="Передний угол" if g.front else "Задний угол"
					gates.append(g)
				gates.append(on_line(line,39,14.))
		"rut","survey":
			if id=="rut":
				line=lane("shelf",104,145) if alt else lane("shelf",21,61)
				rival=line.duplicate()
				gates=[on_line(line,16,92.),on_line(line,line.size()-2,16.)]
			else:
				line=lane("pit-entry",43,51)
				for i in ([14,90,153] if alt else [19,74,119]):gates.append(gate(roads.shelf[i],Vector2.ZERO,18.))
				gates.append(gate(line[0],Vector2.ZERO,14.))
				free=3
		"chase","pace":
			var first:=496 if alt else 456
			var last:=597 if alt else 552
			line=lane("pass",first,last) if id=="chase" else lane("pass",last,first)
			if id=="chase":rival=line.duplicate()
			for i in range(1,6):gates.append(on_line(line,roundi(i*(line.size()-3)/5.),11.))
		"search","escort":
			line=lane("pines",32,64)
			if id=="search":
				line=lane("pines",43,64)
				if alt:line=lane("logging",4,29)
				else:join(line,lane("secret-willow",0,19))
				gates=[on_line(line,12,15.),gate(line[-1],Vector2.ZERO,16.),gate(line[0],Vector2.ZERO,20.)]
			else:
				join(line,lane("secret-willow",0,65) if alt else lane("pines",65,107))
				gates=[on_line(line,26,38.),gate(line[-2],Vector2.ZERO,21.)]
				rival=line.duplicate()
		"islets","return":
			line=lane("reed-gate",18,40)
			if id=="islets":
				gates=[gate(roads["deep-cut"][14]),gate(roads["deep-cut"][4]),gate(roads["reed-gate"][30])]
				if alt:gates.append(gate(roads["marsh-cut"][32]))
				free=gates.size()
				gates.append(gate(line[0]))
			else:
				line=lane("deep-cut",24,0)
				if alt:join(line,lane("marsh-cut",36,14))
				gates=[gate(line[-1],Vector2.ZERO,14.),gate(line[0],Vector2.ZERO,14.)]
		"shore":
			var pavement:=lane("lakeside",62,191)
			join(pavement,lane("bypass",422,524))
			join(pavement,lane("reed-gate",109,50))
			var beach:=lane("river-road",190,85)
			join(beach,points([591,-1061,596,-1066,601,-1066,606,-1063]))
			join(beach,lane("basin",52,98))
			join(beach,lane("reed-gate",1,54))
			line=beach if alt else pavement
			rival=pavement if alt else beach
			for i in ([26,78,101,119,150,179] if alt else [50,122,139,190,224,242,270]):gates.append(on_line(line,i,14.))
			gates.append(road_gate("reed-gate",52,1 if alt else -1,14.))
		"photo":
			line=lane("dunes",32,44)
			for i in ([1,2] if alt else [0]):
				var at:Vector2=roads.lakeside[[139,136,142][i]]
				var g:=gate(at,Vector2.ZERO,20.)
				g.view=(Vector2(1465,-183)-at).normalized().rotated([0.,-.31,.29][i])
				g.photo=i
				gates.append(g)
		"brake":
			line=lane("runway",112,46) if alt else lane("runway",15,76)
			gates=[on_line(line,49 if alt else 47,19.),on_line(line,58 if alt else 54,21.)]
			gates[1].stop=true
		"match":
			line=lane("runway",91,19) if alt else lane("runway",20,94)
			if alt:
				line=lane("runway",30,71)
				join(line,lane("grids",69,45))
				join(line,lane("taxiway",66,105))
			for i in range(1,5):gates.append(on_line(line,roundi(i*(line.size()-7)/4.),18.))
			# The timing line after the turnaround is the same physical
			# line. Only the three comparable flying splits are timed.
			for i in range(3,-1,-1):gates.append(gate(gates[i].at,-gates[i].dir,18.))
		"roll":
			line=lane("bypass",55,188) if not alt else lane("bypass",163,289)
			rival=line.duplicate()
			for i in [26,76,line.size()-5]:gates.append(on_line(line,i,13.))
		"catch":
			line=lane("bypass",226,236)
			join(line,lane("trumpet",0,115))
			if alt:
				line=lane("bypass",223,256)
				join(line,lane("slip",0,40))
			rival=line.duplicate()
			gates=[on_line(line,10,14.),on_line(line,line.size()-15,30.),on_line(line,line.size()-3,16.)]
	return {"line":line,"gates":gates,"free":free,"rival":rival,"limit":limit}
