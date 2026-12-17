shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, skip_vertex_transform;
#include "res://scripts/roam/passage.gdshaderinc"
uniform sampler2D needles : filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D sediment : filter_nearest,repeat_disable;
uniform sampler2D relief_map : filter_linear,repeat_disable;
uniform sampler2D tracks : filter_linear,repeat_enable;
uniform sampler2D colour_map : filter_linear_mipmap,repeat_disable,source_color;
uniform sampler2D cover_map : filter_linear_mipmap,repeat_disable;
uniform sampler2D history_map : filter_linear_mipmap,repeat_disable;
uniform sampler2D folds : filter_linear_mipmap,repeat_enable;
uniform vec3 grid_uv;
uniform vec2 focus;
uniform float rut_width;
uniform float pitch;
uniform int flank;
uniform bool pebble;
varying vec3 tint;
varying vec3 leaf_n;
varying float height_mix;
varying float phase;
#include "res://scripts/roam/bend.gdshaderinc"
vec3 hash(vec2 p) {
	vec3 v=fract(p.xyx*vec3(.1031,.103,.0973));
	v+=dot(v,v.yzx+33.33);
	return fract((v.xxy+v.yzz)*v.zyx);
}
void vertex() {
	// Integer cell identity is fixed in world space. Only the invisible
	// outer row relocates when the sliding grid passes the car.
	ivec2 cell=ivec2(INSTANCE_ID%flank,INSTANCE_ID/flank);
	vec2 at=floor(focus/pitch)+vec2(cell)-float(flank/2);
	vec3 r=hash(at);
	vec3 u=hash(at+1174.5);
	vec2 p=(at+r.xy)*pitch;
	float d=distance(p,focus);
	float view_range=float(flank)*pitch*.49;
	float scale=1.-smoothstep(.73,1.,d/view_range);
	vec2 key=grid_uv.xy+p*grid_uv.z;
	vec2 raw=textureLod(sediment,key,0.).rg;
	int kind=int(round(raw.x*255.))%16;
	int back=int(round(raw.x*255.))/16;
	if(u.x<raw.g)kind=back;
	vec4 strand=textureLod(cover_map,key,0.);
	vec4 aging=textureLod(history_map,key,0.);
	float scatter=textureLod(folds,p*.048,1.).r;
	vec3 road=pressure_band(key,(scatter-.53)*.21);
	float sun=1.-aging.g*.147-aging.r*.134;
	float pressed=road.x*(.47+road.y*.87);
	float weed=smoothstep(.35,.68,scatter+u.x*.119);
	float factor=1.;
	float amount=.24+r.z*.16;
	float ground=textureLod(relief_map,key,0.).r;
	vec2 atlas=vec2(0.);
	float submerged=strand.a*1.275;
	if(pebble) {
		factor=kind==3?.76:kind==4||kind==5?.112:kind==8?.09:kind==9?.031:kind==6?.02:0.;
		amount=(.012+.052*r.z*r.z)*(.49+.84*scatter);
		factor*=max(.02,1.-pressed);
	} else {
		bool reed=submerged>.027 && submerged<.347 && ground>10.9;
		if(kind==6 || kind==7)factor=.94;
		else if(kind==5)factor=.191*weed;
		else if(kind==10 || kind==11)factor=.076*weed;
		else if(kind==4)factor=.057*weed;
		else factor=.0;
		if(reed) {
			factor=.026+smoothstep(.51,.68,scatter)*.48;
			amount=.73+.96*r.z;
			atlas=vec2(1.,1.);
		} else {
			factor*=smoothstep(.04,.77,scatter+.21);
			if(u.z<.48)atlas.x=1.;
			if(u.z>.981 && scatter>.63)atlas=vec2(.0,2.);
			amount*=.16+1.6*smoothstep(.15,.927,scatter+u.y*.18);
			amount*=1.-.81*strand.r;
			if(pitch>.9)amount*=1.24;
		}
		factor*=max(.0,1.-pressed*1.83);
		if(submerged>=.347 || (ground<10.9 && submerged>.014))factor=.0;
	}
	if(factor<u.y || factor<.001 || scale<.001 || strand.r>.54) {
		VERTEX=vec3(0.);
		POSITION=vec4(-2.,-2.,.0,1.);
		tint=vec3(.0);
		leaf_n=vec3(0.,1.,0.);
		height_mix=.0;
		phase=.0;
	} else {
		float base=ground;
		float ring=1.-smoothstep(.315,.41,d/rut_width);
		vec4 compact=textureLod(tracks,(p+.05)/rut_width,0.);
		base+=compact.r*ring;
		float crush=(1.295*compact.g+.928*compact.b)*ring+pressed*.9;
		float h=amount*scale*(1.-clamp(crush,0.,.97));
		float yaw=(r.x+u.x)*TAU;
		mat2 spin=mat2(vec2(cos(yaw),sin(yaw)),vec2(-sin(yaw),cos(yaw)));
		vec3 soil=textureLod(colour_map,key,.34).rgb;
		vec3 pos=vec3(p.x,base,p.y);
		if(pebble) {
			vec2 off=spin*VERTEX.xz*h;
			pos+=vec3(off.x,(VERTEX.y-.193)*h*(.41+.36*r.y),off.y);
			leaf_n=normalize(vec3(spin*NORMAL.xz,.76+abs(NORMAL.y)).xzy);
			tint=soil*(.59+u.x*.506);
			height_mix=VERTEX.y;
		} else {
			height_mix=1.-UV.y;
			float gust=sin(dot(p,vec2(.036,.058))+TIME*1.68);
			float flutter=sin(dot(p,vec2(.554,.93))+TIME*4.76);
			float reach=mix(.13,1.,smoothstep(.0,.44,amount));
			vec2 off=spin*VERTEX.xz*(.62+u.x*.66)*min(pitch*1.35,.956)*reach;
			off+=vec2(.6,.81)*(.092+.088*gust+.039*flutter)*height_mix*height_mix*amount;
			// Tilt the foot with the bed so that the tips never grow
			// out of a vertical bank or hang in the air downhill.
			float slope=textureLod(relief_map,key+off*grid_uv.z,0.).r-ground;
			pos+=vec3(off.x,VERTEX.y*h+clamp(slope,-.42,.42)-.014,off.y);
			if(d<14.)pos=bend_at(pos,vec3(p.x,base,p.y),.0);
			leaf_n=normalize(vec3(.26*spin*NORMAL.xz,.893).xzy);
			vec3 leaf=mix(vec3(.267,.384,.142),vec3(.681,.599,.266),smoothstep(.344,.815,scatter+.18*u.x));
			tint=mix(soil,leaf,kind==6?.66:.73)*(.81+.43*u.x);
			if(atlas.y>.1)tint=mix(tint,vec3(.52,.497,.217),.64);
			if(!OUTPUT_IS_SRGB)tint*=tint;
			UV=(vec2(2048.,0.)+512.*atlas+vec2(3.)+UV*506.)/vec2(3072.,2048.);
		}
		tint*=clamp(sun+.066,.61,1.);
		if(!pebble && submerged>.013)tint*=.945;
		phase=d;
		VERTEX=(VIEW_MATRIX*vec4(pos,1.)).xyz;
		POSITION=PROJECTION_MATRIX*vec4(VERTEX,1.);
	}
}
void fragment() {
	vec3 base=tint;
	if(!pebble) {
		if(phase<5. && into_cabin((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz))discard;
		vec4 data=texture(needles,UV,-.28);
		if(data.a<mix(.393,.186,smoothstep(5.,33.,phase)))discard;
		float shade=data.r*1.47/data.a;
		if(UV.y>.51)base=mix(base,vec3(.982,.859,.649),smoothstep(.53,.87,data.g));
		base*=clamp(shade,.264,1.411);
	}
	ALBEDO=base*(.488+.722*height_mix);
	if(!pebble){
		float edge=clamp(dot(normalize(-VERTEX),mat3(VIEW_MATRIX)*vec3(.692,.333,.641)),0.,1.);
		EMISSION=base*height_mix*(.098+.143*edge*edge);
	}
	NORMAL=normalize(mat3(VIEW_MATRIX)*leaf_n);
	ROUGHNESS=.88;
	SPECULAR=.13;
}
