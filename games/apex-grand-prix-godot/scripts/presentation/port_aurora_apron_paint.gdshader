shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
uniform sampler2D grain_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float across_start = 0.0;
uniform bool detailed = true;
varying vec3 world_p;
void vertex(){ world_p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
float mask_bar(float c,float x,float size){
	return 1.0-smoothstep(size,size+max(.015,fwidth(x)),abs(c-x));
}
void fragment(){
	float x=(UV.x-across_start)/.7;
	float s=UV.y*11.0;
	float coarse=sin(world_p.x*.079)*sin(world_p.z*.11);
	float grit=detailed ? texture(grain_map,world_p.xz*.57).r : .28;
	float zone=smoothstep(290.0,500.0,s)*(1.0-smoothstep(790.0,920.0,s));
	// Port Aurora has paved service verges. Keep their finish cool and even;
	// aggregate and panel joints provide detail without grass, sand or yellow patches.
	float concrete=.206+.008*coarse+.20*(grit-.28);
	vec3 base=concrete*mix(vec3(.91,.93,.93),vec3(.87,.92,.93),zone);
	float expansion=mask_bar(0.0,mod(s+1.15*floor(x/2.3),9.0),.045);
	float panel=mask_bar(0.0,mod(x,2.3),.028);
	float joint=clamp(expansion*.18+panel*.075,0.0,.24);
	float soft_wear=.995+.006*sin(world_p.z*.083+world_p.x*.047);
	ALBEDO=base*(1.0-joint)*soft_wear;
	ROUGHNESS=.98;
	SPECULAR=.08;
}
