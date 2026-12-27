shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://scripts/roam/irradiance.gdshaderinc"
#include "res://scripts/roam/volume_atlas.gdshaderinc"
#include "res://scripts/roam/cladding.gdshaderinc"
#include "res://scripts/roam/sunlight.gdshaderinc"
#include "res://scripts/roam/skyline.gdshaderinc"
#include "res://scripts/presentation/gust.gdshaderinc"
uniform sampler2D folds : filter_linear_mipmap,repeat_enable;
uniform sampler2D grains : filter_linear_mipmap,repeat_enable;
uniform sampler2D earth_tint : filter_linear_mipmap,repeat_disable;
uniform sampler2D relief_map : filter_linear,repeat_disable;
uniform vec3 grid_uv;
uniform int grade;
varying vec3 point;
varying vec3 local;
varying vec3 wall;
varying vec2 tint;
varying float contact;

void vertex(){
	local=VERTEX;
	wall=NORMAL;
	// Only the sleeve and its cage pivot. All bands sample the gust at
	// the mast so adjacent rings stay joined, including in the mirrors.
	if(abs(UV.x-29./32.)<.001){
		vec3 root=vec3(-.82,5.89,0.);
		vec3 p=(MODEL_MATRIX*vec4(root,1.)).xyz;
		float t=breeze_stamp(INV_VIEW_MATRIX[3].xyz);
		vec2 wind=breeze_at(p,.18,t);
		float v=length(wind);
		vec3 flow=transpose(mat3(MODEL_MATRIX))*vec3(wind.x,0.,wind.y);
		vec3 dir=v>.01?normalize(flow):vec3(1.,0.,0.);
		vec3 up=vec3(0.,1.,0.);
		vec3 across=cross(dir,up);
		float x=max(VERTEX.x+.42,0.);
		float f=x/2.4;
		float sag=mix(1.39,.09,smoothstep(.03,3.8,v));
		float phase=t*5.2-dot(p.xz,vec2(.13,.21))-f*6.3;
		float gust=f*f*smoothstep(.07,2.3,v);
		vec3 ring=root+dir*min(VERTEX.x+.82,.4);
		vec3 axis=dir*cos(sag)-up*sin(sag);
		vec3 top=up*cos(sag*f)+dir*sin(sag*f);
		VERTEX=ring+axis*x+top*(VERTEX.y-5.89)+across*VERTEX.z;
		VERTEX+=gust*(.136*sin(phase)*across+.091*sin(phase*.73)*up);
		NORMAL=normalize(mat3(dir*cos(sag*f)-up*sin(sag*f),top,across)*NORMAL);
	}
	point=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	float bed=textureLod(relief_map,point.xz*grid_uv.z+grid_uv.xy,0.).x;
	if (abs(UV.x-.375)<.001){
		VERTEX.y+=bed-point.y+.024;
		point.y=bed+.024;
	}
	contact=point.y-bed;
	tint=INSTANCE_CUSTOM.xy;
	// Only recolour the new painted fascias and shutters. Masonry, galvanised
	// parts and original assets retain their authored pigments.
	if(INSTANCE_CUSTOM.z<.5 && (abs(UV.x-7./32.)<.001 || abs(UV.x-9./32.)<.001)){
		if(tint.y<.2) COLOR.rgb=COLOR.bgr;
		else if(tint.y>.83) COLOR.rgb=mix(COLOR.rgb,vec3(.212,.245,.232),.61);
		else if(tint.y>.48 && tint.y<.64) COLOR.rgb=mix(COLOR.rgb,vec3(.063,.165,.128),.81);
	}
}
void fragment(){
	int slot=int(round(UV.x*32.));
	vec3 hue=COLOR.rgb;
	if(OUTPUT_IS_SRGB) hue=pow(hue,vec3(.487));
	vec2 st=vec2(abs(wall.x)>.70?local.z:local.x,local.y);
	if(abs(wall.y)>.69) st=local.xz;
	vec2 coordinates=slot==8?st.yx:st;
	SurfaceFrame casing=projection(VERTEX,normalize(NORMAL),coordinates);
	vec4 glazing=vec4(0.);
	vec4 grain=texture(grains,st*.621);
	vec4 scuff=texture(folds,st*.294+tint);
	vec4 patina=texture(folds,st*vec2(.262,.031)+.39*tint);
	float ground_ao=.61+.39*smoothstep(-.16,1.05,contact+.24*(scuff.b-.5));
	float resistance=.73;
	float conductor=.018;
	float emission=0.;
	float pores=.00133;
	float high=0.;
	float depth=distance(point,CAMERA_POSITION_WORLD);
	float detail=1.-smoothstep(27.,94.,depth);
	float glare=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
	float vertical=abs(wall.y)<.69?1.:0.;
	float age=smoothstep(.43,.75,patina.r+.14*scuff.r);
	vec3 iron=vec3(.326,.203,.122);
	float pitting=smoothstep(.53,.79,.74*patina.r+.26*grain.b);
	if(slot==1){
		float joint=min(abs(fract(.37*st.x)-.5),abs(fract(st.y*.79)-.5));
		float seam=1.-smoothstep(.0,.006+fwidth(joint),joint);
		hue*=.69+.22*scuff.r+.13*grain.r+.14*patina.b-seam*.16*detail;
		hue=mix(hue,hue*iron,age*(.094+.19*(1.-ground_ao)));
		resistance=.83;
		pores=.0036;
		high=-seam*.008;
	}else if(slot==2 || slot==7){
		conductor=slot==7?.245:.56;
		resistance=.34+.19*age+.09*grain.r;
		hue*=.966+.106*scuff.b;
		hue=mix(hue,iron,pitting*(slot==7?.077:.28));
	}else if(slot==3){
		float reflectivity=clamp(.17+.37*glare+(.48+.23*patina.g),.22,1.);
		resistance=.094+.091*grain.r;
		conductor=.59;
		hue*=.76+.74*reflectivity;
		hue+=vec3(.06,.100,.133)*smoothstep(2.,11.,contact);
		pores=.000064;
		vec3 reflection=normalize(reflect(-VIEW,NORMAL));
		vec3 ray=mat3(INV_VIEW_MATRIX)*reflection;
		vec3 sky=pow(min(day_radiance(ray,mix(4.63,2.1,detail)),vec3(3.2)),vec3(.4545));
		vec3 environment=distant_land(point,ray,patina.r,sky);
		if(ray.y<-.01){
			float range_m=clamp(contact/max(.01,-ray.y),.0,66.);
			vec3 ink=textureLod(earth_tint,grid_uv.xy+(point.xz+ray.xz*range_m)*grid_uv.z,2.).rgb;
			environment=mix(environment,ink*.86,smoothstep(.01,.17,-ray.y));
		}
		float mirror=clamp(.19+.45*glare+.081*scuff.r,.0,.61);
		vec3 incoming=OUTPUT_IS_SRGB?environment:pow(max(vec3(.0),environment),vec3(2.2));
		if(grade>=2)incoming=box_environment(point,ray,2.4-detail,incoming,0.);
		vec3 incident=OUTPUT_IS_SRGB?pow(max(vec3(.0),incoming),vec3(2.2)):incoming;
		glazing=vec4(incident*(1.14+.62*mirror),.92);
		hue*=1.-.67*mirror;
	}else if(slot==4){
		ground_ao=1.;
		emission=1.08;
		resistance=.19;
	}else if(slot==5 || slot==9){
		float ax=slot==5?st.x:st.y;
		float rate=slot==9?8.:3.65;
		float spacing=ax*rate;
		float w=1.-smoothstep(.135,.91,fwidth(spacing));
		float seam=abs(fract(spacing)-.5);
		float rib=1.-smoothstep(.098,.206+fwidth(spacing)*.24,seam);
		float crease=1.-smoothstep(.003,.051,seam);
		hue*=(.946-.143*rib*w-.18*crease*w+.071*grain.g);
		hue=mix(hue,iron,(.192*age+.135*pitting)*(.417+.42*tint.g));
		resistance=.47+.12*age;
		conductor=.29;
		high=(.007*rib-.004*crease)*w;
	}else if(slot==6) {
		resistance=.91;
		hue*=.73+.39*grain.b;
	}else if(slot==8){
		float board=abs(fract(st.y*4.44)-.5);
		float hollow=(1.-smoothstep(.015,.067+fwidth(board),board))*detail;
		hue*=.69+.3*scuff.b+.19*grain.g+.23*patina.r-hollow*.264;
		high=-.009*hollow;
	}else if(slot==12){
		// Sun-bleached lane paint is projected only on the paved apron.
		hue*=.59+.27*scuff.r+.25*grain.b;
		ground_ao=.95;
		resistance=.82;
	}else if(slot==11){
		// Staggered masonry with a filtered mortar line and per-brick firing.
		vec2 uv=st*vec2(2.28,5.35);
		float resolve=1.-smoothstep(.23,1.,max(fwidth(uv.x),fwidth(uv.y)));
		uv.x+=mod(floor(uv.y),2.)*.5;
		vec2 rim=abs(fract(uv)-.5);
		float mortar=smoothstep(.417,.495,max(rim.x*.945,rim.y))*resolve;
		float baked=fract(52.982*fract(dot(floor(uv),vec2(.06711,.005837))));
		hue*=.81+.22*scuff.r+.14*grain.r+.27*resolve*(baked-.5);
		hue=mix(hue,vec3(.39,.337,.274),mortar*.72);
		resistance=.87;
		pores=.0032;
		high=-mortar*.011;
	}else if(slot==10){
		if(mod(st.y+st.x*.7,.87)<.45)hue*=.19;
	}
	// Preserve the workshop colour while the rolled metal, boards,
	// shutter slats and cement retain their own age and grain.
	vec3 tooth=vec3(0.);
	if(depth<116. && (slot==1||slot==2||slot==5||slot==7||slot==8||slot==9)){
		float close=1.-smoothstep(51.,116.,depth);
		if(grade<2)close*=1.-smoothstep(24.,62.,depth);
		bool wood=slot==8;
		bool wall_panel=slot==5;
		bool casting=slot==1;
		float face=casting?15.:(wall_panel?17.:(wood?18.:16.));
		vec2 repeat_scale=wall_panel?vec2(.45625,-.53):casting?vec2(.485,-.485):wood?vec2(.5,-.443):vec2(.477,-.477);
		vec2 seed=wall_panel||wood ? vec2(.291,tint.y*.541):vec2(tint.y,tint.x);
		Coating m=sample_coat(casing,coordinates,face,repeat_scale,seed);
		vec3 piece=display_albedo(m.albedo,OUTPUT_IS_SRGB);
		vec3 average=casting?vec3(.4627,.4196,.3569):wall_panel?vec3(.4196,.1529,.0941):wood?vec3(.3176,.2706,.2353):vec3(.3373,.2902,.2471);
		float mean=dot(piece/average,vec3(.566,.336,.098));
		float energy=casting?.864:wood?.821:wall_panel?.846:slot==7?.126:.306;
		float depth_mix=energy*close;
		hue*=mix(1.,clamp(.19+.806*mean,.342,1.43),depth_mix);
		if(!wall_panel && slot!=7)hue*=vec3(1.)+clamp(piece-average*mean,vec3(-.109),vec3(.109))*depth_mix;
		if(wood)hue=mix(hue,piece,.49*depth_mix);
		if(wall_panel){
			float chipped=smoothstep(.72,.958,m.gloss_loss+.15*(.5-m.relief)+.16*patina.r);
			hue=mix(hue,iron,chipped*depth_mix*.3);
		}
		ground_ao*=mix(1.,m.ambient,depth_mix);
		resistance=mix(resistance,clamp(m.gloss_loss,.28,.96),.67*depth_mix);
		tooth=m.normal*(.32+.67*energy)*close;
	}
	// Local relief from real panel dimensions, with derivative attenuation
	// at the subpixel threshold. No overlapping decal geometry on cladding.
	float displacement=high+pores*(grain.g-.45);
	vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
	vec3 n=normalize(NORMAL);
	vec3 a=cross(dy,n),b=cross(n,dx);
	float det=dot(dx,a);
	vec3 slope=(dFdx(displacement)*a+dFdy(displacement)*b)*sign(det)/max(abs(det),.0000001);
	NORMAL=normalize(n+tooth-clamp(slope,vec3(-.44),vec3(.44))*detail);
	vec3 world_normal=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	IRRADIANCE=valley_fill(point,world_normal,irradiance_cell(point,length(VERTEX)),0.,0.);
	AO=ground_ao;
	AO_LIGHT_AFFECT=.16;
	vec3 pigment_color=max(vec3(.001),hue*(.50+tint.x));
	// Preserve seams in painted metal and bright aircraft skins. Retain
	// hue and leave self-lit signs and navigation lights at their own level.
	float peak=max(pigment_color.x,max(pigment_color.y,pigment_color.z));
	float over=max(peak-.62,0.);
	if(emission<.001) pigment_color*=1.-over*(1.-1./(1.+1.78*over))/max(.62,peak);
	ALBEDO=OUTPUT_IS_SRGB?pigment_color:pow(pigment_color,vec3(2.2));
	ROUGHNESS=resistance;
	METALLIC=conductor;
	RADIANCE=glazing;
	EMISSION=ALBEDO*emission;
}
