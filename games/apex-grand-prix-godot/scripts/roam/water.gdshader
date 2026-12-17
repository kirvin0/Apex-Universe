shader_type spatial;
render_mode world_vertex_coords, blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;
#include "res://scripts/roam/grid.gdshaderinc"
#include "res://scripts/roam/contact_shadow.gdshaderinc"
uniform float sim_time;
uniform sampler2D breeze : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 disturbance[20];
varying float depth;
varying float ripple;

#include "res://scripts/roam/skyline.gdshaderinc"
#include "res://scripts/roam/sunlight.gdshaderinc"
uniform sampler2D colour_pass : hint_screen_texture, filter_linear,repeat_disable;
uniform sampler2D depth_pass : hint_depth_texture, filter_nearest,repeat_disable;

vec3 offscreen(vec3 origin,vec3 ray,float grain){
	float spread=max(1.05,log2(max(1.,length(fwidth(ray))*336.)));
	vec3 sky=pow(min(day_radiance(ray,spread),vec3(2.85)),vec3(.4545));
	vec3 reflection=distant_land(origin,ray,grain,sky);
	return OUTPUT_IS_SRGB?reflection:pow(reflection,vec3(2.2));
}

// March a reflected ray in camera space. Only accept hits obtained from
// the upper side of the water plane. Taper at silhouette / viewport edges
// rather than dragging the colour of the car across the lake.
vec4 trace(vec3 origin,vec3 ray,mat4 camera,mat4 inv,mat4 world,float near_plane,float reach) {
	float k=max(.09,.021*reach);
	float low=.0;
	float t=k;
	vec4 result=vec4(0.);
	for(int i=0;i<15;i++) {
		vec3 sample_p=origin+ray*t;
		vec4 clip=camera*vec4(sample_p,1.);
		if (clip.w<=0.)break;
		vec2 uv=clip.xy/clip.w*.5+.5;
		vec2 margin=min(uv,vec2(1.)-uv);
		if(min(margin.x,margin.y)<.003)break;
		float z_buffer=textureLod(depth_pass,uv,0.).x;
		float ndc=z_buffer*(1.-CLIP_SPACE_FAR)+CLIP_SPACE_FAR;
		float scene_z=(inv[2].z*ndc+inv[3].z)/max(.000001,inv[2].w*ndc+inv[3].w);
		float delta=scene_z-sample_p.z;
		if(delta>.0 && z_buffer>.0){
			float high=t;
			if(delta>1.3*(t-low)+.49)break;
			for(int j=0;j<3;j++){
				float q=(high+low)*.5;
				vec3 witness=origin+ray*q;
				vec4 mark=camera*vec4(witness,1.);
				uv=mark.xy/mark.w*.5+.5;
				ndc=textureLod(depth_pass,uv,0.).x*(1.-CLIP_SPACE_FAR)+CLIP_SPACE_FAR;
				scene_z=(inv[2].z*ndc+inv[3].z)/max(.000001,inv[2].w*ndc+inv[3].w);
				delta=scene_z-witness.z;
				if(delta>.0)high=q;
				else low=q;
			}
			vec4 q=inv*vec4(uv*2.-1.,ndc,1.);
			vec3 hit=(world*vec4(q.xyz/max(.000001,q.w),1.)).xyz;
			float fade=smoothstep(.007,.076,min(margin.x,margin.y));
			fade*=1.-smoothstep(.111+t*.086,.51+.24*t,abs(delta));
			fade*=smoothstep(.019,.084,hit.y-near_plane);
			result=vec4(textureLod(colour_pass,uv,0.).rgb,fade);
			break;
		}
		low=t;
		t=t*1.442+k;
	}
	return result;
}

void vertex() {
	float cell=MODEL_MATRIX[0][0];
	vec2 p=clip_grid((VERTEX.xz-focus)/cell,cell,(uint(CAMERA_VISIBLE_LAYERS)&131072u)==0u);
	float layer=textureLod(cover_map,data_uv(p),0.).a*1.275;
	float dist=distance(p,focus);
	vec4 tread=dist<32.?furrow(p):vec4(0.);
	float cut=tread.r;
	float head=max(.0,layer-cut)*smoothstep(.0,.009,layer);
	float expressed=min(.042,max(.0,-cut)*.257)*smoothstep(.51,.89,tread.a);
	float liquid=max(head,expressed);
	float h=ground_height(p)+cut+liquid;
	float waves=0.;
	float aeration=0.;
	vec2 gradient=vec2(0.);
	if(liquid>.003 && dist<40.) {
		for(int i=0;i<20;i++) {
			vec4 impact=disturbance[i];
			float age=sim_time-impact.z;
			if(age>=0. && age<2.1 && impact.w>.001) {
				vec2 delta=p-impact.xy;
				float r=length(delta);
				if(r>3.74)continue;
				// Finite depth slows shallow waves. Spread the pressure
				// impulse and the trailing capillaries at different speeds.
				float seed=fract(dot(impact.xy,vec2(.2547,.934))+impact.z*.849);
				float phase=age*(1.09+.92*smoothstep(.011,.386,layer)+.23*seed);
				float s=r-.071-phase*(1.-.142*age);
				float k=9.8+seed*3.4;
				float carrier=cos(s*k)+.33*sin((r-.61*phase)*17.+3.6*seed);
				float fade=1.-smoothstep(1.48,2.1,age);
				float amp=exp(-s*s*4.68-age*1.43)*impact.w*fade/(1.+r*.59);
				waves+=carrier*amp;
				gradient+=delta/max(.012,r)*amp*(-k*sin(s*k)+5.61*cos((r-.61*phase)*17.+3.6*seed)-9.36*s*carrier);
				aeration+=impact.w*fade*exp(-age*1.989-r*r*(5.2-1.621*age));
			}
		}
	}
	float choppy=smoothstep(.04,.9,liquid)*(1.-smoothstep(42.,116.,dist));
	h+=choppy*(.016*sin(.86*p.x-.72*p.y+sim_time*1.6)+.012*cos(1.63*p.y+sim_time*.86));
	h+=tanh(waves*.78)*min(.046,liquid*.262);
	if(liquid<.0005){h-=.008;}
	VERTEX=vec3(p.x,h,p.y);
	place=VERTEX;
	ripple=aeration;
	depth=liquid;
	gradient*=min(.024,liquid*.176)*inversesqrt(1.+.00136*dot(gradient,gradient));
	NORMAL=normalize(vec3(-gradient.x,1.,-gradient.y));
}

void fragment() {
	vec2 xz=place.xz;
	vec4 mask=texture(cover_map,data_uv(xz));
	if(depth<.002) discard;
	vec3 eye=normalize(CAMERA_POSITION_WORLD-place);
	vec2 wind=vec2(.014,.019)*sim_time;
	float reach=length(CAMERA_POSITION_WORLD-place);
	vec2 swell=texture(breeze,xz*.034-wind*.72).rg;
	vec2 catspaw=texture(breeze,xz*.072-wind*.92).ba;
	vec2 fleck=texture(breeze,xz.yx*.245+wind*1.41).rg;
	float gust=texture(folds,xz*.019-wind*.31).g;
	float deep=smoothstep(.04,1.08,depth);
	float pool=smoothstep(.004,.25,depth);
	float marsh=clamp(mask.b*1.43,0.,1.);
	float chop=(.013+.063*pool+.106*deep)*(1.-.52*marsh);
	vec2 ripples=(swell-.5)*chop+(catspaw-.5)*chop*(.59+gust*.58)+(fleck-.5)*chop*.39;
	NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(ripples.x,.0,ripples.y));
	float fresnel=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),4.);
	vec2 spray=xz*.49+(.61*swell+.37*fleck-.5)*.443;
	float froth_cells=texture(grains,spray-wind*1.91).a;
	float boil=texture(folds,spray*.406+wind*1.08).b;
	float churn=min(1.,ripple*(.41+pool*.34));
	float breaking=.72*froth_cells+.81*boil+.34*catspaw.g+.16*swell.r;
	float foam=smoothstep(.873,1.224,breaking+.312*churn)*churn;
	float wash=.6*(1.-smoothstep(.065,.25,depth))*pool*(1.-marsh);
	foam+=wash*smoothstep(.55,.74,catspaw.y+.30*swell.x);
	float quiet=clamp(fresnel*.87+deep*.27+pool*.25,.0,1.);
	vec3 froth=mix(vec3(.779,.866,.84),vec3(.587,.471,.301),marsh);
	foam=clamp(foam*(1.-.26*marsh),0.,1.);
	vec3 water_n=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	vec3 sky_ray=reflect(-eye,water_n);
	vec3 reflected=offscreen(place,sky_ray,catspaw.x+fleck.g*.31);
	if(grade>=2 && reach<97. && sky_ray.y>.006 && quiet>.062) {
		vec4 nearby=trace(VERTEX,reflect(-VIEW,NORMAL),PROJECTION_MATRIX,INV_PROJECTION_MATRIX,INV_VIEW_MATRIX,place.y,reach);
		reflected=mix(reflected,nearby.rgb,nearby.a*(1.-smoothstep(54.,97.,reach)));
	}
	float height_mask=1.-smoothstep(.59,1.43,abs(place.y-10.));
	float shimmer=.82+.17*gust+.12*swell.g;
	vec3 bottom=mix(vec3(.098,.391,.331),vec3(.015,.102,.136),deep);
	vec3 tannin=mix(vec3(.131,.091,.052),vec3(.046,.065,.071),pool);
	vec3 colour=mix(bottom,tannin,max(marsh,1.-height_mask))*shimmer;
	if(!OUTPUT_IS_SRGB)colour=pow(colour,vec3(2.2));
	// Depth-dependent extinction plus Schlick-style sky reflection. White
	// foam survives in the wake and a narrow, broken line along the swash.
	float ray=max(0.,dot(eye,water_n));
	float ratio=min(.967,.081+.92*pow(1.-ray,3.07));
	ratio=clamp(ratio+.04*deep+.067*marsh,.0,.978);
	reflected*=1.+.27*marsh+.12*(1.-pool);
	float optical=1.-exp(-depth*(2.68+marsh*2.35)/max(.17,ray));
	float opacity=clamp(optical+ratio+.22+.26*foam,0.,1.);
	float flash=pow(max(0.,dot(sky_ray,vec3(.691,.328,.645))),317.);
	float imprint=contact_shadow(place);
	ALBEDO=mix(colour*(1.-ratio),froth,foam)*mix(.39,1.,imprint);
	EMISSION=(reflected*ratio+vec3(1.,.839,.566)*flash*.72)*(1.-foam)*mix(.26,1.,imprint);
	SPECULAR=.074;
	ROUGHNESS=.097+.078*deep+.42*foam+.038*gust+.049*smoothstep(18.,413.,reach);
	float bank=texture(grains,xz*.387).g;
	ALPHA=opacity*smoothstep(.0012,.015,depth+(bank-.5)*.011);
}
