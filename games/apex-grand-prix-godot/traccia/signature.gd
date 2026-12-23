extends RefCounted
# Per-seat offline test data only. No account IDs or server rights.
const STEP=2.0
const MAX_POINTS=4097
var anchor=Vector3.ZERO
var last=Vector3.ZERO
var heights=[]
var remaining=STEP
var state="empty"
var curve=[]
var serial=1
var nick=""
var file=""
func open(seat):
	serial=clampi(seat,1,2)
	file="user://traccia_T0%d.cfg"%serial
	var cfg=ConfigFile.new()
	if cfg.load(file)!=OK:
		var prior=OS.get_user_data_dir().get_base_dir().path_join("MOTERRAIN Traccia Test").path_join(file.get_file())
		if FileAccess.file_exists(prior):cfg.load(prior)
	nick="GlorryKid" if seat==1 else "CEO Kirvin"
	curve=cfg.get_value("pilot","lines",[])
	if curve.size()!=99 or not curve.all(func(x):return (x is float or x is int) and is_finite(x) and x>=0. and x<=1.):curve=[]
	state="empty" if curve.is_empty() else "saved"
	heights=[]
func save():
	var cfg=ConfigFile.new()
	if state=="saved":cfg.set_value("pilot","lines",curve)
	return cfg.save(file)
func record(p):
	if state=="saved":return
	heights=[snappedf(p.y,.001)]
	anchor=p
	last=p
	remaining=STEP
	curve=[]
	state="record"
func cancel():
	if state in ["record","review"]:
		state="empty"
		heights=[]
		curve=[]
func tick(p):
	if state!="record":return
	var gap=Vector2(p.x-last.x,p.z-last.z).length()
	if gap>12.:
		cancel()
		return
	if gap<.0001:return
	var travelled=0.
	while travelled+remaining<=gap:
		travelled+=remaining
		var point=last.lerp(p,travelled/gap)
		heights.append(snappedf(point.y,.001))
		anchor=point
		remaining=STEP
		if heights.size()>=MAX_POINTS:
			finish()
			return
	remaining-=gap-travelled
	last=p
func distance():
	return maxi(0,heights.size()-1)*2
func finish():
	if state!="record" or distance()<60:return false
	curve=[]
	var band=maxf(1.4,heights.size()*.021)
	var smoothed=[]
	var lo=INF
	var hi=-INF
	for i in 99:
		var x=(heights.size()-1)*i/98.
		var sum=0.
		var weight=0.
		for j in range(maxi(0,int(x-3.*band)),mini(heights.size(),ceili(x+3.*band)+1)):
			var k=exp(-.5*pow((j-x)/band,2.))
			sum+=heights[j]*k
			weight+=k
		var h=sum/weight
		lo=minf(lo,h)
		hi=maxf(hi,h)
		smoothed.append(h)
	# Preserve a subtle profile on flat road, with an individual low-amplitude
	# curvature even if two cars traverse the same path.
	for i in 99:
		var t=i/98.
		var profile=(smoothed[i]-(lo+hi)*.5)/maxf(hi-lo,.9)
		var unique=.054*sin(TAU*t*1.35+serial*2.39996)*sin(PI*t)
		curve.append(clampf(.5+.88*profile+unique,0.,1.))
	state="review"
	return true
func confirm():
	if state!="review" or curve.size()!=99:return false
	state="saved"
	if save()!=OK:
		state="review"
		return false
	return true


# The room only needs a compact, bounded relief profile, never GPS coordinates.
static func pack_curve(seat):
	if seat not in [1,2]:return ""
	var sig=load("res://traccia/signature.gd").new()
	sig.open(int(seat))
	if sig.curve.size()!=99:return ""
	var wire=""
	for i in range(0,99,2):wire+="%x"%roundi(15.*sig.curve[i])
	return wire

static func valid_curve(text):
	return text is String and text.length()==50 and text.is_valid_hex_number(false) and text[0] not in ["+","-"]

static func unpack_curve(text):
	if not valid_curve(text):return []
	var samples=[]
	for c in text:
		var h=c.hex_to_int()/15.
		if not samples.is_empty():samples.append((samples[-1]+h)*.5)
		samples.append(h)
	return samples
