// Convolved equirectangular survey. The basis factors and cosine kernel
// were included at bake time (see tests/bake_circuit_irradiance.py).
uniform vec3 venue_light[144];
uniform bool use_venue_light=false;

vec3 diffuse_cell(int index,vec3 n) {
	int k=index*9;
	vec3 value=venue_light[k]+venue_light[k+1]*n.x+venue_light[k+2]*n.y+venue_light[k+3]*n.z;
	value+=venue_light[k+4]*n.x*n.y+venue_light[k+5]*n.y*n.z+venue_light[k+6]*n.z*n.x;
	return value+venue_light[k+7]*(n.x*n.x-n.z*n.z)+venue_light[k+8]*(3.*n.y*n.y-1.);
}

vec4 window_light(vec3 n,float station) {
	int i=clamp(int(floor(station)),0,15);
	vec3 fill=mix(diffuse_cell(i,n),diffuse_cell((i+1)%16,n),smoothstep(0.,1.,fract(station)));
	// Mix *instead* of the corresponding share of the environment. Preserve
	// a floor for the underside where a low-order reconstruction may ring.
	return vec4(max(fill,vec3(.034,.036,.038)),.55);
}
