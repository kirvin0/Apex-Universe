// Match the triangle diagonal and the snapped grid of land.gdshader.
// At distance a convex crest can be a few metres below its fine survey.
// Ease the root between the two supports across their transition band.
// The mesh, its cast shadow and its distant profile share this correction.
// This only applies beyond the detailed driving patch.
#include "res://scripts/roam/elevation.gdshaderinc"
uniform float span;
float ground_under(vec2 p,float step_m){
	vec2 t=fract(p/step_m);
	float flip=step(1.,t.x+t.y);
	vec2 weights=mix(t,1.-t,flip);
	vec2 cell=(floor(p/step_m)+flip)*step_m;
	vec2 offset=vec2(step_m*(1.-2.*flip),0.);
	float a=ground_height(cell);
	vec2 b=vec2(ground_height(cell+offset),ground_height(cell+offset.yx));
	return a+dot(b-a,weights);
}
float root_drop(vec3 pivot,bool mirror){
	float visible_span=mirror?32.:span;
	vec2 delta=abs(focus-pivot.xz);
	float q=max(delta.x,delta.y)/max(1.,visible_span);
	if(q<.84)return 0.;
	float step_m=.1*exp2(ceil(log2(q*10.)));
	if(visible_span>71. && q>3.2){
		q*=.5;
		step_m=max(6.4,step_m*.5);
	}
	float lower=ground_under(pivot.xz,step_m);
	float w=smoothstep(.71,.951,q/step_m);
	if(w>.0){
		float upper=ground_under(pivot.xz,step_m*2.);
		lower=mix(lower,upper,w);
	}
	return (lower-pivot.y-.08)*smoothstep(.84,1.42,q);
}
