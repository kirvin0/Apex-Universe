shader_type spatial;
render_mode world_vertex_coords, cull_disabled, diffuse_lambert_wrap, specular_disabled;
#include "res://scripts/presentation/gust.gdshaderinc"
#include "res://scripts/roam/canopy.gdshaderinc"

uniform sampler2D needles : filter_linear_mipmap, repeat_disable;
uniform sampler2D profile : filter_linear_mipmap, repeat_disable;
uniform sampler2D bark : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 light_field;
varying float cap;
varying float coverage;

void vertex() {
	vec3 pivot = MODEL_MATRIX[3].xyz;
	float d = distance(pivot,CAMERA_POSITION_WORLD);
	float seed = fract(dot(pivot.xz,vec2(.1271,.3173)));
	float h = max(0.,VERTEX.y-pivot.y);
	float slot = floor(UV2.x+.0002);
	// Only paired forest batches carry a transition band in metres.
	// Resolve against this pass's camera, including the cockpit mirrors.
	coverage = 1.;
	if (INSTANCE_CUSTOM.x > 4.) {
		float profile_weight = smoothstep(INSTANCE_CUSTOM.x,INSTANCE_CUSTOM.y,d);
		coverage = slot < -.5 ? profile_weight : 1.-profile_weight;
	}
	// The horizontal crown capture only belongs in aerial views.
	cap = slot < -1.5 ? smoothstep(.12,.38,(CAMERA_POSITION_WORLD.y-VERTEX.y)/max(d,.01)) : 1.;
	float socket = (UV2.x-slot)*64.;
	UV2.x = slot;
	float flex = smoothstep(.5,13.,h);
	if (slot == 4. || slot == 6.) flex = smoothstep(.04,1.4,h)*.47;
	if (cap <= 0. || coverage <= 0.) {
		VERTEX = pivot;
	} else if (d < 245.) {
		// The captured trunk is already visible as the solid bark tapers.
		if (coverage < .26 && (slot == 1. || slot == 2. || slot == 7.)) {
			VERTEX.xz = mix(pivot.xz,VERTEX.xz,smoothstep(0.,.26,coverage));
		}
		float response = .17*flex;
		if (slot == 0. && d < 72.) {
			float tip = smoothstep(.18,.93,1.-fract(UV.y*4.));
			response += .026*tip*sin(breeze_frame.z*4.1+socket+seed*19.)*(1.-smoothstep(24.,72.,d));
		}
		VERTEX.xz += elastic(breeze_at(pivot,.27+seed*.24,breeze_stamp(pivot)))*response*(1.-smoothstep(130.,245.,d));
	}
	light_field = vec3(seed,d,smoothstep(.0,8.,h));
}

void fragment() {
	float slot = UV2.x;
	float seed = light_field.x;
	vec3 tint = COLOR.rgb;
	float tissue = 0.;
	vec3 n = NORMAL;
	if (slot == 1. || slot == 2. || slot == 7.) {
		tint = texture(bark,UV).rgb;
		if (slot == 2.) tint = mix(tint,vec3(.67,.66,.59),smoothstep(.09,.5,tint.r)*.83);
	} else {
		bool distant = slot < -.5;
		vec4 stamp = distant ? canopy_sample(profile,UV,-.45) : canopy_sample(needles,UV,-.43);
		if (cap < 1. && needle_rank(FRAGCOORD.xy) >= cap) discard;
		float limit = distant ? mix(.41,.235,smoothstep(75.,730.,light_field.y)) : mix(.43,.23,smoothstep(7.,95.,light_field.y));
		// Erode the translucent tips first. Pigment anchors this transition
		// to each spray instead of introducing a moving screen-space pattern.
		if (canopy_cover(stamp,limit,coverage,UV*(distant?2048.:1024.)) < 0.) discard;
		stamp.rgb /= max(.1,stamp.a);
		tissue = stamp.b;
		tint = canopy_hue(mix(tint,vec3(.35,.25,.164),stamp.g*.87),seed,stamp.g);
		tint *= clamp(stamp.r*1.54,.26,1.45);
		if (!OUTPUT_IS_SRGB) tint = pow(tint,vec3(2.18));
		if (!FRONT_FACING && !distant) n = -n;
		n = normalize(n + VIEW_MATRIX[1].xyz*.45);
	}
	ALBEDO = tint * max(.38,UV2.y) * mix(.79,1.09,light_field.z) * (.93+.16*seed);
	NORMAL = n;
	BACKLIGHT = leaf_bounce(ALBEDO,tissue);
	ROUGHNESS = .91;
}
