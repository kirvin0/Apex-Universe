extends "res://scripts/roam/yard_sites.gd"
## Fixed infrastructure, batched into the surrounding district's material sets.
const Stops=preload("res://scripts/roam/roadside.gd")
const WHITE=12
const DARK=14
const AMBER=15
const TEAL=11

func install(builder):
	kit=builder
	for id in Stops.SITES:
		var site:Dictionary=Stops.SITES[id]
		centre=site.at
		yaw=site.yaw
		along=Vector2(sin(yaw),cos(yaw))
		side=Vector2(cos(yaw),-sin(yaw))
		base=kit.yard.height(centre.x,centre.y)
		if id=="central":
			# The original baked station already has four dispenser islands.
			# Add charging pedestals on the existing islands, outside the lanes.
			for s in [-1,1]:
				piece(5.,1.16,7.1*s,1.24,2.32,.56,TEAL)
				front_sign(5.,1.7,7.42*s,s,"EV",.005,1.18,.81,TEAL)
				piece(5.,1.12,7.43*s,.66,.28,.08,DARK)
				piece(5.,1.16,7.49*s,.49,.06,.02,6)
				kit.rod(spot(4.5,1.9,7.3*s),spot(4.33,.56,7.51*s),.079,DARK)
			continue
		var pump:bool=site.kind==Stops.FUEL
		var wash:bool=site.kind==Stops.WASH
		var accent:=TEAL if wash else (13 if pump else 1)
		var title:String="АВТОМОЙКА" if wash else ("АВТОСЕРВИС" if not pump else ("АЗС   /   ПЕРЕВАЛ" if id=="alpine" else "АЗС   /   ВОСТОК"))
		foundation()
		roof(title,accent,7 if id=="alpine" else 1)
		totem("АЗС" if pump else ("МОЙКА" if wash else "СЕРВИС"),"95   /   EV" if pump else ("24   /   7" if wash else "БОКС   01"),accent)
		if pump:
			dispenser(-1)
			dispenser(1)
		elif wash:wash_bay()
		else:shop()
	kit=null

func front_sign(x,y,z,s,caption,scale,w,h,c):
	piece(x,y,z,w,h,.14,c)
	var p:=spot(x,y,z+.082*s)
	kit.sign_at(p.x,p.y,p.z,yaw+(PI if s<0 else 0.),caption,scale)

func foundation():
	# Match the height and tyre material under the concrete slab, including
	# the two entrances. Feather the margins without changing a traffic lane.
	var world=kit.yard.heights
	for i in range(-20,21):
		for j in range(-20,21):
			var d:=Vector2(i,j)
			var q:=d.rotated(yaw).abs()
			var margin:=maxf(q.x-7.,q.y-8.)
			# The back of the mountain forecourt meets a bank. Give the
			# driveway a long run-out, retaining the original road and slab.
			var lane:=1.-smoothstep(3.,7.,q.x)
			var blend:=3.+5.*lane
			if margin>=blend:continue
			var idx:int=int(centre.y+j+2048)*4096+int(centre.x+i+2048)
			var delta:float=(world.heights[idx]-base)*(1.-smoothstep(0.,blend,margin))
			world.heights[idx]-=delta
			kit.yard.cut[idx]=delta
			if margin>.1+4.*lane:continue
			world.strata[4*idx]=0x22
			world.strata[4*idx+1]=0
			world.strata[4*idx+2]=0
			world.strata[4*idx+3]=160
	for row in 4:
		for col in 4:piece(-5.1+3.4*col,-.157,-5.7+3.8*row,3.38,.35,3.78,8)
	for s in [-1,1]:
		piece(2.31*s,.028,0.,.11,.013,12.6,WHITE)
		for i in 4:piece(5.96*s,.125,-4.5+3*i,.28,.27,2.93,1 if i%2 else 3,true)
		for z in [-5.,5.]:
			piece(2.85*s,.47,z,.17,.94,.17,AMBER,true)
			for y in [.49,.73]:piece(2.85*s,y,z,.18,.1,.18,DARK)
			kit.rod(spot(1.65*s,.035,z),spot(1.24*s,.035,z-signf(z)*.67),.047,AMBER)

func roof(title,accent,trim):
	piece(0.,4.83,0.,11.1,.29,12.9,8)
	for x in range(-5,6):piece(x,5.02,0.,.078,.12,12.88,1)
	for s in [-1,1]:
		piece(0.,4.63,6.45*s,11.44,.97,.22,accent)
		piece(0.,5.16,6.45*s,11.52,.11,.24,trim)
		front_sign(0.,4.62,6.60*s,s,title,.007,8.35,.86,DARK if accent==TEAL else accent)
		piece(0.,4.13,6.55*s,11.45,.055,.12,6)
		piece(5.62*s,4.68,0.,.18,1.,13.18,trim)
		piece(5.73*s,4.34,0.,.08,.12,13.,accent)
		for z in [-4.7,4.7]:
			post(s*4.68,z,4.74,.35,trim)
			kit.rod(spot(4.68*s,3.37,z),spot(3.21*s,4.58,z),.17,trim)
			piece(0.,4.6,z,10.6,.18,.26,1)
		for z in [-3.1,0.,3.1]:
			piece(1.9*s,4.63,z,2.05,.15,.57,DARK)
			piece(1.9*s,4.54,z,1.86,.07,.45,6)

func totem(title,subtitle,accent):
	piece(-5.4,2.75,6.41,.4,5.5,.4,DARK,true)
	piece(-5.4,.31,6.41,1.49,.62,1.,8,true)
	piece(-5.4,5.95,6.41,2.52,.1,.58,6)
	for s in [-1,1]:
		front_sign(-5.4,5.45,6.41+.22*s,s,title,.0057,2.51,.91,accent)
		front_sign(-5.4,4.56,6.41+.22*s,s,subtitle,.004,2.5,.86,DARK)

func dispenser(s:int):
	var x:=s*3.48
	piece(x,.11,0.,1.38,.22,6.,3,true)
	piece(x,1.29,0.,1.15,2.26,1.19,WHITE,true)
	var c:=TEAL if s==1 else 13
	piece(x,2.43,0.,1.29,.21,1.31,c)
	for f in [-1,1]:
		front_sign(x,1.96,.64*f,f,"EV" if s==1 else "95",.004,1.14,.65,c)
		piece(x,1.34,.612*f,.86,.49,.09,DARK)
		piece(x,1.39,.66*f,.58,.13,.024,6)
		for k in 4:piece(x-.27+k*.18,1.18,.66*f,.1,.051,.035,3)
		var last:=spot(x,2.34,f*.62)
		for k in range(1,11):
			var t:=k*.1
			var pos:=spot(x,2.34-1.06*t-1.36*sin(t*PI),f*(.65+.6*sin(PI*t*.75)))
			kit.rod(last,pos,.062,DARK)
			last=pos
		kit.rod(last,spot(x,1.58,f*.66),.125,c)

func wash_bay():
	for s in [-1,1]:
		piece(s*4.47,1.98,0.,.14,3.93,10.,4,true)
		piece(s*3.36,.27,0.,.67,.51,10.1,8,true)
		piece(s*2.99,2.09,0.,.13,.14,10.8,TEAL)
		for z in [-3.4,0.,3.4]:
			piece(s*3.28,2.11,z,.34,4.22,.44,TEAL,true)
			for i in 5:piece(s*3.05,.65+.63*i,z,.21,.08,.19,3)
			kit.rod(spot(s*3.28,3.34,z),spot(s*2.38,4.,z),.15,WHITE)
			piece(0.,4.03,z,6.8,.24,.43,4)
			for x in [-2,-1,0,1,2]:piece(x,3.85,z,.16,.15,.17,3)
		for i in 13:piece(4.38*s,.45+i*.265,0.,.07,.05,9.98,3)
		piece(0.,.035,5.43*s,4.22,.02,.4,DARK)
		for i in 26:piece(-2.+i*.16,.05,5.43*s,.035,.02,.38,8)

func shop():
	for s in [-1,1]:
		piece(4.86*s,2.19,0.,.21,4.38,12.,1,true)
		for i in 12:piece(4.72*s,2.13,-5.5+i,.12,4.24,.058,8)
		piece(4.47*s,.59,0.,.72,1.16,6.2,13,true)
		piece(4.43*s,1.18,0.,.89,.09,6.33,3)
		for i in 8:piece(4.09*s,.16+i*.123,0.,.055,.035,6.,1)
		piece(3.*s,1.92,0.,.42,3.84,.85,AMBER,true)
		piece(2.78*s,2.03,0.,.048,3.41,.52,1)
		for z in [-2.5,2.5]:
			piece(4.63*s,2.78,z,.15,1.33,3.1,4)
			for j in [-1,0,1]:piece(4.54*s,2.78,z+j,.06,1.33,.06,WHITE)
			kit.rod(spot(2.94*s,.19,0.),spot(2.22*s,.19,z*.73),.15,AMBER)
		for i in 6:piece(0.,4.08+i*.1,6.23*s,9.66,.08,.19,3)
		piece(1.06*s,.035,0.,.46,.025,8.6,1)
