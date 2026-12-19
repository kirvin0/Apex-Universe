shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

// A small circle of confusion for the scenery past the car. A depth test
// at each sample prevents nearby pillars and gauge faces bleeding into it.
uniform sampler2D focus_scene_rgb : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D scene_z : hint_depth_texture, filter_nearest, repeat_disable;
#include "res://scripts/presentation/display_transfer.gdshaderinc"
uniform float focus_end = 1.86;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1., 1.);
}

void fragment() {
	float depth = textureLod(scene_z, SCREEN_UV, 0.).x;
	float z = mix(CLIP_SPACE_FAR, 1., depth);
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2. - 1., z, 1.);
	float dist = -p.z/max(.000001, p.w);
	if (dist <= focus_end) discard;
	vec4 cut = PROJECTION_MATRIX * vec4(0.,0.,-focus_end,1.);
	float near_limit = (cut.z/cut.w - CLIP_SPACE_FAR)/(1. - CLIP_SPACE_FAR);
	float coc = smoothstep(focus_end,focus_end+2.7,dist);
	vec2 radius = vec2(VIEWPORT_SIZE.y/VIEWPORT_SIZE.x,1.)*.008*coc;
	vec3 rgb = textureLod(focus_scene_rgb, SCREEN_UV, 0.).rgb;
	float weight = 1.;
	// Golden angle disk. Keep the centre weight when all taps cross an edge.
	vec2 dir = vec2(1.,0.);
	for (int i = 0; i < 16; ++i) {
		vec2 uv = SCREEN_UV + dir * radius * sqrt((float(i)+.5)/16.);
		float w = step(textureLod(scene_z,uv,0.).x,near_limit);
		rgb += textureLod(focus_scene_rgb,uv,0.).rgb * w;
		weight += w;
		dir = mat2(vec2(-.73737,.67549),vec2(-.67549,-.73737)) * dir;
	}
	ALBEDO = OUTPUT_IS_SRGB ? recover_display(rgb/weight) : rgb/weight;
	ALPHA = 1.;
}
