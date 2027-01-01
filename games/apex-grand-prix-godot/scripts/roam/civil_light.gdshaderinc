// Mesh kind indices match civil_art_mesh.gd. One instance block on all
// surfaces keeps the identity and the precise lamp state through LOD swaps.
instance uniform vec4 finish : instance_index(0) = vec4(.3,.4,.5,123456.);
instance uniform vec4 motion : instance_index(1) = vec4(0.);
instance uniform vec4 spring : instance_index(2) = vec4(0.);
const int PAINT=1, METAL=2, RUBBER=3, ALLOY=4;
const int HEAD=5, STOP=6, TURN=7, REVERSE=8, MARKER=9;
const int PLATE=10, BADGE=11, RACK=12, SCREEN=13, GLASS=14, SHADE=15;
const int CLOTH=16, RUNNING=17, HIGH_STOP=18, BELT=19;
vec2 rotate_pair(vec2 point, float angle) {
	float c=cos(angle), s=sin(angle);
	return vec2(point.x*c-point.y*s, point.x*s+point.y*c);
}
void suspension(inout vec3 p,inout vec3 n,vec2 chassis) {
	p.y-=.53;
	p.xy=rotate_pair(p.xy,chassis.y);
	n.xy=rotate_pair(n.xy,chassis.y);
	p.yz=rotate_pair(p.yz,chassis.x);
	n.yz=rotate_pair(n.yz,chassis.x);
	p.y+=.53;
}
