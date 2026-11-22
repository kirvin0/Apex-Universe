shader_type spatial;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float y = world_position.y;
	float z = world_position.z;
	float seam = 1.0 - smoothstep(0.015, 0.044, abs(fract((z + 0.65) * 0.33) - 0.5));
	float ceiling = smoothstep(2.6, 5.2, y);
	float track_side = exp(-abs(z - 6.2) * 0.25);
	float distance_from_lamp = abs(fract((z + 0.27) / 3.06) - 0.5);
	float spill = exp(-distance_from_lamp * (6.0 + ceiling*11.0)) * smoothstep(1.9,4.1,y);
	vec3 base = mix(vec3(0.017,0.034,0.050), vec3(0.038,0.077,0.108), track_side);
	ALBEDO = base * (1.0 - seam*0.30 - ceiling*0.36);
	ROUGHNESS = 0.79;
	EMISSION = vec3(0.18,0.10,0.056) * spill * 0.41;
}
