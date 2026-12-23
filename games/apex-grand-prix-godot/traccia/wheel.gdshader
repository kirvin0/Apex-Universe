shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform bool tyre;
varying vec3 rest;
varying vec3 radial;
varying vec3 axial;

void vertex() {
	rest=VERTEX;
	radial=mat3(MODELVIEW_MATRIX)*vec3(0.,VERTEX.yz);
	axial=mat3(MODELVIEW_MATRIX)*vec3(sign(VERTEX.x),0.,0.);
}

// Repeating mould features disappear progressively before they alias.
float recess(float x,float width,float footprint){
	float d=abs(fract(x+.5)-.5);
	float aa=clamp(footprint*.42,.009,.29);
	return (1.-smoothstep(width-aa,width+aa,d))*(1.-smoothstep(.26,.65,footprint));
}
void fragment(){
	vec3 p=rest*1000.;
	float radius=max(.01,length(p.yz));
	vec3 r=radial*1000./radius;
	float pixel=max(length(dFdx(p)),length(dFdy(p)));
	float angle=atan(p.z,p.y)*.15915494;
	float tangential=pixel/(radius*6.283185);
	if(tyre) {
		float tread=smoothstep(332.,352.,radius);
		float w=abs(p.x);
		float grooves=recess(p.x/44.+.5,.083,pixel/44.);
		float cut=recess(angle*68.+w*.008-.31*sin(w*.05),.063,tangential*68.);
		float shoulder=smoothstep(49.,92.,w)*smoothstep(324.,343.,radius);
		float gap=max(grooves*(1.-smoothstep(75.,86.,w))*tread,cut*max(tread*.72,shoulder));
		float bead=recess((radius-280.)/4.5,.16,pixel/4.5)*(1.-smoothstep(292.,294.,radius));
		float striae=recess(angle*228.,.24,tangential*228.)*smoothstep(294.,296.,radius)*(1.-smoothstep(313.,315.,radius));
		float mould=(1.-smoothstep(.69,1.56,abs(radius-321.)))+(1.-smoothstep(.52,1.2,abs(radius-317.)));
		float texture_fade=1.-smoothstep(.7,3.8,pixel);
		float relief=gap+.17*striae+.2*bead-.25*mould;
		float face=1.-.82*gap-.21*bead-.12*striae+.19*mould*texture_fade;
		ALBEDO=mix(vec3(.016,.017,.019),vec3(.023,.024,.024),tread)*face;
		NORMAL=normalize(NORMAL+.45*vec3(dFdx(relief),-dFdy(relief),0.));
		AO=1.-.68*gap;
		SPECULAR=.245;
		ROUGHNESS=.57+.18*tread+.18*gap;
	} else {
		float line=sin(radius*8.6)*(1.-smoothstep(.22,.6,pixel));
		float wide=sin(radius*2.7)*(1.-smoothstep(.63,1.6,pixel));
		float brush=.46*line+.54*wide;
		float cone=1.-smoothstep(163.,173.,radius);
		// Lathe finish, recessed centre and satin tooling on vent flanks.
		float facing=clamp(dot(NORMAL,axial),0.,1.);
		float shadow=smoothstep(34.,61.,radius)*smoothstep(52.,111.,abs(p.x));
		vec3 silver=mix(vec3(.065,.057,.05),vec3(.495,.448,.395),facing);
		vec3 tangent=cross(axial,r);
		float azimuth=dot(tangent,VIEW);
		float rise=dot(r,VIEW);
		float directionality=smoothstep(.003,.032,azimuth*azimuth+rise*rise);
		float polish=rise*rise/max(.001,rise*rise+azimuth*azimuth);
		silver*=mix(1.,.58+.79*polish,cone*directionality);
		ALBEDO=silver*(.71+.29*shadow)*(1.+.08*brush);
		METALLIC=.915;
		ROUGHNESS=.249+.122*cone+.042*brush;
		NORMAL=normalize(NORMAL+r*(.036*brush+.01)*facing);
		AO=.42+.58*shadow;
		SPECULAR=.52;
	}
}
