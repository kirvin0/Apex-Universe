shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://scripts/roam/irradiance.gdshaderinc"

// One closed loop of carriers per exhibition span. Reset behind the skirts,
// with one metre to spare at both ends. INSTANCE_CUSTOM encodes the fraction
// of one flight, not a velocity relative to the camera.
uniform sampler2D grains : filter_linear_mipmap,repeat_enable;
uniform float run;
uniform float carrier_length;
uniform float distance_along;
varying vec3 world_p;
varying vec3 texture_p;
varying float value;

void vertex() {
	float t = fract(INSTANCE_CUSTOM.r + distance_along / run);
	value = .84 + .28 * INSTANCE_CUSTOM.g;
	texture_p = VERTEX + vec3(12.0 * INSTANCE_CUSTOM.b, .0, .0);
	VERTEX.x *= .90 + .22 * INSTANCE_CUSTOM.g;
	VERTEX.y *= .71 + .42 * INSTANCE_CUSTOM.b;
	VERTEX.z = VERTEX.z * carrier_length + (t - INSTANCE_CUSTOM.r) * run;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	float m=texture(grains,texture_p.xz*.78+texture_p.y*vec2(.34,.57)).g;
	vec3 tint=COLOR.rgb * value * (.71 + .58*m);
	ALBEDO=OUTPUT_IS_SRGB?tint:pow(tint,vec3(2.2));
	IRRADIANCE=valley_fill(world_p,n,irradiance_cell(world_p,length(VERTEX)),0.,0.);
	ROUGHNESS=.88;
}
