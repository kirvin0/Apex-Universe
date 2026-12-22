class_name NativeNetCodec
extends RefCounted

# Exact netrace.js wire order/scales, retained for browser/native interoperability.
const WIDTH := 24
const STATES := ["idle","countdown","racing","paused","finished"]
const DISCRETE := [0,10,12,13,19,21,22,23]
# Bit 0 belonged to manual race recovery. Leave it reserved for older clients.
const PULSE := {"shift_up":2,"shift_down":4,"horn":8,"ignition":16,"neutral":32,"lever_press":64}
const PULSE_MASK := PULSE.shift_up | PULSE.shift_down | PULSE.horn | PULSE.ignition | PULSE.neutral | PULSE.lever_press

static func seat_nid(connection_id: int) -> int:
	return 1000+connection_id%900

static func encode_car(car,id_value: int) -> Array:
	var flags := (1 if car.started else 0)|(2 if car.finished else 0)|(4 if car.handbrake else 0)|(8 if car.over_rev else 0)|(16 if car.false_start else 0)|(32 if not car.engine_running else 0)|(64 if car.parking else 0)
	return [id_value,roundi(car.pos.x*100.0),roundi(car.pos.z*100.0),roundi(car.yaw*1000.0),roundi(car.vx*100.0),roundi(car.vz*100.0),
		roundi(car.steer*1000.0),roundi(clampf(car.steer_input,-1.0,1.0)*1000.0),roundi(clampf(car.throttle,0.0,1.0)*1000.0),roundi(clampf(car.brake,0.0,1.0)*1000.0),
		car.selected_gear(),roundi(clampf(car.rpm,0.0,1.0)*1000.0),car.laps_done,car.position,roundi(car.best_lap/100.0),roundi((0.0 if car.lap_times.is_empty() else car.lap_times[-1])/100.0),
		roundi(car.lap_start*10.0),roundi(clampf(car.off_track,0.0,1.0)*100.0),roundi(clampf(car.drifting,0.0,1.0)*100.0),flags,
		roundi(car.drag_distance_m*100.0),roundi(car.drag_time_ms),roundi(car.drag_trap_speed_kmh),roundi(car.finish_time)]

# Optional motion-rate side channel for native peers. The original 24-field
# snapshot and slower temperature packets stay compatible with older clients.
const CONTACT_FIELDS := 9

static func encode_contact(car) -> Array:
	var result := [roundi(car.kap_f*1000.),roundi(car.kap_r*1000.),roundi(car.af_rel*1000.),roundi(car.ar_rel*1000.)]
	for i in 4:
		var support: float = car.contact[i/2]
		result.append(roundi(100.*car.wheel_load_ratio[i]*support) if support>=.16 else 0)
	result.append(roundi(car.wall_impact*100.))
	return result

static func valid_contact(sample: Variant) -> bool:
	if not sample is Array or sample.size()!=CONTACT_FIELDS: return false
	for i in CONTACT_FIELDS:
		var n = sample[i]
		if not (n is float or n is int) or not is_finite(float(n)): return false
		if i<4 and absf(n)>3200.: return false
		if i>=4 and (n<0 or n>(100 if i==8 else 600)): return false
	return true

static func apply_contact(car, pose: Array) -> void:
	if pose.size()==WIDTH+CONTACT_FIELDS:
		car.kap_f=pose[WIDTH]/1000.
		car.kap_r=pose[WIDTH+1]/1000.
		car.af_rel=pose[WIDTH+2]/1000.
		car.ar_rel=pose[WIDTH+3]/1000.
		for i in 4: car.wheel_load_ratio[i]=pose[WIDTH+4+i]/100.
		car.wall_impact=pose[WIDTH+8]/100.
		if car.wall_impact>.16:
			var j: int=car.surface.index
			var across := Vector3(car.track.rx[j],0.,car.track.rz[j])
			car.wall_contact=car.pos+across*signf(car.surface.lateral)*float(car.spec.body.W)*.5
	else:
		# Legacy hosts send drift and handbrake, but no axle measurements.
		car.kap_f=0.
		car.kap_r=-.30 if car.handbrake else 0.
		car.af_rel=0.
		car.ar_rel=clampf(car.drifting,0.,1.)*.35
		car.wheel_load_ratio.fill(1.)
		car.wall_impact=0.

static func encode_wheels(car) -> Array:
	var sample: Array=[car.nid]
	for i in range(4):
		sample.append(roundi(car.wheel_tyre_temp[i]*10.0))
		sample.append(roundi(car.wheel_tyre_core[i]*10.0))
		sample.append(roundi(car.wheel_tyre_pressure[i]*100.0))
		sample.append(roundi(car.wheel_tyre_wear[i]*10000.0))
	return sample

static func apply_wheel_sample(race, sample: Variant) -> void:
	if not sample is Array or sample.size()!=17: return
	for value in sample:
		if not (value is float or value is int) or not is_finite(float(value)): return
	var car=race.car_by_nid(int(sample[0]))
	if car==null: return
	for i in range(4):
		var off := 1+i*4
		if sample[off]<-800 or sample[off]>3000 or sample[off+1]<-800 or sample[off+1]>3000: return
		if sample[off+2]<0 or sample[off+2]>15000 or sample[off+3]<0 or sample[off+3]>10000: return
	for i in range(4):
		var off := 1+i*4
		car.wheel_tyre_temp[i]=float(sample[off])/10.0
		car.wheel_tyre_core[i]=float(sample[off+1])/10.0
		car.wheel_tyre_pressure[i]=float(sample[off+2])/100.0
		car.wheel_tyre_wear[i]=float(sample[off+3])/10000.0
	car.refresh_tyre_averages()

# Sparse reliable contact events use local impact coordinates, so a moving
# guest hears/sees the hit at the right panel even on a delayed connection.
static func encode_hit(e:Dictionary)->Array:
	return [e.b,int(e.surface=="rubber"),e.local.x,e.local.y,e.local.z,
		e.normal_xz.x,e.normal_xz.y,e.before_xz.x,e.before_xz.y,
		e.after_xz.x,e.after_xz.y,e.impulse_xz.x,e.impulse_xz.y]

static func decode_hit(v:Variant)->Dictionary:
	if not v is Array or v.size()!=13:return {}
	for x in v:
		if not (x is int or x is float) or not is_finite(x):return {}
	var p:=Vector3(v[2],v[3],v[4])
	var n:=Vector2(v[5],v[6])
	var before:=Vector2(v[7],v[8])
	var after:=Vector2(v[9],v[10])
	var j:=Vector2(v[11],v[12])
	if v[0]<1 or v[0]>=2000 or p.length()>8. or absf(n.length_squared()-1.)>.01:return {}
	if before.length()>400. or after.length()>400. or j.length()>1000000.:return {}
	return {"b":int(v[0]),"surface":"rubber" if v[1]==1 else "car","local":p,
		"n":n,"before":before,"after":after,"j":j}

static func valid_car(value) -> bool:
	if not value is Array or value.size()!=WIDTH: return false
	for field in value:
		if not (field is float or field is int) or not is_finite(float(field)): return false
	return absf(value[1])<100000000.0 and absf(value[2])<100000000.0

static func apply_pose(car,value: Array) -> void:
	car.pos.x=value[1]/100.0
	car.pos.z=value[2]/100.0
	car.yaw=value[3]/1000.0
	car.vx=value[4]/100.0
	car.vz=value[5]/100.0
	car.refresh_frames()
	car.surface=car.track.project(car.pos.x,car.pos.z,car.surface.index)
	car.pos.y=car.surface.y
	car.steer=value[6]/1000.0
	car.steer_input=value[7]/1000.0
	car.throttle=value[8]/1000.0
	car.brake=value[9]/1000.0
	car.selector=clampi(int(value[10]),-1,1)
	car.reverse=car.selector<0
	car.engine_running=(int(value[19])&32)==0
	car.parking=(int(value[19])&64)!=0
	car.gear=clampi(int(value[10]),1,int(car.powertrain.gears))
	car.gear_sel=car.gear
	car.rpm=value[11]/1000.0
	var motor: Dictionary=car.powertrain
	var wheel_speed: float=(motor.idle+car.rpm*(motor.redline-motor.idle))*TAU*motor.radius/(60.0*motor.ratios[car.gear-1]*motor.final)
	car.driven_wheel_speed=maxf(car.speed,wheel_speed)
	car.off_track=value[17]/100.0
	car.drifting=value[18]/100.0
	car.drift_state=value[18]/100.0
	car.handbrake=(int(value[19])&4)!=0
	car.over_rev=(int(value[19])&8)!=0
	if car.ghost: apply_contact(car,value)

static func apply_book(car,value: Array,track,mode: String) -> void:
	var flags := int(value[19])
	if car.finished and (flags&2)==0: return
	car.laps_done=int(value[12])
	car.lap=car.laps_done+1
	car.position=int(value[13])
	car.best_lap=value[14]*100.0
	var last_ms: float=value[15]*100.0
	var newest: float=0.0 if car.lap_times.is_empty() else car.lap_times[-1]
	if last_ms>0.0 and absf(last_ms-newest)>5.0: car.lap_times.append(last_ms)
	car.lap_start=value[16]/10.0
	car.started=(flags&1)!=0
	car.finished=(flags&2)!=0
	car.false_start=(flags&16)!=0
	car.drag_distance_m=value[20]/100.0
	car.drag_time_ms=int(value[21])
	car.drag_penalty_ms=1000 if car.false_start else 0
	car.drag_trap_speed_kmh=value[22]
	if mode=="drag":
		car.finish_time=car.drag_time_ms
		car.progress=car.drag_distance_m
	else:
		if car.finished: car.finish_time=int(value[23]) if value[23]>0 else roundi(car.lap_start*1000.0)
		car.progress=car.laps_done*track.length+car.surface.s-(0.0 if car.started else track.length)

static func reconcile(car,value: Array,dt: float) -> bool:
	var hx: float=value[1]/100.0
	var hz: float=value[2]/100.0
	var dx: float=hx-car.pos.x
	var dz: float=hz-car.pos.z
	var error := sqrt(dx*dx+dz*dz)
	if error>9.0:
		car.place_at(hx,hz,value[3]/1000.0)
		car.vx=value[4]/100.0
		car.vz=value[5]/100.0
		car.refresh_frames()
		return true
	if error>0.25:
		var factor := 1.0-exp(-2.6*dt)
		car.pos.x+=dx*factor
		car.pos.z+=dz*factor
	var delta_yaw := wrapf(value[3]/1000.0-car.yaw,-PI,PI)
	if absf(delta_yaw)>0.012: car.yaw+=delta_yaw*(1.0-exp(-3.2*dt))
	car.refresh_frames()
	car.vx=lerpf(car.vx,value[4]/100.0,1.0-exp(-2.4*dt))
	car.vz=lerpf(car.vz,value[5]/100.0,1.0-exp(-2.4*dt))
	car.surface=car.track.project(car.pos.x,car.pos.z,car.surface.index)
	car.pos.y=car.surface.y
	return false

class Feed:
	extends RefCounted
	const Clock=preload("res://scripts/network/playback_clock.gd")
	var clock:=Clock.new()
	var buffer: Array = []
	var received:=-1.
	var source_ms:=-1
	func push(at: float,value: Array,contact: Variant=null,stamp:int=-1) -> void:
		var now:=at
		if not buffer.is_empty():
			var span:=stamp-source_ms if source_ms>=0 else 0
			var last:Array=buffer.back().value
			var delta:=Vector2(value[1]-last[1],value[2]-last[2]).length()
			if now-received>650. or span>650 or delta>maxf(1900.,maxf(span,now-received)*12.5):
				buffer.clear()
				clock.reset()
			elif span>0:
				at=Clock.stamp(now*.001,buffer.back().at*.001,Clock.interval(span))*1000.
			elif source_ms>=0 and stamp==source_ms:
				# A second broadcast of the same physics tick can contain
				# fresher telemetry but is not a second movement sample.
				at=buffer.pop_back().at
		received=now
		source_ms=stamp
		var frame := value.duplicate()
		if NativeNetCodec.valid_contact(contact): frame.append_array(contact)
		buffer.append({"at":at,"value":frame})
		while buffer.size()>2 and at-buffer[0].at>750.0: buffer.pop_front()
		if buffer.size()>48: buffer.pop_front()
	func sample(now: float,lag: float) -> Array:
		if buffer.is_empty(): return []
		var newest: Dictionary=buffer[-1]
		var at:=clock.sample(now*.001,lag*.001,newest.at*.001)*1000.
		return clock.present(_read(at,newest),newest.at*.001,false)

	func _read(at:float,newest:Dictionary)->Array:
		if at>=newest.at:
			var ahead := minf(206.0,at-newest.at)
			var output: Array=newest.value.duplicate()
			output[1]+=output[4]*ahead/1000.0
			output[2]+=output[5]*ahead/1000.0
			if buffer.size()>1:
				var previous: Dictionary=buffer[-2]
				var span: float=newest.at-previous.at
				if span>1.0 and span<170.:
					var yaw_delta := wrapf((newest.value[3]-previous.value[3])/1000.0,-PI,PI)
					output[3]+=clampf(yaw_delta*1000.0/span,-3.5,3.5)*ahead
			return output
		if buffer.size()<2: return newest.value.duplicate()
		var i := buffer.size()-2
		while i>0 and buffer[i].at>at: i-=1
		if buffer[i].at>at: return buffer[i].value.duplicate()
		var a: Dictionary=buffer[i]
		var b: Dictionary=buffer[i+1]
		var span: float=b.at-a.at
		if span<1.0: return b.value.duplicate()
		var blend := clampf((at-a.at)/span,0.0,1.0)
		var output: Array=b.value.duplicate()
		# Interpolate wheel state on the pose timeline, never ahead of the car.
		for field in mini(a.value.size(),b.value.size()):
			if field in [0,10,12,13,19,21,22,23]: continue
			if field==3: output[field]=a.value[field]+wrapf((b.value[field]-a.value[field])/1000.0,-PI,PI)*1000.0*blend
			else: output[field]=lerpf(a.value[field],b.value[field],blend)
		return output
