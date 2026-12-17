shader_type spatial;
render_mode cull_disabled, world_vertex_coords, diffuse_burley;
#include "res://scripts/roam/bore.gdshaderinc"
#include "res://scripts/roam/contact_shadow.gdshaderinc"
uniform sampler2D folds : filter_linear_mipmap,repeat_enable;
uniform sampler2D grains : filter_linear_mipmap,repeat_enable;
uniform sampler2D colour_map : filter_linear_mipmap,repeat_disable,source_color;
uniform sampler2D relief_map : filter_linear,repeat_disable;
uniform vec3 grid_uv;
uniform int grade;
varying vec3 point;
varying vec4 enamel;

void vertex() {
	enamel=vec4(floor(UV2/256.),mod(UV2,256.))/255.;
	float dist=distance(CAMERA_POSITION_WORLD,VERTEX);
	float lift=.009+smoothstep(14.,106.,dist)*.038+smoothstep(122.,414.,dist)*.28;
	float bed=textureLod(relief_map,VERTEX.xz*grid_uv.z+grid_uv.xy,0.).x;
	if(abs(VERTEX.y-bed)<.17) VERTEX.y=max(VERTEX.y,bed+.007);
	VERTEX.y+=lift;
	point=VERTEX;
}
void fragment() {
	vec3 base=enamel.rgb;
	int mark=int(enamel.w*255.+.5);
	float s=UV.y;
	if(mark==2 && mod(s,10.5)>4.4) discard;
	if(mark==3 && mod(s,16.)>7.) discard;
	if(mark==4 && mod(s,6.)>3.) base=vec3(.69,.126,.089);
	if(mark==5 && mod(s,58.)>31.) discard;
	vec4 full=texture(folds,point.xz*.431);
	vec4 roller=texture(grains,point.xz*.475);
	float d=distance(point,CAMERA_POSITION_WORLD);
	float abrasion=(.62*roller.r+.38*full.b)+(full.g-.5)*.24;
	if (abrasion<.23*(1.-smoothstep(9.,44.,d))) discard;
	float wet=texture(colour_map,point.xz*grid_uv.z+grid_uv.xy).a;
	base*=mix(.65+.37*abrasion,.79,smoothstep(83.,366.,d))-.18*wet;
	base*=contact_shadow(point)*liner_light(line_at(point),d);
	ALBEDO=OUTPUT_IS_SRGB?base:pow(base,vec3(2.2));
	ROUGHNESS=.88-.37*wet-.14*roller.r;
	SPECULAR=.288;
}
