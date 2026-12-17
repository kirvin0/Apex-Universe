shader_type spatial;
render_mode cull_disabled, diffuse_burley;

#include "res://scripts/presentation/apex_park_landscape.gdshaderinc"

uniform sampler2D rail_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arena_vinyl : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 rail_position;

void vertex() {
	rail_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec3 painted = texture(rail_atlas, UV).rgb;
	vec3 districts = park_landscape_weights(rail_position);
	float safety_paint = smoothstep(.13, .33, painted.r - painted.b);
	// Keep the familiar amber safety stripe but reduce the fluorescent glare
	// at low angles. Graphite steel, joints and scratches in the atlas remain.
	vec3 tint = mix(vec3(.58, .54, .69), vec3(.72, .68, .64), districts.x);
	tint = mix(tint, vec3(.57, .51, .88), districts.y);
	tint = mix(tint, vec3(.49, .56, .74), districts.z);
	vec3 galvanised = painted * vec3(.90, .96, 1.0);
	float reflector_luma = dot(painted, vec3(.2126,.7152,.0722));
	vec3 reflectors = mix(painted * tint, vec3(reflector_luma*.87,reflector_luma*.67,reflector_luma*.43),.57);
	ALBEDO = mix(galvanised, reflectors*.71, safety_paint);
	float arena_area = step(-174.0, rail_position.x) * (1.0-step(171.0,rail_position.x))
		* step(205.0,rail_position.y) * (1.0-step(284.0,rail_position.y));
	if (arena_area > .5) {
		// The paint lives on the existing guardrail. No extra mesh or
		// transparency pass, no geometry or checkpoint changes.
		float rail_side = step(257.0,rail_position.y);
		float u = fract(rail_position.x * mix(-.047,.047,rail_side) + .21);
		vec3 vinyl = texture(arena_vinyl,vec2(1.0-u, clamp(1.0-fract(UV.y),.004,.996))).rgb;
		float texture_wear = .88 + .18 * reflector_luma;
		ALBEDO = vinyl * texture_wear;
	}
	// Enamel panels alternate with exposed steel in the hillside sectors.
	float zone = max(districts.x, max(districts.y, districts.z));
	float panel = fract(UV.x / 12.0);
	float band = abs(fract(UV.y) - .5);
	float fade = 1.0 - smoothstep(.008,.045,fwidth(UV.x / 12.0));
	float enamel = smoothstep(.32,.68,zone) * (1.0-arena_area) * (1.0-safety_paint);
	vec3 base = mix(vec3(.026,.106,.112), vec3(.092,.114,.166), districts.y);
	vec3 stripe = mix(vec3(.92,.44,.095), vec3(.89,.155,.095), districts.z);
	float graphic = 1.0-smoothstep(.04,.053,abs(panel-.46-.04*UV.y));
	vec3 livery = mix(base, stripe, max(graphic*fade,1.0-smoothstep(.29,.335,abs(band-.39)*7.0)));
	ALBEDO = mix(ALBEDO, livery*(.72+.65*reflector_luma),enamel*.86);
	float flange = smoothstep(.68,.77,abs(fract(UV.y)-.5)*2.0);
	float steel = 1.0 - max(safety_paint, arena_area);
	float lip = 4.0 * flange * (1.0 - flange);
	ALBEDO *= 1.0 - .14*flange + .14*lip*steel;
	METALLIC = mix(.40, .05, max(safety_paint,arena_area));
	ROUGHNESS = mix(.56, .80, max(safety_paint,arena_area)) + .07*flange - .09*lip*steel;
	SPECULAR = .21;
}
