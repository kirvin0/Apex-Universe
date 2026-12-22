// The depth pass follows the solar azimuth. A row is a slice through the
// tree seen from the fixed sun altitude, baked from all the live branches.
// The world-space shadow never pivots with the viewer.
shader_type spatial;
render_mode cull_disabled, unshaded;
uniform sampler2DArray silhouette : filter_linear_mipmap,repeat_disable;
uniform vec2 extent[8];
uniform vec2 focus;
uniform vec3 grid_uv;
varying flat float slice_index;
varying float strength;
#include "res://scripts/roam/canopy.gdshaderinc"
#include "res://scripts/roam/anchoring.gdshaderinc"
#include "res://scripts/roam/sway.gdshaderinc"
void vertex() {
	float breeze_time=breeze_stamp(INV_VIEW_MATRIX[3].xyz);
	vec3 pivot=MODEL_MATRIX[3].xyz;
	float d=distance(pivot.xz,focus);
	vec2 sun=vec2(.7313537,.6819983);
	vec2 side=vec2(sun.y,-sun.x);
	int species=clamp(int(round(COLOR.a*7.)),0,7);
	vec2 box=extent[species];
	vec3 point=pivot;
	vec2 axis=MODEL_MATRIX[0].xz;
	float angle=atan(dot(axis,sun),dot(axis,side));
	slice_index=16.*float(species)+mod(16.5+angle*(16./TAU),16.);
	slice_index=floor(slice_index);
	strength=1.-smoothstep(178.,206.,d);
	if(d<206.){
		float wide=box.x*1.234;
		float t=mix(-.77-.47*wide,box.y+.47*wide,VERTEX.y);
		float h=max(0.,t*MODEL_MATRIX[1].y);
		vec2 lean=MODEL_MATRIX[1].xz*t;
		point.xz+=side*(VERTEX.x*wide*length(axis)+dot(lean,side));
		point.y+=t*MODEL_MATRIX[1].y-.3475*dot(lean,sun);
		float seed=fract(dot(pivot.xz,vec2(.1271,.3173)));
		point.xz+=bole_offset(pivot,h,seed,d,breeze_time);
		point.y+=root_drop(pivot,false);
	}
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(point,1.);
}

void fragment(){
	if(texture(silhouette,vec3(UV,slice_index),OUTPUT_IS_SRGB?-.46:.04).r<.397)discard;
	if(strength<1. && needle_rank(FRAGCOORD.xy)>=strength)discard;
}
