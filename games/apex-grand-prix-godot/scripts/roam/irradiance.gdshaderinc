// Linear irradiance for the upper surface surveyed in Blackstone. RG holds
// sqrt(diffuse bounce * 1.7), B distant mountain occlusion, A visible sky.
// The same texel is sampled by terrain, architecture, glazing and paint.
// The engine multiplies IRRADIANCE by the linear albedo *after* this stage.
uniform sampler2D diffuse_field : filter_linear_mipmap,repeat_disable,hint_default_white;
uniform float local_fill=0.0;

#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
// First row block is a page table. An absent tile leaves the coarse field
// untouched, including at the map edge and in the two mountain bores.
// Both planes carry linear data, never sRGB. The sign of each component
// matters: the coloured wall replaces part of the grey horizon return.
uniform sampler2D yard_field : filter_linear,repeat_disable,hint_default_black;
uniform bool yard_enabled=false;
vec3 yard_return(vec3 p,vec3 normal,vec3 prior){
	if (!yard_enabled || p.y<13. || p.y>61.) return prior;
	ivec2 cell=ivec2(floor(p.xz/32.))+ivec2(64);
	if(any(lessThan(cell,ivec2(0))) || any(greaterThan(cell,ivec2(127)))) return prior;
	vec4 slot=texelFetch(yard_field,cell,0);
	if(slot.a<.5) return prior;
	vec2 origin=round(slot.rg*255.)*vec2(34.,68.)+vec2(1.5,129.5);
	vec2 uv=(origin+mod(p.xz,vec2(32.)))*(1./1024.);
	vec4 transport=textureLod(yard_field,uv,0.);
	vec4 moment=textureLod(yard_field,uv+vec2(0.,34./1024.),0.);
	float height=p.y-transport.a*63.75;
	vec2 facing=(moment.rg*255.-128.)*(1./127.);
	float lobe=clamp(.61+.94*dot(normal.xz,facing)-.18*normal.y,.0,1.6);
	float reach=(1.-smoothstep(1.9,6.1,height))*smoothstep(-2.,-.3,height);
	vec3 residual=(transport.rgb*255.-128.)*(1./640.);
	vec3 diffuse=max(prior*.45,prior+residual*(lobe*reach));
	// Open doors admit the sky. Inside, retain reflected light from the
	// roof strips, attenuating the external field only below the eaves.
	float enclosure=moment.b*(1.-smoothstep(7.,10.4,height))*smoothstep(-2.2,-.8,height);
	return mix(diffuse,diffuse*.24+vec3(.024,.029,.036),enclosure);
}
#endif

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
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// An open shadow sees a cool upper hemisphere. Sheltered vertical
	// walls see warmer ground bounce instead. Keep roof transport separate.
	vec3 sky_tint=mix(vec3(.65,.78,.92),vec3(.75,.95,1.18),sky);
	local+=(sky_tint-vec3(1.))*dome*(1.-.6*lit);
	local+=indirect*vec3(.23,.095,-.036)*horizon;
	local=yard_return(p,n,local);
#endif
	local=mix(local,lining,roof);
	float interior=1.-smoothstep(1930.,2038.,max(abs(p.x),abs(p.z)));
	return vec4(local,local_fill*interior*mix(.73,1.,roof));
}
