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
	float gates=smoothstep(830.0,894.0,s)*(1.0-smoothstep(1010.0,1050.0,s))
		+smoothstep(1220.0,1270.0,s)*(1.0-smoothstep(1400.0,1460.0,s))
		+smoothstep(2030.0,2080.0,s)*(1.0-smoothstep(2198.0,2240.0,s));
	float zone=smoothstep(290.0,500.0,s)*(1.0-smoothstep(790.0,920.0,s));
	float concrete=.163+.021*coarse+.38*(grit-.28);
	vec3 base=concrete*mix(vec3(.96,.96,.91),vec3(.88,.96,.95),zone);
	float join=mask_bar(5.0,mod(s,10.0),.035);
	float tire_weather=.05*sin(world_p.z*.167+world_p.x*.051)
		+.027*sin(world_p.x*.32+world_p.z*.054);
	base*=1.0-join*.14+tire_weather;
	float hazard=mask_bar(1.63,mod(s+7.0*x,3.8),.19)*smoothstep(.59,.66,x)*(1.0-smoothstep(.87,.94,x))*gates;
	float guide=mask_bar(.71,x,.008)*(1.0-smoothstep(2.62,3.0,mod(s,7.5)))*(.61+zone*.3);
	ALBEDO=mix(base,vec3(.46,.345,.13),clamp(hazard*.68+guide*.51,0.0,.73));
	ROUGHNESS=.96;
}
