// Radiance captured at car height. The studio box keeps the window and ceiling
// reflections attached to their walls as the camera moves along the car.
uniform sampler2D venue_reflection : source_color, hint_default_black, filter_linear_mipmap, repeat_enable;
uniform bool studio = false;
// Negative selects a single panorama (garage or a circuit without sector captures).
uniform float sector_position = -1.0;

vec2 sector_uv(float index, vec2 uv, float lod) {
	vec2 guard = exp2(lod + 0.5) / vec2(textureSize(venue_reflection, 0));
	return (vec2(mod(index, 2.0), floor(index * .5)) + clamp(uv, guard, 1.0 - guard)) * .5;
}

vec3 reflected_venue(vec3 ray, vec3 position_world, float lod) {
	if (studio) {
		vec3 extent = mix(vec3(-9.4, 0.0, -14.0), vec3(14.0, 5.15, 6.86), step(vec3(0.0), ray));
		vec3 distances = (extent - position_world) / (sign(ray + vec3(0.000001)) * max(abs(ray), vec3(0.0001)));
		float travel = max(0.0, min(distances.x, min(distances.y, distances.z)));
		ray = normalize(position_world + ray * travel - vec3(0.0, 1.05, 0.0));
	}
	vec2 uv = vec2(0.5 + atan(ray.z, ray.x) / TAU, 0.5 - asin(clamp(ray.y, -1.0, 1.0)) / PI);
	if (sector_position >= 0.0) {
		float index = floor(sector_position);
		vec3 a = textureLod(venue_reflection, sector_uv(index, uv, lod), lod).rgb;
		vec3 b = textureLod(venue_reflection, sector_uv(mod(index + 1.0, 4.0), uv, lod), lod).rgb;
		return mix(a, b, smoothstep(0.0, 1.0, fract(sector_position)));
	}
	vec3 sample_color = textureLod(venue_reflection, uv, lod).rgb;
	if (studio) {
		// Recover the bright strip lights from the display-referred capture.
		sample_color *= 1.0 + 2.5 * smoothstep(.62, .90, min(sample_color.r, min(sample_color.g, sample_color.b)));
	}
	return sample_color;
}
