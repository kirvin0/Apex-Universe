extends RefCounted
const Form=preload("res://traccia/form.gd")
const Geometry=preload("res://scripts/presentation/vehicle_geometry.gd")
const Keys=preload("res://scripts/presentation/cabin_bindings.gd")
const Marks=preload("res://traccia/signature.gd")
var model
var mirrors
var tag:=0
var signature
var inspection:=false
var blinking:=false
var lit:=false
var lamps:=true
var windows:=[false,false]
var window_drop:=[0.,0.]
var panes=[]
var received_windows:=false
var glazing:Array[ShaderMaterial]=[]
var shift:=-1.
var blade:=0
var last_gear:=0
var press:=0.

func build(root,vehicle,view):
	model=Form.new()
	root.add_child(model)
	model.setup()
	glazing.append(model.mats.tinted)
	tag=int(vehicle.get_meta("traccia_seat",0))
	for window in model.glass_slides:
		var pane=window.get_node("window")
		pane.material_override=model.mats.window.duplicate()
		panes.append(pane)
		glazing.append(pane.material_override)
	if vehicle.is_player:
		mirrors=preload("res://traccia/rearview.gd").new()
		model.add_child(mirrors)
		mirrors.build(model)
		if tag in [1,2]:
			signature=Marks.new()
			signature.open(tag)
			model.engrave(signature.curve,0)
	if tag in [1,2]:
		model.set_id("GlorryKid" if tag==1 else "CEO Kirvin","T0%d"%tag)
	if not vehicle.is_player:
		for light in model.dynamic_lights:light.visible=false
		var marks=Marks.unpack_curve(vehicle.get_meta("relief",""))
		model.engrave(marks,0)
	var binding=Geometry.bind(model,vehicle.spec)
	binding.merge({"traccia":self,"seat_key":view._seat_key(vehicle),"landscape_finishes":glazing,"valley_glass":glazing,"shell_paints":[],
		"tail_lights":[],"reverse_lights":[],"render_batch":{},"contact":null,"braking":false,"reversing":false,
		"display_style":vehicle.style_index,"display_paint":vehicle.paint_index})
	return binding

func _place_pane(i:int,drop:float):
	var pane:MeshInstance3D=panes[i]
	var glass:ShaderMaterial=pane.material_override
	if window_drop[i]!=drop:
		window_drop[i]=drop
		pane.visible=drop<.275
		glass.set_shader_parameter("moving_window",drop>0.)
		# The runner tilts outwards from the roof to the belt.
		var side:=signf(pane.get_aabb().get_center().x)
		glass.set_shader_parameter("track_offset",Vector3(side*.60,-1.,0.)*drop)
	if drop>0. and pane.visible:
		# Follow the sprung shell even when the motor is stationary.
		var up:=pane.global_basis.y.normalized()
		var belt:=pane.to_global(Vector3(0.,.811,0.))
		glass.set_shader_parameter("cassette_plane",Vector4(up.x,up.y,up.z,-up.dot(belt)))

# Two one-byte measurements. A joining spectator sees the current positions
# even if the driver released the switch or paused mid-travel.
func window_state()->int:
	return roundi(window_drop[0]*255./.278) | (roundi(window_drop[1]*255./.278)<<8)

func receive_windows(code:int,delta:float):
	for i in 2:
		var target:=float((code>>(8*i))&255)*.278/255.
		_place_pane(i,move_toward(window_drop[i],target,.34*delta) if received_windows else target)
	received_windows=true

func update(view,car,dt):
	var inside:bool=car.is_player and view.camera_mode=="cockpit"
	if mirrors:
		mirrors.activate(inside)
		for lamp in model.dynamic_lights:lamp.visible=inside
		if not inside:inspection=false
		if view.app.get("radio"):
			var station:int=view.app.radio.station
			model.radio_text.text=["RADIO   OFF","BLUE  MILE","TAPE  DECK","REDLINE"][clampi(station,0,3)]
			model.controls.station.rotation.z=station*.68
			model.controls.volume.rotation.z=(float(view.app.settings.get("radio",.25))-.5)*4.2
		for i in 2:_place_pane(i,move_toward(window_drop[i],.278 if windows[i] else 0.,.29*dt))
		if signature and signature.state=="record":
			signature.tick(car.pos)
			if signature.state=="review":model.engrave(signature.curve,0)
		press=maxf(0.,press-dt)
		model.ignition.position.y=.016-.003*sin(PI*press/.22)
		if last_gear!=car.gear:
			blade=int(last_gear<car.gear)
			last_gear=car.gear
			shift=model.elapsed
		for i in 2:model.paddles[i].position.z=.038-(.023 if i==blade and model.elapsed-shift<.17 else 0.)
		model.mats.blink.emission_energy_multiplier=3. if blinking and fmod(model.elapsed,.72)<.36 else .03
	model.animate(dt,car)

func key(view,code,bound):
	if code==bound.panel_view and view.camera_mode=="cockpit":
		inspection=not inspection
		return true
	if code==KEY_F and signature and code not in bound.values():
		if signature.state=="empty":
			signature.record(view.sim.player.pos)
			view.app.notify("Запись рельефа · проедь от 60 м и нажми F")
		elif signature.state=="record":
			if signature.finish():
				model.engrave(signature.curve,0)
				view.app.notify("Примерка · ещё раз F, чтобы закрепить рисунок")
			else:view.app.notify("Записано %d из 60 м"%signature.distance())
		elif signature.state=="review":
			view.app.notify("Рельеф сохранён" if signature.confirm() else "Не удалось записать рельеф")
		else:view.app.notify("На этой Traccia уже есть личная гравировка")
		return true
	var role=bound.find_key(code)
	if role==null:return false
	var step=1 if role.ends_with("+") else -1 if role.ends_with("-") else 0
	return action(view,role.left(-1) if step else role,step)

func action(view,role,step):
	var car=view.sim.player
	match role:
		"distribution_dial","fan_dial","temperature_dial","abs_switch","map_switch","pit_switch","base_switch":
			if view.network_session and role not in ["distribution_dial","base_switch"]:
				view.app.notify("В гонке настройки фиксированы. Доступен регулятор 4WS.")
				return true
			var panel=car.driver_panel
			if panel and panel.adjust(role,step if role.ends_with("_dial") else 0):view.app.notify(panel.caption(role)+"   ·   "+panel.reading(role))
		"lamp_switch":
			lit=not lit
			model.switches[4].rotation.x=.38 if lit else -.38
			model.mats.warm.emission_energy_multiplier=3. if lit else .2
			for i in 3:model.dynamic_lights[i].light_energy=[.094,.077,.020][i]*(2.2 if lit else 1.)
		"lights_switch":
			lamps=not lamps
			model.mats.light.emission_energy_multiplier=2.2 if lamps else .08
		"hazard_switch":
			blinking=not blinking
			model.switches[2].rotation.x=.38 if blinking else -.38
		"window_switch_left","window_switch_right":
			var index=int(role=="window_switch_right")
			windows[index]=not windows[index]
			for key4 in model.controls:
				if key4.begins_with("glass") and int(key4.right(1))==index:model.controls[key4].rotation.x=.3 if windows[index] else -.3
		"station":
			view.app.radio.next_station()
			view.app.radio_notice(true)
		"volume":
			view.app.settings.radio=clampf(view.app.settings.get("radio",.25)+.05*step,0.,1.)
			view.app.radio.apply_settings()
			view.app.radio_notice(true)
		"ignition","ignition_switch":
			press=.22
			view.pulses.ignition=true
		"range":
			if absf(car.speed)<1.:
				if step==0:view.pulses.neutral=true
				elif step>0 and car.selector<1:view.pulses.shift_up=true
				elif step<0 and car.selector>-1:view.pulses.shift_down=true
			else:view.app.notify("Остановись перед переключением селектора")
		"up":view.pulses.shift_up=true
		"down":view.pulses.shift_down=true
		_:return false
	return true

func click(view,event):
	if not event is InputEventMouseButton or not event.pressed or event.button_index not in [1,4,5]:return false
	var hit=""
	var best=1.
	var step=1
	var controls=model.controls.duplicate()
	controls.up=model.paddles[1]
	controls.down=model.paddles[0]
	var cam=view.camera
	for id in controls:
		var node=controls[id]
		var point=node.global_position
		if id in ["up","down"]:point=node.to_global(Vector3(.007 if id=="down" else -.007,.045,0))
		elif id=="range":point=node.to_global(Vector3.UP*.011)
		elif id.ends_with("_dial"):point=node.to_global(Vector3.UP*.01)
		elif id.ends_with("_switch") or id in ["lamp","hazard"]:point=node.to_global(Vector3.UP*.016)
		if cam.is_position_behind(point):continue
		var p=cam.unproject_position(point)
		var r=.013 if id.ends_with("_switch") or id.begins_with("glass") or id in ["lamp","hazard"] else .025
		if id=="range":r=.037
		if id in ["traction","rack"]:r=.020
		var pixels=cam.unproject_position(point+cam.global_basis.x*r).distance_to(p)
		var distance=p.distance_to(event.position)/maxf(11.,pixels)
		if distance<best:
			hit=id
			best=distance
			# Resolve +/- in the moving control's own projected coordinates.
			var axis=-node.global_basis.x
			if id=="range":axis=node.global_basis.z
			elif id.ends_with("_dial") or id=="volume":axis=-node.get_parent().global_basis.x
			var projected=cam.unproject_position(point+axis*.015)-p
			var along=(event.position-p).dot(projected)/maxf(.001,projected.length_squared())
			step=1 if along>=0. else -1
			if id=="range" and absf(along)<.8:step=0
	if hit=="":return false
	if event.button_index!=1:
		if not hit.ends_with("_dial") and hit not in ["rack","traction","volume"]:return false
		step=1 if event.button_index==4 else -1
	if hit.begins_with("glass"):hit="window_switch_left" if hit.ends_with("0") else "window_switch_right"
	var roles={"rack":"distribution_dial","traction":"temperature_dial","lamp":"lamp_switch","hazard":"hazard_switch"}
	return action(view,roles.get(hit,hit),step)
