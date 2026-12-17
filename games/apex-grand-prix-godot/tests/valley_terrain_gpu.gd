extends SceneTree
## GPU integration regression. Run with a real renderer, not --headless.
## Checks both GPU uploads and the simulation under each rendering quality.
const Terrain=preload("res://scripts/roam/terrain.gd")
const Ruts=preload("res://scripts/roam/ruts.gd")
const Actions=preload("res://tests/valley_manoeuvres.gd")
const Drive=preload("res://scripts/roam/drive.gd")
const Map=preload("res://scripts/roam/blackstone.gd")
const DT=1./60.
var g:=Map.new()
var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
var checks:=0
var issues:=0

func check(ok:bool,subject:String)->void:
	checks+=1
	if not ok:
		issues+=1
		push_error(subject)

func depart(point:Vector3)->Drive:
	var store:=NativeProfile.new(catalog)
	store.path="user://valley-mobility-lab/save-%d.json"%checks
	DirAccess.make_dir_recursive_absolute(store.path.get_base_dir())
	var career:=NativeCareer.new(catalog,store.data)
	g.ruts=Map.RutField.new()
	g.seconds=0.
	var sim:=Drive.new()
	check(sim.start_profile(g,store,career,"aurora",point),"Activate a baseline Aurora")
	return sim

var view:=Terrain.new()
var lens:=Camera3D.new()
var trajectory:=PackedFloat32Array()

func _initialize():
	call_deferred("begin")

func verify_atlas(tier:String,slot:int):
	# A fresh mapping at this time must reproduce every changed texel, even
	# those straddling a negative world coordinate or a toroidal page break.
	var heights:=view.gpu.get_image()
	var stamps:=view.stamp_gpu.get_image()
	if heights==null or stamps==null:
		check(false, "GPU readback unavailable")
		return
	var count:=0
	var marked:=0
	var depth:=0.
	var error:=0.
	var print_error:=0.
	var pack_error:=.0
	for key:Vector2i in view.visible_tiles:
		var page=g.ruts.page_at(key)
		var corner:=Vector2i(posmod(key.x,16),posmod(key.y,16))*Ruts.SIZE
		var field=page.a
		for k in page.ink:
			var idx:int=k/Ruts.FIELDS
			var loc:=corner+Vector2i(idx%32,idx/32)
			var pixel:=heights.get_pixelv(loc)
			var h:=Ruts.relief(field,k,g.seconds)
			depth=maxf(depth,-h)
			error=maxf(error,absf(pixel.r-h))
			pack_error=maxf(pack_error,absf(pixel.g-field[k+Ruts.PACK]))
			pack_error=maxf(pack_error,absf(pixel.b-field[k+Ruts.LOOSE]))
			var wet:=minf(1.,field[k+Ruts.WET]+.35*field[k+Ruts.FLUX])
			pack_error=maxf(pack_error,absf(pixel.a-wet))
			count+=1
			if field[k+Ruts.PRINT]>.0:
				marked+=1
				print_error=maxf(print_error,absf(stamps.get_pixelv(loc).a-field[k+Ruts.PRINT]))
	print("%s %d: cells %d marked %d depth %.3f m upload error %.5f mm pack %.6f tread %.6f"%[
		tier,slot,count,marked,depth,error*1000.,pack_error,print_error])
	check(count>250 and marked>45 and depth>.11,"Deep, marked contact on "+tier)
	check(error<.00023,"Signed relief retains sub-millimetre accuracy")
	check(pack_error<.00055 and print_error<.002,"Packing, disturbance, water and orientation alpha uploaded")

func run(tier:String):
	var trial:=Actions.Marsh.new()
	var sim:=depart(trial.departure())
	var car=sim.player
	view.configure(tier)
	await process_frame
	var sample:=PackedFloat32Array()
	for step in 480:
		sim.step(DT,trial.controls(car))
		view.follow(car)
		sample.append_array(PackedFloat32Array([car.pos.x,car.pos.z,car.yaw,car.ride_y,car.speed,car.belly]))
		for w in car.wheels:
			sample.append_array(PackedFloat32Array([w.load_n,w.patch.rut,w.patch.dh,w.patch.packed,w.slip_speed]))
		if step%29==0:
			var focus:Vector3=car.pos
			focus.y=car.ride_y
			lens.look_at_from_position(focus+Vector3(1.,1.35,2.4),focus)
			await process_frame
		if step in [260,450]:
			var p:=Vector2(car.pos.x,car.pos.z)
			# Move the atlas away by one full period. No clock change.
			view._update_tiles(p+Vector2(1.,-1.)*Terrain.EXTENT,g.seconds)
			await process_frame
			check(view.visible_tiles.is_empty() and view.gpu.get_image().get_used_rect().size==Vector2i.ZERO,
				"No stale cells after leaving the tract")
			view._update_tiles(p,g.seconds)
			await process_frame
			verify_atlas(tier,step)
	if trajectory.is_empty():trajectory=sample
	check(sample==trajectory,"Identical physical trajectory on "+tier)
	view._update_tiles(Vector2.ZERO,g.seconds)
	await process_frame


# Rasterise the production meshes and snapping function as a flat black mask.
# Any exposed white background is an actual gap, independent of material,
# shading, terrain slope, camera shake or post-processing.
func seams():
	var probe:=ShaderMaterial.new()
	probe.shader=Shader.new()
	probe.shader.code="""shader_type spatial;
render_mode world_vertex_coords, unshaded, fog_disabled;
#include "res://scripts/roam/grid.gdshaderinc"
void vertex(){
	float cell=MODEL_MATRIX[0][0];
	vec2 p=clip_grid((VERTEX.xz-focus)/cell,cell,false);
	VERTEX=vec3(p.x,0.,p.y);
}
void fragment(){ ALBEDO=vec3(0.); }
"""
	var sky:=Environment.new()
	sky.background_mode=Environment.BG_COLOR
	sky.background_color=Color.WHITE
	lens.environment=sky
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.rotation_degrees=Vector3(-90.,0.,0.)
	lens.far=3200.
	root.msaa_3d=Viewport.MSAA_DISABLED
	var tier:=0
	for name in ["low","medium","high","cinematic"]:
		view.configure(name)
		var radius:int=Terrain.RADII[tier]
		var first:=Ruts.STEP*pow(2.,-maxi(0,tier-1))
		for ring in view.water_rings:ring.hide()
		for ring in view.terrain_rings:ring.material_override=probe
		probe.set_shader_parameter("grade",tier)
		probe.set_shader_parameter("radius",float(radius))
		var frames:=0
		var worst:=0
		for n in 14:
			for anchor in [Vector2(-1191.,-9.5),Vector2(-1982.,1985.),Vector2(1464.,-1259.),Vector2(-.5,.4)]:
				var p:Vector2=anchor+Vector2(n*.155+(n%2)*.003,n*.21)
				view.position=Vector3(p.x,0.,p.y)
				probe.set_shader_parameter("focus",p)
				lens.position=view.position+Vector3.UP*1234.
				lens.size=radius*first*(2.44 if n<9 else 4.9 if n<12 else 10.)
				await process_frame
				await RenderingServer.frame_post_draw
				var img:=root.get_texture().get_image()
				img.convert(Image.FORMAT_L8)
				var gaps:=img.get_data().count(255)
				worst=maxi(worst,gaps)
				if gaps>0:frames+=1
		print(name," uncovered frames ",frames,"/56; peak ",worst," pixels")
		check(worst==0,"Continuous grid at signed and distant coordinates "+name)
		tier+=1

func begin():
	root.unfocusable=true
	root.size=Vector2i(640,360)
	root.position=Vector2i(-2000,-1900)
	if DisplayServer.get_name()=="headless" or not g.open():
		push_error("Requires a working GPU and Blackstone assets")
		quit(1)
		return
	root.add_child(lens)
	lens.near=.04
	lens.far=11000.
	root.add_child(view)
	view.build(g,"low")
	for tier in ["low","medium","high","cinematic"]:
		await run(tier)
	await seams()
	print("Terrain upload and quality: %d checks, %d failed (%d motion samples)"%[checks,issues,trajectory.size()])
	quit(0 if issues==0 else 1)
