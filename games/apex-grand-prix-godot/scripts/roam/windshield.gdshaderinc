// Blade masks store the remaining film for each angular bin, never screen-space
// pixels. Rows 0-1 carry sediment. The lower two rows carry clean water.
uniform bool valley_film = false;
uniform mat4 car_inverse;
uniform sampler2D valley_grime : filter_linear_mipmap,repeat_enable;
uniform sampler2D wash : filter_linear,repeat_disable;
#include "res://scripts/roam/driveglass.gdshaderinc"
uniform vec4 mist;
vec2 wiped(vec3 p,vec4 arc,vec4 link,float row) {
	if(link.y<.001) return vec2(1.);
	vec2 q=vec2(arc.x-p.x,dot(p-sill,slope)-arc.y);
	float r=length(q);
	float theta=atan(q.y,q.x+.00001);
	float t=(theta-arc.z)/(arc.w-arc.z);
	float base=extension(link,theta);
	float k=smoothstep(.064,.071,r-base)*(1.-smoothstep(link.y-.004,link.y+.003,r-base));
	k*=smoothstep(-.007,.004,t)*(1.-smoothstep(.997,1.005,t));
	return mix(vec2(1.),vec2(texture(wash,vec2(t,row)).r,texture(wash,vec2(t,row+.5)).r),k);
}
#include "res://scripts/roam/deposit.gdshaderinc"
uniform vec3 pane_slide;
vec2 film_on(vec3 p,vec3 n) {
	p-=pane_slide;
	bool front=p.z>-.102 && abs(n.z)>.22 && abs(n.x)<.66;
	vec2 uv=front?vec2(p.x,dot(p-sill,slope)):vec2(mix(p.x,p.z,smoothstep(.53,.87,abs(n.x))),p.y+.36*p.z*(1.-abs(n.x)));
	float side=step(.0,p.x);
	if(abs(n.x)>.72) uv+=vec2(.34,-.14)*side;
	vec2 blade=vec2(1.);
	if(front) blade=min(wiped(p,arc0,link0,.125),wiped(p,arc1,link1,.375));
	vec4 drift=texture(valley_grime,vec2(.764,1.02)*uv);
	vec4 speck=texture(valley_grime,vec2(uv.x*1.42+.049*uv.y,uv.y*1.54)+drift.gb*.012);
	vec4 flecks=texture(valley_grime,uv.yx*3.874+drift.g*.031);
	float border=smoothstep(.39,.73,abs(p.x));
	float hit=front ? mist.x*(.52+.84*border)*blade.x : mist.z*(.67+.55*border);
	float damp=front ? mist.y*blade.y : mist.w;
	float coverage=.21+.93*drift.g+.44*speck.g;
	float dust=hit*(.012+.027*speck.g+coverage*(.73*smoothstep(.31,.76,speck.r)+.41*smoothstep(.32,.85,flecks.r)+.29*smoothstep(.45,.87,drift.r)));
	float beads=damp*(.59*speck.a+.24*flecks.a+.26*drift.a);
	return vec2(clamp(dust,0.,.76),beads);
}
