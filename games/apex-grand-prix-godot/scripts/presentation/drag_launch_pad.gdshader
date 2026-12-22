shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://scripts/presentation/road_edge_paint.gdshaderinc"
#include "res://scripts/presentation/road_finish.gdshaderinc"

uniform float half_width = 6.5;
uniform float launch_station = 8.0;
uniform vec4 surface_tint : source_color = vec4(1.0);

// Coverage over the pixel, in metres. Thin seams and worn stripes fall away
// smoothly along the very long sight line of the strip.
float band(float x, float half_span, float footprint) {
	return clamp((min(x + footprint*.5, half_span) - max(x - footprint*.5, -half_span))/footprint, 0., 1.);
}

void fragment() {
	vec2 road = UV * 6.;
	float s = road.y - launch_station;
	float x = road.x - half_width;
	float a = abs(x);
	float dx = max(fwidth(x), .001);
	float ds = max(fwidth(s), .001);
	vec3 stone = texture(road_grain, road * vec2(.51,.43)).rgb;
	float patch = texture(road_grain, road * vec2(.153,.057)).r - .48;
	float fibres = texture(road_grain, road * vec2(1.84,.045)).r - .48;
	float scratch = texture(road_grain, road * vec2(6.7,.23)).r - .48;
	// Each row of the staging grid has a pair of burnouts, with different
	// amounts of rubber at the burnout box, traps and shutdown area.
	float side = step(0.,x);
	float wheel = a - 2.6 - .047*sin(s*.147 + side*2.7) - .028*sin(s*.42+side);
	float prep = 1.-smoothstep(4.,118.,s);
	float brake = smoothstep(386.,425.,s)*(1.-smoothstep(462.,510.,s));
	float width = abs(abs(wheel) - .81 + .048*fibres + patch*.21);
	float deposited = 1. - smoothstep(.067, .41 + .33*prep + dx, width);
	float plume = 1. - smoothstep(.32,1.98,abs(wheel));
	float rubber = (.31 + .57*prep + .33*brake) * (.77*deposited + plume*.23);
	rubber = clamp(rubber * (1. + fibres*1.6 + scratch*2. + patch*.8),0.,1.);
	float pad = (1.-smoothstep(26.,26.13,s)) * band(a-2.6,2.38,dx);
	float joint = band(abs(mod(s+1.,6.)-3.), .017, ds) * pad;
	float seam = band(a-4.81-.024*sin(.5*s), .021, dx);
	float shoulder = smoothstep(4.4,6.45,a);
	float albedo = .138 * (1.+1.8*(stone.r-.48)+patch*1.25+.41*fibres+.46*scratch);
	albedo *= 1.+.47*pad+.33*shoulder-.35*joint-.29*seam;
	albedo *= 1.-.77*rubber;
	vec3 base = vec3(.90,.97,1.07)*max(.017,albedo);
	base = mix(base,vec3(.11,.109,.107),shoulder*.18);
	ALBEDO = base * surface_tint.rgb;
	ROUGHNESS = clamp(.875 - rubber*.27 + .34*(stone.r-.48) + .21*patch, .56, .985);
	SPECULAR = .215 + .092*rubber;
	if (use_bump) {
		vec2 n = stone.gb*2.-1.;
		NORMAL_MAP = vec3(stone.gb, .5+.5*sqrt(max(.02,1.-dot(n,n))));
		NORMAL_MAP_DEPTH = .73 - .34*rubber;
	}
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	IRRADIANCE = verge_light;
	RADIANCE = binder_response(road.y, vec2(.5,rubber),width,NORMAL,VIEW,mat3(INV_VIEW_MATRIX),ALBEDO,ROUGHNESS,SPECULAR);
#endif
	vec4 stripe = road_edge(road, half_width);
	float paint = stripe.a*(paint_edges ? 1. : 0.);
	ALBEDO = mix(ALBEDO, stripe.rgb, paint);
	ROUGHNESS = mix(ROUGHNESS, .93, paint);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	RADIANCE.a *= 1. - paint;
#endif
}
