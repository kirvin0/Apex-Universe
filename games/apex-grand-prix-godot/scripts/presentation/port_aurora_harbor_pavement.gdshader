shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://scripts/presentation/road_edge_paint.gdshaderinc"
#include "res://scripts/presentation/road_finish.gdshaderinc"
uniform sampler2D aggregate_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D line_map : filter_linear, repeat_enable;
uniform float lap_length=2708.0;
uniform float half_width=8.4;
uniform bool matte_track_finish=true;
uniform vec4 surface_tint:source_color=vec4(1.0);
void fragment(){
	float s=UV.y*6.0;
	float x=UV.x*6.0-half_width;
	float phase=TAU*fract(s/lap_length);
	vec2 datum=texture(line_map,vec2(fract(s/lap_length),.5)).rg;
	float offset=x-(datum.r*2.0-1.0)*half_width;
	float lane=1.0-smoothstep(.62,2.6,abs(offset));
	float grit=texture(aggregate_map,vec2(x*.49,s*.65)).r;
	float patches=texture(aggregate_map,vec2(x*.21,s*.043)).r;
	float seam=exp(-abs(abs(x)-half_width+1.09)*15.0)*smoothstep(.15,.55,sin(phase*11.0+step(0.0,x)*1.8));
	float lap_fades=.09*sin(phase*3.0+.9)+.04*sin(phase*13.0);
	float rubber=lane*mix(.07,.14,datum.g);
	float tone=.132*(1.0+1.75*(grit-.28)+.82*(patches-.28)+lap_fades-rubber-.08*seam);
	ALBEDO=clamp(tone,.073,.185)*vec3(1.025,1.015,.995)*surface_tint.rgb;
	ROUGHNESS=clamp(.95-.13*lane,.79,.99);
	SPECULAR=.17;
	if(use_bump){
		NORMAL_MAP=texture(normal_map,vec2(x*.62,s*.65)).rgb;
		NORMAL_MAP_DEPTH=.20;
	}
	if (use_bump) {
		float grazing = 1.0 - abs(dot(VIEW, NORMAL));
		road_finish(vec2(x,s), half_width, offset, datum.g, grazing, false,
			ALBEDO, ROUGHNESS, SPECULAR);
	}
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	IRRADIANCE=verge_light;
	RADIANCE=binder_response(UV.y*6.,datum,offset,NORMAL,VIEW,mat3(INV_VIEW_MATRIX),ALBEDO,ROUGHNESS,SPECULAR);
#endif
	if (paint_edges) {
		vec4 paint = road_edge(UV * 6.0, half_width);
		ALBEDO = mix(ALBEDO, paint.rgb, paint.a);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
		RADIANCE.a*=1.-paint.a;
#endif
		ROUGHNESS = mix(ROUGHNESS, .9, paint.a);
	}
}
