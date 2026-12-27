extends RefCounted
## One AI driver can be present at a time. Keep a single prepared rig for
## each production model in this valley instance, outside the live roster.
const Geometry=preload("res://scripts/presentation/vehicle_geometry.gd")
const Samples=preload("res://scripts/presentation/vehicle_samples.gd")
const Shine=preload("res://scripts/roam/optics.gd")
var ready:Dictionary={}
var parked:Array[Node3D]=[]
var prepared:=false

func _bind(view,rig:Dictionary):
	Shine.bind(rig.landscape_finishes,view.terrain,view.camera.environment,view.quality_key)
	for finish in rig.landscape_finishes:
		if finish and Shine.FINISHES.values().has(finish.shader):
			view.city.lights.bind(finish)

func _store(view,id:String,index:int):
	var node:Node3D=view.car_nodes.pop_at(index)
	var rig:Dictionary=view.wheel_nodes.pop_at(index)
	for paint in rig.shell_paints:view.car_paints.erase(paint)
	node.hide()
	ready[id]=[node,rig]

func prepare(view):
	if prepared:return
	for spec in view.app.catalog.cars:
		# Use the same race geometry, batching and materials as a live car.
		# Nothing is registered with the simulation, audio or network.
		if spec.id=="traccia" or ready.has(spec.id):continue
		await view._loading_step("Готовим машины соперников",88.)
		var visual={"spec":spec,"is_player":false,"online_driver":false,
			"ghost":false,"paint_index":0,"style_index":0,"nid":0}
		view._append_car(visual,view.car_nodes.size())
		_bind(view,view.wheel_nodes.back())
		_store(view,spec.id,view.car_nodes.size()-1)
	prepared=true

func prime(view):
	if parked.is_empty():return
	# Forward+ draws parked meshes in two passes: opaque inside the
	# visibility range and transparent inside its 30 m fade band. Draw
	# both variants on the real viewport with the actual MSAA setting.
	# Only visual nodes move. Parking obstacles stay in their world cells.
	var camera:Camera3D=view.camera
	var saved:=camera.global_transform
	var poses:Array[Transform3D]=[]
	for car in parked:poses.append(car.global_transform)
	var eye:=Vector3(0.,2600.,0.)
	camera.global_transform=Transform3D(Basis.IDENTITY,eye)
	# Lakeside timber, concrete and service-area props use instanced
	# materials. A regular car mesh cannot warm their fade pipelines.
	var props:Dictionary={}
	for group in view.city.get_children():
		if group is MultiMeshInstance3D and group.visibility_range_end>0.:
			if not props.has(group.material_override):
				props[group.material_override]=[group,group.global_transform,group.get_aabb().get_center()]
	var entries:=ready.values()
	for i in entries.size():
		var node:Node3D=entries[i][0]
		node.global_position=eye+Vector3((i%5-2)*4.,(i/5-1)*3.5,-19.)
		node.show()
	for distance in [18.,220.]:
		for prop in props.values():
			var group:MultiMeshInstance3D=prop[0]
			var reach:=group.visibility_range_end if distance>18. else 62.
			group.global_position=eye+Vector3.FORWARD*reach-group.global_basis*prop[2]
		for i in parked.size():
			var car:=parked[i]
			var delta:=Vector3((i%5-2)*4.,(i/5+1)*3.5,-18.).normalized()
			car.global_position=eye+delta*distance
		await RenderingServer.frame_post_draw
		for entry in entries:entry[0].hide()
	for prop in props.values():prop[0].global_transform=prop[1]
	for i in parked.size():parked[i].global_transform=poses[i]
	camera.global_transform=saved
	parked.clear()

func leave(view,index:int,id:String):
	_store(view,id,index)
	var rig:Dictionary=ready[id][1]
	rig.wear.clear()
	rig.samples=Samples.new()
	rig.motion=null
	rig.erase("placement_revision")
	Geometry.reset_visual_pose(rig)

func join(view,car):
	var id:String=car.spec.id
	if not ready.has(id):
		# Headless tests and future cars not listed in the production fleet.
		view._append_car(car,view.car_nodes.size())
		_bind(view,view.wheel_nodes.back())
		return
	var entry:Array=ready[id]
	ready.erase(id)
	var node:Node3D=entry[0]
	var rig:Dictionary=entry[1]
	rig.chassis=Geometry.VisualChassis.create(car.spec)
	view._update_paint(car,rig,car.paint_index)
	for paint in rig.shell_paints:
		paint.set_shader_parameter("detailed",view.quality_key in ["high","cinematic"])
		view.car_paints.append(paint)
	_bind(view,rig)
	view.car_nodes.append(node)
	view.wheel_nodes.append(rig)
	node.show()
