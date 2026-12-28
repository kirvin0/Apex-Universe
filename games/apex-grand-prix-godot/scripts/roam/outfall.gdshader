shader_type spatial;
render_mode world_vertex_coords, diffuse_burley, specular_schlick_ggx;
#include "res://scripts/roam/irradiance.gdshaderinc"

// The closed settling circuit at the excavation. Only this local page has
// moving vertices. It neither receives nor contributes surface water mass.
uniform sampler2D grains : filter_linear_mipmap,repeat_enable;
varying vec3 world_p;
varying vec3 albedo;
varying float falling;

void vertex() {
	albedo = vec3(floor(UV2/256.),mod(UV2.x,256.))/255.;
	falling = abs(NORMAL.y)<.6 ? 1. : 0.;
	// UV.y is time of flight on the free jet, distance in metres on
	// the two pools. Keep the lip anchored as the stream entrains air.
	if(mod(UV2.y,256.)==15.) {
		// Each spatter follows a ballistic arc, within the basin
		// and inside the foam when it wraps to its next emission.
		falling=2.;
		float rate=2.8+1.6*fract(UV.y*21.05);
		float t=fract(TIME*rate+UV.y)/rate;
		float dist=t*(.48+.38*fract(UV.y*7.31));
		VERTEX.xz+=vec2(cos(UV.x*6.2831853),sin(UV.x*6.2831853))*dist;
		VERTEX.y+=4.905*t*(1./rate-t)-.018;
	} else if(falling>.5) {
		float drop=clamp(UV.y*3.84,0.,1.);
		float phase=(UV.y-TIME)*6.2831853;
		float wobble=.007*sin(phase*5.+NORMAL.x*4.)+.004*sin(phase*9.+NORMAL.z*3.);
		VERTEX.xz+=drop*(NORMAL.xz*wobble+vec2(.004*sin(phase*3.),.006*cos(phase*4.)));
	}
	world_p=VERTEX;
}

void fragment() {
	vec2 uv=UV;
	vec3 colour=albedo;
	float relief=.0;
	float rough=.26;
	float tau=6.2831853;
	if(falling>1.5) {
		rough=.17;
	} else if(falling>.5) {
		float angle=uv.x*tau;
		float phase=(uv.y-TIME)*tau;
		float folds=textureLod(grains,vec2(uv.x,(uv.y-TIME)*1.5),3.).g;
		float weave=sin(5.*angle+2.7*sin(phase*3.+angle)+folds*4.);
		float bubble=sin(9.*angle+phase*6.)*cos(phase*4.+3.*angle);
		float spray=smoothstep(.04,.32,uv.y);
		colour*=.74+.28*weave+.19*bubble;
		colour=mix(colour,vec3(.73,.833,.861),.06+(.33+.26*bubble)*spray);
		relief=.0036*weave+.0017*bubble+.004*(folds-.5);
		rough=.18+.13*spray;
	} else {
		vec2 flow=uv+vec2(.008,-.006);
		float d=length(flow);
		float wave=sin(uv.x*13.+uv.y*8.-TIME*3.14)*cos(uv.y*17.-uv.x*8.+TIME*1.57);
		float rings=sin(d*32.-TIME*12.566+.68*wave+texture(grains,uv*.44).r*.53);
		float zone=1.-smoothstep(.2,1.42,d);
		float flow_rough=textureLod(grains,flow*1.31+vec2(.058,-.126)*TIME,3.).g;
		float foam=1.-smoothstep(.115,.306+.13*flow_rough,d+.038*wave-.026*rings);
		colour*=.84+.23*flow_rough+.092*wave+.143*rings*zone;
		colour=mix(colour,vec3(.808,.887,.835),foam*(.71+.27*flow_rough+.115*wave));
		relief=.0047*wave+zone*(.0045*rings+.0038*flow_rough);
		rough=.22+.21*foam;
	}
	vec3 a=cross(dFdy(VERTEX),NORMAL);
	vec3 b=cross(NORMAL,dFdx(VERTEX));
	float det=dot(dFdx(VERTEX),a);
	vec3 slope=(dFdx(relief)*a+dFdy(relief)*b)*sign(det)/max(abs(det),.0000001);
	float camera=length(VERTEX);
	float close=1.-smoothstep(8.,28.,camera);
	NORMAL=normalize(NORMAL-clamp(slope,vec3(-.44),vec3(.44))*close);
	vec3 wn=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	IRRADIANCE=valley_fill(world_p,wn,irradiance_cell(world_p,camera),0.,0.);
	colour=mix(albedo,colour,.21+.79*close);
	ALBEDO=OUTPUT_IS_SRGB?colour:pow(colour,vec3(2.2));
	ROUGHNESS=mix(.41,rough,close);
}
