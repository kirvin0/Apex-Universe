shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform vec4 valley_grass : source_color = vec4(.185,.305,.15,1.0);
uniform vec4 dry_grass : source_color = vec4(.255,.335,.18,1.0);
uniform vec4 scree : source_color = vec4(.34,.385,.39,1.0);
uniform vec4 snow : source_color = vec4(.68,.76,.79,1.0);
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
	float wind = .49 + sin(p.x*.109 + p.z*.146)*.22 + sin(p.z*.228-p.x*.081)*.14;
	float field=.5;
	float rubble=.5;
	float grit=.5;
	if (fine_grain) {
		vec2 uv=vec2(dot(p.xz,vec2(.084,.039)),dot(p.xz,vec2(-.039,.084)));
		field=texture(moraine,uv).r;
		rubble=texture(moraine,p.xz*.78+vec2(.41,.19)).r;
		grit=texture(gravel_grain,p.xz*.38).r;
	}
	// Keep the full shoulder in an alpine grass palette. Fine world-anchored
	// variation adds meadow texture without forming dry yellow soil bands.
	float sun=clamp(wind*.61+high_pass*.13+field*.18+rubble*.08,0.,1.);
	vec3 grass=mix(valley_grass.rgb,dry_grass.rgb,sun*.72);
	float variation=(field-.5)*.12+(rubble-.5)*.045+(grit-.5)*.035+sin(p.x*.037+p.z*.029)*.018;
	grass*=1.+variation;
	float pebbles=smoothstep(.67,.88,field*.53+rubble*.29+grit*.18);
	vec3 stone=mix(scree.rgb*.83,scree.rgb*1.10,pebbles);
	float stone_share=gravel_strip?.095+pebbles*.045:smoothstep(.86,.98,UV.x)*(.025+pebbles*.09);
	vec3 color=mix(grass,stone,stone_share);
	// Snow stays as a cool, thin alpine trace at the very outside of the
	// verge and only at summit elevation; the driving edge remains clear.
	float snow_edge=gravel_strip?0.0:smoothstep(.91,.995,UV.x)*smoothstep(.76,.97,high_pass)*.12;
	color=mix(color,snow.rgb,snow_edge);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	float flecks=clamp((grit-.884)*5.,-.46,.46);
	float pebble_field=clamp(.65*rubble+.32*field+flecks*.62,0.,1.);
	vec3 pebble_tint=mix(scree.rgb*.79,scree.rgb*1.08,pebble_field);
	float fine_stone=gravel_strip?.035+pebble_field*.035:smoothstep(.91,.985,UV.x)*.055;
	color=mix(color,pebble_tint,fine_stone);
	ALBEDO=color;
	vec2 slope=vec2(dFdx(flecks+.54*rubble),dFdy(flecks+.54*rubble));
	float weight=1.-smoothstep(8.,30.,length(VERTEX));
	NORMAL=normalize(NORMAL-vec3(slope.x,-slope.y,0.)*.16*weight);
#else
	ALBEDO=color;
#endif
	ROUGHNESS = .98;
}
