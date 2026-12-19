extends RefCounted
## Contact with the exported high-quality ribbon, independent of tyre-force queries.
## Matches src/trackMesh.js: crowned asphalt, raised sinusoidal kerbs and apron.
static var profiles:Dictionary={}
static var profile_generation:=0
const RIBBON_CACHE_LIMIT := 6
static var ribbon_cache: Array[Dictionary] = []

static func configure(track,source:Dictionary)->void:
	if track==null:return
	var properties:Array=track.get_property_list().map(func(entry):return str(entry.name))
	var profile:={"crown":float(source.get("crown",0.0)),"stride":3 if str(source.get("mode",track.get("mode")))=="drag" else 2,"across":18,"sampled":"py" in properties,"ribbons":{}}
	profile.open=str(source.get("mode",track.get("mode")))=="drag"
	profile.render_length=float(source.get("renderLength",INF))
	if "px" in properties and "pz" in properties and "rx" in properties and "rz" in properties and "py" in properties:
		_load_ribbons(track,profile)
	profile_generation+=1
	profile.cache_key=profile_generation
	track.set_meta("rendered_road_profile",profile)
	if track.has_meta("perimeter_kerbs"): _apply_perimeter_kerbs(track,profile)
	track.set_meta("rendered_road_revision",profile_generation)

# Venue dressing replaces the two exported kerbs on APEX Park. Keep that
# overlay local to this track instance; the base ribbon cache is shared.
static func set_perimeter_kerbs(track, ribbons: Dictionary) -> void:
	track.set_meta("perimeter_kerbs", ribbons)
	if track.has_meta("rendered_road_profile"):
		_apply_perimeter_kerbs(track, track.get_meta("rendered_road_profile"))

static func _apply_perimeter_kerbs(track, profile: Dictionary) -> void:
	profile.ribbons = profile.ribbons.duplicate()
	var kerbs:Dictionary=track.get_meta("perimeter_kerbs")
	for name in kerbs:
		var overlay:Dictionary=kerbs[name].duplicate()
		overlay.limits=_limits(overlay.vertices,overlay.width,overlay.rows)
		profile.ribbons[name]=overlay
	profile_generation+=1
	profile.cache_key=profile_generation
	track.set_meta("rendered_road_revision",profile_generation)

static func _load_ribbons(track, profile: Dictionary) -> void:
	# The contact ribbon is immutable after construction. Share it across
	# restarts and camera modes, but compare the actual source arrays so a
	# custom track with a reused ID can never inherit a different road.
	var geometry: Array = [track.get("px"),track.get("py"),track.get("pz"),track.get("rx"),track.get("rz"),track.get("radius")]
	var detail: Array = [profile.crown,profile.stride,profile.across,profile.open,profile.render_length,track.get("half_width"),track.get("apron"),track.get("kerb_width"),track.get("ds")]
	for i in range(ribbon_cache.size()-1,-1,-1):
		var entry: Dictionary = ribbon_cache[i]
		if entry.geometry != geometry or entry.detail != detail: continue
		profile.ribbons = entry.ribbons
		# LRU order; each configure still receives a fresh profile revision.
		ribbon_cache.remove_at(i)
		ribbon_cache.append(entry)
		return
	_cache_ribbons(track,profile)
	if ribbon_cache.size()>=RIBBON_CACHE_LIMIT: ribbon_cache.pop_front()
	ribbon_cache.append({"geometry":geometry,"detail":detail,"ribbons":profile.ribbons})

static func _cache_ribbons(track,profile:Dictionary)->void:
	var hw:=float(track.get("half_width"))
	var ap:=float(track.get("apron"))
	var kw:=float(track.get("kerb_width"))
	var rails:=PackedFloat64Array()
	for index in int(profile.across)+1:rails.append(-hw+2.0*hw*float(index)/float(profile.across))
	profile.ribbons.asphalt=_ribbon(track,profile,rails,"asphalt")
	for side in [-1.0,1.0]:
		var apron:=PackedFloat64Array([side*(hw-0.1),side*(hw+0.4),side*(hw+ap)*0.5,side*ap])
		apron.sort()
		var kerb:=PackedFloat64Array([side*(hw-0.1),side*(hw+kw)])
		kerb.sort()
		var suffix:="left" if side<0.0 else "right"
		profile.ribbons["apron_"+suffix]=_ribbon(track,profile,apron,"apron")
		if kw>0.0:profile.ribbons["kerb_"+suffix]=_ribbon(track,profile,kerb,"kerb")

static func _ribbon(track,profile:Dictionary,rails:PackedFloat64Array,kind:String)->Dictionary:
	var px=track.get("px")
	var py=track.get("py")
	var pz=track.get("pz")
	var rx=track.get("rx")
	var rz=track.get("rz")
	var radii=track.get("radius")
	var count:int=mini(px.size(),mini(py.size(),mini(pz.size(),mini(rx.size(),rz.size()))))
	var rows:=int(ceil(float(count)/float(profile.stride)))
	var ds:=maxf(0.01,float(track.get("ds")))
	if bool(profile.open) and is_finite(float(profile.render_length)):rows=mini(rows,int(floor(float(profile.render_length)/(ds*float(profile.stride))))+1)
	var vertices:=PackedVector3Array()
	vertices.resize(rows*rails.size())
	var skips:=PackedByteArray()
	skips.resize(rows)
	var hw:=float(track.get("half_width"))
	for row in rows:
		var source:=mini(row*int(profile.stride),count-1)
		if kind=="kerb" and radii!=null and radii.size()>source:skips[row]=int(float(radii[source])>250.0)
		for rail in rails.size():
			var offset:=float(rails[rail])
			var height:=float(py[source])-0.025
			if kind!="apron":height=float(py[source])+0.02+float(profile.crown)*maxf(0.0,1.0-pow(offset/hw,2.0))
			if kind=="kerb":height+=(0.05 if absf(offset)>hw+0.2 else 0.0)+0.035*sin(float(source)*ds/1.6)
			# Packed Vector3 uses the same float32 vertex precision as ribbonGeometry.
			vertices[row*rails.size()+rail]=Vector3(float(px[source])+float(rx[source])*offset,height,float(pz[source])+float(rz[source])*offset)
	var interior:=PackedByteArray()
	interior.resize(maxi(0,rails.size()-1))
	if kind=="asphalt":
		for column in interior.size():interior[column]=int(column>0 and column<interior.size()-1 and maxf(absf(float(rails[column])),absf(float(rails[column+1])))<hw-0.1)
	return {"vertices":vertices,"rows":rows,"width":rails.size(),"skips":skips,"open":profile.open,"rails":rails,"interior":interior,"source_count":count,
		"limits":_limits(vertices,rails.size(),rows)}

# Once a wheel leaves the centre strip there may be three overlapping
# ribbons. Reject a whole row in its own 2D frame before searching its
# individual triangles. Both ends of every rail contribute to the bounds.
# This is a conservative test only. Position and height still come from
# the exact authored triangles (including the alternate kerb diagonal).
static func _limits(vertices:PackedVector3Array,width:int,rows:int)->PackedVector4Array:
	var limits:=PackedVector4Array()
	limits.resize(rows*2)
	for row in rows:
		var i:=row*width
		var j:=((row+1)%rows)*width
		var span:=vertices[i+width-1]-vertices[i]
		var along:=Vector2(-span.z,span.x).normalized()
		var u_min:=INF
		var u_max:=-INF
		var v_min:=INF
		var v_max:=-INF
		for k in width*2:
			var p:=vertices[i+k if k<width else j+k-width]
			var u:=p.x*along.x+p.z*along.y
			var v:=p.z*along.x-p.x*along.y
			u_min=minf(u_min,u)
			u_max=maxf(u_max,u)
			v_min=minf(v_min,v)
			v_max=maxf(v_max,v)
		# Covers float32 bounds rounding and the inclusive barycentric
		# tolerance of _triangle_height, also on the long closing segment.
		var guard:=.003+.000004*maxf(u_max-u_min,v_max-v_min)
		limits[2*row]=Vector4(along.x,along.y,u_min-guard,u_max+guard)
		limits[2*row+1]=Vector4(-along.y,along.x,v_min-guard,v_max+guard)
	return limits

static func _triangle_height(a:Vector3,b:Vector3,c:Vector3,x:float,z:float):
	# Scalar arithmetic retains double precision after subtracting world coordinates.
	var bx:float=float(b.x)-float(c.x)
	var bz:float=float(b.z)-float(c.z)
	var ax:float=float(a.x)-float(c.x)
	var az:float=float(a.z)-float(c.z)
	var denominator:=bz*ax-bx*az
	if absf(denominator)<0.000000001:return null
	var dx:float=x-float(c.x)
	var dz:float=z-float(c.z)
	var u:float=(bz*dx-bx*dz)/denominator
	var v:float=(ax*dz-az*dx)/denominator
	if u< -0.000001 or v< -0.000001 or u+v>1.000001:return null
	return float(a.y)*u+float(b.y)*v+float(c.y)*(1.0-u-v)

static func _remember_triangle(cache,ribbon:Dictionary,rail:int,row:int,a:Vector3,b:Vector3,c:Vector3)->void:
	if cache==null or int(ribbon.interior[rail])==0:return
	cache.a=a
	cache.b=b
	cache.c=c
	cache.source_count=int(ribbon.source_count)
	cache.strip=ribbon
	cache.row=row
	cache.rail=rail

static func _ribbon_height(ribbon:Dictionary,x:float,z:float,row_hint:int,rail_hint:int,height_cache=null):
	var rows:=int(ribbon.rows)
	var width:=int(ribbon.width)
	if rows<2 or width<2:return null
	var vertices:PackedVector3Array=ribbon.vertices
	var limits:PackedVector4Array=ribbon.get("limits",PackedVector4Array())
	var alternate:bool=ribbon.get("from_inner_edge",false)
	for delta in [0,-1,1,-2,2]:
		var row:=row_hint+int(delta)
		if bool(ribbon.open) and (row<0 or row>=rows-1):continue
		row=posmod(row,rows)
		if int(ribbon.skips[row])!=0:continue
		if not limits.is_empty():
			var u:=limits[row*2]
			var along:=u.x*x+u.y*z
			if along<u.z or along>u.w:continue
			var v:=limits[row*2+1]
			var across_row:=v.x*x+v.y*z
			if across_row<v.z or across_row>v.w:continue
		var next:=(row+1)%rows
		for across in [0,-1,1]:
			var rail:=rail_hint+int(across)
			if rail<0 or rail>=width-1:continue
			var a:Vector3=vertices[row*width+rail]
			var b:Vector3=vertices[row*width+rail+1]
			var c:Vector3=vertices[next*width+rail+1]
			var d:Vector3=vertices[next*width+rail]
			if alternate:
				# The perimeter mesh divides along b-d; the exported strips use a-c.
				var top=_triangle_height(a,b,d,x,z)
				if top!=null:return top
				top=_triangle_height(b,c,d,x,z)
				if top!=null:return top
				continue
			var height=_triangle_height(a,b,c,x,z)
			if height!=null:
				_remember_triangle(height_cache,ribbon,rail,row,a,b,c)
				return height
			height=_triangle_height(a,c,d,x,z)
			if height!=null:
				_remember_triangle(height_cache,ribbon,rail,row,a,c,d)
				return height
	return null

static func _mesh_height(profile:Dictionary,point:Dictionary,x:float,z:float,hw:float,height_cache=null):
	if profile.ribbons.is_empty():return null
	var row:=int(point.index)/int(profile.stride)
	var lateral:=float(point.lateral)
	var rail:=clampi(int(floor((lateral+hw)/(2.0*hw)*float(profile.across))),0,int(profile.across)-1)
	var height=_ribbon_height(profile.ribbons.asphalt,x,z,row,rail,height_cache)
	if height!=null:point.surface_kind=&"asphalt"
	if height!=null and absf(lateral)<hw-0.25:return height
	var side:="left" if lateral<0.0 else "right"
	for prefix in ["apron_","kerb_"]:
		var name:String=prefix+side
		if not profile.ribbons.has(name):continue
		var ribbon:Dictionary=profile.ribbons[name]
		var rails:PackedFloat64Array=ribbon.rails
		var column:=0
		var rail_offset := absf(lateral) if ribbon.get("from_inner_edge",false) else lateral
		while column<rails.size()-2 and rail_offset>float(rails[column+1]):column+=1
		var overlay=_ribbon_height(ribbon,x,z,row,column)
		if overlay!=null and (height==null or float(overlay)>=float(height)):
			height=overlay
			point.surface_kind=&"kerb" if prefix=="kerb_" else &"apron"
	return height

static func _profile(track)->Dictionary:
	if track.has_meta("rendered_road_profile"):return track.get_meta("rendered_road_profile")
	if profiles.is_empty():
		var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
		if catalog is Dictionary:
			for entry in catalog.get("tracks",[]):profiles[str(entry.id)]={"crown":entry.get("crown",0.0),"mode":entry.get("mode","circuit"),"renderLength":entry.get("renderLength",INF)}
	var properties:Array=track.get_property_list().map(func(entry):return str(entry.name))
	var source:Dictionary=profiles.get(str(track.get("id")),{}).duplicate()
	if "crown" in properties:source.crown=track.get("crown")
	configure(track,source)
	return track.get_meta("rendered_road_profile")

# A rolling tyre usually crosses the other triangle of its current quad
# or the very next quad. Test just the interior of this asphalt strip,
# never a kerb, an outer lane, a branch change or a teleported contact.
static func _next_face(cache:Dictionary,x:float,z:float,hint:int):
	var strip:Dictionary=cache.strip
	var vertices:PackedVector3Array=strip.vertices
	var width:int=strip.width
	var rows:int=strip.rows
	var rail:int=cache.rail
	var start:int=cache.row
	var count:int=cache.source_count
	var stride:=3 if strip.open else 2
	for offset:int in [0,1,-1]:
		var row:=start+offset
		if strip.open and (row<0 or row>=rows-1):continue
		row=posmod(row,rows)
		var dist:=absi(row*stride-hint)
		if dist>=count or mini(dist,count-dist)>stride*2:continue
		var i:=row*width+rail
		var j:=((row+1)%rows)*width+rail
		var a:=vertices[i]
		var b:=vertices[i+1]
		var c:=vertices[j+1]
		var d:=vertices[j]
		var value=_triangle_height(a,b,c,x,z)
		if value==null:
			value=_triangle_height(a,c,d,x,z)
			if value==null:continue
			b=c
			c=d
		cache.a=a
		cache.b=b
		cache.c=c
		cache.row=row
		cache.route_index=row*stride
		return value
	return null

static func height(track,x:float,z:float,hint:int,cache:Dictionary)->float:
	if track is NativeTrack and track.mode=="roam":
		return track.project_height(x,z)
	var identity:int=track.get_instance_id()
	if hint>=0 and cache.get("track_id",0)==identity and cache.get("profile_key",-1)==int(track.get_meta("rendered_road_revision",-2)) and cache.has("a"):
		var count:=int(cache.source_count)
		var distance:=absi(hint-int(cache.route_index))
		# Keep the route-branch semantics of NativeTrack's existing bounded lookup.
		if distance<count and mini(distance,count-distance)<=40:
			var value=_triangle_height(cache.a,cache.b,cache.c,x,z)
			if value!=null:return float(value)
			if distance<=5 and cache.has("strip") and track is NativeTrack:
				value=_next_face(cache,x,z,hint)
				if value!=null:return float(value)
	cache.clear()
	var point:=sample(track,x,z,hint,cache)
	if cache.has("a"):
		cache.track_id=identity
		cache.profile_key=int(track.get_meta("rendered_road_revision",-2))
		cache.route_index=int(point.index)
	return float(point.y)

static func sample(track,x:float,z:float,hint:int=-1,height_cache=null)->Dictionary:
	var point:Dictionary=track.project(x,z,hint)
	if track is NativeTrack and track.mode=="roam":
		return track.rendered_surface(Vector2(x,z),point)
	# NativeTrack allocates an owned sample. Keep the defensive clone for test/alternate tracks.
	if not track is NativeTrack: point=point.duplicate()
	var profile:=_profile(track)
	var hw:=float(track.get("half_width"))
	point.surface_kind=&"unknown"
	var exact=_mesh_height(profile,point,x,z,hw,height_cache)
	point.rendered_triangle=exact!=null
	if exact!=null:
		point.y=float(exact)
		return point
	var lateral:=absf(float(point.lateral))
	var s:=float(point.s)
	var ds:=maxf(0.01,float(track.get("ds")))
	var step:=ds*float(profile.stride)
	var low:=int(floor(s/step))*int(profile.stride)
	var high:=low+int(profile.stride)
	var blend:=fposmod(s,step)/step
	var datum:=float(point.y)
	var radius:=float(point.get("radius",INF))
	if bool(profile.sampled):
		var heights=track.get("py")
		if heights.size()>0:
			low=posmod(low,heights.size())
			if high>=heights.size():
				high=0
				blend=clampf((s-float(low)*ds)/(float(heights.size()-low)*ds),0.0,1.0)
			datum=lerpf(float(heights[low]),float(heights[high]),blend)
			var radii=track.get("radius")
			if radii!=null and radii.size()>low:radius=float(radii[low])
	var crown:=float(profile.crown)
	# Crown rails are linear triangles in the GLB, rather than an analytic parabola.
	var rail:=clampf((float(point.lateral)+hw)/(2.0*hw)*float(profile.across),0.0,float(profile.across))
	var left:float=-hw+2.0*hw*floor(rail)/float(profile.across)
	var right:=minf(hw,left+2.0*hw/float(profile.across))
	var camber:=lerpf(crown*maxf(0.0,1.0-pow(left/hw,2.0)),crown*maxf(0.0,1.0-pow(right/hw,2.0)),rail-floor(rail))
	var height:=datum+0.02+camber if lateral<=hw else datum-0.025
	var kw:=float(track.get("kerb_width"))
	if kw>0.0 and lateral>=hw-0.1 and lateral<=hw+kw and radius<=250.0:
		var across:=clampf((lateral-(hw-0.1))/(kw+0.1),0.0,1.0)
		var inner:=crown*maxf(0.0,1.0-pow((hw-0.1)/hw,2.0))
		var outer:=0.05 if kw>0.2 else 0.0
		var wave:=lerpf(sin(float(low)*ds/1.6),sin(float(high)*ds/1.6),blend)*0.035
		height=maxf(height,datum+0.02+lerpf(inner,outer,across)+wave)
	point.y=height
	return point
