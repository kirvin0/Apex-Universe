shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://scripts/presentation/contact_patch.gdshaderinc"
uniform sampler2D rubber_map : source_color,hint_default_white,filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color=vec3(.118,.122,.129);
uniform float base_roughness=.74;
varying vec3 tyre;
varying float bulge;
void vertex(){
	vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz-hub.xyz;
	float width=dot(p,axle);
	float reach=length(p-width*axle);
	float displacement;
	VERTEX=contact_shape(VERTEX,MODEL_MATRIX,displacement);
	bulge=displacement;
	tyre=vec3(width,reach,atan(VERTEX.z,VERTEX.y));
}
void fragment(){
	float radial=tyre.y/max(.1,radius);
	float flank=1.-smoothstep(.945,.99,radial);
	float phase=tyre.z*9.39+abs(tyre.x)*13.;
	float footprint=max(.0006,fwidth(radial));
	float ring=1.-smoothstep(.002,.003+footprint,min(abs(radial-.884),abs(radial-.936)));
	float band=(1.-smoothstep(.0008,.0027+fwidth(tyre.x),abs(abs(tyre.x)-half_width*.445)));
	float filtering=(1.-smoothstep(.10,.51,fwidth(phase)))*(1.-smoothstep(27.,89.,spin_rate));
	float cut=(1.-smoothstep(.024,.077,abs(fract(phase)-.5)))*filtering;
	float rib=(1.-flank)*max(cut,.68*band);
	ALBEDO=tint*texture(rubber_map,UV).rgb*(1.+flank*ring*.20-.57*rib+.14*flank);
	ROUGHNESS=clamp(base_roughness+.095*rib-.093*ring*flank-.5*bulge,.47,.94);
	SPECULAR=.288;
}
