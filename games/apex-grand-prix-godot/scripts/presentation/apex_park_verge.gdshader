shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "res://scripts/presentation/apex_park_landscape.gdshaderinc"

uniform sampler2D turf_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sward : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 meadow_position;

void vertex() {
	meadow_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float lateral = abs(UV.x * 11.0 - 12.6);
	float station = UV.y * 11.0;
	float speckle = texture(turf_detail, meadow_position * 1.36).r - .86;
	float tussocks = texture(turf_detail, meadow_position * .19).r - .86;
	float mowing = cos(lateral * 3.8 + sin(station * .018) * .23);
	float variation = 1.0 + speckle * 2.14 + tussocks * 1.73 + mowing * .045;
	float road_edge = 1.0 - smoothstep(7.36, 8.77, lateral);
	float wall_base = smoothstep(11.8, 12.56, lateral);
	vec3 lawn = mix(vec3(.105, .174, .058), vec3(.148, .214, .088), mowing * .5 + .5);
	float worn = smoothstep(-.14,.11,tussocks + speckle*.39);
	lawn = mix(lawn, vec3(.243,.236,.127), worn * .33);
	lawn *= mix(vec3(.76,.93,1.02),vec3(1.38,1.18,.74),smoothstep(-.075,.055,tussocks));
	lawn = mix(lawn, vec3(.121, .146, .064), road_edge*.46 + wall_base*.46);
	// Preserve the familiar short grass, but blend its palette with the
	// corresponding meadow, limestone and woodland beyond the fence.
	vec3 districts = park_landscape_weights(meadow_position);
	lawn *= mix(vec3(1.0), vec3(1.27, 1.12, .78), districts.x);
	lawn = mix(lawn, lawn * vec3(1.20, 1.02, .87), districts.y);
	lawn *= mix(vec3(1.0), vec3(.76, .93, 1.13), districts.z);
	// Broken limestone fines at the asphalt shoulder and shaded fence foot.
	float fines = smoothstep(-.105,.075,tussocks + .6*speckle);
	vec3 detail = texture(sward,meadow_position*.53).rgb;
	vec3 broad = texture(sward,meadow_position*.085).rgb;
	float gravel = 1.0 - smoothstep(8.96,9.12+.32*broad.g+.12*detail.b,lateral);
	lawn *= (1.0+(detail.r-.5)*.81+(broad.g-.5)*.68);
	lawn *= mix(vec3(.59,.87,1.07),vec3(1.07,1.04,.81),detail.g);
	lawn *= .84+.23*smoothstep(9.12,9.52,lateral);
	fines = mix(fines,detail.b,.79);
	lawn = mix(lawn, mix(vec3(.18,.15,.105),vec3(.39,.34,.25),fines), gravel*.88);
	ALBEDO = lawn * variation * (1.0-.42*wall_base);
	ROUGHNESS = 1.0;
}
