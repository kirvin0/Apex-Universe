shader_type spatial;
render_mode unshaded, fog_disabled;

#include "res://scripts/presentation/display_transfer.gdshaderinc"
uniform sampler2D reflected_car : source_color, filter_linear, repeat_disable;
uniform float reflection_strength = 0.0;
uniform bool workbench = false;
uniform float display_radius = 3.35;
varying vec3 studio_point;

void vertex() {
	studio_point = VERTEX;
}

void fragment() {
	vec2 p = studio_point.xz;
	float sweep = smoothstep(0.0, 0.61, length(SCREEN_UV - vec2(.5,.53)));
	vec3 paper = mix(vec3(.898,.898,.893), vec3(.83,.836,.85), sweep);
	// The underside and tyre contact patches stay attached to the car as the camera moves.
	float shadow = 0.0;
	if (abs(studio_point.y) < .001 && length(p) < 6.0) {
		vec2 q = p / (workbench ? vec2(.73,.73)*display_radius : vec2(1.22,2.50));
		shadow = (.19 * exp(-1.3 * dot(q,q)) + .34 * exp(-3.2 * dot(q*q,q*q)));
		if (workbench) {
			shadow *= .33;
		} else if (reflection_strength > 0.0) {
			vec2 uv = vec2(1.-SCREEN_UV.x, SCREEN_UV.y);
			vec2 d = vec2(.004,.006);
			float silhouette = texture(reflected_car,uv).a*2.0;
			silhouette += texture(reflected_car,uv+d).a + texture(reflected_car,uv-d).a;
			d.x *= -1.;
			silhouette += texture(reflected_car,uv+d).a + texture(reflected_car,uv-d).a;
			shadow += silhouette * reflection_strength * .022 * exp(-.64*dot(q,q));
		}
	}
	paper *= 1.0 - shadow;
	ALBEDO = recover_display(OUTPUT_IS_SRGB ? paper : pow((paper+.055)/1.055,vec3(2.4)));
}
