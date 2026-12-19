shader_type spatial;
render_mode world_vertex_coords, blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;
#include "res://scripts/roam/grid.gdshaderinc"
#include "res://scripts/roam/contact_shadow.gdshaderinc"
uniform float sim_time;
uniform vec2 ripple_travel;
uniform sampler2D breeze : filter_linear_mipmap_anisotropic, repeat_enable;
varying float suspended;
varying float depth;
varying float ripple;

#include "res://scripts/roam/volume_atlas.gdshaderinc"
#include "res://scripts/roam/irradiance.gdshaderinc"
#include "res://scripts/presentation/display_transfer.gdshaderinc"
uniform float screen_weight=1.;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
uniform bool bent_ray=false;
#endif
#include "res://scripts/roam/skyline.gdshaderinc"
#include "res://scripts/roam/sunlight.gdshaderinc"
uniform sampler2D colour_pass : hint_screen_texture, filter_linear,repeat_disable;
uniform sampler2D depth_pass : hint_depth_texture, filter_nearest,repeat_disable;

vec3 offscreen(vec3 origin,vec3 ray,float grain){
	float spread=max(1.05,log2(max(1.,length(fwidth(ray))*336.)));
	vec3 sky=pow(min(day_radiance(ray,spread),vec3(2.85)),vec3(.4545));
	vec3 reflection=distant_land(origin,ray,grain,sky);
	vec3 base=OUTPUT_IS_SRGB?reflection:pow(reflection,vec3(2.2));
	return box_environment(origin,ray,spread,base,0.);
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
			margin=min(uv,vec2(1.)-uv);
			vec4 q=inv*vec4(uv*2.-1.,ndc,1.);
			vec3 hit=(world*vec4(q.xyz/max(.000001,q.w),1.)).xyz;
			float fade=smoothstep(.007,.076,min(margin.x,margin.y));
			fade*=1.-smoothstep(.111+t*.086,.51+.24*t,abs(delta));
			fade*=smoothstep(.019,.084,hit.y-near_plane);
			// Foreground discontinuities (wheel, bank, piling) must not
			// count as intersections behind the reflecting point.
			fade*=smoothstep(.0,.08+.005*reach,origin.z-scene_z);
			fade*=1.-smoothstep(.018,.24,ray.z);
			vec3 sample_light=textureLod(colour_pass,uv,0.).rgb;
			if(OUTPUT_IS_SRGB)sample_light=recover_display(sample_light);
			result=vec4(sample_light,fade);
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
	vec4 basin=basin_state(p);
	float liquid=max(.0,max(head,expressed)+basin.x);
	float h=ground_height(p)+cut+liquid;
	float peat=textureLod(cover_map,data_uv(p),0.).b;
	vec2 gradient=vec2(0.);
	if(tide_rect.w>.5 && dist<7.){
		vec2 e=vec2(.17,.0);
		gradient=vec2(basin_state(p+e.xy).x-basin_state(p-e.xy).x,
			basin_state(p+e.yx).x-basin_state(p-e.yx).x)/.34;
	}
	// Three independently travelling wave trains. Fade before the last
	// resolvable mesh octave. No display wave reaches suspension queries.
	float wind_fetch=(1.-.91*peat)*(1.-smoothstep(70.,165.,dist));
	float choppy=wind_fetch*smoothstep(.002,.44,liquid);
	vec3 phase=vec3(dot(p,vec2(.86,-.72)),dot(p,vec2(.39,1.63)),dot(p,vec2(-2.44,-1.62)))+sim_time*vec3(2.07,2.77,3.8);
	vec3 amps=vec3(.029,.013,.007*(1.-smoothstep(13.,42.,dist)))*choppy;
	vec3 tilt=amps*cos(phase);
	gradient+=vec2(dot(tilt,vec3(.86,.39,-2.44)),dot(tilt,vec3(-.72,1.63,-1.62)));
	float swell=dot(amps,sin(phase));
	swell+=min(.007,.49*liquid)*wind_fetch*(1.-smoothstep(.02,.13,liquid))*sin(phase.x+phase.z);
	h+=swell;
	if(liquid<.0005){h-=.008;}
	VERTEX=vec3(p.x,h,p.y);
	place=VERTEX;
	ripple=basin.z;
	suspended=basin.y;
	depth=max(.0,liquid+swell);
	NORMAL=normalize(vec3(-gradient.x,1.,-gradient.y));
}

void fragment() {
	vec2 xz=place.xz;
	vec4 mask=texture(cover_map,data_uv(xz));
	if(depth<.002) discard;
	vec3 eye=normalize(CAMERA_POSITION_WORLD-place);
	vec2 wind=ripple_travel;
	float reach=length(CAMERA_POSITION_WORLD-place);
	vec2 swell=texture(breeze,xz*.034-wind*.72).rg;
	vec2 catspaw=texture(breeze,xz*.072-wind*.92).ba;
	vec2 fleck=texture(breeze,xz.yx*.245+wind*1.41).rg;
	float gust=texture(folds,xz*.019-wind*.31).g;
	float deep=smoothstep(.04,1.08,depth);
	float pool=smoothstep(.004,.25,depth);
	float marsh=clamp(mask.b*1.43,0.,1.);
	float chop=(.013+.063*pool+.106*deep)*(1.-.52*marsh);
	float footprint=max(length(dFdx(xz)),length(dFdy(xz)));
	float small=1.-smoothstep(.05,.4,footprint);
	float broad=1.-.72*smoothstep(.32,1.8,footprint);
	vec2 ripples=(swell-.5)*chop*broad+(catspaw-.5)*chop*(.59+gust*.58)*mix(.33,1.,small)+(fleck-.5)*chop*.39*small;
	NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(ripples.x,.0,ripples.y));
	float fresnel=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),4.);
	vec2 spray=xz*.49+(.61*swell+.37*fleck-.5)*.443;
	float froth_cells=texture(grains,spray-wind*1.91).a;
	float boil=texture(folds,spray*.406+wind*1.08).b;
	float churn=min(1.,ripple*(.41+pool*.34));
	float breaking=.72*froth_cells+.81*boil+.34*catspaw.g+.16*swell.r;
	float foam=smoothstep(.873,1.224,breaking+.312*churn)*churn;
	float wash=.58*churn*(1.-smoothstep(.065,.25,depth))*pool*(1.-marsh);
	foam+=wash*smoothstep(.55,.74,catspaw.y+.30*swell.x);
	float quiet=clamp(fresnel*.87+deep*.27+pool*.25,.0,1.);
	vec3 froth=mix(vec3(.779,.866,.84),vec3(.587,.471,.301),marsh);
	foam=clamp(foam*(1.-.26*marsh),0.,1.);
	vec3 water_n=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	vec3 sky_ray=reflect(-eye,water_n);
	vec3 reflected=offscreen(place,sky_ray,catspaw.x+fleck.g*.31);
	if(grade>=2 && screen_weight>0. && (uint(CAMERA_VISIBLE_LAYERS)&131072u)!=0u && reach<97. && sky_ray.y>.006 && quiet>.062) {
		vec4 nearby=trace(VERTEX,reflect(-VIEW,NORMAL),PROJECTION_MATRIX,INV_PROJECTION_MATRIX,INV_VIEW_MATRIX,place.y,reach);
		reflected=mix(reflected,nearby.rgb,nearby.a*screen_weight*(1.-smoothstep(48.,97.,reach))*(.74+.26*small));
	}
	float height_mask=1.-smoothstep(.59,1.43,abs(place.y-10.));
	float shimmer=.82+.17*gust+.12*swell.g;
	vec3 bottom=mix(vec3(.098,.391,.331),vec3(.015,.102,.136),deep);
	vec3 tannin=mix(vec3(.131,.091,.052),vec3(.046,.065,.071),pool);
	vec3 colour=mix(bottom,tannin,max(marsh,1.-height_mask))*shimmer;
	colour=mix(colour,mix(vec3(.44,.315,.16),vec3(.198,.138,.081),marsh),smoothstep(.005,.62,suspended));
	if(!OUTPUT_IS_SRGB)colour=pow(colour,vec3(2.2));
	// Depth-dependent extinction plus Schlick-style sky reflection. White
	// foam survives in the wake and a narrow, broken line along the swash.
	float ray=max(0.,dot(eye,water_n));
	float ratio=.021+.956*pow(1.-ray,4.62);
	ratio=clamp(ratio+.039*deep+.082*marsh+.046*(1.-pool),.0,.978);
	reflected*=mix(1.,.83,marsh);
	float optical=1.-exp(-depth*(1.97+marsh*3.86+10.2*suspended)/max(.14,ray));
	// Restrict transmitted light to submerged samples. The original
	// framebuffer supplies the remainder, so the bottom is not lit twice.
	vec3 refracted=vec3(0.);
	float transmission=0.;
	if(grade>=2 && reach<36. && optical<.98 && (uint(CAMERA_VISIBLE_LAYERS)&131072u)!=0u){
		vec2 uv=SCREEN_UV+water_n.xz*vec2(.033,-.027)*min(1.,depth*4.);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
		if(bent_ray){
			// Project the refracted view ray back into this viewport. Adding
			// world XZ directly to UV made the direction rotate with the camera.
			vec3 into=refract(-eye,water_n,1./1.333);
			float path=min(.44,depth/max(.28,-into.y));
			vec3 entered=VERTEX+mat3(VIEW_MATRIX)*into*path;
			vec4 bent=PROJECTION_MATRIX*vec4(entered,1.);
			vec2 delta_uv=.5+.5*bent.xy/max(.0001,bent.w)-SCREEN_UV;
			delta_uv*=.034/sqrt(.034*.034+dot(delta_uv,delta_uv));
			uv=SCREEN_UV+delta_uv;
		}
#endif
		vec2 edge=min(uv,vec2(1.)-uv);
		float raw=textureLod(depth_pass,uv,0.).x*(1.-CLIP_SPACE_FAR)+CLIP_SPACE_FAR;
		vec4 scene=INV_PROJECTION_MATRIX*vec4(uv*2.-1.,raw,1.);
		vec3 under=scene.xyz/max(.000001,scene.w);
		float below=place.y-(INV_VIEW_MATRIX*vec4(under,1.)).y;
		transmission=.54*smoothstep(.006,.045,min(edge.x,edge.y))*smoothstep(.01,.048,below);
		transmission*=smoothstep(.013,.072,VERTEX.z-under.z)*(1.-smoothstep(.16+depth,.44+depth,below));
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
		if(bent_ray){
			// Protect the bilinear footprint near a foreground silhouette.
			// Depth is reverse-Z. A nearer neighbour must not tint the bottom.
			vec2 half_texel=.52/vec2(textureSize(depth_pass,0));
			float closest=max(max(textureLod(depth_pass,uv+half_texel,0.).x,textureLod(depth_pass,uv-half_texel,0.).x),
				max(textureLod(depth_pass,uv+vec2(-half_texel.x,half_texel.y),0.).x,textureLod(depth_pass,uv+vec2(half_texel.x,-half_texel.y),0.).x));
			float z=(INV_PROJECTION_MATRIX[2].z*closest+INV_PROJECTION_MATRIX[3].z)/max(.000001,INV_PROJECTION_MATRIX[2].w*closest+INV_PROJECTION_MATRIX[3].w);
			transmission*=smoothstep(.007,.036,VERTEX.z-z);
		}
#endif
		refracted=textureLod(colour_pass,uv,0.).rgb;
		if(OUTPUT_IS_SRGB)refracted=recover_display(refracted);
	}
	float opacity=clamp(optical+ratio+.088+.31*foam,0.,1.);
	transmission*=(1.-opacity)*(1.-foam);
	float blend=opacity/max(.0001,opacity+transmission);
	opacity+=transmission;
	float variance=min(.12,.48*dot(fwidth(NORMAL),fwidth(NORMAL)));
	float imprint=contact_shadow(place);
	ALBEDO=mix(colour*(1.-ratio),froth,foam)*mix(.39,1.,imprint)*blend;
	// No painted sun path. GGX and the live shadow map supply the one
	// direct lobe (including passing headlights). Bound unresolved slopes.
	RADIANCE=vec4(0.,0.,0.,1.);
	IRRADIANCE=valley_fill(place,water_n,irradiance_cell(place,reach),0.,0.);
	float coverage=clamp(ratio/max(.045,opacity),0.,1.)*(1.-foam)*mix(.26,1.,imprint);
	// Leave headroom for the direct solar lobe where sky and water meet.
	vec3 radiance=OUTPUT_IS_SRGB?pow(max(reflected,vec3(0.)),vec3(2.2)):reflected;
	float peak=max(radiance.r,max(radiance.g,radiance.b));
	radiance*=coverage/(1.+(.68+.92*ratio)*max(0.,peak-.30));
	EMISSION=OUTPUT_IS_SRGB?pow(radiance,vec3(1./2.2)):radiance;
	EMISSION+=refracted*(1.-blend);
	SPECULAR=.36-.094*marsh;
	float rough=.133+.053*deep+.39*foam+.038*gust+.121*(1.-small)+.061*marsh;
	ROUGHNESS=sqrt(rough*rough+variance);
	float bank=texture(grains,xz*.387).g;
	ALPHA=opacity*smoothstep(.0012,.015,depth+(bank-.5)*.011);
}

// A finite solar source cannot form an unlimited GGX peak. Filter slopes
// using the per-fragment variance above, then roll off the direct lobe
// before it saturates the transparent framebuffer at grazing angles.
void light(){
	float nl=max(0.,dot(NORMAL,LIGHT));
	vec3 incoming=LIGHT_COLOR*ATTENUATION*(nl/PI);
	DIFFUSE_LIGHT+=incoming;
	vec3 h=normalize(LIGHT+VIEW);
	float nh=clamp(dot(NORMAL,h),0.,1.);
	float nv=clamp(dot(NORMAL,VIEW),.012,1.);
	float vh=clamp(dot(VIEW,h),0.,1.);
	float a2=pow(max(.12,ROUGHNESS),4.);
	float d=1.-nh*nh*(1.-a2);
	float ggx=a2/max(.000001,d*d);
	float fresnel=.020+.98*pow(1.-vh,5.);
	float v=.5/max(.001,nl*sqrt(a2+(1.-a2)*nv*nv)+nv*sqrt(a2+(1.-a2)*nl*nl));
	float direct=ggx*fresnel*v;
	float weight=LIGHT_IS_DIRECTIONAL?2.15+1.45*pow(1.-nv,3.):1.75;
	SPECULAR_LIGHT+=incoming*SPECULAR_AMOUNT*(direct/(1.+weight*direct));
}
