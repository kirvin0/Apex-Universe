extends Control
## F7 contact monitor. Reads the solver state, never re-samples the terrain.
const UI=preload("res://scripts/presentation/ui.gd")
const Ground=preload("res://scripts/roam/ground.gd")
const CAPTIONS=["Переднее левое","Переднее правое","Заднее левое","Заднее правое"]
const ROWS=["Под колесом","Высота, м","Нормаль X / Y / Z","Влажность","Плотность, кг/м³","Рыхлый слой, см","Уплотнение","Разрыхление","Колея, см","Погружение, см","Вал песка, см","Слой воды, см","Сцепление X / Y","Нагрузка, Н","Сопротивление","Проскальзывание","Увод, градусы","Сдвиг грунта, см","Давление, psi","Температура, °C"]
var columns:Array=[]
var clock:=0.
var status:Label

func cell(caption:String,x:int,y:int,width:int,tint:Color,pt:int=17,bold:=false)->Label:
	var t:=UI.label(caption,pt,tint)
	t.add_theme_font_override("font",UI.font(680 if bold else 475))
	t.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	UI.place(t,self,Rect2(x,y,width,26))
	return t

func _ready():
	name="ContactTelemetry"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	UI.plate(self,Rect2(0,0,1100,683),Color("0a141ef3"),Color("54687899"),14)
	cell("КОНТАКТ С ПОКРЫТИЕМ",24,18,390,UI.ACCENT,19,true)
	status=cell("",410,18,679,UI.WHITE,17)
	cell("F7    /    Параметр",24,62,220,UI.MUTED)
	for k in 4:
		cell(CAPTIONS[k],260+k*205,62,202,UI.ACCENT,17,true)
		columns.append([])
	for j in ROWS.size():
		var y:=95+j*28
		if j%2==0:UI.rule(self,Rect2(14,y,1072,27),Color("dae9fd0c"))
		cell(ROWS[j],24,y,230,UI.MUTED)
		for k in 4:
			columns[k].append(cell("",260+205*k,y,205,UI.WHITE,17,j in [0,9,13,15]))

func refresh(car,delta):
	if not visible:return
	clock-=delta
	if clock>0.:return
	clock=.10
	status.text="X %.1f    Z %.1f      ·      На днище   %.0f %%      ·      %.0f км/ч"%[car.pos.x,car.pos.z,car.belly*100,car.speed_kmh]
	for k in 4:
		var wheel=car.wheels[k]
		var t:=wheel.diagnostics() as Dictionary
		var xyz:Vector3=t.normal
		var s:=[t.material,"%.3f"%t.height,"%.2f / %.2f / %.2f"%[xyz.x,xyz.y,xyz.z],
			"%.0f %%"%(t.moisture*100.),"%.0f"%t.density,"%.1f"%(t.layer*100.),
			"%.0f %%"%(t.compaction*100.),"%.0f %%"%(t.churn*100.),
			"%.1f"%(t.rut*100.),"%.1f"%(t.sinkage*100.),"%.1f"%(t.sand_berm*100.),"%.1f"%(t.water*100.),
			"%.2f / %.2f"%[t.mu_long,t.mu_lat],"%.0f"%t.load_N,"%.3f"%t.rolling,
			"%.1f %%  ·  %.1f м/с"%[t.kappa*100.,t.slip_mps],"%.1f"%rad_to_deg(t.slip_rad),
			"%.1f"%(t.shear_m*100.),"%.1f"%t.pressure_psi,"%.1f"%wheel.temperature]
		for row in s.size():
			columns[k][row].text=s[row]
		columns[k][9].modulate=Color("ffb55e") if t.sinkage>car.clearance else UI.WHITE
