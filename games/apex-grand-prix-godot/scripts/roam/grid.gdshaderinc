uniform sampler2D history_map : filter_linear_mipmap,repeat_disable;
uniform sampler2D cover_map : filter_linear_mipmap,repeat_disable;
uniform sampler2D colour_map : filter_linear_mipmap,repeat_disable,source_color;
uniform sampler2D folds : filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D grains : filter_linear_mipmap,repeat_enable;
uniform sampler2D tracks : filter_linear,repeat_enable;
uniform vec3 grid_uv;
uniform sampler2D tide : filter_linear,repeat_disable;
uniform vec4 tide_rect=vec4(0.);
vec4 basin_state(vec2 p){
	if(tide_rect.w<1.)return vec4(0.);
	vec2 k=(p-tide_rect.xy)*tide_rect.z;
	vec2 edge=min(k,tide_rect.w-1.-k);
	if(min(edge.x,edge.y)<=0.)return vec4(0.);
	return textureLod(tide,(k+.5)/tide_rect.w,0.)*smoothstep(.0,2.,min(edge.x,edge.y));
}
uniform vec2 focus;
uniform float radius;
uniform float rut_width;
uniform int grade;
varying vec3 place;

#include "res://scripts/roam/elevation.gdshaderinc"
vec4 furrow(vec2 p){
	vec2 d=abs(p-focus);
	if(max(d.x,d.y)>=.42*rut_width)return vec4(0.);
	return textureLod(tracks,(p+vec2(.05))/rut_width,0.)*
		(1.-smoothstep(.325,.42,max(d.x,d.y)/rut_width));
}
vec2 clip_grid(vec2 vertex,float size,bool mirror){
	// Work on integer lattice coordinates. At 2.5 cm and over a
	// kilometre from the origin, multiplying by size then dividing
	// back can round an even node down by *two* cells. The resulting
	// crack is particularly visible through a wet wheel cut.
	vec2 node=round(vertex)+floor(focus/size);
	vec2 p=node*size;
	float widened=(!mirror && grade>=2 && size>6.39)?2.:1.;
	vec2 d=abs(p-focus)/(size*(mirror?32.:radius)*widened);
	float weight=smoothstep(.72,.958,max(d.x,d.y));
	return mix(p,floor(node*.5)*(size*2.),weight);
}
float displaced(vec2 p) {
	float base=ground_height(p);
	if(distance(p,focus)<32.) { base+=furrow(p).r; }
	return base;
}
