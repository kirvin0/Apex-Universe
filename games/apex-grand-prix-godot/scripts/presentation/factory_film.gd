extends RefCounted
## Each film pack contains only the material batches with removable pieces.
## The stock, unsplit model remains the fast path for cars without edits.
const PREFIX:="res://assets/film/"
static var packs:Dictionary={}

static func _pack(id:String)->Dictionary:
	if not packs.has(id):
		var scene:PackedScene=load(PREFIX+id+".glb")
		var root:=scene.instantiate()
		var result:={}
		for part:MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
			var bits:=part.name.split("__")
			if bits.size()!=2:continue
			if not result.has(bits[0]):result[bits[0]]={}
			result[bits[0]][bits[1]]=part.mesh
		root.free()
		packs[id]=result
	return packs[id]

static func bind(root:Node3D,id:String)->Dictionary:
	var state:={"root":root,"groups":[],"carbon":null}
	if id=="pinnacle":
		var pod:=root.find_child("PV05Carbon",true,false) as MeshInstance3D
		if pod:
			# Carbon and body paint use different coatings, both in body metres.
			var carbon:=pod.get_active_material(0).duplicate() as ShaderMaterial
			pod.set_surface_override_material(0,carbon)
			state.carbon=carbon
	return state

static func _mount(state:Dictionary,id:String):
	var root:Node3D=state.root
	var library:=_pack(id)
	var shell:=root.find_child("Shell",true,false)
	if not shell:return
	# The S1 dyno mounts the unbatched Blender assembly.
	if id=="aurora" and not shell.has_node("batch_Shell_16"):
		for node:MeshInstance3D in shell.find_children("*","MeshInstance3D",true,false):
			var source:=str(node.name)
			var role:=""
			if source.begins_with("Black race number ground") or source.begins_with("Door number 1"):role="Number"
			elif source.begins_with("Touring side stripe"):role="Side"
			elif source.begins_with("Bonnet leading stripe") or source.begins_with("Roof bonnet white stripe"):role="Top"
			if not role.is_empty():state.groups.append([node,{role:node},node.visible])
		return
	for key in library:
		var original:=shell.get_node_or_null(NodePath(key)) as MeshInstance3D
		if not original:continue
		var splits:={}
		for role in library[key]:
			var part:=MeshInstance3D.new()
			part.name="Film_"+key+"_"+role
			part.mesh=library[key][role]
			part.layers=original.layers
			part.cast_shadow=original.cast_shadow
			part.material_override=original.get_active_material(0)
			part.transform=original.transform
			part.visible=false
			shell.add_child(part)
			splits[role]=part
		state.groups.append([original,splits,original.visible])

static func show_layers(state:Dictionary,id:String,style:Dictionary,paint:ShaderMaterial):
	if state.is_empty():return
	var hidden:={"Brand":style.brand==1,"Number":style.number!=0,
		"Side":(style.bands&1)!=0,"Top":(style.bands&2)!=0}
	var custom:bool=hidden.Brand or hidden.Number or hidden.Top or hidden.Side
	if custom and state.groups.is_empty():_mount(state,id)
	for batch in state.groups:
		var original:MeshInstance3D=batch[0]
		var split:Dictionary=batch[1]
		if split.size()==1 and split.values()[0]==original:
			original.visible=batch[2] and not hidden[split.keys()[0]]
			continue
		var use_split:=false
		for role in split:
			if hidden.get(role,false) or (role=="Metal" and hidden.Top):use_split=true
		original.visible=batch[2] and not use_split
		for role in split:
			var part:MeshInstance3D=split[role]
			part.visible=batch[2] and use_split and not hidden.get(role,false)
			if role=="Metal":
				part.material_override=paint if hidden.Top else original.get_active_material(0)
