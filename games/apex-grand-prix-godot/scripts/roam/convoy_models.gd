extends RefCounted
## Keep a bounded, drive-local catalogue for joins and vehicle changes. No
## network event performs a new disk import while a player is steering.
const Geometry=preload("res://scripts/presentation/vehicle_geometry.gd")
const Assets=preload("res://assets/native_assets.gd")
const Extras={
	"apex-gt":[preload("res://scripts/presentation/gtr_body.gd"),preload("res://scripts/presentation/gtr_trim.gd")],
	"stratos":[preload("res://scripts/presentation/stratos_body.gd"),preload("res://scripts/presentation/stratos_trim.gd")],
	"cinder":[preload("res://scripts/presentation/cinder_body.gd"),preload("res://scripts/presentation/cinder_trim.gd")],
	"volt":[preload("res://scripts/presentation/volt_body.gd"),preload("res://scripts/presentation/volt_trim.gd")],
	"nord":[preload("res://scripts/presentation/nord_body.gd"),preload("res://scripts/presentation/nord_trim.gd")],
	"tempest":[preload("res://scripts/presentation/tempest_body.gd"),preload("res://scripts/presentation/tempest_trim.gd")],
	"pinnacle":[preload("res://scripts/presentation/pinnacle_body.gd"),preload("res://scripts/presentation/pinnacle_trim.gd")],
	"kerbside":[preload("res://scripts/presentation/kerbside_body.gd"),preload("res://scripts/presentation/kerbside_trim.gd")],
	"veloce":[preload("res://scripts/presentation/veloce_body.gd"),preload("res://scripts/presentation/veloce_trim.gd")],
}
var held:Array[Resource]=[]

func prepare(view):
	var cars:Array=view.app.catalog.cars
	held.append(load(preload("res://scripts/presentation/aurora_trim.gd").FIBRE))
	for i in cars.size():
		var spec:Dictionary=cars[i]
		var id:String=spec.id
		await view._loading_step("Готовим машины напарников",89.+4.*i/cars.size())
		var scene:=load("res://assets/cars/%s-player.glb"%id) as PackedScene
		if not scene:continue
		held.append(scene)
		# The tyre LOD is cached on the shared source ArrayMesh. Build it
		# once, without attaching another car, camera or listener to the tree.
		var sample:=scene.instantiate() as Node3D
		Assets.apply_source_visibility(sample)
		Geometry.bind(sample,spec)
		sample.free()
		if Extras.has(id):
			var extra:Array=Extras[id]
			var paths: Array=[extra[0].PACK,extra[1].PACK,extra[1].DAY]
			if id in ["apex-gt","stratos"] and view.app.settings.get("quality","medium")=="low":paths=[extra[0].GRID,extra[1].LITE,extra[1].DAY]
			for path in paths:
				held.append(load(path))
