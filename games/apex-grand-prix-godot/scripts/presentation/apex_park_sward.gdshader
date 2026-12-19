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
		// Keep the authored dark and mid-green mixes. The last two atlas
		// silhouettes were painted warmer than the rest and read as yellow
		// spots against the continuous verge, so bring them back into the same
		// natural green range while retaining their vertex-painted detail.
		float warm_atlas_mix = step(3.5, UV2.x);
		COLOR.rgb *= mix(vec3(1.0), vec3(.76,.91,.61), warm_atlas_mix);
		// Small per-patch variation should change foliage brightness, not hue.
		COLOR.rgb *= mix(vec3(.97,.99,.96),vec3(1.01,1.0,.97),INSTANCE_CUSTOM.y);
		COLOR.rgb *= vec3(1.0+patch*.025,1.0,.995-patch*.01);
		// A cool green grade keeps sunlit blade tips from reading as yellow.
		COLOR.rgb *= vec3(.93,.96,1.02);
	}
}

void fragment() {
	if (!FRONT_FACING) NORMAL = -NORMAL;
	NORMAL = normalize(NORMAL);
	ALBEDO = art_to_scene(COLOR.rgb);
	EMISSION = ALBEDO*(OUTPUT_IS_SRGB?.035:.012);
	ROUGHNESS = 1.0;
}
