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
var shift:=-1.
var blade:=0
var last_gear:=0

func build(root,vehicle,view):
	model=Form.new()
	root.add_child(model)
	model.setup()
	tag=int(vehicle.get_meta("traccia_seat",0))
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
	binding.merge({"traccia":self,"seat_key":view._seat_key(vehicle),"landscape_finishes":[],"shell_paints":[],
		"tail_lights":[],"reverse_lights":[],"render_batch":{},"contact":null,"braking":false,"reversing":false,
		"display_style":vehicle.style_index,"display_paint":vehicle.paint_index})
	return binding

func update(view,car,dt):
	var inside:bool=car.is_player and view.camera_mode=="cockpit"
	if mirrors:
		mirrors.tick(inside,view.camera.environment if view.camera else null)
		for lamp in model.dynamic_lights:lamp.visible=inside
		if not inside:inspection=false
		if view.app.get("radio"):
			var station:int=view.app.radio.station
			model.radio_text.text=["RADIO   OFF","BLUE  MILE","TAPE  DECK","REDLINE"][clampi(station,0,3)]
			model.controls.station.rotation.z=-station*.68
		for i in 2:
			var pane=model.glass_slides[i]
			pane.position.y=move_toward(pane.position.y,-.32 if windows[i] else 0.,.29*dt)
			pane.visible=pane.position.y>-.264
		if signature and signature.state=="record":
			signature.tick(car.pos)
			if signature.state=="review":model.engrave(signature.curve,0)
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
			if panel and panel.adjust(role,step):view.app.notify(panel.caption(role)+"   ·   "+panel.reading(role))
		"lamp_switch":
			lit=not lit
			model.switches[4].rotation.x=.38 if lit else -.38
			model.mats.warm.emission_energy_multiplier=3. if lit else .2
			for i in 3:model.dynamic_lights[i].light_energy=[.126,.111,.023][i]*(2.2 if lit else 1.)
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
		"ignition":view.pulses.ignition=true
		"range":
			if car.speed<1.:
				if car.selector>0:view.pulses.shift_down=true
				else:view.pulses.shift_up=true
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
		if id in ["up","down"]:point=node.to_global(Vector3(0,.045,0))
		if cam.is_position_behind(point):continue
		var p=cam.unproject_position(point)
		var r=.013 if id.ends_with("_switch") or id.begins_with("glass") or id in ["lamp","hazard"] else .025
		var pixels=cam.unproject_position(point+cam.global_basis.x*r).distance_to(p)
		var distance=p.distance_to(event.position)/maxf(11.,pixels)
		if distance<best:
			hit=id
			best=distance
			step=1 if event.position.x>=p.x else -1
	if hit=="":return false
	if event.button_index!=1:
		if not hit.ends_with("_dial") and hit not in ["rack","traction","volume"]:return false
		step=1 if event.button_index==4 else -1
	if hit.begins_with("glass"):hit="window_switch_left" if hit.ends_with("0") else "window_switch_right"
	var roles={"rack":"distribution_dial","traction":"temperature_dial","lamp":"lamp_switch","hazard":"hazard_switch"}
	return action(view,roles.get(hit,hit),step)
