shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled;

// The ribbon follows the road in world metres. Slight breaks in the deposit
// follow both the contact patch and the aggregate underneath it.
uniform float elapsed = 0.;
varying vec2 road_position;
float hash_2d(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float noise_2d(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash_2d(cell), hash_2d(cell + vec2(1.0, 0.0)), f.x),
		mix(hash_2d(cell + vec2(0.0, 1.0)), hash_2d(cell + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	road_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	float patch = noise_2d(vec2(UV.x * 4.1, UV.y * 1.7));
	// Stretched deposits follow the tyre, while the little gaps stay put
	// on the asphalt. Suppress sub-pixel streaks in mirrors and at range.
	float across = UV.x + (patch - .5) * .046;
	float footprint = fwidth(UV.x);
	float streak = mix(noise_2d(vec2(across * 15., UV.y * .9)), .5, smoothstep(.024, .093, footprint));
	float trails = mix(noise_2d(vec2(across * 39., UV.y * 1.5)), .5, smoothstep(.008, .034, footprint));
	float grain = noise_2d(road_position * 46.0);
	float resolved = 1.0 - smoothstep(0.35, 1.5, max(fwidth(road_position.x), fwidth(road_position.y)) * 46.0);
	grain = mix(0.5, grain, resolved);
	float edge = min(UV.x, 1. - UV.x);
	float shoulder = smoothstep(.0, .13, edge) * smoothstep(.0, .17, edge + .15 * (patch - .5) + .064 * (grain - .5));
	float pressure = .41 * streak + .28 * trails + .15 * patch + .16 * grain;
	float coverage = smoothstep(.22, .78, pressure + COLOR.a * .27);
	ALBEDO = vec3(.022, .023, .024);
	ROUGHNESS = mix(.96, .72, coverage * COLOR.a);
	ALPHA = COLOR.a * shoulder * coverage;
	if (UV2.y>.5 && elapsed>0.) {
		float water=1.-step(1.5,UV2.y);
		float alive=1.-smoothstep(1.,mix(67.,18.,water),elapsed-UV2.x);
		float grooves=1.-smoothstep(.06,.17,abs(fract(UV.x*3.8)-.5));
		float toe=1.-smoothstep(.07,.22,abs(fract(UV.y*10.-edge*.94)-.5));
		ALBEDO=mix(vec3(.113,.071,.036),vec3(.012,.017,.024),water);
		ROUGHNESS=mix(.89,.22,water);
		SPECULAR=.52;
		ALPHA*=alive*(1.-(.55*grooves+.39*toe)*(1.-smoothstep(.06,.23,footprint)));
	}
}
