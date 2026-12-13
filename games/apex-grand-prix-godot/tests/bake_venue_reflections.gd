extends SceneTree
## Offline only. From the project directory, with a graphical Godot driver:
## godot --script res://tests/bake_venue_reflections.gd -- /output/directory apex-park
## Reimport the resulting <track>-sectors.jpg under assets/reflections.
const View = preload("res://scripts/presentation/race_view.gd")
const DIRECTIONS = [Vector3.RIGHT,Vector3.LEFT,Vector3.UP,Vector3.DOWN,Vector3.BACK,Vector3.FORWARD]
const CELL := Vector2i(1024,512)
const GRID := View.REFLECTION_GRID
const PROJECT := """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D px : source_color, filter_linear, repeat_disable;
uniform sampler2D nx : source_color, filter_linear, repeat_disable;
uniform sampler2D py : source_color, filter_linear, repeat_disable;
uniform sampler2D ny : source_color, filter_linear, repeat_disable;
uniform sampler2D pz : source_color, filter_linear, repeat_disable;
uniform sampler2D nz : source_color, filter_linear, repeat_disable;
void fragment() {
	vec2 angle = (UV - .5) * vec2(TAU, -PI);
	vec3 r = vec3(cos(angle.x)*cos(angle.y),sin(angle.y),sin(angle.x)*cos(angle.y));
	vec3 m = abs(r);
	r *= .5 / max(m.x,max(m.y,m.z));
	if (m.x >= max(m.y,m.z)) {
		COLOR = r.x > .0 ? texture(px, .5+vec2(r.z,-r.y)) : texture(nx, .5-r.zy);
	} else if (m.z >= m.y) {
		COLOR = r.z > .0 ? texture(pz, .5-r.xy) : texture(nz, .5+vec2(r.x,-r.y));
	} else {
		COLOR = r.y > .0 ? texture(py, .5+vec2(r.x,-r.z)) : texture(ny, .5+r.xz);
	}
}
"""

func _initialize() -> void:
	root.unfocusable = true
	RenderingServer.render_loop_enabled = false
	process_frame.connect(func(): RenderingServer.force_draw(false,1.0/60.0))
	root.size = Vector2i(64,36)
	call_deferred("bake")

func bake() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=2 or DisplayServer.get_name()=="headless" or args[1] not in ["apex-park","port-aurora","sierra-alta","drag-strip"]:
		push_error("Expected a GPU, output directory and track ID")
		quit(2)
		return
	var id := args[1]
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/%s.json" % id))
	var track := NativeTrack.new(raw)
	var face := SubViewport.new()
	face.size = Vector2i(512,512)
	face.msaa_3d = Viewport.MSAA_2X
	face.own_world_3d = true
	face.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(face)
	var view := View.new()
	face.add_child(view)
	view.set_process(false)
	view.sim = {"track":track}
	view.app = {"settings":{"quality":"high","adaptive":false}}
	await view._build_world({"id":id,"mode":track.mode})
	var camera := Camera3D.new()
	camera.fov = 90
	camera.far = 2800
	camera.near = .12
	face.add_child(camera)
	camera.current = true
	var panorama := SubViewport.new()
	panorama.size = CELL
	panorama.disable_3d = true
	panorama.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(panorama)
	var rectangle := ColorRect.new()
	rectangle.size = CELL
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = PROJECT
	rectangle.material = material
	panorama.add_child(rectangle)
	var atlas := Image.create_empty(CELL.x * GRID,CELL.y * GRID,false,Image.FORMAT_RGB8)
	var sides := ["px","nx","py","ny","pz","nz"]
	for i in GRID * GRID:
		var frame := track.at(view.reflection_origin + view.reflection_spacing * i)
		camera.position = Vector3(frame.x,frame.y+1.12,frame.z)
		for j in DIRECTIONS.size():
			var up := Vector3.BACK if j==2 else (Vector3.FORWARD if j==3 else Vector3.UP)
			camera.basis = Basis.looking_at(DIRECTIONS[j],up)
			# Move the camera after frame_post_draw and allow a frame for LODs.
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			material.set_shader_parameter(sides[j], ImageTexture.create_from_image(face.get_texture().get_image()))
		panorama.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var cell := panorama.get_texture().get_image()
		cell.convert(Image.FORMAT_RGB8)
		atlas.blit_rect(cell,Rect2i(Vector2i.ZERO,CELL),Vector2i(i%GRID, floori(float(i)/GRID))*CELL)
		print("REFLECTION ",id," ",i+1,"/",GRID*GRID)
	var err := atlas.save_jpg(args[0].path_join(id+"-sectors.jpg"),.955)
	quit(0 if err==OK else 1)
