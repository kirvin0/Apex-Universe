shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;
#include "res://scripts/roam/civil_light.gdshaderinc"

void vertex() {
	if (int(UV.x+.5)==GLASS) suspension(VERTEX,NORMAL,spring.xy);
}
uniform float presence = 1.;
void fragment() {
	if (int(UV.x+.5)==SHADE) {
		vec2 edge=smoothstep(vec2(.49),vec2(.215),abs(UV2-.5));
		ALBEDO=vec3(.004,.006,.008);
		ALPHA=.71*edge.x*edge.y;
		ROUGHNESS=1.;
		SPECULAR=0.;
	} else {
		float fresnel=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
		ALBEDO=vec3(.031,.063,.078);
		METALLIC=.19;
		ROUGHNESS=.12;
		SPECULAR=.61;
		ALPHA=.236+.45*fresnel+.039*float(int(finish.w)%3);
	}
	ALPHA *= presence;
}
