shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
#include "res://scripts/presentation/authored_colour.gdshaderinc"
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float inner_radius;
varying vec3 world_p;
varying vec2 local_p;

void vertex() {
	local_p = VERTEX.xz;
	world_p = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}

void fragment() {
	vec2 p = local_p;
	float radius = length(p);
	if (radius < inner_radius) discard;
	vec3 ray = normalize(world_p-CAMERA_POSITION_WORLD);
	float facing = max(0.,dot(ray.xz,vec2(.829,.559)));
	vec2 wind = mat2(vec2(.945,-.327),vec2(.327,.945))*p;
	float water = texture(grain,wind*vec2(.013,.052)+.19*texture(grain,p*.008).rg).r;
	float ripple = texture(grain,wind*vec2(.048,.29)).r;
	float sheen = smoothstep(.44,.8,.42*water+.58*ripple);
	vec3 hue = mix(vec3(.073,.253,.251),vec3(.344,.57,.642),.16+water*.38-ray.y*.67);
	float bank = smoothstep(25.,136.,radius-inner_radius+25.*(water-.5));
	hue *= .68+.32*bank;
	hue += vec3(.32,.28,.22)*pow(facing,14.)*(.25+.75*sheen);
	hue += .055*(ripple-.5);
	ALBEDO = art_to_scene(hue);
}
