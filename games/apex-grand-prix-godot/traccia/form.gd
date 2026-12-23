extends Node3D
# Dimensions in metres. +Z points forward. The side elevation spans pixels
# 114..1472, axle centres 356 and 1223, ground line 444 in the 1586px sheet.
var mats={}
var groups={}
var shell
var cabin
const AXIS_X=.28
var glass_slides=[]
var skates=[]
var spinners=[]
var rings=[]
var steering
var needle
var knob
var dash_gear
var dash_speed
var selector
var tag
var plates=[]
var numbers=[]
var copper_node
var start_time=-5.
var elapsed=0.
var marker
var mirror_dot
var inner_spark
var vertex_total=0
var mesh_count=0
var strokes=[]
var paddles=[]
var side_signs=[1.,-1.]
func mat(k,hex,metal=.0,rough=.35,emit=.0):
	var m=StandardMaterial3D.new()
	m.resource_name=k
	m.albedo_color=Color(hex)
	m.roughness=rough
	m.metallic=metal
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	if emit>0:
		m.emission_enabled=true
		m.emission=Color(hex)
		m.emission_energy_multiplier=emit
	mats[k]=m
	return m

const ASSET="res://traccia/coachwork.scn"
const LIVE=["blink","light","stop","warm","foil"]

var source:PackedScene

func setup():
	name="Traccia"
	source=load(ASSET)
	var assembly=source.instantiate()
	vertex_total=assembly.get_meta("vertices")
	mesh_count=assembly.get_meta("batches")
	var parts=assembly.get_meta("parts")
	for key in parts:
		if parts[key] is Array:
			for path in parts[key]:get(key).append(assembly.get_node(path))
		else:set(key,assembly.get_node(parts[key]))
	var bindings=assembly.get_meta("controls")
	for key in bindings:controls[key]=assembly.get_node(bindings[key])
	# Share the mesh buffers, but never share animated lights or the live inlay.
	mats=assembly.get_meta("materials").duplicate()
	for key in LIVE:mats[key]=mats[key].duplicate()
	for part in assembly.find_children("*","MeshInstance3D",true,false):
		var key=part.mesh.surface_get_material(0).resource_name
		if key in LIVE:part.material_override=mats[key]
	for part in assembly.find_children("*","",true,false):part.owner=null
	for part in assembly.get_children():
		assembly.remove_child(part)
		add_child(part)
	assembly.free()
	return self

# Source for tools/godot-assets/bake_traccia.gd, not built on a joining frame.
func construct():
	name="Traccia"
	shell=Node3D.new()
	cabin=Node3D.new()
	copper_node=Node3D.new()
	add_child(shell)
	shell.name="Shell"
	shell.add_child(cabin)
	cabin.name="Cockpit"
	shell.add_child(copper_node)
	copper_node.name="Traccia_engraving"
	var paint=ShaderMaterial.new()
	paint.shader=preload("res://traccia/coat.gdshader")
	paint.resource_name="Emerald"
	mats.Emerald=paint
	mat("rubber","191a1c",.02,.68)
	mat("well","07090a",.09,.64)
	mat("graphite","11171a",.32,.435)
	mat("seam","050808",.08,.56)
	mat("satin","9f9388",.82,.31)
	mat("rim","bbb6ab",.85,.22)
	mat("edge","dfded6",.81,.16)
	mat("black","0d1113",.39,.215)
	mat("brass","bc6d39",.79,.235)
	mat("coin","de9258",.79,.215)
	mat("foil","e79853",.76,.215,.11)
	mat("blink","ee630d",.1,.35,.03)
	mat("light","def0ff",.01,.15,2.2)
	mat("red","ff0c06",.2,.17,3.8)
	mat("stop","8c0909",.06,.22,.3)
	mat("leather","1b2926",.025,.61)
	mat("cognac","67381d",.02,.56)
	mat("knurl","452717",.085,.47)
	mat("gauge","080b0c",.07,.59)
	mat("amber","ffb35a",0.,.31,1.3)
	var glass=mat("tinted","0c1517",.11,.095)
	glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color.a=.71
	glass.metallic_specular=.32
	glass.cull_mode=BaseMaterial3D.CULL_BACK
	exterior()
	wheels()
	interior()
	trim()
	flush()
	for i in 2:
		for part in spinners[i].get_children():
			spinners[i+2].add_child(part.duplicate())
			vertex_total+=part.mesh.surface_get_array_len(0)
			mesh_count+=1
	set_id("TEST","T00")
	return self

# Merge every static part sharing a material in its own moving assembly.
func sheet(parent,key,rows,flip=false):
	var gkey=str(parent.get_instance_id())+key
	if not groups.has(gkey):groups[gkey]=[parent,key,[],[],[]]
	var g=groups[gkey]
	var count=rows[0].size()
	var start=g[2].size()
	for i in rows.size():
		var p=rows[i]
		for j in count:
			var last=count-1
			var closed=(j==0 or j==last) and p[0].is_equal_approx(p[last]) and count>3
			var next=1 if closed else mini(j+1,last)
			var prev=last-1 if closed else maxi(j-1,0)
			var a=p[next]-p[prev]
			if a.length_squared()<1e-14:
				var adjacent=rows[1 if i==0 else i-1]
				a=adjacent[next]-adjacent[prev]
			var b=rows[mini(i+1,rows.size()-1)][j]-rows[maxi(i-1,0)][j]
			var n=a.cross(b).normalized()
			if flip:n=-n
			g[2].append(p[j])
			g[3].append(n if n.length_squared()>.01 else Vector3.UP)
			if i>0 and j>0:
				var k=start+i*count+j
				if flip:g[4].append_array([k-count-1,k-count,k,k-count-1,k,k-1])
				else:g[4].append_array([k-count-1,k,k-count,k-count-1,k-1,k])

func flush():
	for g in groups.values():
		var data=[]
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX]=PackedVector3Array(g[2])
		data[Mesh.ARRAY_NORMAL]=PackedVector3Array(g[3])
		data[Mesh.ARRAY_INDEX]=PackedInt32Array(g[4])
		var mesh=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
		mesh.surface_set_material(0,mats[g[1]])
		var obj=MeshInstance3D.new()
		g[0].add_child(obj)
		obj.name=g[1]
		obj.mesh=mesh
		if g[1] in ["tinted","light","red","amber","foil","stop"]:obj.cast_shadow=0
		vertex_total+=g[2].size()
		mesh_count+=1
	groups.clear()

func box(parent,key,c,size,rot=Basis.IDENTITY):
	var v=size*.5
	var xx=rot.x*v.x
	var yy=rot.y*v.y
	var zz=rot.z*v.z
	for side in side_signs:
		for pair in [[xx,yy,zz],[yy,zz,xx],[zz,xx,yy]]:
			var a=pair[0]
			var b=pair[1]
			var m=c+pair[2]*side
			sheet(parent,key,[[m-a-b,m+a-b],[m-a+b,m+a+b]],side<0)

func tube(parent,key,points,r,n=7):
	if points.size()<2:return
	var rows=[]
	var prev=Vector3.UP
	var closed=points[0].distance_to(points[-1])<.00001
	for i in points.size():
		var tangent=(points[1 if i==points.size()-1 and closed else mini(i+1,points.size()-1)]-points[points.size()-2 if i==0 and closed else maxi(0,i-1)]).normalized()
		if absf(tangent.dot(prev))>.975:prev=Vector3.RIGHT if absf(tangent.x)<.9 else Vector3.BACK
		var b=tangent.cross(prev).normalized()
		prev=b.cross(tangent).normalized()
		var row=[]
		for j in n+1:
			var a=TAU*j/n
			row.append(points[i]+(prev*cos(a)+b*sin(a))*r)
		rows.append(row)
	sheet(parent,key,rows)
	if not closed and parent==shell:
		# Close the cut ends of the light guides, sill trim and coach lines.
		var low=[]
		var high=[]
		for j in n+1:
			low.append(points.front())
			high.append(points.back())
		sheet(parent,key,[low,rows.front()])
		sheet(parent,key,[rows.back(),high])

func disk(parent,key,c,axis,r,depth,n=24,r2=-1.):
	var up=Vector3.UP if absf(axis.y)<.8 else Vector3.RIGHT
	var a=axis.cross(up).normalized()
	var b=axis.cross(a)
	var p=[]
	var q=[]
	var l=[]
	var h=[]
	for j in n+1:
		var vec=a*cos(TAU*j/n)+b*sin(TAU*j/n)
		l.append(c-axis*depth*.5)
		h.append(c+axis*depth*.5)
		p.append(l[-1]+vec*r)
		q.append(h[-1]+vec*(r if r2<0 else r2))
	sheet(parent,key,[p,q])
	sheet(parent,key,[q,h])
	sheet(parent,key,[l,p])

func oval(parent,key,center,u,v,thick,power=1.,n=64):
	var pts=[]
	for i in n+1:
		var c=cos(TAU*i/n)
		var s=sin(TAU*i/n)
		pts.append(center+u*signf(c)*pow(absf(c),power)+v*signf(s)*pow(absf(s),power))
	tube(parent,key,pts,thick,8)

func label3(parent,txt,at,scale_m,col="f3e7d2",dir=PI):
	var x=Label3D.new()
	parent.add_child(x)
	x.font_size=64
	x.outline_size=0
	x.text=txt
	x.pixel_size=scale_m/46.
	x.modulate=Color(col)
	x.position=at
	x.rotation.y=dir
	x.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return x

func child(parent,title,at):
	var n=Node3D.new()
	n.name=title
	parent.add_child(n)
	n.position=at
	return n

# Cubic interpolation of the main sections. Z, width, centre, shoulder, lower lip.
const SECTIONS=[
[-2.02,.752,.813,.809,.342],[-1.987,.799,.794,.796,.26],[-1.88,.837,.787,.798,.19],
[-1.68,.884,.803,.825,.146],[-1.39,.923,.817,.86,.12],[-1.22,.921,.818,.864,.12],
[-.97,.896,.824,.842,.12],[-.73,.876,.825,.813,.12],[-.40,.867,.828,.805,.12],
[.08,.87,.830,.808,.12],[.45,.885,.826,.813,.12],[.83,.897,.817,.823,.12],
[1.16,.909,.778,.83,.12],[1.35,.90,.765,.813,.12],[1.61,.874,.722,.766,.121],
[1.83,.824,.644,.685,.132],[1.946,.794,.584,.610,.141],[2.0,.746,.544,.568,.152]]
func sample_at(a,z,col):
	var j=1
	while j<a.size()-1 and a[j][0]<z:j+=1
	var f=clampf(inverse_lerp(a[j-1][0],a[j][0],z),0.,1.)
	# Hermite slopes use metres along the body rather than the station index.
	var l=maxi(0,j-2)
	var h=mini(a.size()-1,j+1)
	var q=a[j-1][col]
	var r=a[j][col]
	var span=a[j][0]-a[j-1][0]
	var m0=(r-a[l][col])*span/(a[j][0]-a[l][0])
	var m1=(a[h][col]-q)*span/(a[h][0]-a[j-1][0])
	return lerpf(q,r,f*f*(3.-2.*f))+f*(1.-f)*((1.-f)*m0-f*m1)
func coord(z,k):return sample_at(SECTIONS,z,k)
func side(z,y,s):
	var w=coord(z,1)
	var shoulder=coord(z,3)
	var t=clampf((shoulder-y)/.66,0.,1.)
	var warch=1.-smoothstep(.38,.57,absf(absf(z)-1.28))
	var x=w-.024*pow(maxf(0.,1.-t/.12),3.)-.048*sin(t*PI)*sin(t*PI)*(1.-warch)-.033*smoothstep(.71,1.,t)
	return Vector3(s*x,y,z)

func skinpoint(z,t,s):
	var edge=side(z,coord(z,3),s)
	var bulge=(.018+.024*exp(-pow((z-1.42)/.44,2.)))*smoothstep(-2.02,-1.7,z)*(1.-smoothstep(1.69,2.,z))
	var crown=lerpf(coord(z,2),edge.y+.018,smoothstep(.36,.98,t))
	var curve=bulge*exp(-pow((t-.805)/.16,2.))*(1.-smoothstep(.86,1.,t))
	return Vector3(edge.x*t,crown+curve-.018*pow(t,48.),z)

func arch(z):
	var d=absf(absf(z)-1.28)
	if d>=.407:return coord(z,4)
	return .35+.395*sqrt(maxf(0.,1.-pow(d/.407,2.)))

func exterior():
	var zs=[]
	for j in range(310):zs.append(lerpf(-2.02,2.,j/309.))
	for h in side_signs:
		for end in side_signs:
			for eps in [.4068,.4071]:zs.append(1.28*h+eps*end)
	zs.sort()
	for s in side_signs:
		var flank=[]
		var top=[]
		var lip=[]
		for z in zs:
			var row=[]
			var hi=coord(z,3)
			var lo=arch(z)
			for k in 17:row.append(side(z,lerpf(lo,hi,1.-pow(1.-k/16.,1.62)),s))
			flank.append(row)
			lip.append([row[0],row[0]-Vector3(s*.056,.011,0)])
			row=[]
			for k in 28:
				var u=1.-pow(1.-k/27.,1.54)
				var p=skinpoint(z,u,s)
				if u<.906:
					var footprint=smoothstep(-1.14,-.96,z)*(1.-smoothstep(.42,.56,z))
					p.y=lerpf(p.y,minf(p.y,.218+.646*pow(u/.906,15.)),footprint)
				row.append(p)
			top.append(row)
		# Changes of tessellation at a wheel opening must not kink the
		# reflection of the shoulder or the side of the door above it.
		var first=groups[str(shell.get_instance_id())+"Emerald"][2].size() if groups.has(str(shell.get_instance_id())+"Emerald") else 0
		sheet(shell,"Emerald",flank,s<0.)
		sheet(shell,"Emerald",top,s>0.)
		var normals=groups[str(shell.get_instance_id())+"Emerald"][3]
		for i in zs.size():
			var edge=first+i*17+16
			var start=first+17*zs.size()+i*28
			var shared=(normals[edge]+normals[start+27]).normalized()
			normals[edge]=shared
			normals[start+27]=shared
			for opening in [.873,1.687]:
				if absf(absf(zs[i])-opening)>.025:continue
				for k in 16:
					var p=flank[i][k]
					var a=side(p.z,p.y+.0005,s)-side(p.z,p.y-.0005,s)
					var b=side(p.z+.0005,p.y,s)-side(p.z-.0005,p.y,s)
					normals[first+i*17+k]=a.cross(b).normalized()*s
		sheet(shell,"graphite",lip,s>0.)
		for h in side_signs:
			var pts=[]
			var wall=[]
			for j in 71:
				var a=j*PI/70.
				var p=side(1.28*h+.407*cos(a),.35+.395*sin(a),s)
				if j==0:pts.append(p-Vector3.UP*.205)
				pts.append(p)
				if j==70:pts.append(p-Vector3.UP*.205)
			for p in pts:wall.append([p-Vector3(s*.036,0,0),p-Vector3(s*.338,0,0)])
			sheet(shell,"well",wall,s>0.)
			tube(shell,"Emerald",pts,.009)
		var sill=[]
		for j in 45:
			var z=lerpf(-.872,.872,j/44.)
			sill.append(side(z,.148+.005*cos(z*3.),s)+Vector3(s*.006,0,0))
		tube(shell,"brass",sill,.010)
		var seam=[]
		for p in [[.455,.812],[.481,.775],[.497,.708],[.496,.418],[.474,.292],[.433,.245],[.328,.232],[-.346,.238],[-.438,.254],[-.50,.286],[-.57,.352],[-.63,.449],[-.671,.57],[-.706,.719],[-.72,.8]]:
			seam.append(side(p[0],p[1],s)+Vector3(s*.002,0,0))
		tube(shell,"seam",seam,.0027)
		var hnd=side(-.53,.686,s)
		oval(shell,"seam",hnd+Vector3(s*.002,0,0),Vector3.BACK*.092,Vector3.UP*.017,.005,.54)
		rounded(shell,"black",hnd+Vector3(s*.005,0,0),Vector3(.009,.028,.17))
		rounded(shell,"satin",hnd+Vector3(s*.011,0,0),Vector3(.008,.010,.143))
		tube(shell,"edge",[hnd+Vector3(s*.013,.004,-.066),hnd+Vector3(s*.013,.004,.066)],.00085)
	box(shell,"well",Vector3(0,.15,0),Vector3(1.27,.079,3.28))
	box(shell,"well",Vector3(0,.179,0),Vector3(1.59,.091,1.80))
	glazing()
	ends()

const ROOF=[
[-1.79,.799,.71,.793],[-1.63,.843,.711,.825],[-1.4,.943,.69,.872],[-1.1,1.067,.653,.947],
[-.93,1.116,.632,1.012],[-.713,1.138,.619,1.055],[-.438,1.145,.618,1.066],
[-.15,1.125,.621,1.048],[.016,1.085,.64,1.012],[.173,1.005,.685,.941],[.395,.888,.742,.851],[.556,.822,.777,.816]]
func roof(z,s,t=1.):
	return Vector3(sample_at(ROOF,z,2)*s*t,lerpf(sample_at(ROOF,z,1),sample_at(ROOF,z,3),pow(absf(t),4.)),z)
func belt(z,s):
	return Vector3(s*(.765+.031*pow((z+.45),2.)),.821-.014*pow(z+.42,2),z)
func glazing():
	for s in side_signs:
		for group in [[-1.79,-.954,"tinted"],[-.954,-.02,"Emerald"],[-.02,.556,"tinted"]]:
			var rows=[]
			var rail=[]
			for i in 37:
				var z=lerpf(group[0],group[1],i/36.)
				var row=[]
				for j in 17:row.append(roof(z,s,j/16.))
				rail.append(row[-1])
				rows.append(row)
			sheet(shell,group[2],rows,s>0.)
			tube(shell,"black" if group[2]=="tinted" else "Emerald",rail,.017)
		for group in [[-1.79,-1.23,"Emerald"],[-1.23,-.815,"graphite"],[-.815,.483,"tinted"],[.483,.556,"Emerald"]]:
			var rows=[]
			var edge=[]
			for i in 40:
				var z=lerpf(group[0],group[1],i/39.)
				var start=belt(z,s)
				if z< -1.23:start=side(z,coord(z,3),s)
				var end=roof(z,s)
				if group[2]=="tinted":
					start.z-=.072*i/39.
				rows.append([start,end])
				edge.append(start)
			if group[2]=="tinted":
				var win=child(shell,"Window",Vector3.ZERO)
				glass_slides.append(win)
				sheet(win,group[2],rows,s<0.)
			else:sheet(shell,group[2],rows,s<0.)
			tube(shell,"black",edge,.008)
			tube(shell,"black",rows[-1],.015)
		tube(shell,"black",[belt(-.697,s),roof(-.73,s)],.016)
		tube(shell,"Emerald",[belt(.413,s),roof(.22,s),roof(-.02,s)],.021)
		var num=label3(shell,"07/20",Vector3(.735*s,.89,-.966),.028,"e9e2d2",s*PI/2.)
		num.rotation=Vector3(-.50,s*PI/2.,0.)
		numbers.append(num)
		tube(shell,"black",[Vector3(.784*s,.805,.391),Vector3(.968*s,.855,.336)],.022)
		var anchor=Vector3(s*.97,.871,.341)
		rounded(shell,"Emerald",anchor+Vector3.BACK*.016,Vector3(.19,.109,.133),Basis.IDENTITY,.80)
		oval(shell,"brass",anchor-Vector3.BACK*.057,Vector3(.084,0,0),Vector3.UP*.044,.006,.84)
		rounded(shell,"rim",anchor-Vector3.BACK*.058,Vector3(.164,.082,.008))
	for z in [-.957,-.019,.545,-1.779]:
		var points=[]
		for i in 51:points.append(roof(z,1.,i/25.-1.))
		tube(shell,"black",points,.012)

func ends():
	for sg in side_signs:
		var z=2. if sg>0 else -2.02
		var rows=[]
		var limit=coord(z,3)
		for i in 28:
			var v=i/27.
			var row=[]
			var y=lerpf(coord(z,4),limit,v)
			for j in 65:
				var u=j/32.-1.
				var p=side(z,y,u)
				p.y+=pow(v,5.)*(skinpoint(z,absf(u),1.).y-limit)
				p.z+=sg*(.022*(1.-u*u)*sin(v*PI))
				if sg<0:p.z-=.026*pow(absf(u),4.)*sin(v*PI)*(1.-pow(absf(u),15.))
				if sg>0:p.z+=.016*pow(absf(u),4.)*sin(v*PI)*(1.-pow(absf(u),15.))
				row.append(p)
			rows.append(row)
		sheet(shell,"Emerald",rows,sg<0.)
		var line=[]
		for j in 61:
			var x=.012*j
			line.append(Vector3(sg*x,.506+.029*pow(x/.72,2.)-.047*smoothstep(.673,.72,x),2.017))
		tube(shell,"black",line,.034,14)
		rounded(shell,"black",Vector3(.53*sg,.522,2.024),Vector3(.338,.073,.052),Basis(Vector3.BACK,.05*sg),.54)
		var drl=[]
		for j in range(24,61):
			var p=line[j]+Vector3(0,-.015,.035)
			p.y-=.014*smoothstep(56,60,j)
			p.z-=.007*smoothstep(56,60,j)
			drl.append(p)
		tube(shell,"graphite",drl.map(func(v):return v-Vector3.BACK*.012),.013,12)
		tube(shell,"light",drl,.0041,10)
		tube(shell,"blink",[Vector3(.663*sg,.528,2.055),Vector3(.704*sg,.51,2.055)],.006)
		tube(shell,"blink",[Vector3(.618*sg,.666,-2.064),Vector3(.669*sg,.653,-2.064)],.006)
		for j in 3:
			var p=Vector3(sg*(.465+.081*j),.531+.007*j,2.049)
			disk(shell,"graphite",p,Vector3.BACK,.023,.013,36,.021)
			oval(shell,"rim",p+Vector3.BACK*.006,Vector3.RIGHT*.018,Vector3.UP*.018,.00135,1.,32)
			disk(shell,"gauge",p+Vector3.BACK*.006,Vector3.BACK,.016,.004,34)
			oval(shell,"light",p+Vector3.BACK*.009,Vector3.RIGHT*.010,Vector3.UP*.010,.0016,1.,32)
			disk(shell,"light",p+Vector3.BACK*.009,Vector3.BACK,.0055,.004,24,.004)
		var ex=Vector3(.51*sg,.277,-2.015)
		rounded(shell,"graphite",ex,Vector3(.369,.131,.115))
		rounded(shell,"well",ex-Vector3.BACK*.059,Vector3(.303,.086,.013))
		oval(shell,"edge",ex-Vector3.BACK*.072,Vector3(.158,0,0),Vector3.UP*.049,.013,.62)
		oval(shell,"satin",ex-Vector3.BACK*.072,Vector3(.145,0,0),Vector3.UP*.036,.005,.66)
		var intk=Vector3(.604*sg,.28,2.012)
		box(shell,"well",intk,Vector3(.165,.142,.043))
		for j in 6:box(shell,"rubber",intk+Vector3(0,-.054+j*.021,.021),Vector3(.156,.009,.006))
		var crease=[]
		for i in 51:
			var h=lerpf(.52,1.92,i/50.)
			crease.append(skinpoint(h,.65,sg)+Vector3.UP*.001)
		tube(shell,"black",crease,.0025)
	rounded(shell,"well",Vector3(0,.271,2.017),Vector3(1.073,.164,.025))
	for j in 62:
		box(shell,"well",Vector3(-.486+.01595*j,.269,2.032),Vector3(.003,.128,.004))
	for j in 9:box(shell,"rubber",Vector3(0,.215+.014*j,2.034),Vector3(.985,.003,.004))
	var points=[]
	for j in 71:
		var t=j/35.-1.
		points.append(Vector3(t*.765,.154+.012*t*t,2.03-.033*pow(t,6.)))
	var blade=[]
	for i in 5:
		var row=[]
		for p in points:
			row.append(p-Vector3(0,.018,.114*(1.-i*.25)))
		blade.append(row)
	sheet(shell,"graphite",blade,true)
	tube(shell,"graphite",points,.024,12)
	tube(shell,"coin",points.map(func(p):return p+Vector3(0,.005,.023)),.005)
	box(shell,"graphite",Vector3(0,.234,-1.944),Vector3(1.30,.169,.145))
	for j in 5:box(shell,"well",Vector3((j-2)*.154,.181,-2.006),Vector3(.011,.074,.119))
	points=[]
	for j in 97:
		var u=j/48.-1.
		points.append(Vector3(.707*u,.702-.012*u*u-.073*pow(absf(u),14.),-2.044+.007*u*u))
	tube(shell,"black",points,.026,14)
	tube(shell,"gauge",points.map(func(p):return p+Vector3(0,-.005,-.022)),.013,10)
	tube(shell,"red",points.map(func(p):return p+Vector3(0,0,-.036)),.0052)
	tube(shell,"stop",points.map(func(p):return p+Vector3(0,-.011,-.035)),.0056)
	var lip=[]
	for j in 81:
		var u=j/40.-1.
		lip.append(Vector3(u*.76,.811-.012*u*u,-2.028+.021*u*u))
	tube(shell,"Emerald",lip,.012)
	label3(shell,"T   R   A   C   C   I   A",Vector3(0,.617,-2.052),.033)
	var plate=Vector3(0,.462,-2.049)
	box(shell,"seam",plate,Vector3(.432,.151,.02))
	oval(shell,"satin",plate-Vector3.BACK*.012,Vector3(.211,0,0),Vector3.UP*.071,.003,.26)
	plates.append(label3(shell,"NOVA",plate-Vector3.BACK*.014,.075))
	for s in side_signs:
		for j in side_signs:disk(shell,"satin",plate+Vector3(s*.191,j*.053,-.013),Vector3.FORWARD,.005,.007,8)
# A turned profile in wheel coordinates. Axial offset first, radius second.
func turn(parent,key,s,profile,n=96):
	var rows=[]
	for ring in profile:
		var row=[]
		for j in n+1:
			var a=j*TAU/n
			row.append(Vector3(s*ring[0],cos(a)*ring[1],sin(a)*ring[1]))
		rows.append(row)
	sheet(parent,key,rows,s<0.)

func turbine(wh,s):
	var axis=Vector3(s,0,0)
	turn(wh,"sidewall",s,[[-.098,.258],[-.113,.272],[-.119,.292],[-.121,.308],[-.118,.324],[-.114,.334],[-.107,.344],[-.097,.351],[-.083,.355],[-.041,.356],[.041,.356],[.083,.355],[.097,.351],[.107,.344],[.114,.334],[.118,.324],[.121,.308],[.119,.292],[.113,.272],[.098,.258]])
	# Hollow barrel, separate brake channel and rolled rim.
	turn(wh,"well",s,[[-.112,.248],[-.112,.261],[.107,.265],[.111,.253],[.086,.244],[-.112,.248]],64)
	turn(wh,"alloy",s,[[.089,.255],[.104,.271],[.114,.271],[.117,.269],[.118,.265],[.117,.261],[.114,.259],[.113,.255],[.108,.249],[.095,.247],[.089,.255]])
	turn(wh,"edge",s,[[.116,.267],[.119,.267],[.119,.264],[.116,.263]])
	turn(wh,"satin",s,[[.077,.163],[.079,.176],[.078,.196],[.076,.204],[.064,.203],[.064,.167],[.077,.163]],72)
	turn(wh,"graphite",s,[[.064,.055],[.064,.191],[.074,.167],[.088,.056]],64)
	# Conical dish. The polished lip rolls into a band of swept, tapered fins.
	turn(wh,"alloy",s,[[.083,.161],[.099,.171],[.104,.171],[.106,.168],[.107,.153],[.105,.130],[.103,.095],[.107,.067],[.118,.052],[.130,.044],[.128,.039]])
	turn(wh,"graphite",s,[[.126,.05],[.131,.048],[.134,.043],[.129,.035]],64)
	for j in 40:
		var theta=TAU*j/40.
		var rows=[]
		for span in [[.164,.106,.0074,.0],[.174,.104,.0072,.004],[.241,.110,.0089,.031],[.254,.111,.011,.036]]:
			var row=[]
			var b=Basis(Vector3.RIGHT,theta+span[3]*s)
			var w=span[2]
			for q in [[-.021,-w-.003],[-.003,-w],[0.,-w+.0019],[.0004,w-.0022],[-.002,w],[-.017,w+.005]]:
				row.append(b*Vector3((span[1]+q[0])*s,span[0],q[1]))
			rows.append(row)
		sheet(wh,"alloy",rows,s>0.)
	# Centre lock, safety collar, recessed drive face and machined witness marks.
	turn(wh,"brass",s,[[.121,.044],[.131,.047],[.137,.044],[.138,.039],[.137,.036],[.134,.035]],72)
	turn(wh,"coin",s,[[.137,.042],[.139,.042],[.139,.040],[.137,.039]],72)
	disk(wh,"black",axis*.132,axis,.036,.008,48)
	disk(wh,"brass",axis*.14,axis,.030,.015,12,.028)
	disk(wh,"coin",axis*.148,axis,.028,.004,12,.025)
	disk(wh,"knurl",axis*.150,axis,.021,.002,24)
	turn(wh,"brass",s,[[.15,.016],[.153,.016],[.153,.013],[.15,.013]],36)
	for j in 6:
		var b=Basis(Vector3.RIGHT,TAU*j/6.)
		box(wh,"coin",axis*.138+b.y*.033,Vector3(.003,.004,.002),b)
	disk(wh,"black",axis*.114+Vector3.UP*.254,axis,.005,.021,10)
	disk(wh,"satin",axis*.125+Vector3.UP*.254,axis,.0045,.006,10)

func wheels():
	for key in ["alloy","sidewall"]:
		var m=ShaderMaterial.new()
		m.shader=preload("res://traccia/wheel.gdshader")
		m.resource_name=key
		m.set_shader_parameter("tyre",key=="sidewall")
		mats[key]=m
	for i in 4:
		var s=1. if i%2==0 else -1.
		var at=Vector3(s*.792,.356,1.28 if i<2 else -1.28)
		var knuckle=child(self,"wheel_"+["fl","fr","rl","rr"][i],at)
		var wh=child(knuckle,"wheel_spin_"+["fl","fr","rl","rr"][i],Vector3.ZERO)
		skates.append(knuckle)
		spinners.append(wh)
		# Rear wheel surfaces instance their corresponding front meshes after batching.
		if i<2:turbine(wh,s)
		var offset=.155 if i<2 else -.155
		rounded(knuckle,"brass",Vector3(s*.082,.01,offset),Vector3(.036,.145,.061),Basis.IDENTITY,.53)
		box(knuckle,"graphite",Vector3(-s*.151,.013,0),Vector3(.063,.18,.11))
		var rod=child(self,"ToeLink_"+str(i),at)
		disk(rod,"satin",Vector3(0,0,.0),Vector3.RIGHT,.012,.444,10)
		rod.position+=Vector3(-s*.226,0,.094)
		rings.append(rod)


const EYE=Vector3(.040,1.016,-.728)
const FACE=Vector3.FORWARD
var controls={}
var pedal=[]
var switches=[]
var dials=[]
var radio_text
var interior_path=[]
var ignition
var running
var dynamic_lights=[]
const TRIM=preload("res://traccia/trim.gdshader")

func fabric(name4,tint,rough,kind,metal=0.):
	var m=ShaderMaterial.new()
	m.resource_name=name4
	m.shader=TRIM
	m.set_shader_parameter("dye",Color(tint))
	m.set_shader_parameter("grain",float(rough))
	m.set_shader_parameter("shine",float(metal))
	m.set_shader_parameter("style",kind)
	mats[name4]=m

func interior():
	fabric("saddle","72391f",.43,0)
	fabric("punch","794124",.51,2)
	fabric("suede","181412",.86,3)
	fabric("hide","162320",.45,0)
	fabric("split","211b18",.398,0)
	fabric("forest","142c22",.385,1,.16)
	fabric("hairline","332b26",.40,5,.62)
	fabric("nickel","b9a58f",.316,5,.75)
	fabric("dial_face","101112",.54,6,.12)
	fabric("burnish","c27b45",.244,8,.79)
	fabric("weave","302620",.68,4)
	mat("bronze_tick","c59266",.42,.34,.06)
	mat("thread","bc814e",.12,.52)
	mat("shadow","090707",0.,.86)
	mat("ivory","ffdfaa",0.,.53,.39)
	mat("lcd","ffb756",.015,.38,1.05)
	mat("warm","ffbf81",.14,.28,.2)
	dash()
	instruments()
	rim_detail()
	tunnel()
	coachwork()
	for v in [[Vector3(.29,1.016,-.29),"ffd2aa",.126],[Vector3(-.34,.9,-.275),"ffdfbe",.111],[Vector3(-.103,.648,-.34),"ffc997",.023]]:
		var light=OmniLight3D.new()
		light.position=v[0]
		light.light_color=Color(v[1])
		light.light_energy=v[2]
		light.omni_range=.848
		light.omni_attenuation=1.36
		cabin.add_child(light)
		dynamic_lights.append(light)
func seam(parent,path,r=.00065,step=.005,key="thread"):
	var dist=0.
	var last=path.front()
	for i in range(1,path.size()):
		var end=path[i]
		var length4=end.distance_to(last)
		var heading=last.direction_to(end)
		while dist<length4:
			var start=last+dist*heading
			tube(parent,key,[start,start+heading*step*.63],r,4)
			dist+=step
		dist-=length4
		last=end
func arc(parent,key,ctr,r,thick,a=-PI,b=PI,n=64):
	var line=[]
	for i in n+1:
		var t=lerpf(a,b,float(i)/n)
		line.append(ctr+Vector3(-sin(t),cos(t),0)*r)
	tube(parent,key,line,thick,8)
func cap(parent,key,at,w,h,d,power=.36):
	rounded(parent,key,at,Vector3(w,h,d),Basis.IDENTITY,power)
func ink(parent,txt,p,h,col="ffdda9"):
	var lab=label3(parent,txt,p,h,col)
	lab.shaded=false
	lab.double_sided=false
	return lab
func bolt(parent,pos,r=.0026):
	disk(parent,"satin",pos,FACE,r,.0018,12)
	box(parent,"well",pos+FACE*.001,Vector3(r*1.32,r*.15,.0005),Basis(Vector3.BACK,.46))
func hook(parent,key,p):
	var h=child(parent,key,p)
	controls[key]=h
	return h
func dash():
	# The gauge, wheel shaft, driver and crown share one transverse datum.
	# Sample the centre separately so both halves have identical tangents.
	var rows=[]
	var joint=[]
	var hem=[]
	var below=[]
	var base=[]
	var xs=[]
	for i in 57:xs.append(lerpf(-.742,AXIS_X-.233,i/57.))
	for i in 113:xs.append(AXIS_X+.233*(i-56)/56.)
	for i in range(1,19):xs.append(lerpf(AXIS_X+.233,.742,i/18.))
	for x in xs:
		var t=absf(x-AXIS_X)/.228
		var brow=pow(maxf(0.,1.-t*t),3.35)
		var e=smoothstep(.530,.804,absf(x))
		var h=.847+.087*brow-.057*e
		var z=.191-.056*e-.039*brow
		rows.append([Vector3(x,.634,z+.15),Vector3(x,.633,z+.01),Vector3(x,.646,z-.002),Vector3(x,.662,z-.005),Vector3(x,h-.026,z-.006),Vector3(x,h-.013,z-.014),Vector3(x,h-.01,z-.022),Vector3(x,h-.006,z-.026),Vector3(x,h+.002,z-.029),Vector3(x,h+.010,z-.029),Vector3(x,h+.019,z-.026),Vector3(x,h+.027,z-.019),Vector3(x,h+.033,z-.008),Vector3(x,h+.037,z+.013),Vector3(x,h+.038,z+.046),Vector3(x,h+.031,z+.094),Vector3(x,.88+.031*brow-e*.046,.34),Vector3(x,.842-e*.039,.45),Vector3(x,.791-e*.013,.53)])
		base.append([Vector3(x,.50,.34),Vector3(x,.55,z+.036),Vector3(x,.629,z+.011),Vector3(x,.644,z+.018)])
		joint.append(Vector3(x,h+.001,z-.0295))
		hem.append(Vector3(x,.652,z-.006))
		below.append(Vector3(x,.646,z-.004))
	var wood=[]
	for row in rows:wood.append(row.slice(2,6))
	sheet(cabin,"hide",rows)
	sheet(cabin,"forest",wood.map(func(r):return r.map(func(p):return p+FACE*.0015)))
	sheet(cabin,"suede",base)
	tube(cabin,"split",joint,.0018)
	for y in [.005,.009]:
		seam(cabin,joint.map(func(p):return p+Vector3(0,y,-.0006)),.00059,.0046)
	seam(cabin,hem.map(func(p):return p+FACE*.0015))
	tube(cabin,"burnish",below,.0013)
	for x in [.603,-.652,.034,-.107]:
		var edge=absf(x)>.5
		var y=.743 if edge else .782
		var vent=child(cabin,"Turbine",Vector3(x,y,.147 if edge else .163))
		vent.rotation.y=(.39 if x>0 else -.42) if edge else 0.
		vent.rotation.x=.16
		disk(vent,"split",Vector3.BACK*.012,FACE,.05,.036,48)
		arc(vent,"shadow",FACE*.006,.044,.005)
		arc(vent,"nickel",FACE*.008,.042,.0038)
		arc(vent,"coin",FACE*.009,.038,.0009)
		disk(vent,"shadow",FACE*.006,FACE,.038,.002,48)
		for j in 16:
			var b=Basis(Vector3.BACK,j*TAU/16.)
			sheet(vent,"hairline",[[b*Vector3(.0004,.007,-.009),b*Vector3(.005,.007,-.0075)],[b*Vector3(-.001,.038,-.012),b*Vector3(.005,.038,-.0075)]])
			tube(vent,"nickel",[b*Vector3(.0004,.007,-.009),b*Vector3(-.001,.038,-.012)],.00052,5)
		disk(vent,"nickel",FACE*.013,FACE,.009,.012,28,.007)
		arc(vent,"coin",FACE*.019,.006,.0006)
	# Serialized inset, raised bevel and four captive screws.
	mat("plaque","d1b294",.51,.30,.32)
	var tag_frame=child(cabin,"Owner",Vector3(-.531,.761,.161))
	cap(tag_frame,"split",Vector3.ZERO,.128,.04,.013)
	cap(tag_frame,"plaque",FACE*.006,.121,.033,.005)
	tag=ink(tag_frame,"",FACE*.009,.009,"20140e")
	for u in side_signs:
		for v in side_signs:bolt(tag_frame,Vector3(.055*u,.011*v,-.009),.0019)
	cap(cabin,"split",Vector3(-.034,.694,.169),.246,.041,.039)
	cap(cabin,"gauge",Vector3(-.034,.694,.148),.232,.031,.009)
	radio_text=ink(cabin,"BLUE  MILE",Vector3(-.034,.694,.142),.011,"ffb65c")
	for s in side_signs:
		var b=hook(cabin,"station" if s<0. else "volume",Vector3(-.034+s*.098,.694,.139))
		disk(b,"nickel",Vector3.ZERO,FACE,.011,.016,32,.009)
		arc(b,"burnish",FACE*.008,.009,.0008)
		box(b,"ivory",Vector3(0,.006,-.0082),Vector3(.001,.003,.001))

func instruments():
	var g=child(cabin,"Veglia",Vector3(AXIS_X,.824,.143))
	g.rotation.x=.175
	disk(g,"split",Vector3.BACK*.034,FACE,.111,.103,72,.107)
	arc(g,"split",FACE*.016,.103,.009)
	arc(g,"burnish",FACE*.021,.093,.0016)
	disk(g,"dial_face",FACE*.02,FACE,.09,.009,104)
	arc(g,"hairline",FACE*.023,.086,.0026)
	arc(g,"bronze_tick",FACE*.025,.0805,.00055,-2.16,1.30,88)
	arc(g,"red",FACE*.025,.0805,.00076,1.30,2.16,22)
	arc(g,"nickel",FACE*.024,.084,.0019)
	arc(g,"red",FACE*.025,.072,.00065,1.30,2.13,30)
	for j in 91:
		var b=Basis(Vector3.BACK,-2.16+j*4.32/90.)
		var main=j%10==0
		box(g,"ivory" if j<73 else "red",b*Vector3(0,.0763,-.026),Vector3(.0016 if main else .0008,.008 if main else .003,.0009),b)
		if main:ink(g,str(j/10),b*Vector3(0,.062,-.027),.0105)
	ink(g,"× 1000  /  min",Vector3(0,.026,-.027),.0056)
	cap(g,"well",Vector3(-.030,-.019,-.027),.054,.021,.005)
	dash_speed=ink(g,"0",Vector3(-.023,-.017,-.030),.0118,"ffb550")
	dash_gear=ink(g,"D",Vector3(-.046,-.018,-.030),.0085,"ffb550")
	ink(g,"km/h",Vector3(-.023,-.026,-.030),.0035,"df9751")
	needle=child(g,"Rev counter",FACE*.032)
	box(needle,"hairline",Vector3(0,-.013,0),Vector3(.0045,.012,.002))
	sheet(needle,"amber",[[Vector3(-.0016,0,-.001),Vector3(.0016,0,-.001)],[Vector3(-.00051,.076,-.001),Vector3(.00051,.076,-.001)]],true)
	disk(g,"nickel",FACE*.034,FACE,.01,.006,32,.008)
	disk(g,"split",FACE*.038,FACE,.0078,.004)
	needle.rotation.z=-2.16
func rim_detail():
	var column=child(cabin,"Column",Vector3(AXIS_X,.8,-.028))
	column.rotation.x=.16
	var shaft=Vector3(0,-.093,.165)
	disk(column,"split",shaft*.5,shaft.normalized(),.031,.20,48,.046)
	cap(column,"split",shaft,.15,.062,.105)
	steering=child(column,"Volante",Vector3.ZERO)
	# Revolved thickened handgrips with separate welt, stitches, copper centre mark.
	var ring=[]
	var welt=[]
	for i in 145:
		var a=TAU*i/144.
		var v=Vector3(sin(a),cos(a),0)
		var r=.015+.003*pow(absf(sin(a)),9.)
		var row=[]
		for j in 21:
			var b=TAU*j/20.
			row.append(v*(.151+r*cos(b))+FACE*.019*sin(b))
		ring.append(row)
		welt.append(v*(.151-r*.9)+FACE*.0088)
	sheet(steering,"split",ring)
	seam(steering,welt,.00065,.0045)
	for a in [0.,-.84,.84,PI]:
		var b=Basis(Vector3.BACK,a)
		var mid=b*Vector3.UP*.151
		if a==0:
			disk(steering,"burnish",mid,b*Vector3.RIGHT,.019,.008,36)
			for s in side_signs:oval(steering,"well",mid+b*Vector3.RIGHT*s*.005,b*Vector3.UP*.015,b*FACE*.019,.00065)
		else:oval(steering,"well",mid,b*Vector3.UP*.015,b*FACE*.019,.00085)
	for side4 in [1.,-1.,0.]:
		var down=side4==0.
		var axes=Basis(Vector3.BACK,PI if down else -side4*PI/2.)
		var rows=[]
		for row in [[.021,.038,.009],[.056,.023,-.001],[.106,.018,-.003],[.130,.016,-.001],[.14,.011,.002]]:
			var pts=[]
			for j in 25:
				var a=TAU*j/24.
				pts.append(axes*Vector3(row[1]*power1(cos(a),.48),row[0],.004*power1(sin(a),.48)+row[2]))
			rows.append(pts)
		sheet(steering,"nickel",rows)
		var holes=[[0,.065],[0,.082],[0,.099],[0,.116]] if down else [[.009,.061],[-.008,.061],[-.008,.077]]
		for q in holes:
			var loc=axes*Vector3(q[0],q[1],-.0063)
			arc(steering,"edge",loc,.0051,.00065,-PI,PI,20)
			disk(steering,"shadow",loc,FACE,.0049,.001,18)
		if down:continue
		var p=Vector3(.106*side4,0,-.007)
		cap(steering,"split",p,.048,.025,.009,.72)
		var pivot=hook(steering,"rack" if side4<0 else "traction",p+FACE*.008)
		if side4<0:knob=pivot
		disk(pivot,"nickel",Vector3.ZERO,FACE,.0077,.008,24,.0064)
		arc(pivot,"burnish",FACE*.004,.0064,.001)
		box(pivot,"well",Vector3(0,.004,-.0046),Vector3(.001,.0035,.0008))
		for s in side_signs:
			disk(steering,"gauge",p+Vector3(s*.015,0,-.005),FACE,.006,.003)
			ink(steering,"+" if s<0 else "−",p+Vector3(s*.015,0,-.007),.0055)
		ink(steering,"4WS" if side4<0 else "TC",p+Vector3(0,.015,-.001),.0042,"211711")
		var blade4=child(steering,"Downshift" if side4>0 else "Upshift",Vector3(.109*side4,0,.038))
		paddles.append(blade4)
		var metal=[]
		for j in 19:
			var a=j/18.*2.-1.
			var x=side4*(.011-.009*a*a)
			var line=[]
			for i in 17:
				var b=TAU*i/16.
				line.append(Vector3(x+.008*power1(cos(b),.58)*(.97-.4*pow(a,6.)),a*.067,.003*power1(sin(b),.56)))
			metal.append(line)
		sheet(blade4,"nickel",metal)
		for s in side_signs:cap(blade4,"nickel",Vector3(side4*.002,.067*s,0),.009,.009,.006,.92)
		ink(blade4,"+" if side4<0 else "−",Vector3(.005*side4,.052,-.0036),.007,"312018")
	disk(steering,"split",Vector3.ZERO,FACE,.046,.026,64,.043)
	arc(steering,"nickel",FACE*.013,.041,.0024)
	arc(steering,"burnish",FACE*.017,.038,.001)
	cap(steering,"hide",FACE*.015,.073,.073,.023,.96)
	for s in side_signs:
		var stick=Vector3(.153*s,.009,.095)
		tube(column,"split",[Vector3(0,0,.10),stick],.006)
		cap(column,"split",stick,.049,.015,.017)
		for j in 3:disk(column,"satin",stick+Vector3(s*(.012+j*.003),0,0),Vector3.RIGHT,.008,.001,16)

func tunnel():
	var base=child(cabin,"Ponte",Vector3(-.034,.593,-.038))
	base.rotation.x=-.267
	cap(base,"suede",Vector3(0,-.115,-.029),.247,.219,.51)
	rounded(base,"hairline",Vector3.ZERO,Vector3(.202,.021,.374),Basis.IDENTITY,.18)
	var piping=[]
	for j in 97:
		var t=TAU*j/96.
		piping.append(Vector3(power1(cos(t),.223)*.099,.010,power1(sin(t),.223)*.18))
	tube(base,"burnish",piping,.0038)
	tube(base,"nickel",piping.map(func(p):return p*Vector3(.945,.9,.962)),.0009)
	for i in 3:
		var x=(1-i)*.062
		var dial=hook(base,["fan_dial","temperature_dial","distribution_dial"][i],Vector3(x,.022,.132))
		dials.append(dial)
		disk(dial,"split",Vector3.DOWN*.009,Vector3.UP,.026,.008,42)
		disk(dial,"nickel",Vector3.ZERO,Vector3.UP,.022,.018,48)
		for sign in side_signs:
			oval(dial,"burnish",Vector3.UP*.0076*sign,Vector3.RIGHT*.022,Vector3.BACK*.022,.00068,1.,42)
		for j in 42:
			var rot=Basis(Vector3.UP,TAU*j/42.)
			box(dial,"hairline",rot*Vector3(0,0,.022),Vector3(.0015,.014,.001),rot*Basis(Vector3.BACK,.22))
		disk(dial,"split",Vector3.UP*.009,Vector3.UP,.018,.002,42)
		oval(dial,"nickel",Vector3.UP*.0101,Vector3.RIGHT*.016,Vector3.BACK*.016,.00046,1.,42)
		box(dial,"ivory",Vector3(0,.011,.015),Vector3(.002,.001,.004))
		var lab=ink(base,["BB","TC","4WS"][i],Vector3(x,.034,.132),.0085)
		lab.rotation=Vector3(-PI*.5,PI,0)
		for j in 7:
			var b=Basis(Vector3.UP,lerpf(-1.72,1.72,j/6.))
			box(base,"ivory",Vector3(x,.011,.132)+b*Vector3(0,0,.029),Vector3(.001,.001,.004),b)
	for i in 5:
		var x=(2-i)*.033
		var p=Vector3(x,.016,.063)
		cap(base,"split",p,.023,.013,.031)
		var sw=hook(base,["abs_switch","map_switch","hazard","pit_switch","lamp"][i],p)
		switches.append(sw)
		cap(sw,"nickel",Vector3(0,.009,0),.019 if i==2 else .013,.013,.024)
		var lab=ink(sw,["ABS","M","△","P","L"][i],Vector3(0,.0165,0),.0052 if i==0 else .0062,"e23413" if i==2 else "251914")
		lab.rotation=Vector3(-PI*.5,PI,0)
	ignition=hook(base,"ignition",Vector3(0,.016,-.004))
	disk(ignition,"split",Vector3.ZERO,Vector3.UP,.032,.011,44)
	disk(ignition,"burnish",Vector3.UP*.006,Vector3.UP,.029,.008,44,.026)
	disk(ignition,"hairline",Vector3.UP*.01,Vector3.UP,.024,.002,44)
	oval(ignition,"coin",Vector3.UP*.011,Vector3.RIGHT*.0238,Vector3.BACK*.0238,.00072)
	oval(ignition,"burnish",Vector3.UP*.011,Vector3.RIGHT*.0205,Vector3.BACK*.0205,.00045)
	running=ink(ignition,"START",Vector3.UP*.012,.008)
	running.rotation=Vector3(-PI*.5,PI,0)
	cap(base,"nickel",Vector3(0,.013,-.102),.049,.011,.093)
	cap(base,"split",Vector3(0,.017,-.102),.041,.012,.084)
	selector=hook(base,"range",Vector3(0,.025,-.102))
	cap(selector,"hairline",Vector3.ZERO,.033,.019,.066)
	cap(selector,"nickel",Vector3(0,.007,-.016),.033,.013,.032)
	for i in 2:
		var lab=ink(selector,["D","R"][i],Vector3(0,.011+i*.004,.016-i*.032),.009,"fff0df" if not i else "281912")
		lab.rotation=Vector3(-PI*.5,PI,0)
	selector.rotation.x=.12
	cap(cabin,"suede",Vector3(-.034,.465,-.468),.178,.214,.388)
	for s in side_signs:seam(cabin,[Vector3(-.034+s*.078,.557,-.603),Vector3(-.034+s*.078,.557,-.315)])

func coachwork():
	# Side panels, map pockets, perforated drivers and alloy window switches.
	for s in side_signs:
		var door=child(cabin,"Porta",Vector3(.746*s,.529,-.165))
		cap(door,"suede",Vector3.ZERO,.088,.556,1.115)
		cap(door,"split",Vector3(-.004*s,.245,0),.10,.078,1.105)
		var upper=[]
		var crease=[]
		var pull=[]
		for j in 71:
			var z=lerpf(-.515,.531,j/70.)
			upper.append(Vector3(-.052*s,.242+.008*z,z))
			crease.append(Vector3(-.045*s,.176-.106*pow(z-.29,2.),z))
			pull.append(Vector3(-.075*s,-.013-.082*pow(z-.17,2.),z*.66))
		tube(door,"burnish",crease,.005)
		tube(door,"split",upper,.004)
		seam(door,upper.map(func(p):return p+Vector3(-.0038*s,-.003,0)))
		tube(door,"saddle",pull,.048,16)
		cap(door,"saddle",pull[-1],.097,.094,.097,.94)
		cap(door,"split",Vector3(-.058*s,-.091,-.051),.105,.116,.385)
		cap(door,"saddle",Vector3(-.05*s,-.038,.248),.105,.088,.25)
		tube(door,"split",[Vector3(-.046*s,.046,.342),Vector3(-.065*s,.029,.25),Vector3(-.094*s,.027,.194)],.005)
		cap(door,"saddle",Vector3(-.049*s,-.013,.105),.098,.097,.464)
		seam(door,pull.map(func(p):return p+Vector3(-.034*s,.035,0)))
		seam(door,pull.map(func(p):return p+Vector3(-.031*s,.037,0)))
		cap(door,"saddle",Vector3(-.051*s,-.063,-.14),.099,.129,.45)
		cap(door,"shadow",Vector3(-.054*s,.11,.244),.021,.067,.178)
		oval(door,"nickel",Vector3(-.068*s,.109,.244),Vector3(0,.026,.015),Vector3.BACK*.071,.006,.42)
		tube(door,"nickel",[Vector3(-.071*s,.092,.189),Vector3(-.08*s,.10,.245),Vector3(-.07*s,.132,.284)],.008)
		cap(door,"split",Vector3(-.081*s,.036,.116),.073,.022,.156)
		for j in 2:
			var sw=hook(door,"glass"+str(int(s))+str(j),Vector3(-(.078+.025*j)*s,.046,.126))
			cap(sw,"nickel",Vector3.ZERO,.02,.012,.05)
			cap(sw,"graphite",Vector3.UP*.004,.02,.009,.038)
			box(sw,"ivory",Vector3(0,.009,.012),Vector3(.009,.001,.001))
		cap(door,"split",Vector3(-.083*s,-.145,.233),.081,.181,.253,.59)
		cap(door,"weave",Vector3(-.121*s,-.148,.233),.021,.151,.222,.59)
		oval(door,"hairline",Vector3(-.134*s,-.148,.233),Vector3.UP*.076,Vector3.BACK*.111,.003,.55)
		# Side bolsters and upholstery seams follow the cushion profile.
		var seat4=child(cabin,"Sedia",Vector3(.348*s-.018,.374,-.408))
		cap(seat4,"split",Vector3(0,-.041,0),.471,.124,.5)
		var pad=child(seat4,"Base",Vector3(0,.059,0))
		pad.rotation.x=-.114
		cap(pad,"punch",Vector3.ZERO,.381,.118,.518)
		for x in side_signs:
			cap(pad,"saddle",Vector3(x*.204,.025,0),.106,.151,.543,.61)
			seam(pad,[Vector3(x*.151,.055,-.205),Vector3(x*.151,.055,.209)],.00085)
			var rows=[]
			for i in 41:
				var z=lerpf(-.242,.242,i/40.)
				rows.append(Vector3(x*.206,.026+.076*pow(1.-pow(absf(z)/.271,3.28),.305),z))
			seam(pad,rows,.00091)
			seam(pad,rows.map(func(p):return p+Vector3(x*.005,0,0)),.00088)
		var back=child(seat4,"Backrest",Vector3(0,.325,-.282))
		back.rotation.x=-.183
		cap(back,"split",Vector3(0,0,-.021),.436,.567,.097)
		cap(back,"punch",Vector3(0,0,.01),.337,.498,.079)
		for j in 5:
			tube(back,"saddle",[Vector3(-.139,j*.082-.197,.049),Vector3(.139,j*.082-.197,.049)],.0015)
		for x in side_signs:
			cap(back,"saddle",Vector3(.184*x,.001,.039),.125,.525,.161,.7)
			seam(back,[Vector3(.173*x,-.155,.115),Vector3(.173*x,.155,.115)],.001)
			disk(back,"nickel",Vector3(.055*x,.297,0),Vector3.UP,.006,.074)
		cap(back,"saddle",Vector3(0,.357,.014),.249,.14,.109,.65)
		oval(back,"thread",Vector3(0,.357,.048),Vector3.RIGHT*.101,Vector3.UP*.05,.001,.66)
		cap(cabin,"suede",Vector3(.657*s,.309,.116),.106,.247,.775)
		cap(cabin,"suede",Vector3(.594*s,.377,.433),.184,.294,.19)
		if s>0:cap(cabin,"suede",Vector3(0,.343,.337),.207,.235,.375)
		cap(cabin,"split",Vector3(.67*s,.57,.466),.146,.42,.226)
		cap(cabin,"suede",Vector3(.334*s,.245,.224),.511,.026,.533)
		oval(cabin,"knurl",Vector3(.334*s,.259,.221),Vector3.RIGHT*.233,Vector3.BACK*.237,.003,.31)
		var rail=[]
		for j in 30:
			var v=roof(-.795+1.178*j/29.,s)
			v.x-=s*.021
			v.y-=.016
			rail.append(v)
		tube(cabin,"suede",rail,.025,12)
		var pillar=[]
		var stitching=[]
		for j in 35:
			var u=j/34.
			var p=Vector3(s*(.718-.125*u),.79+.347*u-.116*u*u,.344-.441*u)
			pillar.append(p)
			stitching.append(p+Vector3(-.0324*s,-.012,-.007))
		tube(cabin,"suede",pillar,.034,18)
		seam(cabin,stitching,.00064,.0052)
		cap(cabin,"suede",Vector3(.635*s,.828,-.762),.095,.394,.156)
		tube(cabin,"split",[Vector3(.614*s,.931,-.709),Vector3(.601*s,.452,-.604),Vector3(.581*s,.306,-.385)],.016)
	cap(cabin,"suede",Vector3(0,.425,.524),1.517,.433,.114)
	cap(cabin,"split",Vector3(0,.466,-.937),1.49,.663,.204)
	# Follow the glass seal and the side rails, including the corners above the A pillars.
	var liner=[]
	for i in 32:
		var row=[]
		var z=lerpf(-.944,-.026,i/31.)
		for j in 39:
			var t=j/19.-1.
			row.append(roof(z,signf(t),absf(t))-Vector3.UP*.012)
		liner.append(row)
	sheet(cabin,"suede",liner)
	tube(cabin,"split",liner.back(),.0075,10)
	for s in side_signs:
		cap(cabin,"split",Vector3(s*.298,1.098,-.305),.369,.017,.128)
		seam(cabin,[Vector3(s*.126,1.089,-.322),Vector3(s*.45,1.089,-.322)])
	# The left pad bolts to the floor. Only the brake and accelerator pivot.
	for i in 3:
		var p=child(cabin,"Footrest" if i==0 else "Pedale",Vector3([.49,.305,.181][i],.353,.253))
		p.rotation.x=[.38,.26,.23][i]
		pedal.append(p)
		var w=[.091,.10,.049][i]
		var h=[.172,.075,.172][i]
		cap(p,"split",Vector3.ZERO,w+.006,h+.008,.026)
		cap(p,"nickel",FACE*.013,w,h,.008)
		if i>0:tube(p,"split",[Vector3.ZERO,Vector3(0,.117,.037),Vector3(0,.201,.172)],.011)
		if i==0:
			cap(p,"suede",Vector3(0,-.009,.034),.109,.203,.07)
			for j in 5:cap(p,"shadow",Vector3((j-2)*.014,0,-.018),.007,.142,.004)
		else:
			for j in (5 if i==1 else 2):
				for k in (3 if i==1 else 8):
					disk(p,"split",Vector3((j-(2 if i==1 else .5))*.017,(k-(1 if i==1 else 3.5))*.018,-.018),FACE,.0048,.0022,12)
	# Glove compartment and a recessed pull below the passenger ledge.
	cap(cabin,"suede",Vector3(0,.401,.396),1.297,.333,.062)
	var glove=child(cabin,"Glovebox",Vector3(-.361,.586,.225))
	glove.rotation.x=.43
	oval(glove,"shadow",Vector3.ZERO,Vector3.RIGHT*.203,Vector3.UP*.046,.002,.25)
	cap(glove,"split",FACE*.002,.092,.017,.007)
	cap(glove,"nickel",FACE*.006,.067,.004,.006)
	var view=Vector3(-.025,1.038,-.086)
	cap(cabin,"split",view,.164,.051,.035,.56)
	cap(cabin,"black",view+FACE*.016,.15,.042,.012,.53)
	oval(cabin,"satin",view+FACE*.019,Vector3.RIGHT*.076,Vector3.UP*.021,.0016,.49)
	tube(cabin,"graphite",[view,Vector3(-.025,1.091,-.119)],.007)
	cap(cabin,"split",Vector3(-.025,1.089,-.119),.19,.031,.101)
	for s in side_signs:
		cap(cabin,"warm",Vector3(-.025+s*.044,1.075,-.125),.022,.003,.007)

func live_cabin(dt,car):
	pedal[1].rotation.x=lerpf(pedal[1].rotation.x,.26-.25*car.brake,1.-exp(-dt*20.))
	pedal[2].rotation.x=lerpf(pedal[2].rotation.x,.23-.33*car.throttle,1.-exp(-dt*20.))
	var panel=car.driver_panel
	var angles=[(panel.values.brakeBias-60.)*.14,(panel.values.tc-.5)*3.,panel.values.rearPhase*.73]
	for j in 3:dials[j].rotation.y=lerp_angle(dials[j].rotation.y,angles[j],1.-exp(-dt*20.))
	controls.traction.rotation.z=angles[1]
	switches[0].rotation.x=(panel.abs_mode-1)*.34
	switches[1].rotation.x=(panel.map_mode-1)*.34
	switches[3].rotation.x=.35 if panel.limited else -.35
	running.text="STOP" if car.engine_running else "START"


func set_id(nick,code):
	for l in plates:
		l.text=nick.to_upper()
		l.pixel_size=minf(.00147,.0096/maxi(1,nick.length()))
	for n in numbers:n.text=code
	tag.text=nick.to_upper()+"  |  "+code
	tag.pixel_size=minf(.000216,.00284/maxi(1,tag.text.length()))

func engrave(samples,serial):
	for n in copper_node.get_children():n.free()
	marker=null
	mirror_dot=null
	inner_spark=null
	strokes=[]
	interior_path.clear()
	if samples.is_empty():return
	for s in side_signs:
		for k in 5:
			var line=[]
			var inner=[]
			for i in samples.size():
				var t=i/float(samples.size()-1)
				var px=481.+641.*t
				var sy=312.-14*t-(samples[i]-.5)*53.+(k-2)*(14.8-6*t)
				sy=lerpf(sy,236.+(k-2)*1.3,t*t*t)
				var p=side((789.5-px)*2.50/867.,(444.-sy)*2.56/867.,s)+Vector3(s*.004,0,0)
				line.append(p)
				if s==1.:
					var f=smoothstep(.72,1.,t)
					var trace=.746+(samples[i]-.5)*.064+(2-k)*.012
					var p4=Vector3(-.155-.318*t,lerpf(trace,.76+(2-k)*.005,f),.179-.005*t)
					if k==2:interior_path.append(p4)
					inner.append(p4)
			strokes.append(line)
			tube(copper_node,"foil",line,.00295 if k==2 else .0021,5)
			if inner.size()>0:tube(copper_node,"foil",inner,.0012,5)
			if k==2 and serial>0 and serial<=20:
				var p=line[roundi((.025+.94*serial/21.)*(line.size()-1))]
				disk(copper_node,"coin",p,Vector3.RIGHT*s,.011,.009,14)
				disk(copper_node,"light",p+Vector3.RIGHT*s*.006,Vector3.RIGHT*s,.004,.002,10)
	flush()
	marker=child(copper_node,"FirstRoad",Vector3.ZERO)
	mirror_dot=child(copper_node,"FirstRoadRight",Vector3.ZERO)
	inner_spark=child(copper_node,"Inlay",Vector3.ZERO)
	disk(inner_spark,"amber",Vector3.ZERO,Vector3.FORWARD,.003,.006,12)
	disk(mirror_dot,"amber",Vector3.ZERO,Vector3.RIGHT,.012,.01,12)
	disk(marker,"amber",Vector3.ZERO,Vector3.RIGHT,.012,.01,12)
	flush()
	start_time=elapsed
func animate(dt,car=null):
	elapsed+=dt
	if marker:
		var phase=(elapsed-start_time)/2.8
		marker.visible=phase>=0 and phase<1. and (not car or car.speed<.35)
		mirror_dot.visible=marker.visible
		inner_spark.visible=marker.visible
		if marker.visible:
			var line=strokes[2]
			marker.position=line[clampi(int(phase*(line.size()-1)),0,line.size()-1)]
			mirror_dot.position=marker.position*Vector3(-1,1,1)
			inner_spark.position=interior_path[clampi(int(phase*(interior_path.size()-1)),0,interior_path.size()-1)]
			mats.foil.emission_energy_multiplier=.11+.48*sin(PI*phase)
		else:mats.foil.emission_energy_multiplier=.11
	if not car:return
	steering.rotation.z=lerp_angle(steering.rotation.z,-car.steer*2.7,.45)
	if car.driver_panel:
		knob.rotation.z=lerp_angle(knob.rotation.z,-car.driver_panel.values.rearPhase*.37,.45)
		live_cabin(dt,car)
	needle.rotation.z=-2.16+clampf(car.rev_frac*car.powertrain.redline/9000. if car.engine_running else 0.,0.,1.)*4.32
	dash_gear.text=("R" if car.selector<0 else ("N" if car.selector==0 else ("M" if car.manual else "D")+str(car.gear)))
	dash_speed.text=str(roundi(car.speed_kmh))
	selector.rotation.x=car.selector*.12
	mats.stop.emission_energy_multiplier=4. if car.brake>.03 else .3
	for i in 4:
		var w=car.dynamics.wheels[i]
		var y=.356
		if car.dynamics.free_drive and not car.remote:y+=clampf(w.footprint_y-car.pos.y+skates[i].position.z*sin(car.view_pitch)-skates[i].position.x*sin(car.view_lean),-.102,.061)
		var angle=car.steer if i<2 else car.rear_steer
		if car.dynamics.ready and not car.remote:
			var vector=car.dynamics.axis[i]
			angle=atan2(vector.y,vector.x)
		skates[i].rotation.y=-angle
		skates[i].position.y=y
		spinners[i].rotate_x(dt*(car.speed if car.remote else w.rolling_speed)/.356)
		var base=skates[i].position
		var point=base+Vector3(.201*(-1 if i%2==0 else 1),.012,.094)
		rings[i].position=point
		rings[i].rotation.z=(y-.356)*2.*signf(base.x)
		rings[i].rotation.y=angle

func power1(v,k):
	return signf(v)*pow(absf(v),k)
func rounded(parent,key,c,size,rot=Basis.IDENTITY,edge=.38):
	var rows=[]
	for i in 15:
		var lat=PI*(i/14.-.5)*.9998
		var row=[]
		for j in 33:
			var a=TAU*j/32.
			row.append(c+rot*(size*.5*Vector3(power1(cos(lat)*cos(a),edge),power1(sin(lat),edge),power1(cos(lat)*sin(a),edge))))
		rows.append(row)
	sheet(parent,key,rows,true)

func trim():
	# Side glazing fillets, window gaskets and rocker wrap.
	for s in side_signs:
		var rows=[]
		var crease=[]
		for i in 51:
			var z=lerpf(-1.68,-1.23,i/50.)
			var p=roof(z,s)
			var b=side(z,coord(z,3),s)
			var mid=p.lerp(b,.55)+Vector3(0,.021,0)
			rows.append([b,mid,p])
			crease.append(p)
		sheet(shell,"Emerald",rows,s>0.)
		tube(shell,"black",crease,.007)
		var lower=[]
		for i in 40:
			var z=lerpf(-.88,.88,i/39.)
			lower.append(side(z,.128,s)+Vector3(s*.004,0,0))
		tube(shell,"graphite",lower,.014)
		for j in side_signs:
			var z=j*1.28
			for i in side_signs:
				var p=side(z+.407*i,.215,s)
				var wall=[]
				for k in 6:
					var v=.122+.046*k
					var e=side(p.z,v,s)
					wall.append([e,e-Vector3(s*.165,.0,0)])
				sheet(shell,"well",wall)
	# Rounded rear diffuser, inset side walls and inset exhaust tips.
	var lower=[]
	var upper=[]
	for j in 89:
		var t=j/44.-1.
		var a=pow(absf(t),5.)
		var b=pow(absf(t),15.)
		var z=-2.055+.135*b
		var x=.788*t
		var h=.35-.042*a-.095*b
		lower.append([Vector3(x,.113+.067*a,z+.135),Vector3(x,.146+.055*a,z+.025),Vector3(x,h-.034,z-.003),Vector3(x,h,z+.018)])
		upper.append([Vector3(x,h-.002,z+.011),Vector3(x,h+.031,z-.004),Vector3(x,h+.06,z+.042)])
	sheet(shell,"graphite",lower)
	sheet(shell,"Emerald",upper)
	for s in side_signs:
		var sweep=[]
		var boundary=[]
		for i in 45:
			var v=i/44.
			var y=.37+.433*v
			var w=.59+.137*pow(sin(v*1.72),.58)
			var row=[]
			var inset=Vector3(s*w,y,-2.047+.01*pow(v-.5,2.))
			var outer=side(-1.868,y,s)
			for k in 21:
				var u=k/20.
				var q=u*PI*.5
				var x=lerpf(w,absf(outer.x),sin(q))
				var z=lerpf(inset.z,outer.z,1.-cos(q))
				row.append(Vector3(s*x,y,z-.015*sin(q*2.)))
			sweep.append(row)
			boundary.append(inset)
		sheet(shell,"Emerald",sweep,s>0.)
		tube(shell,"Emerald",boundary,.005)
	# Front lower grille outline.
	var inlay=[]
	for i in 47:
		var t=i/23.-1.
		inlay.append(Vector3(t*.721,.356+.012*pow(t,4.),2.033-.014*pow(t,6.)))
	tube(shell,"Emerald",inlay,.019)
	for s in side_signs:
		tube(shell,"Emerald",[Vector3(s*.47,.185,2.035),Vector3(s*.524,.327,2.036),Vector3(s*.576,.365,2.017)],.021)
