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
		await process_frame
		sim.open(Rig.new(),car_spec,Vector3.ZERO)
		grime=Grime.new()
		grime.attach(rig,panes,cabin,Grime.texture(),sim.player.film,c)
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
