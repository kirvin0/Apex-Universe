extends RefCounted
## One description for collision spans and visible instances. Coordinates in metres.
var blocks:Dictionary={}
var solid:Dictionary={}
var signs:=[]
var spans
var heights
var courts := preload("res://scripts/roam/courtyards.gd").new()
var premises := preload("res://scripts/roam/premises.gd").new()
const PALETTE:=["a29883","353d42","e39123","d5d3b6","336a77","a04632","b6efff","605444","6c746f","1d262c","ae562e","1f4c51","eceada","b54127","20292c","ffb72b"]

func part(x,y,z,w,h,d,c,blocking:=false,angle:=0.,pitch:=0.):
	var p:=Vector3(x,y,z)
	var basis:=Basis(Vector3.UP,angle)*Basis(Vector3.RIGHT,pitch)
	var key:=Vector3i(floori(x/128.),c,floori(z/128.))
	if not blocks.has(key):blocks[key]=[]
	blocks[key].append(Transform3D(basis.scaled_local(Vector3(w,h,d)),p))
	if not blocking:return
	barrier(p,w,h,d,angle)

func barrier(p:Vector3,w,h,d,angle):
	var x:=p.x
	var z:=p.z
	var y:=p.y
	var basis:=Basis(Vector3.UP,angle)
	var arr:=PackedFloat32Array([x,z,w*.5,d*.5,y-h*.5,y+h*.5,basis.x.x,basis.x.z,0])
	var ext:Vector2=Vector2(absf(basis.x.x)*w+absf(basis.z.x)*d,absf(basis.x.z)*w+absf(basis.z.z)*d)*.5+Vector2.ONE*4.
	var u:=Vector2(x,z)
	var low:=Vector2i(((u-ext+Vector2.ONE*2048.)/16.).floor())
	var high:=Vector2i(((u+ext+Vector2.ONE*2048.)/16.).floor())
	for i in range(low.x,high.x+1):
		for j in range(low.y,high.y+1):
			var cell:=256*j+i
			if not solid.has(cell):solid[cell]=[]
			solid[cell].append(arr)

func install(world):
	spans=world.structures
	heights=world
	if not Ramp.valid():
		push_error("Invalid P2 ramp survey")
		return false
	parking()
	districts()
	preload("res://scripts/roam/yard_detail.gd").new().install(self)
	premises.install(self)
	if not courts.install(self):
		push_error("Courtyard survey mismatch")
		return false
	heights=null
	spans=null
	var grid=world.obstacles
	var cells:PackedInt32Array=grid.spans.duplicate()
	var offsets:=PackedInt32Array()
	var last:=0
	var keys:=solid.keys()
	keys.sort()
	for key in keys:
		var edge:int=grid.spans[key+1]
		offsets.append_array(grid.offsets.slice(last,edge))
		last=edge
		for a in solid[key]:
			offsets.append(grid.shapes.size())
			grid.shapes.append_array(a)
		var end:int=keys[keys.bsearch(key)+1] if key!=keys.back() else cells.size()-1
		for j in range(key+1,end+1):cells[j]+=offsets.size()-edge
	offsets.append_array(grid.offsets.slice(last))
	grid.spans=cells
	grid.offsets=offsets
	solid.clear()
	premises.index_original(world)
	return true

func post(x,z,y,h,w:=.8):
	part(x,y+h*.5,z,w,h,w,0,true)
	part(x,y+.64,z,w+.03,1.28,w+.03,2)
	for j in 3:part(x,y+.22+.38*j,z,w+.05,.16,w+.05,1)
	part(x,y+h-.29,z,w*1.65,.58,w*1.65,8)
	if h<7.9:return
	for dx in [-.24,.24]:
		for dz in [-.24,.24]:part(x+dx,y+h+.42,z+dz,.04,1.4,.04,7)

const Ramp=preload("res://scripts/roam/parking_ramp.gd")

func parking():
	for x in [-1387.,-1358.]:
		var guide:=[]
		# One-metre chords carry both the rendered surface and tyre support.
		# The extra six metres merge with the existing yard before the rails.
		for z in range(int(Ramp.START),int(Ramp.END)+1):
			var y:=Ramp.height(x,z)
			guide.append_array([x,y,z,0.])
			if z==int(Ramp.START):continue
			var dy:float=y-guide[-7]
			var pitch:=-atan(dy)
			var mid:float=y-dy*.5
			part(x,mid-.225/cos(pitch),z-.5,13.,.45,sqrt(1.+dy*dy)+.01,8,false,0.,pitch)
			if z>1200:
				for s in [-1.,1.]:
					part(x+s*5.28,mid+.011,z-.5,.15,.009,sqrt(1.+dy*dy)+.002,3,false,0.,pitch)
		for j in range(1,29):
			var z:=1200.+2*j
			var y:=Ramp.height(x,z)
			var dy:=y-Ramp.height(x,z-2.)
			var pitch:=-atan2(dy,2.)
			var mid:=y-dy*.5
			for s in [-1,1]:
				part(x+s*6.28,mid+.34,z-1,.38,.84,2.1,2 if j%4<2 else 1,true,0.,pitch)
				if j%4==0:
					part(x+s*6.28,y+.81,z,.28,.09,.28,6)
					if j>=12:
						# Bring the outside pier inside the beam, off the jump approach.
						var span:=4.4 if x==-1387. and s<0 and j==24 else 5.4
						post(x+s*span,z,23.8,y-24.25)
				if j<=14:part(x+s*6.28,mid-2.2,z-1,.38,4.4,2.,8,true)
		# Close the taper under the ramp at the last full-height section.
		# The top is below the deck, so cars on the ramp see no step.
		var head:=Ramp.height(x,1227.5)-.44
		part(x,(head+23.82)*.5,1227.72,12.42,head-23.82,.48,8,true)
		for j in 12:
			part(x-5.5+j,head-.35,1227.98,1.,.32,.05,2 if j%2==0 else 1)
		spans.add({"guide":guide,"width":12.3})
	part(-1371,30.50,1275,50,.6,38,0)
	spans.add({"guide":[-1371.,30.8,1256.,0.,-1371.,30.8,1294.,0.],"width":49.3})
	for x in [-1395,-1375,-1347]:
		for z in [1257,1275,1293]:
			if absf(x-(-1396.+(z-1256.)*.53))>9.:post(x,z,23.5,6.8,1.1)
		part(x,29.89,1275,1.25,.78,38,8)
	for z in [1256,1266,1276,1286,1293]:
		part(-1371,29.93,z,50,.66,.82,8)
		for x in [-1385,-1361]:part(x,29.54,z,4,.09,.16,6)
	for s in [-1,1]:
		var edge:float=-1371+s*24.74
		part(edge,31.12,1275,.48,.75,38,8,true)
		part(edge,31.76,1275,.12,.1,38,2)
		for z in range(1257,1295,3):part(edge,31.63,z,.11,.44,.11,1)
	for x in range(-1395,-1345,2):
		part(x,31.2,1293.7,2,.8,.58,2 if x%4==1 else 1,true)
		if abs(x+1387)>7 and abs(x+1358)>7:part(x,31.2,1256.3,2,.8,.58,8,true)
		if x%4==1:part(x,30.81,1290,.11,.018,6,3)
	for x in [-1387,-1358]:
		for z in range(1258,1274,3):part(x,30.81,z,.14,.02,1.6,3)
	# Open concrete frame, load-through bays and amber edge bars.
	for x in [-1424,-1410,-1396]:
		for z in [1168,1185]:
			post(x,z,23.,8.,1.)
			part(x,30.8,1176.5,1,.85,19,0)
	for z in [1168,1185]:
		part(-1410,30.8,z,30,.85,1,0)
		part(-1410,31.34,z,30,.22,1,2)
		for x in [-1417,-1403]:part(x,30.3,z,5,.11,.33,6)
	for j in 9:part(-1423+j*3,31.16,1176,2.92,.34,17,8)
	# Incomplete viaduct well above both existing access roads.
	for x in [-1463,-1437,-1416]:
		post(x,1153,24.,12.,1.75)
		part(x,35.65,1153,3,1.4,13,8)
	for z in range(1148,1159,2):part(-1434,36.86,z,69,1.55,1.13,0)
	part(-1434,37.9,1153,69,.65,13,8)
	for z in [1146.8,1159.2]:
		part(-1434,38.48,z,69,.65,.38,0)
		for j in range(9):part(-1400-j*8,38.97,z,.16,1.24,.16,2)
		part(-1434,39.46,z,68,.1,.1,2)
	for i in 12:part(-1399.4,37.6,1147.5+i,.24,1.37,1,1 if i%2 else 2)
	# Stacks of prestressed concrete with cribbing and work cabins.
	for x in [-1374,-1369]:
		for z in [1217,1238]:
			for i in 5:
				part(x,24.34+i*.62,z,3,.44,12,0,true)
				for s in [-4,4]:part(x,24.07+i*.62,z+s,3.05,.14,.22,7)
	for z in [1259,1270,1281]:
		part(-1332,25.46,z,4.1,3.,9,4,true)
		part(-1332,27.,z,4.45,.24,9.3,3)
		for d in [-2,1.7]:part(-1334.1,25.74,z+d,.2,1.2,2,9)
	excavate()

func excavate():
	for x in range(-1431,-1402):
		for z in range(1154,1171):
			var i:int=(2048+z)*4096+2048+x
			var weight:=smoothstep(0.,7.,minf(x+1431,-1402-x))*smoothstep(0.,6.,minf(z-1154,1171-z))
			var drop:float=(heights.heights[i]-(24.55-.027*(x+1418)))*weight
			heights.heights[i]-=drop
			cut[i]=drop
	# Local cut in exactly the same samples as the tyre and terrain grids.
	for x in range(-1386,-1366):
		for z in range(1180,1196):
			var q:float=Vector2((x+1376.)/10.,(z-1189.)/5.5).length()
			var drop:=1.9*(1.-smoothstep(.38,1.,q))
			var i:int=(2048+z)*4096+2048+x
			heights.heights[i]-=drop
			cut[i]=drop
	for j in 12:
		var a:=TAU*j/12.
		part(-1376+cos(a)*10.7,24.43,1189+sin(a)*6.,.18,.88,.18,2)
		part(-1376+cos(a)*10.7,24.78,1189+sin(a)*6.,.21,.2,.21,3)
var cut:Dictionary={}

# One set of ground footprints for works.glb, shared with the baked town.
# Rows are local X/Z, width, length and the bottom/top of the solid (metres).
var _contacts:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/blackstone_contacts.json"))
var props:Dictionary={}
var parked:=[]
var labels:=[]
func asset(kind:String,x:float,z:float,yaw:=0.,seat:=INF):
	var y:float=seat if is_finite(seat) else heights.field_height(Vector2(x,z))
	if not props.has(kind):props[kind]=[]
	props[kind].append([x,y,z,yaw,1.])
	var profile:="Freight" if kind.begins_with("Freight") else ("Tractor" if kind=="Tanker" else kind)
	var basis:=Basis(Vector3.UP,-yaw)
	for row:Array in _contacts[profile]:
		var centre:=Vector3(x,y,z)+basis*Vector3(row[0],(row[4]+row[5])*.5,row[1])
		barrier(centre,row[2],row[5]-row[4],row[3],-yaw)

func height(x,z)->float:
	return heights.field_height(Vector2(x,z))

func parking_spot(x,z,yaw,id,y:=INF):
	if not is_finite(y):y=height(x,z)
	parked.append([Vector3(x,y+.035,z),yaw,id])
	barrier(Vector3(x,y+.69,z),1.85,1.36,4.35,yaw)

func canopy(x,z,width,depth,colour,caption,angle:=0.,tall:=5.):
	var y:=height(x,z)
	var side:=Vector2(cos(angle),-sin(angle))
	var face:=Vector2(-side.y,side.x)
	for s in [-1,1]:
		for t in [-1,1]:
			var p:Vector2=Vector2(x,z)+side*s*(width*.5-.4)+face*t*(depth*.5-.55)
			post(p.x,p.y,y-1,tall+1,.63)
		for j in 3:
			part(x+side.x*s*width*.5,y+tall-.3*j,z+side.y*s*width*.5,.31,.2,depth,1,false,angle)
		part(x+face.x*s*depth*.5,y+tall,z+face.y*s*depth*.5,width,1.16,.41,colour,false,angle)
		labels.append([Vector3(x+face.x*s*(depth*.5+.26),y+tall,z+face.y*s*(depth*.5+.26)),angle+(PI if s<0 else 0.),caption,Vector2(width,1.16)])
		part(x+face.x*s*depth*.34,y+tall-.34,z+face.y*s*depth*.34,width*.66,.08,.28,6,false,angle)
	part(x,y+tall+.2,z,width+.18,.29,depth+.2,8,false,angle)
	for i in range(-int(depth/2),int(depth/2),2):
		part(x+face.x*i,y+tall+.43,z+face.y*i,width,.12,.17,1,false,angle)
	for i in range(-int(width/2)+1,int(width/2),2):
		part(x+side.x*i,y+tall-.16,z+side.y*i,.17,.22,depth,1,false,angle)

func pad(x,z,w,d,c:=8):
	var y:=height(x,z)
	part(x,y-.23,z,w,.5,d,c)
	for i in [-1,1]:part(x+i*(w*.5-.36),y+.033,z,.13,.024,d,3)

# The two low wooden causeways are approached sideways through the ford.
# Give their exposed sides a graded bank on the shared metre grid. The
# deck still owns the boards, while tyres on either side ride the visible
# terrain. Tall bridges with a road underneath must never get this fill.
func causeway(guide:Array,width:float):
	spans.add({"guide":guide,"width":width})
	var bank:Dictionary={}
	var inside:=width*.5+.35
	var outside:=inside+2.9
	for i in range(4,guide.size(),4):
		var a:=Vector2(guide[i-4],guide[i-2])
		var b:=Vector2(guide[i],guide[i+2])
		var start:=Vector2i((a.min(b)-Vector2.ONE*outside).floor())
		var finish:=Vector2i((a.max(b)+Vector2.ONE*outside).ceil())
		for z in range(start.y,finish.y+1):
			for x in range(start.x,finish.x+1):
				var p:=Vector2(x,z)
				var q:=Geometry2D.get_closest_point_to_segment(p,a,b)
				var lateral:=p.distance_to(q)
				if lateral>=outside:continue
				var idx:=(2048+z)*4096+2048+x
				var y:=lerpf(guide[i-3],guide[i+1],a.distance_to(q)/a.distance_to(b))
				var rise:float=(y-.035-heights.heights[idx])*(1.-smoothstep(inside,outside,lateral))
				# At bends take the envelope once instead of summing both spans.
				if rise>bank.get(idx,0.):bank[idx]=rise
	for idx in bank:
		var rise:float=bank[idx]
		heights.heights[idx]+=rise
		cut[idx]=cut.get(idx,0.)-rise
		# Water is stored as depth in 5 mm units. Keep the waterline fixed.
		var water:int=heights.strata[4*idx+2]
		heights.strata[4*idx+2]=maxi(0,water-roundi(rise*200.))

func embankment():
	# Raised corduroy path along the old marsh approach, with room for
	# the original ruts and the lower, unprotected edges on either side.
	var line:=preload("res://scripts/roam/field_runs.gd").dry_bank(heights.routes["reed-gate"].path)
	var guide:=[]
	var prev:=0.
	for j in range(3,46):
		var q:=line[j]
		var blend:=smoothstep(3.,7.,j)*smoothstep(0.,4.,45-j)
		var elevation:float=height(q.x,q.y)
		var fork:=smoothstep(0.,3.,absf(20.-j))
		var y:=lerpf(elevation,maxf(12.98,elevation+.24),blend*fork)
		guide.append_array([q.x,y,q.y,0.])
		if j>3:
			var axis:=q-line[j-1]
			var yaw:=atan2(axis.x,axis.y)
			var pitch:=-atan2(y-prev,axis.length())
			var length:=sqrt(axis.length_squared()+(y-prev)*(y-prev))
			var centre:=q-axis*.5
			part(centre.x,(prev+y)*.5-.57,centre.y,5.1,1.02,length+.24,7,false,yaw,pitch)
			for i in 12:
				var f:=(i+.5)/12.
				var p:=line[j-1].lerp(q,f)
				part(p.x,lerpf(prev,y,f)-.06,p.y,5.21+.085*(i%3),.12,length/12.-.013,7 if (i+j)%5 else 0,false,yaw,pitch)
			if j%2==0:
				for s in [-1,1]:
					var edge:Vector2=q+axis.normalized().orthogonal()*s*2.7
					part(edge.x,y-.1,edge.y,.16,1.47,.16,7)
					part(edge.x,y+.54,edge.y,.17,.16,.17,3)
		prev=y
	causeway(guide,4.65)

func districts():
	# Parking deck meet, laydown stock and mobile site office.
	for j in 3:parking_spot(-1352-j*4.2,1290,PI+(.09*j),"veloce" if j==0 else "kerbside" if j==1 else "tempest",30.8)
	for j in 2:
		asset("Forklift",-1371+j*6,1205,.3)
		asset("Pallet",-1347,1224+j*4,.5)
		asset("Drums",-1347,1232+j*4)
	# Keep the bucket teeth inside the trench and tracks off the marker.
	asset("Digger",-1373.62,1197.31,PI-.087)
	asset("TowerCrane",-1331,1247,.06)
	asset("Cable",-1326,1270)
	for x in [-1387,-1358]:
		labels.append([Vector3(x,30.,1255.5),PI,"P2    /    ПАРКИНГ",Vector2(11.,.66)])
	for z in [1260,1282]:pad(-1340,z,7,10)
	# Transshipment loop. Keep the old west hall and its service lane open.
	# Freight weigh deck and control room are a single install in courts.
	# Three dock positions have become the side transfer shed and fitting bay.
	for x in [-1271,-1181]:
		asset("FreightTeal",x,419,1.57)
	asset("Scrap",-1172,328,.37)
	asset("FreightRed",-1167,328)
	# Paddock and marked clipping edges off the practice line.
	for j in 3:
		canopy(-473-j*10,789,9.,12.,5,"P  /  0"+str(j+1),.15,4.)
		parking_spot(-473-j*10,789,.15,["cinder","nord","veloce"][j])
	asset("Bleachers",-451,879,-.5)
	for j in 9:
		var p:Vector2=heights.routes["s-ribbon"].path[20+j*3]
		var u:Vector2=(heights.routes["s-ribbon"].path[21+j*3]-p).normalized().orthogonal()
		var marker:Vector2=p+u*12.5
		part(marker.x,height(marker.x,marker.y)+.23,marker.y,.28,.49,.28,2)
	# The truck still picks up from the stock bunker on this apron.
	asset("Hauler",-977,-236,1.3)
	# Summit service station with a terrace rail and turnout.
	asset("Pylon",-519,-1762)
	asset("Marshal",-813,-1242,.21)
	canopy(-357,-1881,11.,9.,1,"ПЕРЕВАЛ",.4,3.9)
	parking_spot(-359,-1882,.27,"nord")
	for i in 9:part(-363+i*1.6,height(-363+i*1.6,-1874)+.44,-1874,1.56,.91,.39,8,true)
	# No residential modules in the forest.
	asset("Woodpile",73,-455,.5)
	asset("Tractor",164,-547,.28)
	for j in 4:
		asset("Woodpile",138,-556+j*2,.24)
		part(142+j*1.2,height(142,-753)+.22,-753+j*.16,1.05,.44,5,7,true)
	asset("Flatbed",98,-771)
	# Drowned boards and dry markers on the natural ridges.
	embankment()
	for p in [Vector2(1001,-1161),Vector2(1092,-1232),Vector2(982,-1085)]:
		for j in 8:part(p.x+j*.62,height(p.x+j*.62,p.y)+.04,p.y,.54,.11,4.6,7)
		part(p.x,height(p.x,p.y)+1.2,p.y-2.2,.15,2.4,.15,2)
	# Old slipway, waiting crew above the beach and a stone viewpoint.
	asset("Boat",550,-301,-.42)
	asset("Shack",638,-232,.45)
	parking_spot(717,-178,1.2,"kerbside")
	for j in 7:part(1193-j*1.3,height(1193-j*1.3,-69)+.26,-69,1.21,.56,.63,8,true)
	# Side taxiway only. The entire runway remains unobstructed.
	asset("Trainer",921,978,1.2)
	# Pull-offs on both sides of the motorway interchange.
	canopy(-498,1612,15.,10.,4,"СЕРВИС",1.48)
	parking_spot(-498,1616,1.4,"cinder")
	parking_spot(-499,1609,1.4,"pinnacle")
	asset("Marshal",1479,1520,.23)


func build(parent:Node3D,rotation_index:=0,previews:Array[Node3D]=[]):
	var models:Dictionary={}
	for bay in parked:
		var model:String=bay[2]
		if absf(bay[0].z-789.)<.1:
			model=["cinder","nord","veloce","stratos","tempest"][posmod(roundi((-473-bay[0].x)/10.)+rotation_index,5)]
		var car=load("res://assets/cars/"+model+"-race.glb").instantiate()
		parent.add_child(car)
		if not models.has(model):
			previews.append(car)
			models[model]=true
		preload("res://assets/native_assets.gd").apply_source_visibility(car)
		car.position=bay[0]
		car.rotation.y=bay[1]
		for mesh in car.find_children("*","MeshInstance3D"):
			mesh.visibility_range_end=220.
			mesh.visibility_range_end_margin=30.
			preload("res://scripts/presentation/render_profile.gd").soften_distance(mesh)
	var lettering := preload("res://scripts/roam/facade_type.gd").new()
	for spec in labels:
		parent.add_child(lettering.make(spec))
	preload("res://scripts/roam/yard_finish.gd").build(parent,blocks,PALETTE)
