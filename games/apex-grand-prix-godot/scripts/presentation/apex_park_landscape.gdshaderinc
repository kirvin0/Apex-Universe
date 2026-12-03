// Shared, softly blended palettes. These are landscape districts, not timing splits.
vec3 park_landscape_weights(vec2 field) {
	float meadow = smoothstep(285.0, 418.0, field.x) * smoothstep(-175.0, 16.0, field.y);
	float ridge = (1.0 - smoothstep(-325.0, -144.0, field.y)) * smoothstep(-246.0, -57.0, field.x);
	float woodland = (1.0 - smoothstep(-386.0, -200.0, field.x)) * (1.0 - smoothstep(113.0, 220.0, field.y));
	return vec3(meadow, ridge, woodland);
}
