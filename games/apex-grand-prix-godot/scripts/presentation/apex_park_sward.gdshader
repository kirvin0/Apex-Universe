shader_type spatial;
#include "res://scripts/presentation/authored_colour.gdshaderinc"
render_mode cull_disabled, specular_disabled, world_vertex_coords;
#include "res://scripts/presentation/gust.gdshaderinc"
uniform float end_distance = 61.0;

void vertex() {
	float breeze_time=breeze_stamp(INV_VIEW_MATRIX[3].xyz);
	vec3 base = MODEL_MATRIX[3].xyz;
	float distance_fade = 1.0 - smoothstep(end_distance*.52,end_distance,distance(base,CAMERA_POSITION_WORLD));
	bool authored_plant = UV2.x >= 0.0;
	float variant = floor(INSTANCE_CUSTOM.x*6.0);
	bool selected = !authored_plant || (abs(UV2.x-variant)<.25 && UV2.y<=INSTANCE_CUSTOM.z);
	if (!selected) {
		// Collapse unused atlas variants before rasterization so one combined
		// mesh and one MultiMesh draw can carry every plant mix.
		VERTEX = vec3(base.x,base.y-.036,base.z);
	} else {
		float height = max(0.0,VERTEX.y-base.y+.036);
		float patch = sin(dot(base.xz,vec2(.76,.38)) + INSTANCE_CUSTOM.y*2.7);
		float phase = INSTANCE_CUSTOM.w*6.28318;
		// Inherit the same pause, direction and gust as airborne dust.
		vec2 wind=elastic(breeze_at(base,.09,breeze_time));
		float tremor=sin(breeze_time*1.73+base.x*.67+base.z+phase);
		VERTEX.xz += height*wind*(.139+.063*tremor);
		VERTEX.y = base.y-.036+height*distance_fade*(.91+.2*patch);
		COLOR.rgb *= mix(vec3(.96,.98,.94),vec3(1.03,1.0,.93),INSTANCE_CUSTOM.y);
		COLOR.rgb *= vec3(.99+patch*.06,1.0,.98-patch*.035);
	}
}

void fragment() {
	if (!FRONT_FACING) NORMAL = -NORMAL;
	NORMAL = normalize(NORMAL);
	ALBEDO = art_to_scene(COLOR.rgb);
	EMISSION = ALBEDO*(OUTPUT_IS_SRGB?.055:.023);
	ROUGHNESS = 1.0;
}
