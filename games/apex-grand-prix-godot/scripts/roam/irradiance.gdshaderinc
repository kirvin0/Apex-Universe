// Linear irradiance for the upper surface surveyed in Blackstone. RG holds
// sqrt(diffuse bounce * 1.7), B distant mountain occlusion, A visible sky.
// The same texel is sampled by terrain, architecture, glazing and paint.
// The engine multiplies IRRADIANCE by the linear albedo *after* this stage.
uniform sampler2D diffuse_field : filter_linear_mipmap,repeat_disable,hint_default_white;
uniform float local_fill=0.0;

vec4 irradiance_cell(vec3 p,float metres){
	vec2 uv=(p.xz+2050.)*(1./4096.);
	return textureLod(diffuse_field,uv,clamp(log2(max(1.,metres*.003)),0.,4.));
}
vec4 valley_fill(vec3 p,vec3 n,vec4 cell,float roof,float opening){
	vec2 rg=cell.rg*cell.rg*(1./1.7);
	vec3 bounce=vec3(rg,max(.0,1.14*rg.g-.36*rg.r));
	float sky=cell.a;
	float lift=clamp(.5+.5*n.y,0.,1.);
	vec3 dome=vec3(.257,.303,.357)*mix(.19,1.,lift)*(.44+.56*sky);
	// Ground return is strongest on vertical panels. A wall facing the sun
	// sees less light reflected towards it from the directly shaded side.
	vec3 axis=vec3(.690841,.328207,.644220);
	float lit=max(0.,dot(n,axis))*sky;
	float horizon=1.-abs(n.y);
	vec3 indirect=bounce*(1.68-1.11*lift)*(1.-.24*lit);
	vec3 local=dome*(1.-.18*lit)+indirect+vec3(.034,.031,.026)*(1.-lift);
	local*=1.-.16*horizon*(1.-sky);
	vec3 lining=vec3(.070,.075,.081)+vec3(.16,.18,.21)*opening;
	local=mix(local,lining,roof);
	float interior=1.-smoothstep(1930.,2038.,max(abs(p.x),abs(p.z)));
	return vec4(local,local_fill*interior*mix(.73,1.,roof));
}
