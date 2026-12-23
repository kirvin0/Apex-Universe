extends SceneTree
## Run from games/apex-grand-prix-godot with Godot 4.7.2:
## godot --headless --path . --script ../../tools/godot-assets/bake_traccia.gd
const Form=preload("res://traccia/form.gd")
const SINGLE=["shell","cabin","copper_node","steering","needle","knob","dash_gear","dash_speed",
	"selector","tag","radio_text","ignition","running"]
const LIST=["glass_slides","skates","spinners","rings","plates","numbers","paddles","pedal",
	"switches","dials","dynamic_lights","range_lights"]

func _initialize():
	var car=Form.new()
	car.construct()
	var assembly=Node3D.new()
	assembly.name="Traccia"
	for item in car.get_children():
		car.remove_child(item)
		assembly.add_child(item)
	# Assign stable path names to repeated parts before saving references.
	var number=0
	for part in assembly.find_children("*","",true,false):
		number+=1
		if str(part.name).begins_with("@"):part.name="Part%d"%number
		part.owner=assembly
	var links={}
	for key in SINGLE:links[key]=assembly.get_path_to(car.get(key))
	for key in LIST:
		links[key]=[]
		for part in car.get(key):links[key].append(assembly.get_path_to(part))
	var switches={}
	for key in car.controls:switches[key]=assembly.get_path_to(car.controls[key])
	assembly.set_meta("parts",links)
	assembly.set_meta("controls",switches)
	assembly.set_meta("materials",car.mats)
	assembly.set_meta("vertices",car.vertex_total)
	assembly.set_meta("batches",car.mesh_count)
	var packed=PackedScene.new()
	var result=packed.pack(assembly)
	if result==OK:result=ResourceSaver.save(packed,Form.ASSET,ResourceSaver.FLAG_COMPRESS)
	print("Traccia ",error_string(result)," · ",number," nodes · ",car.vertex_total," vertices")
	assembly.free()
	car.free()
	quit(0 if result==OK else 1)
