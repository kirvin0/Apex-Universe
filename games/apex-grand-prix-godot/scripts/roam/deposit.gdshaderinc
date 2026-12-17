// Perturb the actual camera-space tangent plane by a height in metres.
// Fading the differential at silhouette angles prevents sparkling rims.
vec3 layer_normal(vec3 v,vec3 n,float h) {
	vec3 u=dFdx(v);
	vec3 w=dFdy(v);
	vec3 s=cross(w,n);
	vec3 t=cross(n,u);
	float det=dot(s,u);
	vec3 microgradient=(dFdx(h)*s+dFdy(h)*t)*(sign(det)/max(1e-10,abs(det)));
	microgradient*=smoothstep(.085,.35,abs(dot(n,normalize(v))));
	return normalize(n-microgradient*inversesqrt(1.+dot(microgradient,microgradient)*1.75));
}
