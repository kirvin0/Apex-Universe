extends MeshInstance3D
const Profile=preload("res://scripts/presentation/render_profile.gd")
## Single render pass, placed before the car's window and surface particles.
## No scan, samples or transparent layer by default on low/medium.
const Bed=preload("res://scripts/roam/heightfield.gd")
const Trees=preload("res://scripts/roam/forest.gd")
var response:ShaderMaterial

func _init()->void:
	name="Sun shafts and grounding"
	layers=Trees.FINE_LEAVES
	mesh=QuadMesh.new()
	mesh.size=Vector2(2.,2.)
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb=AABB(Vector3(-5.,-5.,-5.),Vector3(10.,10.,10.))
	ignore_occlusion_culling=true
	visible=false

# Circuit skies already have their own aerial perspective. Reuse just
# the near-field contact pass. No Blackstone lookup or second fog pass.
func configure_circuit(quality:String,light:DirectionalLight3D):
	var tier:=["low","medium","high","cinematic"].find(quality)
	if Profile.option("contact")=="local":tier=maxi(tier,2)
	visible=tier>=2 and DisplayServer.get_name()!="headless" and Profile.option("contact","local")=="local"
	if not visible:return
	if not response:
		response=ShaderMaterial.new()
		response.shader=preload("res://scripts/roam/air.gdshader")
		response.render_priority=-128
		response.set_shader_parameter("scatter_strength",0.)
		response.set_shader_parameter("local_shadows",.78)
		material_override=response
	response.set_shader_parameter("solar_axis",light.global_basis.z)
	response.set_shader_parameter("grade",tier)
func configure(quality:String)->void:
	var tier:=maxi(0,["low","medium","high","cinematic"].find(quality))
	var shafts:=Profile.option("air","shafts" if tier>=2 else "off")=="shafts"
	var contact:=Profile.option("contact","local" if tier>=2 else "off")=="local"
	if shafts or contact:tier=maxi(tier,2)
	visible=tier>=2 and DisplayServer.get_name()!="headless" and (contact or shafts)
	if not visible:return
	if not response:
		var plane:=Bed.unpack("penumbra",2048*2048*4)
		if plane.size()!=2048*2048*4:
			visible=false
			return
		var raw:=Image.create_from_data(2048,2048,false,Image.FORMAT_RGBA8,plane)
		response=ShaderMaterial.new()
		response.shader=preload("res://scripts/roam/air.gdshader")
		response.render_priority=-128
		response.set_shader_parameter("solar",ImageTexture.create_from_image(raw))
		material_override=response
	response.set_shader_parameter("scatter_strength",1. if shafts else 0.)
	response.set_shader_parameter("local_shadows",1. if contact else 0.)
	response.set_shader_parameter("grade",4 if tier==3 and OS.get_cmdline_user_args().has("--max-lighting") else tier)
