shader_type canvas_item;
render_mode unshaded;

uniform vec2 extent = vec2(1.0);
uniform vec4 paper : source_color = vec4(.99,.99,.99,.94);
uniform vec4 edge : source_color = vec4(.8,.82,.86,.54);
uniform float shear = 20.0;

void fragment() {
	vec2 p = (UV - .5) * extent;
	p.x += (UV.y - .5) * shear;
	vec2 box = .5 * extent - vec2(.5*abs(shear)+1.,1.);
	vec2 d = abs(p) - box + 7.;
	float sd = length(max(d,vec2(0.))) + min(max(d.x,d.y),0.) - 7.;
	float feather = clamp(fwidth(sd),.65,2.);
	float face = 1. - smoothstep(-feather,feather,sd);
	float keyline = smoothstep(-2.*feather,-.35*feather,sd);
	COLOR = vec4(mix(paper.rgb,edge.rgb,keyline*edge.a),face*paper.a);
}
