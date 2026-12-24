extends RefCounted
## A finite film on each corner. Separation of adhered soil and water matters:
## clean water rinses exposed paint, a deep clay puddle carries its own load.
const Wheel = preload("res://scripts/roam/contact.gd")
var soil:=Vector4.ZERO
var damp:=Vector4.ZERO
var grit:=Vector4.ZERO
var aft:=Vector4.ZERO
var lift:=Vector4.ZERO
var screen:=0.
var dew:=0.
var deposits:=0.
var droplets:=0.
var sweep_history:=PackedFloat32Array()

func advance(wheels:Array[Wheel],speed:float,clearance:float,dt:float) -> void:
	var wind:=smoothstep(.0,43.,speed)
	var air:=.014+.037*wind
	var arriving:=0.
	var splash:=0.
	var rinse:=0.
	for w in wheels:
		var i:=w.index
		var m:=w.patch
		var rotation:=absf(w.rolling_speed)
		var stress:=clampf(w.normal/w.rest,0.,1.24)
		var flow:=minf(1.3,smoothstep(.03,5.,rotation+speed*.33)*stress)
		var spray:=smoothstep(.0,18.,rotation+absf(w.sideways))
		var pool:=smoothstep(.004,.116,m.water)
		var digging:=smoothstep(.0,.17,w.sunk)
		var plume:=flow*(.12+.43*spray+.28*digging+.27*smoothstep(.43,10.,absf(w.slip_speed)))
		var deposit:=plume*m.yielding*(.07+.15*m.sand+.39*m.wet+.92*m.clay)
		# Loose dry grains bounce off a clean sill. A damp or previously
		# muddy surface retains more; wet sand sticks as a separate paste.
		var dry_sand:=m.sand*(1.-smoothstep(.12,.42,m.wet))
		deposit*=1.-dry_sand*.60*(1.-.78*damp[i])
		var water:=flow*pool*sqrt(m.coverage)
		var wash:=water*(1.-m.clay)*(.14+.72*spray+.19*minf(1.,m.flow.length()))*(1.-.7*m.suspended)
		deposit+=water*m.suspended*.18
		deposit*=1.-.94*pool*(1.-m.clay)
		var shake:=.0018+.014*wind+.005*minf(3.,absf(w.damping))
		var shed:=shake*(1.-damp[i])*(.78+grit[i]+dry_sand*1.76)
		var capture:=1.-exp(-dt*deposit*.35)
		var blend:=minf(1.,capture/maxf(.025,soil[i]))
		grit[i]=lerpf(grit[i],maxf(m.sand,(1.-m.wet)*.50),blend)
		var high:=clampf((.13+.46*spray+.33*digging+.25*pool)*(.99-clearance+.12),.08,1.)
		lift[i]=lerpf(lift[i],high,blend)
		aft[i]=lerpf(aft[i],clampf(.5+.18*w.rolling_speed,0.,1.),blend)
		soil[i]=lerpf(soil[i],1.,capture)*exp(-(shed+wash)*dt)
		var stick:=water*2.7+deposit*1.35
		damp[i]=clampf(lerpf(damp[i],maxf(m.wet,pool),1.-exp(-dt*stick))*exp(-air*dt),0.,1.)
		if w.front:
			arriving+=deposit*(.35+.65*spray)*high*.55
			splash+=high*water
			rinse+=high*wash
	# Integrated exposure, used to refill blade paths only when new spray lands.
	deposits+=arriving*dt
	droplets+=(splash*1.5+arriving*.67)*dt
	screen=lerpf(screen,1.,1.-exp(-dt*arriving*.44))*exp(-dt*(rinse*.36+.002+.002*wind))
	dew=lerpf(dew,1.,1.-exp(-dt*(splash*1.5+arriving*.67)))*exp(-dt*(air+.15+.50*wind))

func visible() -> bool:
	return soil.length_squared()>.00018 or damp.length_squared()>.0005 or screen>.01 or dew>.015

func clean() -> void:
	soil=Vector4.ZERO
	damp=Vector4.ZERO
	grit=Vector4.ZERO
	lift=Vector4.ZERO
	aft=Vector4.ZERO
	screen=0.
	dew=0.
	# Keep cumulative spray counters monotonic for the blade controller.
	sweep_history.fill(1.)
