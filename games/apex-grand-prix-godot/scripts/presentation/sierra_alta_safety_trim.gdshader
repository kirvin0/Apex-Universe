shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D paint_map : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D grain_map : filter_linear_mipmap_anisotropic,repeat_enable;
uniform bool detailed = true;
uniform bool kerb = false;
varying vec3 world_p;
void vertex(){ world_p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment(){
	vec3 p=world_p;
	vec3 raw=texture(paint_map,UV).rgb;
	if (kerb) {
		float red=smoothstep(.03,.16,raw.r-raw.g);
		float grain=detailed ? texture(grain_map,p.xz*.78).r : .28;
		float texture_variation=.92+.57*(grain-.28)+.07*sin(p.x*3.2+p.z*1.7);
		float wear=smoothstep(.46,.79,sin(p.x*.62-p.z*.47)*sin(p.x*.91+p.z*.7));
		vec3 painted=mix(vec3(.79,.76,.69),vec3(.55,.058,.043),red);
		ALBEDO=mix(painted, vec3(.32,.304,.27),wear*.09)*texture_variation;
		ROUGHNESS=.79;
		SPECULAR=.19;
	} else {
		ALBEDO=mix(vec3(.26,.292,.302),raw*vec3(.78,.83,.88),.42);
		ROUGHNESS=.74;
		SPECULAR=.25;
	}
}
