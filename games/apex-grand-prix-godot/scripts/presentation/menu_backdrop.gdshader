shader_type canvas_item;
render_mode unshaded;

uniform int stage = -1;
uniform vec4 paper : source_color = vec4(.886,.91,.937,1.);
void fragment() {
	float mask = 1.0;
	if (stage == 0) {
		mask = max(1.0-smoothstep(.04,.23,UV.y), smoothstep(.613,.748,UV.y));
	} else if (stage == 1) {
		mask = max(smoothstep(.635,.716,UV.x),smoothstep(.648,.72,UV.y));
	} else if (stage == 2) {
		mask = max(smoothstep(.182,.228,abs(UV.x-.50)), smoothstep(.72,.83,UV.y));
	} else if (stage == 4) {
		mask = max(smoothstep(.15,.22,abs(UV.x-.405)),smoothstep(.59,.715,UV.y));
	} else if (stage == 3) {
		mask = max(1.0-smoothstep(.30,.39,UV.x),smoothstep(.66,.8,UV.y));
	}
	// Keep the centre matched to the physical floor. Soft light stays in the margins.
	vec2 p = UV - vec2(.22,.04);
	float light = 1.0 - smoothstep(.0,.92, length(p));
	float cool = smoothstep(.35,1.42, length(UV - vec2(.0,.06)));
	float edge = stage < 0 ? 1.0 : smoothstep(.7,1.,mask);
	vec3 ambient = mix(vec3(1.),vec3(1.054,1.048,1.032),light);
	ambient *= mix(vec3(1.),vec3(.948,.960,.983),cool);
	COLOR = vec4(paper.rgb * mix(vec3(1.),ambient,edge), mask);
}
