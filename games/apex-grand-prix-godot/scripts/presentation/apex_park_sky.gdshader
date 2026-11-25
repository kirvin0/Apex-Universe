shader_type sky;

uniform sampler2D cloud_map : filter_linear_mipmap, repeat_enable;
uniform vec3 sun_direction = vec3(0.39, 0.54, 0.74);
uniform vec3 zenith : source_color = vec3(0.12, 0.37, 0.71);
uniform vec3 horizon : source_color = vec3(0.66, 0.79, 0.87);
uniform vec3 lower : source_color = vec3(0.51, 0.62, 0.69);
uniform vec3 cloud_light : source_color = vec3(1.0, 0.97, 0.89);
uniform vec3 cloud_shadow : source_color = vec3(0.55, 0.64, 0.75);

uniform sampler2D surroundings : source_color, filter_linear_mipmap, repeat_enable;
uniform bool captured_horizon = false;
uniform sampler2D visible_sky : source_color, filter_linear, repeat_enable;
uniform bool use_baked = false;
uniform bool draw_clouds = true;
uniform float cloud_cover = 1.0;

void sky() {
	float elevation = EYEDIR.y;
	vec3 sky_color;
	if (use_baked) {
		sky_color = textureLod(visible_sky, SKY_COORDS, 0.0).rgb;
	} else {
		sky_color = mix(horizon, zenith, pow(clamp(elevation * 1.65, 0.0, 1.0), 0.56));
		sky_color = mix(sky_color, lower, smoothstep(0.006, 0.23, -elevation));
		float solar_alignment = max(0.0, dot(EYEDIR, sun_direction));
		sky_color = mix(sky_color, vec3(1.0, 0.83, 0.63), pow(solar_alignment, 11.0) * 0.13);
		sky_color += vec3(1.0, 0.84, 0.65) * (pow(solar_alignment, 350.0) * 0.075 + smoothstep(0.99988, 0.99996, solar_alignment) * 0.65);
		if (draw_clouds && elevation > 0.005) {
			// Across the panorama seam the UV jumps by one whole repeat. Use
			// the wrapped gradients to avoid choosing a blurred mip on that ray.
			vec2 dx = dFdx(SKY_COORDS);
			vec2 dy = dFdy(SKY_COORDS);
			dx.x -= round(dx.x);
			dy.x -= round(dy.x);
			vec2 cloud = textureGrad(cloud_map, SKY_COORDS, dx, dy).rg;
			float lightness = smoothstep(0.19, 0.91, cloud.g + solar_alignment * 0.08);
			vec3 cumulus = mix(cloud_shadow, cloud_light, lightness);
			cumulus = mix(cumulus, horizon, (1.0 - smoothstep(0.019, 0.16, elevation)) * 0.25);
			sky_color = mix(sky_color, cumulus, cloud.r * cloud_cover);
		}
	}
	// The lighting cubemap contains local scenery below the cloud deck.
	// Camera rays still see the actual track geometry.
	if (AT_CUBEMAP_PASS && captured_horizon) {
		vec2 uv = vec2(atan(EYEDIR.z, EYEDIR.x) / TAU + 0.5, 0.5 - asin(clamp(elevation,-1.0,1.0)) / PI);
		sky_color = mix(textureLod(surroundings, uv, 0.0).rgb, sky_color, smoothstep(0.04, 0.32, elevation));
	}
	COLOR = sky_color;
}
