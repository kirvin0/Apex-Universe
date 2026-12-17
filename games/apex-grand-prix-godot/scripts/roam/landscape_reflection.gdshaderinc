#define LOCAL_BORE
#include "res://scripts/roam/volume_atlas.gdshaderinc"
#include "res://scripts/roam/irradiance.gdshaderinc"
#include "res://scripts/roam/bore.gdshaderinc"
#include "res://scripts/roam/skyline.gdshaderinc"
#include "res://scripts/roam/sunlight.gdshaderinc"
// World-space lookup from each pane / panel. No six-camera probe update per
// frame. Near geometry uses the survey's upper envelope; the distant ridge
// uses the interpolated azimuth tables, clouds and the same HDR as the sky.
uniform sampler2D survey : repeat_disable,filter_linear_mipmap;
uniform sampler2D earth : repeat_disable,filter_linear;
uniform sampler2D ink : repeat_disable,filter_linear_mipmap;
uniform int reflection_budget=10;
const bool studio=false;

// Ray intersection with the horizontal legs, elliptical top, and lamp
// strips in the surveyed road frame. A reflected exit stays bright.
vec3 intrados(Bore b,vec3 ray,vec3 outside,float lod,float cone) {
	vec3 v=vec3(dot(ray,b.side),ray.y,dot(ray.xz,b.course.xz));
	v.y-=v.z*b.course.y;
	vec3 local=b.local;
	float floor_d=v.y<-.001?max(.01,-local.y/v.y):10000.;
	float wall_d=abs(v.x)>.001?(sign(v.x)*b.radius-local.x)/v.x:10000.;
	vec2 scale=vec2(1./b.radius,1./3.99);
	vec2 u=(local.xy-vec2(0.,3.1))*scale;
	vec2 s=v.xy*scale;
	float a=dot(s,s);
	float h=dot(u,s);
	float dome=(-h+sqrt(max(.0,h*h+a*(1.-dot(u,u)))))/max(.000001,a);
	if(dome<.001||local.y+v.y*dome<3.1)dome=10000.;
	float reach=min(38.,min(floor_d,min(wall_d,dome)));
	vec3 hit=local+v*reach;
	vec3 render=vec3(.078,.084,.093);
	float lateral=abs(hit.x);
	float t=abs(fract(.1*hit.z-.125+.5)-.5);
	float watt=1.+.38*cos(t*TAU);
	float filter_width=clamp(.015+reach*cone,.012,.73);
	float stripe=1.-smoothstep(.115,.145+filter_width,abs(hit.y-1.285));
	float wall=smoothstep(.57,.74,hit.y)*(1.-smoothstep(2.4,2.52,hit.y));
	render=mix(render,mix(vec3(.368,.382,.424),vec3(.463,.317,.123),stripe),wall);
	render+=vec3(.061,.053,.041)*smoothstep(1.7,6.8,hit.y);
	render*=watt;
	if(v.y>.001){
		float nearest=(6.476-local.y)/v.y;
		vec3 lamp=local+nearest*v;
		float glow=abs(fract(.1*lamp.z-.125+.5)-.5)*10.;
		float span=abs(abs(lamp.x)-2.83);
		float w=clamp(max(.016*exp2(lod),nearest*cone),.015,2.85);
		float luminous=(1.-smoothstep(max(0.,.142-w),.142+w,span))*min(1.,.181/w);
		luminous*=1.-smoothstep(max(0.,1.24-w),1.24+w,glow);
		float energy=exp2(-.49*span*span-.31*glow*glow);
		float fade=1.-smoothstep(22.,44.,nearest);
		render+=vec3(1.,.943,.861)*fade*(2.45*luminous+.323*energy);
	}
	float ahead=v.z<0.?b.ends.x:b.ends.y;
	float sky=1.-smoothstep(-2.,3.,ahead-abs(v.z)*reach);
	return mix(outside,render,b.depth*(1.-sky));
}

vec3 reflected_venue(vec3 ray,vec3 origin,float lod) {
	float spread=max(lod,log2(max(1.,length(fwidth(ray))*487.)));
	vec3 sky=pow(min(day_radiance(ray,spread),vec3(3.2)),vec3(.4545));
	float speck=textureLod(survey,vec2(.34,.38)+ray.xz*.305,min(5.,spread+1.)).b;
	vec3 reflection=distant_land(origin,ray,speck,sky);
	float trust=0.;
	float travel=.45;
	vec2 location=(origin.xz+2048.5)/4096.;
	for(int step_id=0;step_id<reflection_budget;step_id++){
		vec2 uv=location+ray.xz*(travel/4096.);
		float ground=textureLod(earth,uv,0.).r;
		vec4 cell=textureLod(survey,uv,0.);
		float height=cell.a*cell.a*82.;
		float relative=origin.y+travel*ray.y-ground;
		float penetration=height-relative;
		float fuzz=.08+(.025+spread*.018)*travel;
		float influence=smoothstep(-fuzz,fuzz,penetration);
		if(influence>.005) {
			vec3 tint=textureLod(ink,uv,clamp(spread-1.,0.,3.)).rgb;
			vec3 tint_shade=tint*vec3(.56,.645,.79);
			vec3 soil=mix(tint,tint_shade,cell.g)*(.811-.324*cell.r);
			float needles=smoothstep(-.043,.051,tint.g-tint.r)*smoothstep(.0,.121,tint.g-tint.b);
			vec3 masonry=mix(vec3(.10,.136,.164),vec3(.54,.51,.442),1.-cell.g);
			float pine=clamp(.17+.224*speck+.018*relative,.0,.72);
			vec3 stand=mix(vec3(.032,.066,.059),vec3(.179,.221,.062),pine);
			vec3 surface=mix(masonry,stand,needles);
			vec3 local=mix(soil,surface,smoothstep(.35,1.35,height)*smoothstep(-.19,.67,relative));
			reflection=mix(reflection,local,(1.-trust)*influence);
			trust+=influence*(1.-trust);
			if(trust>.992)break;
		}
		travel=travel*1.42+.35;
	}
	Bore tube=line_at(origin);
	float cone=.36*length(fwidth(ray))+.003;
	if(tube.depth>.0001)reflection=intrados(tube,ray,reflection,lod,cone);
	vec3 base=OUTPUT_IS_SRGB?reflection:pow(reflection,vec3(2.2));
	return box_environment(origin,ray,spread,base,tube.depth);
}
