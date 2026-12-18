shader_type spatial;
render_mode cull_disabled;
#include "res://scripts/roam/driveglass.gdshaderinc"
uniform sampler2D shape_map : filter_linear,repeat_disable;
uniform vec2 drive_phase;
varying float metal;

void vertex(){
	bool passenger=UV.x>.875;
	vec4 track=passenger?arc1:arc0;
	vec4 link=passenger?link1:link0;
	float theta=mix(track.z,track.w,passenger?drive_phase.y:drive_phase.x);
	float additional=extension(link,theta);
	float stage=fract(UV.x);
	float travel=step(.12,stage)*mix(smoothstep(link.y*.08,link.y*.505,VERTEX.x),1.,step(.38,stage));
	vec2 dir=vec2(-cos(theta),sin(theta));
	if(stage>.625){
		// Seat descends into the cowl, independent of angle and extension.
		dir=vec2(0.,-1.);
		travel=0.;
	}
	vec2 perp=vec2(-dir.y,dir.x);
	vec2 at=track.xy+dir*(VERTEX.x+additional*travel)+perp*VERTEX.y;
	vec3 normal=vec3(0.,-slope.z,slope.y);
	float curvature=textureLod(shape_map,(at*100.+vec2(88.5,.5))/vec2(177.,101.),0.).r;
	VERTEX=sill+slope*at.y+vec3(at.x,0.,0.)+normal*(curvature+.00045+VERTEX.z);
	NORMAL=normalize((slope*perp.y+vec3(perp.x,0.,0.))*NORMAL.y+normal*NORMAL.z);
	metal=UV.y;
}
void fragment(){
	if(!FRONT_FACING) NORMAL=-NORMAL;
	ALBEDO=mix(vec3(.016,.017,.019),vec3(.085,.096,.112),metal);
	ROUGHNESS=.72-.46*metal;
	METALLIC=.78*metal;
}
