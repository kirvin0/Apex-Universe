extends RefCounted
const Ramp=preload("res://scripts/roam/parking_ramp.gd")
## Local challenges use the regular Valley tour, contact simulation, and ledger.
## A stop is a timed hold. A split is directional, including reverse travel.

# Branch the timber path onto the existing gravel lip, leaving the original
# sunken crossing intact for drivers who deliberately take the wet line.
static func dry_bank(source:PackedVector2Array)->PackedVector2Array:
	var route:=source.duplicate()
	for sample in [[19,1014.6,-1096.3],[20,1024.5,-1094.1],[21,1034.1,-1091.4],[22,1044.2,-1087.3],[23,1053.3,-1083.1],[24,1062.,-1079.6],[25,1071.8,-1076.2],[26,1079.,-1070.9],[27,1084.5,-1065.2]]:
		route[sample[0]]=Vector2(sample[1],sample[2])
	return route

static func pad(book,p:Vector2,label:String,radius:float,height:=INF,face:=Vector2.ZERO)->Dictionary:
	var g:Dictionary=book.gate(p,Vector2.ZERO,radius,height,true)
	if face!=Vector2.ZERO:g.face=face
	g.label=label
	return g

static func build_site(b,id:String,alt:bool,gates:Array)->PackedVector2Array:
	if id=="shunt":
		gates.append(b.gate(Vector2(-1449,1174),Vector2.DOWN,4.8))
		gates.append(pad(b,Vector2(-1449,1191),"Стоп",3.9,INF,Vector2.DOWN))
		gates.append(b.gate(Vector2(-1449,1183),Vector2.UP,4.6))
		gates.append(pad(b,Vector2(-1449,1175),"Назад",3.4,INF,Vector2.DOWN))
		if alt:
			gates.append(b.gate(Vector2(-1417,1171),Vector2.DOWN,5.6))
			gates.append(pad(b,Vector2(-1417,1190),"Стоп",4.,INF,Vector2.DOWN))
			gates.append(b.gate(Vector2(-1417,1182),Vector2.UP,5.6))
			gates.append(pad(b,Vector2(-1417,1174),"Назад",3.5,INF,Vector2.DOWN))
		return b.dense(b.points([-1449,1161,-1449,1174,-1449,1191]))
	var up:float=-1358. if alt else -1387.
	var down:float=-1387. if alt else -1358.
	var end_x:float=-1409. if alt else -1340.
	var path=b.points([-1403,1169,-1403,1173,-1403,1177,-1403,1189])
	if alt:gates.append(b.gate(Vector2(-1403,1177),Vector2.DOWN,5.9))
	if alt:path.append_array(b.points([-1400,1185,-1391,1181,-1380,1180,-1371,1183,-1363,1186,-1359,1191,-1358,1196]))
	else:path.append_array(b.points([-1396,1195,-1391,1198,-1387,1207]))
	path.append_array(b.points([up,1228,up,1258,up+(-4 if alt else 4),1270,-1371,1277,down+(4 if alt else -4),1270,down,1258,down,1228,down,1199,down+(-4 if alt else 4),1192]))
	if alt:path.append_array(b.points([-1406,1191,-1423,1190,-1428,1196,-1423,1210,-1414,1221,-1409,1232]))
	else:path.append_array(b.points([-1340,1193,-1340,1205]))
	path.append_array(b.points([end_x,1268,end_x+(4 if alt else -4),1281,-1385 if alt else -1353,1281,-1371,1277]))
	gates.append(b.gate(Vector2(up,1228),Vector2.DOWN,6.1,Ramp.height(up,1228.)))
	gates.append(pad(b,Vector2(-1371,1277),"Ключи · P2",5.5,30.8))
	gates.append(b.gate(Vector2(down,1228),Vector2.UP,6.1,Ramp.height(down,1228.)))
	gates.append(b.gate(Vector2(end_x,1247),Vector2.DOWN,7.,24.))
	gates.append(pad(b,Vector2(-1371,1277),"Сдать · P1",4.6,24.))
	return b.dense(path)

# Lane coordinates are samples of the original road splines. Each row describes
# [station relative to start, lateral offset, half width, optional stop/heading].
# Width is measured perpendicular to the actual curve, not world X.
const LANES={
	"crossdock":["freight",9,53,[[6,0,4,1],[14,0,6],[24,0,6],[34,0,6],[41,0,5,1]],[[6,0,4,1],[14,0,6],[21,0,4,1],[28,0,6],[35,0,6],[41,0,4,1]]],
	"dispatch":["switchyard",42,1,[[8,3,3],[21,-3,3],[37,2,4,1]],[[6,-3,3],[16,3,3],[26,-3,3],[36,0,4,-1]]],
	"switchback":["s-ribbon",96,155,[[5,0,11],[19,0,11],[36,0,11],[55,0,11]],[[5,0,11],[15,3,8],[28,-3,8],[40,3,8],[55,0,8]]],
	"release":["s-ribbon",195,248,[[5,0,10],[21,0,11],[34,0,10],[50,0,10]],[[5,0,11],[16,0,10],[28,0,11],[45,-3,8],[50,0,9]]],
	"hopper":["shelf",191,253,[[8,0,5,1],[23,0,8],[43,0,7],[59,0,5,1]],[[8,0,5,1],[28,2,5,1],[43,-2,5],[59,0,4,1]]],
	"climb":["shelf",214,270,[[6,0,7],[17,0,7],[34,0,7],[53,0,7]],[[6,0,6],[17,0,5,1],[32,-2,5],[45,3,4],[53,0,4]]],
	"lift":["pass",416,341,[[5,0,7],[21,0,7],[37,0,7],[54,0,7],[71,0,7]],[[5,0,6],[19,0,6],[37,0,6],[58,0,6],[71,0,6]]],
	"apexes":["pass",358,425,[[9,2.4,3.2],[21,-2.4,3.2],[34,2.4,3.2],[46,-2.4,3.2],[62,0,6]],[[9,-2.8,2.9],[16,2.5,2.9],[26,-2.7,2.9],[39,2.6,2.9],[55,-2.6,2.9],[62,0,5,1]]],
	"timber":["logging",7,75,[[9,0,4,1],[25,0,6],[39,0,5,1],[54,0,6],[65,0,5,1]],[[8,-1.7,2.8],[16,0,4,1],[32,1,3],[51,-1,3],[65,0,4,1]]],
	"ranger":["pines",157,93,[[11,0,5],[28,0,5],[42,0,5],[60,0,5]],[[10,0,4],[23,0,4],[39,0,4],[52,0,4],[60,0,5,1]]],
	"piles":["reed-gate",3,45,[[5,0,2.5],[14,0,2.5],[24,0,2.5],[32,0,2.5],[37,0,2.2,1]],[[5,0,2.3],[14,0,2.3],[19,0,2.2,1],[26,0,2.3],[32,0,2.3],[37,0,2.2,1]]],
	"channel":["marsh-cut",8,36,[[5,0,6,1],[13,0,7],[22,0,6],[27,0,6,1]],[[5,0,5,1],[12,0,7],[20,0,6,1],[28,0,6,1]]],
	"buoys":["dunes",5,67,[[14,-2,5],[35,2,5],[53,0,6,1],[34,0,7],[5,0,6,1]],[[12,0,5,1],[31,2,4],[53,0,5,1],[27,-3,4],[5,0,5,1]]],
	"cruise":["lakeside",76,151,[[8,0,7],[23,0,7],[38,0,7],[54,0,7],[69,0,5,1]],[[8,0,6],[28,0,6],[44,0,6],[55,0,6],[69,0,4,1]]],
	"weave":["runway",36,90,[[7,-6,4],[15,6,4],[23,-6,4],[31,6,4],[39,-6,4],[50,0,11]],[[7,7,3.5],[14,-7,3.5],[24,7,3.5],[31,-7,3.5],[42,7,3.5],[50,0,4,1]]],
	"runup":["runway",132,36,[[34,0,5],[47,0,4],[63,0,5],[79,12,6]],[[34,0,5],[46,12,4],[63,12,4],[79,12,4],[90,8,4,1]]],
	"draft":["bypass",297,423,[[29,0,12],[55,0,12],[79,0,12],[117,0,13]],[[29,0,12],[58,0,12],[79,-4,4],[117,0,13]]],
	"radar":["bypass",24,130,[[26,0,11],[61,0,11],[100,0,11]],[[26,4,5],[48,-4,5],[74,-4,5],[100,4,5]]]
}

static func plan(b,id:String,alt:bool)->Dictionary:
	var gates:=[]
	var line:=PackedVector2Array()
	var rival:=PackedVector2Array()
	if id in ["hoist","shunt"]:
		line=build_site(b,id,alt,gates)
	else:
		var spec:Array=LANES[id]
		line=b.lane(spec[0],spec[1],spec[2])
		var previous:=0
		for row in spec[4 if alt else 3]:
			var i:int=row[0]
			var dir:=line[maxi(0,i-1)].direction_to(line[mini(i+1,line.size()-1)])
			if i<previous:dir=-dir
			var at:=line[i]+dir.orthogonal()*float(row[1])
			var g:Dictionary
			if row.size()>3:
				var face:=dir*float(row[3]) if id=="dispatch" else Vector2.ZERO
				g=pad(b,at,"Стоп",row[2],INF,face)
				if face!=Vector2.ZERO:g.label="Против хода" if row[3]<0 else "По ходу"
			else:g=b.gate(at,dir,row[2])
			g.axis=dir
			g.station=i
			gates.append(g)
			previous=i
		if id=="draft":rival=line.slice(2)
	return {"line":line,"gates":gates,"free":0,"rival":rival,"limit":maxf(90.,float(b.EVENTS[id][6])*3.6)}

static func near_lane(line:PackedVector2Array,p:Vector2,lo:int,hi:int)->float:
	var offset:=INF
	for j in range(maxi(0,lo-1),mini(hi+2,line.size()-1)):
		var q:=Geometry2D.get_closest_point_to_segment(p,line[j],line[j+1])
		offset=minf(offset,p.distance_squared_to(q))
	return sqrt(offset)

static func drift(s:Dictionary,car,dt:float)->bool:
	var angle:=atan2(car.lateral_speed,maxf(.1,car.forward_speed))
	var sliding:bool=car.forward_speed>5. and absf(angle)>.14 and absf(angle)<.98 and absf(car.omega)<2.
	var side:=signi(roundi(angle*100.))
	if not sliding or side!=s.get("turn",0):
		s.hold_side=0.
		s.turn=side
	if sliding:
		s.hold_side+=dt
		s.style+=dt
		if s.hold_side>=.22 and side!=s.side:
			if s.side!=0:s.hits+=1
			s.side=side
	return sliding

static func rough(s:Dictionary,car,dt:float):
	var spin:=0.
	var wet:=0.
	for wheel in car.wheels:
		if wheel.load_n<=0.:continue
		spin+=clampf((absf(wheel.slip_speed)-1.4)/4.,0.,1.)*.25
		wet+=clampf(wheel.sunk*11.+wheel.patch.water*2.,0.,1.)*.25
	s.spin+=spin*dt
	s.deep+=wet*dt

static func tick(t,trip,car,dt:float)->bool:
	var i:int=t.current
	var g:Dictionary=t.gates[i]
	var s:Dictionary=t._state
	var speed:float=car.speed*3.6
	var p:Vector2=t.pos(car)
	var motion:float=t.prev.distance_to(p)
	var final:bool=i==t.gates.size()-1
	var moving:bool=not car.airborne and car.forward_speed>1.
	var invalid:=""
	match t.id:
		"hoist":
			t.note="Через А2" if t.alt and i==0 else ["Подъём на P2","Остановись у ключей на P2","Спуск на P1 по другой рампе","Объедь рампу снаружи","Сдай ключи под парковкой"][i-int(t.alt)]
		"shunt":
			t.note=["Въезд под А1" if i else "Прямо через галерею 03","Остановись носом вперёд","Сдай назад без разворота","Остановись задним ходом"][i%4]
		"crossdock":
			var cap:=30 if t.alt and i>2 else 40
			t.note="Стоп на весах" if g.stop else "Створ 15–%d км/ч   ·   Сейчас %.0f"%[cap,speed]
			if i>0 and speed>cap+3:s.error+=dt
			if s.error>2.:invalid="Слишком быстро в зоне погрузки"
		"dispatch":
			t.note="Встань носом против хода" if final and t.alt else "На стоянку по ходу движения" if final else "Карман %d   ·   Держись между стойками"%(i+1)
		"switchback":
			if i>0:drift(s,car,dt)
			t.note="Перекладки %d / %d   ·   %s"%[s.hits,2 if t.alt else 1,"Выровняй машину" if final else "Держи угол от 8°"]
		"release":
			if i in [1,3] and not final:
				drift(s,car,dt)
				t.note="Занос   ·   %.1f / 0.6 с"%s.style
			else:
				if i>1 and moving and absf(car.lateral_speed)<1.9:s.form+=motion
				t.note="Выровняй   ·   %.0f / 30 м на зацепе"%s.form if i>1 else "Перед первым створом набери скорость"
		"hopper","channel":
			if i>0:rough(s,car,dt)
			var loss:float=t.bumps*22.+s.spin*3.+maxf(.0,s.deep-3.)*.8
			if t.id=="channel" and i>0:
				if speed<2. and not g.stop:s.smooth+=dt
				loss+=s.smooth*5.
			s.error=loss
			t.note=("Остановка у метки" if g.stop else "Береги груз")+"   ·   Осталось %.0f%%"%maxf(0.,100.-loss)
			if loss>(33. if t.alt else 50.):invalid="Пробуксовка и удары   ·   Потери %.0f%%"%loss
		"climb":
			if i>0:
				if car.forward_speed<-.15:s.error+=motion
				if speed<1.8 and not g.stop:s.smooth+=dt
				else:s.smooth=0.
			t.note="Остановись на уклоне" if g.stop else "Не останавливайся   ·   Откат %.1f м"%s.error
			if s.error>1.5 or s.smooth>2.2:invalid="Потеря хода на подъёме"
		"lift":
			if i>0 and moving and car.drive_pedal<.065 and car.brake_pressure<.05 and car.speed>5.:
				if t.velocity.dot(g.dir)>0. and near_lane(t.course.line,p,t.gates[i-1].station,g.station)<6.5:s.form+=motion
			t.note="Отпусти обе педали   ·   Накат %.0f / %d м"%[s.form,80 if t.alt else 120]
		"apexes":
			t.note="Внутрь створа   ·   Без контактов" if not g.stop else "К смотровой"
			if t.bumps:invalid="Касание на серпантине"
		"timber":
			if i>int(t.alt) and s.g>.62:s.error+=dt
			t.note="Подбери бригаду" if g.stop and not final else "Плавнее   ·   Тряска %.1f / 3 с"%s.error
			if s.error>3. or (t.alt and t.bumps>0):invalid="Слишком резкий манёвр или удар"
		"ranger":
			t.note="Остановись у следов" if g.stop else "Через створ от 35 км/ч" if quick_gate(i,t.alt) else "Тихий проезд до 25 км/ч"
		"piles":
			if i>0:
				if near_lane(t.course.line,p,t.gates[i-1].station,g.station)>2.1:s.deep+=dt
				if t.alt and i>2 and not final and speed<1.:s.smooth+=dt
			t.note="По оси настила   ·   "+("Остановись в створе" if g.stop else "Не задевай края")
			if s.deep>.42 or s.smooth>1.6:invalid="Съезд с настила или остановка вне поста"
		"buoys":
			t.note="Развернись на песке и вернись" if i==3 else "К лодочной станции" if final else "Сбор у буйка" if g.stop else "Пройди между флагами"
		"cruise":
			var lower:=55 if t.alt and i>=2 else 35
			if i>0 and not final:
				var lane:=near_lane(t.course.line,p,t.gates[i-1].station,g.station)
				if speed>=lower and speed<=lower+20 and lane<7.:s.form+=motion
				else:s.error+=motion
			t.note="Плавная остановка на берегу" if final else "Держи %d–%d км/ч   ·   В диапазоне %.0f%%"%[lower,lower+20,100.*s.form/maxf(1.,s.form+s.error)]
		"weave":
			t.note=("Встань в бокс" if t.alt else "На финише от 65 км/ч") if final else "Змейка   ·   Проезжай между вешками"
		"runup":
			var target:=100 if i==0 or (t.alt and i==2) else 60 if i==3 else 0
			t.note="Смена коридора" if i==1 and t.alt else "Держи ось" if target==0 else ("Не быстрее " if target==60 else "Не медленнее ")+str(target)+" км/ч"
			if g.stop:t.note="Встань в бокс"
			if i==1 and not t.alt and absf((p-g.at).cross(g.dir))>5.3:invalid="Сход с оси полосы"
		"draft":
			var ahead:Vector2=t.pos(t.peer)-p
			var axis:=Vector2(t.peer.forward.x,t.peer.forward.z)
			if ahead.dot(axis)>5. and ahead.length()<30. and absf(ahead.cross(axis))<3.8 and speed>35.:s.form+=dt
			s.lead=-ahead.dot(axis)
			t.note="За Кирой   ·   %.1f / 2 с   ·   5–30 м"%s.form if s.form<2. else "Оставайся за Кирой" if t.alt and i<2 else "Обгони через боковой створ" if t.alt and i==2 else "Удерживай лидерство" if s.lead>0. else "Теперь обойди Киру"
			if t.bumps:invalid="Контакт в строю"
		"radar":
			t.note="Радар   ·   %d ± 12 км/ч   ·   Сейчас %.0f"%[radar(i,t.alt),speed]
			if i>0 and speed<2.:invalid="Остановка в коридоре"
	if invalid!="":t.finish(trip,false,invalid)
	return invalid!=""

static func quick_gate(index:int,alt:bool)->bool:
	return index%2==0 if alt else index>=2

static func radar(index:int,alt:bool)->int:
	return [95,65,125,105][index] if alt else [90,120,75][index]

static func accept(t,trip,car,i:int)->bool:
	var s:Dictionary=t._state
	var g:Dictionary=t.gates[i]
	var speed:float=car.speed*3.6
	var final:bool=i==t.gates.size()-1
	var fail:=""
	match t.id:
		"shunt":
			if i%4==2 and car.forward_speed>-.2:fail="Проедь между стойками задним ходом"
		"crossdock":
			var cap:=30 if t.alt and i>2 else 40
			if not g.stop and (speed<15. or speed>cap):fail="На весах %.0f км/ч   ·   Нужно 15–%d"%[speed,cap]
		"switchback":
			if final and s.hits<(2 if t.alt else 1):fail="Не хватило перекладки. Держи каждый угол дольше 0,22 с"
			elif final and (absf(car.lateral_speed)>2. or speed<18.):fail="Выпрями машину до створа и сохрани скорость"
		"release":
			if i>0 and i%2==1 and not final:
				if s.style<.6:fail="Не хватило заноса в зоне"
				s.style=0.
				s.form=0.
			elif i>=2 and (s.form<30. or speed<20. or absf(car.lateral_speed)>2.):fail="Удержи 30 м на зацепе и скорость от 20 км/ч"
		"lift":
			if final or (t.alt and i==2):
				if s.form<(80. if t.alt else 120.):fail="Накат %.0f м   ·   Отпусти газ раньше"%s.form
				s.close+=s.form
				s.form=0.
		"ranger":
			if not g.stop:
				if quick_gate(i,t.alt) and speed<35.:fail="Разгонись до 35 км/ч перед просекой"
				elif not quick_gate(i,t.alt) and speed>25.:fail="У следов нужно сбросить скорость до 25 км/ч"
		"cruise":
			if i==3 and (s.form<250. or s.form<1.5*s.error):fail="Нужно провести 60% пути в диапазоне скорости"
		"weave":
			if final and not t.alt and speed<65.:fail="Выход медленнее 65 км/ч"
		"runup":
			if (i==0 or (t.alt and i==2)) and speed<100.:fail="До разгона не хватило %.0f км/ч"%(100.-speed)
			if i==3 and speed>60.:fail="Начни торможение до рулёжки"
		"draft":
			if i==1 and s.form<2.:fail="Недостаточно времени за соперницей"
			elif t.alt and i<=1 and s.lead>0.:fail="Слишком ранний обгон"
			elif final and (s.lead<1. or is_finite(t.peer_finish)):fail="Кира осталась впереди"
		"radar":
			var error:=absf(speed-radar(i,t.alt))
			if error>12.:fail="Погрешность на радаре %.0f км/ч"%error
			s.error+=error
	if fail!="":t.finish(trip,false,fail)
	return fail==""

static func complete(t,trip):
	var s:Dictionary=t._state
	var score:float=t.time+t.penalty
	var detail:="Чистый проезд"
	match t.id:
		"hoist":detail="Обе рампы без контакта"
		"shunt","dispatch":detail="Точная парковка"
		"switchback","release":detail="Перекладок %d"%s.hits if t.id=="switchback" else "Выход на зацепе %.0f м"%s.form
		"lift":detail="Накатом %.0f м"%s.close
		"cruise":detail="В диапазоне %.0f%%"%(100.*s.form/maxf(1.,s.form+s.error))
		"hopper","channel":
			detail="Сохранено %.0f%%   ·   Букс %.1f с"%[100.-s.error,s.spin]
			score+=s.error*.2
		"climb":detail="Откат %.1f м"%s.error
		"timber":detail="Тряска %.1f с"%s.error
		"draft":detail="В строю %.1f с   ·   Отрыв %.0f м"%[s.form,s.lead]
		"radar":
			detail="Ошибка %.1f км/ч   ·   +%.1f с"%[s.error,s.error*.4]
			score+=s.error*.4
	if t.penalty>0.:detail="Штраф +%.0f с   ·   Касаний %d"%[t.penalty,t.bumps]
	t.finish(trip,true,detail,score)
