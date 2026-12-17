shader_type spatial;
render_mode cull_disabled, specular_disabled, world_vertex_coords;
uniform float end_distance = 61.0;

void vertex() {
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
		VERTEX.z += height*(.19+.13*sin(TIME*1.73+base.x*.67+base.z+phase));
		VERTEX.y = base.y-.036+height*distance_fade*(.91+.2*patch);
		COLOR.rgb *= mix(vec3(.96,.98,.94),vec3(1.03,1.0,.93),INSTANCE_CUSTOM.y);
		COLOR.rgb *= vec3(.99+patch*.06,1.0,.98-patch*.035);
	}
}

void fragment() {
	if (!FRONT_FACING) NORMAL = -NORMAL;
	NORMAL = normalize(NORMAL);
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb*.055;
	ROUGHNESS = 1.0;
}
