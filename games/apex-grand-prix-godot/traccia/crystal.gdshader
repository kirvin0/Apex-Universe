shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;

// Both surfaces of a single sheet. The cabin gets clear laminated glass,
// the exterior sees the sky reflected over a much darker interior.
uniform bool door = false;
uniform float travel = 0.0;
varying float border;
varying float band;
varying float upper;
void vertex(){
	float z=VERTEX.z;
	upper=1.;
	if(door){
		float sill=.821-.014*(z+.42)*(z+.42);
		float gap=VERTEX.y-sill;
		float h=max(.001,gap-travel);
		float track=.765+.031*(z+.45)*(z+.45);
		float ratio=clamp(h/max(.001,gap),0.,1.);
		VERTEX.x=mix(sign(VERTEX.x)*track,VERTEX.x,ratio);
		VERTEX.y=sill+h;
		border=h;
		upper=gap>.002?0.:1.;
		band=0.;
	}else{
		border=z<-.5 ? min(z+1.79,-.954-z) : min(z+.020,.556-z);
		band=z<-.5 ? 0. : 1.-smoothstep(.0,.118,z+.02);
	}
}
void fragment(){
	float edge=1.-smoothstep(.006,.019,border);
	float fresnel=pow(1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.),3.);
	float film=door?.105:.042;
	float bevel=(1.-smoothstep(.0,.003,upper*max(.04,border)))*smoothstep(.01,.055,travel);
	ALBEDO=mix(vec3(.017,.041,.046),vec3(.004,.008,.009),edge);
	ALBEDO=mix(ALBEDO,vec3(.11,.22,.21),bevel);
	ROUGHNESS=FRONT_FACING?.092:.16;
	METALLIC=FRONT_FACING?.22:0.;
	SPECULAR=FRONT_FACING?.51:.16;
	float inner=film+.14*fresnel+.14*band;
	float outer=(door?.53:.42)+.39*fresnel+.19*band;
	ALPHA=mix(FRONT_FACING ? outer : inner,.91,max(edge,bevel));
}
