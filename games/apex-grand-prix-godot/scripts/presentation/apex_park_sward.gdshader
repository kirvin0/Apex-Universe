shader_type spatial;
render_mode cull_disabled, specular_disabled, world_vertex_coords;
uniform float end_distance = 61.0;

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	float distance_fade = 1.0 - smoothstep(end_distance*.52,end_distance,distance(base,CAMERA_POSITION_WORLD));
	float height = max(0.0,VERTEX.y-base.y+.036);
	float patch = sin(dot(base.xz,vec2(.76,.38)));
	VERTEX.z += height*(.24+.17*sin(TIME*1.73+base.x*.67+base.z));
	VERTEX.y = base.y-.036+height*distance_fade*(.91+.2*patch);
	COLOR.rgb *= vec3(.99+patch*.14,1.0,.95-patch*.08);
}

void fragment() {
	NORMAL = (VIEW_MATRIX * vec4(0.0,1.0,0.0,0.0)).xyz;
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb*.095;
	ROUGHNESS = 1.0;
}
