extends Control
## No place, clock, race lights or mandatory sectors. The instrument
## cluster remains the only speedometer when the driver is in the cabin.
const UI=preload("res://scripts/presentation/ui.gd")
const Atlas=preload("res://scripts/roam/atlas.gd")
const Planner=preload("res://scripts/roam/planner.gd")
const Guide=preload("res://scripts/roam/navigator.gd")
const Monitor=preload("res://scripts/roam/patch_monitor.gd")
const Jobs=preload("res://scripts/roam/jobs.gd")
const Instruments=preload("res://scripts/presentation/race_instruments.gd")
const PRIMARY=Instruments.GUIDE
const PALE=Instruments.COOL
var nav:Guide
var radar:=Atlas.new()
var monitor:=Monitor.new()
var mission:Control
var task_title:Label
var task_note:Label
var task_distance:Label
var needle:Polygon2D
var series:Control
var style_points:Label
var corner:Label
var feedback:Control
var title:Label
var detail:Label
var cr:Label
var local:Control
var zone:Label
var travel_bar:ColorRect
var pulse:Control
var alert_time:=0.
var alert_span:=0.
var _old:=""
var _last:=0.
var _age:=0.
var reduced:=false
var cockpit:=false
var minimal:=false
var touch:=false
var scale_ui:=1.
var _fresh:=true

func setup(navigation:Guide):
	nav=navigation
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	size=Vector2(1920,1080)
	pulse=Control.new()
	pulse.mouse_filter=Control.MOUSE_FILTER_IGNORE
	UI.place(pulse,self,Rect2(40,796,324,258))
	radar.name="Navigator"
	UI.place(radar,pulse,Rect2(0,0,324,214))
	radar.setup(nav,true,true)
	local=Instruments.floating(pulse,Rect2(0,214,324,42))
	zone=Planner.label(local,"",Rect2(3,0,318,38),22,Instruments.LIGHT,680)
	zone.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	mission=Instruments.floating(self,Rect2(40,30,716,90))
	task_title=Planner.label(mission,"",Rect2(0,0,436,39),25,Instruments.LIGHT,740)
	task_distance=Planner.label(mission,"",Rect2(447,0,226,39),21,PRIMARY,685,true)
	task_note=Planner.label(mission,"",Rect2(0,39,710,36),20,Instruments.LIGHT,575)
	needle=Instruments.pointer(mission,Vector2(665,20))
	needle.hide()
	travel_bar=ColorRect.new()
	travel_bar.color=PRIMARY
	travel_bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	UI.place(travel_bar,mission,Rect2(0,81,0,3))
	series=Instruments.floating(self,Rect2(40,146,507,84))
	style_points=Planner.label(series,"",Rect2(0,0,480,38),24,PRIMARY,725)
	corner=Planner.label(series,"",Rect2(0,38,480,32),19,Instruments.LIGHT,585)
	feedback=Instruments.floating(self,Rect2(40,800,651,92))
	title=Planner.label(feedback,"",Rect2(0,9,410,40),24,Instruments.LIGHT,705)
	cr=Planner.label(feedback,"",Rect2(397,11,231,38),20,PRIMARY,705,true)
	detail=Planner.label(feedback,"",Rect2(0,48,645,42),19,PALE,575)
	for row in [title,detail,corner,task_note,task_title,zone]:
		Instruments.ink(row,PALE if row==detail else Instruments.LIGHT)
	for row in [cr,style_points,task_distance]:
		Instruments.ink(row,PRIMARY)
	for row in [title,detail,corner,task_note,task_title,zone]:
		row.clip_text=true
		row.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	monitor.visible=false
	UI.place(monitor,self,Rect2(36,192,1100,683))
	mission.hide()
	series.hide()
	feedback.hide()

func arrange(mode:String,settings:Dictionary):
	cockpit=mode=="cockpit"
	reduced=settings.reduced_motion
	touch=DisplayServer.is_touchscreen_available() or bool(settings.get("touch",false))
	minimal=settings.hud=="minimal"
	scale_ui=clampf(float(settings.hud_scale),.8,1.3)
	if cockpit:scale_ui=minf(.90,scale_ui)
	for node in [mission,series,feedback]:node.scale=Vector2.ONE*scale_ui
	# Keep the zone caption inside the same lower safe edge as the map.
	radar.size.y=148 if cockpit else 214
	local.position.y=radar.size.y
	pulse.size.y=local.position.y+local.size.y
	if cockpit:
		var extent:=Instruments.fit_map(pulse,true,scale_ui)
		# The steering arrows extend to x=350, the wheel to x=330.
		var left:=370. if touch else Instruments.EDGE.x
		pulse.position=Vector2(left,Instruments.BOTTOM-extent.y).round()
	else:
		Instruments.place_map(pulse,false,touch,scale_ui)
	pulse.visible=settings.get("map",true) and not minimal
	if pulse.visible and nav.driver.is_finite(): radar.refresh(.04,0.)
	_fresh=true

func left_limit(bottom:float,gap:float)->float:
	# Touch prompts already sit above the steering controls.
	if touch or not pulse.visible:return bottom
	return minf(bottom,pulse.position.y-gap)

func _message(item:Dictionary):
	alert_time=3.45 if item.credits+item.xp>0 else 2.8
	alert_span=alert_time
	title.text=item.title
	detail.text=item.detail
	cr.text="+%d CR   /   +%d XP"%[item.credits,item.xp] if item.credits+item.xp>0 else ""
	title.size.x=380 if cr.text!="" else 600
	feedback.visible=true

# Give a direction whenever the minimap is hidden. Manual pins use the
# next bend along the guide. Unmarked forest clues give only north.
func _cue(use_pin:bool,north_only:bool=false):
	if north_only:
		task_distance.text="Север"
		needle.color=Instruments.LIGHT
		needle.rotation=-nav.bearing
	elif use_pin:
		task_distance.text=Guide.units(nav.distance)
		needle.color=Atlas.BLUE
		needle.rotation=nav.heading(true)
	else:
		task_distance.text=Guide.units(nav.driver.distance_to(nav.marker))
		needle.color=PRIMARY
		needle.rotation=nav.heading(false)
	task_distance.add_theme_color_override("font_color",needle.color)
	task_distance.size.x=188.
	needle.visible=true

func render(sim,elapsed:float):
	var car=sim.player
	var trip=sim.journey
	var jobs=trip.jobs
	nav.follow(car,trip)
	if monitor.visible:monitor.refresh(car,elapsed)
	if pulse.visible:radar.refresh(elapsed,car.speed)
	_age+=elapsed
	var tag:String=jobs.id+nav.target+str(nav.pin.is_finite())+str(jobs.running)
	if _age-_last>.083 or _fresh or tag!=_old:
		_fresh=false
		_last=_age
		_old=tag
		var waypoint:=nav.pin.is_finite()
		zone.text=sim.track.location(nav.driver).name if not waypoint else "До метки   ·   "+Guide.units(nav.distance)
		zone.add_theme_color_override("font_color",PRIMARY if waypoint else Instruments.LIGHT)
		var stage:bool=not jobs.id.is_empty()
		var slide=trip.drift
		var combined:bool=jobs.running and jobs.id=="night"
		mission.visible=stage or (waypoint and not pulse.visible)
		travel_bar.visible=false
		needle.visible=false
		task_distance.size.x=226.
		task_distance.add_theme_color_override("font_color",PRIMARY)
		if stage:
			task_title.text=jobs.offer.title
			task_note.text=jobs.clue(trip.drift)
			task_distance.text=Guide.units(nav.driver.distance_to(nav.marker)) if nav.marker.is_finite() else jobs.offer.level
			if jobs.running:
				var portion:float=-1.
				match jobs.id:
					"night":
						portion=float(slide.distance)/(40. if jobs.pro else 16.)
						if slide.entered and slide.distance>=6.:
							task_distance.text="%d°   ·   Перекладки  %d"%[roundi(rad_to_deg(slide.angle_peak)),slide.transfers]
					"range":portion=1.-jobs.spent/jobs.offer.goal
					"forest":portion=jobs.stage/3.
				if portion>=0.:
					travel_bar.visible=portion>.0005
					travel_bar.size.x=667.*clampf(portion,0.,1.)
			if (cockpit or not pulse.visible) and not combined:
				if waypoint or nav.marker.is_finite():_cue(waypoint)
				elif jobs.id=="forest":_cue(false,true)
		elif waypoint and not pulse.visible:
			task_title.text="Маршрут к метке"
			_cue(true)
			var turn:=needle.rotation
			task_note.text="Прямо" if absf(turn)<.42 else "Позади" if absf(turn)>2.47 else "Справа" if turn>0 else "Слева"
		series.visible=not combined and slide.entered and slide.distance>=6. and not monitor.visible
		if series.visible:
			series.position.y=mission.position.y+mission.size.y*scale_ui+10. if mission.visible else mission.position.y
			style_points.text="Занос    %d м       %d°"%[roundi(slide.distance),roundi(rad_to_deg(slide.angle_peak))]
			corner.text="Повороты   %d       Перекладки   %d"%[slide.turns,slide.transfers]
	if trip.tour.id!="" or trip.tour.route!="":
		mission.hide()
		series.hide()
	if alert_time>0.:
		alert_time-=elapsed
		if alert_time<=0.:feedback.hide()
	if not monitor.visible and not trip.alerts.is_empty() and alert_time<=0.:
		var notice:Dictionary=trip.alerts.pop_front()
		if notice.title!=task_title.text or not mission.visible or notice.credits+notice.xp>0:_message(notice)
	if feedback.visible:
		var entrance:=1. if reduced else smoothstep(0.,.22,alert_span-alert_time)
		feedback.modulate.a=1. if reduced else entrance*smoothstep(0.,.39,alert_time)
		feedback.position.x=40.-14.*(1.-entrance)
		var bottom:=left_limit(632. if touch else Instruments.BOTTOM,12.)
		feedback.position.y=bottom-feedback.size.y*scale_ui+(1.-feedback.modulate.a)*8.
		if monitor.visible:feedback.hide()
