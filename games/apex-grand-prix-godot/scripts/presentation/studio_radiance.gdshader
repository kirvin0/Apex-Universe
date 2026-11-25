shader_type sky;

// Rectangular strip lights in studio space, prefiltered once by the sky.
void sky() {
	vec3 ray = EYEDIR;
	vec3 room = mix(vec3(.018,.023,.032), vec3(.15,.19,.24), smoothstep(-.2,.45,ray.y));
	vec2 ceiling = ray.xz / max(.04,ray.y);
	vec2 distance_to_strip = abs(ceiling - vec2(0.0, .32)) - vec2(1.45,.055);
	float key = 1.0-smoothstep(-.014,.04,max(distance_to_strip.x,distance_to_strip.y));
	vec2 side = abs(ceiling - vec2(-1.2,-.5)) - vec2(.08,.95);
	float fill = 1.0-smoothstep(-.015,.05,max(side.x,side.y));
	COLOR = room + step(.04,ray.y)*(vec3(2.7,2.48,2.12)*key+vec3(.94,1.15,1.5)*fill);
}
