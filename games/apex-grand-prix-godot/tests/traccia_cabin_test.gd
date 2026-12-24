extends SceneTree
## Exercise the same packed scene and camera-space button hit tests as a race.
const Rig=preload("res://traccia/rig.gd")
const Spec=preload("res://traccia/spec.gd")
class Drive extends Node3D:
	var network_session=false
	var app
	var sim={}
	var pulses={}
	var camera=Camera3D.new()
	var camera_mode="cockpit"
	var radio=null
	var last_notice=""
	func _seat_key(_driver):return 0
	func notify(value):last_notice=value

var count=0
var failures=0
var view=Drive.new()
var rig=Rig.new()

func _initialize():
	call_deferred("run")

func check(ok,msg):
	count+=1
	if not ok:
		push_error(msg)
		failures+=1

func press(id,offset=Vector3.ZERO,button=1):
	var e=InputEventMouseButton.new()
	e.pressed=true
	e.button_index=button
	e.position=view.camera.unproject_position(rig.model.controls[id].to_global(offset))
	check(rig.click(view,e),"Click "+id)

func run():
	root.add_child(view)
	view.app=view
	view.add_child(view.camera)
	view.camera.current=true
	view.camera.near=.023
	view.camera.position=Rig.Form.EYE
	view.camera.look_at(view.camera.position+Vector3(0,-.344,1))
	var driver=NativeVehicle.new(Spec.build(),RefCounted.new())
	driver.dynamics.reset(driver)
	driver.is_player=true
	driver.enable_driver_panel()
	view.sim.player=driver
	rig.build(view,driver,view)
	var m=rig.model
	m.engrave([],0)
	check(m.strokes.size()==10 and not m.marker,"Factory finish must not create a personal recording")
	var curve=[]
	for i in 99:curve.append(.5+sin(i*.1)*.3)
	m.engrave(curve,0)
	check(m.marker!=null and m.interior_path.size()==99,"Owner trace replaces the stock contour")
	for i in [-1,0,1]:
		driver.steer=i*.31
		driver.selector=i
		rig.update(view,driver,.04)
		var right=-m.steering.transform.basis.y.x
		check(signf(right)==i,"Driver-right input turns twelve o'clock to the right")
		check(m.range_lights[1-i].visible and m.range_lights.filter(func(n):return n.visible).size()==1,"Single active range")
		check(m.dash_gear.text.begins_with(["R","N","D"][i+1]),"Gauge follows selector")
	press("abs_switch",Vector3.UP*.016)
	press("map_switch",Vector3.UP*.016)
	press("pit_switch",Vector3.UP*.016)
	var panel=driver.driver_panel
	check(panel.abs_mode==1 and panel.map_mode==1 and panel.limited,"ABS, map and limiter clickable")
	press("fan_dial",Vector3.UP*.01,4)
	check(panel.values.brakeBias==55.,"Dial scroll")
	press("rack",Vector3.LEFT*.015)
	check(panel.values.rearPhase==1.,"Rotated thumb control +")
	driver.steer=-.68
	rig.update(view,driver,.2)
	press("rack",Vector3.RIGHT*.015)
	check(panel.values.rearPhase==0.,"Rotated thumb control -")
	view.network_session=true
	press("abs_switch",Vector3.UP*.016)
	check(panel.abs_mode==1 and view.last_notice.contains("4WS"),"Fixed online setup")
	press("distribution_dial",Vector3.UP*.01,4)
	check(panel.values.rearPhase==1.,"4WS remains available online")
	press("range",Vector3.UP*.011)
	check(view.pulses.get("neutral",false),"Neutral button")
	press("range",Vector3(0,.013,-.026))
	check(view.pulses.get("shift_down",false),"Range down")
	driver.selector=-1
	press("range",Vector3(0,.011,.026))
	check(view.pulses.get("shift_up",false),"Range up")
	press("ignition",Vector3.UP*.01)
	check(view.pulses.get("ignition",false),"Starter")
	press("hazard",Vector3.UP*.016)
	press("lamp",Vector3.UP*.016)
	check(rig.blinking and rig.lit,"Switch gear")
	rig.action(view,"window_switch_left",0)
	rig.update(view,driver,.5)
	check(rig.window_drop[0]>.1 and rig.window_drop[1]==0. and rig.panes[0].visible,"Independent window travel")
	rig.update(view,driver,.6)
	check(not rig.panes[0].visible and rig.panes[1].visible,"Window fully retracts")
	rig.action(view,"window_switch_left",0)
	rig.update(view,driver,1.)
	check(rig.panes[0].visible and rig.window_drop[0]==0.,"Window closes")
	view.camera.far=11500.
	for e in rig.mirrors.slots:
		view.camera.look_at(e.face.global_position)
		for i in 12:rig.mirrors.draw_frame(view.camera,1./60.,"high",false)
		check(e.render_requests>0 and e.camera.far==view.camera.far,"Visible Traccia glass renders to the valley horizon")
		check(e.viewport.size==e.target_size,"Mirror uses the actual selected quality")
		rig.mirrors.draw_frame(view.camera,1./60.,"high",true)
		check(e.viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED,"Traccia mirrors pause")
	for entry in rig.mirrors.mirrors:
		var pane=entry[0]
		var rear=entry[2]
		check(pane.visible and pane.material_override.uv1_scale.x>0.,"No second mirror reversal")
		check(rear.global_basis.z.z>.88 and rear.global_basis.z.x*entry[3]<=0.,"Rearward, outward mirror")
	view.camera_mode="chase"
	rig.update(view,driver,.03)
	check(rig.mirrors.mirrors.all(func(e):return not e[0].visible),"Mirror renderers hidden outside")
	check(rig.mirrors.slots.all(func(e):return e.viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED),"No rear passes outside the cabin")
	view.free()
	print("Traccia cabin ",count," checks, ",failures," failures")
	quit(1 if failures else 0)
