// Fixed object-space rest frame. Sampling never depends on the viewer,
// a steering angle or the timing of a world transform upload.
instance uniform vec4 deposit_x : instance_index(12) = vec4(1.,0.,0.,0.);
instance uniform vec4 deposit_y : instance_index(13) = vec4(0.,1.,0.,0.);
instance uniform vec4 deposit_z : instance_index(14) = vec4(0.,0.,1.,0.);
vec3 deposit_frame(vec3 v, float w) {
	vec4 p=vec4(v,w);
	return vec3(dot(deposit_x,p),dot(deposit_y,p),dot(deposit_z,p));
}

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
