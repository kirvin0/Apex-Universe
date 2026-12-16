shader_type canvas_item;
render_mode unshaded;
uniform int stage = -1;

void fragment() {
	vec3 ink = vec3(.034, .047, .071);
	float alpha = 1.0;
	if (stage == 0) {
		float reading = 1.0 - smoothstep(.16,.53,UV.x);
		float floor_fade = smoothstep(.53,.96,UV.y);
		alpha = max(.96 * reading, .94 * floor_fade);
		alpha = max(alpha,.46 * (1.0 - smoothstep(.06,.3,UV.y)));
	} else if (stage == 1) {
		float right = smoothstep(.64,.86,UV.x);
		float top = 1.0 - smoothstep(.13,.35,UV.y);
		alpha = max(.80 * right, max(.77 * top, .90 * smoothstep(.58,.78,UV.y)));
	} else if (stage == 2) {
		float sides = smoothstep(.145,.271,abs(UV.x-.50));
		float top = 1.0 - smoothstep(.23,.41,UV.y);
		alpha = mix(.04,.985,max(sides,max(top,smoothstep(.57,.84,UV.y))));
	} else if (stage == 3) {
		float left = 1.0 - smoothstep(.24,.63,UV.x);
		float top = 1.0 - smoothstep(.02,.35,UV.y);
		float floor = smoothstep(.61,.97,UV.y);
		float vignette = smoothstep(.41,.84,length(UV - vec2(.67,.45)));
		ink += vec3(.018,.037,.056) * (1. - UV.y) * left;
		alpha = max(.975 * left, max(.91 * top,.96 * floor));
		alpha = mix(alpha,.985,vignette*.39);
	} else {
		float field = 1.0 - smoothstep(.06,.78,distance(UV*vec2(.88,1.),vec2(.66,.03)));
		ink += vec3(.07,.094,.133)*field;
		float diagonal = (UV.x + UV.y*.29) * 28.;
		float bands = smoothstep(.01,.04,fract(diagonal)) - smoothstep(.54,.57,fract(diagonal));
		ink += vec3(.019,.026,.037) * bands * smoothstep(.65,1.1,UV.x) * (1.-smoothstep(.0,.54,UV.y));
	}
	COLOR = vec4(ink, alpha);
}
