extends SceneTree
## GPU regression check. Run with --rendering-method forward_plus --rendering-driver vulkan
## --script res://tests/blackstone_haze_test.gd after importing the game.
const Air = preload("res://scripts/roam/air.gd")
var viewport: SubViewport
var surface: MeshInstance3D
var air: Air

func _initialize() -> void:
	call_deferred("run")

func measure(haze: bool, distance_m: float) -> Vector2:
	surface.position.z = -distance_m
	surface.mesh.size = Vector3(distance_m * 3., distance_m * 3., .05)
	air.visible = haze
	for frame in 4:
		await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	var pair := Vector2.ZERO
	# Average equal numbers of 4-pixel bars in the driver's line of sight.
	for y in range(83, 97):
		for x in range(144, 176):
			pair[(x >> 2) % 2] += image.get_pixel(x, y).get_luminance()
	return pair / (14. * 16.)

func run() -> void:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus":
		print("SKIP Blackstone haze requires a Forward+ rendering device")
		quit(0)
		return
	viewport = SubViewport.new()
	viewport.size = Vector2i(320, 180)
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.own_world_3d = true
	root.add_child(viewport)
	var cam := Camera3D.new()
	viewport.add_child(cam)
	cam.fov = 65.
	cam.far = 11500.
	cam.position = Vector3(620.557, 13.31, -229.0198)
	cam.look_at(cam.position + Vector3(.765, 0., .644))
	cam.environment = Environment.new()
	cam.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	cam.environment.tonemap_white = 5.15
	cam.environment.tonemap_exposure = .94
	# Fixed emission removes time of day and shadow map noise from the measurement.
	var target := ShaderMaterial.new()
	target.shader = Shader.new()
	target.shader.code = """shader_type spatial;
render_mode fog_disabled, cull_disabled, depth_draw_always;
void fragment() {
	float bar = mod(floor(FRAGCOORD.x / 4.), 2.);
	ALBEDO = vec3(0.);
	EMISSION = mix(vec3(.012, .018, .009), vec3(.143, .17, .098), bar);
}"""
	surface = MeshInstance3D.new()
	surface.mesh = BoxMesh.new()
	surface.material_override = target
	cam.add_child(surface)
	air = Air.new()
	cam.add_child(air)
	air.configure("cinematic")
	cam.cull_mask |= air.layers
	if not air.visible:
		push_error("Missing Blackstone haze pass or sun visibility map")
		quit(1)
		return
	var reference := await measure(false, 180.)
	var dashboard := await measure(true, .65)
	var distant := await measure(true, 180.)
	var contrast := reference.y - reference.x
	var retained := (distant.y - distant.x) / maxf(.0001, contrast)
	var drift := dashboard.distance_to(reference) * 255.
	print("Blackstone haze: contrast retained ", retained, " dashboard drift ", drift, " shadow lift ", distant.x - reference.x)
	# A missing pass must fail too. Haze still lights the dark bars in the distance.
	var ok := contrast > .25 and retained > .5 and drift < 2. and distant.x > reference.x + .03
	viewport.queue_free()
	await process_frame
	if not ok:
		push_error("Blackstone lake haze lost visibility, affected the cabin, or was disabled")
	quit(0 if ok else 1)
