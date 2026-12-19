#include "res://scripts/presentation/gust.gdshaderinc"
uniform sampler2D habitat : filter_linear,repeat_disable;
float openness(vec3 root) {
	float closed=textureLod(habitat,(root.xz+2050.)/4096.,0.).g;
	return (.99-.42*closed)*(.91+.42*smoothstep(121.,441.,root.y));
}
// Shared by the stem mesh, its crown impostor and the silhouette cast.
vec2 bole_offset(vec3 root,float h,float seed,float d,float stamp){
	if(d>305.)return vec2(0.);
	vec2 wind=elastic(breeze_at(root,.42+.48*seed,stamp))*openness(root);
	return wind*(.052+.046*seed)*min(h*h*.0041,1.51)*(1.-smoothstep(117.,305.,d));
}
