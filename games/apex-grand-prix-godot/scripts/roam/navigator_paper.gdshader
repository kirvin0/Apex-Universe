shader_type canvas_item;
render_mode unshaded;

// Use the survey at two scales. Streets are traced separately at screen width,
// so treetops and bright pixels on the relief never compete with the route.
uniform vec4 crop;
uniform vec2 east = vec2(1.,0.);
uniform vec2 extent = vec2(324.,214.);
void fragment() {
	// Rotate in metres, not normalized UVs, so the road and terrain agree.
	vec2 delta = (UV - .5) * crop.zw;
	vec2 at = crop.xy + east * delta.x + vec2(-east.y, east.x) * delta.y;
	vec3 smooth_land = textureLod(TEXTURE, clamp(at,vec2(.001),vec2(.999)),1.9).rgb;
	vec3 relief = textureLod(TEXTURE, clamp(at,vec2(.001),vec2(.999)),.0).rgb;
	vec3 ink = mix(smooth_land,relief,.57);
	float light = dot(ink,vec3(.23,.57,.20));
	float water = smoothstep(.025,.16,ink.b-ink.r)*smoothstep(-.02,.08,ink.b-ink.g+.06);
	float forest = smoothstep(.016,.11,ink.g-ink.r);
	float stone = smoothstep(.04,.18,ink.r-ink.b);
	vec3 land = mix(vec3(.085,.123,.179),vec3(.26,.34,.394),smoothstep(.028,.41,light));
	land += vec3(-.032,.046,-.024)*forest + vec3(.068,.004,-.055)*stone;
	land = mix(land,vec3(.08,.27,.39)+.15*ink,water);
	land += .20*clamp(relief-smooth_land,vec3(-.26),vec3(.26));
	vec2 outside = max(abs(at-.5)-.5,vec2(0.));
	land = mix(land,vec3(.083,.137,.187),smoothstep(.0,.012,length(outside)));
	vec2 edge = abs(UV-.5)*extent - extent*.5 + 13.;
	float sd = length(max(edge,0.)) + min(max(edge.x,edge.y),0.)-13.;
	float pixel = max(.55, fwidth(sd));
	float alpha = 1.-smoothstep(-pixel,0.,sd);
	land *= 1.-.22*smoothstep(-22.,0.,sd);
	land = mix(land,vec3(.52,.63,.74),.38*smoothstep(-2.*pixel,-.8*pixel,sd));
	COLOR = vec4(land,.92*alpha);
}
