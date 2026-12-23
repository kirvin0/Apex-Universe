shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
varying vec3 panel;

void vertex() {
	panel=VERTEX;
}

float fleck(vec3 v) {
	vec3 p=fract(v*vec3(.1031,.1030,.0973));
	p+=dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}

void fragment() {
	vec3 p=panel*1000.;
	float px=max(length(dFdx(p)),length(dFdy(p)));
	float filter_weight=1.-smoothstep(.47,2.,px);
	float flakes=(fleck(floor(p*1.56))-.5)*filter_weight;
	float rim=1.-clamp(dot(NORMAL,VIEW),0.,1.);
	float undercut=smoothstep(.08,.58,panel.y);
	vec3 base=mix(vec3(.0026,.041,.031),vec3(.008,.113,.083),rim);
	ALBEDO=base*(.53+.47*undercut)*(1.+.47*flakes);
	METALLIC=.71;
	ROUGHNESS=.274-.074*rim+.042*flakes;
	SPECULAR=.51;
	CLEARCOAT=.82;
	CLEARCOAT_ROUGHNESS=.165;
	AO=.42+.58*undercut;
	AO_LIGHT_AFFECT=.48;
}
