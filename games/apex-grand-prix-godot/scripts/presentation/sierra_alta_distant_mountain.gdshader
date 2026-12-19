shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
#include "res://scripts/presentation/authored_colour.gdshaderinc"

uniform sampler2D rock_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying vec3 world_p;
varying vec3 slope;

void vertex() {
	world_p = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	slope = MODEL_NORMAL_MATRIX*NORMAL;
}

void fragment() {
	vec3 p = world_p;
	vec3 n = normalize(slope);
	vec3 to_sun = vec3(.695,.545,.469);
	float tier = COLOR.r;
	float crease = COLOR.g;
	float basin = COLOR.b;
	vec2 bed = vec2(p.x*.62-p.z*.74,p.y*.86+p.x*.15+p.z*.1);
	float broad = texture(grain,p.xz*.0033+p.y*.0009).r;
	float seam = texture(grain,bed*vec2(.016,.006)+.29*broad).r;
	float fine = texture(grain,bed*vec2(.051,.017)).r;
	vec3 weights = pow(abs(n),vec3(3.));
	weights /= max(.001,dot(weights,vec3(1.)));
	vec3 q = p*.016;
	float face = texture(rock_map,q.zy).r*weights.x + texture(rock_map,q.xz).r*weights.y + texture(rock_map,q.xy).r*weights.z;
	float fissure = (seam-.5)*.57 + (face-.44)*.67 + (fine-.5)*.24;
	float rake = texture(grain,vec2(p.x*.013+p.z*.009-p.y*.004,p.y*.027+seam*.5)).r;
	fissure += (rake-.5)*.24;
	float sun = smoothstep(-.24,.92,dot(n,to_sun)+fissure*.74);
	float light = sun*(.63+.37*crease);
	float meadow = smoothstep(.18,.83,basin*.56+seam*.44);
	vec3 forest = mix(vec3(.078,.149,.153),vec3(.204,.304,.216),meadow);
	forest += vec3(.17,.145,.07)*light;
	forest *= .83+.38*broad+.33*fissure;
	vec3 cliff = mix(vec3(.157,.208,.29),vec3(.52,.502,.467),light);
	cliff *= .74+.42*crease+.82*fissure;
	float exposed = p.y+132.*(1.-n.y)+61.*(basin-.5)+fissure*79.;
	vec3 rock = mix(forest,cliff,smoothstep(118.,236.,exposed));
	// Snow collects on shelves and in lee gullies. Exposed rock ribs break
	// through even at high elevation. Detail follows the local fall line.
	float drift = (1.-crease)*93.+(1.-basin)*54.+(1.-sun)*32.;
	float strata = texture(grain,vec2(p.x*.002-p.z*.002,p.y*.012+p.z*.0013)).r;
	float pack = p.y+drift+fissure*301.+(broad-.5)*148.-(1.-n.y)*254.+(strata-.5)*177.;
	float cap = smoothstep(290.,354.,pack)*smoothstep(.32,.68,n.y+fissure*.57+.21*(strata-.5));
	vec3 ice = mix(vec3(.51,.645,.795),vec3(1.,.976,.907),sun);
	ice *= .94+.09*crease+.056*fissure;
	vec3 color = mix(rock,ice,cap);
	float distance_m = length(CAMERA_POSITION_WORLD-p);
	float valley = (1.-smoothstep(-52.,278.,p.y)) * (.082+.31*tier);
	float haze = clamp(.035+distance_m*.000118+valley,.0,.64);
	vec3 air = mix(vec3(.45,.607,.756),vec3(.765,.822,.866),smoothstep(80.,680.,p.y));
	color = mix(color,air,haze);
	ALBEDO = art_to_scene(color);
}
