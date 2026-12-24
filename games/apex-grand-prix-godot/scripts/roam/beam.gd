extends RefCounted
## A single windscreen rig for circuit racing and free drive.
## The cabin still owns the switch, park position, speeds and arm phase.
## Measured centre rail (sill Y,Z, header Y,Z). Each drive uses spindle X,
## reach at rest, telescopic extension and upper stop in radians.
const Film=preload("res://scripts/roam/coating.gd")
const Geometry=preload("res://scripts/presentation/vehicle_geometry.gd")
const SETUPS={
	"aurora": [Vector4(.980,.745,1.386,.345),Vector4(.511,.493,.033,1.64),Vector4(-.075,.526,0.,1.601)],
	"veloce": [Vector4(.833,.890,1.264,.215),Vector4(.520,.648,.104,1.619),Vector4(-.084,.581,.084,1.548)],
	"nord": [Vector4(.86,.64,1.28,-.060),Vector4(.547,.663,.106,1.64),Vector4(-.072,.624,.079,1.611)],
	"tempest": [Vector4(.722,.845,1.124,.087),Vector4(.463,.627,.17,1.602),Vector4(-.09,.560,.118,1.576)],
	"pinnacle": [Vector4(.578,.742,.950,.115),Vector4(.380,.658,.042,1.540)],
	"kerbside": [Vector4(.963,.852,1.514,.218),Vector4(.506,.621,.165,1.641),Vector4(-.072,.565,.110,1.6)],
	"cinder": [Vector4(.839,.72,1.271,-.073),Vector4(.499,.644,.196,1.626),Vector4(-.082,.555,.14,1.566)],
	"volt": [Vector4(.935,.660,1.433,-.082),Vector4(.503,.643,.195,1.628),Vector4(-.086,.561,.135,1.58)],
	"stratos": [Vector4(.693,.577,1.167,.059),Vector4(.409,.542,.119,1.615),Vector4(-.078,.465,.126,1.56)],
	"apex-gt": [Vector4(.639,.631,1.084,.024),Vector4(.417,.552,.149,1.619),Vector4(-.078,.466,.147,1.564)],
}
const SIZE:=Vector2i(177,101)
const BINS:=Film.BINS
var was_visible:Array[bool]=[]
static var lens_cache:={}
var sources:Array=[]
var joints:Array[Vector4]=[]
var rails:Array[Vector4]=[]
var frame:=Vector4.ZERO
var motor:ShaderMaterial
var wash:ImageTexture
var bands:=PackedFloat32Array()
var mesh:=ArrayMesh.new()
var section:=PackedVector3Array()
var axes:=PackedVector3Array()
var roles:=PackedVector2Array()
var index:=PackedInt32Array()
var controls:=Vector2.ZERO
var last_wash:=Vector2.ZERO
var seen:=Vector2.ZERO
var origin:=Vector3.ZERO
var plane:=Vector3.ZERO
var outward:=Vector3.ZERO
var carriage:MeshInstance3D
var fit:=PackedFloat32Array()

func point(p:Vector3)->Vector3:
	var d:=p-origin
	return Vector3(d.x,d.dot(plane),d.dot(outward))

func pixel(p:Vector3)->Vector3:
	var q:=point(p)
	return Vector3((q.x+.88)*100.,q.y*100.,q.z)

func _fill(p:Vector3,q:Vector3,r:Vector3):
	# Signed distance to the real outer face at centimetre spacing.
	var a:=Vector2(p.x,p.y)
	var b:=Vector2(q.x,q.y)-a
	var c:=Vector2(r.x,r.y)-a
	var det:=b.cross(c)
	if absf(det)<.00001:return
	var lo:Vector3=p.min(q).min(r)
	var hi:Vector3=p.max(q).max(r)
	for y in range(maxi(0,ceili(lo.y)),mini(SIZE.y,1+floori(hi.y))):
		for x in range(maxi(0,ceili(lo.x)),mini(SIZE.x,1+floori(hi.x))):
			var at:=Vector2(x,y)-a
			var u:=at.cross(c)/det
			var v:=b.cross(at)/det
			if u<-.00001 or v<-.00001 or u+v>1.00001:continue
			var i:=y*SIZE.x+x
			fit[i]=maxf(fit[i],p.z+u*(q.z-p.z)+v*(r.z-p.z))

func _glass(root:Node3D,panes:Array) -> PackedFloat32Array:
	fit.resize(SIZE.x*SIZE.y)
	fit.fill(-INF)
	for part:MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		if not part.mesh or not part.is_visible_in_tree():continue
		for i in part.mesh.get_surface_count():
			var m:=part.get_active_material(i)
			if not m is ShaderMaterial or m not in panes:continue
			if m.get_shader_parameter("moving_window"):continue
			var mt:=Geometry._relative(part,root)
			var a:=part.mesh.surface_get_arrays(i)
			var xy:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
			var ids=a[Mesh.ARRAY_INDEX]
			if ids==null:ids=range(xy.size())
			for j in xy.size():xy[j]=mt*xy[j]
			for j in range(0,ids.size(),3):
				var u:=xy[ids[j]]
				var v:=xy[ids[j+1]]
				var w:=xy[ids[j+2]]
				if maxf(u.z,maxf(v.z,w.z))<minf(frame.y,frame.w)-.06:continue
				var norm:=(v-u).cross(w-u).normalized()
				if absf(norm.dot(outward))<.50:continue
				_fill(pixel(u),pixel(v),pixel(w))
	# Continue the profile by a few mm onto the seal at either end.

	for y in SIZE.y:
		var low:=-1
		var high:=-1
		for x in SIZE.x:
			var k:=y*SIZE.x+x
			if is_finite(fit[k]):
				if low<0:low=x
				high=x
		if low>=0:
			for x in low:fit[y*SIZE.x+x]=fit[y*SIZE.x+low]
			for x in range(high+1,SIZE.x):fit[y*SIZE.x+x]=fit[y*SIZE.x+high]
		elif y>0:
			for x in SIZE.x:fit[y*SIZE.x+x]=fit[(y-1)*SIZE.x+x]
	for i in range(fit.size()-1,-1,-1):
		if not is_finite(fit[i]):fit[i]=fit[i+SIZE.x] if i+SIZE.x<fit.size() else .0
	return fit

func _mask()->Image:
	return Image.create_from_data(BINS,4,false,Image.FORMAT_RF,bands.to_byte_array())

func _loft(which:float,fixed:float,slices:int,x0:float,x1:float,h0:float,h1:float,w0:float,w1:float,shine:float,thick:float)->void:
	# Oval spring carrier, steel support channel and rubber wiping edge.
	var base:=section.size()
	for j in range(slices+1):
		var t:=float(j)/slices
		var x:=lerpf(x0,x1,t)
		var h:=lerpf(h0,h1,t)
		var w:=lerpf(w0,w1,t)
		for k in 8:
			var azimuth:=(float(k)+.5)*TAU/8.
			var cs:=Vector2(cos(azimuth),sin(azimuth))
			section.append(Vector3(x,cs.x*w,h+cs.y*thick))
			axes.append(Vector3(0.,cs.x,cs.y))
			roles.append(Vector2(fixed+which,shine))
			var i:=base+8*j+k
			var l:=base+8*j+(k+1)%8
			if j<slices:index.append_array(PackedInt32Array([i,l,i+8,l,l+8,i+8]))
			if k in [0,7]:continue
			if j==0:index.append_array(PackedInt32Array([base,l,i]))
			if j==slices:index.append_array(PackedInt32Array([i-k,i,l]))

func _blade(i:int,spec:Vector4):
	# Non-rotating spindle seat. Open noses expose the gap between the
	# bottom of the glass and the top of the dash (Stratos and GTR).
	_loft(i,.75,6,.007,.091,.004,-.034,.015,.022,.10,.009)
	_loft(i,.75,4,-.007,.018,.006,.005,.012,.017,.24,.007)
	# One enclosed arm with a telescoping section. The guide meets the
	# blade at its inboard cap and continues into the central saddle.
	var length_m:=spec.y
	_loft(i,0.,4,.0,.042,.010,.011,.016,.011,.19,.009)
	_loft(i,.25,24,.018,length_m*.573,.010,.013,.010,.0065,.23,.0065)
	_loft(i,.25,23,.031,length_m*.546,.015,.018,.006,.0037,.50,.0025)
	# Rubber lip, graphite spine, saddle and crimped ends. Every cross
	# section overlaps its neighbour, including at the maximum extension.
	_loft(i,.5,32,.068,length_m,.0048,.0048,.0038,.0026,.035,.00495)
	_loft(i,.5,32,.068,length_m,.009,.008,.0069,.0047,.32,.0044)
	_loft(i,.5,7,length_m*.488,length_m*.618,.012,.010,.008,.006,.20,.007)
	_loft(i,.5,2,.0675,.084,.007,.007,.0072,.0072,.08,.0066)
	_loft(i,.5,2,length_m-.016,length_m+.0005,.0067,.006,.0054,.0049,.08,.0061)

static func reach(link:Vector4,theta:float)->float:
	var length_m:=link.y+link.z*smoothstep(.15,1.,sin(theta))
	# Intersection with the angled header of the single-arm canopy.
	return minf(length_m,link.w/maxf(.25,sin(theta)-.23708*cos(theta))) if link.w>0. else length_m

func _linkage(config:Array):
	frame=config[0]
	origin=Vector3(0,frame.x,frame.y)
	plane=Vector3(0,frame.z-frame.x,frame.w-frame.y).normalized()
	outward=Vector3(0,-plane.z,plane.y)
	for i in config.size()-1:
		var drive:Vector4=config[1+i]
		joints.append(Vector4(drive.x,.021 if i==0 else .009,.069 if i==0 else .043,drive.w))
		# The mono-blade retracts under the curved canopy at full travel.
		drive.w=.6680 if config.size()==2 else .0
		rails.append(drive)

func install(id:String,rig:Node3D,panes:Array,cabin)->bool:
	if not cabin or id not in SETUPS or panes.is_empty():return false
	var config:Array=SETUPS[id]
	_linkage(config)
	for key in ["wiper_left","wiper_right"]:
		if key in cabin.roles:sources.append(cabin.roles[key])
	if sources.size()+1!=config.size():return false
	if id not in lens_cache:
		_glass(rig,panes)
		var grid:=Image.create_from_data(SIZE.x,SIZE.y,false,Image.FORMAT_RF,fit.to_byte_array())
		lens_cache[id]=ImageTexture.create_from_image(grid)
		fit.clear()
	motor=ShaderMaterial.new()
	motor.shader=preload("res://scripts/roam/beam.gdshader")
	motor.set_shader_parameter("shape_map",lens_cache[id])
	motor.set_shader_parameter("sill",origin)
	motor.set_shader_parameter("slope",plane)
	for i in sources.size():
		var drive:=rails[i]
		var arm:=joints[i]
		_blade(i,drive)
		# The moving proxies and stalk stay bound to the original controls.
		# Hide the old short decorative blade and any attached trim together.
		was_visible.append(sources[i].node.visible)
		sources[i].node.hide()
		motor.set_shader_parameter("arc"+str(i),arm)
		motor.set_shader_parameter("link"+str(i),drive)
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=section
	arrays[Mesh.ARRAY_NORMAL]=axes
	arrays[Mesh.ARRAY_TEX_UV]=roles
	arrays[Mesh.ARRAY_INDEX]=index
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	carriage=MeshInstance3D.new()
	carriage.name="WindshieldBladeRig"
	carriage.mesh=mesh
	carriage.custom_aabb=AABB(origin-Vector3(.88,.08,1.15),Vector3(1.76,1.31,1.35))
	carriage.material_override=motor
	carriage.layers=cabin.OWNER_LAYER
	carriage.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(carriage)
	return true

func drive(stroke:float)->void:
	if not motor or controls.x==stroke:return
	controls=Vector2(stroke,stroke if sources.size()==2 else 0.)
	motor.set_shader_parameter("drive_phase",controls)

func release()->void:
	for i in was_visible.size():
		if is_instance_valid(sources[i].node):sources[i].node.visible=was_visible[i]
	if is_instance_valid(carriage):
		carriage.hide()
		carriage.queue_free()
	motor=null
	wash=null
	sources.clear()
	was_visible.clear()

# Another driver's glass needs the same projection, but no cockpit, motor
# geometry, or second sweep simulation. Only update its mask on a new sample.
func bind_remote(id:String,film:Film,panes:Array):
	_linkage(SETUPS[id])
	_bind_mask(film,panes)

# Circuit races only need the motor. Allocate the per-car film after
# free drive has replaced the glass finishes with their valley variants.
func bind_film(film:Film,panes:Array)->void:
	if not motor:return
	_bind_mask(film,panes)

func _bind_mask(film:Film,panes:Array):
	if film.sweep_history.size()!=BINS*4:
		film.sweep_history.resize(BINS*4)
		film.sweep_history.fill(1.)
	bands=film.sweep_history
	wash=ImageTexture.create_from_image(_mask())
	last_wash=controls
	seen=Vector2(film.deposits,film.droplets)
	for pane in panes:
		pane.set_shader_parameter("sill",origin)
		pane.set_shader_parameter("slope",plane)
		pane.set_shader_parameter("wash",wash)
		for i in joints.size():
			pane.set_shader_parameter("arc"+str(i),joints[i])
			pane.set_shader_parameter("link"+str(i),rails[i])

func sweep(film:Film,dirty:bool)->void:
	if not wash:return
	if not motor:
		if dirty:wash.update(_mask())
		return
	var change:=false
	var arrival:=Vector2(film.deposits,film.droplets)
	var gain:=(arrival-seen).max(Vector2.ZERO)
	seen=arrival
	if dirty:
		# A fresh splash of clean water cannot restore mud already removed by a blade.
		for layer in 2:
			if gain[layer]<.000001:continue
			var amount:=film.screen if layer==0 else film.dew
			var fresh:=1.-exp(-gain[layer]*(.44 if layer==0 else 1.))
			var pigment:=minf(1.,fresh/maxf(.001,amount))
			for j in range(layer*2*BINS,(layer+1)*2*BINS):
				bands[j]=lerpf(bands[j],1.,pigment)
			change=true
	for i in sources.size():
		var a:=controls[i]
		var b:=last_wash[i]
		if a==b:continue
		last_wash[i]=a
		if dirty:
			for k in range(maxi(0,floori(minf(a,b)*BINS)-1),mini(BINS,ceili(maxf(a,b)*BINS)+1)):
				bands[i*BINS+k]=.018
				bands[(2+i)*BINS+k]=.011
			change=true
	if change:wash.update(_mask())
