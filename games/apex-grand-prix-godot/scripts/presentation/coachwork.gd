extends RefCounted
## Body coordinates in metres, +Z forward. Keep one installation path for
## the showroom, players, compact cars and offline panel preparation.
const Geometry=preload("res://scripts/presentation/vehicle_geometry.gd")

static func fit(visual:Node3D,id:String,garage:bool,detailed:bool,quality:String):
	if id=="veloce" and detailed:
		preload("res://scripts/presentation/veloce_body.gd").install(visual,garage)
	if id=="tempest" and detailed:
		preload("res://scripts/presentation/tempest_body.gd").install(visual,garage)
	if id=="cinder":
		preload("res://scripts/presentation/cinder_body.gd").install(visual,garage,not detailed)
	if id=="volt":
		preload("res://scripts/presentation/volt_body.gd").install(visual,garage,not detailed)
	if id=="kerbside" and detailed:
		preload("res://scripts/presentation/kerbside_body.gd").install(visual,garage)
	if id=="apex-gt":
		preload("res://scripts/presentation/gtr_body.gd").install(visual,garage,quality,not detailed)
	if id=="stratos":
		preload("res://scripts/presentation/stratos_body.gd").install(visual,garage,quality,not detailed)
	if id=="pinnacle":
		preload("res://scripts/presentation/pinnacle_body.gd").install(visual,garage,quality,not detailed)
	if id=="nord" and detailed:
		preload("res://scripts/presentation/nord_body.gd").install(visual,garage)

static func is_skin(part:MeshInstance3D)->bool:
	if not part.mesh or part.mesh.get_surface_count()!=1:return false
	var mat:=part.mesh.surface_get_material(0)
	return mat and mat.resource_name=="exterior_paint" and part.mesh.get_aabb().get_longest_axis_size()>3.

static func path(id:String,compact:bool)->String:
	return "res://data/coachwork/"+id+("-grid" if compact else "")+".res"

# The factory material and optional paint swatch are selected by the normal
# render path. Vertex colours contain only panel constraints, never the livery.
static func mount(part:MeshInstance3D,id:String,compact:bool)->bool:
	if not is_skin(part):return false
	var source:=part.mesh as ArrayMesh
	if not source:return false
	# A low-quality cockpit may still use the full outer shell. Match the
	# actual geometry, including the index stream, before changing any mesh.
	var size:int=source.surface_get_array_len(0)
	var indices:int=source.surface_get_array_index_len(0)
	var bounds:=source.get_aabb()
	for grid in [compact,not compact]:
		var file:=path(id,grid)
		if not ResourceLoader.exists(file):continue
		var panel:=load(file) as ArrayMesh
		if not panel or size!=panel.get_meta(&"source_count",0):continue
		if indices!=panel.get_meta(&"source_indices",0):continue
		if not bounds.is_equal_approx(panel.get_meta(&"source_box",AABB())):continue
		if not panel.surface_get_material(0):panel.surface_set_material(0,source.surface_get_material(0))
		part.mesh=panel
		part.set_meta(&"formed_panel",true)
		return true
	return false
