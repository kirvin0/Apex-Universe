shader_type sky;

uniform sampler2D cloud_map : filter_linear_mipmap, repeat_enable;
uniform vec3 sun_direction = vec3(0.39, 0.54, 0.74);
uniform vec3 zenith : source_color = vec3(0.12, 0.37, 0.71);
uniform vec3 horizon : source_color = vec3(0.66, 0.79, 0.87);
uniform vec3 lower : source_color = vec3(0.51, 0.62, 0.69);
uniform vec3 cloud_light : source_color = vec3(1.0, 0.97, 0.89);
uniform vec3 cloud_shadow : source_color = vec3(0.55, 0.64, 0.75);
uniform vec2 cloud_scale = vec2(1.0);
uniform vec2 cloud_offset = vec2(0.0);

uniform sampler2D surroundings : source_color, filter_linear_mipmap, repeat_enable;
uniform bool captured_horizon = false;
uniform sampler2D visible_sky : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_baked = false;
uniform sampler2D cirrus : filter_linear_mipmap, repeat_enable;
uniform bool park_day_grade = false;
uniform bool draw_clouds = true;
uniform float cloud_cover = 1.0;

void sky() {
	float elevation = EYEDIR.y;
	vec3 sky_color;
	if (use_baked) {
		// The bake uses azimuth from +Z through +X and leaves the horizon level.
		// Wrap screen derivatives at the azimuth seam to avoid a blur stripe.
		vec2 uv = vec2(atan(EYEDIR.x, EYEDIR.z) / TAU + 0.5, 0.5 - asin(clamp(elevation, -1.0, 1.0)) / PI);
		uv.y = clamp(uv.y, 0.0004, 0.9996);
		vec2 dx = dFdx(uv);
		vec2 dy = dFdy(uv);
		dx.x -= round(dx.x);
		dy.x -= round(dy.x);
		sky_color = textureGrad(visible_sky, uv, dx, dy).rgb;
		if (park_day_grade) {
			float air = 1.0 - smoothstep(.01,.32,max(elevation,0.0));
			float luma = dot(sky_color, vec3(.2126,.7152,.0722));
			sky_color = mix(sky_color, vec3(luma*.97,luma*1.05,luma*1.14),air*.34);
			// Retain the brightness of cloud tops above a deeper blue sky.
			float cloud = smoothstep(.43, .95, luma);
			sky_color *= mix(mix(vec3(.34,.62,.94),vec3(.84,.99,1.08),air),vec3(1.12,1.065,.97),cloud);
			// High wind streaks in clear patches. Project on a horizontal
			// plane so the layer stays continuous across the panorama seam.
			vec2 cirrus_uv = EYEDIR.xz / max(.095,elevation) * vec2(.095,.12);
			float silk = texture(cirrus,cirrus_uv).r;
			float window = smoothstep(.09,.28,elevation)*(1.0-smoothstep(.64,.94,elevation));
			float glare = pow(max(dot(EYEDIR,sun_direction),0.0),9.0);
			sky_color = mix(sky_color,vec3(.91,.97,1.0),silk*window*(1.0-cloud)*.108);
			sky_color += vec3(.14,.096,.047)*glare*air;
		}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		// HDR textures are linear; the GL sky pass expects display-space color.
		// A soft shoulder preserves cloud detail before its 8-bit target.
		vec3 display_sky = sky_color / (vec3(1.0) + sky_color * 0.60);
		sky_color = mix(12.92 * display_sky, 1.055 * pow(display_sky, vec3(1.0 / 2.4)) - 0.055,
			step(vec3(0.0031308), display_sky));
#endif
	} else {
		sky_color = mix(horizon, zenith, pow(clamp(elevation * 2.2, 0.0, 1.0), 0.48));
		sky_color = mix(sky_color, lower, smoothstep(0.006, 0.23, -elevation));
		float solar_alignment = max(0.0, dot(EYEDIR, sun_direction));
		sky_color = mix(sky_color, vec3(1.0, 0.83, 0.63), pow(solar_alignment, 14.0) * 0.34);
		sky_color += vec3(1.0, 0.84, 0.65) * (pow(solar_alignment, 230.0) * 0.38);
		if (draw_clouds && elevation > 0.005) {
			// Across the panorama seam the UV jumps by one whole repeat. Use
			// the wrapped gradients to avoid choosing a blurred mip on that ray.
			vec2 cloud_uv = SKY_COORDS * cloud_scale + cloud_offset;
			vec2 dx = dFdx(SKY_COORDS) * cloud_scale;
			vec2 dy = dFdy(SKY_COORDS) * cloud_scale;
			dx.x -= round(dx.x);
			dy.x -= round(dy.x);
			vec2 cloud = textureGrad(cloud_map, cloud_uv, dx, dy).rg;
			float lightness = smoothstep(0.19, 0.91, cloud.g + solar_alignment * 0.08);
			// Use a second octave only on cloud-bearing rays. The folded
			// gradient keeps wisps stable at the equirectangular seam.
			vec2 veil = textureGrad(cloud_map, cloud_uv * 3.0 + .317, dx * 3.0, dy * 3.0).rg;
			float body = clamp(cloud.r + .60 * cloud.r * (veil.r - .27), 0.0, 1.0);
			vec3 cumulus = mix(cloud_shadow, cloud_light, clamp(lightness + .43 * (veil.g - .5), 0.0, 1.0));
			cumulus = mix(cumulus, horizon, (1.0 - smoothstep(0.019, 0.16, elevation)) * 0.25);
			sky_color = mix(sky_color, cumulus, body * cloud_cover);
		}
	}
	// The lighting cubemap contains local scenery below the cloud deck.
	// Camera rays still see the actual track geometry.
	if (AT_CUBEMAP_PASS && captured_horizon) {
		vec2 uv = vec2(atan(EYEDIR.z, EYEDIR.x) / TAU + 0.5, 0.5 - asin(clamp(elevation,-1.0,1.0)) / PI);
		sky_color = mix(textureLod(surroundings, uv, 0.0).rgb, sky_color, smoothstep(0.04, 0.32, elevation));
	}
	if (!AT_CUBEMAP_PASS) {
		float cosine=dot(normalize(EYEDIR),normalize(sun_direction));
		float glow=.21*pow(max(0.,cosine),73.);
		float disk=2.2*smoothstep(.999983,.999994,cosine);
		sky_color+=vec3(1.,.876,.686)*(glow+disk);
	}
	COLOR = sky_color;
}
