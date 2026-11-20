shader_type sky;

uniform sampler2D cloud_map : filter_linear_mipmap, repeat_enable;
uniform vec3 zenith : source_color = vec3(0.14, 0.43, 0.80);
uniform vec3 horizon : source_color = vec3(0.70, 0.84, 0.93);
uniform vec3 lower : source_color = vec3(0.51, 0.62, 0.69);
uniform vec3 cloud_light : source_color = vec3(1.0, 0.98, 0.93);
uniform vec3 cloud_shadow : source_color = vec3(0.67, 0.75, 0.84);

void sky() {
	float elevation = EYEDIR.y;
	vec3 sky_color = mix(horizon, zenith, pow(clamp(elevation * 2.1, 0.0, 1.0), 0.46));
	sky_color = mix(sky_color, lower, smoothstep(0.006, 0.23, -elevation));
	if (elevation > 0.005) {
		// Across the panorama seam the UV jumps by one whole repeat. Use
		// the wrapped gradients to avoid choosing a blurred mip on that ray.
		vec2 dx = dFdx(SKY_COORDS);
		vec2 dy = dFdy(SKY_COORDS);
		dx.x -= round(dx.x);
		dy.x -= round(dy.x);
		vec2 cloud = textureGrad(cloud_map, SKY_COORDS, dx, dy).rg;
		float lightness = smoothstep(0.05, 0.90, cloud.g);
		sky_color = mix(sky_color, mix(cloud_shadow, cloud_light, lightness), cloud.r);
	}
	COLOR = sky_color;
}
