extends SceneTree

var failures: Array = []
var checks := 0

func check(okay: bool, message: String) -> void:
	checks += 1
	if not okay:
		failures.append(message)
		push_error(message)

func verify_blackstone() -> void:
	var area=load("res://scripts/roam/blackstone.gd")
	var scenery=load("res://scripts/roam/materials.gd")
	var view=load("res://scripts/roam/free_drive_view.gd")
	check(view!=null and view.can_instantiate(),"Pack includes a playable valley")
	check(area!=null and scenery!=null,"Pack includes the world and material library")
	if area==null or scenery==null:return
	var valley=area.new()
	check(valley.open(false),"Read packaged elevation, soil, obstacles and roads")
	check(valley.routes.size()>=89 and valley.launch_sites.size()>=12,"Check valley road book")
	for label in ["axles","sites","courts","p2","premises"]:
		var table=JSON.parse_string(FileAccess.get_file_as_string("res://data/blackstone_"+label+".json"))
		check(table is Dictionary and not table.is_empty(),"Valley table "+label)
	var kit:=load("res://assets/blackstone/works.glb") as PackedScene
	check(kit!=null,"Pack includes the valley scenery kit")
	var assets:PackedStringArray="aprons arete bank breeze cables civil contours copse courts works_sfx daylight decals enamel fasteners fences fittings framework glyphs grains ground guides inlets irradiance light_volumes lines massif needles penumbra plants posters rail ribbon roadkit rootwood rubber schist shelter silva spray strata survey tunnel_masonry undertray watershed weights".split(" ")
	for item in scenery.LIBRARY:
		for channel in ["c","n","m"]:
			assets.append(item+"-"+channel)
	for site in valley.launch_sites:
		assets.append("photo-"+site.id)
	for asset in assets:
		var file:=FileAccess.open("res://assets/blackstone/"+asset+".bsv",FileAccess.READ)
		check(file!=null and file.get_length()>4,"Blackstone asset "+asset)

func verify_traccia() -> void:
	var model=load("res://traccia/form.gd")
	check(model!=null and ResourceLoader.exists("res://traccia/coachwork.scn"),"Traccia body")
	if not model or not ResourceLoader.exists("res://traccia/coachwork.scn"):return
	var first=model.new().setup()
	var second=model.new().setup()
	check(first.skates.size()==4 and first.spinners.size()==4 and first.rings.size()==4,"Traccia suspension")
	check(first.steering!=second.steering and first.controls.has("rack") and first.paddles.size()==2,"Traccia cabin")
	check(is_equal_approx(first.steering.get_parent().position.x,first.needle.get_parent().position.x),"Instrument alignment")
	check(first.mats.stop!=second.mats.stop and first.mats.foil!=second.mats.foil,"Independent Traccia lamps and inlays")
	check(first.shell.get_node("Emerald").mesh==second.shell.get_node("Emerald").mesh,"Shared Traccia geometry")
	first.set_id("ONE","T01")
	second.set_id("TWO","T02")
	check(first.plates[0].text=="ONE" and second.plates[0].text=="TWO","Separate plates")
	for key in ["Emerald","hide","alloy","sidewall"]:
		check(first.mats[key] is ShaderMaterial and first.mats[key].shader!=null,"Traccia material "+key)
	first.free()
	second.free()

func _initialize() -> void:
	verify_blackstone()
	verify_traccia()
	for layer in ["presentation","roam"]:
		var panel=load("res://scripts/%s/panel_reflection.gdshader"%layer)
		check(panel is Shader,"Panel reflection resolve for "+layer)
		var lacquer=load("res://scripts/%s/vehicle_lacquer.gdshader"%layer)
		check(lacquer is Shader,"Vehicle base and clearcoat for "+layer)
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--windows-main="): continue
		var revision := arg.trim_prefix("--windows-main=")
		var source := FileAccess.get_file_as_string("res://windows-main/revision.txt")
		check(source==revision and source.length()==40,"The Windows build identifies the exact source commit")
		var worker := FileAccess.open("res://windows-main/worker.bin",FileAccess.READ)
		check(worker!=null and worker.get_length()>100000 and worker.get_16()==0x5a4d,"The EXE includes its native update worker")
		var triggers := FileAccess.open("res://windows-main/dualsense.bin",FileAccess.READ)
		check(triggers!=null and triggers.get_length()>100000 and triggers.get_16()==0x5a4d,"The EXE includes DualSense output")
	for path in ["res://scripts/domain/native_accounts.gd","res://scripts/presentation/accounts_screen.gd","res://scripts/domain/native_updates.gd","res://scripts/presentation/start_menu.gd"]:
		var account_script = load(path)
		check(account_script != null and account_script.can_instantiate(), "Pack includes native menu and profiles: "+path)
	check(load("res://assets/brand/icon.png") is Texture2D,"Pack loads the application icon")
	check(FileAccess.file_exists("res://data/catalog.json"),"Pack includes the complete game catalog")
	check(FileAccess.file_exists("res://assets/manifest.json"),"Pack includes the asset manifest")
	check(FileAccess.file_exists("res://assets/fonts/OFL.txt"),"Pack includes the Inter font license")
	check(ResourceLoader.exists("res://assets/fonts/Inter.ttf"),"Pack includes the offline interface font")
	check(FileAccess.file_exists("res://assets/fonts/Exo2-OFL.txt"),"Pack includes the Exo 2 font license")
	check(ResourceLoader.exists("res://assets/fonts/Exo2-ExtraBold.ttf"),"Pack includes Blackstone exterior lettering")
	check(not FileAccess.file_exists("res://data/source-fixtures.json"),"Source fixtures stay outside the release")
	check(not FileAccess.file_exists("res://tests/domain/goldens.json"),"Generated test goldens stay outside the release")
	check(not ResourceLoader.exists("res://tests/domain/test_domain.gd"),"Development tests stay outside the release")
	for id in ["aurora","veloce","nord","tempest","pinnacle","kerbside","cinder","volt","stratos","apex-gt"]:
		check(load("res://assets/assemblies/%s/bench-detail.glb" % id) is PackedScene, "Workshop kit " + id)
	for suffix in ["grid","lite"]:
		check(load("res://assets/interiors/apex-gt-%s.glb"%suffix) is PackedScene,"Pack loads GT-R "+suffix)
		check(load("res://assets/interiors/stratos-%s.glb"%suffix) is PackedScene,"Pack loads Stratos "+suffix)
		check(load("res://assets/interiors/pinnacle-%s.glb"%suffix) is PackedScene,"Pack loads V12 "+suffix)
	check(load("res://assets/interiors/volt-grid.glb") is PackedScene,"Pack loads Volt grid model")
	check(load("res://assets/interiors/cinder-grid.glb") is PackedScene,"Pack loads Cinder grid model")
	check(load("res://assets/interiors/aurora-trim.glb") is PackedScene, "Pack loads Aurora close interior")
	for id in ["veloce","nord","tempest","pinnacle","kerbside","cinder","volt","stratos","apex-gt"]:
		for section in ["body","trim"]:
			check(load("res://assets/interiors/%s-%s.glb" % [id,section]) is PackedScene, "Pack loads "+id+" "+section)
		var daylight := load("res://assets/interiors/%s-daylight.png" % id) as Texture2D
		check(daylight != null and min(daylight.get_width(),daylight.get_height()) >= 2048, "Pack loads "+id+" cabin daylight")
	for texture in ["daylight","fibres"]:
		check(load("res://assets/interiors/aurora-%s.png" % texture) is Texture2D, "Pack loads Aurora " + texture)
	for finish in ["aurora_trim","aurora_crystal","aurora_focus","veloce_grille","pinnacle_carbon","vehicle_lacquer","cockpit_window","rear_view","exterior_mirror","port_aurora_skyline","tyre_plume","tyre_plume_light","tyre_fragments"]:
		check(load("res://scripts/presentation/%s.gdshader"%finish) is Shader,"Pack loads shader "+finish)
	for layer in ["scrub","slide","spin","lock"]:
		var clip := load("res://assets/audio/tyres/%s.wav"%layer) as AudioStreamWAV
		check(clip!=null and not clip.stereo and clip.format==AudioStreamWAV.FORMAT_16_BITS and clip.mix_rate==22050 and clip.data.size()==9*22050*2,"Pack includes the native tyre layer "+layer)
	var venue := load("res://assets/tracks/apex-park-venue.glb") as PackedScene
	check(venue != null, "Pack loads the Blender modules for APEX Park")
	for spec: Array in [["botanic",26],["circuit-architecture",9]]:
		var atlas := load("res://assets/tracks/apex-park-%s.glb" % spec[0]) as PackedScene
		if atlas == null:
			check(false,"Pack includes the new APEX Park atlas: "+str(spec[0]))
			continue
		var graph := atlas.instantiate()
		var meshes := graph.find_children("*","MeshInstance3D",true,false)
		check(meshes.size() == spec[1],"Pack retains every APEX Park atlas mesh: "+str(spec[0]))
		graph.free()
	var sierra_sky := load("res://assets/tracks/sierra-alta-sculpted-skyline.glb") as PackedScene
	if sierra_sky:
		var graph := sierra_sky.instantiate()
		var mountains := graph.find_children("*","MeshInstance3D",true,false)
		check(mountains.size() == 2 and graph.find_child("Mesh_031",true,false) != null and graph.find_child("Mesh_032",true,false) != null,
			"Pack contains Sierra Alta's two sculpted mountains at their original anchors")
		graph.free()
	else:
		check(false,"Pack includes the Sierra Alta sculpted skyline")
	for spec: Array in [
		["coastal-public",["HarborCustomsPortico","HarborFerryShelter","HarborTamarisk","HarborTamariskLOD","HarborHolmOak","HarborHolmOakLOD"]],
		["watercraft",["AuroraContainerFreighter","AuroraContainerFreighterLOD"]],
		["skyline",["HarborShipToShore"]],
		["buildings",["HarborCargoTransit","HarborColdStore","HarborRailTransfer","HarborFuelDispatch","HarborInspectionHall"]],
	]:
		var pack := load("res://assets/tracks/port-aurora-harbor-%s.glb"%spec[0]) as PackedScene
		if not pack:
			check(false,"Pack contains Port Aurora asset bank: "+spec[0])
			continue
		var graph := pack.instantiate()
		for piece: String in spec[1]:
			var node := graph.find_child(piece,true,false) as MeshInstance3D
			check(node!=null and node.mesh.get_surface_count()==1,"Port Aurora ships opaque batched scenery mesh: "+piece)
		graph.free()
	for map in ["paving", "paving-normal", "paving-rough", "painted-kerb", "barrier-rail", "turf-detail", "cloud-noise", "elevation", "terrain-cover", "v3-aggregate", "surface-data"]:
		var texture := load("res://assets/tracks/apex-park-%s.png" % map) as Texture2D
		check(texture != null, "Pack loads the APEX Park map "+map)
	for circuit_id in ["apex-park", "sierra-alta", "port-aurora"]:
		var sky_photo := load("res://assets/tracks/%s-photographic-sky.hdr" % circuit_id) as Texture2D
		check(sky_photo != null and sky_photo.get_size() == Vector2(3072,1536), "Pack contains authored HDR panorama for "+circuit_id)
		var scenery := load("res://assets/tracks/%s-distant-horizon.glb" % circuit_id) as PackedScene
		if scenery == null:
			check(false, "Pack contains custom distant landscape for "+circuit_id)
			continue
		var horizon := scenery.instantiate()
		var layers := horizon.find_children("*","MeshInstance3D",true,false)
		var expected: Array = {
			"apex-park": ["DistantConiferBelt", "FarMountainMassifs", "ForestFoothills", "NearLandscape"],
			"sierra-alta": ["FarLandscape", "NearLandscape"],
			"port-aurora": ["AcrossEstuaryTown", "FarLandscape", "NearLandscape"],
		}[circuit_id]
		var names := []
		for layer in layers:
			if layer.mesh != null:
				names.append(str(layer.name))
		names.sort()
		check(names == expected and layers.size() == expected.size(), "Pack preserves Blender horizon layers for "+circuit_id)
		horizon.free()
	var catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog.json"))
	var manifest = JSON.parse_string(FileAccess.get_file_as_string("res://assets/manifest.json"))
	if not catalog is Dictionary or not manifest is Dictionary:
		check(false,"Packaged JSON is readable")
	else:
		check(catalog.cars.size() == 10,"Pack includes ten car definitions")
		check(catalog.tracks.size() == 4,"Pack includes four venue definitions")
		for circuit in catalog.tracks:
			var scene_path := "res://assets/tracks/%s.glb" % circuit.id
			check(load(scene_path) is PackedScene, "Pack opens circuit geometry "+scene_path)
			var capture := load("res://assets/reflections/%s-sectors.jpg" % circuit.id) as Texture2D
			check(capture!=null and capture.get_size()==Vector2(4096,2048),"Pack includes sixteen reflection panoramas for "+str(circuit.id))
		for zone in ["stands","staging"]:
			var bed := load("res://assets/audio/race/%s.wav"%zone) as AudioStreamWAV
			check(bed!=null and bed.stereo and bed.loop_mode==AudioStreamWAV.LOOP_FORWARD,"Pack includes stereo ambience "+zone)
		for car in catalog.cars:
			for layer in ["intake","start"]:
				var clip := load("res://assets/audio/race/%s-%s.wav"%[car.id,layer]) as AudioStreamWAV
				check(clip!=null and not clip.stereo and clip.format==AudioStreamWAV.FORMAT_16_BITS and clip.mix_rate==22050 and clip.data.size()>0,"Pack includes "+car.id+" "+layer)
			for suffix in ["","-player","-race"]:
				var path = "res://assets/cars/%s%s.glb" % [car.id,suffix]
				check(ResourceLoader.exists(path),"Pack includes car model "+path)
		for section in ["cars","tracks","assemblies"]:
			for entry in manifest.get(section,[]):
				check(ResourceLoader.exists(entry.path),"Pack includes model "+entry.path)
				if entry.has("metadata"): check(FileAccess.file_exists(entry.metadata),"Pack includes track metadata "+entry.metadata)
		var aurora: Dictionary={}
		var aurora_manifest: Dictionary={}
		for entry in catalog.cars:
			if entry.id=="aurora": aurora=entry
		for entry in manifest.cars:
			if entry.id=="aurora": aurora_manifest=entry
		check(int(aurora_manifest.get("art_revision",0))>=3,"Pack includes Aurora production revision3 or later")
		var geometry=load("res://scripts/presentation/vehicle_geometry.gd")
		check(geometry!=null,"Pack includes the vehicle construction adapter")
		if geometry==null:
			print("PACKAGE: %d checks, %d failures" % [checks,failures.size()])
			quit(1)
			return
		for suffix in ["-player","-race"]:
			var packed=load("res://assets/cars/aurora"+suffix+".glb") as PackedScene
			check(packed!=null,"Pack loads the imported Aurora"+suffix)
			if packed==null: continue
			var model=packed.instantiate() as Node3D
			var validation: Dictionary=geometry.validate(model,aurora)
			check(bool(validation.geometry.authored),"Pack retains the new shared vehicle construction contract"+suffix)
			check(validation.errors.is_empty(),"Pack retains Aurora dimensions and wheel pivots"+suffix)
			model.free()
	for path in ["res://scripts/audio/race_sound.gd","res://scripts/audio/track_acoustics.gd","res://scripts/audio/audio_bench.gd","res://scripts/audio/tyre_sound.gd","res://scripts/app.gd","res://scripts/domain/native_profile.gd","res://scripts/domain/native_career.gd","res://scripts/domain/native_rewards.gd","res://scripts/presentation/save_transfer.gd","res://scripts/presentation/workshop_screen.gd","res://scripts/presentation/race_view.gd","res://scripts/network/native_net_race.gd"]:
		var script = load(path)
		check(script != null and script.can_instantiate(),"Pack includes loadable runtime script "+path)
	print("PACKAGE: %d checks, %d failures" % [checks,failures.size()])
	quit(1 if not failures.is_empty() else 0)
