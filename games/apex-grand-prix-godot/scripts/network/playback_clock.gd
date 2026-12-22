extends RefCounted
## Remote motion only. All arguments in seconds, relative to each machine.
## Never compare absolute clocks on two PCs. A whole batch emitted by a
## single TCP read must keep its original spacing on the presentation clock.
var read_at:=-INF
var sampled_at:=-INF

# Keep the raw estimate separate from the display residual. Only a
# correction of an extrapolated pose is blended, never normal driving.
var previous_time:=-INF
var previous_latest:=-INF
var previous_point:=Vector3.ZERO
var previous_speed:=Vector3.ZERO
var previous_yaw:=0.
var previous_rate:=0.
var residual:=Vector3.ZERO
var angle_residual:=0.

func reset():
	read_at=-INF
	sampled_at=-INF
	previous_time=-INF
	previous_latest=-INF
	residual=Vector3.ZERO
	angle_residual=0.
	previous_rate=0.

# Restore the fixed-step interval when the only error is rounding two
# millisecond stamps. Keep arbitrary rates (including legacy 25 Hz) intact.
static func interval(ms:int)->float:
	var seconds:=ms*.001
	var ticks:=roundf(seconds*60.)/60.
	return ticks if absf(ticks-seconds)<.0008 else seconds

static func stamp(now:float,previous:float,period:float)->float:
	var expected:=previous+period
	# Arrival times include two render loops and TCP batching. A slew of at
	# most 0.6% follows clock drift without stretching neighbouring packets.
	var skew:=now-expected
	var correction:=clampf(skew*.012,-period*.006,period*.006)
	return maxf(previous+.001,clampf(expected+correction,now-.70,now+.070))

func sample(now:float,lag:float,latest:float,coast_after:=.080)->float:
	var target:=now-lag
	var age:=target-latest
	if age>coast_after:target=latest+coast_after+.126*(1.-exp(-7.94*(age-coast_after)))
	if is_finite(sampled_at):
		var dt:=maxf(0.,now-sampled_at)
		# Adapt speed, not position. A new latency estimate must never freeze
		# a frame or advance the entire change in a single render tick.
		var error:=target-(read_at+dt)
		var rate:=clampf(error*1.35,-.038,.038)
		# Only a real stall justifies faster catch-up. Coast to a bounded
		# stop if packets cease, with no backwards scrub on recovery.
		rate+=clampf((error-.065)*2.8,0.,.40)
		var coast:=latest+coast_after+.126*(1.-exp(-7.94*maxf(0.,age-coast_after)))
		target=maxf(read_at,minf(read_at+dt*(1.+rate),coast))
	sampled_at=now
	read_at=target
	return target

# Poses are in centimetres. The open world also has a vertical axis.
func present(p:Array,latest:float,roam:bool,convoy:=false)->Array:
	var x:=0 if roam else 1
	var scale:=10000. if roam else 1000.
	var point:=Vector3(p[x],p[1] if roam else 0.,p[2])
	var yaw:=float(p[3])/scale
	var dt:=maxf(0.,read_at-previous_time)
	var rate:=0.
	var lift:=0.
	if dt<.15:
		var previous_residual:=residual
		if previous_time>previous_latest+.002 and latest>previous_latest:
			# The new curve can disagree with our old projection (braking,
			# turning or landing while packets were missing). Retain only
			# this difference and ease it away in simulation time.
			var correction:=previous_point+previous_speed*dt-point
			var turn:=wrapf(previous_yaw+previous_rate*dt-yaw,-PI,PI)
			if correction.length_squared()>4.:residual=(residual+correction).limit_length(1200.)
			if absf(turn)>.002:angle_residual=clampf(angle_residual+turn,-PI,PI)
		elif dt>.0001:
			rate=clampf(wrapf(yaw-previous_yaw,-PI,PI)/dt,-3.5,3.5)
			lift=clampf((point.y-previous_point.y)/dt,-1500.,1500.)
		if convoy:
			# Preserve the measured change in velocity. Smooth just the XZ
			# mismatch between the integrated speed and the room position.
			# Recompute from the prior residual so a late batch cannot be
			# accounted for twice. Angular and vertical corrections stay intact.
			var expected:=previous_point+previous_residual+(previous_speed+Vector3(p[4],0.,p[5]))*(.5*dt)
			residual.x=expected.x-point.x
			residual.z=expected.z-point.z
			# Retain the discrepancy even when a long stall put these cars
			# more than 12 m apart. Only its correction per tick is capped.
			residual=residual.limit_length(24000.)
		var gain:=1.-exp(-12.*dt)
		var catch_up:=maxf(950.,previous_speed.length()*.38) if convoy else 950.
		residual-=(residual*gain).limit_length(catch_up*dt)
		angle_residual-=clampf(angle_residual*gain,-1.65*dt,1.65*dt)
	else:
		residual=Vector3.ZERO
		angle_residual=0.
	previous_time=read_at
	previous_latest=latest
	previous_point=point
	previous_yaw=yaw
	previous_speed=Vector3(p[4],lift,p[5])
	previous_rate=rate
	p[x]+=residual.x
	if roam:p[1]+=residual.y
	p[2]+=residual.z
	p[3]+=angle_residual*scale
	return p
