extends SceneTree
const Rig=preload("res://scripts/presentation/cockpit_presentation.gd")
const RaceView=preload("res://scripts/presentation/race_view.gd")
var checks:=0
var failures:=0
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures+=1;push_error(message)
func _initialize() -> void:call_deferred("run")
func run() -> void:
	var model:=Node3D.new();root.add_child(model)
	var face:=MeshInstance3D.new();face.mesh=QuadMesh.new();face.mesh.size=Vector2(.29,.072)
	face.set_meta("source_name","cockpit-instrument-display");face.set_meta("source_parts",["cockpit-instrument-display"]);model.add_child(face)
	var original:=StandardMaterial3D.new();face.material_override=original
	var rig:=Rig.new();root.add_child(rig)
	var bound: bool=rig.setup(model,{"id":"veloce","name":"Veloce GT"})
	check(bound,"Existing unique exported Veloce instrument surface binds live data without replacing its model")
	if bound:
		rig.tick({"speed_kmh":123.4,"rpm":.5,"gear":4,"forward_speed":34.3,"powertrain":{"idle":850.0,"redline":8250.0,"electric":false},"thermal":{"coolant":96.0,"oil":109.0}},.1,true)
		check(rig.dashboard.readings.speed==123 and rig.dashboard.readings.rpm==4550,"Speed and RPM use this car's actual state and engine limits")
		check(rig.dashboard.readings.coolant==96 and rig.dashboard.readings.oil==109,"Combustion temperatures use independent live reservoirs")
		check(rig.dashboard.car_title=="VELOCE GT","Another car never displays the Aurora brand")
		check(rig.dashboard_view.size==Vector2i(512,128),"Wide legacy glass keeps its physical aspect instead of stretching a tall dial")
		rig.tick({"speed_kmh":67.0,"rpm":.3,"gear":1,"forward_speed":18.6,"powertrain":{"idle":0.0,"redline":16000.0,"electric":true},"thermal":{"coolant":39.0,"oil":88.0,"motor":93.0,"inverter":72.0},"electric":{"soc":.73,"packC":44.0,"driveKw":62.0,"regenKw":8.0}},.1,true)
		check(rig.dashboard.readings.electric and rig.dashboard.readings.battery==73 and rig.dashboard.readings.pack==44,"Electric instruments use real charge and pack temperature")
		check(rig.dashboard.readings.drive_kw==62 and rig.dashboard.readings.regen_kw==8,"Electric drive and recuperation show actual electrical power")
		check(rig.dashboard.readings.motor==93 and rig.dashboard.readings.inverter==72,"Electric powertrain temperatures are actual motor and inverter reservoirs")
		check(not rig.activate("wipers_switch") and not rig.activate("lamp_switch"),"An instrument-only car never reports operating absent cabin mechanisms")
		rig.dashboard.set_readings({"powertrain":{},"thermal":{"coolant":NAN}})
		check(rig.dashboard.temperature(rig.dashboard.readings.coolant)=="—" and rig.dashboard.temperature(rig.dashboard.readings.oil)=="—","Missing and invalid sensors display no invented temperature")
		rig.shutdown()
		check(face.material_override==original,"Leaving the race restores the original source surface")
	var ev_text: String=RaceView.sensor_text({"thermal":{"motor":93.0,"inverter":72.0,"gearbox":48.0,"brakes":110.0,"powerFactor":.9},"electric":{"soc":.73,"packC":44.0},"powertrain":{"electric":true}})
	check(ev_text.contains("МОТОР  93")and ev_text.contains("73%")and not ev_text.contains("МАСЛО"),"Electric practice HUD shows real electric reservoirs rather than combustion oil")
	var ice_text: String=RaceView.sensor_text({"thermal":{"coolant":96.0,"oil":109.0,"gearbox":70.0,"brakes":180.0,"powerFactor":1.0},"tyre_temp":[40.0,42.0],"powertrain":{"electric":false}})
	check(ice_text.contains("МАСЛО  109")and ice_text.contains("40 / 42"),"Combustion practice preserves actual oil and tyre temperatures")
	print("INSTRUMENT_CONTRACT_TEST ",checks," checks, ",failures," failures")
	quit(failures)
