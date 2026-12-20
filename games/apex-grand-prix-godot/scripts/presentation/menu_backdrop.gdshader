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
	} else if (stage == 3) {
		mask = max(1.0-smoothstep(.30,.39,UV.x),smoothstep(.66,.8,UV.y));
	}
	COLOR = vec4(paper.rgb, mask);
}
