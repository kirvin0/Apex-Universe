shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform sampler2D shade_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D grain_map : filter_linear_mipmap, repeat_enable;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

float stripe(float t, float width, float footprint) {
	return 1. - smoothstep(width, width + max(footprint, .001), abs(t));
}

void fragment() {
	// Each face reserves one UV tile for a finish, including the ISO end doors.
	float kind = floor(UV.x);
	vec2 uv = vec2((fract(UV.x) - .05) / .9, UV.y);
	vec2 aa = max(fwidth(uv), vec2(.0001));
	vec2 edge = .5 - abs(uv - .5);
	vec3 base = COLOR.rgb;
	vec3 trim = vec3(.79,.74,.57);
	float dist = length(CAMERA_POSITION_WORLD - world);
	float fine = 1. - smoothstep(85., 255., dist);
	if (kind == 5.) {
		vec2 chart = (world.xz / vec2(1152.,640.)) + .5;
		float shade = texture(shade_map, chart).r;
		float grain = texture(grain_map, world.xz * .38).r;
		vec2 cell = world.xz / vec2(7., 8.);
		vec2 seam = abs(fract(cell + .5) - .5);
		vec2 footprint = fwidth(cell);
		float cut = max(stripe(seam.x, .004, footprint.x), stripe(seam.y, .004, footprint.y));
		base *= (.93 + .48*(grain-.28) - .16*cut*fine) * (1.-.53*shade);
	} else if (kind > .5) {
		float face = 1. - smoothstep(.055,.20,aa.y);
		float rib = cos(uv.x * 6.283185 * (kind==1. ? 46. : 28.));
		float grooves = 1. - smoothstep(.005,.024,aa.x);
		if (kind==1. || kind==2.) {
			base *= .94 + .115*rib*grooves;
			if (kind==2.) {
				float rim = max(stripe(edge.x,.018,aa.x),stripe(edge.y,.073,aa.y));
				base *= (.82+.18*(1.-uv.y)) * (1.-.37*rim*face);
				// White weight plate with a coloured corner patch.
				vec2 d = abs(uv-vec2(.13,.25));
				base = mix(base,trim,face*stripe(d.x,.068,aa.x)*stripe(d.y,.076,aa.y));
				base += vec3(.27,.19,.055)*stripe(edge.x,.023,aa.x)*stripe(edge.y,.095,aa.y)*face;
			}
		} else if (kind==3.) {
			float seam = stripe(uv.x-.5,.02,aa.x);
			float locks = stripe(abs(abs(uv.x-.5)-.25)-.13,.027,aa.x);
			base = mix(base*(1.-.57*seam),vec3(.39,.405,.38),locks*.82*face);
		} else if (kind==4.) {
			float divider = stripe(fract(uv.x*15.+.5)-.5,.04,aa.x*10.);
			base = mix(base,vec3(.21,.26,.27),divider*grooves);
			base += vec3(.065,.092,.096)*(1.-uv.y);
		} else if (kind==6.) {
			base *= .88+.10*cos(uv.y*94.)*fine;
		} else if (kind==7.) {
			base *= 1.-.81*step(.5,fract(uv.x*12.+uv.y*.6))*face;
		}
	}
	// Blender's vertex pigments are linear. Compatibility lights in sRGB.
	ALBEDO = OUTPUT_IS_SRGB ? pow(max(base, vec3(0.)), vec3(.455)) : base;
	ROUGHNESS = .87;
}
