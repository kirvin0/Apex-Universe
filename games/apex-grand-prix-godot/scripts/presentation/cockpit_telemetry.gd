extends Node2D
const UI=preload("res://scripts/presentation/ui.gd")
const Dashboard=preload("res://scripts/presentation/cockpit_dashboard.gd")
# Retained Three model hardpoints. Some source mesh names were lost by old
# material batching; a single unlit textured quad must match ALL these bounds.
# Static Nord/Veloce infotainment logos are intentionally not telemetry screens.
const LEGACY={
	"tempest":[Vector3(-.088,.772,.432),Vector2(.237,.077)],
	"pinnacle":[Vector3(-.068,.730,.286),Vector2(.222,.061)],
	"kerbside":[Vector3(-.091,1.112,.468),Vector2(.257,.091)],
	"cinder":[Vector3(-.064,.858,.360),Vector2(.218,.082)],
	"volt":[Vector3(-.079,1.111,.296),Vector2(.282,.127)],
	"stratos":[Vector3(-.107,.766,.422),Vector2(.202,.065)],
	"apex-gt":[Vector3(-.084,.755,.426),Vector2(.196,.076)]}
var car_id:=""
const VoltScreens=preload("res://scripts/presentation/volt_screens.gd")
var volt_screens: VoltScreens
var screen_size:=Vector2(512,192)
var readings: Dictionary={}

static func source_face(model: Node3D,id: String) -> MeshInstance3D:
	if not LEGACY.has(id):return null
	var candidates: Array=[]
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if mesh.mesh==null or mesh.mesh.get_surface_count()!=1:continue
		var material=mesh.get_active_material(0)
		if not material is StandardMaterial3D or material.shading_mode!=BaseMaterial3D.SHADING_MODE_UNSHADED or material.albedo_texture==null:continue
		var arrays: Array=mesh.mesh.surface_get_arrays(0)
		var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
		if points.size()!=4 or indices.size()!=6:continue
		var relative: Transform3D=model.global_transform.affine_inverse()*mesh.global_transform
		var bounds:=AABB(relative*points[0],Vector3.ZERO)
		for point in points:bounds=bounds.expand(relative*point)
		var expected: Array=LEGACY[id]
		var center_matches := bounds.get_center().distance_to(expected[0])<=.001
		if id=="volt":center_matches=center_matches or bounds.get_center().distance_to(Vector3(-.397,.952,.271))<=.001
		if id=="pinnacle":center_matches=center_matches or bounds.get_center().distance_to(Vector3(-.299,.659,.322))<=.001
		if not center_matches or Vector2(bounds.size.x,bounds.size.y).distance_to(expected[1])>.001 or bounds.size.z>.001:continue
		var uv: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
		if uv.size()!=4 or not uv.has(Vector2.ZERO)or not uv.has(Vector2.ONE):continue
		candidates.append(mesh)
	return candidates[0]if candidates.size()==1 else null

func configure(id: String,size: Vector2i) -> void:
	car_id=id
	screen_size=Vector2(size)
	if id=="volt" and size.x>512:volt_screens=VoltScreens.new()
func set_readings(vehicle) -> void:
	var thermal=vehicle.get("thermal");var electric=vehicle.get("electric");var setup=vehicle.get("setup")
	var values: Dictionary=setup.get("values",{})if setup is Dictionary else {}
	var panel=vehicle.get("driver_panel")
	if panel and not panel.locked:values=panel.values
	readings={"gas":clampf(Dashboard.number(vehicle,"throttle"),0,1)*100,"brake":clampf(Dashboard.number(vehicle,"brake"),0,1)*100,
		"gear":"R"if Dashboard.number(vehicle,"forward_speed")<-.3 else "N"if Dashboard.number(vehicle,"gear")<=0 else str(int(Dashboard.number(vehicle,"gear"))),
		"brakes":Dashboard.number(thermal,"brakes",NAN)if thermal is Dictionary else NAN,
		"coolant":Dashboard.number(thermal,"coolant",NAN) if thermal is Dictionary else NAN,
		"oil":Dashboard.number(thermal,"oil",NAN) if thermal is Dictionary else NAN,
		"front":float(values.get("frontSplit",50)),"km":maxf(0,Dashboard.number(vehicle,"progress"))/1000,
		"wing":Dashboard.number(vehicle,"wing_angle"),"over_rev":bool(vehicle.get("over_rev")),"off_track":Dashboard.number(vehicle,"off_track"),
		"charge":Dashboard.Energy.charge_percent(Dashboard.Energy.charge_fraction(vehicle)) if electric is Dictionary and not electric.is_empty() else 0,
		"pack":Dashboard.number(electric,"packC",NAN)if electric is Dictionary else NAN,
		"draw":Dashboard.number(electric,"driveKw")if electric is Dictionary else 0,
		"limit":Dashboard.number(electric,"limitKw")if electric is Dictionary else 0,
		"regen":Dashboard.number(electric,"regenKw")if electric is Dictionary else 0}
	if car_id=="kerbside":
		# Requested centre split and measured wheelspin are different signals.
		# Ignore braking slip and near-zero creeping with no appreciable work.
		var direction:float=-1. if vehicle.get("reverse") else 1.
		var speed:=maxf(1.7,absf(Dashboard.number(vehicle,"forward_speed")))
		for key in ["kap_f","kap_r"]:
			var slip:=Dashboard.number(vehicle,key)*direction
			readings[key]=smoothstep(.19,.62,slip)*smoothstep(.5,2.4,slip*speed)
	if volt_screens:volt_screens.sample(readings,thermal)
	queue_redraw()
func text(value: String,y: float,size: int=17,color: Color=Color("e3e8ec")) -> void:
	draw_string(UI.font(500),Vector2(14,y),value,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)
func bar(label: String,value: float,y: float) -> void:
	text(label+"  %d%%"%roundi(value),y,16)
	draw_rect(Rect2(14,y+6,484,5),Color("303941"));draw_rect(Rect2(14,y+6,484*clampf(value/100,0,1),5),Color("c9d2d8"))
func _tempest() -> void:
	var font=UI.font(600)
	var gold:=Color("ffbf30")
	for i in 3:
		var value: float=readings[["oil","coolant","brakes"][i]]
		var x:=10+i*167
		var tint:=Color("f65a32") if value>[131,115,720][i] else gold
		draw_string(font,Vector2(x,26),["МАСЛО","ОХЛАЖД.","ТОРМОЗА"][i],HORIZONTAL_ALIGNMENT_CENTER,156,20,tint)
		draw_string(font,Vector2(x,63),Dashboard.temperature(value),HORIZONTAL_ALIGNMENT_CENTER,156,32,Color.WHITE)
		for j in 12:
			var live: bool=is_finite(value) and value*12.0>[150,130,850][i]*j
			draw_rect(Rect2(x+8+j*12,74,8,17),tint if live else Color("423b2a"))
	for i in 2:
		var amount: float=readings.brake if i else readings.gas
		var x:=18+i*250
		draw_string(font,Vector2(x,124),("ТОРМОЗ" if i else "ГАЗ")+"   %d%%"%roundi(amount),HORIZONTAL_ALIGNMENT_CENTER,222,21,Color.WHITE)
		draw_rect(Rect2(x,136,222,11),Color("35363a"))
		draw_rect(Rect2(x,136,2.22*amount,11),Color("ff5539") if i else gold)

func _rally() -> void:
	var lime:=Color("c4f46f")
	var silver:=Color("bed2df")
	var bold:=UI.font(700)
	var h:=screen_size.y
	var front:=roundi(readings.front)
	# Front is always on the left. The amber end markers belong to the
	# spinning axle, so changing the dial never pretends that grip changed.
	for i in 2:
		var x:=12+i*289
		var slip:float=readings.kap_r if i else readings.kap_f
		var ink:=silver if i else lime
		draw_rect(Rect2(491 if i else 10,10,9,h*.31),Color("29363a").lerp(Color("ff9f35"),slip))
		draw_string(bold,Vector2(x+11,h*.31),["ПЕРЕД","ЗАД"][i],HORIZONTAL_ALIGNMENT_LEFT,102,25,ink)
		draw_string(bold,Vector2(x+105,h*.32),"%d%%"%[100-front if i else front],HORIZONTAL_ALIGNMENT_CENTER,85,36,Color.WHITE)
		var value:float=readings.coolant if i else readings.oil
		var hot:=value>(115. if i else 131.)
		draw_string(UI.font(500),Vector2(15+i*253,h*.88),["МАСЛО","ОХЛ."][i],HORIZONTAL_ALIGNMENT_LEFT,108,27,silver)
		draw_string(bold,Vector2(112+i*253,h*.89),Dashboard.temperature(value),HORIZONTAL_ALIGNMENT_CENTER,130,34,Color("ff7143") if hot else Color.WHITE)
	draw_string(bold,Vector2(206,h*.30),"AWD",HORIZONTAL_ALIGNMENT_CENTER,100,29,Color("97abb6"))
	for i in 20:
		draw_rect(Rect2(12+i*24.5,h*.43,21,h*.102),lime if i*5<front else silver)
	draw_rect(Rect2(254,h*.396,4,h*.18),Color.WHITE)

func _draw() -> void:
	if readings.is_empty():return
	draw_rect(Rect2(Vector2.ZERO,screen_size),Color("080b0e"))
	var h:=screen_size.y
	if volt_screens:
		volt_screens.paint(self,readings)
	elif car_id=="volt":
		text("БАТАРЕЯ  %.0f%%   %s"%[readings.charge,Dashboard.temperature(readings.pack)],h*.19,20,Color("e7614e")if readings.pack>=53 else Color("d1e5d8"))
		text("РАСХОД  %.0f / %.0f кВт"%[readings.draw,readings.limit],h*.45,19)
		text("В БАТАРЕЮ ПРИ ТОРМОЖЕНИИ  %.0f кВт"%readings.regen,h*.71,17)
		bar("ГАЗ",readings.gas,h*.87)
	elif car_id=="tempest":
		_tempest()
	elif car_id=="kerbside":
		_rally()
	elif car_id in ["stratos","apex-gt"]:
		for i in 3:
			var value:float=readings[["oil","coolant","brakes"][i]]
			var hot:bool=value>([142,118,620] if car_id=="apex-gt" else [131,115,720])[i]
			var ink:=Color("ff513a") if hot else Color("e2e934" if car_id=="apex-gt" else "cbb7fd")
			var x:=10+i*167
			var y:=h*.67
			draw_string(UI.font(500),Vector2(x,h*.29),["МАСЛО","ОХЛАЖД.","ТОРМОЗА"][i],HORIZONTAL_ALIGNMENT_CENTER,156,22,Color("d4d7e1"))
			draw_string(UI.font(600),Vector2(x,y),Dashboard.temperature(value),HORIZONTAL_ALIGNMENT_CENTER,156,34,Color.WHITE)
			var ratio:=clampf(value/[150.,130.,850.][i],0.,1.) if is_finite(value) else 0.
			draw_rect(Rect2(x+8,h*.80,140,7),Color("30333d"))
			draw_rect(Rect2(x+8,h*.80,140*ratio,7),ink)
	elif car_id=="cinder":
		text("МАСЛО   "+Dashboard.temperature(readings.oil),h*.24,23)
		text("ОХЛАЖДЕНИЕ   "+Dashboard.temperature(readings.coolant),h*.54,23)
		text("ТОРМОЗА   "+Dashboard.temperature(readings.brakes),h*.84,23)
	elif car_id=="pinnacle":
		text("УГОЛ АНТИКРЫЛА  %.1f°"%readings.wing,h*.23,20)
		bar("ГАЗ",readings.gas,h*.49);bar("ТОРМОЗ",readings.brake,h*.78)
	else:
		var warning: String="СМЕНИ ПЕРЕДАЧУ"if readings.over_rev else "ВНЕ ТРАССЫ"if readings.off_track>.4 else "ПЕРЕДАЧА "+readings.gear
		text(warning+"   ТОРМОЗА %s"%Dashboard.temperature(readings.brakes),h*.23,18,Color("e7614e")if readings.over_rev or readings.off_track>.4 else Color("e3e8ec"))
		bar("ГАЗ",readings.gas,h*.49);bar("ТОРМОЗ",readings.brake,h*.78)
