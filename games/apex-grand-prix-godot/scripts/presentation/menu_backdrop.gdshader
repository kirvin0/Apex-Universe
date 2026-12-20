shader_type canvas_item;
render_mode unshaded;

uniform int stage = -1;
void fragment() {
	vec3 paper = vec3(.977, .974, .977);
	float mask = 1.0;
	if (stage == 0) {
		mask = max(1.0-smoothstep(.04,.23,UV.y), smoothstep(.613,.748,UV.y));
	} else if (stage == 1) {
		mask = max(smoothstep(.635,.716,UV.x),smoothstep(.648,.72,UV.y));
	} else if (stage == 2) {
		mask = max(smoothstep(.182,.228,abs(UV.x-.50)), smoothstep(.72,.83,UV.y));
	} else if (stage == 3) {
		mask = max(1.0-smoothstep(.30,.39,UV.x),smoothstep(.66,.8,UV.y));
	}
	COLOR = vec4(paper, mask);
}
