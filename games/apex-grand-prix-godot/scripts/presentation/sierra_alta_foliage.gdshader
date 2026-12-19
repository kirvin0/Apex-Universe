shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

#include "res://scripts/presentation/gust.gdshaderinc"
uniform float wind_rate = 0.74;
uniform float wind_strength = 0.085;
uniform sampler2D needles : filter_linear_mipmap, repeat_enable;
varying vec3 foliage_color;
varying vec2 branch;

void vertex() {
	float breeze_time=breeze_stamp(INV_VIEW_MATRIX[3].xyz);
	vec3 world_origin = MODEL_MATRIX[3].xyz;
	vec3 p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	branch = p.xz + p.y * vec2(.61, .57);
	float height_weight = smoothstep(0.45, 10.5, VERTEX.y);
	float phase = breeze_time * wind_rate + world_origin.x * 0.097 + world_origin.z * 0.071 + VERTEX.y * 0.24;
	float gust = sin(phase) * 0.74 + sin(phase * 0.57 + 1.8) * 0.26;
	vec2 lean=elastic(breeze_at(world_origin,.46,breeze_time))*wind_strength*height_weight*(.68+.21*gust);
	mat3 axes=mat3(MODEL_MATRIX);
	vec3 gain=vec3(dot(axes[0],axes[0]),dot(axes[1],axes[1]),dot(axes[2],axes[2]));
	VERTEX+=transpose(axes)*vec3(lean.x,0.,lean.y)/max(vec3(.001),gain);
	foliage_color = COLOR.rgb;
}

void fragment() {
	float tips = smoothstep(.22,.82,texture(needles,branch*.38).r);
	ALBEDO = foliage_color * mix(vec3(.38,.53,.58),vec3(.94,1.08,.94),tips);
	ROUGHNESS = 0.91;
}
