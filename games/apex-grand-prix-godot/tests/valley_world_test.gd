extends SceneTree
const Map=preload("res://scripts/roam/blackstone.gd")
var g:=Map.new()
var fails:=0
var checks:=0
func verify(ok:bool,subject:String):
	checks+=1
	if not ok:
		push_error(subject)
		fails+=1

func _initialize():
	if not g.open(false):quit(1);return
	verify(g.routes.size()>=80 and g.launch_sites.size()>=12 and g.areas.size()>=10,"Expected the full valley")
	verify(not g.routes["secret-willow"].visible,"No map spoiler")
	verify(g.road_points.size()>500,"Recovery coverage")
	var n=0
	var hits=0
	for r in g.routes.values():
		var p:PackedVector2Array=r.path
		var m:=0
		var at:=Vector2.ZERO
		for i in range(1,p.size()):
			var f:Vector2=(p[i]-p[i-1]).normalized()
			for k in range(1,6):
				var t=p[i-1].lerp(p[i],k*.2)
				var h=g.field_height(t)
				var deck=g.structures.elevation(g.structures.bridges,t)
				if deck>h-.03 and r.id in ["trumpet","pass","lakeside","bypass"]:
					if not (r.id=="bypass" and t.y>700.):h=deck
				var corr=g.obstacles.correction(t,f,1.4,1.06,h+.07,h+1.26)
				if corr.length()>0.:
					if m==0:at=t
					m+=1
				n+=1
		if m:print(r.id," ",m," first=",at," sheet=",at*Vector2(.362,.2715)+Vector2(724,543))
		hits+=m
	for site in g.launch_sites:
		if not g.obstacles.available(site.point,g.field_height(site.point)):
			print("occupied ",site.id)
			hits+=1
	print(n," samples / ",hits," hits, ",g.road_points.size()," recovery sites")
	verify(hits==0,"Road obstructions")
	clear_verges()
	survey()
	parked()
	root_crossing()
	print("VALLEY MAP ",checks," checks, ",fails," failures")
	quit(1 if fails else 0)

# Centre-line probes miss roadside buildings and non-solid scenery.
func clear_verges():
	var lots:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/blackstone_sites.json"))
	for k in g.yards.props:lots[k].append_array(g.yards.props[k])
	verify(g.obstacles.available(Vector2(-479.71,548.74),24.,1.1),"Drift clearance in the factory yard")
	for point in [Vector2(1163,1428),Vector2(1403,1409),Vector2(-391,874),Vector2(893,994),Vector2(1066.57,-1065.01),Vector2(1064.38,-1056.49),Vector2(1078.09,-1059.78),Vector2(1053.43,-1066.2)]:
		for label in ["Shack","GarageTent","Pallet","Drums"]:
			verify(not lots[label].any(func(v):return Vector2(v[0],v[2]).distance_to(point)<1.),"Clear site "+str(point)+" "+label)
		verify(g.obstacles.available(point,g.field_height(point),.9),"No stale collision "+str(point))

const Fleet=preload("res://scripts/roam/settlements.gd")
func parked():
	var lots:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/blackstone_sites.json"))
	for label in Fleet.GEAR.keys()+["Tanker"]:
		var wheels:Array=Fleet.GEAR["Tractor" if label=="Tanker" else label]
		var high:=-INF
		var low:=INF
		for record in lots[label]:
			var pose:=Fleet.seated(label,record,g)
			for wheel:Vector2 in wheels:
				var p:=pose*Vector3(wheel.x,0.,wheel.y)
				var gap:=p.y-g.field_height(Vector2(p.x,p.z))
				high=maxf(gap,high)
				low=minf(gap,low)
		print(label," tyre clearances ",low," to ",high)
		verify(low>-.073 and high<.012,"Parking contact "+label)

# Cross four true root meshes twice with the front left contact, starting
# 3 m short. The surrounding surface can erode; the exposed wood cannot.
func root_crossing():
	var cars:Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars
	var sim:=preload("res://scripts/roam/drive.gd").new()
	var probe:=Map.Ground.Patch.new()
	for sample in [
		[330.4,-398.7,331.252,-399.882,.087], [49.6,-1219.5,51.695,-1219.238,.071],
		[204.4,-600.5,203.3,-599.534,.068], [593.4,-1363.1,595.528,-1363.153,.060]
	]:
		var target:=Vector2(sample[0],sample[1])
		var dir:=(target-Vector2(sample[2],sample[3])).normalized().orthogonal()
		var yaw:=atan2(-dir.x,dir.y)
		sim.open(g,cars[0],Vector3(target.x,yaw,target.y))
		var start:Vector2=target-(sim.player.wheels[0].patch.at-target)-dir*3.
		for rep in 2:
			sim.place(Vector3(start.x,yaw,start.y))
			sim.player.vx=dir.x*4.
			sim.player.vz=dir.y*4.
			var load_peak:=0.
			for i in 114:
				sim.step(1./60.,{"throttle":.095})
				var tyre=sim.player.wheels[0]
				if tyre.patch.dh>.033:load_peak=maxf(load_peak,tyre.load_n)
			verify((Vector2(sim.player.pos.x,sim.player.pos.z)-start).dot(dir)>3.5,"Car cleared root")
			g.sample(target,probe)
			verify(absf(probe.dh-sample[4])<.001 and probe.depth==0.,"Covered wood must support repeated visits")
			verify(probe.density>=900. and probe.density<1200.,"Timber density in kg per cubic metre")
			verify(load_peak>3000. and sim.player.pos.is_finite(),"Root missed by loaded contact")

func survey():
	for site in g.launch_sites:
		var s:=g.spawn(site.id)
		verify(Vector2(s.x,s.z).distance_to(site.point)<.015 and is_equal_approx(site.yaw,s.y),"Placement "+site.id)
		verify(g.location(site.point).name==site.name,"District name "+site.id)
		var nearest:=g.recovery(site.point)
		var p:=Vector2(nearest.x,nearest.z)
		verify(g.obstacles.available(p,g.field_height(p)),"Clear space "+site.id)
		var sample:=Map.Ground.Patch.new()
		g.prepare(g.field_height(p))
		g.base_material(p,sample)
		verify(sample.kind<=2 and sample.water<.05,"Paved recovery "+site.id)
	for p in g.routes["runway"].path:
		if g.location(p).id!="strip":
			verify(false,"Outside airfield "+str(p))
			break
	for deck in g.atlas.decks:
		var line:Array=deck.guide
		var max_top:=-INF
		var deviation:=.0
		for i in range(0,line.size()-4,4):
			var start:=Vector2(line[i],line[i+2])
			var end:=Vector2(line[i+4],line[i+6])
			var tangent:=(end-start).normalized()
			var normal:=Vector2(-tangent.y,tangent.x)
			for k in 6:
				var u:=k*.2
				for lane in range(-10,11):
					var d:=.05*lane*float(deck.width)
					var point:=start.lerp(end,u)+normal*d
					var crossfall:=d*lerpf(line[i+3],line[i+7],u)
					var gap:=g.field_height(point)-lerpf(line[i+1],line[i+5],u)-crossfall
					max_top=maxf(gap,max_top)
					if (i==0 and k==0 or i==line.size()-8 and k==5) and abs(lane)<9:
						deviation=maxf(deviation,absf(gap))
		print(deck.id," protrusion %.3f m, joint %.3f m"%[max_top,deviation])
		verify(max_top<.012,"Terrain protrudes through "+deck.id)
		verify(deviation<.056,"Height step at "+deck.id)
		var clearance:=0.
		var probe:=Vector2.ZERO
		for i in range(0,line.size(),4):
			var p:=Vector2(line[i],line[i+2])
			var gap:=float(line[i+1])-g.field_height(p)
			if clearance<gap:
				clearance=gap
				probe=p
		var altitude:=g.field_height(probe)
		g.prepare(altitude+clearance+.2)
		verify(clearance>4. and absf(g.base_height(probe)-altitude-clearance)<.1,"Raised deck "+deck.id)
		g.prepare(altitude+.1)
		verify(absf(g.base_height(probe)-altitude)<.02,"Independent underpass "+deck.id)
	for tunnel in g.atlas.tunnels:
		var line:Array=tunnel.guide
		var i:=floori(line.size()/8.)*4
		var p:=Vector2(line[i],line[i+2])
		var span:=g.structures.overhead(p)-g.field_height(p)
		verify(span>5. and span<8.,"Driveable tunnel "+tunnel.id)
