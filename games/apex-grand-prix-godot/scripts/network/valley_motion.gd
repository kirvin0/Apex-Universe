extends RefCounted
## Compact free-drive snapshot, independent from the circuit codec. Centimetres,
## milliradians and four contact patches. The jitter buffer uses sender cadence
## so that batched packets cannot advance a remote car several times in one frame.
const FIELDS:=54
var sequence:=0
var buffer:Array=[]
var jitter:=.010
var last_at:=-1.
const Clock=preload("res://scripts/network/playback_clock.gd")
var clock:=Clock.new()
var source_ms:=-1
var discontinuity:=true
var server_clock:=false

static func pack(car,parked:bool)->Array:
	var p:=[roundi(car.pos.x*100.),roundi(car.pos.y*100.),roundi(car.pos.z*100.),roundi(wrapf(car.yaw,-PI,PI)*10000.),
		0 if parked else roundi(car.vx*100.),0 if parked else roundi(car.vz*100.),
		roundi(car.view_pitch*1000.),roundi(car.view_lean*1000.),roundi(car.steer*1000.),roundi(car.rpm*1000.) if car.engine_running else -1,
		car.selected_gear(),0 if parked else roundi(car.throttle*100.),100 if parked else roundi(car.brake_pressure*100.),
		# Older receivers read any nonzero value as a pulled lever. Bit 1
		# distinguishes the latched brake from a momentary drift input.
		int(car.handbrake) | (int(car.parking)<<1),int(car.reverse),roundi(car.drifting*100.),roundi(car.kap_f*1000.),roundi(car.kap_r*1000.),
		roundi(car.af_rel*1000.),roundi(car.ar_rel*1000.),int(car.get_meta("visual_placement",0)),int(parked)]
	for w in car.wheels:
		p.append_array([roundi(w.normal*100.),roundi(w.rolling_speed*100.),roundi(w.kappa*1000.),roundi(w.alpha*1000.),
			roundi(w.slip_speed*100.),roundi(w.sideways*100.),roundi(w.sunk*1000.),roundi(w.trench*1000.)])
	return p

static func valid(p)->bool:
	if not p is Array or p.size()!=FIELDS:return false
	for i in FIELDS:
		var n=p[i]
		if not (n is float or n is int) or not is_finite(n) or absf(n)>250000.:return false
	return absf(p[0])<210000 and absf(p[2])<210000 and absf(p[1])<120000 and absf(p[4])<20000 and absf(p[5])<20000 and p[10]>=-1 and p[10]<=16

func push(q:int,now:float,pose:Array,stamp:int=0)->bool:
	if q<=sequence:return false
	var at:=now
	if last_at>=0.:
		var period:=.20 if pose[21] else .04
		var gap:=now-last_at
		var prior:Array=buffer.back().p
		# Room frames can be coalesced during a stall. A placement counter
		# change is a teleport, a late packet from the same car is not.
		var expiry:=2. if server_clock else .65
		var travel_time:=maxf(gap,clampf((stamp-source_ms)*.001,0.,expiry))
		var jumped:=Vector2(pose[0]-prior[0],pose[2]-prior[2]).length()>maxf(1900.,12500.*travel_time)
		if prior[20]!=pose[20] or jumped or gap>expiry:
			buffer.clear()
			discontinuity=true
			clock.reset()
		else:
			# Use intervals, never assume common clocks. Older clients only
			# provide a sequence number. Ten poses delivered by one TCP read
			# must retain their spacing instead of sharing the arrival time.
			if server_clock and source_ms>=0 and stamp>source_ms:
				period=clampf((stamp-source_ms)*.001,.001,expiry)
			elif prior[21]!=pose[21]:
				period=clampf(gap,.016,.20)
			elif source_ms>=0 and stamp>source_ms and stamp-source_ms<=650:
				period=Clock.interval(stamp-source_ms)
			elif q-sequence<=6:period*=q-sequence
			if not pose[21]:jitter=lerpf(jitter,minf(.18,absf(gap-period)),.14)
			at=Clock.stamp(now,buffer.back().at,period)
	source_ms=stamp
	last_at=now
	sequence=q
	buffer.append({"at":at,"p":pose})
	while buffer.size()>24:buffer.pop_front()
	return true

func sample(now:float)->Array:
	if buffer.is_empty() or now-last_at>4.:return []
	# On a steady road a short projection is safe. A rolling or inverted
	# car needs both endpoints to preserve the roof/ground transition.
	var latest:Array=buffer.back().p
	var tumbling:bool=absf(latest[6])>650. or absf(latest[7])>650.
	var delay:=clampf(.015+1.35*jitter,.065 if tumbling else .016,.185)
	var coast_after:=.080
	if server_clock:
		# The room already predicts the car between inputs. On a stable
		# straight, avoid buffering another full tick at both ends.
		var manoeuvre:bool=absf(latest[8])>75. or latest[12]>8 or bool(latest[13])
		var floor_delay:=.068 if tumbling else (.033 if manoeuvre else .004)
		delay=clampf(.003+.9*jitter,floor_delay,.15)
		if not tumbling and not manoeuvre and not latest[21]:coast_after=.155
	var target:=now-delay
	var age:=maxf(0.,target-buffer.back().at)
	var t:=clock.sample(now,now-target,buffer.back().at,coast_after)
	var result:=clock.present(_read(t),buffer.back().at,true,server_clock)
	# Suppress emissions on a stale connection without discarding the
	# velocity that produced the last extrapolated position.
	if age>.24:
		result[4]=0
		result[5]=0
		result[21]=1
	return result

func _read(t:float)->Array:
	while buffer.size()>2 and buffer[1].at<=t:buffer.pop_front()
	var a:Array=buffer[0].p
	var b:Array=buffer.back().p
	if buffer.size()>1 and buffer[1].at>t:
		b=buffer[1].p
		var f:=clampf((t-buffer[0].at)/maxf(.001,buffer[1].at-buffer[0].at),0.,1.)
		var o:=b.duplicate()
		for i in FIELDS:
			if i in [10,13,14,20,21] or i==9 and (a[9]<0 or b[9]<0):continue
			o[i]=lerpf(a[i],b[i],f)
		o[3]=lerp_angle(a[3]*.0001,b[3]*.0001,f)*10000.
		# A roll through +/- PI stays on its roof between snapshots.
		o[7]=lerp_angle(a[7]*.001,b[7]*.001,f)*1000.
		return o
	var out:=b.duplicate()
	var lead:=maxf(0.,t-buffer.back().at)
	var turn:=0.
	if lead>0. and buffer.size()>1 and not b[21]:
		var span:float=buffer.back().at-buffer[-2].at
		if span>.012 and span<.17:
			var rate:=wrapf((b[3]-a[3])*.0001,-PI,PI)/span
			turn=clampf(rate,-2.4,2.4)*lead
			out[3]+=turn*10000.
			out[1]+=clampf((b[1]-a[1])/span,-1500.,1500.)*lead
	var path:=Vector2(b[4],b[5]).rotated(turn*.5)*lead
	out[0]+=path.x
	out[2]+=path.y
	return out

func pose(car,p:Array,dt:float):
	var point:=Vector3(p[0],p[1],p[2])*.01
	var facing:=float(p[3])*.0001
	var parked:=bool(p[21])
	var jump:bool=discontinuity or car.pos.distance_squared_to(point)>81.
	if jump:
		discontinuity=false
		car.place_at(point.x,point.z,facing)
	# Position already belongs to the interpolated world clock. Filtering
	# it a second time makes the apparent velocity depend on frame time.
	car.pos=point
	car.ride_y=car.pos.y
	car.yaw=facing
	car.refresh_frames()
	car.vx=p[4]*.01
	car.vz=p[5]*.01
	var blend:=1. if jump or dt<=0. else 1.-exp(-36.*dt)
	car.g_pitch=lerpf(car.g_pitch,clampf(p[6]*.001,-1.25,1.25),blend)
	car.g_roll=wrapf(lerp_angle(car.g_roll,-p[7]*.001,blend),-PI,PI)
	car.steer=clampf(p[8]*.001,-1.,1.)
	car.rpm=clampf(p[9]*.001,0.,1.)
	car.selector=clampi(int(p[10]),-1,1)
	car.engine_running=p[9]>=0
	car.gear=clampi(int(p[10]),1,int(car.powertrain.gears))
	car.gear_sel=car.gear
	car.throttle=clampf(p[11]*.01,0.,1.) if not parked else 0.
	car.brake_pressure=clampf(p[12]*.01,0.,1.)
	car.brake=car.brake_pressure
	car.handbrake=bool(p[13])
	car.parking=(int(p[13])&2)!=0
	car.reverse=bool(p[14])
	car.drifting=clampf(p[15]*.01,0.,1.)
	car.kap_f=clampf(p[16]*.001,-3.,3.)
	car.kap_r=clampf(p[17]*.001,-3.,3.)
	car.af_rel=clampf(p[18]*.001,-2.,2.)
	car.ar_rel=clampf(p[19]*.001,-2.,2.)
	car.remote_parked=parked
	car.track.prepare(car.ride_y)
	# Two valid endpoint poses can still interpolate below a crest.
	var shell=car.dynamics.shell
	if shell.tipped(car.g_pitch,car.g_roll):
		var body:Transform3D=shell.body_pose(car.pos,car.yaw,car.g_pitch,car.g_roll)
		car.pos.y+=maxf(0.,shell.terrain_depth(car.track,body))
		car.ride_y=car.pos.y
	for w in car.wheels:
		w.locate(car,dt)
		var j:int=22+w.index*8
		w.normal=clampf(p[j]*.01,0.,16.)
		w.load_n=w.normal*car.powertrain.mass
		w.rolling_speed=clampf(p[j+1]*.01,-180.,180.)
		w.kappa=clampf(p[j+2]*.001,-3.,3.)
		w.alpha=clampf(p[j+3]*.001,-2.,2.)
		w.slip_speed=clampf(p[j+4]*.01,-180.,180.)
		w.sideways=clampf(p[j+5]*.01,-150.,150.)
		w.sunk=clampf(p[j+6]*.001,0.,w.patch.depth)
		w.trench=clampf(p[j+7]*.001,0.,w.patch.depth)
		w.hub_speed=car.forward_speed
		car.wheel_load_ratio[w.index]=w.normal/w.rest
		if parked:
			w.normal=0.
			w.rolling_speed=0.
			w.slip_speed=0.
		# Legacy relays have no shared terrain. With a room bank the server's
		# wheel samples already include this car, independent of render FPS.
		elif not car.track.ruts.shared and not jump and dt>0. and not car.track.ruts.blocked():
			car.track.ruts.imprint(w,minf(.05,dt))
