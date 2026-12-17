shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

#include "res://scripts/presentation/display_transfer.gdshaderinc"
uniform sampler2D rear_view : source_color, filter_linear, repeat_disable;
uniform vec2 uv_scale = vec2(-1.0, 1.0);
uniform vec2 uv_offset = vec2(1.0, 0.0);

void fragment() {
	vec2 uv = UV * uv_scale + uv_offset;
	// Viewport textures have no mip chain. Integrate the projected pixel
	// footprint on the glass, including when viewed at an oblique angle.
	vec2 dx = dFdx(uv) * 0.25;
	vec2 dy = dFdy(uv) * 0.25;
	vec3 scene = (texture(rear_view, uv - dx - dy).rgb
		+ texture(rear_view, uv + dx - dy).rgb
		+ texture(rear_view, uv - dx + dy).rgb
		+ texture(rear_view, uv + dx + dy).rgb) * 0.25;
	// The camera has already applied fog. Give the silvering a cool,
	// slightly darker edge without obscuring corners of the aperture.
	vec2 rim = abs(2.0 * uv - 1.0);
	float silver = 1.0 - 0.13 * smoothstep(0.935, 1.0, max(rim.x, rim.y));
	ALBEDO = recover_display(scene * vec3(.971,.988,1.) * silver);
}
