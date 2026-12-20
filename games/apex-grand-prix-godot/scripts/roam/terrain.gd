extends Node3D
## Nested clipmap rings slide over a single field. Collapse the outer two
## rows onto the next grid to prevent cracks, including at negative positions.
const Grid=preload("res://scripts/roam/heightfield.gd")
const Ruts=preload("res://scripts/roam/ruts.gd")
# Use a second clipmap in the actual mirrors. At their resolution a 32-cell
# half-width is finer than the projected pixel footprint across most rings.
# It follows the same elevations, live wheel cuts, shore and animated water.
const WATER_ORDER:=-3
const DRIVER_MASK:=1<<17
const MIRROR_MASK:=1<<18
const MIRROR_RADIUS:=32
var internal_views:=false
const TILES:=16
const RADII:=[44,56,72,84]
const SIDE:=TILES*Ruts.SIZE
const EXTENT:=TILES*Ruts.SIZE*Ruts.STEP
const PAGE_M:=Ruts.SIZE*Ruts.STEP
var volumes:=preload("res://scripts/roam/volume_atlas.gd").new()
var library:=preload("res://scripts/roam/materials.gd").new()
var ground:=ShaderMaterial.new()
var water:=ShaderMaterial.new()
var receivers:Array[ShaderMaterial]=[]
var contacts:=PackedVector4Array()
var field:Grid
var low_clearance:Dictionary={}
var terrain_rings:Array[MeshInstance3D]=[]
var water_rings:Array[MeshInstance3D]=[]
var atlas:Image
var stamps:Image
const RutAtlas=preload("res://scripts/roam/rut_atlas_rd.gd")
const RenderProfile=preload("res://scripts/presentation/render_profile.gd")
var rd_tiles:RutAtlas
var stamp_gpu:Texture2D
var blank_stamp:Image
var gpu:Texture2D
var track_receivers:Array[ShaderMaterial]=[]
var blank:Image
var visible_tiles:Dictionary={}
var atlas_center:=Vector2i(99999,99999)
var data_rev:=-1
var _generation:=0
var next_relax:=0.
var _resolution:=0
var _rings:Dictionary={}
const WaterField=preload("res://scripts/roam/shallow_water.gd")
var _wake:ImageTexture
var _wake_revision:=-1
var _textures:Dictionary={}
var _water_bounds:Array[Rect2]=[]
var _dry_hole:=PackedFloat32Array()
var _water_extent:=PackedInt32Array()
var _seepage:=false
var trace_frame:=false
# Optional profiling: tile selection+pack incl. upload / upload / bytes /
# pages / water texture update / water bytes. CPU work in microseconds.
var trace:=PackedInt64Array([0,0,0,0,0,0])
var _last_water:=Vector2.INF

func _texture(bytes:PackedByteArray,n:int,format:Image.Format,mips:=false) -> ImageTexture:
	var im:=Image.create_from_data(n,n,false,format,bytes)
	if mips:im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

func _lane_textures(n:int)->Texture2DArray:
	# Two coordinate systems in one binding. The first is a close survey
	# of the drift park, the other planes are world-relative haul routes.
	var data:Array[Image]=[]
	if n==4096:
		var len_px:=n*n
		var strength:=Grid.unpack("ribbon",len_px*2)
		low_clearance=preload("res://scripts/roam/echo_trail.gd").imprint(strength,n,field.colour)
		data.append(Image.create_from_data(n,n,false,Image.FORMAT_R8,Grid.unpack("rubber",len_px)))
		for i in 2:
			data.append(Image.create_from_data(n,n,false,Image.FORMAT_R8,strength.slice(i*len_px,(i+1)*len_px)))
		for page in data:page.generate_mipmaps()
	else:
		var black:=Image.create(1,1,false,Image.FORMAT_R8)
		black.fill(Color.BLACK)
		data.assign([black,black,black])
	var result:=Texture2DArray.new()
	if result.create_from_images(data)!=OK:push_error("Valley road surface failed to load")
	return result

func prime_tiles(measure:=false) -> void:
	if not RenderProfile.forward() or DisplayServer.get_name()=="headless":return
	if RenderProfile.option("ruts","cpu" if RenderProfile.matched() else "compute")=="cpu":return
	rd_tiles=RutAtlas.new()
	rd_tiles.prepare(measure)

func _exit_tree() -> void:
	if rd_tiles:rd_tiles.close()

func bind_tracks(material:ShaderMaterial) -> void:
	if not track_receivers.has(material):track_receivers.append(material)
	material.set_shader_parameter("tracks",gpu)

func _image_tiles() -> void:
	# Keep the exact Compatibility path if either format or allocation fails.
	# Invalidate the rotating window too, including unloaded network pages.
	atlas=Image.create(SIDE,SIDE,false,Image.FORMAT_RGBAH)
	stamps=Image.create(SIDE,SIDE,false,Image.FORMAT_RGBA8)
	stamp_gpu=ImageTexture.create_from_image(stamps)
	gpu=ImageTexture.create_from_image(atlas)
	if rd_tiles:
		_textures.tracks=gpu
		for mat in track_receivers:mat.set_shader_parameter("tracks",gpu)
		ground.set_shader_parameter("tread_uv",stamp_gpu)
		rd_tiles.close()
		rd_tiles=null
		visible_tiles.clear()
		atlas_center=Vector2i(99999,99999)
		data_rev=-1

func bind_bounce(material: ShaderMaterial) -> void:
	if not _textures.has("diffuse_field"):return
	material.set_shader_parameter("diffuse_field",_textures.diffuse_field)
	material.set_shader_parameter("local_fill",1.)
	if _textures.has("yard_field"):
		material.set_shader_parameter("yard_field",_textures.yard_field)
		material.set_shader_parameter("yard_enabled",true)

func build(grid:Grid, quality:String) -> void:
	field=grid
	receivers.assign([ground,water])
	contacts.resize(4)
	name="BlackstoneTerrain"
	ground.shader=load("res://scripts/roam/land.gdshader")
	water.shader=load("res://scripts/roam/water.gdshader")
	blank=Image.create(Ruts.SIZE,Ruts.SIZE,false,Image.FORMAT_RGBAH)
	blank_stamp=Image.create(Ruts.SIZE,Ruts.SIZE,false,Image.FORMAT_RGBA8)
	track_receivers.assign([ground,water])
	if rd_tiles and rd_tiles.ready:
		gpu=rd_tiles.relief
		stamp_gpu=rd_tiles.tread
	else:_image_tiles()
	_wake=ImageTexture.create_from_image(Image.create(WaterField.N,WaterField.N,false,Image.FORMAT_RGBAF))
	for shader in [ground,water]:shader.set_shader_parameter("tide",_wake)
	var n:=field.size
	var ids:=Image.create_from_data(n,n,false,Image.FORMAT_RGBA8,field.strata)
	ids.convert(Image.FORMAT_RG8)
	ground.set_shader_parameter("sediment",ImageTexture.create_from_image(ids))
	_textures.massif=_texture(Grid.unpack("massif",16777216),2048,Image.FORMAT_RGBA8)
	ground.set_shader_parameter("arete",_texture(Grid.unpack("arete",16777216),2048,Image.FORMAT_RGBA8,true))
	if n==4096:
		_textures.habitat=_texture(Grid.unpack("habitat",4194304),1024,Image.FORMAT_RGBA8,true)
		_water_extent=Grid.unpack("inlets",WATER_STRIDE*WATER_STRIDE*4).to_int32_array()
		_textures.history_map=_texture(Grid.unpack("survey",n*n*4),n,Image.FORMAT_RGBA8,true)
		var irradiance:=Grid.unpack("irradiance",1024*1024*4)
		if irradiance.size()==4194304:
			_textures.diffuse_field=_texture(irradiance,1024,Image.FORMAT_RGBA8,true)
			_textures.local_fill=1.0
			if RenderProfile.forward() and not RenderProfile.matched() and RenderProfile.enabled("transport",true):
				var depot:=Grid.unpack("nearfield",1024*1024*4)
				if depot.size()==4194304:
					_textures.yard_field=_texture(depot,1024,Image.FORMAT_RGBA8)
					_textures.yard_enabled=true
	else:
		var flat:=Image.create(1,1,false,Image.FORMAT_RGBA8)
		flat.fill(Color8(0,0,128,0))
		_textures.history_map=ImageTexture.create_from_image(flat)
		_textures.habitat=_textures.history_map
	ground.set_shader_parameter("passage",_lane_textures(n))
	_textures.relief_map=_texture(field.visible_bed(),n,Image.FORMAT_RF)
	_textures.cover_map=_texture(field.splat,n,Image.FORMAT_RGBA8,true)
	_textures.colour_map=_texture(field.colour,n,Image.FORMAT_RGBA8,true)
	_textures.folds=_texture(Grid.unpack("strata",4194304),1024,Image.FORMAT_RGBA8,true)
	_textures.grains=_texture(Grid.unpack("grains",4194304),1024,Image.FORMAT_RGBA8,true)
	_textures.tracks=gpu
	ground.set_shader_parameter("tread_uv",stamp_gpu)
	_textures.grid_uv=Vector3((field.origin_offset.x+.5)/n,(field.origin_offset.y+.5)/n,field.inv_spacing/n)
	_textures.rut_width=EXTENT
	for material in [ground,water]:
		for key in _textures:material.set_shader_parameter(key,_textures[key])
	water.set_shader_parameter("breeze",_texture(Grid.unpack("breeze",4194304),1024,Image.FORMAT_RGBA8,true))
	var horizon:=Image.create_from_data(256,4096,false,Image.FORMAT_RGBA8,Grid.unpack("watershed",256*4096*4))
	water.set_shader_parameter("sundome",library.daylight())
	water.set_shader_parameter("vista",ImageTexture.create_from_image(horizon))
	water.render_priority=WATER_ORDER
	configure(quality)

func configure(quality:String) -> void:
	volumes.bind(water,quality)
	if RenderProfile.forward():
		# Use the exact same surveyed textures as the transparent water and
		# the player paint. Only a damp, uncovered film can receive this.
		var film:=not RenderProfile.matched() and RenderProfile.enabled("film",true)
		if film:
			volumes.bind(ground,quality)
			ground.set_shader_parameter("vista",water.get_shader_parameter("vista"))
			ground.set_shader_parameter("sundome",library.daylight())
		ground.set_shader_parameter("wet_lobe",1. if film and quality in ["high","cinematic"] else 0.)
		var detail:=not RenderProfile.matched() and RenderProfile.enabled("detail",true)
		ground.set_shader_parameter("bed_response",1. if detail else 0.)
		water.set_shader_parameter("bent_ray",not RenderProfile.matched() and RenderProfile.enabled("water",true))
	var tier:=maxi(0,["low","medium","high","cinematic"].find(quality))
	if library.library(quality):library.bind(ground)
	else:push_error("Unable to load ground materials")
	ground.set_shader_parameter("grade",tier)
	water.set_shader_parameter("grade",tier)
	var radius:int=RADII[tier]
	if radius==_resolution:return
	_resolution=radius
	_last_water=Vector2.INF
	for n in terrain_rings+water_rings:n.queue_free()
	terrain_rings.clear()
	water_rings.clear()
	_water_bounds.clear()
	_dry_hole.clear()
	_rings.clear()
	_add_rings(radius,tier,false)
	if internal_views:_add_rings(MIRROR_RADIUS,tier,true)
	for material in [ground,water]:material.set_shader_parameter("radius",float(radius))

func _add_rings(radius:int,tier:int,mirror:bool):
	# The physical surface is bilinear over 10 cm samples. Subdivide only
	# the two innermost contact rings to show the same surface on compound
	# slopes, where a single triangle diagonal can visibly bridge a rut.
	var first:=0 if mirror else -maxi(0,tier-1)
	var pitch:=Ruts.STEP*pow(2.,first)
	var index:=first
	while pitch*radius<23600.:
		# Give the outer ridges and bridge landings two samples across the
		# former grid cell. At the join, expand one ring with the original
		# inner hole so there is no pitch mismatch or disconnected strip.
		var split:=not mirror and index>=6
		var expand:=tier>=2 and split
		var side:=radius*(2 if expand else 1)
		var inner:=radius/2 if index==6 and expand else side/2 if index>first else 0
		var key:=Vector3i(side,inner,int(split))
		if not _rings.has(key):
			var pieces:Dictionary={}
			for bounds:Rect2i in _extents(side,inner,split):
				pieces[bounds]=_mesh(bounds,0 if split else inner)
			_rings[key]=pieces
		for liquid in 2:
			if pitch*side>(8700. if liquid else 23600.):continue
			for bounds:Rect2i in _rings[key]:
				var layer:=MeshInstance3D.new()
				if internal_views:layer.layers=MIRROR_MASK if mirror else DRIVER_MASK
				layer.name=("Water" if liquid else "Land")+str(index-first)+"_"+str(get_child_count())
				layer.mesh=_rings[key][bounds]
				layer.material_override=water if liquid else ground
				layer.scale=Vector3(pitch,1.,pitch)
				layer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				# Snap can displace an outer corner by up to two cells.
				layer.custom_aabb=AABB(Vector3(bounds.position.x-2.,-128.,bounds.position.y-2.),
					Vector3(bounds.size.x+4.,740. if liquid else 2900.,bounds.size.y+4.))
				if liquid:
					water_rings.append(layer)
					var box:=Rect2(Vector2(bounds.position)*pitch,Vector2(bounds.size)*pitch)
					_water_bounds.append(box.grow(2.7+pitch*2.15))
					_dry_hole.append(inner*pitch-2.7-pitch*2.15 if not split else 0.)
				else:terrain_rings.append(layer)
				add_child(layer)
		pitch*=2.
		index+=1

# Only the outer rings carry enough triangles to repay additional draw calls.
# Rectangular strips share their integer boundaries. Frustum selection happens
# per camera so that large cuts behind us are also visible in the mirrors.
static func _extents(n:int,h:int,split:bool) -> Array:
	if not split:return [Rect2i(-n,-n,2*n,2*n)]
	var pieces:=[]
	for d in [-n,h]:
		for z in [-n,0]:pieces.append(Rect2i(d,z,n-h,n))
		for x in [-h,0]:pieces.append(Rect2i(x,d,h,n-h))
	return pieces

static func _mesh(box:Rect2i,hole:int) -> ArrayMesh:
	var vertices:=PackedVector3Array()
	var index:=PackedInt32Array()
	var stride:=box.size.x+1
	vertices.resize(stride*(box.size.y+1))
	for z in range(box.position.y,box.end.y+1):
		for x in range(box.position.x,box.end.x+1):
			var k:=(z-box.position.y)*stride+x-box.position.x
			vertices[k]=Vector3(x,0.,z)
	# A complete row is wider than the post-transform cache. Walk narrow
	# strips so adjacent quads reuse all five displaced height samples.
	# Keep the winding, diagonal, shared vertices and every ring seam intact.
	const STRIP:=10
	for left in range(box.position.x,box.end.x,STRIP):
		var right:=mini(left+STRIP,box.end.x)
		for z in range(box.position.y,box.end.y):
			var row:=(z-box.position.y)*stride-box.position.x
			for x in range(left,right):
				if x>=-hole and x<hole and z>=-hole and z<hole:continue
				var k:=row+x
				index.push_back(k)
				index.push_back(k+1)
				index.push_back(k+stride)
				index.push_back(k+1)
				index.push_back(k+stride+1)
				index.push_back(k+stride)
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_INDEX]=index
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

# Copy only touched 32x32 blocks. R holds signed metres as binary16.
# Small tread lips no longer disappear within an 8-bit height step.
# G/B/A carry compaction, loose grains and water displaced to the surface.
func _page_image(page:Ruts.Page,now:float,need_print:bool) -> Array:
	var a:=page.a
	var pixels:=blank.get_data()
	var marks:=PackedByteArray()
	if need_print:marks.resize(Ruts.SIZE*Ruts.SIZE*4)
	for k in page.ink:
		var b:=k/Ruts.FIELDS*4
		var h:=b*2
		pixels.encode_half(h,Ruts.relief(a,k,now))
		pixels.encode_half(h+2,a[k+Ruts.PACK])
		pixels.encode_half(h+4,a[k+Ruts.LOOSE])
		pixels.encode_half(h+6,minf(1.,a[k+Ruts.WET]+a[k+Ruts.FLUX]*.35))
		if need_print and a[k+Ruts.PRINT]>.0:
			marks[b]=roundi(255.*a[k+Ruts.AXIS])
			marks[b+1]=roundi(255.*a[k+Ruts.COS])
			marks[b+2]=roundi(255.*a[k+Ruts.SIN])
			marks[b+3]=roundi(255.*a[k+Ruts.PRINT])
	var relief:=Image.create_from_data(Ruts.SIZE,Ruts.SIZE,false,Image.FORMAT_RGBAH,pixels)
	var info:=Image.create_from_data(Ruts.SIZE,Ruts.SIZE,false,Image.FORMAT_RGBA8,marks) if need_print else null
	return [relief,info]

class Print:
	var revision:=-1
	var relax_at:=0.

func _update_tiles(center:Vector2,now:float) -> void:
	if rd_tiles and not rd_tiles.ready:_image_tiles()
	var anchor:=Vector2i((center/PAGE_M).floor())
	var r:=field.ruts
	var reset:=_generation!=r.generation
	var update:=reset or anchor!=atlas_center
	if not update and r.edited==data_rev and now<next_relax:return
	var changed:=false
	var printed:=false
	var region:=Rect2i(Vector2i.ZERO,blank.get_size())
	if reset:
		_generation=r.generation
		if rd_tiles:
			for id:Vector2i in visible_tiles:
				rd_tiles.put(Vector2i(posmod(id.x,TILES),posmod(id.y,TILES))*Ruts.SIZE)
		else:
			atlas.fill(Color(0.,0.,0.,0.))
			stamps.fill(Color(0.,0.,0.,0.))
		visible_tiles.clear()
		changed=true
		printed=true
	if update:
		atlas_center=anchor
		for id:Vector2i in visible_tiles.keys():
			var d:=id-anchor
			if d.x< -8 or d.x>=8 or d.y< -8 or d.y>=8:
				var pos:=Vector2i(posmod(id.x,TILES),posmod(id.y,TILES))*Ruts.SIZE
				if rd_tiles:rd_tiles.put(pos)
				else:
					atlas.blit_rect(blank,region,pos)
					stamps.blit_rect(blank_stamp,region,pos)
				visible_tiles.erase(id)
				changed=true
				printed=true
		# The atlas wraps by absolute tile coordinate. Interior pages stay
		# in place when the car crosses a 3.2 m boundary.
		if not r.hot.is_empty() or not r.cold.is_empty():
			for z in range(-8,8):
				for x in range(-8,8):
					var id:=anchor+Vector2i(x,z)
					if not visible_tiles.has(id) and (r.hot.has(id) or r.cold.has(id)):
						visible_tiles[id]=Print.new()
	if r.edited!=data_rev:
		for id:Vector2i in r.received:
			var d:=id-anchor
			if d.x>=-8 and d.x<8 and d.y>=-8 and d.y<8 and not visible_tiles.has(id):
				visible_tiles[id]=Print.new()
		r.received.clear()
		for z in range(-1,2):
			for x in range(-1,2):
				var id:=anchor+Vector2i(x,z)
				if r.hot.has(id) and not visible_tiles.has(id):visible_tiles[id]=Print.new()
		data_rev=r.edited
	# Changes under a wheel are immediate. Retire a bounded number of
	# settling sidewalls per frame; hard treads never have to be reprinted.
	next_relax=INF
	var budget:=3
	var damp:=false
	for id:Vector2i in visible_tiles:
		var page:=r.page_at(id)
		if not page:continue
		if page.seepage:damp=true
		var record:Print=visible_tiles[id]
		var dirty:=page.revision!=record.revision
		if not dirty:
			if record.relax_at>now or budget<=0:
				next_relax=minf(next_relax,record.relax_at)
				continue
			budget-=1
		var position_px:=Vector2i(posmod(id.x,TILES),posmod(id.y,TILES))*Ruts.SIZE
		if trace_frame:trace[3]+=1
		if rd_tiles:rd_tiles.put(position_px,page)
		else:
			var image:=_page_image(page,now,dirty)
			atlas.blit_rect(image[0],region,position_px)
			if dirty:
				stamps.blit_rect(image[1],region,position_px)
				printed=true
		record.revision=page.revision
		var age:=now-page.last_write
		record.relax_at=now+.16 if age<.87 else now+.46 if age<3.6 else INF
		next_relax=minf(next_relax,record.relax_at)
		changed=true
	if damp!=_seepage:
		_last_water=Vector2.INF
		_seepage=damp
	var start := Time.get_ticks_usec() if trace_frame else 0
	if rd_tiles:
		var sent:=rd_tiles.publish(now)
		if trace_frame:
			trace[1]=Time.get_ticks_usec()-start
			trace[2]=sent
		return
	if changed:(gpu as ImageTexture).update(atlas)
	if printed:(stamp_gpu as ImageTexture).update(stamps)
	if trace_frame:
		trace[1]=Time.get_ticks_usec()-start
		trace[2]=SIDE*SIDE*((8 if changed else 0)+(4 if printed else 0))

# Integer prefix sums, one bit of coverage per eight metres. Count any
# intersected square on the outside, only fully contained ones on the inside.
# Leave a pitch for snapping, a pitch for collapse and one metre for the
# bilinear water footprint. Never cull or approximate physical contacts here.
const WATER_COUNT:=512
const WATER_STRIDE:=WATER_COUNT+1

func _wet(a:Vector2,b:Vector2,outer:bool) -> int:
	a*=.125
	b*=.125
	var left:=clampi(floori(a.x) if outer else ceili(a.x),0,WATER_COUNT)
	var top:=clampi(floori(a.y) if outer else ceili(a.y),0,WATER_COUNT)
	var right:=clampi(ceili(b.x) if outer else floori(b.x),left,WATER_COUNT)
	var bottom:=clampi(ceili(b.y) if outer else floori(b.y),top,WATER_COUNT)
	top*=WATER_STRIDE
	bottom*=WATER_STRIDE
	return _water_extent[top+left]+_water_extent[bottom+right]-_water_extent[top+right]-_water_extent[bottom+left]

func _water_window(p:Vector2):
	if _water_extent.is_empty() or p.distance_squared_to(_last_water)<2.25:return
	_last_water=p
	var center:=p+field.origin_offset
	for i in water_rings.size():
		var box:=_water_bounds[i]
		var n:=_wet(center+box.position,center+box.end,true)
		var any_water:=n>0
		if any_water and _dry_hole[i]>.0:
			var hole:=Vector2.ONE*_dry_hole[i]
			any_water=n>_wet(center-hole,center+hole,false)
		if _seepage and water_rings[i].scale.x<=.81 and _dry_hole[i]<EXTENT*.42:any_water=true
		if water_rings[i].visible!=any_water:water_rings[i].visible=any_water

# Let a cold driver compile water on the loading frame even for dry starts.
func prime_pass():
	for layer in water_rings:layer.show()
	_last_water=Vector2.INF

func follow(car) -> void:
	var p:=Vector2(car.pos.x,car.pos.z)
	position=Vector3(p.x,0.,p.y)
	var trace_start:=0
	if trace_frame:
		trace.fill(0)
		trace_start=Time.get_ticks_usec()
	_update_tiles(p,field.seconds)
	if trace_frame:trace[0]=Time.get_ticks_usec()-trace_start
	_water_window(p)
	var basin:WaterField=field.water_field
	if basin and basin.revision!=_wake_revision:
		_wake_revision=basin.revision
		if basin.active:
			if trace_frame:trace_start=Time.get_ticks_usec()
			_wake.update(Image.create_from_data(basin.N,basin.N,false,Image.FORMAT_RGBAF,basin.pixels.to_byte_array()))
			if trace_frame:
				trace[4]=Time.get_ticks_usec()-trace_start
				trace[5]=basin.N*basin.N*16
		var origin:=Vector2(basin.start)*basin.PITCH
		var grid:=Vector4(origin.x,origin.y,1./basin.PITCH,basin.N if basin.active else 0)
		for material in [ground,water]:material.set_shader_parameter("tide_rect",grid)
	for material in [ground,water]:material.set_shader_parameter("focus",p)
	var centre:=Vector4(p.x,p.y,car.ride_y,car.clearance)
	var axes:=Vector4(car.forward.x,car.forward.z,car.spec.body.W*.5,car.spec.body.L*.5)
	var tilt:=Vector4(car.g_roll,car.g_pitch,sin(car.steer),cos(car.steer))
	for wheel in car.wheels:
		# Use the finished pose. The sampled contact is from the start of
		# this physics step and can trail the wheel by a metre at speed.
		var gap:float=car.ride_y-wheel.x*car.g_roll-wheel.z*car.g_pitch-wheel.patch.height
		var occlusion:float=1.-smoothstep(.096,.35,gap)
		contacts[wheel.index]=Vector4(wheel.x,wheel.z,wheel.width,occlusion)
	for shader in receivers:
		shader.set_shader_parameter("shadow_centre",centre)
		shader.set_shader_parameter("shadow_axes",axes)
		shader.set_shader_parameter("shadow_pitch",tilt)
		shader.set_shader_parameter("heels",contacts)
	water.set_shader_parameter("sim_time",field.seconds)