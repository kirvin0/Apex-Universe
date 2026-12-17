// Windscreen plane in model space. Blade and cleaning masks share this linkage.
uniform vec3 sill;
uniform vec3 slope;
uniform vec4 arc0;
uniform vec4 arc1;
uniform vec4 link0;
uniform vec4 link1;
float extension(vec4 link,float theta){
	float extra=link.z*smoothstep(.15,1.,sin(theta));
	if(link.w>.0)extra=min(extra,link.w/max(.25,sin(theta)-.23708*cos(theta))-link.y);
	return extra;
}
