shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Wheel-local metres. Preserve the three physically cut main channels
// and add moulded sidewall ribs and transverse sipes between the channels.
varying vec3 radial;

#include "res://scripts/presentation/contact_patch.gdshaderinc"
void vertex() {
	float squash;
	VERTEX=contact_shape(VERTEX,MODEL_MATRIX,squash);
	radial = VERTEX;
}

float rib(float radial_m, float centre, float width, float footprint) {
	return 1.0 - smoothstep(width, width + footprint, abs(radial_m - centre));
}

uniform bool driving=false;
void fragment() {
	float r = length(radial.yz);
	float shoulder = abs(radial.x);
	float footprint = max(fwidth(r), .00025);
	float angle = atan(radial.z, radial.y) / TAU;
	float flank = 1.0 - smoothstep(.301,.326,r);
	float mould = rib(r,.268,.0008,footprint) + rib(r,.301,.00085,footprint);
	float bead = rib(r,.259,.0011,footprint) + rib(r,.297,.0004,footprint);
	float phase = angle * 57. + 13. * shoulder + (radial.x > 0.0 ? .5 : 0.);
	float coverage = (1.0 - smoothstep(.08,.51,fwidth(phase)))*(1.-smoothstep(27.,89.,spin_rate));
	float groove = (1.0 - smoothstep(.024,.068,abs(fract(phase) - .5))) * coverage;
	float shoulder_cut = groove * smoothstep(.019,.084,shoulder) * (1.0 - flank);
	float side = .85 + .25 * smoothstep(.263,.30,r) - .35 * bead + .32 * mould;
	vec3 rubber = OUTPUT_IS_SRGB ? vec3(.128,.134,.144) : vec3(.015,.016,.018);
	vec3 compound = rubber * mix(.91,side,flank);
	ALBEDO = compound * (1.0 - .78 * shoulder_cut);
	ROUGHNESS = .65 + shoulder_cut * .28 + .07 * (1.0 - flank) - .09 * mould;
	SPECULAR = driving?.284:.31;
	if(driving){
		ROUGHNESS+=.073*(1.-coverage)-.029*flank;
		ALBEDO*=1.+.117*flank;
	}
}
