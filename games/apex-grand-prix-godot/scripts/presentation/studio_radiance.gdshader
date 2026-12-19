shader_type sky;
uniform sampler2D studio_capture : source_color, filter_linear_mipmap, repeat_enable, hint_default_black;
uniform bool use_capture=false;

// Rectangular strip lights in studio space, prefiltered once by the sky.
void sky() {
	vec3 ray = EYEDIR;
	vec3 room = mix(vec3(.018,.023,.032), vec3(.15,.19,.24), smoothstep(-.2,.45,ray.y));
	vec2 ceiling = ray.xz / max(.04,ray.y);
	vec2 distance_to_strip = abs(ceiling - vec2(0.0, .32)) - vec2(1.45,.055);
	float key = 1.0-smoothstep(-.014,.04,max(distance_to_strip.x,distance_to_strip.y));
	vec2 side = abs(ceiling - vec2(-1.2,-.5)) - vec2(.08,.95);
	float fill = 1.0-smoothstep(-.015,.05,max(side.x,side.y));
	if(use_capture) {
		// Supply the blurred walls to metal, glass and rims. Exterior paint
		// separately projects the sharp panorama onto the showroom box.
		vec2 uv=vec2(.5+atan(ray.z,ray.x)/TAU,.5-asin(clamp(ray.y,-1.,1.))/PI);
		vec3 walls=textureLod(studio_capture,uv,2.).rgb;
		#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		room=mix(room,walls,.48);
#else
		room=mix(room,walls,.73);
#endif
	}
	COLOR = room + step(.04,ray.y)*(vec3(2.7,2.48,2.12)*key+vec3(.94,1.15,1.5)*fill);
}
