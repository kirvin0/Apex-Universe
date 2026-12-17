extends RefCounted
## Remote motion only. All arguments in seconds, relative to each machine.
## Never compare absolute clocks on two PCs. A whole batch emitted by a
## single TCP read must keep its original spacing on the presentation clock.
var read_at:=-INF
var sampled_at:=-INF

func reset():
	read_at=-INF
	sampled_at=-INF

static func stamp(now:float,previous:float,interval:float)->float:
	var target:=previous+interval
	# Small corrections follow drift without turning a short network stall
	# into a new baseline. A burst can span hundreds of milliseconds.
	var correction:=clampf((now-target)*.04,-.006,.002)
	return maxf(previous+.001,clampf(target+correction,now-.62,now+.06))

func sample(now:float,lag:float,latest:float)->float:
	var target:=now-lag
	var age:=target-latest
	# Coasting decelerates after 80 ms. Never project more than 206 ms
	# through an outage. Catch up with a bounded rate when traffic resumes.
	if age>.080:target=latest+.080+.126*(1.-exp(-7.94*(age-.080)))
	if is_finite(sampled_at):
		target=clampf(target,read_at,read_at+maxf(0.,now-sampled_at)*1.48)
	sampled_at=now
	read_at=target
	return target
