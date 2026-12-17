// Linear distance to the middle of the haul lane. A compressed twin
// band flanked by loose material crosses both exposed soil and puddles.
// New paths never require an authored centreline for physical queries.
uniform sampler2DArray passage : filter_linear_mipmap,repeat_disable;
vec3 pressure_band(vec2 key,float offset) {
	float wear=textureLod(passage,vec3(key,2.),0.).r;
	float lateral=(textureLod(passage,vec3(key,1.),0.).r*255.-128.)/32.+offset;
	float contact=abs(abs(lateral)-.875);
	float lane=1.-smoothstep(.067,.443,contact);
	return vec3(wear,lane,contact);
}
