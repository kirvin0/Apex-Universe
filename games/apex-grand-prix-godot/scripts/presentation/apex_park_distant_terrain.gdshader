shader_type spatial;
#include "res://scripts/presentation/authored_colour.gdshaderinc"
render_mode unshaded, cull_disabled, fog_disabled;
#include "res://scripts/roam/canopy.gdshaderinc"

uniform sampler2D profile : filter_linear_mipmap,repeat_disable;
uniform sampler2D strata : filter_linear_mipmap,repeat_enable;
uniform bool crowns = false;
uniform vec3 haze_tint : source_color = vec3(.39,.51,.65);
uniform float haze_density = 0.00018;

#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
uniform bool summit = false;
uniform sampler2D mineral : filter_linear_mipmap, repeat_enable;
varying vec3 ridge;
varying vec3 flank;
#endif

varying vec3 world_p;
varying vec3 world_n;
varying float horizon_depth;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = MODEL_NORMAL_MATRIX * NORMAL;
	horizon_depth = length(world_p.xz);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	ridge = world_p;
	flank = world_n;
#endif
}

void fragment() {
	vec3 tint = COLOR.rgb;
	if (crowns) {
		vec4 stamp = canopy_sample(profile, UV, -.45);
		if (stamp.a < .24) discard;
		float detail = stamp.r / max(.1, stamp.a);
		tint *= clamp(detail * 1.36, .69, 1.26);
		tint = mix(tint, vec3(.29,.39,.37), .42);
	} else {
		// Inward faces overlap at the saddles. Keep their lighting consistent
		// as the viewer crosses around the ridgelines.
		vec3 n = normalize(world_n);
		if (dot(n.xz,world_p.xz) > 0.) n = -n;
		float light = dot(n,normalize(vec3(-.749,.530,.398)));
		float rock = mix(texture(strata,world_p.xy*.006).g,texture(strata,world_p.zy*.006).g,abs(n.x));
		float crest = smoothstep(85.,255.,world_p.y);
		tint *= mix(.76,1.22,light*.5+.5) * (1.+(rock-.32)*1.25*crest);
		float ledge = smoothstep(.46,.93,n.y+rock*.31) * smoothstep(293.,430.,world_p.y);
		tint = mix(tint, vec3(.91,.91,.89), ledge*.69);
		tint += vec3(.17,.135,.09) * smoothstep(.04,.90,light) * crest;
		tint = mix(tint, vec3(.16,.235,.22), .27*(1.-crest));
	}

	float haze = clamp(1.0-exp(-haze_density*horizon_depth),0.0,.42);
	float range = smoothstep(1640.,2100.,length(world_p.xz));
	float mist = 1.0-smoothstep(55.,290.,world_p.y);
	float air_density = min(.64,haze+range*(.045+.23*mist));
	vec3 air = mix(haze_tint,vec3(.74,.82,.89),range*mist);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// The Blender horizon palette is already scene-linear. Only the small
	// snow swatch below is display-authored and needs decoding here.
	vec3 paint = tint;
	if (summit && !crowns) {
		vec2 chart = ridge.xz + ridge.y * vec2(.37,-.53);
		float grain = texture(mineral,chart * .0035).r;
		float scree = texture(mineral,chart * .016).r;
		float ledge = .59*grain + .41*scree - .5;
		float altitude = ridge.y + ledge*119. - 86.*(1.-abs(normalize(flank).y));
		float cap = smoothstep(328.,439.,altitude);
		paint = mix(paint*clamp(1.0+.54*ledge,.65,1.22),art_to_scene(vec3(.39,.50,.61)),cap*.62);
	}
	ALBEDO = paint*(1.0-air_density);
	EMISSION = air*vec3(.59,.83,1.08)*air_density;
#else
	ALBEDO = mix(tint,air,air_density);
#endif
	ROUGHNESS = 1.0;
}
