shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D strata : filter_linear_mipmap, repeat_enable;
varying vec3 position_ws;
varying vec3 slope_ws;

void vertex() {
	position_ws = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	slope_ws = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 p = position_ws;
	vec3 n = normalize(slope_ws);
	if (n.y < 0.0) n = -n;
	// Planar drift breaks up the snowline and leaves exposed ribs on steep faces.
	vec2 rock_uv = p.xz + p.y*vec2(.31,-.42);
	vec3 macro = texture(strata,rock_uv*.0025).rgb;
	vec3 broken = texture(strata,rock_uv*.011).rgb;
	float veins = (macro.g-.5)*.8 + (broken.g-.5)*.48 + (broken.b-.5)*.31;
	float sun = smoothstep(-.30,.82,dot(n,normalize(vec3(.48,.57,.67)))+veins*.4);
	float cliff = 1.0-smoothstep(.33,.9,n.y);
	float height = p.y + veins*102.0 - cliff*86.0;
	float snow = smoothstep(239.,284.,height);
	vec3 rock = mix(vec3(.20,.29,.41),vec3(.55,.55,.53),sun);
	vec3 ice = mix(vec3(.55,.69,.82),vec3(.98,.965,.916),sun);
	vec3 foothills = mix(vec3(.093,.21,.23),vec3(.28,.37,.31),sun);
	vec3 ridge = mix(foothills,rock,smoothstep(61.,164.,p.y+veins*75.));
	ridge = mix(ridge*(.90+.49*veins),ice,snow);
	float haze = .12 + .38*(1.0-smoothstep(17.,350.,p.y));
	haze += .09*smoothstep(900.,2080.,length(VERTEX));
	vec3 display_color = mix(ridge,vec3(.72,.814,.87),haze);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = display_color;
#else
	ALBEDO = pow(display_color,vec3(2.2));
#endif
}
