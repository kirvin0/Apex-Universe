shader_type sky;
#include "res://scripts/roam/sunlight.gdshaderinc"
void sky() {
	vec3 d=normalize(EYEDIR);
	vec3 c=day_radiance(d,0.);
	if(AT_CUBEMAP_PASS) c=mix(vec3(.065,.065,.056),min(c,vec3(3.2)),smoothstep(-.21,.06,d.y));
	COLOR=c;
}
