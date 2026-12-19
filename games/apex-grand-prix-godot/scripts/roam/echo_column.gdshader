shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled, fog_disabled;

uniform float phase;
uniform float charge;
varying vec3 axial;

void vertex() {
	axial = VERTEX;
}

void fragment() {
	// Coordinates in the tapered column's frame, not the camera. The two
	// transparent faces have independent filaments, even looking straight up.
	vec2 dir = normalize(axial.xz);
	float y = 1.0 - UV.y;
	float ripples = dot(dir,vec2(4.0,7.0)) + 0.62*sin(6.0*y - phase*1.41);
	float strand = sin(6.0*ripples + 2.0*sin(11.0*dir.x + phase*0.8)) * 0.5 + 0.5;
	float swathe = sin(1.7*ripples + phase + y*3.0)*0.5 + 0.5;
	float streak = pow(strand,10.0) * swathe;
	float scan = 1.0 - smoothstep(0.0,0.036,abs(fract(y*1.5-phase*0.58)-0.5));
	float falloff = smoothstep(0.065,0.34,y);
	float soft = pow(abs(dot(NORMAL,VIEW)),0.43);
	ALBEDO = mix(vec3(0.025,0.51,0.78),vec3(0.29,1.0,0.89),swathe);
	ALPHA = charge * falloff * (0.038 + soft*(0.095 + 0.14*swathe + 0.22*streak + 0.143*scan)) * (0.49 + 0.84*y*y);
}
