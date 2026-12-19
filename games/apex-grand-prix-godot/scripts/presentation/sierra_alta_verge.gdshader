shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform vec4 valley_grass : source_color = vec4(.245,.342,.185,1.0);
uniform vec4 dry_grass : source_color = vec4(.413,.421,.267,1.0);
uniform vec4 scree : source_color = vec4(.45,.44,.38,1.0);
uniform vec4 snow : source_color = vec4(.65,.72,.76,1.0);
uniform sampler2D gravel_grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool fine_grain = false;
uniform bool gravel_strip = false;
uniform sampler2D moraine : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 p = world_position;
	float high_pass = smoothstep(46.0, 94.0, p.y);
	float wind = .49 + sin(p.x*.109 + p.z*.146)*.27 + sin(p.z*.228-p.x*.081)*.17;
	float rubbly = smoothstep(.33, .71, wind*.63 + high_pass*.44);
	vec3 ground = mix(valley_grass.rgb, dry_grass.rgb, clamp(wind*.67 + high_pass*.38, 0.0, 1.0));
	ground = mix(ground, scree.rgb, rubbly*.72);
	float edge = smoothstep(.20, .92, UV.x);
	float drifting = smoothstep(.48, .82, high_pass*.66 + wind*.42);
	vec3 color = mix(ground, snow.rgb, edge * drifting*.62);
	if (fine_grain) {
		float grit = texture(gravel_grain, p.xz * .38).r;
		color *= .96 + .09 * grit;
	}
	float a = smoothstep(.170,.181,UV.y)*(1.0-smoothstep(.219,.238,UV.y));
	float b = smoothstep(.387,.404,UV.y)*(1.0-smoothstep(.431,.451,UV.y));
	float c = smoothstep(.564,.582,UV.y)*(1.0-smoothstep(.610,.636,UV.y));
	float channels = clamp(a+b+c,0.0,1.0);
	float chips = .93 + .14 * sin(p.x*3.4+p.z*2.7)*sin(p.x*1.6-p.z*3.6);
	color = mix(color, vec3(.34,.302,.232)*chips, channels*smoothstep(.12,.32,UV.x));
	float turf = (1.0-smoothstep(.13,.25,UV.x))*channels;
	ALBEDO = mix(color, vec3(.18,.29,.135)*(.91+.14*wind),turf*.8);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// The narrow runoff strip and the grass shelf share metre-anchored
	// inclusions. No second ribbon or displaced road contact.
	vec2 uv=vec2(dot(p.xz,vec2(.084,.039)),dot(p.xz,vec2(-.039,.084)));
	float field=texture(moraine,uv).r;
	float rubble=texture(moraine,p.xz*.78+vec2(.41,.19)).r;
	float grit=texture(gravel_grain,p.xz*1.65).r;
	float flecks=clamp((grit-.884)*5.,-.46,.46);
	float pebbles=clamp(.65*rubble+.32*field+flecks*.62,0.,1.);
	vec3 chips_tint=mix(vec3(.139,.102,.069),vec3(.385,.31,.214),pebbles);
	chips_tint*=.83+.28*field+.42*flecks;
	vec3 alpine=ALBEDO*(.64+.42*field+.32*rubble)*(1.+flecks*.76);
	float band=gravel_strip?abs(UV.x*11.-13.)-7.8:UV.x*4.5;
	float edge_mix=1.-smoothstep(-.33,.24,band+.76*(field-.5)+.46*(rubble-.5));
	ALBEDO=mix(alpine,chips_tint,edge_mix);
	// Orient the micro relief in world space with a view-dependent fade.
	// All samples have ordinary derivatives for mip selection.
	vec2 slope=vec2(dFdx(flecks+.54*rubble),dFdy(flecks+.54*rubble));
	float weight=1.-smoothstep(8.,30.,length(VERTEX));
	NORMAL=normalize(NORMAL-vec3(slope.x,-slope.y,0.)*.29*weight);
#endif
	ROUGHNESS = .98;
}
