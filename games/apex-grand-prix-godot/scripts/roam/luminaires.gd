extends RefCounted
## Cut & cover survey. The concrete, the real lights, and the reflection
## model share the same centre line and lamp spacing (transport.tunnel).
const CAPACITY:=48
var guide:=PackedVector4Array()
var lamps:Array[SpotLight3D]=[]
var strengths:=PackedFloat32Array()

static func point(a:Array,i:int)->Vector3:
	var t:=clampi(i*4,0,a.size()-4)
	return Vector3(a[t],a[t+1],a[t+2])

func build(root:Node3D,tubes:Array,grade:String)->bool:
	guide.resize(CAPACITY)
	guide.fill(Vector4.ZERO)
	# Two headers and two padded, equally indexed cubic splines. An
	# out-of-band road end is needed to evaluate each portal tangent.
	var first:=6
	if tubes.size()!=2:return false
	for k in tubes.size():
		var a:Array=tubes[k].guide
		var last:=a.size()/4-1
		var count:=ceili(last*.25)
		if last<8 or first+count+4>CAPACITY:return false
		var lo:=point(a,0)
		var hi:=point(a,0)
		for i in last+1:
			var p:=point(a,i)
			lo=lo.min(p)
			hi=hi.max(p)
		var f:=point(a,0)
		var dir:=point(a,last)-f
		var chord:=Vector2(dir.x,dir.z)
		var cross:=chord*((last*.25)/chord.length_squared())
		guide[k*3]=Vector4(lo.x-10.,lo.z-10.,hi.x+10.,hi.z+10.)
		guide[k*3+1]=Vector4(f.x,f.z,cross.x,cross.y)
		guide[k*3+2]=Vector4(first+1,count,last*.25,float(tubes[k].width)*.5+.68)
		for j in range(-1,count+2):
			var base:=point(a,j*4)
			if j<0:base=f+(f-point(a,1))*4.
			if j*4>last:base=point(a,last)+(point(a,last)-point(a,last-1))*(j*4-last)
			guide[first+1+j]=Vector4(base.x,base.y,base.z,0.)
		first+=count+3
		# Each pair of parallel linear luminaires casts one broad cone.
		# The two separate strips are preserved in polished and glazed
		# surfaces. Attenuation clips below the ballast ceiling.
		for i in range(0,last,4):
			var lamp:=SpotLight3D.new()
			var middle:=.5*(point(a,i)+point(a,i+1))
			lamp.position=middle+Vector3.UP*6.38
			lamp.rotation.x=-PI*.5
			lamp.spot_range=13.7
			lamp.spot_angle=60.8
			lamp.spot_angle_attenuation=1.69
			lamp.spot_attenuation=.92
			lamp.light_specular=.48
			lamp.light_color=Color("fff0d3") if k==0 else Color("def4ff")
			lamp.shadow_enabled=false
			lamp.distance_fade_enabled=true
			lamp.visible=false
			strengths.append(3.43+cos(i*3.108)*.12)
			lamps.append(lamp)
			root.add_child(lamp)
	configure(grade)
	return true

func bind(mat:ShaderMaterial):
	if guide.size()==CAPACITY:
		mat.set_shader_parameter("bore_spline",guide)

func configure(quality:String):
	var radius:=14. if quality=="low" else 24.
	for lamp in lamps:
		lamp.distance_fade_begin=radius
		lamp.distance_fade_length=11.

func follow(viewer:Vector3):
	for i in lamps.size():
		var node:=lamps[i]
		var close:=viewer.distance_squared_to(node.position)<2304.
		if close!=node.visible:
			node.visible=close
			if close:node.light_energy=strengths[i]
