shader_type spatial;
render_mode diffuse_burley;
uniform vec3 tread_scale = vec3(1.0);
varying vec3 local;

#include "res://scripts/presentation/contact_patch.gdshaderinc"
void vertex() {
	float squash;
	VERTEX=contact_shape(VERTEX,MODEL_MATRIX,squash);
	local=VERTEX*tread_scale;
}

float rib(float d,float ring_width,float aa) {
	return 1.0-smoothstep(ring_width-aa,ring_width+aa,abs(d));
}

void fragment() {
	float r=length(local.yz);
	float x=abs(local.x);
	float aa=max(.00025,.5*max(fwidth(r),fwidth(local.x)));
	float side=smoothstep(.094,.12,x);
	float theta=atan(local.y,local.z);
	float crown=1.-side;
	// Directional mould cuts fade when the footprint spans multiple ribs.
	float fade=(1.-smoothstep(.0018,.006,aa))*(1.-smoothstep(27.,89.,spin_rate));
	float rings=(rib(r-.302,.0016,aa)+rib(r-.31,.001,aa)+rib(r-.343,.0018,aa))*side;
	float grooves=(rib(x-.031,.004,aa)+rib(x-.076,.0034,aa))*crown;
	float lug=abs(fract(theta*9.5493+3.*x)-.5);
	float slashes=rib(lug,.047,min(.49,.01+aa*19.))*smoothstep(.072,.103,x)*smoothstep(.34,.36,r);
	float gate=max(slashes,grooves)*fade;
	float rubber=.083+.024*side+.025*rings*fade-.062*gate;
	vec3 tint=vec3(.95,.96,1.04)*rubber;
	ALBEDO=OUTPUT_IS_SRGB?tint:pow(tint,vec3(2.2));
	METALLIC=0.;
	ROUGHNESS=.72-.08*side+.15*gate;
	SPECULAR=.245-.13*gate;
}
