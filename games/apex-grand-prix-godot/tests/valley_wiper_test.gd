extends SceneTree
## The centre of the braking sight line must be reached by real blade travel.
## Probe a fan of rays from the authored eye for each player vehicle.
const Drive=preload("res://scripts/roam/drive.gd")
const Rig=preload("res://tests/valley_range.gd")
var cars:Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json")).cars
const DT:=1./60.
const Rigging=preload("res://scripts/presentation/vehicle_geometry.gd")
const Native=preload("res://assets/native_assets.gd")
const CarGlass=preload("res://scripts/presentation/vehicle_glazing.gd")
var sim:=Drive.new()
var body
var rig:Dictionary
const Grime=preload("res://scripts/roam/grime.gd")
const Terrain=preload("res://scripts/roam/terrain.gd")
const Cabin=preload("res://scripts/presentation/cockpit_presentation.gd")
var grime:=Grime.new()
var cabin
var bad=0
var checks=0

func expect(ok:bool,what:String):
	checks+=1
	if not ok:
		push_error(what)
		bad+=1

func _initialize():
	call_deferred("_main")

# A CPU copy of the clean sectors alone cannot catch world-space texture
# drift. Render just the panes against a solid colour, then move the car AND
# eye between two coating updates. Only rasterisation rounding may change.
func _check_projection(id:String,eye:Vector3,panes:Array,film)->void:
	const MASK=1<<17
	var saved={}
	for part:MeshInstance3D in rig.model.find_children("*","MeshInstance3D",true,false):
		if not part.is_visible_in_tree() or not part.mesh:continue
		for i in part.mesh.get_surface_count():
			var material=part.get_active_material(i)
			if material is ShaderMaterial and material in panes:
				saved[part]=part.layers
				part.layers=MASK
				break
	var viewport=SubViewport.new()
	viewport.size=Vector2i(640,360)
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var camera=Camera3D.new()
	camera.near=.04
	camera.fov=52.
	camera.cull_mask=MASK
	camera.environment=Environment.new()
	camera.environment.background_mode=Environment.BG_COLOR
	camera.environment.background_color=Color(.84,.86,.90)
	viewport.add_child(camera)
	CarGlass.set_cabin(panes,true)
	grime.wipers.drive(.61)
	grime.apply(film)
	grime.wipers.drive(0.)
	grime.apply(film)
	var rest=body.transform
	var view=Transform3D(Basis(Vector3.UP,PI),eye)
	camera.global_transform=rig.model.global_transform*view
	await process_frame
	await RenderingServer.frame_post_draw
	var first=viewport.get_texture().get_image()
	body.transform=Transform3D(Basis(Vector3.UP,.055),Vector3(.013,0,.026))*rest
	camera.global_transform=rig.model.global_transform*view
	await process_frame
	await RenderingServer.frame_post_draw
	var second=viewport.get_texture().get_image()
	var error:=0.
	var low:=1.
	var high:=0.
	for y in range(0,360,4):
		for x in range(0,640,4):
			var value=first.get_pixel(x,y).r
			low=minf(low,value)
			high=maxf(high,value)
			error+=absf(value-second.get_pixel(x,y).r)
	expect(high-low>.10 and error/(160*90)<.003,id+" visible film remains on the pane during turn")
	body.transform=rest
	for part in saved:part.layers=saved[part]
	CarGlass.set_cabin(panes,false)
	viewport.queue_free()

func _main():
	for car_spec in cars:
		var c=car_spec.id
		body=load("res://assets/cars/%s-player.glb"%c).instantiate()
		root.add_child(body)
		Native.apply_source_visibility(body)
		if c in ["nord","veloce","tempest"]:load("res://scripts/presentation/"+c+"_body.gd").install(body,false)
		rig=Rigging.bind(body,car_spec)
		Native.finish_wheels(body,c)
		cabin=Cabin.new()
		root.add_child(cabin)
		var panes=CarGlass.apply(body)
		cabin.setup(rig.model,car_spec)
		for window in cabin.window_surfaces:panes.append(window.material)
		await process_frame
		sim.open(Rig.new(),car_spec,Vector3.ZERO)
		# The circuit path has no film or valley view to drive the blades.
		var dry=cabin.fit_wipers(c,rig.model,panes)
		expect(dry!=null and dry.wash==null,c+" dry motor, no film allocation")
		if not dry:continue
		for source in dry.sources:expect(not source.node.visible,c+" decorative arm hidden")
		cabin.activate("wipers_switch")
		for speed in [1,2]:
			var peak=0.
			for i in (84 if speed==1 else 54):
				cabin.tick(sim.player,DT,false)
				peak=maxf(peak,dry.controls.x)
			expect(peak==1. and dry.controls.x==0.,c+" full stroke at speed "+str(speed))
			if speed==1:cabin.activate("wipers_switch")
		for i in 12:cabin.tick(sim.player,DT,false)
		var paused=dry.controls
		cabin.tick(sim.player,.1,true,true)
		expect(paused==dry.controls and paused.x>.2,c+" pause mid stroke")
		cabin.activate("wipers_switch")
		cabin.tick(sim.player,DT,true)
		expect(dry.controls.x>0. and dry.controls.x<paused.x,c+" switch off returns smoothly")
		for i in 48:cabin.tick(sim.player,DT,true)
		expect(dry.controls==Vector2.ZERO and cabin.wiper_phase==0.,c+" motors parked")
		grime=Grime.new()
		grime.attach(rig,panes,cabin,Grime.texture(),sim.player.film,c)
		expect(grime.wipers==dry and dry.wash!=null and body.find_children("*BladeRig*","",true,false).size()==1,c+" same geometry with film")
		for mat in grime.overlays:
			expect(mat.render_priority<Terrain.WATER_ORDER,c+" dirt stays below waterline")
		var tool=grime.wipers
		var anchors=tool.joints
		var off=0
		var clash=0
		var b=car_spec.cockpit.eye
		var eye=Vector3(b.x,b.y,b.z)
		var fronts=[]
		var cp=0
		var gg=0
		var gates=0
		var cpt=0
		for pane in body.find_children("*","MeshInstance3D",true,false):
			if not pane.mesh or not pane.is_visible_in_tree():continue
			for i in pane.mesh.get_surface_count():
				if not pane.get_active_material(i) is ShaderMaterial or pane.get_active_material(i) not in panes:continue
				var relative=Rigging._relative(pane,body)
				var a=pane.mesh.surface_get_arrays(i)
				var r=a[Mesh.ARRAY_INDEX]
				if r==null:r=range(a[0].size())
				for k in range(0,r.size(),3):
					var tri=[relative*a[0][r[k]],relative*a[0][r[k+1]],relative*a[0][r[k+2]]]
					if maxf(tri[0].z,maxf(tri[1].z,tri[2].z))>.25:fronts.append(tri)
		for i in anchors.size():
			var joint=anchors[i]
			var drive=tool.rails[i]
			for l in range(101):
				var angle=lerpf(joint.z,joint.w,l/100.)
				var end=tool.reach(drive,angle)
				for k in range(21):
					var d=end-lerpf(drive.y-.068,0.,k/20.)
					var sample=Vector2(joint.x-cos(angle)*d,joint.y+sin(angle)*d)
					var origin=tool.origin+Vector3.RIGHT*sample.x+tool.plane*sample.y
					# Intersect the actual screen, including the last mm below the header.
					var supported=false
					for polygon in fronts:
						var strike=Geometry3D.ray_intersects_triangle(origin+tool.outward*.32,-tool.outward,polygon[0],polygon[1],polygon[2])
						if strike!=null:
							supported=true
							break
					if not supported:off+=1
					if i==1:
						var x=joint.x-cos(angle)*d
						var y=joint.y+sin(angle)*d
						var link=tool.rails[0]
						var other=anchors[0]
						var ang=lerpf(other.z,other.w,l/100.)
						var delta=Vector2(x-other.x,y-other.y)
						var arm=Vector2(-cos(ang),sin(ang))
						var dist=(delta-arm*clampf(arm.dot(delta),0.,tool.reach(link,ang))).length()
						if dist<.016:clash+=1
		for y in range(-9,6):
			for x in range(-15,16):
				var v=Vector3(tan(deg_to_rad(x)),tan(deg_to_rad(y)),1)
				for tri in fronts:
					var f=Geometry3D.ray_intersects_triangle(eye,v,tri[0],tri[1],tri[2])
					if f==null:continue
					gg+=1
					var aim=abs(x)<=4 and abs(y+3)<=3
					if aim:cpt+=1
					for j in anchors.size():
						var model=anchors[j]
						var grid=tool.point(f)
						var q=Vector2(model.x-grid.x,grid.y-model.y)
						var arc=q.angle()
						var size=tool.reach(tool.rails[j],arc)
						var t=(arc-model.z)/(model.w-model.z)
						var r=q.length()-size
						if t>=0 and t<1 and r<0. and r>.068-tool.rails[j].y:
							gates+=1
							if aim:cp+=1
							break
					break
		print(c," sight ",cp,"/",cpt,"    ", gates,"/",gg," outside glass ",off," crossings ",clash)
		expect(anchors.size()==(1 if c=="pinnacle" else 2),c+" arm count")
		expect(off==0 and clash==0,c+" contact along the full stroke")
		expect(cp==cpt and cpt>48 and gates>.69*gg,c+" central coverage")
		var interior=rig.model.find_child("Cockpit",true,false)
		var sealed=true
		for surface in grime.faces:
			if interior and interior.is_ancestor_of(surface):sealed=false
			for i in surface.mesh.get_surface_count():
				var finish=surface.get_active_material(i)
				if finish is ShaderMaterial and finish in panes:sealed=false
		expect(sealed,c+" deposit confined to exterior, rollers and dedicated glass")
		expect(grime.coatings.count(grime.overlays[0])>7,c+" body surface groups")
		for i in range(1,5):expect(grime.coatings.count(grime.overlays[i])>1,c+" tyre and rim "+str(i))
		var film=sim.player.film
		film.screen=.66
		film.dew=.28
		grime.apply(film)
		expect(grime.active and tool.bands[70]>.99,c+" front glass unswept")
		if DisplayServer.get_name()!="headless":
			await _check_projection(c,eye,panes,film)
		cabin.activate("wipers_switch")
		for i in 86:
			cabin.tick(sim.player,DT,true)
			grime.apply(film)
		for j in anchors.size():expect(tool.bands[j*tool.BINS+120]<.05,c+" actual arm passes")
		cabin.activate("wipers_switch")
		cabin.activate("wipers_switch")
		film.droplets+=.68
		grime.apply(film)
		expect(tool.bands[120]<.05 and tool.bands[120+2*tool.BINS]>.28,c+" clear water leaves the old dirt off")
		expect(film.sweep_history[120]<.05,c+" wiped path retained with the car")
		var cleaned=tool.bands.duplicate()
		var parked=body.transform
		body.transform=Transform3D(Basis(Vector3.UP,1.51),Vector3(-1378.,26.,1820.))
		grime.apply(film)
		expect(cleaned==tool.bands,c+" changing heading never repaints the wiped path")
		body.transform=parked
		film.deposits+=.56
		grime.apply(film)
		expect(tool.bands[120]>.08,c+" fresh spray")

		await process_frame
		grime.show_coating(false)
		cabin.tick(sim.player,DT,false)
		await process_frame
		cabin.shutdown()
		cabin.queue_free()
		body.queue_free()
		await process_frame
	print("VALLEY GLASS ",checks," checks, ",bad," failures")
	quit(1 if bad else 0)
